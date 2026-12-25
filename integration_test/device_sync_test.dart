import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:prism/core/db/app_database.dart';
import 'package:prism/core/theme/theme_builder.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/online/data/oauth.dart';
import 'package:prism/features/playlists/data/playlist_repository.dart';
import 'package:prism/features/tools/data/device_link.dart';
import 'package:prism/features/tools/data/sync_engine.dart';
import 'package:prism/features/tools/presentation/device_sync_dialog.dart';
import 'package:prism/l10n/l10n.dart';

/// Exercise two real OS secure-storage entries without touching any saved
/// pairing, accounts, preferences, playback session or personal library.
class _ScopedStore implements TokenStore {
  _ScopedStore(this.scope);
  final String scope;
  final storage = SecureTokenStore();
  @override
  Future<void> delete(String key) => storage.delete('$scope.$key');
  @override
  Future<String?> read(String key) => storage.read('$scope.$key');
  @override
  Future<void> write(String key, String value) => storage.write('$scope.$key', value);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets('paired sync on a real window and OS key store', (t) async {
    final oldWarning = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final a = AppDatabase(NativeDatabase.memory()), b = AppDatabase(NativeDatabase.memory());
    final temp = await Directory.systemTemp.createTemp('prism-sync-window-');
    final loop = InternetAddress.loopbackIPv4;
    final server = await ServerSocket.bind(loop, 0);
    final port = server.port;
    await server.close();
    final prefix = 'prism.test.${DateTime.now().microsecondsSinceEpoch}';
    DeviceLink controller(String key, AppDatabase db) =>
        DeviceLink(_ScopedStore('$prefix.$key'), () => SyncEngine(db, temp, null), port: port, loopback: true);
    var pc = controller('a', a);
    final phone = controller('b', b);
    addTearDown(() async {
      await pc.forget();
      await phone.forget();
      pc.dispose();
      phone.dispose();
      await a.close();
      await b.close();
      await temp.delete(recursive: true);
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = oldWarning;
    });
    await pc.restore();
    await phone.restore();
    await PlaylistRepository(a).create('Рабочий стол');
    await pc.invite(loop);
    await phone.inspect(loop.address);
    expect(phone.fingerprint, pc.fingerprint);
    await phone.pair(pc.pin!);
    expect(phone.error, isNull);
    expect(pc.error, isNull);
    expect((await b.select(b.playlists).getSingle()).name, 'Рабочий стол');
    await pc.pause(true);
    pc.dispose();
    pc = controller('a', a);
    await pc.restore();
    expect(pc.paired && pc.paused, isTrue);
    await pc.pause(false);
    await PlaylistRepository(b).create('Телефон');
    await phone.sync();
    expect(await a.select(a.playlists).get(), hasLength(2));

    setAppLocale(const Locale('ru'));
    final key = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      ProviderScope(
        overrides: [deviceLinkProvider.overrideWithValue(phone)],
        child: MaterialApp(
          navigatorKey: key,
          theme: buildPrismTheme(prismTheme, platformBrightness: Brightness.dark, reduceMotion: false),
          home: const Scaffold(body: SizedBox.expand()),
        ),
      ),
    );
    Future<void> wait(int ms) async {
      final deadline = DateTime.now().add(Duration(milliseconds: ms));
      while (DateTime.now().isBefore(deadline)) {
        await t.pump(const Duration(milliseconds: 16));
      }
    }

    Future<void> open() async {
      showDialog<void>(context: key.currentState!.overlay!.context, builder: (_) => const DeviceSyncDialog());
      await wait(340);
      expect(find.text(l10n.devicePaired), findsOneWidget);
      await phone.sync();
      expect(phone.error, isNull);
      key.currentState!.pop();
      await wait(280);
    }

    await open();
    await binding.watchPerformance(() async {
      for (var n = 0; n < 5; n++) {
        await open();
      }
    }, reportKey: 'device_sync');
    expect(t.takeException(), isNull);
  });
}
