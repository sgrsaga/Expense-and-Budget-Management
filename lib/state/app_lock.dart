import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../data/database.dart';
import 'device_auth.dart';

const pinLength = 4;

/// The optional PIN and fingerprint lock. It covers every profile.
///
/// It keeps out someone who picks up the unlocked phone. The database itself is
/// protected by Android, not encrypted with the PIN.
class AppLock extends ChangeNotifier {
  AppLock(this._db, this.device, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DeviceAuth device;
  final DateTime Function() _clock;

  /// How long the app may be away, such as for sharing a file, before it locks.
  static const _grace = Duration(minutes: 1);
  static const _freeAttempts = 5;
  static const _rounds = 20000;

  /// Salt and hash of the PIN, or null when the lock is off.
  String? _pin;
  bool _biometric = false;
  int _failures = 0;
  DateTime? _blockedUntil;
  DateTime? _leftAt;
  bool _locked = false;

  bool get enabled => _pin != null;
  bool get biometric => enabled && _biometric;
  bool get locked => _locked;

  Future<void> load() async {
    _pin = await _db.setting('lock_pin');
    _biometric = await _db.setting('lock_biometric') == '1';
    _failures = int.parse(await _db.setting('lock_failures') ?? '0');
    final until = await _db.setting('lock_until');
    _blockedUntil = until == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(int.parse(until));
    _locked = enabled;
  }

  /// How much longer PIN entry is stopped after too many wrong tries.
  Duration get wait {
    final left = _blockedUntil?.difference(_clock()) ?? Duration.zero;
    return left.isNegative ? Duration.zero : left;
  }

  /// Checks a typed PIN. Wrong tries are saved, so closing the app does not
  /// reset the wait.
  Future<bool> checkPin(String pin) async {
    if (wait > Duration.zero) return false;
    final [salt, hash] = _pin!.split(':');
    final correct = await _hash(pin, base64Decode(salt)) == hash;
    if (correct) {
      await _setFailures(0, null);
    } else {
      final extra = _failures + 1 - _freeAttempts;
      await _setFailures(
          _failures + 1,
          extra < 0
              ? null
              : _clock().add(Duration(seconds: 30 << min(extra, 7))));
    }
    return correct;
  }

  Future<void> _setFailures(int failures, DateTime? until) async {
    _failures = failures;
    _blockedUntil = until;
    await _db.setSetting('lock_failures', '$failures');
    await _db.setSetting('lock_until', until?.millisecondsSinceEpoch.toString());
  }

  Future<bool> checkBiometric() async =>
      biometric && await device.confirm('Unlock Budget', biometricOnly: true);

  /// The way back in when the PIN is forgotten.
  Future<bool> checkScreenLock() =>
      device.confirm('Reset your Budget PIN', biometricOnly: false);

  void unlock() {
    _locked = false;
    _leftAt = null;
    notifyListeners();
  }

  Future<void> setPin(String pin) async {
    final random = Random.secure();
    final salt = Uint8List.fromList([for (var i = 0; i < 16; i++) random.nextInt(256)]);
    final value = '${base64Encode(salt)}:${await _hash(pin, salt)}';
    await _db.setSetting('lock_pin', value);
    _pin = value;
    await _setFailures(0, null);
    notifyListeners();
  }

  Future<void> setBiometric(bool on) async {
    await _db.setSetting('lock_biometric', on ? '1' : null);
    _biometric = on;
    notifyListeners();
  }

  Future<void> turnOff() async {
    await _db.setSetting('lock_pin', null);
    _pin = null;
    await setBiometric(false);
  }

  void left() => _leftAt ??= _clock();

  void returned() {
    final away = _leftAt == null ? Duration.zero : _clock().difference(_leftAt!);
    _leftAt = null;
    // A negative time means the phone's clock was moved back.
    if (enabled && (away >= _grace || away.isNegative)) {
      _locked = true;
      notifyListeners();
    }
  }

  static Future<String> _hash(String pin, Uint8List salt) =>
      compute(_pbkdf2, (pin, salt, _rounds));
}

/// PBKDF2 with HMAC-SHA256, one block.
String _pbkdf2((String, Uint8List, int) input) {
  final (pin, salt, rounds) = input;
  final hmac = Hmac(sha256, utf8.encode(pin));
  var block = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
  final result = Uint8List.fromList(block);
  for (var i = 1; i < rounds; i++) {
    block = hmac.convert(block).bytes;
    for (var j = 0; j < result.length; j++) {
      result[j] ^= block[j];
    }
  }
  return base64Encode(result);
}
