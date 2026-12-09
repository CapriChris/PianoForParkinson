import 'dart:math';

import 'contracts.dart';

/// Supplementary, versioned population statistics. Native sample-CV scores
/// remain unchanged. Fractions preserve integer-only, microsecond storage.
/// Match Web availability by requiring two samples for dispersion.
Json commonTimingStatistics(Iterable<int> input, {bool includeCv = true}) {
  final values = input.toList()..sort();
  final n = values.length;
  if (n == 0) {
    return {
      'samples': 0,
      'mean_numerator_us': null,
      'mean_denominator': null,
      'population_variance_numerator_us2': null,
      'population_variance_denominator': null,
      'population_cv_ppm': null,
    };
  }
  final sum = values.fold<BigInt>(BigInt.zero, (a, b) => a + BigInt.from(b));
  final squares = values.fold<BigInt>(
    BigInt.zero,
    (a, b) => a + BigInt.from(b).pow(2),
  );
  final variance = BigInt.from(n) * squares - sum.pow(2);
  final limit = BigInt.from(0x7fffffffffffffff);
  final safe = sum.abs() <= limit && variance <= limit;
  final mean = sum.toDouble() / n;
  final hasVariance = safe && n >= 2;
  return {
    'samples': n,
    'mean_numerator_us': safe ? sum.toInt() : null,
    'mean_denominator': safe ? n : null,
    'population_variance_numerator_us2': hasVariance ? variance.toInt() : null,
    'population_variance_denominator': hasVariance ? n * n : null,
    'population_cv_ppm': includeCv && hasVariance && mean.abs() >= 0.000001
        ? (sqrt(max(0, variance.toDouble() / (n * n))) / mean * 1000000).round()
        : null,
    'quality_flags': safe ? <String>[] : ['INTEGER_OVERFLOW'],
  };
}
