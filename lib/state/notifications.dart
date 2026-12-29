import 'package:flutter/services.dart';

/// One notification to show, at a day and minute on the phone's clock.
typedef Notice = ({String id, String title, String text, int day, int minute});

/// The phone's notifications. Android keeps the list and shows each one when
/// it is due, also when the app is closed or the phone has been restarted.
class Notifications {
  static const _channel = MethodChannel('budget_app/reminders');

  /// Replaces everything that is still to be shown.
  Future<void> schedule(List<Notice> notices) => _call('schedule', [
        for (final n in notices)
          {
            'id': n.id,
            'title': n.title,
            'text': n.text,
            'day': n.day,
            'minute': n.minute,
          }
      ]);

  /// Whether notifications can be shown, after asking if that is needed.
  Future<bool> allow() async => await _call<bool>('allow') ?? false;

  /// Whether notifications can be shown, and shown exactly on time.
  Future<({bool allowed, bool exact})> status() async {
    final s = await _call<Map<Object?, Object?>>('status');
    return (allowed: s?['allowed'] == true, exact: s?['exact'] == true);
  }

  /// Opens the phone's settings for notifications, or for exact times.
  Future<void> openSettings({required bool exact}) =>
      _call('settings', exact);

  Future<T?> _call<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null; // Only Android has this, so tests do nothing.
    } on PlatformException {
      return null;
    }
  }
}
