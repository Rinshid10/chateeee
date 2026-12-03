import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../core/errors/error_messages.dart';
import '../../../core/models/profile.dart';
import '../../../core/presence/online_users_controller.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_scaffold_parts.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/tab_header.dart';
import '../../../core/widgets/two_line_tile.dart';
import '../../chats/data/chats_repository.dart';
import '../application/contacts_controller.dart';

class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key});

  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';

  /// Id of the person whose conversation is being opened.
  String? _openingId;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  /// Opens the conversation with [person], reusing it if it already exists.
  Future<void> _openChat(Profile person) async {
    if (_openingId != null) return;
    setState(() => _openingId = person.id);
    try {
      final id = await ref
          .read(chatsRepositoryProvider)
          .getOrCreateDirectConversation(person.id);
      if (mounted) {
        unawaited(context.push(Routes.conversation(id), extra: person));
      }
    } catch (error) {
      if (mounted) {
        showAppSnackBar(
          context,
          friendlyError(error, fallback: "Couldn't open that chat."),
        );
      }
    } finally {
      if (mounted) setState(() => _openingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final contacts = ref.watch(contactsSearchProvider(_query));

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ContentWidth(
          child: Column(
            children: [
              TabHeader(
                title: 'Contacts',
                searchController: _search,
                searchHint: 'Search contacts',
                onSearchChanged: _onSearchChanged,
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: switch (contacts) {
                    AsyncData(:final value) when value.isEmpty =>
                      MessageView.empty(
                        key: const ValueKey('empty'),
                        icon: _query.isEmpty
                            ? Symbols.group
                            : Symbols.search_off,
                        title: _query.isEmpty
                            ? 'No one here yet'
                            : 'No one found',
                        message: _query.isEmpty
                            ? 'People appear here once they join Leaf Chat.'
                            : 'Check the spelling or try another name.',
                      ),
                    AsyncData(:final value) => RefreshIndicator(
                      key: const ValueKey('list'),
                      onRefresh: () async =>
                          ref.refresh(contactsSearchProvider(_query).future),
                      child: ListView.builder(
                        padding: const EdgeInsets.only(bottom: 16),
                        physics: const AlwaysScrollableScrollPhysics(),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        itemCount: value.length,
                        itemBuilder: (context, index) {
                          final person = value[index];
                          final online = ref.watch(
                            isUserOnlineProvider(person.id),
                          );
                          return TwoLineTile(
                            key: ValueKey(person.id),
                            showDivider: index > 0,
                            name: person.displayName,
                            avatarUrl: person.avatarUrl,
                            isOnline: online,
                            subtitle: online
                                ? 'Online'
                                : person.about.trim().isNotEmpty
                                ? person.about.trim()
                                : formatLastSeen(person.lastSeen),
                            subtitleColor: online
                                ? context.colors.accent
                                : null,
                            onTap: _openingId == null
                                ? () => _openChat(person)
                                : null,
                          );
                        },
                      ),
                    ),
                    AsyncError(:final error) => MessageView.error(
                      key: const ValueKey('error'),
                      title: "Couldn't load contacts",
                      message: friendlyError(error),
                      onRetry: () =>
                          ref.invalidate(contactsSearchProvider(_query)),
                    ),
                    _ => const LoadingView(key: ValueKey('loading')),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
