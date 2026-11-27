import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/mitm_module.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/mitm.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/config/mitm_modules.dart';
import 'package:fl_clash/views/dashboard/widgets/profiles.dart';
import 'package:fl_clash/views/proxies/providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/switch.dart';

import '../helpers/test_app.dart';

void main() {
  testWidgets(
    'module update settings persist switches and validate minute input',
    (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      globalState.container = container;
      container.listen(appSettingProvider, (_, _) {});
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(child: HostModuleUpdateSettings()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Automatically update Hosts modules'), findsOneWidget);
      expect(find.text('Module update interval (minutes)'), findsOneWidget);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(container.read(appSettingProvider).hostModuleAutoUpdate, false);
      await tester.tap(find.text('Module update interval (minutes)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), '0');
      await tester.pumpAndSettle();
      expect(find.text('Enter a whole number from 1 to 10080'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '10');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();
      expect(container.read(appSettingProvider).hostModuleUpdateMinutes, 10);
    },
  );

  testWidgets(
    'dashboard and external resources display enabled module Hosts counts',
    (tester) async {
      final container = ProviderContainer(
        overrides: [
          enabledMitmModulesProvider.overrideWith(
            (ref) async => [
              (
                name: 'Airport Hosts',
                content: parseSupportedModule(
                  '[Host]\nentry.example = 192.0.2.1\napi.example = 192.0.2.2',
                ),
              ),
            ],
          ),
        ],
      );
      addTearDown(container.dispose);
      globalState.container = container;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(
            child: Column(
              children: [
                HostModuleDashboardSummary(),
                Expanded(
                  child: CustomScrollView(
                    slivers: [ExternalProvidersSliver(providers: [])],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Airport Hosts: Hosts: 2 entries'),
        findsOneWidget,
      );
      expect(find.text('Airport Hosts'), findsOneWidget);
      expect(find.text('Hosts: 2 entries'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    skip: !hostModulesOnly,
  );

  testWidgets('empty module summary takes no visible space', (tester) async {
    final container = ProviderContainer(
      overrides: [enabledMitmModulesProvider.overrideWith((ref) async => [])],
    );
    addTearDown(container.dispose);
    globalState.container = container;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const TestApp(child: HostModuleDashboardSummary()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Text), findsNothing);
  });
}
