import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_routes.dart';
import '../core/app_theme.dart';
import '../core/constants.dart';
import '../models/processing_mode.dart';
import '../models/ui_mode.dart';
import '../services/providers/provider_registry.dart';
import '../speech/speech_engine_resolver.dart';
import '../state/rewrite_controller.dart';
import '../state/settings_controller.dart';
import '../widgets/page_parts.dart';
import '../widgets/settings_tiles.dart';

/// App settings: theme, engine tuning, speech model.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();

    Widget link(
      String identifier,
      IconData icon,
      String title,
      String subtitle,
      String route,
    ) => Semantics(
      identifier: identifier,
      child: NavTile(
        icon: icon,
        title: title,
        subtitle: subtitle,
        onTap: () => Navigator.of(context).pushNamed(route),
      ),
    );

    return Scaffold(
      appBar: const TabAppBar(title: 'Settings'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            const SectionTitle('Where rewrites run'),
            RadioGroup<ProcessingMode>(
              groupValue: settings.processingMode,
              onChanged: (mode) =>
                  settings.setProcessingMode(mode ?? settings.processingMode),
              child: RowGroup(
                children: [
                  Semantics(
                    identifier: 'processing_mode_local',
                    child: const RadioTile(
                      icon: Icons.lock_outline,
                      label: 'Local',
                      subtitle: 'Rewrites stay on this device.',
                      value: ProcessingMode.local,
                    ),
                  ),
                  Semantics(
                    identifier: 'processing_mode_cloud',
                    child: const RadioTile(
                      icon: Icons.cloud_outlined,
                      label: 'Cloud',
                      subtitle: 'Sends rewrites to the provider you choose.',
                      value: ProcessingMode.cloud,
                    ),
                  ),
                  Semantics(
                    identifier: 'processing_mode_hybrid',
                    child: const RadioTile(
                      icon: Icons.swap_horiz_outlined,
                      label: 'Hybrid',
                      subtitle:
                          'Uses this device for shorter text and cloud for '
                          'longer text.',
                      value: ProcessingMode.hybrid,
                    ),
                  ),
                ],
              ),
            ),
            const SectionTitle('Privacy and cloud'),
            RowGroup(
              children: [
                link(
                  'settings_privacy_tile',
                  Icons.privacy_tip_outlined,
                  'Privacy & network',
                  'Choose what can go online',
                  AppRoutes.privacy,
                ),
                link(
                  'settings_providers_tile',
                  Icons.cloud_outlined,
                  'Cloud providers',
                  'Connect a provider with your own API key',
                  AppRoutes.providers,
                ),
              ],
            ),
            const SectionTitle('Editor'),
            RadioGroup<UiMode>(
              groupValue: settings.uiMode,
              onChanged: (mode) => _setUiMode(context, mode ?? settings.uiMode),
              child: RowGroup(
                children: [
                  Semantics(
                    identifier: 'ui_mode_radio_simple',
                    child: const RadioTile(
                      label: 'Simple',
                      subtitle: 'Tone and rewrite only.',
                      value: UiMode.simple,
                    ),
                  ),
                  Semantics(
                    identifier: 'ui_mode_radio_pro',
                    child: const RadioTile(
                      label: 'Pro',
                      subtitle:
                          'Adds how much to change, length, audience, '
                          'instructions and versions.',
                      value: UiMode.pro,
                    ),
                  ),
                ],
              ),
            ),
            const SectionTitle('Tones and workflows'),
            RowGroup(
              children: [
                link(
                  'settings_tones_tile',
                  Icons.style_outlined,
                  'Tones',
                  'Add, edit and reorder tones',
                  AppRoutes.tones,
                ),
                link(
                  'settings_audiences_tile',
                  Icons.groups_outlined,
                  'Audiences',
                  'Add, edit and reorder audiences',
                  AppRoutes.audiences,
                ),
                link(
                  'settings_workflows_tile',
                  Icons.route_outlined,
                  'Workflows',
                  'Run several rewrite steps in a row',
                  AppRoutes.workflows,
                ),
              ],
            ),
            const SectionTitle('Voice input'),
            const _SpeechEngineChoice(),
            if (settings.speechEngine != SpeechEngineResolver.cloudId) ...[
              const Divider(
                indent: AppTheme.margin,
                endIndent: AppTheme.margin,
              ),
              const _VoiceModelTile(),
            ],
            const SectionTitle('Appearance'),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.margin,
                8,
                AppTheme.margin,
                0,
              ),
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                selected: {settings.themeMode},
                onSelectionChanged: (s) => settings.setThemeMode(s.first),
                segments: [
                  for (final (value, label) in const [
                    ('system', 'System'),
                    ('light', 'Light'),
                    ('dark', 'Dark'),
                  ])
                    ButtonSegment(
                      value: value,
                      label: Semantics(
                        identifier: 'theme_radio_$value',
                        child: Text(label),
                      ),
                    ),
                ],
              ),
            ),
            const SectionTitle('This phone'),
            RowGroup(
              children: [
                link(
                  'settings_backup_tile',
                  Icons.backup_outlined,
                  'Backup',
                  'Export, restore or sync an encrypted copy',
                  AppRoutes.backup,
                ),
                link(
                  'settings_advanced_tile',
                  Icons.speed_outlined,
                  'Performance',
                  'Threads and context size for on-device rewriting',
                  AppRoutes.advanced,
                ),
              ],
            ),
            const SectionTitle('About'),
            PageNote(
              '${AppConstants.appName} ${AppConstants.versionName}. '
              'No account, ads or tracking.\n'
              '${settings.processingMode == ProcessingMode.local ? 'Local rewrites, on-device dictation and history stay on this device.' : 'Cloud requests go only to providers you configure and choose to use.'}',
            ),
            const RowGroup(
              children: [
                LinkTile(
                  icon: Icons.code_outlined,
                  label: 'Source code on GitHub',
                  url: AppConstants.sourceUrl,
                ),
                LinkTile(
                  icon: Icons.bug_report_outlined,
                  label: 'Report an issue',
                  url: AppConstants.issuesUrl,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Persisting the mode and pinning/restoring `RewriteController`'s editor
  /// state are two separate calls on purpose — see
  /// `RewriteController.enterSimpleMode`'s own doc for why hiding the Pro
  /// controls alone isn't enough. This is the other call site for that
  /// same pair, alongside the quick-access toggle in the AppBar.
  void _setUiMode(BuildContext context, UiMode mode) {
    final rewrite = context.read<RewriteController>();
    if (mode == UiMode.simple) {
      rewrite.enterSimpleMode();
    } else {
      rewrite.enterProMode();
    }
    context.read<SettingsController>().setUiMode(mode);
  }
}

/// Where voice input is transcribed.
///
/// Only two options. Android's own `SpeechRecognizer` has a `SpeechEngine`
/// implementation, but every method on it throws — it needs a platform
/// channel that isn't built — so it is deliberately not offered here rather
/// than shipped as a choice that always fails. Cloud is disabled unless a
/// transcription-capable provider is actually enabled, so the option is
/// never selectable and then refused at record time.
class _SpeechEngineChoice extends StatelessWidget {
  const _SpeechEngineChoice();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    // Watched so enabling a provider elsewhere re-enables the Cloud option
    // without needing this screen rebuilt by hand.
    context.watch<ProviderRegistry>();
    final resolver = context.read<SpeechEngineResolver>();
    final cloudAvailable = resolver.hasCloudSpeechProvider;
    final speechProvider = resolver.cloudSpeechProviderName;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RadioGroup<String>(
          groupValue: settings.speechEngine,
          onChanged: (v) =>
              settings.setSpeechEngine(v ?? SpeechEngineResolver.localId),
          child: RowGroup(
            children: [
              Semantics(
                identifier: 'speech_engine_local',
                child: const RadioListTile<String>(
                  controlAffinity: ListTileControlAffinity.trailing,
                  value: SpeechEngineResolver.localId,
                  title: Text('On-device'),
                  subtitle: Text('Private. Downloads a voice model once.'),
                ),
              ),
              Semantics(
                identifier: 'speech_engine_cloud',
                child: RadioListTile<String>(
                  controlAffinity: ListTileControlAffinity.trailing,
                  value: SpeechEngineResolver.cloudId,
                  enabled: cloudAvailable,
                  title: const Text('Cloud'),
                  subtitle: Text(
                    cloudAvailable
                        ? 'Sends your recording to '
                              '${speechProvider ?? 'your speech provider'} to '
                              'turn it into text.'
                        : 'Turn on an OpenAI, Groq or xAI provider in Cloud '
                              'providers first.',
                  ),
                ),
              ),
            ],
          ),
        ),
        if (settings.speechEngine == SpeechEngineResolver.cloudId)
          const PageNote(
            'Each recording is uploaded to your speech provider and shows '
            'up in the Network log. The text lands in the editor like '
            'anything you type. Test connection only checks text access, '
            'so voice access is checked the first time you record.',
          ),
      ],
    );
  }
}

/// The on-device voice model in use. Opens the list to pick another.
class _VoiceModelTile extends StatelessWidget {
  const _VoiceModelTile();

  static const _models = [
    ('Tiny', 'Fastest · 74 MB', 'tiny'),
    ('Base', 'Recommended · 141 MB', 'base'),
    ('Small', 'More accurate · 465 MB', 'small'),
    ('Medium', 'Accurate · 1.43 GB', 'medium'),
    ('Large', 'Best quality · 2.88 GB', 'large'),
  ];

  @override
  Widget build(BuildContext context) {
    final current = context.watch<SettingsController>().whisperModel;
    final (name, detail, _) = _models.firstWhere(
      (model) => model.$3 == current,
      orElse: () => (current, 'On-device voice model', current),
    );
    return Semantics(
      identifier: 'settings_voice_model_tile',
      child: NavTile(
        icon: Icons.mic_none,
        title: 'Voice model: $name',
        subtitle: detail,
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          builder: _sheet,
        ),
      ),
    );
  }

  Widget _sheet(BuildContext context) {
    final settings = context.watch<SettingsController>();
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 16),
      child: RadioGroup<String>(
        groupValue: settings.whisperModel,
        onChanged: (v) => settings.setWhisperModel(v ?? settings.whisperModel),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppTheme.margin),
              child: Text(
                'Voice model',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            const PageNote(
              'Every model understands many languages. The one you pick '
              'downloads the first time you use the mic.',
            ),
            for (final (name, detail, value) in _models)
              Semantics(
                identifier: 'whisper_model_radio_$value',
                child: RadioTile(label: name, subtitle: detail, value: value),
              ),
          ],
        ),
      ),
    );
  }
}
