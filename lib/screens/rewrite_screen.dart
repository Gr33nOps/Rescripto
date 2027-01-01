import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/app_messenger.dart';
import '../core/app_routes.dart';
import '../core/app_tab.dart';
import '../core/app_theme.dart';
import '../engine/engine_error_messages.dart';
import '../engine/engine_exception.dart';
import '../engine/engine_stage.dart';
import '../engine/engine_target.dart';
import '../models/ui_mode.dart';
import '../services/config_store.dart';
import '../services/network/network_policy.dart';
import '../services/providers/provider_registry.dart';
import '../services/routing/target_router.dart';
import '../services/share_intent_bridge.dart';
import '../state/models_controller.dart';
import '../state/rewrite_controller.dart';
import '../state/settings_controller.dart';
import '../widgets/mic_button.dart';
import '../widgets/page_parts.dart';
import '../widgets/processing_indicator.dart';
import '../widgets/result_view.dart';
import '../widgets/rewrite_controls.dart';
import '../widgets/tab_navigator.dart';
import '../widgets/tone_selector.dart';

/// The core "type, pick a tone, rewrite" screen.
///
/// The draft is the page. Everything that acts on it sits in the [_Dock]
/// along the bottom, within reach of a thumb.
class RewriteScreen extends StatefulWidget {
  const RewriteScreen({super.key});

  @override
  State<RewriteScreen> createState() => _RewriteScreenState();
}

class _RewriteScreenState extends State<RewriteScreen> {
  final _draftFocus = FocusNode();
  final _outcomeKey = GlobalKey();

  /// Below this height (landscape, or a small phone with the keyboard up)
  /// the dock scrolls with the page instead of covering most of it.
  static const _minHeightForDock = 300.0;

  @override
  void dispose() {
    _draftFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.read<RewriteController>();
    final isPro = context.select<SettingsController, bool>(
      (settings) => settings.uiMode == UiMode.pro,
    );
    final hasOutcome = context.select<RewriteController, bool>(
      (c) => c.isRunning || c.lastResult != null,
    );

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        title: Row(
          children: [
            Image(
              image: const AssetImage('assets/icon/app_icon_foreground.png'),
              height: 34,
              width: 34,
              color: Theme.of(context).colorScheme.onSurface,
              colorBlendMode: BlendMode.srcIn,
              excludeFromSemantics: true,
            ),
            const SizedBox(width: 6),
            const Flexible(
              child: Text('Rescripto', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          // Titles in an app bar stop growing at this size too. Past it, the
          // two buttons wouldn't fit beside each other on a small phone.
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Row(
              children: [
                const ProcessingIndicator(),
                Semantics(
                  identifier: 'ui_mode_toggle',
                  child: FilterChip(
                    tooltip: isPro
                        ? 'Switch to Simple mode'
                        : 'Switch to Pro mode',
                    label: const Text('Pro'),
                    selected: isPro,
                    onSelected: (_) => _toggleUiMode(context, isPro: isPro),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppTheme.margin),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final dockFits = constraints.maxHeight >= _minHeightForDock;
            final dock = _Dock(
              isPro: isPro,
              onRewrite: () => _rewrite(controller),
              onTranscript: (text) => _applyTranscript(controller, text),
            );
            return Column(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    // An empty page should take a tap anywhere, not only on
                    // the first line.
                    onTap: hasOutcome ? null : _draftFocus.requestFocus,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AppTheme.margin,
                        4,
                        AppTheme.margin,
                        24,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Always here, and empty when there is nothing to
                          // say: adding or removing it would move the draft
                          // to a new slot and drop its keyboard focus.
                          const _Banners(),
                          _Draft(focusNode: _draftFocus),
                          _Outcome(key: _outcomeKey),
                          if (!dockFits) dock,
                        ],
                      ),
                    ),
                  ),
                ),
                if (dockFits) dock,
              ],
            );
          },
        ),
      ),
    );
  }

  /// Brings the progress or the result into view under a long draft.
  void _revealOutcome() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final outcome = _outcomeKey.currentContext;
      if (outcome == null || !outcome.mounted) return;
      Scrollable.ensureVisible(
        outcome,
        duration: MediaQuery.disableAnimationsOf(outcome)
            ? Duration.zero
            : const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _applyTranscript(RewriteController controller, String transcript) {
    final current = controller.sourceText.trim();
    controller.setSource(
      current.isEmpty ? transcript : '$current\n$transcript',
    );
  }

  /// Flips the persisted mode and pins/restores `RewriteController`'s
  /// editor state to match — the two halves of a Simple↔Pro transition
  /// `SettingsController.setUiMode` deliberately leaves separate. See
  /// `RewriteController.enterSimpleMode`'s own doc for why hiding alone
  /// isn't enough.
  void _toggleUiMode(BuildContext context, {required bool isPro}) {
    final rewrite = context.read<RewriteController>();
    if (isPro) {
      rewrite.enterSimpleMode();
      context.read<SettingsController>().setUiMode(UiMode.simple);
    } else {
      rewrite.enterProMode();
      context.read<SettingsController>().setUiMode(UiMode.pro);
    }
  }

  Future<void> _rewrite(RewriteController controller) async {
    // On the field itself: unfocusing the scope would bring the keyboard back
    // the next time a sheet closes.
    _draftFocus.unfocus();
    _revealOutcome();
    try {
      await controller.rewrite();
      _revealOutcome();
    } on EmptySourceError {
      if (!mounted) return;
      showAppSnackBar('Type or paste some text first.');
    } on ModelNotInstalledException {
      if (!mounted) return;
      TabNavigator.of(context).goToTab(AppTab.models);
    } on EngineException catch (e) {
      if (!mounted) return;
      final fallback = controller.pendingFallback;
      if (fallback != null) {
        await _offerFallback(controller, fallback);
        return;
      }
      showAppSnackBar(describeEngineError(e));
    }
  }

  /// Reacts to a Hybrid-mode fallback `rewrite()` just offered.
  ///
  /// Cloud→local never needs asking (see `RewriteController.pendingFallback`'s
  /// own doc) and retries immediately. Local→cloud sends text the user never
  /// explicitly chose to send off-device, so it asks first, naming the
  /// provider and model in full.
  Future<void> _offerFallback(
    RewriteController controller,
    EngineTarget fallback,
  ) async {
    if (!controller.pendingFallbackNeedsConsent) {
      await _retryFallback(controller);
      return;
    }

    final providerId = fallback.providerId;
    final provider = providerId == null
        ? null
        : context.read<ProviderRegistry>().byId(providerId);
    final label = provider?.displayName ?? 'the cloud provider';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Try this rewrite in the cloud?'),
        content: Text(
          'The on-device rewrite didn’t finish. Send this text to $label '
          'instead? This applies to this rewrite only.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Send to cloud'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (confirmed == true) {
      await _retryFallback(controller);
    } else {
      controller.dismissFallback();
    }
  }

  Future<void> _retryFallback(RewriteController controller) async {
    try {
      await controller.retryWithFallback();
      _revealOutcome();
    } on EngineException catch (e) {
      if (!mounted) return;
      showAppSnackBar(describeEngineError(e));
    }
  }
}

/// Notices above the draft. Rebuilds itself when setup changes on another
/// screen, so a solved problem doesn't keep being reported.
class _Banners extends StatelessWidget {
  const _Banners();

  @override
  Widget build(BuildContext context) {
    // `RewriteController.routing` is a plain getter over all of these, so
    // each has to be watched here. See `ProcessingIndicator`, which reads the
    // same decision.
    context.watch<SettingsController>();
    context.watch<NetworkPolicy>();
    context.watch<ProviderRegistry>();
    final scanning = context.watch<ModelsController>().scanning;
    final blocker = context.select<RewriteController, RoutingBlocker?>(
      (controller) => controller.routing.blocker,
    );
    final sendingBack = context
        .watch<ShareIntentBridge>()
        .awaitingProcessTextResult;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (blocker != null && !scanning)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _TargetNotReadyBanner(blocker: blocker),
          ),
        // The draft came from another app's selection toolbar. Nothing here
        // forces the trip back: leaving the screen counts as declining (see
        // `MainActivity.kt`).
        if (sendingBack)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Notice(
              icon: Icons.text_fields_outlined,
              text: 'Rewrite this, then tap "Insert & return" to send it back.',
            ),
          ),
      ],
    );
  }
}

/// The text to rewrite, straight on the page.
class _Draft extends StatefulWidget {
  const _Draft({required this.focusNode});

  final FocusNode focusNode;

  @override
  State<_Draft> createState() => _DraftState();
}

class _DraftState extends State<_Draft> {
  static const _maxLength = 8000;

  late final TextEditingController _text = TextEditingController(
    text: context.read<RewriteController>().sourceText,
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final source = context.select<RewriteController, String>(
      (controller) => controller.sourceText,
    );
    if (source != _text.text) {
      _text.value = TextEditingValue(
        text: source,
        selection: TextSelection.collapsed(offset: source.length),
      );
    }
    final controller = context.read<RewriteController>();
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          identifier: 'rewrite_input',
          label: 'Text to rewrite',
          child: TextField(
            controller: _text,
            focusNode: widget.focusNode,
            onChanged: controller.setSource,
            minLines: 3,
            maxLines: null,
            maxLength: _maxLength,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.newline,
            style: theme.textTheme.headlineSmall,
            decoration: InputDecoration(
              hintText: 'Type or paste the text you want to improve',
              hintMaxLines: 3,
              hintStyle: theme.textTheme.headlineSmall?.copyWith(color: muted),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              counterText: '',
            ),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              children: [
                Semantics(
                  identifier: 'rewrite_input_paste',
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.only(right: 12),
                    ),
                    onPressed: () => _paste(controller),
                    icon: const Icon(Icons.content_paste, size: 20),
                    label: const Text('Paste'),
                  ),
                ),
                if (source.isNotEmpty)
                  Semantics(
                    identifier: 'rewrite_input_clear',
                    child: TextButton(
                      onPressed: () => controller.setSource(''),
                      child: const Text('Clear'),
                    ),
                  ),
              ],
            ),
            if (source.isNotEmpty)
              Text(
                '${source.length}/$_maxLength',
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _paste(RewriteController controller) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (text.isNotEmpty) controller.setSource(text);
  }
}

/// Tone, options, microphone and the Rewrite button.
class _Dock extends StatelessWidget {
  const _Dock({
    required this.isPro,
    required this.onRewrite,
    required this.onTranscript,
  });

  final bool isPro;
  final VoidCallback onRewrite;
  final ValueChanged<String> onTranscript;

  @override
  Widget build(BuildContext context) {
    final toneId = context.select<RewriteController, String>((c) => c.toneId);
    const sides = EdgeInsets.symmetric(horizontal: AppTheme.margin);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        const SizedBox(height: 6),
        ToneSelector(
          selectedId: toneId,
          onChanged: context.read<RewriteController>().setTone,
          // The menu icon's own padding makes up the rest of the margin.
          padding: const EdgeInsets.only(left: 8, right: AppTheme.margin),
        ),
        if (isPro) const _OptionsRow(),
        const SizedBox(height: 6),
        const Padding(padding: sides, child: MicStatus()),
        Padding(
          padding: sides,
          child: Row(
            children: [
              MicButton(onResult: onTranscript),
              const SizedBox(width: 10),
              Expanded(child: _RewriteButton(onRewrite: onRewrite)),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

/// Pro mode: what the options are set to. Opens [_OptionsSheet].
class _OptionsRow extends StatelessWidget {
  const _OptionsRow();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RewriteController>();
    final audiences = context.watch<ConfigStore>().audiences;
    final versions = controller.variantCount;
    final summary = [
      controller.intensity.label,
      '${controller.length.label} length',
      for (final audience in audiences)
        if (controller.audience.contains(audience.id)) audience.label,
      if (versions > 1) '$versions versions',
      if (controller.customInstruction.trim().isNotEmpty) 'Extra instructions',
    ].join(' · ');

    return Semantics(
      identifier: 'rewrite_options',
      button: true,
      child: InkWell(
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          builder: (_) => const _OptionsSheet(),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppTheme.margin),
            child: Row(
              children: [
                const Icon(Icons.tune, size: 20),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    summary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.expand_less),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OptionsSheet extends StatelessWidget {
  const _OptionsSheet();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RewriteController>();
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppTheme.margin,
        0,
        AppTheme.margin,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Options', style: theme.textTheme.headlineMedium),
          const SizedBox(height: 20),
          RewriteControls(
            intensity: controller.intensity,
            length: controller.length,
            onIntensityChanged: controller.setIntensity,
            onLengthChanged: controller.setLength,
          ),
          const SizedBox(height: 24),
          Text('Audience', style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          _AudienceSelector(
            selected: controller.audience,
            onToggle: controller.toggleAudience,
          ),
          const SizedBox(height: 24),
          Text('Versions', style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              identifier: 'variant_count_selector',
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 1, label: Text('1')),
                  ButtonSegment(value: 2, label: Text('2')),
                  ButtonSegment(value: 3, label: Text('3')),
                ],
                selected: {controller.variantCount},
                onSelectionChanged: (s) => controller.setVariantCount(s.first),
                showSelectedIcon: false,
              ),
            ),
          ),
          const SizedBox(height: 20),
          _InstructionInput(
            value: controller.customInstruction,
            onChanged: controller.setCustomInstruction,
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}

/// Progress while a rewrite runs, then its result.
class _Outcome extends StatefulWidget {
  const _Outcome({super.key});

  @override
  State<_Outcome> createState() => _OutcomeState();
}

class _OutcomeState extends State<_Outcome> {
  /// Which variant `ResultView` is currently showing. Mirrored here because
  /// "Insert & return" has to send the variant the user is actually looking
  /// at — it used to send `lastResult.primary.text`, which is always V1.
  int _selectedVariant = 0;

  /// The text "Insert & return" should hand back, clamped because a new
  /// result can arrive with fewer variants than the last selection.
  String _selectedText(RewriteController controller) {
    final outputs = controller.lastResult?.outputs ?? const [];
    if (outputs.isEmpty) return '';
    return outputs[_selectedVariant.clamp(0, outputs.length - 1)].text;
  }

  @override
  Widget build(BuildContext context) {
    final (running, result) = context.select(
      (RewriteController c) => (c.isRunning, c.lastResult),
    );
    final shareIntent = context.watch<ShareIntentBridge>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (running || result != null) ...[
          const SizedBox(height: 8),
          // Where your text ends and the rewrite begins.
          Divider(
            height: 2,
            thickness: 2,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 14),
        ],
        if (running) ...[const _Progress(), const SizedBox(height: 20)],
        if (result != null) ...[
          ResultView(
            result: result,
            onVariantSelected: (index) {
              if (index != _selectedVariant) {
                setState(() => _selectedVariant = index);
              }
            },
          ),
          if (shareIntent.awaitingProcessTextResult) ...[
            const SizedBox(height: 16),
            Semantics(
              identifier: 'insert_result',
              child: FilledButton.icon(
                onPressed: () => shareIntent.finishProcessText(
                  _selectedText(context.read<RewriteController>()),
                ),
                icon: const Icon(Icons.keyboard_return_outlined),
                label: const Text('Insert & return'),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _InstructionInput extends StatefulWidget {
  const _InstructionInput({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<_InstructionInput> createState() => _InstructionInputState();
}

class _InstructionInputState extends State<_InstructionInput> {
  late final TextEditingController _text = TextEditingController(
    text: widget.value,
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_text.text != widget.value) {
      _text.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
    return Semantics(
      identifier: 'rewrite_instruction_input',
      child: TextField(
        controller: _text,
        onChanged: widget.onChanged,
        decoration: const InputDecoration(
          labelText: 'Extra instructions (optional)',
          hintText: 'For example: Make it sound more optimistic',
        ),
      ),
    );
  }
}

class _AudienceSelector extends StatelessWidget {
  const _AudienceSelector({required this.selected, required this.onToggle});

  /// Audience *ids* — see `RewriteController.toggleAudience`'s own doc for
  /// why this is an id list, not a label list.
  final List<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final audiences = context.watch<ConfigStore>().audiences;
    return SizedBox(
      width: double.infinity,
      child: Semantics(
        container: true,
        identifier: 'audience_selector',
        child: Wrap(
          alignment: WrapAlignment.start,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final audience in audiences)
              Semantics(
                identifier: 'audience_option_${audience.id}',
                child: FilterChip(
                  label: Text(audience.label),
                  selected: selected.contains(audience.id),
                  onSelected: (_) => onToggle(audience.id),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RewriteButton extends StatelessWidget {
  const _RewriteButton({required this.onRewrite});

  final VoidCallback onRewrite;

  @override
  Widget build(BuildContext context) {
    final (running, cancelling) = context.select(
      (RewriteController c) => (c.isRunning, c.isCancelling),
    );
    final stop = context.read<RewriteController>().stop;
    return Semantics(
      identifier: 'rewrite_button',
      child: FilledButton(
        onPressed: cancelling
            ? null
            : () {
                HapticFeedback.mediumImpact();
                running ? stop() : onRewrite();
              },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (running) ...[const ButtonSpinner(), const SizedBox(width: 10)],
            Flexible(
              child: Text(
                cancelling
                    ? 'Stopping…'
                    : running
                    ? 'Stop rewrite'
                    : 'Rewrite',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the engine is doing, with the text as it arrives.
class _Progress extends StatelessWidget {
  const _Progress();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RewriteController>();
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final onDevice = controller.capabilities.needsLocalInstall;
    final hint = controller.isCancelling || !onDevice
        ? null
        : switch (controller.stage) {
            EngineStage.preparing =>
              'The first rewrite after opening the app takes longer while the '
                  'model loads.',
            EngineStage.streaming =>
              'On some phones, an on-device rewrite can take a few minutes.',
            _ => null,
          };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          controller.isCancelling
              ? 'Stopping the current rewrite…'
              : stageLabel(controller.stage, controller.capabilities),
          style: theme.textTheme.titleMedium,
        ),
        if (hint != null) ...[
          const SizedBox(height: 4),
          Text(hint, style: theme.textTheme.bodySmall?.copyWith(color: muted)),
        ],
        const SizedBox(height: 12),
        const LinearProgressIndicator(minHeight: 2),
        if (controller.streamingText.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            controller.streamingText,
            style: theme.textTheme.headlineSmall?.copyWith(color: muted),
          ),
        ],
      ],
    );
  }
}

/// Replaces the old `_ModelMissingBanner`, which had two bugs beyond its
/// copy: it rendered purely from `models.isInstalled(...)` with no
/// capability check at all, so it could appear over a perfectly working
/// cloud rewrite once Cloud/Hybrid mode existed; and its copy ("Everything
/// runs on your phone. No accounts, no cloud.") was only ever true on the
/// local branch. This is driven by `RoutingDecision.blocker` instead, with
/// a route to the actual fix per case.
class _TargetNotReadyBanner extends StatelessWidget {
  const _TargetNotReadyBanner({required this.blocker});

  final RoutingBlocker blocker;

  (String, String, IconData) get _copy => switch (blocker) {
    RoutingBlocker.noLocalModel => (
      'Download an on-device model',
      'Pick one in the Models tab to start rewriting on this phone.',
      Icons.download_done_outlined,
    ),
    RoutingBlocker.noCloudProvider => (
      'Add a cloud provider',
      'Cloud rewriting needs a provider with an API key and a model.',
      Icons.cloud_outlined,
    ),
    RoutingBlocker.cloudDisabledByPolicy => (
      'Cloud rewriting is turned off',
      'Turn it on in Privacy settings, or switch to Local mode.',
      Icons.privacy_tip_outlined,
    ),
  };

  void _onTap(BuildContext context) {
    switch (blocker) {
      case RoutingBlocker.noLocalModel:
        TabNavigator.of(context).goToTab(AppTab.models);
      case RoutingBlocker.noCloudProvider:
        Navigator.of(context).pushNamed(AppRoutes.providers);
      case RoutingBlocker.cloudDisabledByPolicy:
        Navigator.of(context).pushNamed(AppRoutes.privacy);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (title, text, icon) = _copy;
    return Notice(
      icon: icon,
      title: title,
      text: text,
      onTap: () => _onTap(context),
    );
  }
}
