import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_scaffold_parts.dart';

/// Layout shared by the sign in and sign up screens: back button, heading,
/// fields, and actions pinned to the bottom. Scrolls when the keyboard is up.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.children,
    required this.actions,
    this.onBack,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;

  /// Bottom area, e.g. the primary button and a link.
  final List<Widget> actions;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ContentWidth(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.xxl,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: AppSizes.control,
                          child: onBack == null
                              ? null
                              : Align(
                                  alignment: Alignment.centerLeft,
                                  // The icon lines up with the text margin.
                                  child: Transform.translate(
                                    offset: const Offset(-12, 0),
                                    child: AppBackButton(onPressed: onBack!),
                                  ),
                                ),
                        ),
                        const SizedBox(height: AppSpacing.xl),
                        Text(title, style: context.text.headlineLarge),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          subtitle,
                          style: context.text.bodyLarge?.copyWith(
                            color: context.colors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        ...children,
                        const Spacer(),
                        const SizedBox(height: AppSpacing.lg),
                        ...actions,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String? validateEmail(String? value) {
  final email = value?.trim() ?? '';
  if (email.isEmpty) return 'Enter your email.';
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
    return 'Enter a valid email address.';
  }
  return null;
}

String? validatePassword(String? value) {
  if (value == null || value.isEmpty) return 'Enter your password.';
  if (value.length < 6) return 'Use at least 6 characters.';
  return null;
}
