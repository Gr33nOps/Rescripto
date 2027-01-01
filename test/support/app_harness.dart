import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rescripto/app.dart';
import 'package:rescripto/models/processing_mode.dart';
import 'package:rescripto/models/provider_config.dart';
import 'package:rescripto/models/ui_mode.dart';
import 'package:rescripto/services/config_store.dart';
import 'package:rescripto/services/credentials/credential_ref.dart';
import 'package:rescripto/services/credentials/credential_store.dart';
import 'package:rescripto/services/db/app_database.dart';
import 'package:rescripto/services/network/network_feature.dart';
import 'package:rescripto/services/network/network_policy.dart';
import 'package:rescripto/services/providers/provider_registry.dart';
import 'package:rescripto/services/providers/provider_store.dart';
import 'package:rescripto/services/settings_service.dart';
import 'package:rescripto/services/workflows/workflow_registry.dart';
import 'package:rescripto/services/workflows/workflow_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_secure_storage.dart';

/// The real app over a temporary database, with the phone's plugins stubbed.
class AppHarness {
  AppHarness._(this._dir);

  final Directory _dir;
  late final SettingsService settings;
  late final AppDatabase database;
  late final ConfigStore configStore;
  late final CredentialStore credentialStore;
  late final ProviderRegistry providers;
  late final WorkflowRegistry workflows;
  late final NetworkPolicy policy;

  static Future<AppHarness> create({
    bool onboarded = true,
    ProcessingMode mode = ProcessingMode.local,
    UiMode uiMode = UiMode.simple,
    String theme = 'light',
  }) async {
    sqfliteFfiInit();
    // In-process, so queries finish inside a widget test's fake clock.
    databaseFactory = databaseFactoryFfiNoIsolate;
    SharedPreferences.setMockInitialValues({});

    final harness = AppHarness._(
      Directory.systemTemp.createTempSync('rescripto_app'),
    );
    final path = harness._dir.path;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => path,
    );

    harness.settings = SettingsService();
    await harness.settings.init();
    await harness.settings.setOnboardingCompleted(onboarded);
    await harness.settings.setProcessingMode(mode);
    await harness.settings.setUiMode(uiMode);
    await harness.settings.setThemeMode(theme);

    harness.database = AppDatabase(
      path: '$path${Platform.pathSeparator}test.db',
    );
    harness.configStore = ConfigStore(harness.database);
    await harness.configStore.load();
    harness.credentialStore = CredentialStore(
      harness.database,
      storage: FakeSecureStorage(),
    );
    harness.providers = ProviderRegistry(
      ProviderStore(harness.database, harness.credentialStore),
    );
    await harness.providers.load();
    harness.workflows = WorkflowRegistry(WorkflowStore(harness.database));
    await harness.workflows.load();
    harness.policy = NetworkPolicy();
    await harness.policy.init();
    if (mode != ProcessingMode.local) {
      await harness.policy.setFeatureEnabled(NetworkFeature.cloudRewrite, true);
    }
    return harness;
  }

  RescriptoApp get app => RescriptoApp(
    settings: settings,
    database: database,
    configStore: configStore,
    credentialStore: credentialStore,
    providerRegistry: providers,
    workflowRegistry: workflows,
    networkPolicy: policy,
  );

  Future<void> addProvider({bool enabled = true}) {
    final id = providers.newConfigId('groq');
    final now = DateTime(2027);
    return providers.save(
      ProviderConfig(
        id: id,
        presetId: 'groq',
        displayName: 'Groq',
        credential: CredentialRef(providerId: id, kind: CredentialKind.apiKey),
        enabled: enabled,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  /// Lets real file access finish, then the frames that follow from it.
  ///
  /// `pumpAndSettle` can't do this: the model scan reads the disk, which never
  /// completes on a widget test's fake clock.
  static Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump(const Duration(milliseconds: 25));
    }
  }

  Future<void> dispose() async {
    await database.close();
    _dir.deleteSync(recursive: true);
  }
}
