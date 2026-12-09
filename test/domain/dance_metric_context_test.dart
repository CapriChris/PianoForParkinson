import 'package:flutter_test/flutter_test.dart';
import 'package:piano_practice/domain/dance_training.dart';

void main() {
  test(
    'only observed valid playback speeds enter metric comparison context',
    () {
      final ledger = PlaybackLedger();
      ledger.observe(from: 0, to: 500, wallMs: 500, speed: 1, playing: true);
      ledger.observe(from: 500, to: 750, wallMs: 500, speed: .5, playing: true);
      ledger.observe(
        from: 750,
        to: 1000,
        wallMs: 500,
        speed: 2,
        playing: false,
      );
      expect(ledger.observedRatesPermille, [500, 1000]);
      expect(ledger.activeMs, 1000);
      expect(ledger.coveredMs, 750);
    },
  );
}
