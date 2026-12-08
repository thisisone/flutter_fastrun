import 'build_info.dart';
import 'models.dart';

/// 명령어 관리 목록에 붙는 사용 기록: '12회 · 3일 전', 실행한 적이 없으면 '실행한 적 없음'.
String commandUsageText(Command c, {DateTime? now}) {
  if (c.runCount == 0 && c.lastRun == null) return '실행한 적 없음';
  final last = c.lastRun;
  if (last == null) return '${c.runCount}회';
  return '${c.runCount}회 · ${formatAge((now ?? DateTime.now()).difference(last))}';
}

/// 명령어 관리 맨 위 요약: 'FastRun 을 연 횟수 123회 (2026-12-09부터) · 명령어 실행 합계 456회'.
String appUsageText(AppConfig config) {
  final since = config.openCountSince;
  final from = since == null
      ? ''
      : ' (${since.year}-${since.month.toString().padLeft(2, '0')}-${since.day.toString().padLeft(2, '0')}부터)';
  return 'FastRun 을 연 횟수 ${config.openCount}회$from · 명령어 실행 합계 ${config.totalRunCount}회';
}
