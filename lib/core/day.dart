/// Calendar days as whole numbers (days since 1970-01-01), so date arithmetic
/// never meets time zones or daylight saving.
library;

const _msPerDay = 86400000;
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Start-day value meaning "the last day of the month".
const lastDayOfMonth = 0;

/// The shortest a regular budget month may be, in days, before the next start
/// day counts. It stops a month whose start was moved by a few days from
/// ending almost at once.
const minMonthGap = 14;

int dayOf(int year, int month, int day) =>
    DateTime.utc(year, month, day).millisecondsSinceEpoch ~/ _msPerDay;

int dayFromDate(DateTime d) => dayOf(d.year, d.month, d.day);

DateTime dateOfDay(int day) =>
    DateTime.fromMillisecondsSinceEpoch(day * _msPerDay, isUtc: true);

int _startIn(int year, int month, int startDay) =>
    startDay == lastDayOfMonth
        ? dayOf(year, month + 1, 0)
        : dayOf(year, month, startDay);

/// The first [startDay] strictly after [day].
int nextOccurrence(int day, int startDay) {
  final d = dateOfDay(day);
  for (var m = d.month;; m++) {
    final candidate = _startIn(d.year, m, startDay);
    if (candidate > day) return candidate;
  }
}

/// The latest [startDay] on or before [day].
int startOnOrBefore(int day, int startDay) {
  final d = dateOfDay(day);
  for (var m = d.month;; m--) {
    final candidate = _startIn(d.year, m, startDay);
    if (candidate <= day) return candidate;
  }
}

/// Where the month after one starting on [start] begins by default.
int followingStart(int start, int startDay) =>
    nextOccurrence(start + minMonthGap, startDay);

/// The short name of a month from 1 to 12.
String monthName(int month) => _months[month - 1];

String shortDay(int day) {
  final d = dateOfDay(day);
  return '${d.day} ${_months[d.month - 1]}';
}

String longDay(int day) =>
    '${_weekdays[dateOfDay(day).weekday - 1]} ${shortDay(day)}';

String dayRange(int first, int last) => '${shortDay(first)} – ${shortDay(last)}';

String fullDay(int day) => '${shortDay(day)} ${dateOfDay(day).year}';

/// Minutes after midnight as 3:30 PM.
String timeText(int minute) {
  final hour = minute ~/ 60;
  return '${(hour + 11) % 12 + 1}:${'${minute % 60}'.padLeft(2, '0')} '
      '${hour < 12 ? 'AM' : 'PM'}';
}

/// Written as 2027-01-31.
String isoDay(int day) => dateOfDay(day).toIso8601String().substring(0, 10);

/// The day that spreadsheets store as the number [serial].
int dayOfSerial(int serial) => serial - 25569;

/// A range with the year, when that is needed to tell it from this year.
String dayRangeWithYear(int first, int last, int today) =>
    dateOfDay(first).year == dateOfDay(last).year
        ? dateOfDay(last).year == dateOfDay(today).year
            ? dayRange(first, last)
            : '${dayRange(first, last)} ${dateOfDay(last).year}'
        : dateOfDay(last).year == dateOfDay(today).year && last - first < 45
            ? dayRange(first, last)
            : '${fullDay(first)} – ${fullDay(last)}';
