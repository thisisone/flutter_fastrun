import 'package:flutter/services.dart';

typedef ScreenPos = ({int x, int y});

/// 창 위치 (화면 픽셀 기준). 네이티브 쪽은 windows/runner/window_position.cpp.
///
/// window_manager 의 위치 API 는 논리 좌표라 배율이 다른 모니터 사이에서 어긋나므로,
/// 위치 저장·복원은 실제 화면 픽셀로 직접 처리한다.
class WindowPosition {
  static const _channel = MethodChannel('fastrun/window');

  static Future<ScreenPos?> get() async {
    final r = await _channel.invokeListMethod<int>('getPosition');
    if (r == null || r.length != 2) return null;
    return (x: r[0], y: r[1]);
  }

  /// 저장해 둔 위치로 옮긴다. 그 위치가 지금 어떤 모니터에도 보이지 않으면 옮기지 않고 ok=false.
  static Future<PlaceResult> restore(ScreenPos p) =>
      _place('restore', {'x': p.x, 'y': p.y});

  static Future<PlaceResult> set(ScreenPos p) =>
      _place('setPosition', {'x': p.x, 'y': p.y});

  /// 주 모니터(첫 번째 모니터) 작업 영역 가운데로.
  static Future<PlaceResult> centerOnPrimary() => _place('centerOnPrimary');

  /// 마우스 왼쪽 버튼이 눌린 상태에서 호출하면, 버튼을 뗄 때까지 마우스를 따라 창이 움직인다.
  static Future<void> startDrag() => _channel.invokeMethod<void>('startDrag');

  /// 창이 모니터 밖으로 삐져나가면 작업 영역 안으로 밀어 넣는다.
  static Future<void> fitToWorkArea() => _channel.invokeMethod<void>('fitToWorkArea');

  static Future<PlaceResult> _place(String method, [Object? args]) async {
    final r = await _channel.invokeMapMethod<String, Object?>(method, args);
    return PlaceResult(
      ok: r?['ok'] == true,
      dpiChanged: r?['dpiChanged'] == true,
    );
  }
}

class PlaceResult {
  const PlaceResult({required this.ok, required this.dpiChanged});

  final bool ok;

  /// 배율이 다른 모니터로 옮겨져 창 크기가 바뀌었는지.
  final bool dpiChanged;
}
