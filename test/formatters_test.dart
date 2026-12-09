import 'package:flutter_test/flutter_test.dart';
import 'package:lestsschatee/core/models/conversation_summary.dart';
import 'package:lestsschatee/core/utils/formatters.dart';

void main() {
  final now = DateTime(2026, 12, 3, 15, 0); // a Thursday

  group('formatChatListTime', () {
    test('shows the time for today', () {
      expect(
        formatChatListTime(DateTime(2026, 12, 3, 9, 5), now: now),
        '9:05 AM',
      );
    });

    test('shows Yesterday, then the weekday, then the date', () {
      expect(
        formatChatListTime(DateTime(2026, 12, 2, 23, 59), now: now),
        'Yesterday',
      );
      expect(formatChatListTime(DateTime(2026, 11, 30, 8), now: now), 'Mon');
      expect(formatChatListTime(DateTime(2026, 11, 1, 8), now: now), 'Nov 1');
      expect(
        formatChatListTime(DateTime(2025, 11, 1, 8), now: now),
        'Nov 1, 2025',
      );
    });
  });

  test('formatDayLabel', () {
    expect(formatDayLabel(DateTime(2026, 12, 3, 1), now: now), 'Today');
    expect(formatDayLabel(DateTime(2026, 12, 2, 1), now: now), 'Yesterday');
    expect(formatDayLabel(DateTime(2026, 11, 30), now: now), 'Mon, Nov 30');
  });

  test('formatLastSeen', () {
    expect(formatLastSeen(null, now: now), 'Offline');
    expect(
      formatLastSeen(now.subtract(const Duration(seconds: 20)), now: now),
      'Last seen just now',
    );
    expect(
      formatLastSeen(now.subtract(const Duration(minutes: 5)), now: now),
      'Last seen 5m ago',
    );
    expect(
      formatLastSeen(now.subtract(const Duration(hours: 1)), now: now),
      'Last seen 1h ago',
    );
    expect(
      formatLastSeen(now.subtract(const Duration(days: 3)), now: now),
      'Last seen 3d ago',
    );
  });

  test('initialsOf', () {
    expect(initialsOf('Maya Lin'), 'ML');
    expect(initialsOf('  liam  '), 'L');
    expect(initialsOf('Ana María de Souza'), 'AS');
    expect(initialsOf(''), '');
  });

  group('ConversationSummary', () {
    Map<String, dynamic> row({String content = 'Hi', String? attachment}) => {
      'conversation_id': 'c1',
      'last_message_at': '2026-12-03T10:00:00Z',
      'other_user_id': 'u2',
      'other_name': 'Liam Sato',
      'other_avatar_url': null,
      'other_about': '',
      'other_last_seen': '2026-12-03T09:00:00Z',
      'other_last_read_at': '2026-12-03T10:00:00Z',
      'last_message_content': content,
      'last_message_sender_id': 'u1',
      'last_message_attachment_url': attachment,
      'last_message_created_at': '2026-12-03T10:00:00Z',
      'unread_count': 2,
    };

    test('parses a row from get_my_conversations', () {
      final summary = ConversationSummary.fromJson(row());
      expect(summary.other.displayName, 'Liam Sato');
      expect(summary.unreadCount, 2);
      expect(summary.preview, 'Hi');
      expect(summary.lastMessageReadByOther, isTrue);
    });

    test('uses "Photo" as the preview of an image-only message', () {
      final summary = ConversationSummary.fromJson(
        row(content: '', attachment: 'c1/a.jpg'),
      );
      expect(summary.preview, 'Photo');
    });

    test('uses "Voice message" as the preview of a voice message', () {
      final summary = ConversationSummary.fromJson(
        row(content: '', attachment: 'c1/a-7000ms.webm'),
      );
      expect(summary.preview, 'Voice message');
    });

    test('is unread by the other person when they read before it was sent', () {
      final json = row()..['other_last_read_at'] = '2026-12-03T09:59:00Z';
      expect(
        ConversationSummary.fromJson(json).lastMessageReadByOther,
        isFalse,
      );
    });
  });
}
