import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/errors/error_messages.dart';
import '../../../core/models/profile.dart';
import '../../../core/router/app_router.dart';
import '../../../core/supabase/supabase_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/image_pick.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../../core/widgets/app_scaffold_parts.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/state_views.dart';
import '../application/profile_controller.dart';

/// Back button and title used by the profile screens.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppSizes.control,
      child: Row(
        children: [
          Transform.translate(
            offset: const Offset(-8, 0),
            child: AppBackButton(
              onPressed: () =>
                  context.canPop() ? context.pop() : context.go(Routes.chats),
            ),
          ),
          Expanded(
            child: Text(
              title,
              style: context.text.titleLarge,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _uploading = false;

  Future<void> _changeAvatar() async {
    if (_uploading) return;
    try {
      final image = await pickImageFromGallery(maxSide: 800);
      if (image == null || !mounted) return;
      setState(() => _uploading = true);
      await ref
          .read(myProfileProvider.notifier)
          .updateAvatar(bytes: image.bytes, extension: image.extension);
      if (mounted) showAppSnackBar(context, 'Photo updated.');
    } catch (error) {
      if (mounted) {
        showAppSnackBar(
          context,
          friendlyError(error, fallback: "Couldn't update your photo."),
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(myProfileProvider);
    final email = ref.watch(currentUserEmailProvider);

    return Scaffold(
      body: SafeArea(
        child: ContentWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              children: [
                const ProfileHeader(title: 'Profile'),
                Expanded(
                  child: switch (profile) {
                    AsyncData(:final value?) => _ProfileBody(
                      profile: value,
                      email: email,
                      isUploading: _uploading,
                      onChangeAvatar: _changeAvatar,
                    ),
                    AsyncError(:final error) => MessageView.error(
                      title: "Couldn't load your profile",
                      message: friendlyError(error),
                      onRetry: () => ref.invalidate(myProfileProvider),
                    ),
                    _ => const LoadingView(),
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileBody extends StatelessWidget {
  const _ProfileBody({
    required this.profile,
    required this.email,
    required this.isUploading,
    required this.onChangeAvatar,
  });

  final Profile profile;
  final String email;
  final bool isUploading;
  final VoidCallback onChangeAvatar;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;
    final hasAbout = profile.about.trim().isNotEmpty;

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: AppSpacing.xl),
            child: Column(
              children: [
                Semantics(
                  button: true,
                  label: 'Change profile photo',
                  child: GestureDetector(
                    onTap: onChangeAvatar,
                    child: SizedBox.square(
                      dimension: AppSizes.avatarLg,
                      child: Stack(
                        children: [
                          AppAvatar(
                            name: profile.displayName,
                            imageUrl: profile.avatarUrl,
                            size: AppSizes.avatarLg,
                          ),
                          if (isUploading)
                            Positioned.fill(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: colors.background.withValues(
                                    alpha: 0.6,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                                child: const LoadingView(),
                              ),
                            ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 32,
                              height: 32,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: colors.primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: colors.background,
                                  width: 2,
                                ),
                              ),
                              child: SvgPicture.asset(
                                'assets/icons/camera.svg',
                                width: 16,
                                height: 16,
                                colorFilter: ColorFilter.mode(
                                  colors.onPrimary,
                                  BlendMode.srcIn,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  profile.displayName,
                  style: text.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                if (email.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    email,
                    style: text.titleSmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                SizedBox(
                  width: double.infinity,
                  child: AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'About',
                          style: text.titleSmall?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          hasAbout
                              ? profile.about.trim()
                              : 'Add a few words about yourself.',
                          style: text.bodyLarge?.copyWith(
                            color: hasAbout
                                ? colors.textPrimary
                                : colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(
            top: AppSpacing.lg,
            bottom: AppSpacing.xxl,
          ),
          child: PrimaryButton(
            label: 'Edit profile',
            icon: Symbols.edit,
            onPressed: () => context.push(Routes.editProfile),
          ),
        ),
      ],
    );
  }
}
