import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Turns any error into a short message that is safe to show to a user.
/// Raw exception text is only written to the debug console.
String friendlyError(Object error, {String? fallback}) {
  debugPrint('Error: $error');

  if (error is AuthException) return _authMessage(error);

  if (error is PostgrestException) {
    switch (error.code) {
      case '42501':
        return "You don't have permission to do that.";
      case 'P0002':
        return "We couldn't find that user.";
      case '23514':
        return "That doesn't look valid. Please check and try again.";
    }
    return fallback ?? 'Something went wrong. Please try again.';
  }

  if (error is StorageException) {
    if (error.statusCode == '413') {
      return 'That file is too large.';
    }
    return "We couldn't upload that file. Please try again.";
  }

  if (error is TimeoutException) {
    return 'That took too long. Please try again.';
  }

  if (_looksLikeNetworkError(error)) {
    return 'No internet connection. Check your network and try again.';
  }

  return fallback ?? 'Something went wrong. Please try again.';
}

String _authMessage(AuthException error) {
  switch (error.code) {
    case 'invalid_credentials':
      return 'Incorrect email or password.';
    case 'email_not_confirmed':
      return 'Please confirm your email first. Check your inbox for the link.';
    case 'user_already_exists':
    case 'email_exists':
      return 'An account with this email already exists. Try signing in.';
    case 'weak_password':
      return 'Please choose a stronger password (at least 6 characters).';
    case 'over_email_send_rate_limit':
    case 'over_request_rate_limit':
      return 'Too many attempts. Please wait a minute and try again.';
    case 'email_address_invalid':
    case 'validation_failed':
      return 'Please enter a valid email address.';
    case 'signup_disabled':
      return 'Sign ups are currently closed.';
    case 'user_banned':
      return 'This account has been disabled.';
  }
  if (error is AuthRetryableFetchException || _looksLikeNetworkError(error)) {
    return 'No internet connection. Check your network and try again.';
  }
  return "We couldn't sign you in. Please try again.";
}

bool _looksLikeNetworkError(Object error) {
  if (!kIsWeb && error is SocketException) return true;
  final text = error.toString().toLowerCase();
  return text.contains('socketexception') ||
      text.contains('failed host lookup') ||
      text.contains('clientexception') ||
      text.contains('failed to fetch') ||
      text.contains('connection refused') ||
      text.contains('network is unreachable');
}
