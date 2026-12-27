import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism/core/theme/theme_builder.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/online/data/oauth.dart';
import 'package:prism/features/tools/data/device_invite.dart';
import 'package:prism/features/tools/data/device_link.dart';
import 'package:prism/features/tools/data/pc_remote.dart';
import 'package:prism/features/tools/data/qr_scanner.dart';
import 'package:prism/features/tools/presentation/device_sync_dialog.dart';
import 'package:prism/features/tools/presentation/pc_remote_page.dart';
import 'package:prism/l10n/l10n.dart';

class _Peer extends DeviceLink {
  _Peer() : super(MemoryTokenStore(), () => throw StateError('unexpected network'));
  DeviceInvite? scanned;
  bool denied = false;
  final commands = <(PcAction, num?)>[];
  @override
  bool get paired => scanned != null;
  @override
  Future<void> pairQr(String ip, String digest, String pin) async {
    scanned = DeviceInvite(ip, digest, pin);
    notifyListeners();
  }

  @override
  Future<PcState> control([PcAction action = PcAction.status, num? value, PcState? expected]) async {
    commands.add((action, value));
    if (denied) throw const PcRemoteDenied();
    return PcState(
      revision: 'r',
      title: 'Very long melody ' * 32,
      artist: 'Sample',
      album: 'Music',
      repeat: 'off',
      index: 139713,
      total: 300000,
      positionMs: 3500,
      durationMs: 60000,
      playing: true,
      shuffled: false,
      favorite: true,
      canFavorite: true,
      volume: .7,
      queue: const [PcSong(139713, 'First', 'One'), PcSong(139714, 'Second', 'Two')],
    );
  }
}

void main() {
  final invite = DeviceInvite('10.0.2.2', 'ab' * 32, '00123456');
  test('only strict local invitations retain the full digest and leading zeroes', () {
    final data = invite.encode();
    expect(DeviceInvite.parse(data)?.encode(), data);
    for (final wrong in [
      'https://example.org',
      '$data\n',
      '$data ',
      data.substring(1),
      data.replaceFirst('10.0.2.2', '127.0.0.1'),
      data.replaceFirst('10.0.2.2', '8.8.8.8'),
      data.replaceFirst('10.0.2.2', '10.0.2.2:400'),
      data.replaceFirst('ab', 'xx'),
      data.replaceFirst('001', '+1'),
    ]) {
      expect(DeviceInvite.parse(wrong), isNull, reason: wrong);
    }
  });

  Future<void> setup(WidgetTester t, _Peer link, Widget child, Size size, String locale) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    setAppLocale(Locale(locale));
    addTearDown(() {
      link.dispose();
      t.view.reset();
      setAppLocale(const Locale('en'));
    });
    await t.pumpWidget(
      ProviderScope(
        overrides: [deviceLinkProvider.overrideWithValue(link)],
        child: MaterialApp(
          theme: buildPrismTheme(
            ThemeConfig(monochrome: locale == 'ru'),
            platformBrightness: Brightness.dark,
            reduceMotion: true,
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.3)),
            child: child!,
          ),
          home: child,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> press(WidgetTester t, Finder f) async {
    await Scrollable.ensureVisible(t.element(f), alignment: .5);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  for (final lang in ['ru', 'en']) {
    testWidgets('QR cancel, permission, invalid input and explicit approval $lang', (t) async {
      final link = _Peer();
      var request = 0;
      await setup(
        t,
        link,
        Scaffold(
          body: DeviceSyncDialog(
            scanner: (_) async {
              switch (request++) {
                case 0:
                  throw const QrCameraDenied();
                case 1:
                  return 'https://example.org';
                default:
                  return invite.encode();
              }
            },
          ),
        ),
        const Size(320, 640),
        lang,
      );
      await press(t, find.text(l10n.deviceScan));
      expect(find.text(l10n.deviceQrDenied), findsOneWidget);
      await press(t, find.text(l10n.deviceScan));
      expect(find.text(l10n.deviceQrWrong), findsOneWidget);
      await press(t, find.text(l10n.deviceScan));
      expect(find.text(invite.fingerprint), findsOneWidget);
      await press(t, find.text(l10n.cancel));
      expect(link.scanned, isNull);
      await press(t, find.text(l10n.deviceScan));
      await press(t, find.text(l10n.devicePair));
      expect(link.scanned?.encode(), invite.encode());
      expect(find.text(l10n.pcRemote), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
    for (final size in [const Size(320, 640), const Size(740, 360), const Size(1152, 740)]) {
      testWidgets('remote denied, recovery, controls and idle on exit $lang $size', (t) async {
        final link = _Peer()..denied = true;
        await setup(t, link, PcRemotePage(link: link), size, lang);
        expect(find.text(l10n.pcDenied), findsOneWidget);
        link.denied = false;
        await press(t, find.text(l10n.tryAgain));
        await press(t, find.byTooltip(l10n.pause));
        expect(link.commands, contains((PcAction.pause, null)));
        await press(t, find.byTooltip(l10n.removeFromFavorites));
        await press(t, find.byKey(const ValueKey('pc-track-139714')));
        expect(link.commands, contains((PcAction.jump, 139714)));
        for (final name in ['pc-seek', 'pc-volume']) {
          final f = find.byKey(ValueKey(name));
          await Scrollable.ensureVisible(t.element(f), alignment: .5);
          await t.pumpAndSettle();
          await t.tap(f);
          await t.pumpAndSettle();
          expect(link.commands.any((c) => c.$1 == (name == 'pc-seek' ? PcAction.seek : PcAction.volume)), isTrue);
        }
        await t.pumpWidget(const SizedBox());
        final sent = link.commands.length;
        await t.pump(const Duration(seconds: 3));
        expect(link.commands, hasLength(sent));
        expect(t.takeException(), isNull);
      });
    }
  }
}
