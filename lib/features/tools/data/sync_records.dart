import 'dart:convert';

import 'package:crypto/crypto.dart';

typedef SyncData = Map<String, dynamic>;
typedef SyncRecords = Map<String, SyncData>;

Object? _ordered(Object? value) {
  if (value is List) return value.map(_ordered).toList();
  if (value is Map<String, dynamic>) {
    return {for (final k in value.keys.toList()..sort()) k: _ordered(value[k])};
  }
  return value;
}

String syncDigest(Object? value) => sha256.convert(utf8.encode(jsonEncode(_ordered(value)))).toString();

bool _same(SyncData? a, SyncData? b) =>
    identical(a, b) || jsonEncode(a) == jsonEncode(b) || syncDigest(a) == syncDigest(b);

/// Persist only local identity mappings and the digest and revision of each
/// synchronized value. Deletions are versioned too. A dropped connection after
/// the first commit can then be retried without resurrecting the old data.
class SyncIndex {
  SyncIndex({SyncData? saved})
    : stamps = Map.from(saved?['stamps'] ?? {}),
      rows = Map.from(saved?['rows'] ?? {}),
      addresses = Map.from(saved?['addresses'] ?? {});

  final Map<String, List<dynamic>> stamps;
  final Map<String, int> rows;
  final Map<String, String> addresses;
  Map<int, String> byId(String kind) => {
    for (final e in rows.entries)
      if (e.key.startsWith('$kind/')) e.value: e.key,
  };

  SyncData toJson() => {'stamps': stamps, 'rows': rows, 'addresses': addresses};

  SyncFrame frame(SyncRecords current) {
    final versions = <String, int>{};
    for (final k in {...current.keys, ...stamps.keys}) {
      final last = stamps[k];
      final hash = current[k] == null ? null : syncDigest(current[k]);
      versions[k] = last == null ? 1 : (last.first as int) + (hash == last.last ? 0 : 1);
    }
    return SyncFrame(versions, current);
  }

  void commit(SyncFrame merged) {
    for (final e in merged.versions.entries) {
      final v = merged.data[e.key];
      stamps[e.key] = [e.value, v == null ? null : syncDigest(v)];
      // Restoring from Trash reuses local AUTOINCREMENT ids. Preserve their
      // stable sync keys so a recovered list does not become a second copy.
      if (v == null && !e.key.startsWith('track/') && !e.key.startsWith('list/') && !e.key.startsWith('smart/')) {
        rows.remove(e.key);
      }
    }
  }
}

class SyncFrame {
  SyncFrame(this.versions, this.data);
  final Map<String, int> versions;
  final SyncRecords data;

  Map<String, dynamic> encode() => {
    for (final e in versions.entries) e.key: [e.value, data[e.key]],
  };

  factory SyncFrame.decode(SyncData raw) {
    final versions = <String, int>{};
    final data = <String, SyncData>{};
    if (raw.length > 500000) throw const FormatException();
    final key = RegExp(
      r'^(?:(?:track|removed|list|smart|theme|job|play)/[0-9a-f]{64}|(?:fav|lyrics|edit)/track/[0-9a-f]{64}|pref/[a-zA-Z0-9_./-]{1,200})$',
    );
    for (final e in raw.entries) {
      final pair = e.value as List;
      if (!key.hasMatch(e.key) || pair.length != 2 || pair.first is! int || pair.first < 1 || pair.first > 0x7fffffff) {
        throw const FormatException();
      }
      versions[e.key] = pair.first as int;
      if (pair.last != null) data[e.key] = pair.last as SyncData;
    }
    return SyncFrame(versions, data);
  }

  /// Both peers order the arguments the same way. An edit on just one side
  /// wins regardless of clock skew. In a genuine tie prefer the newest
  /// timestamp, then the host. Preserve both sides' playlist additions.
  static SyncFrame merge(SyncFrame host, SyncFrame guest) {
    final versions = <String, int>{};
    final data = <String, SyncData>{};
    for (final k in {...host.versions.keys, ...guest.versions.keys}) {
      final a = host.versions[k] ?? 0, b = guest.versions[k] ?? 0;
      final left = host.data[k], right = guest.data[k];
      var revision = a >= b ? a : b;
      var selected = a >= b ? left : right;
      if (a == b && !_same(left, right)) {
        revision++;
        if (left == null || right == null) {
          selected = left ?? right;
        } else {
          final first = _time(right) > _time(left) ? right : left;
          final other = identical(first, left) ? right : left;
          selected = first;
          if (k.startsWith('list/')) {
            final songs = List<String>.from(first['songs']);
            final remaining = <String, int>{};
            for (final s in songs) {
              remaining[s] = (remaining[s] ?? 0) + 1;
            }
            for (final s in (other['songs'] as List).cast<String>()) {
              final n = remaining[s] ?? 0;
              if (n == 0) {
                songs.add(s);
              } else {
                remaining[s] = n - 1;
              }
            }
            selected = {...first, 'songs': songs};
          } else if (k.startsWith('track/') && revision == 2) {
            // Different tag readers may have filled different fields.
            final ref = {...first['ref'] as SyncData};
            for (final field in ['artist', 'title', 'durationMs', 'yt']) {
              if (ref[field] == null || ref[field] == '' || ref[field] == 0) {
                if (other['ref'][field] != null) ref[field] = other['ref'][field];
              }
            }
            selected = {...first, 'ref': ref};
            for (final e in other.entries) {
              if (selected[e.key] == null || selected[e.key] == '') selected[e.key] = e.value;
            }
          }
        }
      }
      if (k.startsWith('track/') && left != null && right != null && selected?['audio'] == null) {
        // A temporarily missing drive is not a request to discard audio.
        final available = left['audio'] == null ? right : left;
        if (available['audio'] != null) selected = {...selected!, 'audio': available['audio'], 'ext': available['ext']};
      }
      versions[k] = revision;
      if (selected != null) data[k] = selected;
    }

    // Mirror SQLite cascades when a song was removed concurrently with a
    // change on the other device. No file on either device is deleted.
    bool removed(Object? id) => id is String && versions.containsKey(id) && !data.containsKey(id);
    for (final key in data.keys.toList()) {
      final row = data[key]!;
      switch (key.split('/').first) {
        case 'removed':
          // A copy already present on a newly paired device must survive
          // an old exclusion. Only a versioned deletion can remove it.
          if (data.containsKey(row['track'])) data.remove(key);
        case 'fav' || 'edit' || 'lyrics':
          if (removed(key.substring(key.indexOf('/') + 1))) data.remove(key);
        case 'play':
          if (removed(row['track'])) data.remove(key);
        case 'list':
          data[key] = {...row, 'songs': (row['songs'] as List).where((id) => !removed(id)).toList()};
      }
    }
    return SyncFrame(versions, data);
  }

  Set<String> changesFrom(SyncRecords local) => {
    for (final k in versions.keys)
      if (!_same(local[k], data[k])) k,
  };

  static int _time(SyncData value) => (value['updatedMs'] ?? value['fetchedMs'] ?? 0) as int;
}
