import 'dart:math';

import 'day.dart';
import 'models.dart';

/// How often a reminder comes back. The names are stored, so never rename one.
enum Repeat {
  once('Once', 'Once'),
  daily('Day', 'Every day'),
  weekly('Week', 'Every week'),
  monthly('Month', 'Every month'),
  yearly('Year', 'Every year');

  const Repeat(this.label, this.description);
  final String label;
  final String description;
}

/// Something to be told about on a day and time, such as a bill to pay. The
/// time is what the phone's clock shows, in whichever time zone it is.
class Reminder {
  const Reminder({
    required this.id,
    required this.profileId,
    required this.title,
    required this.day,
    required this.minute,
    this.repeat = Repeat.once,
    this.note = '',
  });

  final String id;
  final String profileId;
  final String title;

  /// The first day, and the time in minutes after midnight.
  final int day;
  final int minute;
  final Repeat repeat;
  final String note;

  /// The day of the repeat numbered [n], where 0 is the first. A month without
  /// that date uses its last day.
  int _dayOf(int n) {
    final d = dateOfDay(day);
    int inMonth(int year, int month) =>
        min(dayOf(year, month, d.day), dayOf(year, month + 1, 0));
    return switch (repeat) {
      Repeat.once => day,
      Repeat.daily => day + n,
      Repeat.weekly => day + n * 7,
      Repeat.monthly => inMonth(d.year, d.month + n),
      Repeat.yearly => inMonth(d.year + n, d.month),
    };
  }

  /// Every day it is due after a moment and up to the day [until].
  Iterable<int> daysAfter(int today, int minuteNow, int until) sync* {
    for (var n = 0;; n++) {
      final due = _dayOf(n);
      if (due > until) return;
      if (due > today || due == today && minute > minuteNow) yield due;
      if (repeat == Repeat.once) return;
    }
  }

  /// The next day it is due, or null once it has passed for good.
  int? nextDay(int today, int minuteNow) =>
      daysAfter(today, minuteNow, max(today, day) + 366 * 8).firstOrNull;

  DbRow toRow() => {
        'id': id,
        'profile_id': profileId,
        'title': title,
        'day': day,
        'minute': minute,
        'repeat': repeat.name,
        'note': note,
      };

  factory Reminder.fromRow(DbRow r) => Reminder(
        id: r['id'] as String,
        profileId: r['profile_id'] as String,
        title: r['title'] as String,
        day: r['day'] as int,
        minute: r['minute'] as int,
        repeat: Repeat.values.byName(r['repeat'] as String),
        note: r['note'] as String,
      );
}
