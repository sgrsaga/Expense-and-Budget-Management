import 'package:local_auth/local_auth.dart';

/// The phone's own fingerprint reader and screen lock.
class DeviceAuth {
  final _auth = LocalAuthentication();

  /// Whether a fingerprint, or another secure biometric, is set up.
  Future<bool> hasBiometric() async {
    try {
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } on Exception {
      return false;
    }
  }

  /// Whether the phone has a PIN, pattern or password of its own.
  Future<bool> hasScreenLock() async {
    try {
      return await _auth.isDeviceSupported();
    } on Exception {
      return false;
    }
  }

  /// Asks for a fingerprint, or for the phone's own lock when [biometricOnly]
  /// is false. Returns false when it fails or is cancelled.
  Future<bool> confirm(String reason, {required bool biometricOnly}) async {
    try {
      return await _auth.authenticate(
          localizedReason: reason, biometricOnly: biometricOnly);
    } on LocalAuthException {
      return false;
    }
  }
}
