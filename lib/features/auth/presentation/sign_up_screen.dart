import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/errors/error_messages.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_scaffold_parts.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/state_views.dart';
import '../data/auth_repository.dart';
import 'auth_scaffold.dart';

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;

  /// Set once the account exists but the email still has to be confirmed.
  String? _confirmEmail;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    try {
      final signedIn = await ref
          .read(authRepositoryProvider)
          .signUp(
            name: _name.text,
            email: _email.text,
            password: _password.text,
          );
      // When signed in, the router redirects to the chat list.
      if (!signedIn && mounted) {
        setState(() => _confirmEmail = _email.text.trim());
      }
    } catch (error) {
      if (mounted) showAppSnackBar(context, friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    final email = _confirmEmail;
    if (email == null || _loading) return;
    setState(() => _loading = true);
    try {
      await ref.read(authRepositoryProvider).resendConfirmation(email);
      if (mounted) showAppSnackBar(context, 'Email sent. Check your inbox.');
    } catch (error) {
      if (mounted) showAppSnackBar(context, friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final confirmEmail = _confirmEmail;
    if (confirmEmail != null) {
      return _CheckInbox(
        email: confirmEmail,
        isBusy: _loading,
        onSignIn: () => context.pushReplacement(Routes.signIn),
        onResend: _resend,
      );
    }

    return Form(
      key: _formKey,
      child: AutofillGroup(
        child: AuthScaffold(
          title: 'Create account',
          subtitle: 'Add your name, email and a password\nto get started.',
          onBack: () =>
              context.canPop() ? context.pop() : context.go(Routes.welcome),
          actions: [
            PrimaryButton(
              label: 'Create account',
              isLoading: _loading,
              onPressed: _submit,
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton(
              onPressed: _loading
                  ? null
                  : () => context.pushReplacement(Routes.signIn),
              child: const Text('Already have an account? Sign in'),
            ),
          ],
          children: [
            AppTextField(
              label: 'Name',
              hint: 'Your name',
              controller: _name,
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? 'Enter your name.'
                  : null,
              maxLength: 80,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Email',
              hint: 'you@example.com',
              controller: _email,
              validator: validateEmail,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Password',
              helper: 'Use at least 6 characters.',
              controller: _password,
              validator: validatePassword,
              obscureText: true,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.newPassword],
              onFieldSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shown after sign up when the project requires email confirmation.
class _CheckInbox extends StatelessWidget {
  const _CheckInbox({
    required this.email,
    required this.isBusy,
    required this.onSignIn,
    required this.onResend,
  });

  final String email;
  final bool isBusy;
  final VoidCallback onSignIn;
  final VoidCallback onResend;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ContentWidth(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.xxl,
            ),
            child: Column(
              children: [
                Expanded(
                  child: MessageView(
                    icon: Symbols.mark_email_unread,
                    title: 'Check your inbox',
                    message:
                        'We sent a confirmation link to $email. '
                        'Open it, then come back and sign in.',
                  ),
                ),
                PrimaryButton(label: 'Go to sign in', onPressed: onSignIn),
                const SizedBox(height: AppSpacing.sm),
                TextButton(
                  onPressed: isBusy ? null : onResend,
                  child: const Text('Resend email'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
