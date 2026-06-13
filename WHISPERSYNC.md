# Whispersync fork — read↔listen position sync

This fork adds an EPUB reader and audio↔text position sync on top of Absorb, driven
by a `syncmap.json` the server generates with `wsalign` (see the parent repo,
`aligner/`). Branch: `whispersync`. All new code lives in new files so the fork stays
rebasable on upstream; only a handful of tiny edits touch upstream files.

## New files (added on this branch)

| File | Role |
|---|---|
| `lib/services/syncmap.dart` | SyncMap model + bidirectional lookup (port of `wsalign/syncmap.py`). Pure Dart, unit-tested in `test/syncmap_test.dart`. |
| `lib/services/syncmap_service.dart` | Fetch+cache `syncmap.json` from the item's `libraryFiles` via the existing ABS token. |
| `lib/services/ebook_service.dart` | Locate + download/cache the item's EPUB. |
| `lib/services/ebook_progress_service.dart` | Debounced PATCH of `ebookLocation`/`ebookProgress`. |
| `lib/providers/reader_provider.dart` | Reading-session state; maps position to/from audio via the SyncMap. |
| `lib/screens/reader_screen.dart` | `flutter_epub_viewer` host (epub.js → CFI-compatible with ABS). |
| `lib/widgets/mode_switch_button.dart` | The listen↔read toggle. |

## Required edits to upstream files (small, deliberate)

1. **`pubspec.yaml`** — add the reader dependency:
   ```yaml
   dependencies:
     flutter_epub_viewer: ^1.0.0   # wraps epub.js via flutter_inappwebview
   ```
   Fallback if it disappoints: vendor it under `packages/` (it's MIT; the repo already
   vendors `just_audio`).

2. **`lib/services/api_service.dart`** — add one method (mirrors the existing
   `updateProgress`, which already PATCHes `/api/me/progress/:id`):
   ```dart
   /// PATCH /api/me/progress/:itemId  { ebookLocation, ebookProgress }
   Future<void> updateEbookProgress(String itemId,
       {required String ebookLocation, required double ebookProgress}) async {
     await http.patch(
       Uri.parse('$_cleanBaseUrl/api/me/progress/$itemId'),
       headers: _authJsonHeaders,
       body: jsonEncode({'ebookLocation': ebookLocation, 'ebookProgress': ebookProgress}),
     );
   }
   ```
   `buildFileUrl(itemId, ino)` already exists and is what the syncmap/ebook services use.

3. **`lib/main.dart`** — register the provider + the lazy reader builder (breaks the
   widget import cycle):
   ```dart
   ChangeNotifierProvider(create: (ctx) => ReaderProvider(
     SyncMapService(ctx.read<ApiService>()),
     EbookService(ctx.read<ApiService>()),
     EbookProgressService(ctx.read<ApiService>()),
   )),
   // after runApp wiring:
   ModeSwitchButton.readerBuilder = (id, item, cfi) =>
       ReaderScreen(itemId: id, item: item, initialCfi: cfi);
   ```

4. **Player screen** (the now-playing UI) — show the Read button when a map exists:
   ```dart
   if (context.read<ReaderProvider>().hasSync || ebookService.itemHasEbook(item))
     ModeSwitchButton(
       itemId: itemId, item: item, mode: ReadMode.toRead,
       currentAudioSeconds: () => player.positionSeconds,
       seekAudio: (s) => player.seek(Duration(seconds: s.round())),
     ),
   ```

## Mode-switch behavior

- **Listen → Read**: pause, read audio seconds, `syncMap.cfiForTime(t)` → open reader at
  that CFI, then PATCH both audio + `ebookLocation`/`ebookProgress`.
- **Read → Listen**: epub.js `onRelocated` keeps `currentCfi`/`progress`; on switch,
  `reader.audioTimeForReadingProgress()` → seek `just_audio`, resume.
- `syncMap.grade == 'sparse'` (GraphicAudio / dramatized) shows an "approximate"
  affordance; verbatim switches silently.

## Status

`syncmap.dart` + its tests are complete and match the Python reference. The services
and screens are house-style scaffolds; finishing them needs the Flutter toolchain
(not available in the autonomous build). Run `flutter pub get && flutter test` to
exercise `test/syncmap_test.dart` first.
