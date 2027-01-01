import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/app_theme.dart';
import '../core/icon_catalog.dart';
import '../services/config_store.dart';

/// Row of tone chips, with a button that opens the full list.
///
/// The row only ever shows the first few of the tones, so the button comes
/// first and stays put while the chips scroll.
class ToneSelector extends StatefulWidget {
  const ToneSelector({
    super.key,
    required this.selectedId,
    required this.onChanged,
    this.padding = EdgeInsets.zero,
  });

  final String selectedId;
  final ValueChanged<String> onChanged;

  /// Space before the button and after the last chip.
  final EdgeInsets padding;

  @override
  State<ToneSelector> createState() => _ToneSelectorState();
}

class _ToneSelectorState extends State<ToneSelector> {
  final _selectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _revealSelected();
  }

  @override
  void didUpdateWidget(ToneSelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedId != widget.selectedId) _revealSelected();
  }

  void _revealSelected() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _selectedKey.currentContext;
      if (chip == null || !chip.mounted) return;
      // Scrolls this row only. `Scrollable.ensureVisible` would also move
      // the page the row sits in.
      Scrollable.maybeOf(
        chip,
      )?.position.ensureVisible(chip.findRenderObject()!, alignment: 0.5);
    });
  }

  void _select(String id) {
    HapticFeedback.selectionClick();
    if (id != widget.selectedId) widget.onChanged(id);
  }

  Future<void> _openList() async {
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _ToneSheet(selectedId: widget.selectedId),
    );
    if (id != null && mounted) _select(id);
  }

  @override
  Widget build(BuildContext context) {
    final tones = context.watch<ConfigStore>().tones;
    final height = math.max(
      48.0,
      MediaQuery.textScalerOf(context).scale(15) * 1.5 + 22,
    );

    return Semantics(
      container: true,
      identifier: 'tone_selector',
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            Padding(
              padding: EdgeInsets.only(left: widget.padding.left),
              child: Semantics(
                identifier: 'tone_selector_all',
                child: IconButton(
                  tooltip: 'All tones',
                  onPressed: _openList,
                  icon: const Icon(Icons.menu),
                ),
              ),
            ),
            Expanded(
              // Not lazy: there are few chips, and the selected one has to be
              // built to be scrolled to.
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.only(left: 4, right: widget.padding.right),
                child: Row(
                  children: [
                    for (final tone in tones)
                      Padding(
                        key: tone.id == widget.selectedId ? _selectedKey : null,
                        padding: const EdgeInsets.only(right: 8),
                        child: Semantics(
                          identifier: 'tone_option_${tone.id}',
                          child: ChoiceChip(
                            selected: tone.id == widget.selectedId,
                            onSelected: (_) => _select(tone.id),
                            label: Text(tone.name),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToneSheet extends StatelessWidget {
  const _ToneSheet({required this.selectedId});

  final String selectedId;

  @override
  Widget build(BuildContext context) {
    final tones = context.watch<ConfigStore>().tones;
    return ListView.builder(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: tones.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.margin,
              0,
              AppTheme.margin,
              8,
            ),
            child: Text(
              'Tone',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          );
        }
        final tone = tones[index - 1];
        final selected = tone.id == selectedId;
        return Semantics(
          identifier: 'tone_sheet_${tone.id}',
          selected: selected,
          child: ListTile(
            leading: Icon(IconCatalog.resolve(tone.iconToken)),
            title: Text(tone.name),
            subtitle: tone.description.isEmpty ? null : Text(tone.description),
            trailing: selected ? const Icon(Icons.check) : null,
            onTap: () => Navigator.pop(context, tone.id),
          ),
        );
      },
    );
  }
}
