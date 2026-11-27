import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/mitm_module.dart';
import 'package:fl_clash/providers/mitm.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/config/mitm_modules.dart';
import 'package:fl_clash/views/dashboard/widgets/profiles.dart';
import 'package:fl_clash/views/proxies/providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fl_clash/widgets/widgets.dart';

import '../helpers/test_app.dart';

void main() {
  testWidgets(
    'module policy form validates minutes and returns independent values',
    (tester) async {
      ModuleUpdatePolicyValues? saved;
      final container = ProviderContainer();
      addTearDown(container.dispose);
      globalState.container = container;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: TestApp(
            child: Builder(
              builder: (context) => GestureDetector(
                onTap: () async {
                  saved = await showFormSheet<ModuleUpdatePolicyValues>(
                    context: context,
                    builder: (_) => const ModuleUpdatePolicyForm(
                      autoUpdate: true,
                      minutes: 1440,
                      recovery: true,
                    ),
                  );
                },
                child: const Text('Open policy'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open policy'));
      await tester.pumpAndSettle();
      expect(find.text('Automatically update modules'), findsOneWidget);
      expect(find.textContaining('Hosts modules'), findsNothing);
      await tester.enterText(find.byType(EditableText), '0');
      await tester.tap(find.byTooltip('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a whole number from 1 to 10080'), findsOneWidget);
      expect(saved, isNull);
      await tester.enterText(find.byType(EditableText), '10');
      await tester.tap(find.byType(Switch).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Save'));
      await tester.pumpAndSettle();
      expect(saved, (autoUpdate: true, minutes: 10, recovery: false));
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
