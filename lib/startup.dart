import 'package:flutter/services.dart';

import 'packaging.dart';
import 'runner.dart';

/// 윈도우 시작 시 자동 실행 상태.
enum StartupState {
  off,
  on,

  /// 사용자가 Windows 설정(시작 프로그램)에서 껐다. 앱에서는 다시 켤 수 없다.
  blockedByUser,

  /// 조직 정책으로 꺼져 있다.
  blockedByPolicy,

  /// 조직 정책으로 켜져 있다 (끌 수 없음).
  forcedOnByPolicy;

  bool get isOn => this == on || this == forcedOnByPolicy;

  /// 앱의 스위치로 바꿀 수 있는 상태인지.
  bool get canToggle => this == on || this == off;

  static StartupState parse(String? s) => switch (s) {
        'enabled' => on,
        'disabledByUser' => blockedByUser,
        'disabledByPolicy' => blockedByPolicy,
        'enabledByPolicy' => forcedOnByPolicy,
        _ => off,
      };
}

/// 자동 실행 켜기/끄기.
///
/// - MSIX(스토어) 설치본: 패키지 시작 작업(StartupTask). 매니페스트에서는 꺼진 채로 설치되고,
///   설정에서 켜면 그때 등록된다. 네이티브 쪽은 windows/runner/startup_task.cpp.
/// - 일반 설치본: HKCU Run 레지스트리.
class LaunchAtStartup {
  static const _channel = MethodChannel('fastrun/startup');

  static Future<StartupState> get() async {
    if (Packaging.isMsix) {
      return StartupState.parse(await _channel.invokeMethod<String>('getState'));
    }
    return await CommandRunner.isLaunchAtStartup() ? StartupState.on : StartupState.off;
  }

  /// 바꾼 뒤의 실제 상태를 돌려준다. (사용자가 Windows 설정에서 꺼 둔 경우 켜지지 않을 수 있다.)
  static Future<StartupState> set(bool enable) async {
    if (Packaging.isMsix) {
      return StartupState.parse(await _channel.invokeMethod<String>(enable ? 'enable' : 'disable'));
    }
    await CommandRunner.setLaunchAtStartup(enable);
    return enable ? StartupState.on : StartupState.off;
  }
}
