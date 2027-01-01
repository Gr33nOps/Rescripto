import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rescripto/models/processing_mode.dart';

import 'support/app_harness.dart';

void main() {
  late AppHarness harness;
  final banner = find.text('Add a cloud provider');
  final draft = find.byType(TextField).first;

  setUp(() async {
    harness = await AppHarness.create(mode: ProcessingMode.cloud);
  });
  tearDown(() => harness.dispose());

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(harness.app);
    await AppHarness.settle(tester);
  }

  testWidgets('the setup banner goes away once a provider is added', (
    tester,
  ) async {
    await start(tester);
    expect(banner, findsOneWidget);

    await tester.runAsync(harness.addProvider);
    await AppHarness.settle(tester);
    expect(banner, findsNothing);
  });

  testWidgets('the draft keeps focus when the setup banner goes away', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(draft);
    await tester.pump();
    tester.testTextInput.enterText('h');
    await tester.pump();

    await tester.runAsync(harness.addProvider);
    await AppHarness.settle(tester);

    final field = tester.state<EditableTextState>(
      find.descendant(of: draft, matching: find.byType(EditableText)),
    );
    expect(field.widget.focusNode.hasFocus, isTrue);
    tester.testTextInput.enterText('hello there');
    await tester.pump();
    expect(find.text('hello there'), findsOneWidget);
  });

  testWidgets('the keyboard stays away after a rewrite when a sheet closes', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(draft);
    await tester.pump();
    tester.testTextInput.enterText('hello there');
    await tester.pump();

    await tester.tap(find.text('Rewrite').first);
    await AppHarness.settle(tester);
    await tester.tap(find.byTooltip('All tones'));
    await AppHarness.settle(tester);
    expect(find.text('Tone'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await AppHarness.settle(tester);
    expect(find.text('Tone'), findsNothing);

    final field = tester.state<EditableTextState>(
      find.descendant(of: draft, matching: find.byType(EditableText)),
    );
    expect(field.widget.focusNode.hasFocus, isFalse);
  });
}
