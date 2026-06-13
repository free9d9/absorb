/// Whispersync map model + bidirectional lookup.
///
/// Dart port of wsalign's syncmap.py (the reference implementation). Pure Dart, no
/// Flutter deps, so it is unit-testable. A position is either:
///   - `gc`  : global char offset into the book's normalized text (canonical), or
///   - `cfi` : an epub.js-compatible CFI (interchange — what the reader jumps to).
/// Lookups are binary search + linear interpolation between neighbouring anchors.
library;

class SyncAnchor {
  final double t; // audio seconds
  final int gc; // global char offset
  final double q; // confidence 0..100
  final String? cfi;
  const SyncAnchor(this.t, this.gc, this.q, this.cfi);

  factory SyncAnchor.fromJson(Map<String, dynamic> j) => SyncAnchor(
        (j['t'] as num).toDouble(),
        (j['gc'] as num).toInt(),
        (j['q'] as num?)?.toDouble() ?? 0,
        j['cfi'] as String?,
      );
}

class SpineEntry {
  final int i;
  final String href;
  final int gcStart;
  final int gcEnd;
  final String cfiBase;
  const SpineEntry(this.i, this.href, this.gcStart, this.gcEnd, this.cfiBase);

  factory SpineEntry.fromJson(Map<String, dynamic> j) => SpineEntry(
        (j['i'] as num).toInt(),
        j['href'] as String? ?? '',
        (j['gcStart'] as num).toInt(),
        (j['gcEnd'] as num).toInt(),
        j['cfiBase'] as String? ?? '',
      );
}

class SyncMap {
  final String grade;
  final List<SyncAnchor> anchors;
  final List<SpineEntry> spine;
  final List<double> _ts;
  final List<int> _gcs;

  SyncMap._(this.grade, this.anchors, this.spine)
      : _ts = anchors.map((a) => a.t).toList(growable: false),
        _gcs = anchors.map((a) => a.gc).toList(growable: false);

  factory SyncMap.fromJson(Map<String, dynamic> j) {
    final anchors = ((j['anchors'] as List?) ?? const [])
        .map((e) => SyncAnchor.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
    _validateMonotonic(anchors);
    final spine = ((j['spine'] as List?) ?? const [])
        .map((e) => SpineEntry.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
    final grade =
        (j['quality'] as Map<String, dynamic>?)?['grade'] as String? ?? 'sparse';
    return SyncMap._(grade, anchors, spine);
  }

  bool get isUsable => anchors.length >= 2;
  bool get isApproximate => grade == 'sparse';

  /// EPUB global-char position -> audio seconds.
  double? timeForGc(int gc) => _interpInt(_gcs, _ts, gc);

  /// Audio seconds -> EPUB global-char position.
  double? gcForTime(double t) => _interpDouble(_ts, _gcs.map((g) => g.toDouble()).toList(), t);

  /// Nearest anchor's CFI for an audio time (the reader jumps with display(cfi:)).
  String? cfiForTime(double t) {
    if (anchors.isEmpty) return null;
    var i = _bisectLeftDouble(_ts, t);
    if (i < 0) i = 0;
    if (i >= anchors.length) i = anchors.length - 1;
    return anchors[i].cfi;
  }

  SpineEntry? spineForGc(int gc) {
    for (final s in spine) {
      if (s.gcStart <= gc && gc < s.gcEnd) return s;
    }
    return spine.isNotEmpty ? spine.last : null;
  }

  // ---- interpolation helpers (match the Python reference) -------------------
  static double? _interpDouble(List<double> xs, List<double> ys, double x) {
    if (xs.isEmpty) return null;
    final i = _bisectLeftDouble(xs, x);
    if (i <= 0) return ys.first;
    if (i >= xs.length) return ys.last;
    final x0 = xs[i - 1], x1 = xs[i], y0 = ys[i - 1], y1 = ys[i];
    if (x1 == x0) return y0;
    return y0 + (x - x0) / (x1 - x0) * (y1 - y0);
  }

  static double? _interpInt(List<int> xs, List<double> ys, int x) {
    if (xs.isEmpty) return null;
    final i = _bisectLeftInt(xs, x);
    if (i <= 0) return ys.first;
    if (i >= xs.length) return ys.last;
    final x0 = xs[i - 1], x1 = xs[i], y0 = ys[i - 1], y1 = ys[i];
    if (x1 == x0) return y0;
    return y0 + (x - x0) / (x1 - x0) * (y1 - y0);
  }

  static int _bisectLeftDouble(List<double> a, double x) {
    var lo = 0, hi = a.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (a[mid] < x) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  static int _bisectLeftInt(List<int> a, int x) {
    var lo = 0, hi = a.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (a[mid] < x) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  static void _validateMonotonic(List<SyncAnchor> a) {
    double lastT = -1;
    int lastGc = -1;
    for (var k = 0; k < a.length; k++) {
      if (a[k].t <= lastT || a[k].gc <= lastGc) {
        throw FormatException('anchors not strictly increasing at index $k');
      }
      lastT = a[k].t;
      lastGc = a[k].gc;
    }
  }
}
