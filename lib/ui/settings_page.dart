import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:window_manager/legacy.dart';

import '../app_controller.dart';
import '../build_info.dart';
import '../folder_picker.dart';
import '../models.dart';
import '../packaging.dart';
import '../startup.dart';
import '../usage_text.dart';
import 'command_actions.dart';
import 'command_icon.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.controller});

  final AppController controller;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  StartupState? _startup;
  late final AppLifecycleListener _lifecycle;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _loadStartup();
    // Windows 설정에서 시작 프로그램을 바꾸고 돌아왔을 때 다시 읽는다.
    _lifecycle = AppLifecycleListener(onResume: _loadStartup);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _loadStartup() async {
    try {
      final s = await LaunchAtStartup.get();
      if (mounted) setState(() => _startup = s);
    } catch (_) {
      if (mounted) setState(() => _startup = StartupState.off);
    }
  }

  Future<void> _changeConfigDir() async {
    final prev = c.suppressAutoHide;
    c.suppressAutoHide = true;
    try {
      final choice = await showDialog<_DirChoice>(
        context: context,
        builder: (_) => _ConfigDirDialog(
          current: c.store.customDir ?? '',
          isCustom: c.store.customDir != null,
        ),
      );
      if (choice == null || !mounted) return;

      var useExisting = false;
      if (await c.configExistsIn(choice.dir)) {
        if (!mounted) return;
        final where = choice.dir ?? '기본 위치';
        final answer = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('설정 파일이 이미 있습니다'),
            content: Text(
              '$where 에 설정 파일(config.yaml)이 있습니다.\n'
              '그 파일을 불러올까요, 아니면 지금 설정으로 덮어쓸까요?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('취소'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('지금 설정으로 덮어쓰기'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('그 파일 불러오기'),
              ),
            ],
          ),
        );
        if (answer == null) return;
        useExisting = answer;
      }
      _toast(await c.changeConfigDir(choice.dir, useExisting: useExisting));
    } on ConfigReloadException catch (e) {
      _toast(e.message);
    } finally {
      c.suppressAutoHide = prev;
    }
  }

  Future<void> _reload() async {
    try {
      _toast(await c.reloadConfig());
    } on ConfigReloadException catch (e) {
      _toast('$e. 지금 설정을 그대로 씁니다.');
    } catch (e) {
      _toast('설정 파일을 불러오지 못했습니다: $e');
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
      );
  }

  Future<void> _setStartup(bool v) async {
    try {
      final s = await LaunchAtStartup.set(v);
      if (!mounted) return;
      setState(() => _startup = s);
      if (v && !s.isOn)
        _toast('Windows 설정에서 꺼져 있어 켤 수 없습니다. 시작 프로그램 설정에서 켜 주세요.');
    } catch (e) {
      _toast('자동 실행 설정 실패: $e');
    }
  }

  static void _openStartupSettings() => Process.start('explorer.exe', [
    'ms-settings:startupapps',
  ], mode: ProcessStartMode.detached);

  Widget _startupTile() {
    const title = Text('윈도우 시작 시 자동 실행');
    const icon = Icon(Icons.power_settings_new);
    final s = _startup;
    // 사용자가 Windows 설정에서 껐거나 정책으로 막힌 경우: 앱에서는 바꿀 수 없으므로 설정으로 안내한다.
    if (s != null && !s.canToggle) {
      return ListTile(
        leading: icon,
        title: title,
        subtitle: Text(switch (s) {
          StartupState.blockedByUser =>
            'Windows 설정에서 꺼져 있습니다. 눌러서 시작 프로그램 설정을 열고 켜 주세요',
          StartupState.forcedOnByPolicy => '조직 정책으로 켜져 있습니다',
          _ => '조직 정책으로 꺼져 있습니다',
        }),
        trailing: s == StartupState.blockedByUser
            ? const Icon(Icons.launch, size: 18)
            : null,
        onTap: s == StartupState.blockedByUser ? _openStartupSettings : null,
      );
    }
    final on = s?.isOn ?? false;
    return ListTile(
      leading: icon,
      title: title,
      subtitle: const Text('로그인하면 트레이에서 조용히 시작합니다'),
      onTap: s == null ? null : () => _setStartup(!on),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton.icon(
            onPressed: _openStartupSettings,
            icon: const Icon(Icons.launch, size: 16),
            label: const Text('관리'),
          ),
          const SizedBox(width: 8),
          Switch(value: on, onChanged: s == null ? null : _setStartup),
        ],
      ),
    );
  }

  Future<void> _changeHotKey() async {
    await c.pauseHotKey();
    if (!mounted) return;
    final recorded = await showDialog<HotKey>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _HotKeyDialog(),
    );
    if (recorded == null) {
      await c.resumeHotKey();
      return;
    }
    final ok = await c.changeHotKey(recorded);
    _toast(
      ok
          ? '단축키가 ${describeHotKey(c.hotKey)} 로 변경되었습니다'
          : '${describeHotKey(recorded)} 는 이미 다른 프로그램이 사용 중입니다',
    );
  }

  Future<void> _edit([Command? command]) => editCommand(context, c, command);

  Future<void> _delete(Command command) =>
      confirmDeleteCommand(context, c, command);

  /// 명령어 목록은 설정 첫 화면이 아니라 '명령어 관리' 화면에서 보여준다.
  bool _commandsOpen = false;

  void _openCommands() => setState(() => _commandsOpen = true);

  /// 뒤로 (Esc): 명령어 관리 → 설정 → 런처.
  void _back() {
    if (_commandsOpen) {
      setState(() => _commandsOpen = false);
    } else {
      c.openLauncher();
    }
  }

  /// Ctrl+N: 명령어 관리 화면으로 가서 새 명령어 추가.
  Future<void> _add() async {
    _openCommands();
    await _edit();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _back,
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): _add,
        const SingleActivator(LogicalKeyboardKey.f5): _reload,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: theme.colorScheme.surface,
          body: Column(
            children: [
              DragToMoveArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: '돌아가기 (Esc)',
                        icon: const Icon(Icons.arrow_back),
                        onPressed: _back,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _commandsOpen ? '설정 › 명령어 관리' : '설정',
                        style: theme.textTheme.titleLarge,
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: '창 숨기기',
                        icon: const Icon(Icons.close),
                        onPressed: c.hide,
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: _commandsOpen
                    ? _commandList(theme)
                    : _settingsList(theme),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _settingsList(ThemeData theme) {
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        ListTile(
          leading: const Icon(Icons.keyboard),
          title: const Text('창 열기 단축키'),
          subtitle: c.hotKeyError != null
              ? Text(
                  c.hotKeyError!,
                  style: TextStyle(color: theme.colorScheme.error),
                )
              : null,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _KeyCap(describeHotKey(c.hotKey)),
              const SizedBox(width: 12),
              OutlinedButton(onPressed: _changeHotKey, child: const Text('변경')),
            ],
          ),
        ),
        _startupTile(),
        SwitchListTile(
          secondary: const Icon(Icons.info_outline),
          title: const Text('시작 안내 창 표시'),
          subtitle: const Text('실행할 때 단축키와 트레이 아이콘 안내를 보여줍니다'),
          value: c.config.showWelcome,
          onChanged: c.setShowWelcome,
        ),
        SwitchListTile(
          secondary: const Icon(Icons.manage_search),
          title: const Text('검색에 경로·URL·명령도 포함'),
          subtitle: Text(c.config.searchTargets
              ? '이름, 별칭에 더해 경로·URL·명령 내용으로도 찾습니다'
              : '이름과 별칭으로만 찾습니다'),
          value: c.config.searchTargets,
          onChanged: c.setSearchTargets,
        ),
        ListTile(
          leading: const Icon(Icons.folder_open),
          title: Text(
            c.store.customDir == null ? '설정 폴더 (기본 위치)' : '설정 폴더 (직접 지정)',
          ),
          subtitle: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: c.configDirRealPath),
                if (c.store.locationWarning case final w?)
                  TextSpan(
                    text: '\n$w',
                    style: TextStyle(color: theme.colorScheme.error),
                  )
                else if (c.store.customDir == null && Packaging.isMsix)
                  const TextSpan(
                    text: '\n앱을 제거하면 이 폴더도 함께 지워집니다. 다른 폴더로 바꿀 수 있습니다',
                  ),
              ],
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          isThreeLine:
              c.store.locationWarning != null ||
              (c.store.customDir == null && Packaging.isMsix),
          // 줄 전체는 눌리지 않는다. 열기·변경은 오른쪽 버튼으로만.
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: '탐색기에서 열기',
                icon: const Icon(Icons.launch, size: 18),
                onPressed: c.revealConfigFile,
              ),
              const SizedBox(width: 4),
              OutlinedButton(
                onPressed: _changeConfigDir,
                child: const Text('변경'),
              ),
            ],
          ),
        ),
        ListTile(
          leading: const Icon(Icons.refresh),
          title: const Text('설정 파일 다시 불러오기 (F5)'),
          subtitle: const Text('config.yaml 을 직접 고쳤다면 앱을 다시 시작하지 않고 반영합니다'),
          onTap: _reload,
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.list_alt),
          title: const Text('명령어 관리'),
          subtitle: Text('등록된 명령어 ${c.config.commands.length}개 · 추가, 편집, 삭제'),
          trailing: const Icon(Icons.chevron_right),
          onTap: _openCommands,
        ),
        const Divider(),
        const SizedBox(height: 4),
        Center(
          child: TextButton.icon(
            onPressed: () => confirmExitApp(context, c),
            style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
            icon: const Icon(Icons.power_settings_new, size: 18),
            label: const Text('FastRun 종료'),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            buildInfoText(),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _commandList(ThemeData theme) {
    final commands = [...c.config.commands]
      ..sort((a, b) => a.name.compareTo(b.name));
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
          child: Row(
            children: [
              Text(
                '명령어 (${commands.length})',
                style: theme.textTheme.titleMedium,
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: _edit,
                icon: const Icon(Icons.add),
                label: const Text('추가 (Ctrl+N)'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Row(
            children: [
              Icon(
                Icons.insights,
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  appUsageText(c.config),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
        for (final cmd in commands)
          // 클릭과 우클릭 모두 같은 메뉴를 누른 자리에 띄운다.
          Listener(
            onPointerDown: (e) => _menuPosition = e.position,
            child: GestureDetector(
            onSecondaryTapUp: (d) => _showCommandMenu(cmd, d.globalPosition),
            child: ListTile(
            leading: CommandIcon(
              command: cmd,
              color: theme.colorScheme.primary,
            ),
            title: Text(cmd.name),
            subtitle: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: commandUsageText(cmd),
                    style: TextStyle(color: theme.colorScheme.primary),
                  ),
                  TextSpan(
                    text:
                        '  ·  ${cmd.type.shortLabel} · ${cmd.target.split('\n').first}',
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => _showCommandMenu(cmd, _menuPosition),
          ),
          ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }

  /// 명령어 항목을 마지막으로 누른 위치 (클릭 메뉴를 그 자리에 띄운다).
  Offset _menuPosition = Offset.zero;

  /// 명령어 클릭·우클릭 메뉴: 실행 / 편집 / 이 설정으로 명령어 만들기 / (간격) / 삭제
  Future<void> _showCommandMenu(Command cmd, Offset position) async {
    final scheme = Theme.of(context).colorScheme;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;

    PopupMenuItem<String> item(String value, IconData icon, String label, {Color? color}) => PopupMenuItem(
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

    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(position & const Size(1, 1), Offset.zero & overlay.size),
      constraints: const BoxConstraints(minWidth: 200),
      items: [
        item('run', Icons.play_arrow, '실행'),
        item('edit', Icons.edit_outlined, '편집'),
        item('duplicate', Icons.content_copy, '이 설정으로 명령어 만들기'),
        const PopupMenuDivider(height: 20),
        item('delete', Icons.delete_outline, '삭제', color: scheme.error),
      ],
    );
    if (!mounted) return;
    switch (action) {
      case 'run':
        await runCommandChecked(context, c, cmd);
      case 'edit':
        await _edit(cmd);
      case 'duplicate':
        await duplicateCommand(context, c, cmd);
      case 'delete':
        await _delete(cmd);
    }
  }
}

class _KeyCap extends StatelessWidget {
  const _KeyCap(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
    );
  }
}

/// 새 단축키를 눌러서 녹화하는 다이얼로그.
class _HotKeyDialog extends StatefulWidget {
  const _HotKeyDialog();

  @override
  State<_HotKeyDialog> createState() => _HotKeyDialogState();
}

class _HotKeyDialogState extends State<_HotKeyDialog> {
  HotKey? _recorded;

  static final _functionKeys = {
    PhysicalKeyboardKey.f1,
    PhysicalKeyboardKey.f2,
    PhysicalKeyboardKey.f3,
    PhysicalKeyboardKey.f4,
    PhysicalKeyboardKey.f5,
    PhysicalKeyboardKey.f6,
    PhysicalKeyboardKey.f7,
    PhysicalKeyboardKey.f8,
    PhysicalKeyboardKey.f9,
    PhysicalKeyboardKey.f10,
    PhysicalKeyboardKey.f11,
    PhysicalKeyboardKey.f12,
  };

  bool get _valid {
    final hk = _recorded;
    if (hk == null) return false;
    // 수식키만 눌린 상태(Ctrl 만, Ctrl+Shift 만)는 아직 완성되지 않은 조합.
    final isModifierKey = HotKeyModifier.values.any(
      (m) => m.physicalKeys.contains(hk.physicalKey),
    );
    if (isModifierKey) return false;
    // 일반 키 단독은 타이핑을 방해하므로 수식키(Ctrl/Alt/Shift/Win) 조합이나 F키만 허용.
    return (hk.modifiers?.isNotEmpty ?? false) ||
        _functionKeys.contains(hk.physicalKey);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('새 단축키 입력'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '사용할 키 조합을 누르세요. (예: Ctrl + Shift + Space, Alt + Space, Ctrl + Shift + K)',
            ),
            const SizedBox(height: 20),
            Container(
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border.all(color: theme.colorScheme.primary),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // HotKeyRecorder 는 키 입력을 받아 HotKey 를 만들어 준다. 표시는 직접 한다.
                  Opacity(
                    opacity: 0,
                    child: HotKeyRecorder(
                      onHotKeyRecorded: (hk) => setState(() => _recorded = hk),
                    ),
                  ),
                  Text(
                    _recorded == null ? '키를 누르세요…' : describeHotKey(_recorded!),
                    style: theme.textTheme.titleLarge,
                  ),
                ],
              ),
            ),
            if (_recorded != null &&
                !_valid &&
                !HotKeyModifier.values.any(
                  (m) => m.physicalKeys.contains(_recorded!.physicalKey),
                )) ...[
              const SizedBox(height: 8),
              Text(
                'Ctrl, Alt, Shift, Win 중 하나 이상과 함께 누르거나 F1~F12 키를 사용하세요.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('취소'),
        ),
        FilledButton(
          onPressed: _valid ? () => Navigator.pop(context, _recorded) : null,
          child: const Text('적용'),
        ),
      ],
    );
  }
}

/// 설정 폴더 선택 결과. [dir] 이 null 이면 기본 위치.
typedef _DirChoice = ({String? dir});

class _ConfigDirDialog extends StatefulWidget {
  const _ConfigDirDialog({required this.current, required this.isCustom});

  final String current;
  final bool isCustom;

  @override
  State<_ConfigDirDialog> createState() => _ConfigDirDialogState();
}

class _ConfigDirDialogState extends State<_ConfigDirDialog> {
  late final _path = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _path.dispose();
    super.dispose();
  }

  Future<void> _browse() async {
    final text = _path.text.trim();
    final picked = await FolderPicker.pick(
      initialDir: text.isEmpty ? null : text,
    );
    if (picked != null) _path.text = picked;
  }

  void _ok() {
    final text = _path.text.trim();
    if (text.isEmpty) return;
    Navigator.pop<_DirChoice>(context, (dir: text));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('설정 폴더 변경'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'config.yaml, usage.json(실행 기록)과 메모 파일(memo.md, memo_*.md)을 둘 폴더입니다. 앱을 제거하거나 다시 설치해도 지워지지 않고, '
              '같은 PC 에 설치한 다른 FastRun(테스트 버전 등)도 이 폴더를 함께 씁니다.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _path,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: '폴더',
                      hintText: r'예: D:\FastRun',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onSubmitted: (_) => _ok(),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(onPressed: _browse, child: const Text('찾아보기…')),
              ],
            ),
          ],
        ),
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        if (widget.isCustom)
          TextButton(
            onPressed: () => Navigator.pop<_DirChoice>(context, (dir: null)),
            child: const Text('기본 위치로 되돌리기'),
          )
        else
          const SizedBox.shrink(),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('취소'),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: _ok, child: const Text('확인')),
          ],
        ),
      ],
    );
  }
}
