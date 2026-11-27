import 'dart:io';

import 'package:drift/native.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/database/database.dart' as db;
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/providers/mitm.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart';
import 'package:riverpod/riverpod.dart';

import '../helpers/app_paths.dart';

/// Real downloads over loopback: the test binding answers every request with a
/// 400, so its override is lifted while a test runs.
void main() => group('Host module actions', _hostTests, skip: !hostModulesOnly);

void _hostTests() {
  late HttpServer server;
  late Map<String, String> bodies;
  late Directory home;
  late db.Database testDatabase;
  late ProviderContainer container;

  setUpAll(() async {
    loadAppLocalizations(const Locale('en'));
    globalState.packageInfo = PackageInfo(
      appName: 'FlClash',
      packageName: 'com.follow.clash',
      version: '1.0.0',
      buildNumber: '1',
    );
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final response = request.response;
      final body = bodies[request.uri.path];
      if (body == null) {
        response.statusCode = HttpStatus.notFound;
      } else {
        response.write(body);
      }
      await response.close();
    });
  });

  tearDownAll(() => server.close(force: true));

  setUp(() async {
    final bindingOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = bindingOverrides);
    home = await Directory.systemTemp.createTemp('mitm_modules_action');
    addTearDown(() => home.delete(recursive: true));
    await useAppPaths(home);
    testDatabase = db.Database(NativeDatabase.memory());
    db.database = testDatabase;
    container = ProviderContainer();
    globalState.container = container;
    container.listen(mitmModulesProvider, (_, _) {});
    container.listen(patchClashConfigProvider, (_, _) {});
    container.listen(appSettingProvider, (_, _) {});
    container.listen(enabledMitmModulesProvider, (_, _) {});
    await container.read(mitmModulesProvider.future);
  });

  tearDown(() async {
    container.dispose();
    await testDatabase.close();
  });

  String urlOf(String path) => 'http://127.0.0.1:${server.port}$path';

  String module(String address) => '[Host]\nnode.example.com = $address\n';

  MitmModulesAction action() =>
      container.read(mitmModulesActionProvider.notifier);

  Future<List<MitmModule>> stored() async {
    await pumpEventQueue();
    return testDatabase.mitmModulesDao.query().get();
  }

  test('Host module update works with HTTPS decryption disabled', () async {
    bodies = {'/entry.sgmodule': module('192.0.2.1')};
    final added = await action().addFromUrl(urlOf('/entry.sgmodule'));
    await action().recordConsent(added.id, asksConsent: true, agreed: true);
    bodies['/entry.sgmodule'] = module('192.0.2.2');
    await action().updateModule((await stored()).single);
    final active = await container.read(enabledMitmModulesProvider.future);
    expect(container.read(patchClashConfigProvider).mitm.enable, isFalse);
    expect(active.single.content.network.hosts['node.example.com'], [
      '192.0.2.2',
    ]);
  });

  test(
    'failed module download preserves the last usable Host content',
    () async {
      bodies = {'/entry.sgmodule': module('192.0.2.1')};
      final added = await action().addFromUrl(urlOf('/entry.sgmodule'));
      final previous = await File(
        join(await appPath.mitmModulesDirPath, added.fileName),
      ).readAsString();
      bodies.clear();
      await expectLater(action().updateModule(added), throwsA(anything));
      expect(
        await File(
          join(await appPath.mitmModulesDirPath, added.fileName),
        ).readAsString(),
        previous,
      );
    },
  );

  test('automatic Host update does not require HTTPS decryption', () async {
    bodies = {'/entry.sgmodule': module('192.0.2.1')};
    final added = await action().addFromUrl(urlOf('/entry.sgmodule'));
    action().putModule(added.copyWith(lastUpdateTime: DateTime.utc(2000)));
    await stored();
    container
        .read(patchClashConfigProvider.notifier)
        .update(
          (state) => state.copyWith(geoAutoUpdate: true, geoUpdateInterval: 24),
        );
    bodies['/entry.sgmodule'] = module('192.0.2.3');
    await action().autoUpdate();
    final updated = (await stored()).single;
    expect(updated.lastUpdateTime.year, isNot(2000));
    final content = await container.read(
      mitmModuleContentProvider(updated.id).future,
    );
    expect(content!.network.hosts['node.example.com'], ['192.0.2.3']);
  });
  test('module interval is independent of resource auto update', () async {
    bodies = {'/entry.sgmodule': module('192.0.2.1')};
    final added = await action().addFromUrl(urlOf('/entry.sgmodule'));
    final last = DateTime.now().subtract(const Duration(minutes: 11));
    action().putModule(added.copyWith(lastUpdateTime: last));
    await stored();
    container
        .read(patchClashConfigProvider.notifier)
        .update((s) => s.copyWith(geoAutoUpdate: false, geoUpdateInterval: 24));
    container
        .read(appSettingProvider.notifier)
        .update((s) => s.copyWith(hostModuleUpdateMinutes: 10));
    bodies['/entry.sgmodule'] = module('192.0.2.4');
    await action().autoUpdate();
    final updated = (await stored()).single;
    expect(updated.lastUpdateTime.isAfter(last), true);
    final content = await container.read(
      mitmModuleContentProvider(updated.id).future,
    );
    expect(content!.network.hosts['node.example.com'], ['192.0.2.4']);
  });

  test(
    'not due and disabled automatic updates preserve cached module',
    () async {
      bodies = {'/entry.sgmodule': module('192.0.2.1')};
      final added = await action().addFromUrl(urlOf('/entry.sgmodule'));
      bodies['/entry.sgmodule'] = module('192.0.2.5');
      container
          .read(appSettingProvider.notifier)
          .update((s) => s.copyWith(hostModuleUpdateMinutes: 10));
      await action().autoUpdate();
      expect(
        (await stored()).single.lastUpdateTime.millisecondsSinceEpoch ~/ 1000,
        added.lastUpdateTime.millisecondsSinceEpoch ~/ 1000,
      );
      final old = DateTime.utc(2000);
      action().putModule(added.copyWith(lastUpdateTime: old));
      await stored();
      container
          .read(appSettingProvider.notifier)
          .update((s) => s.copyWith(hostModuleAutoUpdate: false));
      await action().autoUpdate();
      expect(
        (await stored()).single.lastUpdateTime.isAtSameMomentAs(old),
        true,
      );
    },
  );
  test(
    'one module automatic update does not change another module policy',
    () async {
      bodies = {
        '/one.sgmodule': module('192.0.2.1'),
        '/two.sgmodule': module('192.0.2.2'),
      };
      final first = await action().addFromUrl(urlOf('/one.sgmodule'));
      final second = await action().addFromUrl(urlOf('/two.sgmodule'));
      final old = DateTime.utc(2000);
      action().putModule(
        first.copyWith(
          autoUpdate: true,
          updateIntervalMinutes: 10,
          recoverOnFailure: false,
          lastUpdateTime: old,
        ),
      );
      action().putModule(
        second.copyWith(
          autoUpdate: false,
          updateIntervalMinutes: 1,
          recoverOnFailure: true,
          lastUpdateTime: old,
        ),
      );
      await stored();
      container
          .read(appSettingProvider.notifier)
          .update((s) => s.copyWith(hostModuleAutoUpdate: false));
      bodies['/one.sgmodule'] = module('192.0.2.3');
      bodies['/two.sgmodule'] = module('192.0.2.4');
      await action().autoUpdate();
      final modules = await stored();
      final updated = modules.firstWhere((m) => m.id == first.id);
      final untouched = modules.firstWhere((m) => m.id == second.id);
      expect(updated.lastUpdateTime.isAfter(old), true);
      expect(updated.recoverOnFailure, false);
      expect(untouched.lastUpdateTime.isAtSameMomentAs(old), true);
      expect(untouched.recoverOnFailure, true);
      final content = await container.read(
        mitmModuleContentProvider(first.id).future,
      );
      expect(content!.network.hosts['node.example.com'], ['192.0.2.3']);
    },
  );
}
