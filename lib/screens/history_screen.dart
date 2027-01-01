import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../models/history_entry.dart';
import '../services/config_store.dart';
import '../state/history_controller.dart';
import '../widgets/page_parts.dart';
import 'history_detail_screen.dart';

/// Local rewrite history.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  @override
  Widget build(BuildContext context) {
    final controller = context.watch<HistoryController>();

    return Scaffold(
      appBar: TabAppBar(
        title: 'History',
        actions: [
          if (controller.entries.isNotEmpty)
            IconButton(
              tooltip: 'Search history',
              icon: const Icon(Icons.search),
              onPressed: () => showSearch<void>(
                context: context,
                delegate: _HistorySearchDelegate(controller.entries),
              ),
            ),
          if (controller.entries.isNotEmpty)
            Semantics(
              identifier: 'history_clear_all',
              child: IconButton(
                tooltip: 'Clear all',
                onPressed: () => _confirmClear(context),
                icon: const Icon(Icons.delete_sweep_outlined),
              ),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: controller.loading
            ? const Center(child: CircularProgressIndicator())
            : controller.isEmpty && controller.error != null
            ? _HistoryError(
                message: controller.error!,
                onRetry: controller.refresh,
              )
            : controller.isEmpty
            ? _EmptyHistory()
            : _HistoryList(controller: controller, query: ''),
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear all history?'),
        content: const Text(
          'Every saved rewrite on this device will be deleted. You can’t undo '
          'this.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          Semantics(
            identifier: 'history_clear_confirm',
            child: FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete all'),
            ),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await context.read<HistoryController>().clear();
    }
  }
}

class _HistorySearchDelegate extends SearchDelegate<void> {
  _HistorySearchDelegate(this.entries);

  final List<HistoryEntry> entries;

  @override
  List<Widget>? buildActions(BuildContext context) => [
    if (query.isNotEmpty)
      IconButton(onPressed: () => query = '', icon: const Icon(Icons.clear)),
  ];

  @override
  Widget? buildLeading(BuildContext context) => IconButton(
    onPressed: () => close(context, null),
    icon: const Icon(Icons.arrow_back),
  );

  @override
  Widget buildResults(BuildContext context) => _results(context);

  @override
  Widget buildSuggestions(BuildContext context) => _results(context);

  Widget _results(BuildContext context) {
    final q = query.trim().toLowerCase();
    final matches = entries.where((entry) {
      return q.isEmpty ||
          entry.original.toLowerCase().contains(q) ||
          entry.rewritten.toLowerCase().contains(q);
    }).toList();
    if (matches.isEmpty) {
      return const Align(
        alignment: Alignment.topLeft,
        child: PageNote('No matching rewrites'),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: matches.length,
      separatorBuilder: (_, _) =>
          const Divider(indent: AppTheme.margin, endIndent: AppTheme.margin),
      itemBuilder: (context, index) => _HistoryRow(entry: matches[index]),
    );
  }
}

class _HistoryList extends StatelessWidget {
  const _HistoryList({required this.controller, required this.query});

  final HistoryController controller;
  final String query;

  @override
  Widget build(BuildContext context) {
    final errorOffset = controller.error == null ? 0 : 1;
    final normalizedQuery = query.trim().toLowerCase();
    final entries = normalizedQuery.isEmpty
        ? controller.entries
        : controller.entries
              .where(
                (entry) =>
                    entry.original.toLowerCase().contains(normalizedQuery) ||
                    entry.rewritten.toLowerCase().contains(normalizedQuery),
              )
              .toList();
    // Hide the pager while an error is showing: the error card shifts every
    // row down by one, which would rebuild the sentinel and retry the very
    // query that just failed, in a loop. Recovery goes through Retry instead.
    final showPager = controller.hasMore && controller.error == null;

    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 32),
        itemCount:
            errorOffset +
            entries.length +
            (showPager && normalizedQuery.isEmpty ? 1 : 0),
        separatorBuilder: (_, _) =>
            const Divider(indent: AppTheme.margin, endIndent: AppTheme.margin),
        itemBuilder: (context, index) {
          if (errorOffset == 1 && index == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(
                AppTheme.margin,
                4,
                AppTheme.margin,
                16,
              ),
              child: Notice(
                icon: Icons.error_outline,
                text: controller.error!,
                action: OutlinedButton(
                  onPressed: controller.refresh,
                  child: const Text('Retry'),
                ),
              ),
            );
          }
          final entryIndex = index - errorOffset;
          if (entryIndex >= entries.length) {
            return const _PagerTile();
          }
          return _HistoryRow(entry: entries[entryIndex]);
        },
      ),
    );
  }
}

/// Trailing sentinel that pages in the next batch once it scrolls into view.
class _PagerTile extends StatefulWidget {
  const _PagerTile();

  @override
  State<_PagerTile> createState() => _PagerTileState();
}

class _PagerTileState extends State<_PagerTile> {
  @override
  void initState() {
    super.initState();
    // Building this tile means the list reached the end of what is loaded.
    // Defer past the current frame so the fetch does not notify listeners
    // while the list that triggered it is still laying out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<HistoryController>().loadMore();
    });
  }

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 20),
    child: Center(
      child: SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2.4),
      ),
    ),
  );
}

/// The rewrite first, since that is what people come back for. The original
/// is one muted line under it.
class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.entry});

  final HistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final tone = context.watch<ConfigStore>().toneById(entry.toneId);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      fontSize: 14,
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Semantics(
      identifier: 'history_item_${entry.id}',
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => HistoryDetailScreen(entry: entry)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppTheme.margin, 14, 8, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.rewritten,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.original,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: muted,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${tone.name} · '
                      '${DateFormat('MMM d, HH:mm').format(entry.createdAt)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Semantics(
                identifier: 'history_item_delete_${entry.id}',
                child: IconButton(
                  tooltip: 'Delete',
                  onPressed: () => _confirmDelete(context, entry),
                  icon: const Icon(Icons.delete_outline, size: 20),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, HistoryEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this rewrite?'),
        content: const Text('It will be removed from this device.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await context.read<HistoryController>().delete(entry.id);
    }
  }
}

class _EmptyHistory extends StatelessWidget {
  @override
  Widget build(BuildContext context) => const EmptyMessage(
    title: 'No rewrites yet',
    text: 'Finished rewrites show up here. They’re stored only on this device.',
  );
}

class _HistoryError extends StatelessWidget {
  const _HistoryError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => EmptyMessage(
    title: 'Couldn’t open your history',
    text: message,
    action: Semantics(
      identifier: 'history_retry',
      child: FilledButton(onPressed: onRetry, child: const Text('Try again')),
    ),
  );
}
