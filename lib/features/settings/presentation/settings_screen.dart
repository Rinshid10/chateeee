import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/errors/error_messages.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../../core/widgets/app_scaffold_parts.dart';
import '../../../core/widgets/state_views.dart';
import '../../app_lock/application/app_lock_controller.dart';
import '../../app_lock/presentation/mpin_setup_screen.dart';
import '../../auth/data/auth_repository.dart';
import '../../profile/application/profile_controller.dart';
import '../application/theme_mode_controller.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _logOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You can sign back in at any time.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: context.colors.error),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      // The router returns to the welcome screen once the session is gone.
      await ref.read(authRepositoryProvider).signOut();
    } catch (error) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          friendlyError(error, fallback: "Couldn't log out. Try again."),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final text = context.text;
    final profile = ref.watch(myProfileProvider);
    final mode = ref.watch(themeModeProvider);
    final theme = ref.read(themeModeProvider.notifier);

    final hasPin = ref.watch(appLockProvider.select((lock) => lock.hasPin));
    final followsDevice = mode == ThemeMode.system;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ContentWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppSizes.control,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Settings', style: text.titleLarge),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    // Profile summary.
                    AppCard(
                      onTap: () => context.push(Routes.profile),
                      child: switch (profile) {
                        AsyncData(:final value?) => Row(
                          children: [
                            AppAvatar(
                              name: value.displayName,
                              imageUrl: value.avatarUrl,
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    value.displayName,
                                    style: text.titleMedium,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    value.about.trim().isEmpty
                                        ? 'Add a few words about yourself.'
                                        : value.about.trim(),
                                    style: text.bodyLarge?.copyWith(
                                      color: colors.textSecondary,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Icon(
                              Symbols.chevron_right,
                              size: 22,
                              color: colors.textSecondary,
                            ),
                          ],
                        ),
                        AsyncError(:final error) => Row(
                          children: [
                            Icon(
                              Symbols.cloud_off,
                              color: colors.textSecondary,
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Text(
                                friendlyError(error),
                                style: text.bodyLarge?.copyWith(
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  ref.invalidate(myProfileProvider),
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                        _ => const SizedBox(
                          height: AppSizes.avatarMd,
                          child: LoadingView(),
                        ),
                      },
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // Appearance: device / light / dark.
                    AppCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _SettingsRow(
                            icon: Symbols.brightness_auto,
                            label: 'Use device theme',
                            trailing: AppSwitch(
                              semanticLabel: 'Use device theme',
                              value: followsDevice,
                              onChanged: (on) => theme.set(
                                on
                                    ? ThemeMode.system
                                    : (isDark
                                          ? ThemeMode.dark
                                          : ThemeMode.light),
                              ),
                            ),
                          ),
                          const Divider(),
                          _SettingsRow(
                            icon: Symbols.dark_mode,
                            label: 'Dark mode',
                            trailing: AppSwitch(
                              semanticLabel: 'Dark mode',
                              value: isDark,
                              onChanged: followsDevice
                                  ? null
                                  : (on) => theme.set(
                                      on ? ThemeMode.dark : ThemeMode.light,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // App lock with an MPIN.
                    AppCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _SettingsRow(
                            icon: Symbols.lock,
                            label: 'App lock (MPIN)',
                            trailing: AppSwitch(
                              semanticLabel: 'App lock (MPIN)',
                              value: hasPin,
                              onChanged: (on) async {
                                final done = await showMpinFlow(
                                  context,
                                  on ? MpinFlow.create : MpinFlow.remove,
                                );
                                if (done && context.mounted) {
                                  showAppSnackBar(
                                    context,
                                    on ? 'App lock is on.' : 'App lock is off.',
                                  );
                                }
                              },
                            ),
                          ),
                          if (hasPin) ...[
                            const Divider(),
                            InkWell(
                              onTap: () async {
                                final done = await showMpinFlow(
                                  context,
                                  MpinFlow.change,
                                );
                                if (done && context.mounted) {
                                  showAppSnackBar(context, 'MPIN changed.');
                                }
                              },
                              child: _SettingsRow(
                                icon: Symbols.password,
                                label: 'Change MPIN',
                                trailing: Icon(
                                  Symbols.chevron_right,
                                  size: 22,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // Log out.
                    AppCard(
                      padding: EdgeInsets.zero,
                      onTap: () => _logOut(context, ref),
                      child: _SettingsRow(
                        icon: Symbols.logout,
                        label: 'Log out',
                        color: colors.error,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.label,
    this.trailing,
    this.color,
  });

  final IconData icon;
  final String label;
  final Widget? trailing;

  /// Overrides the icon and label colour (used for "Log out").
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(
          children: [
            Icon(icon, color: color ?? colors.textSecondary),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                label,
                style: context.text.bodyLarge?.copyWith(color: color),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
