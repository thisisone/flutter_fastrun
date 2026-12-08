import 'package:flutter/services.dart';

/// Windows 폴더 선택 창 (windows/runner/folder_picker.cpp, 채널 fastrun/dialog).
class FolderPicker {
  static const _channel = MethodChannel('fastrun/dialog');

  /// 고른 폴더 경로. 취소하면 null.
  static Future<String?> pick({String? initialDir}) =>
      _channel.invokeMethod<String>('pickFolder', initialDir);
}
