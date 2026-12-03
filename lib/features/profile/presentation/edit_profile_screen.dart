import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/error_messages.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_scaffold_parts.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/state_views.dart';
import '../application/profile_controller.dart';
import 'profile_screen.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _about = TextEditingController();
  bool _filled = false;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _about.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      await ref
          .read(myProfileProvider.notifier)
          .save(name: _name.text, about: _about.text);
      if (!mounted) return;
      showAppSnackBar(context, 'Profile saved.');
      context.pop();
    } catch (error) {
      if (mounted) {
        showAppSnackBar(
          context,
          friendlyError(error, fallback: "Couldn't save your profile."),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(myProfileProvider);

    // Fill the fields once, when the profile first becomes available.
    final loaded = profile.value;
    if (!_filled && loaded != null) {
      _filled = true;
      _name.text = loaded.name;
      _about.text = loaded.about;
    }

    return Scaffold(
      body: SafeArea(
        child: ContentWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              children: [
                const ProfileHeader(title: 'Edit profile'),
                Expanded(
                  child: switch (profile) {
                    AsyncData(value: != null) => Form(
                      key: _formKey,
                      child: Column(
                        children: [
                          Expanded(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.only(
                                top: AppSpacing.xl,
                              ),
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              child: Column(
                                children: [
                                  AppTextField(
                                    label: 'Name',
                                    controller: _name,
                                    maxLength: 80,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    textInputAction: TextInputAction.next,
                                    validator: (value) =>
                                        (value == null || value.trim().isEmpty)
                                        ? 'Enter your name.'
                                        : null,
                                  ),
                                  const SizedBox(height: AppSpacing.md),
                                  AppTextField(
                                    label: 'About',
                                    hint: 'A few words about yourself',
                                    helper: 'Up to 280 characters.',
                                    controller: _about,
                                    maxLength: 280,
                                    maxLines: 5,
                                    textCapitalization:
                                        TextCapitalization.sentences,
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
                              label: 'Save',
                              isLoading: _saving,
                              onPressed: _save,
                            ),
                          ),
                        ],
                      ),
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
