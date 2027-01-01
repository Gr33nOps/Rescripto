import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_messenger.dart';
import '../core/app_routes.dart';
import '../services/network/network_feature.dart';
import '../services/network/network_policy.dart';
import '../services/panic_service.dart';
import '../widgets/page_parts.dart';
import '../widgets/settings_tiles.dart';

/// Kill switch, per-feature network access, and the panic button.
///
/// Every switch is wired straight to [NetworkPolicy] — already a
/// `ChangeNotifier` in the tree, so this screen is pure wiring. The one
/// thing that took care: copy names *what leaves the device* per feature
/// ("the text you're rewriting", "your voice recording"), never the generic
/// "allow network" — that distinction is the entire reason there are six
/// separate switches instead of one.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final policy = context.watch<NetworkPolicy>();

    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & network')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            Semantics(
              identifier: 'privacy_kill_switch',
              child: SwitchListTile(
                secondary: const Icon(Icons.power_settings_new),
                title: const Text('Network kill switch'),
                subtitle: const Text(
                  'Block all network access from Rescripto.',
                ),
                value: policy.killSwitch,
                onChanged: policy.setKillSwitch,
              ),
            ),
            const SectionTitle('What can reach the network'),
            RowGroup(
              children: [
                for (final feature in _FeatureSwitch.shown)
                  _FeatureSwitch(feature: feature, policy: policy),
              ],
            ),
            const SectionTitle('Check and lock down'),
            RowGroup(
              children: [
                Semantics(
                  identifier: 'privacy_network_log_tile',
                  child: NavTile(
                    icon: Icons.receipt_long_outlined,
                    title: 'Network log',
                    subtitle: 'See what left the device and what was blocked',
                    onTap: () =>
                        Navigator.of(context).pushNamed(AppRoutes.networkLog),
                  ),
                ),
                Semantics(
                  identifier: 'privacy_panic_button',
                  child: ListTile(
                    leading: const Icon(Icons.warning_amber_outlined),
                    title: const Text('Lock down Rescripto'),
                    subtitle: const Text(
                      'Stop network access and delete saved API keys',
                    ),
                    onTap: () => _confirmPanic(context),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmPanic(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Lock down Rescripto?'),
        content: const Text(
          'Rescripto will immediately:\n\n'
          '• Block all network access\n'
          '• Cancel active rewrites and transcriptions\n'
          '• Disable every cloud provider\n'
          '• Permanently delete saved API keys\n\n'
          'You can reconnect providers later, but deleted keys cannot be '
          'recovered.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          Semantics(
            identifier: 'privacy_panic_confirm',
            child: FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Lock down'),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    await context.read<PanicService>().wipeCredentials();
    if (!context.mounted) return;

    showAppSnackBar(
      'Locked down. Network access is off and saved API keys are deleted.',
    );
  }
}

class _FeatureSwitch extends StatelessWidget {
  const _FeatureSwitch({required this.feature, required this.policy});

  final NetworkFeature feature;
  final NetworkPolicy policy;

  /// Every feature with a real caller. `updateCheck` has none, and a switch
  /// for something the app never does only raises the question of what it
  /// is quietly doing.
  static final List<NetworkFeature> shown = NetworkFeature.values
      .where((f) => f != NetworkFeature.updateCheck)
      .toList();

  static const _titles = {
    NetworkFeature.modelDownload: 'Rewrite model downloads',
    NetworkFeature.voiceModelDownload: 'Voice model downloads',
    NetworkFeature.cloudRewrite: 'Cloud rewriting',
    NetworkFeature.cloudSpeech: 'Cloud speech-to-text',
    NetworkFeature.sync: 'Backup sync',
  };

  // What leaves the device — never "allow network access".
  static const _descriptions = {
    NetworkFeature.modelDownload:
        'Downloads the rewrite models you pick. Nothing you write is sent.',
    NetworkFeature.voiceModelDownload:
        'Downloads the voice model you pick. Nothing you say is sent.',
    NetworkFeature.cloudRewrite:
        'Sends the text you’re rewriting, only when a cloud provider is used.',
    NetworkFeature.cloudSpeech:
        'Sends your recording, only when you use cloud speech-to-text.',
    NetworkFeature.sync:
        'Sends an encrypted backup to the WebDAV server you set up. The '
        'server can’t read it.',
  };

  @override
  Widget build(BuildContext context) {
    return Semantics(
      identifier: 'privacy_feature_switch_${feature.name}',
      child: SwitchListTile(
        title: Text(_titles[feature]!),
        subtitle: Text(_descriptions[feature]!),
        value: policy.isAllowed(feature),
        onChanged: policy.killSwitch
            ? null
            : (value) => policy.setFeatureEnabled(feature, value),
      ),
    );
  }
}
