import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:prism/core/router/app_router.dart';
import 'package:prism/core/theme/theme_builder.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/shell/presentation/app_shell.dart';

import 'feedback_fixture.dart';

void main() {
  testWidgets('resizing with a nested route preserves the tab and system Back', (tester) async {
    final fixture = FeedbackFixture();
    addTearDown(fixture.player.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 890);
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/tab0',
      routes: [
        StatefulShellRoute(
          builder: (_, _, shell) => shell,
          navigatorContainerBuilder: (_, shell, children) => AppShell(shell: shell, children: children),
          branches: [
            for (var i = 0; i < 6; i++)
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/tab$i',
                    builder: (_, _) => Text('tab $i'),
                    routes: [GoRoute(path: 'detail', builder: (_, _) => Text('detail $i'))],
                  ),
                ],
              ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    // Simulate an old Router whose disposal lags behind the new registration.
    Future<bool> previousRoute() async => fail('stale Back callback');
    final config = prismRouterConfig(router);
    final dispatcher = config.backButtonDispatcher!;
    dispatcher.addCallback(previousRoute);
    await tester.pumpWidget(
      fixture.app(
        MaterialApp.router(
          routerConfig: config,
          theme: buildPrismTheme(prismTheme, platformBrightness: Brightness.dark, reduceMotion: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    router.go('/tab0/detail');
    await tester.pumpAndSettle();
    expect(find.text('detail 0'), findsOneWidget);
    // Android's commit without a predictive transition falls back to handlePopRoute.
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/backgesture',
      const StandardMethodCodec().encodeMethodCall(const MethodCall('commitBackGesture')),
      (_) {},
    );
    expect(tester.takeException(), isNull);
    dispatcher.removeCallback(previousRoute);
    await tester.pumpAndSettle();
    expect(find.text('detail 0'), findsNothing);
    router.go('/tab0/detail');
    await tester.pumpAndSettle();
    final rotatedPage = tester.element(find.text('detail 0'));
    final scope = rotatedPage.buildScope;
    for (final size in [const Size(890, 400), const Size(1024, 740), const Size(400, 890)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.element(find.text('detail 0')), same(rotatedPage));
      expect(rotatedPage.buildScope, same(scope));
      expect(tester.takeException(), isNull);
    }
    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('detail 0'), findsNothing);
    expect(find.text('tab 0'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
