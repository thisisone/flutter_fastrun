import 'package:fastrun/models.dart';
import 'package:fastrun/usage_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 9, 12);
  Command cmd({int count = 0, DateTime? last}) =>
      Command(name: 'x', type: CommandType.open, target: 'x', runCount: count, lastRun: last);

  test('명령어 사용 기록', () {
    expect(commandUsageText(cmd(), now: now), '실행한 적 없음');
    expect(commandUsageText(cmd(count: 12, last: now.subtract(const Duration(days: 3))), now: now), '12회 · 3일 전');
    expect(commandUsageText(cmd(count: 1, last: now), now: now), '1회 · 방금 전');
  });

  test('앱 사용 요약', () {
    final config = AppConfig(commands: [cmd(count: 3), cmd(count: 4)])
      ..openCount = 15
      ..openCountSince = DateTime(2026, 12, 9);
    expect(appUsageText(config), 'FastRun 을 연 횟수 15회 · 명령어 실행 합계 7회');
    expect(appUsageText(AppConfig()), 'FastRun 을 연 횟수 0회 · 명령어 실행 합계 0회');
  });

  test('횟수가 usage.json 에 저장된다', () {
    final config = AppConfig()
      ..openCount = 5
      ..openCountSince = DateTime(2026, 12, 9);
    expect(config.toJson().containsKey('openCount'), isFalse);
    final back = AppConfig()..applyUsage(config.usageJson());
    expect(back.openCount, 5);
    expect(back.openCountSince, DateTime(2026, 12, 9));
    expect(AppConfig.fromJson({}).openCount, 0);
  });
}
