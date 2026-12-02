import 'dart:collection';

import '../model/scan_text_models.dart';

/// Accepts a scanned account number only once it repeats across recent
/// camera frames, since OCR flickers individual digits from frame to frame.
///
/// Two agreeing reads out of the last three is enough: a flickered digit
/// rarely repeats, a number the printed bank would reject never reaches
/// here, and the bank's confirmed account name is checked before anything
/// else happens.
class ScanFrameStabilizer {
  ScanFrameStabilizer({this.window = 3, this.required = 2});

  /// How many recent frames are kept.
  final int window;

  /// How many frames in the window must read a number before it is accepted.
  final int required;

  final Queue<ScanCandidates> _frames = Queue<ScanCandidates>();

  /// Records one frame. Returns the stable result once a number has held
  /// steady, or `null` until then.
  ScanCandidates? add(ScanCandidates frame) {
    _frames.addLast(frame);
    while (_frames.length > window) {
      _frames.removeFirst();
    }

    final stable = [
      for (final MapEntry(key: number, value: count) in _counts().entries)
        if (count >= required) number,
    ];
    if (stable.isEmpty) return null;
    return ScanCandidates(
      accountNumbers: stable,
      bankTextLines: <String>{
        for (final f in _frames) ...f.bankTextLines,
      }.toList(),
      labelledNumbers: {
        for (final f in _frames)
          for (final n in f.labelledNumbers)
            if (stable.contains(n)) n,
      },
    );
  }

  /// True while a number is in the window but none has held steady yet.
  bool get forming {
    final counts = _counts();
    return counts.isNotEmpty && counts.values.every((c) => c < required);
  }

  /// How many frames in the window read each number, in first-seen order.
  Map<String, int> _counts() {
    final counts = <String, int>{};
    for (final f in _frames) {
      for (final number in f.accountNumbers.toSet()) {
        counts[number] = (counts[number] ?? 0) + 1;
      }
    }
    return counts;
  }

  /// Clears the window, e.g. when the camera retargets.
  void reset() => _frames.clear();
}
