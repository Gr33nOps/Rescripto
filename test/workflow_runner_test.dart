import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rescripto/engine/active_request_registry.dart';
import 'package:rescripto/engine/engine_exception.dart';
import 'package:rescripto/engine/engine_registry.dart';
import 'package:rescripto/engine/engine_target.dart';
import 'package:rescripto/engine/workflow_runner.dart';
import 'package:rescripto/models/rewrite_output.dart';
import 'package:rescripto/models/rewrite_request.dart';
import 'package:rescripto/models/workflow_definition.dart';
import 'package:rescripto/models/workflow_step.dart';
import 'package:rescripto/services/config_store.dart';
import 'package:rescripto/services/db/app_database.dart';
import 'package:rescripto/services/storage_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/fake_rewrite_engine.dart';

void main() {
  late Directory tempDir;
  late AppDatabase database;
  late StorageService storage;
  late ConfigStore configStore;
  late FakeRewriteEngine localEngine;
  late FakeRewriteEngine cloudEngine;
  late ActiveRequestRegistry activeRequests;
  late WorkflowRunner runner;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('rescripto_workflow_runner');
    database = AppDatabase(path: '${tempDir.path}${Platform.pathSeparator}test.db');
    storage = StorageService(database);
    configStore = ConfigStore(database);
    await configStore.load();
    localEngine = FakeRewriteEngine(id: 'local.llama');
    cloudEngine = FakeRewriteEngine(id: 'cloud.openaiCompatible');
    activeRequests = ActiveRequestRegistry();
    runner = WorkflowRunner(
      registry: EngineRegistry([localEngine, cloudEngine]),
      configStore: configStore,
      storage: storage,
      activeRequests: activeRequests,
    );
  });

  tearDown(() async {
    await database.close();
    tempDir.deleteSync(recursive: true);
  });

  WorkflowDefinition twoStepWorkflow() {
    final now = DateTime.now();
    return WorkflowDefinition(
      id: 'workflow_1',
      name: 'Polish then formalize',
      steps: const [
        WorkflowStep(
          id: 'step_1',
          toneId: 'casual',
          intensity: RewriteIntensity.light,
          length: RewriteLength.same,
          target: EngineTarget(engineId: 'local.llama', modelRef: 'gemma'),
        ),
        WorkflowStep(
          id: 'step_2',
          toneId: 'professional',
          intensity: RewriteIntensity.full,
          length: RewriteLength.longer,
          target: EngineTarget(
            engineId: 'cloud.openaiCompatible',
            modelRef: 'gpt-4o',
            providerId: 'openai',
          ),
        ),
      ],
      createdAt: now,
      updatedAt: now,
    );
  }

  WorkflowDefinition oneStepWorkflow({
    RewriteIntensity intensity = RewriteIntensity.light,
  }) {
    final now = DateTime.now();
    return WorkflowDefinition(
      id: 'workflow_solo',
      name: 'Polish',
      steps: [
        WorkflowStep(
          id: 'step_1',
          toneId: 'casual',
          intensity: intensity,
          length: RewriteLength.same,
          target: EngineTarget(engineId: 'local.llama', modelRef: 'gemma'),
        ),
      ],
      createdAt: now,
      updatedAt: now,
    );
  }

  group('WorkflowRunner.run', () {
    test('uses compact English prompt for a confident local step', () async {
      final future = runner.run(
        oneStepWorkflow(intensity: RewriteIntensity.full),
        'Hey sorry I cannot make the meeting on Tuesday at 3pm, '
        'can we move it to Thursday 10am? I will bring the 12 reports from Maria',
      );
      await Future<void>.delayed(Duration.zero);
      expect(localEngine.lastRequest!.prompt.system, contains('Rewrite the entire English draft'));
      localEngine.lastHandle!.complete(
        const RewriteOutput(text: 'I cannot attend the meeting on Tuesday at 3pm. Could we reschedule it for Thursday 10am? I will bring the 12 reports from Maria.'),
      );
      await future;
    });

    test('discards a translated local step before it reaches history', () async {
      final future = runner.run(
        oneStepWorkflow(),
        'hallo, ich komm morgen nicht ins buero weil mein zug ausfaellt, '
        'bin ab 13 uhr online',
      );
      await Future<void>.delayed(Duration.zero);
      localEngine.lastHandle!.complete(
        const RewriteOutput(
          text: 'Hello, I cannot come to the office tomorrow because my '
              'train is cancelled. I will be online at 13:00.',
        ),
      );

      await expectLater(future, throwsA(isA<RewriteFidelityException>()));
      expect(await storage.getHistory(), isEmpty);
    });

    test('feeds step N\'s output as step N+1\'s input, in order', () async {
      final future = runner.run(twoStepWorkflow(), 'rough draft');

      await Future<void>.delayed(Duration.zero);
      expect(runner.isRunning, isTrue);
      expect(runner.currentStepIndex, 0);
      localEngine.lastHandle!.complete(const RewriteOutput(text: 'polished draft'));

      await Future<void>.delayed(Duration.zero);
      expect(runner.currentStepIndex, 1);
      // Fenced by PromptBuilder — see its `textStart` doc — so this asserts
      // the text was carried over, not the exact wrapper around it.
      expect(cloudEngine.lastRequest!.prompt.user, contains('polished draft'));
      cloudEngine.lastHandle!.complete(const RewriteOutput(text: 'Formal Polished Draft.'));

      final result = await future;

      expect(result, 'Formal Polished Draft.');
      expect(runner.stepOutputs, ['polished draft', 'Formal Polished Draft.']);
      expect(runner.isRunning, isFalse);
    });

    test('saves only the final output to history, tagged with the last step', () async {
      final future = runner.run(twoStepWorkflow(), 'rough draft');
      await Future<void>.delayed(Duration.zero);
      localEngine.lastHandle!.complete(const RewriteOutput(text: 'polished draft'));
      await Future<void>.delayed(Duration.zero);
      cloudEngine.lastHandle!.complete(const RewriteOutput(text: 'Formal Polished Draft.'));
      await future;

      final history = await storage.getHistory();
      expect(history, hasLength(1));
      expect(history.first.original, 'rough draft');
      expect(history.first.rewritten, 'Formal Polished Draft.');
      expect(history.first.toneId, 'professional');
    });

    test('builds each step\'s prompt from its own intensity/length, not the other steps\'', () async {
      final future = runner.run(twoStepWorkflow(), 'rough draft');
      await Future<void>.delayed(Duration.zero);
      final firstPrompt = localEngine.lastRequest!.prompt.system;
      expect(firstPrompt, contains('LIGHT POLISH'));
      expect(firstPrompt, isNot(contains('FULL REWRITE')));

      localEngine.lastHandle!.complete(const RewriteOutput(text: 'x'));
      await Future<void>.delayed(Duration.zero);
      final secondPrompt = cloudEngine.lastRequest!.prompt.system;
      expect(secondPrompt, contains('FULL REWRITE'));
      expect(secondPrompt, contains('LONGER'));

      cloudEngine.lastHandle!.complete(const RewriteOutput(text: 'y'));
      await future;
    });

    test('rejects a workflow with no steps', () async {
      final now = DateTime.now();
      final empty = WorkflowDefinition(
        id: 'empty',
        name: 'Empty',
        steps: const [],
        createdAt: now,
        updatedAt: now,
      );
      await expectLater(runner.run(empty, 'text'), throwsArgumentError);
    });

    test('refuses a second concurrent run', () async {
      final first = runner.run(twoStepWorkflow(), 'rough draft');
      await Future<void>.delayed(Duration.zero);

      await expectLater(
        runner.run(twoStepWorkflow(), 'other text'),
        throwsA(isA<StateError>()),
      );

      localEngine.lastHandle!.complete(const RewriteOutput(text: 'polished'));
      await Future<void>.delayed(Duration.zero);
      cloudEngine.lastHandle!.complete(const RewriteOutput(text: 'final'));
      await first;
    });

    test('a step failure aborts the run, records lastError, and writes no history', () async {
      final future = runner.run(twoStepWorkflow(), 'rough draft');
      await Future<void>.delayed(Duration.zero);

      localEngine.lastHandle!.completeError(const ModelLoadFailedException('boom'));

      await expectLater(future, throwsA(isA<ModelLoadFailedException>()));
      expect(runner.lastError, isNotNull);
      expect(runner.isRunning, isFalse);
      expect(await storage.getHistory(), isEmpty);
      expect(cloudEngine.lastRequest, isNull, reason: 'step 2 must never start after step 1 fails');
    });

    test('cancel reaches the active step\'s handle', () async {
      final future = runner.run(twoStepWorkflow(), 'rough draft');
      await Future<void>.delayed(Duration.zero);
      expect(activeRequests.activeCount, 1);

      await runner.cancel();
      expect(localEngine.cancelRequested, isTrue);

      localEngine.lastHandle!.completeError(const GenerationCancelledException());
      await expectLater(future, throwsA(isA<GenerationCancelledException>()));
      expect(activeRequests.activeCount, 0);
      expect(
        runner.lastError,
        isNull,
        reason: 'stopping a workflow is not an error and must not show as one',
      );
    });

    group('refusal detection', () {
      // Regression coverage: WorkflowRunner used to drive the engine itself
      // with no refusal check at all — a step's "I can't assist with
      // that…" flowed into the next step (or was saved) as if it were a
      // real rewrite, and the workflow was reported as having succeeded.

      test('a refused step is retried once and recovers, and the workflow continues', () async {
        final future = runner.run(oneStepWorkflow(), 'rough draft');

        await Future<void>.delayed(Duration.zero);
        expect(localEngine.prepareCallCount, 1);
        localEngine.lastHandle!.complete(
          const RewriteOutput(text: "I'm sorry, but I can't help with that."),
        );

        // The retry is a second, independent start() call — not the same
        // handle re-delivering a different result.
        await Future<void>.delayed(Duration.zero);
        localEngine.lastHandle!.complete(const RewriteOutput(text: 'a real rewrite'));

        final result = await future;
        expect(result, 'a real rewrite');
      });

      test('a refusal that survives the retry throws ModelRefusedException and writes no history', () async {
        final future = runner.run(oneStepWorkflow(), 'rough draft');

        await Future<void>.delayed(Duration.zero);
        localEngine.lastHandle!.complete(
          const RewriteOutput(text: "I'm sorry, but I can't help with that."),
        );

        await Future<void>.delayed(Duration.zero);
        localEngine.lastHandle!.complete(
          const RewriteOutput(text: "I'm sorry, but I can't help with that."),
        );

        await expectLater(future, throwsA(isA<ModelRefusedException>()));
        expect(await storage.getHistory(), isEmpty);
      });
    });

    group('unchanged output', () {
      // Observed: Gemma 3 1B handing the draft back word for word. That is
      // not a rewrite, so a step gets one retry before it is accepted.

      test('a step that returns its input unchanged is retried once', () async {
        final future = runner.run(
          oneStepWorkflow(intensity: RewriteIntensity.moderate),
          'rough draft',
        );

        await Future<void>.delayed(Duration.zero);
        localEngine.lastHandle!.complete(const RewriteOutput(text: ' rough  draft '));

        await Future<void>.delayed(Duration.zero);
        expect(
          localEngine.lastRequest!.prompt.system,
          contains('returned the draft unchanged'),
        );
        localEngine.lastHandle!.complete(const RewriteOutput(text: 'A rough draft.'));

        expect(await future, 'A rough draft.');
      });

      test('a short English step uses the compact prompt, on the retry too', () async {
        final future = runner.run(
          oneStepWorkflow(intensity: RewriteIntensity.moderate),
          'please bring the keys',
        );

        await Future<void>.delayed(Duration.zero);
        expect(
          localEngine.lastRequest!.prompt.system,
          startsWith('Rewrite the entire English draft.'),
        );
        localEngine.lastHandle!.complete(
          const RewriteOutput(text: 'please bring the keys'),
        );

        await Future<void>.delayed(Duration.zero);
        final retry = localEngine.lastRequest!.prompt.system;
        expect(retry, startsWith('Rewrite the entire English draft.'));
        expect(retry, contains('returned the draft unchanged'));
        localEngine.lastHandle!.complete(
          const RewriteOutput(text: 'Could you bring the keys?'),
        );

        expect(await future, 'Could you bring the keys?');
      });

      test('if the retry is unchanged too, the text is kept instead of failing', () async {
        final future = runner.run(
          oneStepWorkflow(intensity: RewriteIntensity.moderate),
          'rough draft',
        );

        await Future<void>.delayed(Duration.zero);
        localEngine.lastHandle!.complete(const RewriteOutput(text: 'rough draft'));
        await Future<void>.delayed(Duration.zero);
        localEngine.lastHandle!.complete(const RewriteOutput(text: 'rough draft'));

        expect(await future, 'rough draft');
      });

      test('light polish accepts unchanged text without a retry', () async {
        final future = runner.run(oneStepWorkflow(), 'rough draft');

        await Future<void>.delayed(Duration.zero);
        localEngine.lastHandle!.complete(const RewriteOutput(text: 'rough draft'));

        expect(await future, 'rough draft');
      });
    });
  });
}
