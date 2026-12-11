import 'dart:convert';
import 'dart:typed_data';

import 'detection.dart';
import 'recommendations.dart';

class AnalyzeResult {
  final List<Detection> detections;
  final List<String> conditions;
  final double severity;
  final String tier;
  final bool isUncertain;
  final Recommendations recommendations;
  final String disclaimer;
  final Uint8List? annotatedImage;
  final String annotatedMime;

  const AnalyzeResult({
    required this.detections,
    required this.conditions,
    required this.severity,
    required this.tier,
    required this.isUncertain,
    required this.recommendations,
    required this.disclaimer,
    required this.annotatedImage,
    required this.annotatedMime,
  });

  factory AnalyzeResult.fromJson(Map<String, dynamic> json) {
    final detections = (json['detections'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Detection.fromJson)
        .toList();

    final conditions = (json['detected_conditions'] as List? ?? const [])
        .map((item) => item.toString())
        .where((item) => item.isNotEmpty)
        .toList();

    final severity = _asDouble(json['severity_score']);
    final rawTier = (json['severity_tier'] ?? '').toString();

    final recJson = json['recommendations'];
    final recommendations = recJson is Map<String, dynamic>
        ? Recommendations.fromJson(recJson)
        : Recommendations.fromRawText((json['recommendation'] ?? '').toString());

    final rawImage = (json['annotated_image_base64'] ??
            json['annotated_image'] ??
            '')
        .toString();

    return AnalyzeResult(
      detections: detections,
      conditions: conditions.isEmpty
          ? detections.map((d) => d.label).toSet().toList()
          : conditions,
      severity: severity,
      tier: rawTier.isNotEmpty ? rawTier : _tierFor(severity),
      isUncertain: json['is_uncertain'] == true ||
          detections.isEmpty ||
          detections.every((d) => d.confidence < 0.45),
      recommendations: recommendations,
      disclaimer: (json['disclaimer'] ?? '').toString(),
      annotatedImage: rawImage.isEmpty ? null : _decodeImage(rawImage),
      annotatedMime: (json['annotated_image_mime'] ?? 'image/webp').toString(),
    );
  }
}

double _asDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse('$value') ?? 0.0;
}

String _tierFor(double score) {
  if (score < 30) return 'low';
  if (score < 60) return 'moderate';
  return 'high';
}

Uint8List? _decodeImage(String raw) {
  var data = raw;
  if (data.contains(',')) data = data.split(',').last;
  try {
    return base64Decode(data);
  } catch (_) {
    return null;
  }
}
