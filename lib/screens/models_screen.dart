import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../models/ai_model.dart';
import '../services/model_manager.dart';
import '../state/models_controller.dart';
import '../state/rewrite_controller.dart';
import '../widgets/page_parts.dart';

/// Model manager: download / select / delete on-device GGUF models.
class ModelsScreen extends StatelessWidget {
  const ModelsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ModelsController>();
    final rewrite = context.watch<RewriteController>();

    return Scaffold(
      appBar: const TabAppBar(title: 'Models'),
      body: SafeArea(
        child: controller.scanning
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  const PageNote(
                    'Download one model to rewrite privately, even when you '
                    'are offline.',
                  ),
                  if (controller.error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTheme.margin,
                      ),
                      child: Notice(
                        icon: Icons.error_outline,
                        text: controller.error!,
                      ),
                    ),
                  RowGroup(
                    children: [
                      for (final model in controller.catalog)
                        _ModelTile(
                          model: model,
                          installed: controller.isInstalled(model.id),
                          selected: controller.selectedModelId == model.id,
                          progress: controller.progressFor(model.id),
                          downloadBlocked:
                              controller.hasActiveDownload &&
                              controller.activeDownloadId != model.id,
                          deleteBlocked: rewrite.isRunning,
                          onSelect: () => controller.selectModel(model),
                          onDownload: () => controller.download(model),
                          onDelete: () =>
                              _confirmDelete(context, controller, model),
                        ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    ModelsController controller,
    AiModel model,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete ${model.name}?'),
        content: Text(
          controller.selectedModelId == model.id
              ? 'This is the active model. It will be unloaded and you will need '
                    'an installed model before rewriting again.'
              : 'The downloaded model file will be removed from this device.',
        ),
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
    if (confirmed == true) await controller.deleteModel(model);
  }
}

class _ModelTile extends StatelessWidget {
  const _ModelTile({
    required this.model,
    required this.installed,
    required this.selected,
    required this.progress,
    required this.downloadBlocked,
    required this.deleteBlocked,
    required this.onSelect,
    required this.onDownload,
    required this.onDelete,
  });

  final AiModel model;
  final bool installed;
  final bool selected;
  final DownloadProgress? progress;
  final bool downloadBlocked;
  final bool deleteBlocked;
  final VoidCallback onSelect;
  final VoidCallback onDownload;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final prog = progress;
    final downloading = prog != null && prog.isRunning;
    final failed = prog?.status == DownloadStatus.failed;

    return Semantics(
      container: true,
      identifier: 'model_tile_${model.id}',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppTheme.margin,
          16,
          AppTheme.margin,
          16,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(model.name, style: theme.textTheme.titleMedium),
                if (installed && selected)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check_circle, size: 16),
                      const SizedBox(width: 4),
                      Text('In use', style: theme.textTheme.titleSmall),
                    ],
                  )
                else if (model.isDefault)
                  Text(
                    'Recommended',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${_mb(model.sizeMb)} · ${_descriptor(model)}\n'
              '${model.languages.join(', ')} · ${model.parameters} · '
              '${model.quant}',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 14,
                height: 1.4,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            if (downloading)
              _DownloadProgress(progress: prog)
            else if (failed) ...[
              Notice(
                icon: Icons.error_outline,
                text: prog?.error ?? 'Download failed.',
              ),
              const SizedBox(height: 10),
              Semantics(
                identifier: 'model_retry_${model.id}',
                child: OutlinedButton.icon(
                  onPressed: downloadBlocked ? null : onDownload,
                  icon: const Icon(Icons.refresh, size: 20),
                  label: const Text('Retry download'),
                ),
              ),
            ] else if (installed)
              Wrap(
                spacing: 10,
                children: [
                  if (!selected)
                    Semantics(
                      identifier: 'model_select_${model.id}',
                      child: OutlinedButton(
                        onPressed: onSelect,
                        child: const Text('Use model'),
                      ),
                    ),
                  Semantics(
                    identifier: 'model_delete_${model.id}',
                    child: Tooltip(
                      message: deleteBlocked
                          ? 'Stop the current rewrite before deleting models'
                          : 'Delete from device',
                      child: OutlinedButton.icon(
                        onPressed: deleteBlocked ? null : onDelete,
                        icon: const Icon(Icons.delete_outline, size: 20),
                        label: const Text('Delete'),
                      ),
                    ),
                  ),
                ],
              )
            else
              Semantics(
                identifier: 'model_download_${model.id}',
                child: OutlinedButton.icon(
                  onPressed: downloadBlocked ? null : onDownload,
                  icon: const Icon(Icons.download_outlined, size: 20),
                  label: Text(
                    downloadBlocked ? 'Finish current download' : 'Download',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _mb(int sizeMb) {
    if (sizeMb >= 1024) return '${(sizeMb / 1024).toStringAsFixed(1)} GB';
    return '$sizeMb MB';
  }

  String _descriptor(AiModel model) {
    if (model.sizeMb <= 900) return 'Small, for most phones';
    if (model.sizeMb >= 2500) return 'Highest quality, needs more memory';
    return 'Larger, slower on older phones';
  }
}

class _DownloadProgress extends StatelessWidget {
  const _DownloadProgress({required this.progress});

  final DownloadProgress progress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pct = (progress.fraction * 100).clamp(0, 100).toStringAsFixed(0);
    final verifying = progress.status == DownloadStatus.verifying;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                verifying ? 'Checking the download' : 'Downloading model',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            if (!verifying) ...[
              Text('$pct%', style: Theme.of(context).textTheme.bodySmall),
              Semantics(
                identifier: 'model_cancel_${progress.modelId}',
                child: IconButton(
                  tooltip: 'Cancel',
                  visualDensity: VisualDensity.compact,
                  onPressed: () =>
                      context.read<ModelsController>().cancelDownload(
                        ModelCatalog.models.firstWhere(
                          (m) => m.id == progress.modelId,
                        ),
                      ),
                  icon: const Icon(Icons.close),
                ),
              ),
            ],
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            verifying
                ? 'Verifying the file is complete and undamaged…'
                : _detailLine(),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
        LinearProgressIndicator(
          value: verifying ? null : progress.fraction,
          minHeight: 4,
        ),
      ],
    );
  }

  String _detailLine() {
    if (progress.totalMb == 0) return 'Starting…';
    final base = '${_mb(progress.receivedMb)} of ${_mb(progress.totalMb)}';
    final speed = progress.speedMbPerSec;
    final eta = progress.eta;
    if (speed == null) return base;
    final rate = '${speed.toStringAsFixed(1)} MB/s';
    if (eta == null) return '$base · $rate';
    return '$base · $rate · ${_duration(eta)} left';
  }

  String _duration(Duration d) {
    if (d.inHours >= 1) return '${d.inHours}h ${d.inMinutes.remainder(60)}m';
    if (d.inMinutes >= 1) return '${d.inMinutes}m';
    return '${d.inSeconds}s';
  }

  String _mb(double mb) {
    if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(1)} GB';
    return '${mb.toStringAsFixed(0)} MB';
  }
}
