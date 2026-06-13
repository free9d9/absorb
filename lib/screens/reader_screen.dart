import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_epub_viewer/flutter_epub_viewer.dart';
import 'package:provider/provider.dart';

import '../providers/reader_provider.dart';
import '../widgets/mode_switch_button.dart';

/// EPUB reader hosting flutter_epub_viewer (epub.js under the hood, so the CFIs the
/// aligner produces and the ones ABS stores interoperate). Opens at [initialCfi]
/// when switching in from listening.
class ReaderScreen extends StatefulWidget {
  final String itemId;
  final Map<String, dynamic> item;
  final String? initialCfi;
  const ReaderScreen({
    super.key,
    required this.itemId,
    required this.item,
    this.initialCfi,
  });

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  final _controller = EpubController();
  late final ReaderProvider _reader;

  @override
  void initState() {
    super.initState();
    _reader = context.read<ReaderProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  Future<void> _open() async {
    final ok = await _reader.open(widget.itemId, widget.item);
    if (!ok || _reader.epubPath == null) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('No ebook available for this title')));
        Navigator.of(context).pop();
      }
      return;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _reader.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final path = _reader.epubPath;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Read'),
        actions: [
          if (_reader.approximate)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Center(child: Text('~ approximate', style: TextStyle(fontSize: 12))),
            ),
          ModeSwitchButton(itemId: widget.itemId, item: widget.item, mode: ReadMode.toListen),
        ],
      ),
      body: path == null
          ? const Center(child: CircularProgressIndicator())
          : EpubViewer(
              epubSource: EpubSource.fromFile(File(path)),
              epubController: _controller,
              initialCfi: widget.initialCfi,
              onRelocated: (loc) =>
                  _reader.onRelocated(loc.startCfi, loc.progress.toDouble()),
            ),
    );
  }
}
