import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/app_messenger.dart';
import '../core/app_theme.dart';
import '../models/history_entry.dart';
import '../services/config_store.dart';

/// Full view of one saved rewrite.
class HistoryDetailScreen extends StatelessWidget {
  const HistoryDetailScreen({super.key, required this.entry});

  final HistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final tone = context.watch<ConfigStore>().toneById(entry.toneId);
    final date = DateFormat.yMMMd().add_jm().format(entry.createdAt);

    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    return Scaffold(
      appBar: AppBar(title: Text(tone.name)),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.margin,
                  8,
                  AppTheme.margin,
                  24,
                ),
                children: [
                  Text('Original', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 6),
                  SelectableText(
                    entry.original,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      height: 1.5,
                      color: muted,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Divider(
                    height: 2,
                    thickness: 2,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text('Rewrite', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 6),
                  SelectableText(
                    entry.rewritten,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    [
                      date,
                      ?entry.intensityLabel,
                      if (entry.lengthLabel != null)
                        '${entry.lengthLabel} length',
                    ].join(' · '),
                    style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                  ),
                ],
              ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.margin,
                12,
                AppTheme.margin,
                12,
              ),
              child: Row(
                children: [
                  Semantics(
                    identifier: 'history_detail_share',
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(64, 52),
                      ),
                      onPressed: () => SharePlus.instance.share(
                        ShareParams(
                          text: entry.rewritten,
                          subject: 'Rewritten with Rescripto',
                        ),
                      ),
                      icon: const Icon(Icons.share_outlined, size: 20),
                      label: const Text('Share'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Semantics(
                      identifier: 'history_detail_copy',
                      child: FilledButton(
                        onPressed: () => _copy(context, entry.rewritten),
                        child: const Text('Copy rewrite'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _copy(BuildContext context, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    showAppSnackBar('Copied to clipboard.');
  }
}
