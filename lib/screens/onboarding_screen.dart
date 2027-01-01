import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../core/constants.dart';
import '../models/processing_mode.dart';
import '../services/network/network_feature.dart';
import '../services/network/network_policy.dart';
import '../state/settings_controller.dart';
import '../widgets/page_parts.dart';
import '../widgets/settings_tiles.dart';

enum _Choice { local, cloud, hybrid }

/// First-run flow: pick a processing mode before the app is usable.
///
/// Shown only when [SettingsController.onboardingCompleted] is false —
/// `app.dart` handles the routing, no navigation stack of its own needed.
/// [ProcessingMode.local] is pre-selected; a cloud-capable choice cannot be
/// completed without an affirmative tap on the consent switch below, never
/// a pre-checked box. `onboarding_completed` is written only at the very
/// end, so leaving mid-flow (backgrounding the app, say) means it runs
/// again next launch rather than silently defaulting to whatever was
/// half-chosen.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  _Choice _choice = _Choice.local;
  bool _cloudConsentGiven = false;
  bool _finishing = false;

  bool get _needsCloudConsent => _choice != _Choice.local;
  bool get _canContinue => !_needsCloudConsent || _cloudConsentGiven;

  Future<void> _finish() async {
    setState(() => _finishing = true);
    final settings = context.read<SettingsController>();
    final networkPolicy = context.read<NetworkPolicy>();

    final mode = switch (_choice) {
      _Choice.local => ProcessingMode.local,
      _Choice.cloud => ProcessingMode.cloud,
      _Choice.hybrid => ProcessingMode.hybrid,
    };
    await settings.setProcessingMode(mode);

    if (_needsCloudConsent && _cloudConsentGiven) {
      await networkPolicy.setFeatureEnabled(NetworkFeature.cloudRewrite, true);
    }

    // Last, deliberately — see the class doc.
    await settings.setOnboardingCompleted(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(top: 32, bottom: 16),
                children: [
                  Padding(
                    // The mark has its own clear space; pull it back so its
                    // strokes line up with the text below.
                    padding: const EdgeInsets.only(left: AppTheme.margin - 11),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Image(
                        image: const AssetImage(
                          'assets/icon/app_icon_foreground.png',
                        ),
                        width: 72,
                        height: 72,
                        color: theme.colorScheme.onSurface,
                        colorBlendMode: BlendMode.srcIn,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppTheme.margin,
                    ),
                    child: Text(
                      'Where should ${AppConstants.appName} rewrite your text?',
                      style: theme.textTheme.headlineMedium,
                    ),
                  ),
                  const PageNote(
                    'You can change this later in Settings.',
                    padding: EdgeInsets.fromLTRB(
                      AppTheme.margin,
                      8,
                      AppTheme.margin,
                      12,
                    ),
                  ),
                  RadioGroup<_Choice>(
                    groupValue: _choice,
                    onChanged: (choice) {
                      if (choice == null) return;
                      setState(() {
                        _choice = choice;
                        if (choice == _Choice.local) _cloudConsentGiven = false;
                      });
                    },
                    child: RowGroup(
                      children: [
                        Semantics(
                          identifier: 'onboarding_mode_local',
                          child: const RadioTile(
                            value: _Choice.local,
                            icon: Icons.lock_outline,
                            label: 'On-device (recommended)',
                            subtitle:
                                'Your text stays on this phone. You download '
                                'a model once, then it works offline.',
                          ),
                        ),
                        Semantics(
                          identifier: 'onboarding_mode_cloud',
                          child: const RadioTile(
                            value: _Choice.cloud,
                            icon: Icons.cloud_outlined,
                            label: 'Cloud',
                            subtitle:
                                'Rewrites go to a provider you set up with '
                                'your own API key. No model download.',
                          ),
                        ),
                        Semantics(
                          identifier: 'onboarding_mode_hybrid',
                          child: const RadioTile(
                            value: _Choice.hybrid,
                            icon: Icons.swap_horiz_outlined,
                            label: 'Hybrid',
                            subtitle:
                                'Short text stays on this phone and long text '
                                'goes to your provider. If a local rewrite '
                                'fails, Rescripto asks before sending it.',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
            // Beside the button it unlocks, so it can't end up off-screen.
            if (_needsCloudConsent)
              Semantics(
                identifier: 'onboarding_cloud_consent',
                child: CheckboxListTile(
                  value: _cloudConsentGiven,
                  onChanged: (v) =>
                      setState(() => _cloudConsentGiven = v ?? false),
                  title: const Text('Allow cloud rewriting'),
                  subtitle: const Text(
                    'Text can be sent to the provider you set up. You can '
                    'turn this off later in Privacy settings.',
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.margin,
                12,
                AppTheme.margin,
                16,
              ),
              child: Semantics(
                identifier: 'onboarding_get_started',
                child: FilledButton(
                  onPressed: (_canContinue && !_finishing) ? _finish : null,
                  child: _finishing
                      ? const ButtonSpinner()
                      : const Text('Start writing'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
