import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_messenger.dart';
import '../core/app_theme.dart';
import '../state/speech_controller.dart';
import 'page_parts.dart';

/// Square microphone button that sits beside the main action.
///
/// Tap to start, tap again to finish. What it is doing is spelled out by
/// [MicStatus], which takes no space while there is nothing to say.
class MicButton extends StatelessWidget {
  const MicButton({super.key, this.size = 52, this.onResult});

  final double size;

  /// Called with the final transcript when dictation completes.
  final ValueChanged<String>? onResult;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<SpeechController>();
    final scheme = Theme.of(context).colorScheme;
    final phase = controller.phase;
    final recording = controller.isRecording;
    final canTap = phase == SpeechPhase.idle || recording;
    final unsupported =
        phase == SpeechPhase.idle &&
        controller.availability == SpeechAvailability.unsupported;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.radius),
      side: BorderSide(color: recording ? scheme.primary : scheme.outline),
    );

    final label = recording
        ? 'Stop recording and transcribe'
        : 'Start voice dictation';
    return Semantics(
      button: true,
      enabled: canTap,
      identifier: 'speech_button',
      label: label,
      value: _phaseLabel(phase, controller.downloadSize),
      excludeSemantics: true,
      onTap: canTap ? () => _tap(context, unsupported: unsupported) : null,
      child: Tooltip(
        message: recording ? 'Stop' : 'Dictate',
        child: Material(
          color: recording ? scheme.primary : scheme.surface,
          shape: shape,
          child: InkWell(
            customBorder: shape,
            onTap: canTap
                ? () => _tap(context, unsupported: unsupported)
                : null,
            child: SizedBox.square(
              dimension: size,
              child: canTap
                  ? Icon(
                      recording
                          ? Icons.stop
                          : unsupported
                          ? Icons.mic_off_outlined
                          : Icons.mic_none,
                      color: recording ? scheme.onPrimary : scheme.onSurface,
                    )
                  : const Center(child: ButtonSpinner()),
            ),
          ),
        ),
      ),
    );
  }

  void _tap(BuildContext context, {required bool unsupported}) {
    final controller = context.read<SpeechController>();
    if (unsupported) {
      final reason = controller.lastError;
      showAppSnackBar(reason.isEmpty ? 'Voice input unavailable' : reason);
    } else if (controller.isRecording) {
      _stop(controller);
    } else {
      controller.start();
    }
  }

  Future<void> _stop(SpeechController controller) async {
    final result = await controller.stopAndTranscribe();
    if (result.text.isNotEmpty) onResult?.call(result.text);
  }
}

/// What dictation is doing, or why it didn't work. Empty while idle.
class MicStatus extends StatelessWidget {
  const MicStatus({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<SpeechController>();
    final theme = Theme.of(context);
    final phase = controller.phase;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    if (phase == SpeechPhase.idle) {
      if (controller.availability == SpeechAvailability.retryableFailure) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: VoiceAvailabilityPanel(
            availability: controller.availability,
            message: controller.lastError,
            onRetry: controller.start,
          ),
        );
      }
      if (controller.lastError.isEmpty ||
          controller.availability == SpeechAvailability.unsupported) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          controller.lastError,
          style: muted?.copyWith(color: theme.colorScheme.onSurface),
        ),
      );
    }

    final working =
        phase == SpeechPhase.initializing ||
        phase == SpeechPhase.downloadingModel ||
        phase == SpeechPhase.transcribing;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _phaseLabel(phase, controller.downloadSize),
            style: theme.textTheme.titleSmall,
          ),
          if (phase == SpeechPhase.downloadingModel)
            Text('One-time download · keep this screen open', style: muted),
          if (working) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: controller.progress > 0 ? controller.progress : null,
            ),
          ],
        ],
      ),
    );
  }
}

String _phaseLabel(SpeechPhase phase, String downloadSize) => switch (phase) {
  SpeechPhase.idle => 'Tap to dictate',
  SpeechPhase.requestingPermission => 'Checking microphone access…',
  SpeechPhase.downloadingModel =>
    downloadSize.isEmpty
        ? 'Downloading the voice model…'
        : 'Downloading the voice model ($downloadSize)…',
  SpeechPhase.initializing => 'Preparing voice input…',
  SpeechPhase.recording => 'Listening. Tap the button to stop.',
  SpeechPhase.transcribing => 'Transcribing…',
};

@visibleForTesting
class VoiceAvailabilityPanel extends StatelessWidget {
  const VoiceAvailabilityPanel({
    super.key,
    required this.availability,
    required this.message,
    this.onRetry,
  });

  final SpeechAvailability availability;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final retryable = availability == SpeechAvailability.retryableFailure;
    return Semantics(
      container: true,
      identifier: 'speech_unavailable',
      label: retryable
          ? 'Voice input could not start'
          : 'Voice input unavailable',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(AppTheme.radius),
        ),
        child: Row(
          children: [
            Icon(
              Icons.mic_off_outlined,
              size: 20,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    retryable
                        ? 'Voice input could not start'
                        : 'Voice input unavailable',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  if (message.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      message,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (retryable)
              TextButton(onPressed: onRetry, child: const Text('Retry'))
            else
              Tooltip(
                message: message,
                child: Icon(
                  Icons.info_outline,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
