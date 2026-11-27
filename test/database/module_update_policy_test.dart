import 'package:drift/native.dart';
import 'package:fl_clash/database/database.dart' as db;
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test(
    'v26 module migration preserves content and inherits previous update defaults',
    () async {
      final raw = sqlite3.openInMemory();
      addTearDown(raw.close);
      final seed = db.Database(
        NativeDatabase.opened(raw, closeUnderlyingOnClose: false),
      );
      await seed.customSelect('SELECT 1').get();
      await seed.close();
      for (final column in [
        'auto_update',
        'update_interval_minutes',
        'recover_on_failure',
      ]) {
        raw.execute('ALTER TABLE mitm_modules DROP COLUMN $column');
      }
      raw.execute('PRAGMA user_version = 26');
      raw.execute(
        "INSERT INTO mitm_modules (id, name, url, last_update_time) VALUES (1, 'Sample', 'https://example.com/module', 0)",
      );
      final database = db.Database(
        NativeDatabase.opened(raw, closeUnderlyingOnClose: false),
      );
      addTearDown(database.close);
      final module = (await database.mitmModulesDao.query().get()).single;
      expect(raw.select('PRAGMA user_version').single.values.single, 27);
      expect(module.name, 'Sample');
      expect(module.autoUpdate, isNull);
      expect(module.updateIntervalMinutes, isNull);
      expect(module.recoverOnFailure, isNull);
      final changed = module.copyWith(
        autoUpdate: false,
        updateIntervalMinutes: 10,
        recoverOnFailure: true,
      );
      await database.mitmModulesDao.putAll([changed.toCompanion()]);
      final stored = (await database.mitmModulesDao.query().get()).single;
      expect(stored.autoUpdate, false);
      expect(stored.updateIntervalMinutes, 10);
      expect(stored.recoverOnFailure, true);
    },
  );

  test('modules retain separate policies after database round trip', () async {
    final database = db.Database(NativeDatabase.memory());
    addTearDown(database.close);
    final first = MitmModule(
      id: 1,
      name: 'One',
      lastUpdateTime: DateTime(2026),
      autoUpdate: true,
      updateIntervalMinutes: 10,
      recoverOnFailure: true,
    );
    final second = MitmModule(
      id: 2,
      name: 'Two',
      lastUpdateTime: DateTime(2026),
      autoUpdate: false,
      updateIntervalMinutes: 60,
      recoverOnFailure: false,
    );
    await database.mitmModulesDao.putAll([
      first.toCompanion(),
      second.toCompanion(),
    ]);
    final modules = await database.mitmModulesDao.query().get();
    expect(modules.map((m) => m.updateIntervalMinutes), [10, 60]);
    expect(modules.map((m) => m.autoUpdate), [true, false]);
    expect(modules.map((m) => m.recoverOnFailure), [true, false]);
    final rows = await database.select(database.mitmModules).get();
    final restored = db.RawMitmModule.fromJson(
      rows.first.toJson(),
    ).toMitmModule();
    expect(restored.updateIntervalMinutes, 10);
  });
}
