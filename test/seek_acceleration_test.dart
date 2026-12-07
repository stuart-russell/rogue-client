import 'package:flutter_test/flutter_test.dart';
import 'package:rogue/core/seek_acceleration.dart';

void main() {
  group('seekStepSeconds', () {
    test('starts at 10 s and ramps up with the hold duration', () {
      expect(seekStepSeconds(Duration.zero), 10);
      expect(seekStepSeconds(const Duration(milliseconds: 1499)), 10);

      expect(seekStepSeconds(const Duration(milliseconds: 1500)), 30);
      expect(
        seekStepSeconds(const Duration(seconds: 2, milliseconds: 999)),
        30,
      );

      expect(seekStepSeconds(const Duration(seconds: 3)), 60);
      expect(
        seekStepSeconds(const Duration(seconds: 4, milliseconds: 999)),
        60,
      );

      expect(seekStepSeconds(const Duration(seconds: 5)), 120);
      expect(
        seekStepSeconds(const Duration(seconds: 7, milliseconds: 999)),
        120,
      );

      expect(seekStepSeconds(const Duration(seconds: 8)), 300);
      expect(
        seekStepSeconds(const Duration(seconds: 11, milliseconds: 999)),
        300,
      );

      expect(seekStepSeconds(const Duration(seconds: 12)), 600);
      expect(seekStepSeconds(const Duration(minutes: 2)), 600);
    });
  });

  group('seekStepLabel', () {
    test('uses seconds below a minute and minutes above', () {
      expect(seekStepLabel(10), '10s');
      expect(seekStepLabel(-30), '30s');
      expect(seekStepLabel(60), '1m');
      expect(seekStepLabel(-120), '2m');
      expect(seekStepLabel(600), '10m');
      expect(seekStepLabel(90), '1m 30s');
    });
  });
}
