import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/presence/online_users_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_scaffold_parts.dart';
import '../../profile/data/profile_repository.dart';
import '../application/chat_list_controller.dart';

/// Hosts the three tabs and the bottom navigation bar. While it is mounted
/// the user is tracked as online and their `last_seen` is kept fresh.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _touchLastSeen();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _touchLastSeen();
      // Catch up on anything missed while in the background.
      unawaited(ref.read(chatListProvider.notifier).refresh(silent: true));
    } else if (state == AppLifecycleState.paused) {
      _touchLastSeen();
    }
  }

  void _touchLastSeen() {
    unawaited(
      ref
          .read(profileRepositoryProvider)
          .touchLastSeen()
          .catchError((Object _) {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the presence channel open for the whole signed-in session.
    ref.watch(onlineUsersProvider);

    final shell = widget.shell;
    return Scaffold(
      body: shell,
      bottomNavigationBar: HomeBottomNav(
        index: shell.currentIndex,
        onSelect: (index) =>
            shell.goBranch(index, initialLocation: index == shell.currentIndex),
      ),
    );
  }
}

/// The three-tab bottom navigation bar from the design.
class HomeBottomNav extends StatelessWidget {
  const HomeBottomNav({super.key, required this.index, required this.onSelect});

  final int index;
  final ValueChanged<int> onSelect;

  static const _items = [
    (icon: Symbols.chat_bubble, label: 'Chats'),
    (icon: Symbols.group, label: 'Contacts'),
    (icon: Symbols.settings, label: 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outline)),
      ),
      child: SafeArea(
        top: false,
        child: ContentWidth(
          shrinkWrap: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                for (var i = 0; i < _items.length; i++) ...[
                  if (i > 0) const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _NavItem(
                      icon: _items[i].icon,
                      label: _items[i].label,
                      selected: i == index,
                      onTap: () => onSelect(i),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.control),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? colors.primaryContainer
                      : colors.primaryContainer.withValues(alpha: 0),
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
                child: Icon(
                  icon,
                  size: 22,
                  fill: selected ? 1 : 0,
                  color: selected
                      ? colors.onPrimaryContainer
                      : colors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelSmall?.copyWith(
                  color: selected ? colors.textPrimary : colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
