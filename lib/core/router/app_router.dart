import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/sign_in_screen.dart';
import '../../features/auth/presentation/sign_up_screen.dart';
import '../../features/auth/presentation/welcome_screen.dart';
import '../../features/chats/presentation/chat_list_screen.dart';
import '../../features/chats/presentation/home_shell.dart';
import '../../features/contacts/presentation/contacts_screen.dart';
import '../../features/conversation/presentation/conversation_screen.dart';
import '../../features/profile/presentation/edit_profile_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../models/profile.dart';
import '../supabase/supabase_providers.dart';

abstract final class Routes {
  static const welcome = '/welcome';
  static const signIn = '/sign-in';
  static const signUp = '/sign-up';
  static const chats = '/chats';
  static const contacts = '/contacts';
  static const settings = '/settings';
  static const profile = '/profile';
  static const editProfile = '/profile/edit';

  static String conversation(String id) => '/chats/$id';

  static const _signedOutOnly = {welcome, signIn, signUp};
}

final _rootKey = GlobalKey<NavigatorState>();

/// Tells go_router to re-run `redirect` when the user signs in or out.
class _AuthListenable extends ChangeNotifier {
  void changed() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final auth = _AuthListenable();
  ref.listen(currentUserIdProvider, (_, _) => auth.changed());
  ref.onDispose(auth.dispose);

  final router = GoRouter(
    navigatorKey: _rootKey,
    initialLocation: Routes.chats,
    refreshListenable: auth,
    redirect: (context, state) {
      final signedIn = ref.read(currentUserIdProvider) != null;
      final onAuthPage = Routes._signedOutOnly.contains(state.matchedLocation);
      if (!signedIn && !onAuthPage) return Routes.welcome;
      if (signedIn && onAuthPage) return Routes.chats;
      return null;
    },
    routes: [
      GoRoute(path: Routes.welcome, builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: Routes.signIn, builder: (_, _) => const SignInScreen()),
      GoRoute(path: Routes.signUp, builder: (_, _) => const SignUpScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => HomeShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.chats,
                builder: (_, _) => const ChatListScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    parentNavigatorKey: _rootKey,
                    builder: (_, state) => ConversationScreen(
                      conversationId: state.pathParameters['id']!,
                      // Lets the header render before the first fetch.
                      initialOther: state.extra is Profile
                          ? state.extra! as Profile
                          : null,
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.contacts,
                builder: (_, _) => const ContactsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.settings,
                builder: (_, _) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: Routes.profile,
        parentNavigatorKey: _rootKey,
        builder: (_, _) => const ProfileScreen(),
        routes: [
          GoRoute(
            path: 'edit',
            parentNavigatorKey: _rootKey,
            builder: (_, _) => const EditProfileScreen(),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
