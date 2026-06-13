import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'api_service.dart';
import 'syncmap.dart';

/// Discovers and caches `syncmap.json` for a library item.
///
/// ABS lists unrecognized files (our syncmap.json next to the m4b/epub) as the
/// item's `libraryFiles`, each with an inode (`ino`). We download it with the
/// existing ABS token via [ApiService.buildFileUrl] and cache it on disk. No extra
/// server, no extra auth.
class SyncMapService {
  final ApiService api;
  SyncMapService(this.api);

  final Map<String, SyncMap?> _mem = {};

  Future<File> _cacheFile(String itemId) async {
    final dir = await getApplicationSupportDirectory();
    final d = Directory('${dir.path}/syncmaps');
    if (!await d.exists()) await d.create(recursive: true);
    return File('${d.path}/$itemId.json');
  }

  /// Return the parsed SyncMap for [itemId], or null if the item has no usable map.
  /// [item] is the expanded item JSON (GET /api/items/:id?expanded=1) so we can read
  /// its libraryFiles without an extra request.
  Future<SyncMap?> forItem(String itemId, Map<String, dynamic> item) async {
    if (_mem.containsKey(itemId)) return _mem[itemId];

    // 1) on-disk cache
    final cf = await _cacheFile(itemId);
    if (await cf.exists()) {
      try {
        final m = SyncMap.fromJson(jsonDecode(await cf.readAsString()));
        return _mem[itemId] = m;
      } catch (_) {/* fall through to re-fetch */}
    }

    // 2) find syncmap.json among the item's library files
    final ino = _findSyncmapIno(item);
    if (ino == null) return _mem[itemId] = null;

    try {
      final url = api.buildFileUrl(itemId, ino);
      final resp = await http.get(Uri.parse(url));
      if (resp.statusCode >= 400) return _mem[itemId] = null;
      final m = SyncMap.fromJson(jsonDecode(resp.body));
      await cf.writeAsString(resp.body);
      return _mem[itemId] = m;
    } catch (e) {
      debugPrint('[syncmap] fetch failed for $itemId: $e');
      return _mem[itemId] = null;
    }
  }

  String? _findSyncmapIno(Map<String, dynamic> item) {
    final files = (item['libraryFiles'] as List?) ?? const [];
    for (final f in files) {
      final meta = (f as Map<String, dynamic>)['metadata'] as Map<String, dynamic>?;
      final name = (meta?['filename'] ?? f['metadata']?['relPath'] ?? '') as String;
      if (name.toLowerCase().endsWith('syncmap.json')) {
        return f['ino']?.toString();
      }
    }
    return null;
  }

  void invalidate(String itemId) => _mem.remove(itemId);
}
