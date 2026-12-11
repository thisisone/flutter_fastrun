import 'package:fastrun/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('창 위치는 usage.json 쪽에 저장하고 다시 읽는다 (음수 좌표 = 왼쪽 모니터)', () {
    final c = AppConfig()..windowPos = (x: -1500, y: 200);
    expect(c.toJson().containsKey('windowPos'), isFalse, reason: 'config.yaml 에는 적지 않는다');
    final back = AppConfig()..applyUsage(c.usageJson());
    expect(back.windowPos, (x: -1500, y: 200));
  });

  test('위치가 없으면 null (처음 실행 → 주 모니터 가운데)', () {
    expect((AppConfig()..applyUsage(AppConfig().usageJson())).windowPos, isNull);
    expect(AppConfig().usageJson().containsKey('windowPos'), isFalse);
  });

  test('잘못된 위치 값은 무시', () {
    expect((AppConfig()..applyUsage({'windowPos': 'x'})).windowPos, isNull);
    expect((AppConfig()..applyUsage({'windowPos': [1]})).windowPos, isNull);
  });

  test('예전 config 에 들어 있던 위치도 읽는다 (옮기기용)', () {
    expect(AppConfig.fromJson({'windowPos': [3, 4]}).windowPos, (x: 3, y: 4));
    expect(AppConfig.hasUsageIn({'windowPos': [3, 4]}), isTrue);
    expect(AppConfig.hasUsageIn(AppConfig.defaults().toJson()), isFalse);
  });

  test('명령어 실행 기록은 id 로 이어 붙인다', () {
    final a = Command(name: 'a', type: CommandType.open, target: 'a', runCount: 3, lastRun: DateTime(2026, 12, 1));
    final b = Command(name: 'b', type: CommandType.open, target: 'b');
    final usage = AppConfig(commands: [a, b]).usageJson();
    expect((usage['commands'] as Map).keys, [a.id], reason: '실행한 적 없는 명령어는 적지 않는다');
    expect(a.toJson().containsKey('runCount'), isFalse);

    final back = AppConfig(commands: [
      Command(id: b.id, name: 'b', type: CommandType.open, target: 'b', runCount: 9),
      Command(id: a.id, name: 'a2', type: CommandType.open, target: 'a'),
    ])
      ..applyUsage(usage);
    expect(back.commands.map((c) => (c.name, c.runCount, c.lastRun)), [
      ('b', 0, null),
      ('a2', 3, DateTime(2026, 12, 1)),
    ]);
  });
}
