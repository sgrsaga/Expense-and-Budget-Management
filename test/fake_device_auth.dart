import 'package:budget_app/state/device_auth.dart';

class FakeDeviceAuth implements DeviceAuth {
  bool accepts = true;

  @override
  Future<bool> hasBiometric() async => true;

  @override
  Future<bool> hasScreenLock() async => true;

  @override
  Future<bool> confirm(String reason, {required bool biometricOnly}) async =>
      accepts;
}
