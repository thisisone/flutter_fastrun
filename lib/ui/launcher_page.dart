import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/legacy.dart';

import '../app_controller.dart';
import '../calc.dart';
import '../models.dart';
import '../search.dart';
import '../window_position.dart';
import 'command_actions.dart';
import 'command_icon.dart';
import 'welcome_dialog.dart';

class LauncherPage extends StatefulWidget {
  const LauncherPage({super.key, required this.controller});

  final AppController controller;

  @override
  State<LauncherPage> createState() => _LauncherPageState();
}

/// 검색창 입력에 따라 아래 영역이 바뀐다.
enum _Mode {
  /// 명령어 검색 결과 목록
  search,

  /// '/memo' : 여러 줄 메모 (저장됨, 창 밖 클릭해도 안 숨김)
  memo,

  /// '=수식' : 계산 결과
  calc,
}

class _LauncherPageState extends State<LauncherPage> {
  static const _itemExtent = 56.0;

  final _query = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  late final _memo = TextEditingController(text: c.memo);
  final _memoFocus = FocusNode();
  int _selected = 0;
  String _lastQuery = '';

  /// 방금 복사한 계산 결과 (0: 숫자, 1: 콤마). 잠시 '복사됨' 표시.
  int? _copied;
  Timer? _copiedTimer;

  AppController get c => widget.controller;

  _Mode get _mode {
    final t = _query.text.trimLeft();
    if (t.toLowerCase().startsWith('/memo')) return _Mode.memo;
    if (t.startsWith('=')) return _Mode.calc;
    return _Mode.search;
  }

  @override
  void initState() {
    super.initState();
    c.showSerial.addListener(_onShown);
    _query.addListener(() {
      // 커서/선택 영역만 바뀐 경우는 무시 (글자가 바뀔 때만 선택 초기화).
      if (_query.text == _lastQuery) return;
      _lastQuery = _query.text;
      setState(() {
        _selected = 0;
        _copied = null;
      });
      c.memoMode = _mode == _Mode.memo;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    c.showSerial.removeListener(_onShown);
    _query.dispose();
    _focus.dispose();
    _scroll.dispose();
    _memo.dispose();
    _memoFocus.dispose();
    _copiedTimer?.cancel();
    super.dispose();
  }

  // ---------------- 계산 ----------------

  /// (일반 숫자, 콤마 표기) 또는 오류 메시지.
  ({List<String>? values, String? error}) get _calc {
    final expr = _query.text.trimLeft().substring(1);
    if (expr.trim().isEmpty) return (values: null, error: '수식을 입력하세요  (예: =1,200*3+(10-4)/2)');
    try {
      final v = evaluate(expr);
      return (values: [formatPlain(v), formatWithCommas(v)], error: null);
    } on CalcException catch (e) {
      return (values: null, error: e.message);
    }
  }

  Future<void> _copyCalc(int index) async {
    final values = _calc.values;
    if (values == null) return;
    await Clipboard.setData(ClipboardData(text: values[index]));
    _copiedTimer?.cancel();
    setState(() {
      _selected = index;
      _copied = index;
    });
    _copiedTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _copied = null);
    });
    _focus.requestFocus(); // 복사 후 바로 수식을 이어서 고칠 수 있게
  }

  void _onShown() {
    _query.clear();
    setState(() => _selected = 0);
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _focus.requestFocus();
    if (c.takeWelcome()) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showWelcome());
    }
  }

  Future<void> _showWelcome() async {
    if (!mounted) return;
    // 안내 창을 읽는 동안 다른 곳을 클릭해도 숨겨지지 않게 한다.
    c.suppressAutoHide = true;
    // 런처 창은 안내 문구를 다 담기엔 낮으므로 잠시 키워서 띄운다.
    final dontShowAgain = await c.withWindowSize(
      WelcomeDialog.windowSize,
      () => showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => WelcomeDialog(hotKey: describeHotKey(c.hotKey), hotKeyError: c.hotKeyError),
      ),
    );
    c.suppressAutoHide = false;
    if (dontShowAgain == true) await c.setShowWelcome(false);
    _focus.requestFocus();
  }

  List<Command> get _results => searchCommands(c.config.commands, _query.text);

  void _move(int delta) {
    if (_mode == _Mode.calc) {
      if (_calc.values != null) setState(() => _selected = (_selected + delta).clamp(0, 1));
      return;
    }
    final n = _results.length;
    if (n == 0) return;
    setState(() => _selected = (_selected + delta).clamp(0, n - 1));
    _ensureVisible();
  }

  void _ensureVisible() {
    if (!_scroll.hasClients) return;
    final top = _selected * _itemExtent;
    final bottom = top + _itemExtent;
    final pos = _scroll.position;
    if (top < pos.pixels) {
      _scroll.jumpTo(top);
    } else if (bottom > pos.pixels + pos.viewportDimension) {
      _scroll.jumpTo(bottom - pos.viewportDimension);
    }
  }

  /// 항목 우클릭 메뉴: 편집 / 명령어 만들기 / (간격) / 삭제
  Future<void> _showContextMenu(Command command, Offset position) async {
    final scheme = Theme.of(context).colorScheme;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;

    PopupMenuItem<_MenuAction> item(_MenuAction value, IconData icon, String label, {Color? color}) =>
        PopupMenuItem(
          value: value,
          height: 40,
          child: Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 12),
              Text(label, style: TextStyle(color: color)),
            ],
          ),
        );

    final action = await showMenu<_MenuAction>(
      context: context,
      position: RelativeRect.fromRect(position & const Size(1, 1), Offset.zero & overlay.size),
      constraints: const BoxConstraints(minWidth: 180),
      items: [
        item(_MenuAction.edit, Icons.edit_outlined, '편집'),
        item(_MenuAction.duplicate, Icons.content_copy, '명령어 만들기'),
        const PopupMenuDivider(height: 20),
        item(_MenuAction.delete, Icons.delete_outline, '삭제', color: scheme.error),
      ],
    );
    if (!mounted || action == null) {
      _focus.requestFocus();
      return;
    }
    switch (action) {
      case _MenuAction.edit:
        await editCommand(context, c, command);
      case _MenuAction.duplicate:
        await duplicateCommand(context, c, command);
      case _MenuAction.delete:
        await confirmDeleteCommand(context, c, command);
    }
    if (mounted) _focus.requestFocus();
  }

  void _runSelected() {
    final results = _results;
    if (results.isEmpty) return;
    c.runCommand(results[_selected.clamp(0, results.length - 1)]);
  }

  void _onSubmitted() {
    switch (_mode) {
      case _Mode.search:
        _runSelected();
        _focus.requestFocus();
      case _Mode.calc:
        _copyCalc(_selected);
        _focus.requestFocus();
      case _Mode.memo:
        _memoFocus.requestFocus(); // Enter 로 메모 입력칸으로 이동
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mode = _mode;

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: CallbackShortcuts(
        bindings: {
          // 메모 모드에서는 화살표/PageUp 등을 메모 편집에 양보한다.
          if (mode != _Mode.memo) ...{
            const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1),
            const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1),
            const SingleActivator(LogicalKeyboardKey.pageDown): () => _move(6),
            const SingleActivator(LogicalKeyboardKey.pageUp): () => _move(-6),
          },
          const SingleActivator(LogicalKeyboardKey.escape): c.hide,
          const SingleActivator(LogicalKeyboardKey.comma, control: true): c.openSettings,
        },
        child: Column(
          children: [
            DragToMoveArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
                child: Row(
                  children: [
                    // 번개 아이콘을 끌면 창이 따라 움직인다. 위치는 닫을 때 기억된다.
                    Tooltip(
                      message: '끌어서 창 이동',
                      waitDuration: const Duration(milliseconds: 600),
                      child: MouseRegion(
                        cursor: SystemMouseCursors.move,
                        child: Listener(
                          onPointerDown: (e) {
                            if (e.buttons == kPrimaryMouseButton) WindowPosition.startDrag();
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(Icons.bolt, size: 30, color: theme.colorScheme.primary),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _query,
                        focusNode: _focus,
                        autofocus: true,
                        style: theme.textTheme.headlineSmall,
                        decoration: InputDecoration(
                          hintText: '명령어 검색…',
                          hintStyle: theme.textTheme.headlineSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          suffixText: '/memo 메모   = 계산',
                          suffixStyle: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                        onSubmitted: (_) => _onSubmitted(),
                        // 결과 항목을 클릭해도 검색창 포커스를 잃지 않게 한다.
                        // (메모 입력칸을 클릭하면 그쪽으로 포커스가 정상적으로 옮겨감)
                        onTapOutside: (_) {},
                      ),
                    ),
                    IconButton(
                      tooltip: '설정 (Ctrl+,)',
                      icon: const Icon(Icons.settings_outlined),
                      onPressed: c.openSettings,
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: switch (mode) {
                _Mode.memo => _buildMemo(theme),
                _Mode.calc => _buildCalc(theme),
                _Mode.search => _buildResults(),
              },
            ),
            const Divider(height: 1),
            _Footer(
              mode: mode,
              error: c.runError,
              hotKey: describeHotKey(c.hotKey),
              hotKeyError: c.hotKeyError,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMemo(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: TextField(
        controller: _memo,
        focusNode: _memoFocus,
        maxLines: null,
        expands: true,
        keyboardType: TextInputType.multiline,
        textAlignVertical: TextAlignVertical.top,
        style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
        decoration: InputDecoration(
          hintText: '메모를 입력하세요. 자동으로 저장되고, 창 밖을 클릭해도 닫히지 않습니다.',
          filled: true,
          fillColor: theme.colorScheme.surfaceContainerLow,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
          contentPadding: const EdgeInsets.all(14),
        ),
        onChanged: c.updateMemo,
      ),
    );
  }

  Widget _buildCalc(ThemeData theme) {
    final calc = _calc;
    if (calc.values == null) {
      return Center(
        child: Text(
          calc.error!,
          style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      );
    }
    const labels = ['숫자', '콤마 구분'];
    return ListView(
      padding: const EdgeInsets.only(top: 8),
      children: [
        for (var i = 0; i < 2; i++)
          _CalcResultTile(
            label: labels[i],
            value: calc.values![i],
            selected: i == _selected,
            copied: i == _copied,
            onHover: () => setState(() => _selected = i),
            onTap: () => _copyCalc(i),
          ),
      ],
    );
  }

  Widget _buildResults() {
    final results = _results;
    return results.isEmpty
        ? _EmptyState(hasCommands: c.config.commands.isNotEmpty, onAdd: c.openSettings)
        : ListView.builder(
            controller: _scroll,
            itemExtent: _itemExtent,
            padding: EdgeInsets.zero,
            itemCount: results.length,
            itemBuilder: (context, i) => _ResultTile(
              command: results[i],
              selected: i == _selected,
              onHover: () => setState(() => _selected = i),
              onTap: () => c.runCommand(results[i]),
              onContextMenu: (pos) {
                setState(() => _selected = i);
                _showContextMenu(results[i], pos);
              },
            ),
          );
  }
}

/// 계산 결과 한 줄. 클릭(또는 Enter)하면 복사.
class _CalcResultTile extends StatelessWidget {
  const _CalcResultTile({
    required this.label,
    required this.value,
    required this.selected,
    required this.copied,
    required this.onHover,
    required this.onTap,
  });

  final String label;
  final String value;
  final bool selected;
  final bool copied;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fg = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onHover: (_) {
        if (!selected) onHover();
      },
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 64,
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 80,
                child: Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(color: fg.withValues(alpha: 0.7)),
                ),
              ),
              Expanded(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineSmall?.copyWith(color: fg, fontWeight: FontWeight.w600),
                ),
              ),
              if (copied)
                Row(
                  children: [
                    Icon(Icons.check, size: 18, color: fg),
                    const SizedBox(width: 4),
                    Text('복사됨', style: theme.textTheme.labelMedium?.copyWith(color: fg)),
                  ],
                )
              else
                Row(
                  children: [
                    Icon(Icons.content_copy, size: 16, color: fg.withValues(alpha: 0.7)),
                    const SizedBox(width: 6),
                    Text(
                      selected ? '클릭 / Enter 로 복사' : '클릭해서 복사',
                      style: theme.textTheme.labelSmall?.copyWith(color: fg.withValues(alpha: 0.7)),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _MenuAction { edit, duplicate, delete }

class _ResultTile extends StatelessWidget {
  const _ResultTile({
    required this.command,
    required this.selected,
    required this.onHover,
    required this.onTap,
    required this.onContextMenu,
  });

  final Command command;
  final bool selected;
  final VoidCallback onHover;
  final VoidCallback onTap;

  /// 우클릭 위치(전역 좌표)를 넘긴다.
  final ValueChanged<Offset> onContextMenu;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return MouseRegion(
      // onEnter 는 창이 뜰 때 커서 아래 항목을 바로 선택해버리므로, 실제로 움직일 때만 반응.
      onHover: (_) {
        if (!selected) onHover();
      },
      child: GestureDetector(
        onTap: onTap,
        onSecondaryTapUp: (d) => onContextMenu(d.globalPosition),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              CommandIcon(command: command, color: selected ? scheme.onPrimaryContainer : scheme.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      command.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: selected ? scheme.onPrimaryContainer : null,
                      ),
                    ),
                    Text(
                      command.target.split('\n').first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (selected)
                Text(
                  'Enter ↵',
                  style: theme.textTheme.labelSmall?.copyWith(color: scheme.onPrimaryContainer),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.hasCommands, required this.onAdd});

  final bool hasCommands;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(hasCommands ? '일치하는 명령어가 없습니다' : '등록된 명령어가 없습니다', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: const Text('명령어 등록하기'),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.mode, required this.error, required this.hotKey, required this.hotKeyError});

  final _Mode mode;
  final String? error;
  final String? hotKeyError;
  final String hotKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final message = error ?? hotKeyError;
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      alignment: Alignment.centerLeft,
      child: message != null
          ? Text(
              message,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
            )
          : Text(switch (mode) {
              _Mode.search => '↑↓ 이동   Enter 실행   Esc 닫기   Ctrl+, 설정   ·   $hotKey 로 열기',
              _Mode.memo => '메모 · 자동 저장됨   Enter 메모로 이동   Esc 닫기   ·   창 밖을 클릭해도 닫히지 않습니다',
              _Mode.calc => '↑↓ 선택   Enter / 클릭 복사   Esc 닫기',
            }, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
    );
  }
}
