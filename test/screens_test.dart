import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rescripto/models/history_entry.dart';
import 'package:rescripto/models/processing_mode.dart';
import 'package:rescripto/models/rewrite_output.dart';
import 'package:rescripto/models/rewrite_request.dart';
import 'package:rescripto/models/rewrite_result.dart';
import 'package:rescripto/models/ui_mode.dart';
import 'package:rescripto/models/workflow_definition.dart';
import 'package:rescripto/screens/authoring/audience_editor_screen.dart';
import 'package:rescripto/screens/authoring/tone_editor_screen.dart';
import 'package:rescripto/screens/authoring/workflow_editor_screen.dart';
import 'package:rescripto/screens/history_detail_screen.dart';
import 'package:rescripto/screens/home_shell.dart';
import 'package:rescripto/screens/onboarding_screen.dart';
import 'package:rescripto/screens/provider_edit_screen.dart';
import 'package:rescripto/screens/workflow_run_screen.dart';
import 'package:rescripto/state/rewrite_controller.dart';
import 'package:rescripto/widgets/result_view.dart';

import 'support/app_harness.dart';

/// Opens every screen in light and dark, at the normal text size on an
/// ordinary phone and at double size on a narrow one. An overflow fails the
/// test.
///
/// Set `SCREENS_DIR` to also save a picture of each.
void main() {
  final out = Platform.environment['SCREENS_DIR'];
  setUpAll(() async {
    if (out != null) Directory(out).createSync(recursive: true);
    // The default test font draws every letter as a full-width block, so
    // nothing would be measured at its real size. `flutter test` sets
    // FLUTTER_ROOT.
    final fonts = Directory(
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts',
    );
    Future<void> load(String family, List<String> files) async {
      final loader = FontLoader(family);
      for (final file in files) {
        final bytes = File('${fonts.path}/$file').readAsBytesSync();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
      }
      await loader.load();
    }

    await load('Roboto', [
      'Roboto-Regular.ttf',
      'Roboto-Medium.ttf',
      'Roboto-Bold.ttf',
    ]);
    await load('MaterialIcons', ['MaterialIcons-Regular.otf']);
  });

  for (final (name, theme, size, scale) in [
    ('light', 'light', const Size(393, 851), 1.0),
    ('dark', 'dark', const Size(393, 851), 1.0),
    ('large_text', 'light', const Size(320, 640), 2.0),
  ]) {
    testWidgets('every screen fits: $name', (tester) async {
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = size * 2;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      Future<void> shot(String screen) async {
        await AppHarness.settle(tester);
        expect(tester.takeException(), isNull, reason: '$name / $screen');
        if (out == null) return;
        final view = tester.binding.renderViews.first;
        final layer = view.debugLayer! as OffsetLayer;
        await tester.runAsync(() async {
          final image = await layer.toImage(view.paintBounds);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File(
            '$out/${name}_$screen.png',
          ).writeAsBytesSync(png!.buffer.asUint8List());
        });
      }

      // First launch.
      final fresh = (await tester.runAsync(
        () => AppHarness.create(onboarded: false, theme: theme),
      ))!;
      await tester.pumpWidget(fresh.app);
      await shot('onboarding');
      await tester.scrollUntilVisible(
        find.text('Cloud'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Cloud'));
      await shot('onboarding_cloud');
      expect(find.byType(OnboardingScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(fresh.dispose);

      // In use.
      final harness = (await tester.runAsync(
        () => AppHarness.create(
          mode: ProcessingMode.cloud,
          uiMode: UiMode.pro,
          theme: theme,
        ),
      ))!;
      await tester.pumpWidget(harness.app);
      await shot('rewrite_setup');
      await tester.runAsync(harness.addProvider);

      final shell = tester.element(find.byType(HomeShell));
      final rewrite = shell.read<RewriteController>();
      const draft =
          'hey sorry i cant make it tmrw, something came up at home. can we '
          'do thursday instead?';
      rewrite.setSource(draft);
      await shot('rewrite');

      final navigator = Navigator.of(shell);
      Future<void> page(String screen, Widget child) async {
        navigator.push(MaterialPageRoute<void>(builder: (_) => child));
        await shot(screen);
        navigator.pop();
        await AppHarness.settle(tester);
      }

      Future<void> tapId(String id) async {
        await tester.tap(find.bySemanticsIdentifier(id));
        await AppHarness.settle(tester);
      }

      for (final (id, name) in [
        ('tone_selector_all', 'tones_sheet'),
        ('rewrite_options', 'options_sheet'),
      ]) {
        await tester.ensureVisible(find.bySemanticsIdentifier(id));
        await tapId(id);
        await shot(name);
        navigator.pop();
        await AppHarness.settle(tester);
      }

      await page(
        'result',
        Scaffold(
          appBar: AppBar(title: const Text('Result')),
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: ResultView(
              result: RewriteResult(
                request: const RewriteRequest(
                  sourceText: draft,
                  toneId: 'professional',
                  intensity: RewriteIntensity.moderate,
                  length: RewriteLength.same,
                ),
                outputs: const [
                  RewriteOutput(
                    text:
                        'I’m sorry, but I can’t make it tomorrow because '
                        'something has come up at home. Could we meet on '
                        'Friday at 3 instead?',
                  ),
                  RewriteOutput(text: 'Second'),
                  RewriteOutput(text: 'Third'),
                ],
              ),
            ),
          ),
        ),
      );

      for (final tab in ['history', 'models', 'settings']) {
        await tapId('nav_$tab');
        await shot(tab);
      }
      await tester.drag(find.byType(ListView).last, const Offset(0, -700));
      await shot('settings_2');
      await tester.drag(find.byType(ListView).last, const Offset(0, -3000));
      await shot('settings_3');

      for (final route in [
        'privacy',
        'network-log',
        'providers',
        'tones',
        'audiences',
        'workflows',
        'backup',
        'sync',
        'advanced',
      ]) {
        navigator.pushNamed('/$route');
        await shot(route);
        navigator.pop();
        await AppHarness.settle(tester);
      }

      final entry = HistoryEntry(
        id: 1,
        original: draft,
        rewritten:
            'I’m sorry, but I can’t make it tomorrow. Could we do Thursday '
            'instead?',
        toneId: 'professional',
        intensityLabel: 'Moderate',
        lengthLabel: 'Same',
        createdAt: DateTime(2027, 1, 1, 9, 30),
      );
      final workflow = WorkflowDefinition(
        id: 'w',
        name: 'Polish and shorten',
        steps: const [],
        createdAt: DateTime(2027),
        updatedAt: DateTime(2027),
      );
      await page('history_detail', HistoryDetailScreen(entry: entry));
      await page('tone_editor', const ToneEditorScreen());
      await page('audience_editor', const AudienceEditorScreen());
      await page('workflow_editor', const WorkflowEditorScreen());
      await page('workflow_run', WorkflowRunScreen(workflow: workflow));
      await page('provider_edit', const ProviderEditScreen(presetId: 'groq'));

      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(harness.dispose);
    });
  }
}
