import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'api_service.dart';

/// Locates and caches the EPUB file inside a library item, so the reader can open it
/// (online or offline). The audiobook + ebook share one ABS item folder, so the epub
/// is just another `libraryFile`.
class EbookService {
  final ApiService api;
  EbookService(this.api);

  /// Returns the local path to a cached EPUB for [itemId], downloading it if needed.
  Future<File?> ensureEpub(String itemId, Map<String, dynamic> item) async {
    final ino = _findEpubIno(item);
    if (ino == null) return null;

    final dir = await getApplicationSupportDirectory();
    final d = Directory('${dir.path}/ebooks');
    if (!await d.exists()) await d.create(recursive: true);
    final dest = File('${d.path}/$itemId.epub');
    if (await dest.exists() && await dest.length() > 0) return dest;

    try {
      final url = api.buildFileUrl(itemId, ino);
      final resp = await http.get(Uri.parse(url));
      if (resp.statusCode >= 400) return null;
      await dest.writeAsBytes(resp.bodyBytes);
      return dest;
    } catch (e) {
      debugPrint('[ebook] download failed for $itemId: $e');
      return null;
    }
  }

  bool itemHasEbook(Map<String, dynamic> item) => _findEpubIno(item) != null;

  String? _findEpubIno(Map<String, dynamic> item) {
    final files = (item['libraryFiles'] as List?) ?? const [];
    for (final f in files) {
      final meta = (f as Map<String, dynamic>)['metadata'] as Map<String, dynamic>?;
      final name = (meta?['filename'] ?? '') as String;
      if (name.toLowerCase().endsWith('.epub')) return f['ino']?.toString();
    }
    return null;
  }
}
