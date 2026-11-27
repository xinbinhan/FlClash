class HostModuleRecovery {
  int _failures = 0;
  int _generation = 0;
  bool _checking = false;

  bool get hasFailures => _failures > 0;

  void reset() {
    _failures = 0;
    _generation++;
  }

  Future<void> check({
    required bool Function() active,
    required Future<bool> Function() proxyReachable,
    required Future<bool> Function() networkReachable,
    required Future<void> Function() refresh,
  }) async {
    if (_checking) return;
    if (!active()) {
      reset();
      return;
    }
    _checking = true;
    final generation = _generation;
    bool current() => generation == _generation && active();
    try {
      final healthy = await proxyReachable();
      if (!current()) return;
      if (healthy) {
        _failures = 0;
        return;
      }
      final online = await networkReachable();
      if (!current()) return;
      if (!online) {
        _failures = 0;
        return;
      }
      _failures++;
      if (_failures >= 2) {
        await refresh();
        if (!current()) return;
        final recovered = await proxyReachable();
        if (current() && recovered) _failures = 0;
      }
    } finally {
      _checking = false;
    }
  }
}

bool hostModuleUpdateDue(
  DateTime lastUpdate,
  Duration interval,
  DateTime now,
) => !lastUpdate.add(interval).isAfter(now);
