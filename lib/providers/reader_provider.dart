import 'package:flutter/foundation.dart';

import '../services/ebook_progress_service.dart';
import '../services/ebook_service.dart';
import '../services/syncmap.dart';
import '../services/syncmap_service.dart';

/// Holds the active reading session and bridges position to/from the audio player
/// through the item's SyncMap.
class ReaderProvider extends ChangeNotifier {
  final SyncMapService syncMaps;
  final EbookService ebooks;
  final EbookProgressService ebookProgress;

  ReaderProvider(this.syncMaps, this.ebooks, this.ebookProgress);

  String? itemId;
  SyncMap? syncMap;
  String? epubPath;
  String? currentCfi;
  double progress = 0;

  bool get hasSync => syncMap?.isUsable ?? false;
  bool get approximate => syncMap?.isApproximate ?? true;

  Future<bool> open(String id, Map<String, dynamic> item) async {
    itemId = id;
    final epub = await ebooks.ensureEpub(id, item);
    if (epub == null) return false;
    epubPath = epub.path;
    syncMap = await syncMaps.forItem(id, item);
    notifyListeners();
    return true;
  }

  /// Called by the reader on epub.js relocation events.
  void onRelocated(String cfi, double readerProgress) {
    currentCfi = cfi;
    progress = readerProgress;
    if (itemId != null) ebookProgress.report(itemId!, cfi, readerProgress);
    notifyListeners();
  }

  /// CFI to open the reader at for a given audio position (listen -> read).
  String? cfiForAudioTime(double seconds) => syncMap?.cfiForTime(seconds);

  /// Audio seconds for the current reading position (read -> listen). Uses the
  /// spine table to turn an epub.js relocation into a gc, then gc -> time.
  double? audioTimeForReadingProgress() {
    final m = syncMap;
    if (m == null || m.spine.isEmpty) return null;
    // Approximate gc from overall reading progress across the book's gc span.
    final lastGc = m.spine.last.gcEnd;
    final gc = (progress.clamp(0.0, 1.0) * lastGc).round();
    return m.timeForGc(gc);
  }

  Future<void> close() async {
    await ebookProgress.flushNow();
  }
}
