import 'package:intl/intl.dart';

/// Small helpers that turn raw numbers and dates into text for the screens.

/// 1130 -> "Rs. 1,130"
String rs(num amount) {
  final f = NumberFormat('#,##0.##', 'en_US');
  return 'Rs. ${f.format(amount)}';
}

String shortDate(DateTime d) => DateFormat('d MMM').format(d);
String timeOnly(DateTime d) => DateFormat('hh:mm a').format(d);

/// "Just now", "5 min ago", "2 h ago", "Yesterday", "3 Dec"
String timeAgo(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  if (diff.inDays == 1) return 'Yesterday';
  return shortDate(d);
}

/// "Today, 1:15 PM" or "3 Dec, 1:15 PM"
String dayAndTime(DateTime d) {
  final now = DateTime.now();
  final same = now.year == d.year && now.month == d.month && now.day == d.day;
  return '${same ? 'Today' : shortDate(d)}, ${DateFormat('h:mm a').format(d)}';
}

num toNum(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);
DateTime toDate(dynamic v) => DateTime.parse('$v').toLocal();

String initialOf(String name) => name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
