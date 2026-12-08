import 'dart:io';

/// MSIX 패키지로 설치되어 실행 중인지와, 그때 달라지는 경로 처리.
///
/// MSIX 앱은 C:\Program Files\WindowsApps\<이름>_<버전>_<아키텍처>_<리소스>_<게시자ID>\ 에 설치되고,
/// %APPDATA% 에 쓴 파일은 실제로 %LOCALAPPDATA%\Packages\<이름>_<게시자ID>\LocalCache\Roaming\ 에 저장된다.
class Packaging {
  static final String _exe = Platform.resolvedExecutable;

  /// MSIX(스토어) 설치본이면 true.
  static bool get isMsix => debugIsMsix ?? isMsixPath(_exe);

  /// 테스트·스크린샷용으로 MSIX 여부를 강제로 지정한다.
  static bool? debugIsMsix;

  static bool isMsixPath(String exePath) => exePath.toLowerCase().contains(r'\windowsapps\');

  /// 설치 폴더 이름에서 패키지 패밀리 이름(<이름>_<게시자ID>)을 구한다.
  static String? familyNameFromExe(String exePath) {
    final parts = exePath.split(RegExp(r'[\\/]'));
    final i = parts.indexWhere((p) => p.toLowerCase() == 'windowsapps');
    if (i < 0 || i + 1 >= parts.length) return null;
    final segs = parts[i + 1].split('_');
    if (segs.length < 5) return null;
    return '${segs.first}_${segs.last}';
  }

  /// 탐색기로 열 때 쓸 실제 경로.
  ///
  /// MSIX 에서 %APPDATA% 에 새로 만든 파일은 패키지 폴더(LocalCache)로 옮겨 저장되지만,
  /// 패키지를 설치하기 전부터 있던 파일(예: 일반 exe 버전이 먼저 만든 설정)은 원래 자리에서 그대로 쓰인다.
  /// 그래서 두 후보 중 실제로 있는 쪽을 고른다. 둘 다 없으면 패키지 쪽 경로.
  static String existingRealPath(String path, {String? exePath, Map<String, String>? env}) {
    final mapped = realPath(path, exePath: exePath, env: env);
    if (mapped == path || File(mapped).existsSync()) return mapped;
    if (File(path).existsSync()) return path;
    return mapped;
  }

  /// MSIX 에서 %APPDATA% 아래 경로를 패키지 폴더(LocalCache) 쪽 경로로 바꾼다 (존재 여부는 보지 않음).
  static String realPath(String path, {String? exePath, Map<String, String>? env}) {
    exePath ??= _exe;
    env ??= Platform.environment;
    if (!isMsixPath(exePath)) return path;
    final family = familyNameFromExe(exePath);
    final appData = env['APPDATA'];
    final localAppData = env['LOCALAPPDATA'];
    if (family == null || appData == null || localAppData == null) return path;
    if (!path.toLowerCase().startsWith(appData.toLowerCase())) return path;
    final rest = path.substring(appData.length);
    return '$localAppData\\Packages\\$family\\LocalCache\\Roaming$rest';
  }
}
