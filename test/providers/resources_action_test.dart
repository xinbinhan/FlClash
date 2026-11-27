import 'package:drift/native.dart';
import 'package:fl_clash/common/app_localizations.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/core/controller.dart';
import 'package:fl_clash/core/interface.dart';
import 'package:fl_clash/core/method.dart';
import 'package:fl_clash/database/database.dart' as db;
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/core.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:riverpod/riverpod.dart';

class _MockCoreHandlerInterface extends Mock implements CoreHandlerInterface {}

class _ModuleUpdates extends MitmModulesAction {
  _ModuleUpdates(this.updated);
  final List<int> updated;

  @override
  void build() {}

  @override
  Future<MitmModule> updateModule(MitmModule module) async {
    updated.add(module.id);
    return module;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late db.Database testDatabase;
  late ProviderContainer container;
  late Map<String, int> requests;
  late List<int> updatedModules;

  setUpAll(() => loadAppLocalizations(const Locale('en')));

  setUp(() {
    testDatabase = db.Database(NativeDatabase.memory());
    db.database = testDatabase;
    requests = {};
    updatedModules = [];
    final core = _MockCoreHandlerInterface();
    when(() => core.updateGeoData(any())).thenAnswer((invocation) async {
      final name = invocation.positionalArguments.single as String;
      final count = requests[name] = (requests[name] ?? 0) + 1;
      if (count > 1) {
        throw const CoreMethodException(
          code: 'core_error',
          message: 'geo update already in progress',
        );
      }
    });
    container = ProviderContainer(
      overrides: [
        mitmModulesActionProvider.overrideWith(
          () => _ModuleUpdates(updatedModules),
        ),
        coreHandlerProvider.overrideWithValue(CoreController.scoped(core)),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await testDatabase.close();
  });

  test(
    'an update all that overlaps one running skips what that one runs',
    () async {
      final action = container.read(resourcesActionProvider.notifier);

      final failures = await Future.wait([
        action.updateAll(),
        action.updateAll(),
      ]);

      expect(failures.expand((items) => items), isEmpty);
      expect(requests, {
        for (final geoResource in GeoResource.values) geoResource.name: 1,
      });
    },
  );
  test(
    'update all includes remote Hosts modules and excludes local files',
    () async {
      await testDatabase.mitmModulesDao.putAll([
        MitmModule(
          id: 101,
          name: 'Remote Hosts',
          url: 'https://example.com/hosts',
          lastUpdateTime: DateTime(2026),
        ).toCompanion(),
        MitmModule(
          id: 102,
          name: 'Local Hosts',
          lastUpdateTime: DateTime(2026),
        ).toCompanion(),
      ]);
      final failures = await container
          .read(resourcesActionProvider.notifier)
          .updateAll();
      expect(failures, isEmpty);
      expect(updatedModules, [101]);
    },
    skip: !modulesAvailable,
  );
}
