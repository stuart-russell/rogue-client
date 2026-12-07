/// How far a held seek key moves, based on how long it has been down.
///
/// A fresh tap always seeks 10 s. Repeats stay at 10 s briefly, then ramp up
/// so a long film can be crossed without hundreds of presses.
int seekStepSeconds(Duration held) {
  if (held < const Duration(milliseconds: 1500)) return 10;
  if (held < const Duration(seconds: 3)) return 30;
  if (held < const Duration(seconds: 5)) return 60;
  if (held < const Duration(seconds: 8)) return 120;
  if (held < const Duration(seconds: 12)) return 300;
  return 600;
}

/// Short label for a seek step, e.g. `10s`, `1m`, `1m 30s`.
String seekStepLabel(int seconds) {
  final value = seconds.abs();
  if (value < 60) return '${value}s';
  final minutes = value ~/ 60;
  final rest = value % 60;
  return rest == 0 ? '${minutes}m' : '${minutes}m ${rest}s';
}
