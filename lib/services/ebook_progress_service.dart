import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api_service.dart';

/// Debounced writer of ebook reading position back to ABS.
///
/// ABS stores `ebookLocation` (an epub.js CFI) and `ebookProgress` (0..1) on the
/// SAME mediaProgress record as audio `currentTime`/`progress`, so writing them
/// keeps the ABS web reader and any other client in sync. Mirrors the cadence of
/// the existing progress_sync_service for audio (~every 30s, plus on pause/close).
class EbookProgressService {
  final ApiService api;
  final Duration debounce;
  EbookProgressService(this.api, {this.debounce = const Duration(seconds: 30)});

  Timer? _timer;
  String? _itemId;
  String? _pendingCfi;
  double? _pendingProgress;

  void report(String itemId, String cfi, double progress) {
    _itemId = itemId;
    _pendingCfi = cfi;
    _pendingProgress = progress;
    _timer ??= Timer(debounce, _flush);
  }

  Future<void> flushNow() async {
    _timer?.cancel();
    _timer = null;
    await _flush();
  }

  Future<void> _flush() async {
    _timer = null;
    final id = _itemId, cfi = _pendingCfi, prog = _pendingProgress;
    if (id == null || cfi == null || prog == null) return;
    try {
      // NOTE: requires a small ApiService addition — see WHISPERSYNC.md
      // updateEbookProgress(itemId, ebookLocation: cfi, ebookProgress: prog)
      // -> PATCH /api/me/progress/{itemId} { ebookLocation, ebookProgress }
      await api.updateEbookProgress(id, ebookLocation: cfi, ebookProgress: prog);
    } catch (e) {
      debugPrint('[ebookProgress] flush failed: $e');
    }
  }
}
