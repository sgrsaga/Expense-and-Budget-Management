import 'package:budget_app/data/database.dart';
import 'package:budget_app/state/app_lock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_device_auth.dart';

void main() {
  test('wrong tries make you wait, even after a restart', () async {
    sqfliteFfiInit();
    final db = await AppDatabase.open(
        factory: databaseFactoryFfiNoIsolate, path: inMemoryDatabasePath);
    addTearDown(db.close);
    var now = DateTime(2027);
    Future<AppLock> start() async {
      final lock = AppLock(db, FakeDeviceAuth(), clock: () => now);
      await lock.load();
      return lock;
    }

    var lock = await start();
    expect(lock.locked, isFalse);
    await lock.setPin('1234');
    expect(await db.setting('lock_pin'), isNot(contains('1234')));

    lock = await start();
    expect(lock.locked, isTrue);
    for (var i = 0; i < 5; i++) {
      expect(await lock.checkPin('0000'), isFalse);
    }
    lock = await start();
    expect(lock.wait, const Duration(seconds: 30));
    expect(await lock.checkPin('1234'), isFalse);
    now = now.add(const Duration(seconds: 31));
    expect(await lock.checkPin('0000'), isFalse);
    expect(lock.wait, const Duration(seconds: 60));
    now = now.add(const Duration(seconds: 61));
    expect(await lock.checkPin('1234'), isTrue);

    await lock.turnOff();
    expect((await start()).locked, isFalse);
  });
}
