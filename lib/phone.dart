import 'package:flutter/services.dart';

typedef Reminder = ({DateTime at, String text});

/// What only the phone itself can do: reminders while the app is closed, and a code that stays the same for this phone.
class Phone {
  const Phone() : real = true;

  /// For tests and computers.
  const Phone.none() : real = false;
  final bool real;
  static const _channel = MethodChannel('rentals/phone');

  /// Scrambled on the phone, so its real number is never sent. Empty when there is none.
  Future<String> code() async {
    try {
      return await _channel.invokeMethod<String>('code') ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Replaces all reminders with these.
  Future<void> remind(List<Reminder> all) async {
    if (!real) return;
    final next = [...all]..sort((a, b) => a.at.compareTo(b.at));
    try {
      await _channel.invokeMethod<void>('remind', [for (final r in next.take(40)) {'at': r.at.millisecondsSinceEpoch, 'text': r.text}]);
    } catch (_) {}
  }

  /// Brings the app back in front of the payment page.
  Future<void> front() async {
    if (!real) return;
    try {
      await _channel.invokeMethod<void>('front');
    } catch (_) {}
  }

  /// Asks to show reminders. Android asks a person only once or twice, then stays quiet.
  Future<void> askToRemind() async {
    if (!real) return;
    try {
      await _channel.invokeMethod<void>('ask');
    } catch (_) {}
  }
}
