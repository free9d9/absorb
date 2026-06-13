import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/reader_provider.dart';

enum ReadMode { toRead, toListen }

/// The fluid listen<->read toggle. Switching carries the position across formats via
/// the item's SyncMap and writes both progress fields to ABS.
///
/// Integration points (see WHISPERSYNC.md):
///   - toRead: read the audio player's current position, compute the CFI, push
///     ReaderScreen(initialCfi: ...).
///   - toListen: read the reader's position -> audio seconds, seek + play, pop.
class ModeSwitchButton extends StatelessWidget {
  final String itemId;
  final Map<String, dynamic> item;
  final ReadMode mode;
  final double Function()? currentAudioSeconds; // injected from the player screen
  final void Function(double seconds)? seekAudio;

  const ModeSwitchButton({
    super.key,
    required this.itemId,
    required this.item,
    required this.mode,
    this.currentAudioSeconds,
    this.seekAudio,
  });

  @override
  Widget build(BuildContext context) {
    final reader = context.read<ReaderProvider>();
    if (mode == ReadMode.toRead) {
      return IconButton(
        tooltip: 'Read',
        icon: const Icon(Icons.menu_book_outlined),
        onPressed: () async {
          // ensure the map is loaded so we can place the reader correctly
          await reader.open(itemId, item);
          final secs = currentAudioSeconds?.call() ?? 0;
          final cfi = reader.cfiForAudioTime(secs);
          if (context.mounted) {
            Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => _lazyReader(itemId, item, cfi),
            ));
          }
        },
      );
    }
    return IconButton(
      tooltip: 'Listen',
      icon: const Icon(Icons.headphones_outlined),
      onPressed: () async {
        final secs = reader.audioTimeForReadingProgress();
        await reader.close();
        if (secs != null) seekAudio?.call(secs);
        if (context.mounted) Navigator.of(context).maybePop();
      },
    );
  }

  // Defer the import cycle: ReaderScreen imports this widget.
  static Widget Function(String, Map<String, dynamic>, String?) _readerBuilder = (_, __, ___) =>
      const SizedBox.shrink();
  static set readerBuilder(Widget Function(String, Map<String, dynamic>, String?) b) =>
      _readerBuilder = b;
  Widget _lazyReader(String id, Map<String, dynamic> it, String? cfi) =>
      _readerBuilder(id, it, cfi);
}
