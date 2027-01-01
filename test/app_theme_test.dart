import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rescripto/core/app_theme.dart';

void main() {
  for (final (theme, icons) in [
    (AppTheme.light(), Brightness.dark),
    (AppTheme.dark(), Brightness.light),
  ]) {
    testWidgets('status bar icons are visible in the ${theme.brightness.name} theme', (tester) async {
      await tester.pumpWidget(
        MaterialApp(theme: theme, home: Scaffold(appBar: AppBar())),
      );
      final style = SystemChrome.latestStyle;
      expect(style?.statusBarIconBrightness, icons);
      expect(style?.systemNavigationBarIconBrightness, icons);
      expect(style?.systemNavigationBarContrastEnforced, isFalse);
    });
  }
}
