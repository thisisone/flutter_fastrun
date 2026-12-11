import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'models.dart';
import 'yaml_io.dart';

/// 설정(config.yaml), 실행 기록(usage.json)과 메모(memo.md, memo_이름.md)를 저장한다.
///
/// 기본 위치는 %APPDATA%\com.sidnft\fastrun\ (폴더 이름은 windows/runner/Runner.rc 의
/// CompanyName\ProductName). MSIX 설치본에서는 이 폴더가 패키지에 속해 앱을 제거하면 함께 지워지므로,
/// 사용자가 다른 폴더를 지정할 수 있다. 지정한 폴더는 [locationFile] 에 적어 둔다.
class ConfigStore {
  late File file;

  /// '/memo' 기본 메모 (config.yaml 과 같은 폴더의 memo.md).
  /// 이름 붙인 메모는 같은 폴더의 memo_이름.md ([memoFileFor]).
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
    file = File('$dir${sep}config.yaml');
    memoFile = File('$dir${sep}memo.md');
  }

  /// 실행 기록·창 위치 파일 (config.yaml 과 같은 폴더의 usage.json).
  /// 명령어를 실행할 때마다 바뀌는 값이라 config.yaml 과 나눠서, 직접 고치는 config.yaml 은
  /// 설정을 바꿀 때만 다시 쓴다.
  File get usageFile => File('${file.parent.path}${Platform.pathSeparator}$usageFileName');

  static const usageFileName = 'usage.json';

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
    if (await newConfig.exists() || await File('${dir.path}$sep$fileName').exists()) return false;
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

  /// 이름 붙인 메모 파일 이름의 앞, 뒤.
  static const memoPrefix = 'memo_';
  static const memoExt = '.md';

  /// [name] 메모 파일 (null 이면 기본 메모 memo.md).
  File memoFileFor(String? name) => name == null
      ? memoFile
      : File('${memoFile.parent.path}${Platform.pathSeparator}$memoPrefix$name$memoExt');

  /// 설정 폴더의 이름 붙인 메모(memo_*.md) 이름들, 가나다순.
  List<String> listMemoNames() {
    final dir = memoFile.parent;
    if (!dir.existsSync()) return [];
    final names = <String>[];
    for (final e in dir.listSync(followLinks: false)) {
      if (e is! File) continue;
      final file = e.uri.pathSegments.last;
      final lower = file.toLowerCase();
      if (!lower.startsWith(memoPrefix) || !lower.endsWith(memoExt)) continue;
      final name = file.substring(memoPrefix.length, file.length - memoExt.length);
      if (name.isNotEmpty) names.add(name);
    }
    names.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return names;
  }

  /// 메모 내용 (파일이 없으면 빈 문자열). 메모를 고를 때 바로 보여 주려고 동기로 읽는다.
  String loadMemoSync([String? name]) {
    final f = memoFileFor(name);
    return f.existsSync() ? f.readAsStringSync() : '';
  }

  Future<String> loadMemo([String? name]) async {
    final f = memoFileFor(name);
    return await f.exists() ? await f.readAsString() : '';
  }

  Future<void> saveMemo(String text, [String? name]) async {
    final f = memoFileFor(name);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(text, flush: true);
    await tmp.rename(f.path);
  }

  /// 다른 메모로 바꿀 때 쓴다. 바로 이어서 읽어도 저장한 내용이 보이도록 동기로 쓴다.
  void saveMemoSync(String text, [String? name]) {
    final f = memoFileFor(name);
    final tmp = File('${f.path}.tmp');
    tmp.writeAsStringSync(text, flush: true);
    tmp.renameSync(f.path);
  }

  /// [fromDir] 의 메모 파일(memo.md, memo_*.md)을 지금 폴더로 복사한다 (있으면 덮어씀).
  Future<void> copyMemosFrom(String fromDir) async {
    final dir = Directory(fromDir);
    if (!await dir.exists()) return;
    await for (final e in dir.list(followLinks: false)) {
      if (e is! File) continue;
      final file = e.uri.pathSegments.last;
      final lower = file.toLowerCase();
      final isMemo = lower == 'memo.md' || (lower.startsWith(memoPrefix) && lower.endsWith(memoExt));
      if (isMemo) await e.copy('${memoFile.parent.path}${Platform.pathSeparator}$file');
    }
  }

  /// 설정 파일 이름.
  static const fileName = 'config.yaml';

  /// 예전 형식(config.json). config.yaml 이 없을 때만 읽어서 옮긴다.
  File get _jsonFile => File('${file.parent.path}${Platform.pathSeparator}config.json');

  /// config.yaml 이 없고 예전 config.json 이 있으면 config.yaml 로 옮긴다 (json 은 남겨 둔다).
  Future<void> _migrateJson() async {
    if (await file.exists() || !await _jsonFile.exists()) return;
    final json = jsonDecode(await _jsonFile.readAsString());
    if (json is! Map<String, dynamic>) throw const FormatException('config.json 의 최상위가 { } 객체가 아닙니다');
    final config = AppConfig.fromJson(json);
    // 실행 기록·창 위치는 usage.json 으로 (이미 있으면 그쪽이 최신이라 두고).
    if (!await usageFile.exists()) await saveUsage(config);
    await save(config);
  }

  Future<AppConfig> load() async {
    try {
      await _migrateJson();
    } catch (_) {
      // 예전 파일이 깨져 있으면 새 설정으로 시작한다 (config.json 은 그대로 남는다).
    }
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
    await _migrateJson();
    final map = parseYamlMap(await file.readAsString());
    final config = AppConfig.fromJson(map);
    // 직접 추가하면서 id 를 비워 둔 명령어는 새 id 를 받는다. 다음에도 같은 id 가 되도록 파일에 적는다.
    final missingId = switch (map['commands']) {
      final List list => list.any((e) => e is Map && (e['id']?.toString().trim() ?? '').isEmpty),
      _ => false,
    };
    final repaired = config.repairDuplicateIds() || missingId;
    // 예전 형식은 실행 기록이 config.yaml 안에 있다. usage.json 이 없으면 그 값을 옮겨 적고,
    // config.yaml 에서는 뺀다.
    final legacyUsage = AppConfig.hasUsageIn(map);
    final usage = await _readUsage();
    if (usage != null) {
      config.applyUsage(usage);
    } else if (legacyUsage) {
      await saveUsage(config);
    }
    if (repaired || legacyUsage) await save(config);
    return config;
  }

  /// usage.json 내용. 없거나 깨졌으면 null (실행 기록은 잃어도 되는 값이라 오류로 보지 않는다).
  Future<Map<String, dynamic>?> _readUsage() async {
    try {
      if (!await usageFile.exists()) return null;
      final json = jsonDecode(await usageFile.readAsString());
      return json is Map<String, dynamic> ? json : null;
    } catch (_) {
      return null;
    }
  }

  /// 설정(config.yaml)만 저장한다. 실행 기록은 [saveUsage].
  Future<void> save(AppConfig config) async {
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(toYaml(config.toJson(), header: yamlHeader), flush: true);
    await tmp.rename(file.path);
  }

  /// 실행 기록·창 위치(usage.json)를 저장한다.
  Future<void> saveUsage(AppConfig config) async {
    final tmp = File('${usageFile.path}.tmp');
    await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(config.usageJson()), flush: true);
    await tmp.rename(usageFile.path);
  }

  /// config.yaml 맨 위 안내 주석.
  static const yamlHeader = """# FastRun 설정 파일
# 직접 고친 뒤 설정 화면의 '설정 파일 다시 불러오기'(F5)를 누르면 바로 반영됩니다.
#
# 명령어 추가 예 (commands: 아래에 이어 붙이세요):
#   - name: 메모장
#     type: open          # open: 프로그램·파일·폴더·URL 열기, shell: 명령 실행(콘솔 창)
#     target: notepad.exe
#     keywords: memo      # 검색 별칭 (없어도 됨)
#   - name: IP 확인
#     type: shell
#     target: ipconfig /all
#   - name: 빌드
#     type: shell
#     target: |-          # 명령은 하나만. 길면 | 아래에 여러 줄로 나눠 써도 실행할 때 한 줄로 이어집니다
#       npm run build
#       --prefix D:\\work\\app
#     # 여러 명령을 실행하려면 & 기호를 붙이세요. 예) & pause & exit
#   - name: 다운로드 폴더
#     target: '%USERPROFILE%\\Downloads'   # % · ' · # 등으로 시작하거나 ': ' 가 들어가면 '작은따옴표'로
# args, workingDir, keywords 는 없어도 됩니다. id 는 비워 두면 자동으로 채워집니다.
# 실행 횟수·창 위치는 usage.json 에 따로 저장됩니다.
# 앱에서 명령어나 설정을 바꾸면 이 파일을 다시 쓰므로, 그때 직접 단 주석은 남지 않습니다.

""";
}
