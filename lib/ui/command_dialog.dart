import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';

import '../models.dart';
import 'drop_path.dart';

/// 명령어 추가 / 편집 다이얼로그. 저장하면 Command 를 반환한다.
///
/// - [initial]: 기존 명령어 편집 (같은 ID 로 저장)
/// - [template]: 기존 명령어와 같은 설정으로 새 명령어 만들기 (새 ID, 실행 기록 없음)
class CommandDialog extends StatefulWidget {
  const CommandDialog({super.key, this.initial, this.template})
      : assert(initial == null || template == null);

  final Command? initial;
  final Command? template;

  /// 테스트에서는 끌어다 놓기(네이티브 DLL 필요)를 끈다.
  @visibleForTesting
  static bool dropEnabled = true;

  /// 이 창이 스크롤 없이 다 보이는 창 크기. 창을 열 때 메인 창을 이 크기로 키운다.
  /// (테스트 글꼴 기준 약 660 필요 + 실제 글꼴 여유)
  static const windowSize = Size(720, 760);

  @override
  State<CommandDialog> createState() => _CommandDialogState();
}

class _CommandDialogState extends State<CommandDialog> {
  final _form = GlobalKey<FormState>();
  late final Command? _src = widget.initial ?? widget.template;
  late final _name = TextEditingController(
    text: widget.template != null ? '${widget.template!.name} (복사)' : _src?.name,
  );
  late final _target = TextEditingController(text: _src?.target);
  late final _args = TextEditingController(text: _src?.args);
  late final _workingDir = TextEditingController(text: _src?.workingDir);
  late final _keywords = TextEditingController(text: _src?.keywords);
  late CommandType _type = _src?.type ?? CommandType.open;

  /// 파일을 경로 칸 위로 끌고 있는 중.
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    // 복사본은 이름을 바로 고칠 수 있게 전체 선택해 둔다.
    if (widget.template != null) {
      _name.selection = TextSelection(baseOffset: 0, extentOffset: _name.text.length);
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _target, _args, _workingDir, _keywords]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final base = widget.initial ??
        Command(name: '', type: _type, target: '');
    Navigator.pop(
      context,
      base.copyWith(
        name: _name.text.trim(),
        type: _type,
        target: _target.text.trim(),
        args: _type == CommandType.open ? _args.text.trim() : '',
        workingDir: _workingDir.text.trim(),
        keywords: _keywords.text.trim(),
      ),
    );
  }

  Widget _dropTarget({required Widget child}) => CommandDialog.dropEnabled
      ? DropTarget(
          onEnter: (_) => setState(() => _dragging = true),
          onLeave: () => setState(() => _dragging = false),
          onDrop: _onDrop,
          child: child,
        )
      : child;

  /// 경로 칸에 끌어다 놓은 파일/폴더/URL 처리.
  Future<void> _onDrop(DropDetails details) async {
    setState(() => _dragging = false);
    final path = droppedPath(details.items);
    if (path == null || !mounted) return;
    _target.value = applyDroppedPath(_type, _target.value, path);
    // 이름이 비어 있으면 파일/폴더 이름으로 채운다.
    if (_name.text.trim().isEmpty) _name.text = nameFromPath(path) ?? '';
    setState(() {});
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? '필수 항목입니다' : null;

  @override
  Widget build(BuildContext context) {
    final isOpen = _type == CommandType.open;
    return AlertDialog(
      title: Text(switch ((widget.initial, widget.template)) {
        (_?, _) => '명령어 편집',
        (_, final t?) => '명령어 만들기 · "${t.name}" 기반',
        _ => '명령어 추가',
      }),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: '이름 *', hintText: '예: VS Code'),
                  validator: _required,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<CommandType>(
                  initialValue: _type,
                  decoration: const InputDecoration(labelText: '유형'),
                  items: [
                    for (final t in CommandType.values)
                      DropdownMenuItem(value: t, child: Text(t.label)),
                  ],
                  onChanged: (v) => setState(() => _type = v ?? _type),
                ),
                const SizedBox(height: 12),
                _dropTarget(
                  child: TextFormField(
                    controller: _target,
                    // 명령은 4줄 고정 (길어지면 칸 안에서 스크롤) → 창 전체는 스크롤되지 않음
                    minLines: isOpen ? 1 : 4,
                    maxLines: isOpen ? 1 : 4,
                    style: const TextStyle(fontFamily: 'Consolas'),
                    decoration: InputDecoration(
                      labelText: _dragging
                          ? '여기에 놓으세요'
                          : (isOpen ? '경로 또는 URL *' : '명령 *'),
                      hintText: isOpen
                          ? r'C:\Program Files\...\app.exe  /  %USERPROFILE%\Documents  /  https://...'
                          : 'git pull && npm run build',
                      helperText: isOpen
                          ? '파일·폴더를 끌어다 놓으면 경로가 입력됩니다. 실행 파일, 바로가기, 문서, 폴더, URL, PATH 의 프로그램 이름(notepad 등)'
                          : '여러 줄 입력 가능 (배치 파일처럼 실행됩니다). 파일을 끌어다 놓으면 "경로" 가 커서 위치에 들어갑니다',
                      helperMaxLines: 2,
                      suffixIcon: Icon(Icons.file_download_outlined,
                          color: _dragging ? Theme.of(context).colorScheme.primary : null),
                      filled: _dragging,
                      fillColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                      enabledBorder: _dragging
                          ? UnderlineInputBorder(
                              borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2),
                            )
                          : null,
                    ),
                    validator: _required,
                  ),
                ),
                if (isOpen) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _args,
                    style: const TextStyle(fontFamily: 'Consolas'),
                    decoration: const InputDecoration(
                      labelText: '인수 (선택)',
                      hintText: '"C:\\my project" --new-window',
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: _workingDir,
                  style: const TextStyle(fontFamily: 'Consolas'),
                  decoration: const InputDecoration(labelText: '작업 폴더 (선택)'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _keywords,
                  decoration: const InputDecoration(
                    labelText: '검색 별칭 (선택)',
                    hintText: '공백이나 쉼표로 구분, 예: code vsc 에디터',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('취소')),
        FilledButton(onPressed: _save, child: const Text('저장')),
      ],
    );
  }
}
