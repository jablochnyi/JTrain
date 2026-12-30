import 'dart:io';

import 'package:flutter/services.dart';

class ScreenCaptureService {
  static const _channel = MethodChannel('jtrain/screen_capture');

  Future<void> setProtected(bool enabled) async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      await _channel.invokeMethod<void>('setProtected', {'enabled': enabled});
    } on MissingPluginException {
      // Ignored in tests or unsupported platforms.
    } on PlatformException {
      // Ignore platform errors without crashing UI.
    }
  }
}
