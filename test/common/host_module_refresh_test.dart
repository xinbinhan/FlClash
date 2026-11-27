import 'dart:async';

import 'package:fl_clash/common/host_module_refresh.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HostModuleRecovery recovery;
  late bool active;
  late bool healthy;
  late bool online;
  late int refreshes;
  late int probes;

  setUp(() {
    recovery = HostModuleRecovery();
    active = true;
    healthy = false;
    online = true;
    refreshes = 0;
    probes = 0;
  });

  Future<void> check({Future<void> Function()? refresh}) => recovery.check(
    active: () => active,
    proxyReachable: () async {
      probes++;
      return healthy;
    },
    networkReachable: () async => online,
    refresh:
        refresh ??
        () async {
          refreshes++;
        },
  );

  test(
    'two consecutive online failures trigger refresh, subsequent failures retry',
    () async {
      await check();
      expect(refreshes, 0);
      await check();
      expect(refreshes, 1);
      await check();
      expect(refreshes, 2);
    },
  );

  test('healthy route exits recovery and requires two new failures', () async {
    await check();
    await check();
    healthy = true;
    await check();
    healthy = false;
    await check();
    expect(refreshes, 1);
    await check();
    expect(refreshes, 2);
  });

  test('offline phone neither refreshes nor accumulates failures', () async {
    await check();
    online = false;
    await check();
    await check();
    expect(refreshes, 0);
    online = true;
    await check();
    expect(refreshes, 0);
  });

  test('stopped or suspended proxy does not probe', () async {
    active = false;
    await check();
    expect(probes, 0);
    expect(refreshes, 0);
  });

  test('stop during an outstanding probe cancels recovery', () async {
    await check();
    final probe = Completer<bool>();
    final checking = recovery.check(
      active: () => active,
      proxyReachable: () => probe.future,
      networkReachable: () async => true,
      refresh: () async {
        refreshes++;
      },
    );
    recovery.reset();
    probe.complete(false);
    await checking;
    expect(refreshes, 0);
    await check();
    expect(refreshes, 0);
  });

  test('overlapping ticks are coalesced', () async {
    final probe = Completer<bool>();
    final checking = recovery.check(
      active: () => true,
      proxyReachable: () => probe.future,
      networkReachable: () async => true,
      refresh: () async {
        refreshes++;
      },
    );
    await check();
    expect(probes, 0);
    probe.complete(false);
    await checking;
    expect(refreshes, 0);
  });

  test('download failure can be retried on the next tick', () async {
    await check();
    await expectLater(
      check(
        refresh: () async {
          throw StateError('download');
        },
      ),
      throwsStateError,
    );
    await check();
    expect(refreshes, 1);
  });

  test('minute intervals are due at the boundary, never earlier', () {
    final last = DateTime(2026, 11, 27, 10);
    const interval = Duration(minutes: 10);
    expect(
      hostModuleUpdateDue(last, interval, last.add(const Duration(minutes: 9))),
      false,
    );
    expect(hostModuleUpdateDue(last, interval, last.add(interval)), true);
    expect(
      hostModuleUpdateDue(
        last,
        interval,
        last.add(const Duration(minutes: 11)),
      ),
      true,
    );
  });
}
