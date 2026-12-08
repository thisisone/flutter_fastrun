import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'models.dart';

/// 설정(config.json)과 메모(memo.txt)를 저장한다.
///
/// 기본 위치는 %APPDATA%\com.sidnft\fastrun\ (폴더 이름은 windows/runner/Runner.rc 의
/// CompanyName\ProductName). MSIX 설치본에서는 이 폴더가 패키지에 속해 앱을 제거하면 함께 지워지므로,
/// 사용자가 다른 폴더를 지정할 수 있다. 지정한 폴더는 [locationFile] 에 적어 둔다.
class ConfigStore {
  late File file;

  /// '/memo' 메모 내용 (config.json 과 같은 폴더의 memo.txt).
  late File memoFile;

  /// 기본 저장 폴더 (path_provider 의 앱 지원 폴더).
  late Directory defaultDir;

  /// 사용자가 지정한 폴더를 쓰는 중이면 그 경로, 기본 위치면 null.
  String? customDir;

  /// 지정한 폴더를 찾을 수 없어 기본 위치로 시작했을 때의 안내 문구.
  String? locationWarning;

  /// 지정한 폴더 기록 파일 (기본은 [locationFile], 테스트에서 바꿔 쓴다).
  File location = locationFile();

  /// 지금 설정 파일이 있는 폴더.
  String get dirPath => file.parent.path;

  /// 지정한 설정 폴더를 적어 두는 파일: %USERPROFILE%\.fastrun\config_dir.txt
  ///
  /// %APPDATA% 는 MSIX 에서 패키지 폴더로 옮겨져 제거할 때 지워지지만, 사용자 폴더 바로 아래는
  /// 옮겨지지 않는다. 그래서 일반 exe·테스트 MSIX·스토어 설치본이 모두 같은 기록을 보고,
  /// 앱을 지웠다 다시 설치해도 지정한 폴더가 유지된다.
  static File locationFile({Map<String, String>? env}) {
    final home = (env ?? Platform.environment)['USERPROFILE'] ?? '.';
    return File('$home\\.fastrun\\config_dir.txt');
  }

  /// [location] 에 적힌 폴더 경로. 없거나 비었으면 null.
  static Future<String?> readLocation(File location) async {
    try {
      if (!await location.exists()) return null;
      final path = (await location.readAsString()).trim();
      return path.isEmpty ? null : path;
    } catch (_) {
      return null;
    }
  }

  void _useDir(String dir) {
    final sep = Platform.pathSeparator;
    file = File('$dir${sep}config.json');
    memoFile = File('$dir${sep}memo.txt');
    _syncedAt = null;
  }

  /// 마지막으로 읽거나 쓴 때의 파일 수정 시각. 그 뒤에 바뀌었으면 누가 직접 고친 것.
  DateTime? _syncedAt;

  Future<void> _markSynced() async {
    try {
      _syncedAt = await file.lastModified();
    } catch (_) {
      _syncedAt = null;
    }
  }

  /// 마지막으로 읽거나 쓴 뒤에 파일이 앱 밖에서 바뀌었으면 true (직접 편집 중).
  Future<bool> changedOutside() async {
    final synced = _syncedAt;
    if (synced == null || !await file.exists()) return false;
    return await file.lastModified() != synced;
  }

  /// 예전 저장 폴더 이름 (회사 이름이 com.minu 였던 버전).
  static const legacyCompany = 'com.minu';

  Future<void> init() async {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    defaultDir = dir;
    _useDir(dir.path);
    try {
      await migrateLegacy(dir);
    } catch (_) {
      // 옮기지 못해도 새 설정으로 시작한다.
    }
    await applyLocation();
  }

  /// [location] 에 적힌 폴더가 있으면 그 폴더를 쓴다. 적혀 있는데 폴더가 없으면
  /// (외장 드라이브 분리 등) 기본 위치로 시작하고 [locationWarning] 을 남긴다. 기록은 지우지 않는다.
  Future<void> applyLocation() async {
    final custom = await readLocation(location);
    if (custom == null) return;
    if (await Directory(custom).exists()) {
      customDir = custom;
      _useDir(custom);
    } else {
      locationWarning = '지정한 설정 폴더($custom)를 찾을 수 없어 기본 위치를 쓰고 있습니다';
    }
  }

  /// 설정 폴더를 [dir] 로 바꾼다 (null 이면 기본 위치). [location] 기록도 함께 고친다.
  /// 파일을 옮기거나 저장하지는 않는다 (AppController.changeConfigDir 가 한다).
  Future<void> switchDir(String? dir) async {
    if (dir == null) {
      if (await location.exists()) await location.delete();
      customDir = null;
      _useDir(defaultDir.path);
    } else {
      await Directory(dir).create(recursive: true);
      await location.parent.create(recursive: true);
      await location.writeAsString(dir, flush: true);
      customDir = dir;
      _useDir(dir);
    }
    locationWarning = null;
  }

  /// 새 폴더에 설정이 아직 없고 예전 폴더(%APPDATA%\com.minu\fastrun)에 있으면 복사해 온다.
  /// 예전 파일은 지우지 않는다 (이전 버전으로 되돌려도 쓸 수 있게). 복사했으면 true.
  static Future<bool> migrateLegacy(Directory dir) async {
    final sep = Platform.pathSeparator;
    final newConfig = File('${dir.path}${sep}config.json');
    if (await newConfig.exists()) return false;
    final product = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
    final legacyDir = Directory('${dir.parent.parent.path}$sep$legacyCompany$sep$product');
    if (legacyDir.path == dir.path) return false;
    final oldConfig = File('${legacyDir.path}${sep}config.json');
    if (!await oldConfig.exists()) return false;
    final oldMemo = File('${legacyDir.path}${sep}memo.txt');
    if (await oldMemo.exists()) await oldMemo.copy('${dir.path}${sep}memo.txt');
    await oldConfig.copy(newConfig.path);
    return true;
  }

  Future<String> loadMemo() async =>
      await memoFile.exists() ? await memoFile.readAsString() : '';

  Future<void> saveMemo(String text) async {
    final tmp = File('${memoFile.path}.tmp');
    await tmp.writeAsString(text, flush: true);
    await tmp.rename(memoFile.path);
  }

  Future<AppConfig> load() async {
    if (!await file.exists()) {
      final config = AppConfig.defaults();
      await save(config);
      return config;
    }
    try {
      return await read();
    } catch (_) {
      // 손상된 파일은 백업해두고 새로 시작한다.
      final backup = '${file.path}.broken-${DateTime.now().millisecondsSinceEpoch}';
      await file.copy(backup);
      return AppConfig.defaults();
    }
  }

  /// 파일을 읽어 해석한다. 없거나 형식이 틀리면 예외를 던지고 아무것도 바꾸지 않는다
  /// (직접 고친 파일을 다시 불러올 때, 잘못 고쳤다고 기본값으로 덮어쓰지 않도록).
  Future<AppConfig> read() async {
    final json = jsonDecode(await file.readAsString());
    if (json is! Map<String, dynamic>) {
      throw const FormatException('최상위가 { } 객체가 아닙니다');
    }
    final config = AppConfig.fromJson(json);
    await _markSynced();
    if (config.repairDuplicateIds()) await save(config);
    return config;
  }

  Future<void> save(AppConfig config) async {
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(
      const JsonEncoder.withIndent('  ').convert(config.toJson()),
      flush: true,
    );
    await tmp.rename(file.path);
    await _markSynced();
  }
}
