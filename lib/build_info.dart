import 'builddate.dart' as build;
import 'version.dart' as ver;

/// 앱 버전 (lib/version.dart, make_ver 가 생성).
String get appVersion => ver.DisplayVersion;

/// 빌드 시각 (lib/builddate.dart, make_build_date 가 생성). 읽을 수 없으면 null.
DateTime? get buildTime => DateTime.tryParse(build.buildDate.trim());

/// 설정 화면 하단 표시: '버전 1.0.2 · 빌드 2026-12-08 23:19 (3시간 전)'.
String buildInfoText({DateTime? now}) {
  final t = buildTime;
  if (t == null) return '버전 $appVersion';
  final stamp = '${t.year}-${_pad2(t.month)}-${_pad2(t.day)} ${_pad2(t.hour)}:${_pad2(t.minute)}';
  return '버전 $appVersion · 빌드 $stamp (${formatAge((now ?? DateTime.now()).difference(t))})';
}

/// 경과 시간을 '방금 전', '5분 전', '3시간 전', '2일 전', '4개월 전', '1년 전' 으로.
String formatAge(Duration d) {
  if (d.isNegative || d.inMinutes < 1) return '방금 전';
  if (d.inHours < 1) return '${d.inMinutes}분 전';
  if (d.inDays < 1) return '${d.inHours}시간 전';
  if (d.inDays < 30) return '${d.inDays}일 전';
  if (d.inDays < 365) return '${d.inDays ~/ 30}개월 전';
  return '${d.inDays ~/ 365}년 전';
}

String _pad2(int n) => n.toString().padLeft(2, '0');
