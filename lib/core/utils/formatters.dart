import 'package:intl/intl.dart';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// "4:12 PM"
String formatTime(DateTime time) =>
    // intl separates "PM" with a narrow no-break space; use a plain one.
    DateFormat.jm().format(time).replaceAll(' ', ' ');

/// Chat list timestamp: "4:12 PM", "Yesterday", "Mon" or "Mar 4".
String formatChatListTime(DateTime time, {DateTime? now}) {
  final today = _day(now ?? DateTime.now());
  final days = today.difference(_day(time)).inDays;
  if (days <= 0) return formatTime(time);
  if (days == 1) return 'Yesterday';
  if (days < 7) return DateFormat.E().format(time);
  if (time.year == today.year) return DateFormat.MMMd().format(time);
  return DateFormat.yMMMd().format(time);
}

/// Date separator in a conversation: "Today", "Yesterday", "Mon, Mar 4".
String formatDayLabel(DateTime time, {DateTime? now}) {
  final today = _day(now ?? DateTime.now());
  final days = today.difference(_day(time)).inDays;
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  if (time.year == today.year) return DateFormat('EEE, MMM d').format(time);
  return DateFormat.yMMMd().format(time);
}

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// "Last seen just now", "Last seen 5m ago", "Last seen 1h ago", …
String formatLastSeen(DateTime? lastSeen, {DateTime? now}) {
  if (lastSeen == null) return 'Offline';
  final diff = (now ?? DateTime.now()).difference(lastSeen);
  if (diff.inMinutes < 1) return 'Last seen just now';
  if (diff.inMinutes < 60) return 'Last seen ${diff.inMinutes}m ago';
  if (diff.inHours < 24) return 'Last seen ${diff.inHours}h ago';
  if (diff.inDays < 7) return 'Last seen ${diff.inDays}d ago';
  return 'Last seen ${DateFormat.MMMd().format(lastSeen)}';
}

/// Up to two initials for an avatar placeholder.
String initialsOf(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '';
  final first = parts.first.characters.first;
  final second = parts.length > 1 ? parts.last.characters.first : '';
  return (first + second).toUpperCase();
}

extension on String {
  Iterable<String> get characters => runes.map(String.fromCharCode);
}

/// "0:07", "2:15": the length of a voice message.
String formatClock(Duration duration) {
  final seconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}
