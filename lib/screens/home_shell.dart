import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_tab.dart';
import '../services/share_intent_bridge.dart';
import '../state/history_controller.dart';
import '../state/rewrite_controller.dart';
import '../widgets/tab_navigator.dart';
import 'history_screen.dart';
import 'models_screen.dart';
import 'rewrite_screen.dart';
import 'settings_screen.dart';

/// Bottom-nav shell hosting the main tabs.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  AppTab _tab = AppTab.rewrite;

  /// Tabs opened so far. The others aren't built yet, which keeps the first
  /// frame after launch down to the one screen on show.
  final _opened = {AppTab.rewrite};

  void _goToTab(AppTab tab) {
    setState(() {
      _tab = tab;
      _opened.add(tab);
    });
    if (tab == AppTab.history) {
      context.read<HistoryController>().refresh();
    }
  }

  /// Text arrived via PROCESS_TEXT/SEND/the Quick Settings tile lands in
  /// [ShareIntentBridge] as pending state, not a callback — [build] reacts
  /// to it and schedules the actual mutation ([RewriteController.setSource]
  /// plus the tab switch) for after the frame, since neither belongs inside
  /// `build()` itself. Scheduling this more than once for the *same*
  /// [incoming] before [ShareIntentBridge.consume] runs is harmless — see
  /// its own doc for why passing the specific instance back is what makes
  /// that safe now that pending intents are a real queue, not one field a
  /// second arrival could silently overwrite.
  void _applyPendingIncomingText(
    BuildContext context,
    ShareIntentBridge bridge,
    IncomingText incoming,
  ) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<RewriteController>().setSource(incoming.text);
      _goToTab(AppTab.rewrite);
      bridge.consume(incoming);
    });
  }

  @override
  Widget build(BuildContext context) {
    final bridge = context.watch<ShareIntentBridge>();
    final pending = bridge.pending;
    if (pending != null) {
      _applyPendingIncomingText(context, bridge, pending);
    }

    return TabNavigator(
      goToTab: _goToTab,
      child: Scaffold(
        body: IndexedStack(
          index: _tab.index,
          children: [
            for (final tab in AppTab.values)
              if (!_opened.contains(tab))
                const SizedBox.shrink()
              else
                switch (tab) {
                  AppTab.rewrite => const RewriteScreen(),
                  AppTab.history => const HistoryScreen(),
                  AppTab.models => const ModelsScreen(),
                  AppTab.settings => const SettingsScreen(),
                },
          ],
        ),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Divider(),
            NavigationBar(
              selectedIndex: _tab.index,
              onDestinationSelected: (i) => _goToTab(AppTab.values[i]),
              destinations: [
                Semantics(
                  identifier: 'nav_rewrite',
                  child: const NavigationDestination(
                    icon: Icon(Icons.edit_outlined),
                    selectedIcon: Icon(Icons.edit),
                    label: 'Rewrite',
                  ),
                ),
                Semantics(
                  identifier: 'nav_history',
                  child: const NavigationDestination(
                    icon: Icon(Icons.history),
                    label: 'History',
                  ),
                ),
                Semantics(
                  identifier: 'nav_models',
                  child: const NavigationDestination(
                    icon: Icon(Icons.inventory_2_outlined),
                    selectedIcon: Icon(Icons.inventory_2),
                    label: 'Models',
                  ),
                ),
                Semantics(
                  identifier: 'nav_settings',
                  child: const NavigationDestination(
                    icon: Icon(Icons.settings_outlined),
                    selectedIcon: Icon(Icons.settings),
                    label: 'Settings',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
