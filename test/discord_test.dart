import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prism/features/desktop/data/discord_ipc.dart';

void main() {
  test('Discord progress tracks real time at non-default playback speed', () {
    final frame = activityFrame(
      title: 'A',
      artist: 'B',
      album: '',
      playing: true,
      position: const Duration(seconds: 30),
      duration: const Duration(seconds: 120),
      nowMs: 100000,
      pid: 1,
      speed: 1.5,
    );
    final activity = (frame['args'] as Map)['activity'] as Map;
    expect(activity['timestamps'], {'start': 80000, 'end': 160000});
  });
  test('activityKey: same song a moment later is a repeat, a new song or pause is not', () {
    Map<String, Object?> frame({
      String title = 'Song',
      bool playing = true,
      int now = 1700000000000,
      Duration pos = Duration.zero,
    }) => activityFrame(
      title: title,
      artist: 'Band',
      album: 'LP',
      playing: playing,
      position: pos,
      duration: const Duration(minutes: 3),
      nowMs: now,
      pid: 7,
    );
    final a = frame();
    // 300 ms later, 300 ms further into the song: the same bar.
    expect(activityKey(frame(now: 1700000000300, pos: const Duration(milliseconds: 300))), activityKey(a));
    expect(activityKey(frame(title: 'Other')), isNot(activityKey(a)));
    expect(activityKey(frame(playing: false)), isNot(activityKey(a)));
    expect(activityKey(frame(pos: const Duration(seconds: 40))), isNot(activityKey(a)));
    expect(activityKey(null), 'clear');
  });

  test('frame encoding', () {
    final f = encodeFrame(1, {'a': 'Г©'});
    final (op, len) = decodeHeader(Uint8List.sublistView(f, 0, 8));
    expect((op, len), (1, f.length - 8));
    expect(jsonDecode(utf8.decode(f.sublist(8))), {'a': 'Г©'});
  });

  test('activity: listening, timestamps while playing, paused state', () {
    final a = activityFrame(
      title: 'Song',
      artist: 'Band',
      album: 'LP',
      playing: true,
      position: const Duration(seconds: 30),
      duration: const Duration(minutes: 3),
      nowMs: 100000,
      pid: 42,
      largeImageKey: 'prism',
    );
    final act = (a['args'] as Map)['activity'] as Map;
    expect((act['type'], act['details'], act['state']), (2, 'Song', 'Band'));
    expect(act['timestamps'], {'start': 70000, 'end': 250000});
    final paused = activityFrame(
      title: 'Song',
      artist: 'Band',
      album: '',
      playing: false,
      position: Duration.zero,
      duration: Duration.zero,
      nowMs: 0,
      pid: 1,
    );
    final pa = (paused['args'] as Map)['activity'] as Map;
    expect((pa['state'], pa.containsKey('timestamps')), ('Paused · Band', false));
  });

  test('paused: show real progress as text and never send a ticking or future bar', () {
    Map<String, Object?> frame(int now) => activityFrame(
      title: 'Song',
      artist: 'Band',
      album: '',
      playing: false,
      position: const Duration(seconds: 42),
      duration: const Duration(seconds: 124),
      nowMs: now,
      pid: 1,
    );
    final act = (frame(1000)['args'] as Map)['activity'] as Map;
    expect(act.containsKey('timestamps'), isFalse);
    expect(act['state'], contains('0:42 / 2:04'));
    expect(activityKey(frame(1000)), activityKey(frame(5000)));
    final plain = (plainActivity(frame(1000))['args'] as Map)['activity'] as Map;
    expect(plain.containsKey('timestamps'), isFalse);
    expect(plain['state'], act['state']);
    expect(plain['details'], 'Song');
    // A playing bar is never dropped.
    final playing = activityFrame(
      title: 'Song',
      artist: 'Band',
      album: '',
      playing: true,
      position: const Duration(seconds: 42),
      duration: const Duration(seconds: 124),
      nowMs: 100000,
      pid: 1,
    );
    expect(((plainActivity(playing)['args'] as Map)['activity'] as Map).containsKey('timestamps'), isTrue);
  });

  test('activity: album art, links and listening together', () {
    final a = activityFrame(
      title: 'Song',
      artist: 'Band',
      album: 'LP',
      playing: true,
      position: Duration.zero,
      duration: const Duration(minutes: 3),
      nowMs: 1000,
      pid: 42,
      coverUrl: 'https://img.example/c.jpg',
      linkUrl: 'https://example.com/s',
      buttons: const [
        ('A very long button label that does not fit', 'https://a'),
        ('B', 'https://b'),
        ('C', 'https://c'),
      ],
      party: ('K7QXA', 3, 8),
    );
    final act = (a['args'] as Map)['activity'] as Map;
    expect((act['assets'] as Map)['large_image'], 'https://img.example/c.jpg');
    expect((act['buttons'] as List).length, 2, reason: 'Discord allows two');
    expect(((act['buttons'] as List).first as Map)['label'].length, lessThanOrEqualTo(32));
    expect(act['party'], {
      'id': 'K7QXA',
      'size': [3, 8],
    });
    // Extras can be dropped when Discord refuses them.
    final plain = (plainActivity(a)['args'] as Map)['activity'] as Map;
    expect((plain.containsKey('buttons'), plain.containsKey('party'), plain['details']), (false, false, 'Song'));
  });

  test('talks the real pipe protocol (fake Discord pipe server)', () async {
    final dir = await Directory.systemTemp.createTemp('prism_discord_');
    final log = p.join(dir.path, 'frames.txt');
    // Two connections to the same test pipe simulate restarting Discord.
    // Inject a PING and an unrelated response before the activity ACK.
    final script =
        '''
function Send-PrismTestFrame([int]\$opcode,[string]\$body) {
  \$resp = [Text.Encoding]::UTF8.GetBytes(\$body)
  \$pipe.Write([BitConverter]::GetBytes(\$opcode), 0, 4)
  \$pipe.Write([BitConverter]::GetBytes([int]\$resp.Length), 0, 4)
  \$pipe.Write(\$resp, 0, \$resp.Length)
  \$pipe.Flush()
}
for (\$run = 0; \$run -lt 2; \$run++) {
\$pipe = New-Object System.IO.Pipes.NamedPipeServerStream('prism-test-ipc-0', [System.IO.Pipes.PipeDirection]::InOut)
\$pipe.WaitForConnection()
for (\$k = 0; \$k -lt 3; \$k++) {
  \$h = New-Object byte[] 8; \$r = 0; while (\$r -lt 8) { \$r += \$pipe.Read(\$h, \$r, 8 - \$r) }
  \$op = [BitConverter]::ToInt32(\$h, 0); \$len = [BitConverter]::ToInt32(\$h, 4)
  \$b = New-Object byte[] \$len; \$r = 0; while (\$r -lt \$len) { \$r += \$pipe.Read(\$b, \$r, \$len - \$r) }
  Add-Content -Encoding UTF8 '$log' ("\$op " + [Text.Encoding]::UTF8.GetString(\$b))
  if (\$k -eq 0) {
    Send-PrismTestFrame 1 '{"cmd":"DISPATCH","evt":"READY"}'
    if (\$run -eq 1) {break}
  } elseif (\$k -eq 1) {
    Send-PrismTestFrame 3 'raw-ping'
  } else {
    Send-PrismTestFrame 1 '{"evt":"ERROR","nonce":"previous"}'
    Send-PrismTestFrame 1 '{"cmd":"SET_ACTIVITY","nonce":"1"}'
  }
}
\$pipe.Dispose()
}
''';
    final server = await Process.start('powershell', ['-NoProfile', '-Command', script]);
    try {
      final ipc = DiscordIpc(pipeBase: r'\\.\pipe\prism-test-ipc-');
      var ok = false;
      // PowerShell can take many seconds to start on a build server.
      for (var i = 0; i < 300 && !ok; i++) {
        ok = ipc.connect('123456');
        if (!ok) await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(ok, isTrue, reason: 'handshake');
      final reply = ipc.send(
        1,
        activityFrame(
          title: 'Song',
          artist: 'Band',
          album: 'LP',
          playing: true,
          position: Duration.zero,
          duration: const Duration(minutes: 3),
          nowMs: 1,
          pid: 7,
        ),
      );
      expect(reply?['cmd'], 'SET_ACTIVITY');
      for (var i = 0; i < 80 && ipc.checkIdle(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      expect(ipc.connected, isFalse, reason: 'disconnection detected without a new song');
      for (var i = 0; i < 50 && !ipc.connected; i++) {
        if (!ipc.connect('123456')) await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(ipc.connected, isTrue);
      ipc.close();
      await server.exitCode.timeout(const Duration(seconds: 10));
      final lines = File(log).readAsLinesSync().map((l) => l.replaceFirst('\uFEFF', '')).toList();
      expect(lines.first, '0 {"v":1,"client_id":"123456"}');
      expect(lines[1], startsWith('1 {"cmd":"SET_ACTIVITY"'));
      expect(lines[1], contains('"details":"Song"'));
      expect(lines[2], '4 raw-ping');
      expect(lines[3], lines.first);
    } finally {
      server.kill();
      await dir.delete(recursive: true);
    }
  }, skip: Platform.isWindows ? null : 'Windows named pipes only');
}
