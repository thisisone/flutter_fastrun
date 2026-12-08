import 'package:fastrun/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('창 위치를 저장하고 다시 읽는다 (음수 좌표 = 왼쪽 모니터)', () {
    final c = AppConfig()..windowPos = (x: -1500, y: 200);
    final back = AppConfig.fromJson(c.toJson());
    expect(back.windowPos, (x: -1500, y: 200));
  });

  test('위치가 없으면 null (처음 실행 → 주 모니터 가운데)', () {
    expect(AppConfig.fromJson(AppConfig().toJson()).windowPos, isNull);
    expect(AppConfig().toJson().containsKey('windowPos'), isFalse);
  });

  test('잘못된 위치 값은 무시', () {
    expect(AppConfig.fromJson({'windowPos': 'x'}).windowPos, isNull);
    expect(AppConfig.fromJson({'windowPos': [1]}).windowPos, isNull);
  });
}
