double _asDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse('$value') ?? 0.0;
}

class Detection {
  final String label;
  final double confidence;
  final List<double> bbox;

  const Detection({
    required this.label,
    required this.confidence,
    this.bbox = const [],
  });

  factory Detection.fromJson(Map<String, dynamic> json) {
    final rawBox = json['bbox'];
    return Detection(
      label: (json['label'] ?? json['class'] ?? 'unknown').toString(),
      confidence: _asDouble(json['confidence']),
      bbox: rawBox is List
          ? rawBox.map((value) => _asDouble(value)).toList()
          : const [],
    );
  }

  Map<String, dynamic> toJson() => {
        'label': label,
        'confidence': confidence,
        'bbox': bbox,
      };

  String get prettyLabel =>
      label.replaceAll('_', ' ').replaceAll('-', ' ').trim();
}
