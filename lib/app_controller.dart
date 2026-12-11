import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:tray_manager/legacy.dart';
import 'package:window_manager/legacy.dart';

import 'memo_query.dart';
import 'models.dart';
import 'packaging.dart';
import 'runner.dart';
import 'storage.dart';
import 'window_position.dart';

enum AppView { launcher, settings }

/// 앱 전체 상태: 설정, 창 표시/숨김, 전역 단축키, 트레이.
class AppController extends ChangeNotifier with WindowListener, TrayListener {
  AppController(this.store, this.config);

  final ConfigStore store;

  /// 현재 설정. [reloadConfig] 로 통째로 바뀔 수 있으니 오래 붙잡아 두지 말 것.
  AppConfig config;

  static HotKey get defaultHotKey => HotKey(
        identifier: 'fastrun.toggle',
        key: PhysicalKeyboardKey.space,
        modifiers: [HotKeyModifier.control, HotKeyModifier.shift],
        scope: HotKeyScope.system,
      );

  late HotKey hotKey;

  /// 단축키 등록 실패 등 사용자에게 알릴 메시지.
  String? hotKeyError;

  /// 실행 실패 메시지 (런처 하단에 표시).
  String? runError;

  AppView view = AppView.launcher;

  /// 창이 새로 열릴 때마다 증가. 런처 화면이 검색창을 비우고 포커스를 준다.
  final showSerial = ValueNotifier<int>(0);

  /// 단축키 녹화처럼 잠시 포커스를 잃어도 창을 숨기면 안 될 때 사용.
  bool suppressAutoHide = false;

  /// '/memo' 메모 모드. 이때는 창 밖을 클릭해도 숨기지 않는다.
  bool memoMode = false;

  /// 지금 열린 메모 이름 (null 이면 기본 메모 memo.md, 아니면 memo_이름.md).
  String? memoName;

  /// 지금 열린 메모 내용. 입력이 멈추면 잠시 뒤 저장한다.
  String memo = '';
  Timer? _memoSaveTimer;

  void updateMemo(String text) {
    if (text == memo) return;
    memo = text;
    _memoSaveTimer?.cancel();
    _memoSaveTimer = Timer(const Duration(milliseconds: 400), flushMemo);
  }

  Future<void> flushMemo() async {
    _memoSaveTimer?.cancel();
    _memoSaveTimer = null;
    try {
      await store.saveMemo(memo, memoName);
    } catch (e) {
      debugPrint('memo save failed: $e');
    }
  }

  /// [name] 메모를 연다 (null 이면 기본 메모). 저장 안 된 내용은 먼저 저장한다.
  void openMemo(String? name) {
    if (_memoSaveTimer != null) {
      _memoSaveTimer!.cancel();
      _memoSaveTimer = null;
      try {
        store.saveMemoSync(memo, memoName);
      } catch (e) {
        debugPrint('memo save failed: $e');
      }
    }
    memoName = name;
    try {
      memo = store.loadMemoSync(name);
    } catch (e) {
      debugPrint('memo load failed: $e');
      memo = '';
    }
  }

  /// 설정 폴더의 이름 붙인 메모들.
  List<String> listMemos() {
    try {
      return store.listMemoNames();
    } catch (e) {
      debugPrint('memo list failed: $e');
      return [];
    }
  }

  /// 빈 메모 memo_[name].md 를 만들고 연다. 실패하면 이유를 던진다.
  void createMemo(String name) {
    final error = memoNameError(name);
    if (error != null) throw ConfigReloadException(error);
    final file = store.memoFileFor(name);
    try {
      if (!file.existsSync()) file.writeAsStringSync('', flush: true);
    } catch (e) {
      throw ConfigReloadException('메모를 만들지 못했습니다: ${_errorText(e)}');
    }
    openMemo(name);
  }

  bool _visible = false;
  bool _welcomeShown = false;

  /// 이번 실행에서 시작 안내를 아직 안 보여줬고, '다시 보지 않기'도 아니면 true.
  /// 한 번 꺼내면 이번 실행 동안은 다시 true 가 되지 않는다.
  bool takeWelcome() {
    if (!config.showWelcome || _welcomeShown) return false;
    _welcomeShown = true;
    return true;
  }

  /// 이번 실행에서 시작 안내를 띄울 차례면 true. [takeWelcome] 과 달리 상태를 바꾸지 않는다.
  bool get welcomePending => config.showWelcome && !_welcomeShown;

  Future<void> setShowWelcome(bool value) async {
    if (config.showWelcome == value) return;
    config.showWelcome = value;
    await _save();
    notifyListeners();
  }

  Future<void> setSearchTargets(bool value) async {
    if (config.searchTargets == value) return;
    config.searchTargets = value;
    await _save();
    notifyListeners();
  }

  DateTime _lastShown = DateTime.fromMillisecondsSinceEpoch(0);

  static const _instanceChannel = MethodChannel('fastrun/instance');

  Future<void> init() async {
    memo = await store.loadMemo();
    windowManager.addListener(this);
    trayManager.addListener(this);
    await _initTray();
    // 새 FastRun 이 실행되면 이 프로세스는 저장하고 물러난다 (네이티브 instance_handoff.cpp).
    _instanceChannel.setMethodCallHandler((call) async {
      if (call.method == 'quitRequested') await exitApp();
    });

    hotKey = _loadHotKey();
    await hotKeyManager.unregisterAll();
    // 재시작 직후에는 이전 프로세스가 단축키를 아직 쥐고 있을 수 있어 몇 번 재시도한다.
    var ok = false;
    for (var attempt = 0; attempt < 6 && !ok; attempt++) {
      if (attempt > 0) await Future<void>.delayed(const Duration(milliseconds: 500));
      ok = await _register(hotKey);
    }
    if (!ok) {
      hotKeyError = '단축키 ${describeHotKey(hotKey)} 를 등록하지 못했습니다. '
          '다른 프로그램이 사용 중일 수 있습니다. 설정에서 다른 단축키로 바꿔 주세요.';
    }
  }

  HotKey _loadHotKey() {
    final json = config.hotKeyJson;
    if (json == null) return defaultHotKey;
    try {
      final hk = HotKey.fromJson(json);
      return HotKey(
        identifier: 'fastrun.toggle',
        key: hk.key,
        modifiers: hk.modifiers,
        scope: HotKeyScope.system,
      );
    } catch (_) {
      return defaultHotKey;
    }
  }

  Future<bool> _register(HotKey hk) async {
    try {
      await hotKeyManager.register(hk, keyDownHandler: (_) => toggle());
      return true;
    } catch (e) {
      debugPrint('hotkey register failed: $e');
      return false;
    }
  }

  /// 단축키 녹화 전에 호출: 기존 전역 단축키를 잠시 해제한다.
  Future<void> pauseHotKey() async {
    suppressAutoHide = true;
    await hotKeyManager.unregisterAll();
  }

  /// 녹화 취소 시 기존 단축키 복구.
  Future<void> resumeHotKey() async {
    await _register(hotKey);
    suppressAutoHide = false;
  }

  /// 새 단축키 적용. 실패하면 기존 단축키로 되돌리고 false.
  Future<bool> changeHotKey(HotKey recorded) async {
    final next = HotKey(
      identifier: 'fastrun.toggle',
      key: recorded.key,
      modifiers: recorded.modifiers,
      scope: HotKeyScope.system,
    );
    await hotKeyManager.unregisterAll();
    final ok = await _register(next);
    if (ok) {
      hotKey = next;
      hotKeyError = null;
      config.hotKeyJson = next.toJson();
      await _save();
    } else {
      await _register(hotKey);
    }
    suppressAutoHide = false;
    notifyListeners();
    return ok;
  }

  // ---------------- 설정 폴더 ----------------

  /// 지금 설정 파일이 있는 폴더 (탐색기에서 보이는 실제 경로).
  String get configDirRealPath => File(configFileRealPath).parent.path;

  /// [dir] (null 이면 기본 위치) 에 이미 설정 파일(config.yaml, 예전 config.json)이 있으면 true.
  Future<bool> configExistsIn(String? dir) async {
    final base = '${dir ?? store.defaultDir.path}${Platform.pathSeparator}';
    return await File('${base}config.yaml').exists() || await File('${base}config.json').exists();
  }

  /// 설정 폴더를 [dir] 로 바꾼다 (null 이면 기본 위치로 되돌림).
  /// [useExisting] 이면 그 폴더의 config.yaml·메모를 불러오고 (기본 메모를 연다),
  /// 아니면 지금 설정과 메모 파일들을 그 폴더에 저장한다(있으면 덮어씀). 실패하면 원래 폴더로 되돌린다.
  Future<String> changeConfigDir(String? dir, {required bool useExisting}) async {
    if (dir != null) {
      dir = dir.trim();
      while (dir!.length > 3 && (dir.endsWith(r'\') || dir.endsWith('/'))) {
        dir = dir.substring(0, dir.length - 1);
      }
      if (!RegExp(r'^([a-zA-Z]:\\|\\\\)').hasMatch(dir)) {
        throw const ConfigReloadException(r'전체 경로를 입력해 주세요 (예: D:\FastRun)');
      }
      if (Packaging.isMsix && _isUnderAppData(dir)) {
        throw const ConfigReloadException(
            'AppData 아래 폴더는 스토어 앱에서 앱 전용 공간으로 옮겨져 제거할 때 함께 지워집니다. 다른 폴더를 골라 주세요');
      }
      if (store.defaultDir.path.toLowerCase() == dir.toLowerCase()) dir = null;
    }
    if ((dir ?? '').toLowerCase() == (store.customDir ?? '').toLowerCase()) {
      return '이미 이 폴더를 쓰고 있습니다';
    }

    await flushMemo();
    await flushUsage();
    final previous = store.customDir;
    final previousDir = store.dirPath;
    try {
      await store.switchDir(dir);
      if (useExisting) {
        await reloadConfig();
        memoName = null;
        memo = await store.loadMemo();
      } else {
        await _save();
        await store.saveUsage(config);
        await store.copyMemosFrom(previousDir);
        await store.saveMemo(memo, memoName);
      }
    } catch (e) {
      await store.switchDir(previous);
      notifyListeners();
      if (e is ConfigReloadException) rethrow;
      throw ConfigReloadException('설정 폴더를 바꾸지 못했습니다: ${_errorText(e)}');
    }
    notifyListeners();
    final where = dir ?? '기본 위치';
    return useExisting ? '$where 의 설정을 불러왔습니다' : '설정을 $where 에 저장했습니다. 앞으로 이 폴더를 씁니다';
  }

  static bool _isUnderAppData(String dir) {
    final lower = dir.toLowerCase();
    for (final key in ['APPDATA', 'LOCALAPPDATA']) {
      final base = Platform.environment[key]?.toLowerCase();
      if (base != null && (lower == base || lower.startsWith('$base\\'))) return true;
    }
    return false;
  }

  /// 직접 고친 config.yaml 을 다시 읽어 적용한다. 단축키가 바뀌었으면 다시 등록한다.
  /// 파일이 없거나 형식이 틀리면 지금 설정을 그대로 두고 예외 메시지를 던진다.
  /// 반환값은 사용자에게 보여줄 결과 문구.
  Future<String> reloadConfig() async {
    // 아직 저장하지 않은 실행 기록을 먼저 적어야 다시 읽을 때 그대로 이어진다.
    await flushUsage();
    final AppConfig next;
    try {
      next = await store.read();
    } on PathNotFoundException {
      throw const ConfigReloadException('설정 파일이 없습니다');
    } on FormatException catch (e) {
      throw ConfigReloadException('설정 파일 형식이 올바르지 않습니다: ${e.message}');
    } on TypeError {
      throw const ConfigReloadException('설정 파일 형식이 올바르지 않습니다 (값의 종류가 맞지 않음)');
    }

    final previousHotKey = hotKey;
    config = next;
    var message = '설정을 다시 불러왔습니다 (명령어 ${next.commands.length}개)';
    final wanted = _loadHotKey();
    if (!_sameHotKey(wanted, previousHotKey)) {
      await hotKeyManager.unregisterAll();
      if (await _register(wanted)) {
        hotKey = wanted;
        hotKeyError = null;
      } else {
        await _register(previousHotKey);
        message = '설정을 다시 불러왔지만 단축키 ${describeHotKey(wanted)} 는 등록하지 못해 '
            '${describeHotKey(previousHotKey)} 를 계속 씁니다';
      }
    }
    notifyListeners();
    return message;
  }

  static bool _sameHotKey(HotKey a, HotKey b) =>
      a.key == b.key && setEquals(a.modifiers?.toSet() ?? {}, b.modifiers?.toSet() ?? {});

  // ---------------- 창 표시 / 숨김 ----------------

  Future<void> toggle() async {
    if (_visible && await windowManager.isFocused()) {
      await hide();
    } else {
      await show();
    }
  }

  Future<void> show({AppView view = AppView.launcher}) async {
    if (!_visible) countOpen();
    this.view = view;
    runError = null;
    notifyListeners();
    // 숨겨진 창을 띄울 때만 위치를 잡는다 (이미 떠 있으면 그 자리 그대로).
    final placed = _visible ? null : await _placeWindow();
    await windowManager.show();
    await windowManager.focus();
    if (_restoreSizeOnShow case final size?) {
      _restoreSizeOnShow = null;
      await windowManager.setSize(size);
      await _windowCall(WindowPosition.fitToWorkArea);
    }
    if (placed?.dpiChanged ?? false) await _refreshSurface();
    _visible = true;
    _lastShown = DateTime.now();
    showSerial.value++;
  }

  /// 마지막으로 닫힌 위치로. 처음이거나 그 위치가 지금 화면 밖이면(모니터 분리 등) 주 모니터 가운데로.
  Future<PlaceResult?> _placeWindow() async {
    if (config.windowPos case final p?) {
      final r = await _windowCall(() => WindowPosition.restore(p));
      if (r != null && r.ok) return r;
    }
    return _windowCall(WindowPosition.centerOnPrimary);
  }

  /// 배율이 다른 모니터로 옮겨지며 숨긴 상태에서 크기가 바뀌면 화면이 어긋날 수 있어,
  /// 보이는 상태에서 크기를 한 번 다시 맞춘다.
  Future<void> _refreshSurface() async {
    final size = await windowManager.getSize();
    await windowManager.setSize(Size(size.width + 1, size.height));
    await windowManager.setSize(size);
  }

  /// 네이티브 위치 채널 호출. 실패해도(테스트 등) 앱 동작은 계속한다.
  Future<T?> _windowCall<T>(Future<T?> Function() call) async {
    try {
      return await call();
    } catch (e) {
      debugPrint('window position: $e');
      return null;
    }
  }

  Future<void> hide() async {
    if (_memoSaveTimer != null) await flushMemo();
    if (_visible) await _rememberPosition();
    _visible = false;
    view = AppView.launcher;
    await windowManager.hide();
    notifyListeners();
  }

  /// 다이얼로그 때문에 창이 커지며 밀려난 동안에는 원래 위치를 기억한다.
  ScreenPos? _positionBeforeResize;

  Future<void> _rememberPosition() async {
    final pos = _positionBeforeResize ?? await _windowCall(WindowPosition.get);
    if (pos == null || pos == config.windowPos) return;
    config.windowPos = pos;
    _scheduleUsageSave();
  }

  /// 트레이 메뉴 '위치 초기화': 기억한 위치를 지우고 주 모니터 가운데에 띄운다.
  Future<void> resetPosition() async {
    config.windowPos = null;
    _positionBeforeResize = null;
    _scheduleUsageSave();
    if (_visible) {
      final r = await _windowCall(WindowPosition.centerOnPrimary);
      if (r?.dpiChanged ?? false) await _refreshSurface();
      await windowManager.focus();
    } else {
      await show();
    }
  }

  void openSettings() {
    view = AppView.settings;
    notifyListeners();
  }

  void openLauncher() {
    view = AppView.launcher;
    notifyListeners();
    showSerial.value++;
  }

  @override
  void onWindowBlur() {
    // 설정 화면에서는 다른 창(탐색기 등)에서 경로를 복사할 수 있도록 숨기지 않는다.
    if (suppressAutoHide || memoMode || view == AppView.settings) return;
    // show 직후 일시적으로 blur 가 오는 경우 무시.
    if (DateTime.now().difference(_lastShown) < const Duration(milliseconds: 300)) return;
    if (_visible) hide();
  }

  @override
  void onWindowClose() => hide();

  // ---------------- 트레이 ----------------

  Future<void> _initTray() async {
    await trayManager.setIcon('assets/tray_icon.ico');
    await trayManager.setToolTip('FastRun');
    await trayManager.setContextMenu(Menu(items: [
      MenuItem(key: 'show', label: '열기'),
      MenuItem(key: 'settings', label: '설정'),
      MenuItem(key: 'resetPosition', label: '창 위치 초기화'),
      MenuItem.separator(),
      MenuItem(key: 'exit', label: '종료'),
    ]));
  }

  @override
  void onTrayIconMouseDown() => show();

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'show':
        show();
      case 'settings':
        show(view: AppView.settings);
      case 'resetPosition':
        resetPosition();
      case 'exit':
        exitApp();
    }
  }

  /// [body] 가 실행되는 동안(다이얼로그 표시 등) 창을 [size] 로 키웠다가 원래대로 되돌린다.
  /// 화면이 작으면 작업 영역에 맞춰 줄인다. 창이 보이는 상태에서만 크기를 바꾼다
  /// (숨긴 상태에서 바꾸면 렌더 영역이 어긋남).
  Future<T?> withWindowSize<T>(Size size, Future<T?> Function() body) async {
    final original = await windowManager.getSize();
    final display = PlatformDispatcher.instance.displays.firstOrNull;
    var target = size;
    if (display != null) {
      final screen = display.size / display.devicePixelRatio;
      target = Size(
        size.width.clamp(original.width, screen.width - 40),
        size.height.clamp(original.height, screen.height - 80), // 작업 표시줄 여유
      );
    }
    final resize = _visible && target != original;
    if (resize) {
      _positionBeforeResize = await _windowCall(WindowPosition.get);
      await windowManager.setSize(target);
      // 아래쪽으로 커지므로, 화면 밖으로 나가면 작업 영역 안으로 올린다.
      await _windowCall(WindowPosition.fitToWorkArea);
    }
    try {
      return await body();
    } finally {
      final before = _positionBeforeResize;
      if (resize && _visible) {
        await windowManager.setSize(original);
        if (before != null) await _windowCall(() => WindowPosition.set(before));
        _positionBeforeResize = null;
      } else if (resize) {
        // 커진 채로 숨겨졌다: 위치는 hide 가 이미 원래 자리로 저장했고, 크기는 다음 show 에서 되돌린다.
        _restoreSizeOnShow = original;
        _positionBeforeResize = null;
      }
    }
  }

  /// 커진 상태로 숨겨졌다면 다음에 보일 때 원래 크기로 되돌린다.
  Size? _restoreSizeOnShow;

  /// 탐색기에서 설정 파일이 있는 폴더를 열고 파일을 선택해 둔다.
  /// FastRun 창은 항상 위라서 탐색기가 뒤에 가려지므로 먼저 숨긴다.
  /// 설정 파일의 실제 위치 (MSIX 설치본이면 패키지 폴더 안).
  String get configFileRealPath => Packaging.existingRealPath(store.file.path);

  Future<void> revealConfigFile() async {
    // 탐색기는 MSIX 격리 밖에서 실행되므로 실제 저장 위치를 넘겨야 한다.
    // 없는 경로를 주면 탐색기가 '내 문서'를 열어버리므로, 실제로 있는 파일이나 폴더만 넘긴다.
    final path = configFileRealPath;
    await hide();
    if (await File(path).exists()) {
      // '/select,경로' 는 하나의 인수여야 탐색기가 인식한다.
      await Process.start('explorer.exe', ['/select,$path'], mode: ProcessStartMode.detached);
      return;
    }
    var dir = File(path).parent;
    while (!await dir.exists() && dir.parent.path != dir.path) {
      dir = dir.parent;
    }
    await Process.start('explorer.exe', [dir.path], mode: ProcessStartMode.detached);
  }

  Future<void> exitApp() async {
    if (_memoSaveTimer != null) await flushMemo();
    if (_visible) await _rememberPosition();
    await flushUsage();
    await hotKeyManager.unregisterAll();
    await trayManager.destroy();
    exit(0);
  }

  // ---------------- 명령어 ----------------

  Future<void> runCommand(Command c) async {
    try {
      await CommandRunner.run(c);
    } catch (e) {
      runError = '"${c.name}" 실행 실패: ${_errorText(e)}';
      notifyListeners();
      return;
    }
    final i = config.commands.indexWhere((x) => x.id == c.id);
    if (i >= 0) {
      config.commands[i] = c.copyWith(runCount: c.runCount + 1, lastRun: DateTime.now());
      _scheduleUsageSave();
    }
    await hide();
  }

  String _errorText(Object e) => switch (e) {
        FileSystemException(:final message, :final path) => '$message ($path)',
        ProcessException(:final message, :final executable) =>
          message.isEmpty ? executable : '$executable: $message',
        FormatException(:final message) => message,
        _ => e.toString(),
      };

  Future<void> upsertCommand(Command c) async {
    final i = config.commands.indexWhere((x) => x.id == c.id);
    if (i >= 0) {
      config.commands[i] = c;
    } else {
      config.commands.add(c);
    }
    await _save();
    notifyListeners();
  }

  Future<void> deleteCommand(Command c) async {
    config.commands.removeWhere((x) => x.id == c.id);
    await _save();
    notifyListeners();
  }

  /// config.yaml 저장 (명령어·설정을 바꿨을 때만).
  Future<void> _save() async {
    await store.save(config);
  }

  /// 실행 기록·창 위치는 바뀔 때마다 쓰지 않고, 잠시 모았다가 usage.json 에 한 번에 쓴다.
  static const usageSaveDelay = Duration(seconds: 5);
  Timer? _usageTimer;

  void _scheduleUsageSave() {
    _usageTimer?.cancel();
    _usageTimer = Timer(usageSaveDelay, flushUsage);
  }

  /// 저장을 기다리는 실행 기록이 있으면 지금 usage.json 에 쓴다 (종료·다시 불러오기·폴더 변경 전).
  Future<void> flushUsage() async {
    if (_usageTimer == null) return;
    _usageTimer!.cancel();
    _usageTimer = null;
    try {
      await store.saveUsage(config);
    } catch (e) {
      debugPrint('usage save failed: $e');
    }
  }

  /// 숨겨진 창을 띄울 때 호출: 창 연 횟수를 센다.
  @visibleForTesting
  void countOpen() {
    config.openCount++;
    config.openCountSince ??= DateTime.now();
    _scheduleUsageSave();
  }
}

/// HotKey 를 'Ctrl + Space' 형태로 표시.
String describeHotKey(HotKey hk) {
  final parts = <String>[
    for (final m in hk.modifiers ?? const <HotKeyModifier>[])
      switch (m) {
        HotKeyModifier.control => 'Ctrl',
        HotKeyModifier.shift => 'Shift',
        HotKeyModifier.alt => 'Alt',
        HotKeyModifier.meta => 'Win',
        HotKeyModifier.capsLock => 'CapsLock',
        HotKeyModifier.fn => 'Fn',
      },
  ];
  parts.add(physicalKeyName(hk.physicalKey));
  return parts.join(' + ');
}

/// 릴리스 빌드에서는 PhysicalKeyboardKey.debugName 이 null 이라 직접 이름을 만든다.
String physicalKeyName(PhysicalKeyboardKey key) {
  final usage = key.usbHidUsage;
  const page = 0x00070000;
  final code = usage - page;
  if (code >= 0x04 && code <= 0x1d) return String.fromCharCode(0x41 + code - 0x04); // A-Z
  if (code >= 0x1e && code <= 0x26) return '${code - 0x1e + 1}'; // 1-9
  if (code == 0x27) return '0';
  if (code >= 0x3a && code <= 0x45) return 'F${code - 0x3a + 1}'; // F1-F12
  if (code >= 0x68 && code <= 0x73) return 'F${code - 0x68 + 13}'; // F13-F24
  const names = {
    0x28: 'Enter', 0x29: 'Esc', 0x2a: 'Backspace', 0x2b: 'Tab', 0x2c: 'Space',
    0x2d: '-', 0x2e: '=', 0x2f: '[', 0x30: ']', 0x31: r'\', 0x33: ';', 0x34: "'",
    0x35: '`', 0x36: ',', 0x37: '.', 0x38: '/', 0x46: 'PrintScreen', 0x47: 'ScrollLock',
    0x48: 'Pause', 0x49: 'Insert', 0x4a: 'Home', 0x4b: 'PageUp', 0x4c: 'Delete',
    0x4d: 'End', 0x4e: 'PageDown', 0x4f: '→', 0x50: '←', 0x51: '↓', 0x52: '↑',
    0x90: '한/영', 0x91: '한자',
    0xe0: 'Ctrl', 0xe1: 'Shift', 0xe2: 'Alt', 0xe3: 'Win',
    0xe4: 'Ctrl', 0xe5: 'Shift', 0xe6: 'Alt', 0xe7: 'Win',
  };
  if (names[code] case final name?) return name;
  if (code >= 0x59 && code <= 0x61) return 'Num ${code - 0x59 + 1}';
  if (code == 0x62) return 'Num 0';
  return 'Key(0x${usage.toRadixString(16)})';
}

/// 설정 파일을 다시 불러오지 못했을 때. [message] 는 사용자에게 그대로 보여준다.
class ConfigReloadException implements Exception {
  const ConfigReloadException(this.message);
  final String message;

  @override
  String toString() => message;
}
