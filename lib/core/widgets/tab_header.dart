import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/profile/application/profile_controller.dart';
import '../router/app_router.dart';
import '../theme/app_theme.dart';
import 'app_avatar.dart';
import 'app_text_field.dart';

/// Header of the Chats and Contacts tabs: title, the user's avatar (opens
/// their profile) and a search field.
class TabHeader extends ConsumerWidget {
  const TabHeader({
    super.key,
    required this.title,
    required this.searchController,
    required this.searchHint,
    this.onSearchChanged,
  });

  final String title;
  final TextEditingController searchController;
  final String searchHint;
  final ValueChanged<String>? onSearchChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(myProfileProvider).value;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.control),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: context.text.titleLarge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: 'Open profile',
                  onPressed: () => context.push(Routes.profile),
                  constraints: const BoxConstraints.tightFor(
                    width: AppSizes.control,
                    height: AppSizes.control,
                  ),
                  padding: EdgeInsets.zero,
                  icon: AppAvatar(
                    name: me?.displayName ?? '',
                    imageUrl: me?.avatarUrl,
                    size: AppSizes.avatarSm,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppSearchField(
            controller: searchController,
            hint: searchHint,
            onChanged: onSearchChanged,
          ),
        ],
      ),
    );
  }
}
