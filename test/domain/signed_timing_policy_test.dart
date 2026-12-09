import 'package:flutter_test/flutter_test.dart';
import 'package:piano_practice/domain/common_timing_metrics.dart';

void main() {
  test('signed-error groups can explicitly omit non-applicable generic CV', () {
    expect(
      commonTimingStatistics([
        -1000,
        -2000,
      ], includeCv: false)['population_cv_ppm'],
      isNull,
    );
    expect(
      commonTimingStatistics([
        -1000,
        -2000,
      ], includeCv: false)['mean_numerator_us'],
      -3000,
    );
  });
}
