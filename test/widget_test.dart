import 'package:flutter_test/flutter_test.dart';
import 'package:jtrain_v2/core/theme/mono_theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('monochrome themes configure light and dark brightness', () {
    final light = MonoTheme.light();
    final dark = MonoTheme.dark();
    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(light.scaffoldBackgroundColor, const Color(0xFFFFFFFF));
    expect(dark.scaffoldBackgroundColor, const Color(0xFF0A0A0A));
  });
}
