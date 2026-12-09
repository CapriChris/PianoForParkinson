import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:piano_practice/domain/common_timing_metrics.dart';

void main() {
  test(
    'shared golden timing vectors agree with the Web population formula',
    () {
      final fixture = jsonDecode(
        File('test/fixtures/common-timing-v1.json').readAsStringSync(),
      ) as Map;
      for (final item in fixture['cases'] as List) {
        final stats = commonTimingStatistics(
          (item['samples_us'] as List).cast<int>(),
        );
        final n = stats['mean_denominator'] as int?;
        final mean = n == null
            ? null
            : (stats['mean_numerator_us'] as int) / n / 1000;
        expect(mean, item['mean_ms'], reason: item['name']);
        final varianceNumerator =
            stats['population_variance_numerator_us2'] as int?;
        final varianceDenominator =
            stats['population_variance_denominator'] as int?;
        final expectedStd = item['std_ms'] as num?;
        if (expectedStd == null) {
          expect(varianceNumerator, isNull, reason: item['name']);
          expect(varianceDenominator, isNull, reason: item['name']);
        } else {
          final std = sqrt(varianceNumerator! / varianceDenominator!) / 1000;
          expect(std, closeTo(expectedStd, 1e-12), reason: item['name']);
        }
        expect(
          stats['population_cv_ppm'],
          item['cv_ppm'],
          reason: item['name'],
        );
      }
    },
  );
  test('common timing preserves signed samples and population variance', () {
    final result = commonTimingStatistics([1000, 2000, 3000]);
    expect(result['samples'], 3);
    expect(result['mean_numerator_us'], 6000);
    expect(result['mean_denominator'], 3);
    expect(result['population_variance_numerator_us2'], 6000000);
    expect(result['population_variance_denominator'], 9);
    expect(result['population_cv_ppm'], 408248);
  });
  test('empty, one sample and balanced signed errors stay distinct', () {
    expect(commonTimingStatistics([])['mean_numerator_us'], isNull);
    final single = commonTimingStatistics([1000]);
    expect(single['mean_numerator_us'], 1000);
    expect(single['mean_denominator'], 1);
    expect(single['population_variance_numerator_us2'], isNull);
    expect(single['population_variance_denominator'], isNull);
    expect(single['population_cv_ppm'], isNull);
    expect(commonTimingStatistics([-1000, 1000])['population_cv_ppm'], isNull);
  });
}
