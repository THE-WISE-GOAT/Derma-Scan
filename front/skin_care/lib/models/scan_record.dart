import 'dart:convert';

import 'detection.dart';
import 'recommendations.dart';

class ScanRecord {
  final int? id;
  final DateTime createdAt;
  final double severity;
  final String tier;
  final bool isUncertain;
  final List<String> conditions;
  final List<Detection> detections;
  final Recommendations recommendations;
  final String disclaimer;
  final String notes;
  final String? originalImagePath;
  final String? annotatedImagePath;

  const ScanRecord({
    this.id,
    required this.createdAt,
    required this.severity,
    required this.tier,
    required this.isUncertain,
    required this.conditions,
    required this.detections,
    required this.recommendations,
    required this.disclaimer,
    this.notes = '',
    this.originalImagePath,
    this.annotatedImagePath,
  });

  String get tierLabel {
    switch (tier) {
      case 'high':
        return 'High';
      case 'moderate':
        return 'Moderate';
      default:
        return 'Low';
    }
  }

  String get conditionLabel => conditions.isEmpty
      ? 'No visible issues'
      : conditions
          .map((item) => item.replaceAll('_', ' '))
          .join(', ');

  ScanRecord copyWith({
    int? id,
    String? notes,
    String? originalImagePath,
    String? annotatedImagePath,
  }) {
    return ScanRecord(
      id: id ?? this.id,
      createdAt: createdAt,
      severity: severity,
      tier: tier,
      isUncertain: isUncertain,
      conditions: conditions,
      detections: detections,
      recommendations: recommendations,
      disclaimer: disclaimer,
      notes: notes ?? this.notes,
      originalImagePath: originalImagePath ?? this.originalImagePath,
      annotatedImagePath: annotatedImagePath ?? this.annotatedImagePath,
    );
  }

  String get contextSummary {
    final buffer = StringBuffer()
      ..writeln('Scan date: ${createdAt.toLocal()}')
      ..writeln('Detected conditions: $conditionLabel')
      ..writeln('Severity: ${severity.toStringAsFixed(1)}/100 ($tierLabel)')
      ..writeln('Result uncertain: ${isUncertain ? 'yes' : 'no'}');
    if (detections.isNotEmpty) {
      final chips = detections
          .map((d) => '${d.prettyLabel} ${(d.confidence * 100).round()}%')
          .join(', ');
      buffer.writeln('Confidence: $chips');
    }
    if (recommendations.contextText.isNotEmpty) {
      buffer.writeln('Advice given: ${recommendations.contextText}');
    }
    return buffer.toString().trim();
  }

  Map<String, Object?> toMap() => {
        'created_at': createdAt.millisecondsSinceEpoch,
        'severity': severity,
        'tier': tier,
        'is_uncertain': isUncertain ? 1 : 0,
        'conditions': jsonEncode(conditions),
        'detections_json': jsonEncode(
          detections.map((d) => d.toJson()).toList(),
        ),
        'recommendations_json': jsonEncode(recommendations.toJson()),
        'disclaimer': disclaimer,
        'notes': notes,
        'original_image_path': originalImagePath,
        'annotated_image_path': annotatedImagePath,
      };

  factory ScanRecord.fromMap(Map<String, Object?> map) {
    List<dynamic> decodeList(Object? raw) {
      if (raw is String && raw.isNotEmpty) {
        try {
          final value = jsonDecode(raw);
          if (value is List) return value;
        } catch (_) {}
      }
      return const [];
    }

    Map<String, dynamic> decodeMap(Object? raw) {
      if (raw is String && raw.isNotEmpty) {
        try {
          final value = jsonDecode(raw);
          if (value is Map<String, dynamic>) return value;
        } catch (_) {}
      }
      return const {};
    }

    final conditions = decodeList(map['conditions'])
        .map((item) => item.toString())
        .toList();

    final detections = decodeList(map['detections_json'])
        .whereType<Map<String, dynamic>>()
        .map(Detection.fromJson)
        .toList();

    return ScanRecord(
      id: map['id'] as int?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['created_at'] as int?) ?? 0,
      ),
      severity: (map['severity'] as num?)?.toDouble() ?? 0.0,
      tier: (map['tier'] ?? 'low').toString(),
      isUncertain: ((map['is_uncertain'] as int?) ?? 0) == 1,
      conditions: conditions,
      detections: detections,
      recommendations: Recommendations.fromJson(
        decodeMap(map['recommendations_json']),
      ),
      disclaimer: (map['disclaimer'] ?? '').toString(),
      notes: (map['notes'] ?? '').toString(),
      originalImagePath: map['original_image_path'] as String?,
      annotatedImagePath: map['annotated_image_path'] as String?,
    );
  }
}
