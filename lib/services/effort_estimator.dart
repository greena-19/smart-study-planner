import '../models/study_feedback.dart';

class EffortEstimator {
  Map<String, double> calculateFactors(List<StudyFeedback> feedback) {
    final ratios = <String, List<double>>{};

    for (final item in feedback) {
      if (!item.recommendationAccepted ||
          item.estimatedMinutes <= 0 ||
          item.actualMinutes <= 0 ||
          item.courseId.isEmpty) {
        continue;
      }

      final ratio = item.effortRatio.clamp(0.5, 2.0).toDouble();

      ratios.putIfAbsent(item.courseId, () => []).add(ratio);
    }

    return ratios.map((courseId, values) {
      final total = values.fold<double>(0.0, (sum, value) => sum + value);

      final average = total / values.length;

      return MapEntry(courseId, average.clamp(0.5, 2.0).toDouble());
    });
  }

  int predictMinutes({
    required int estimatedMinutes,
    required String courseId,
    required Map<String, double> factors,
  }) {
    if (estimatedMinutes <= 0) {
      throw ArgumentError('Invalid estimated duration.');
    }

    final rawFactor = factors[courseId] ?? 1.0;

    final factor = rawFactor.isFinite
        ? rawFactor.clamp(0.5, 2.0).toDouble()
        : 1.0;

    return (estimatedMinutes * factor).ceil();
  }
}
