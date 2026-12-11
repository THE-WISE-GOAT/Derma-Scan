class Recommendations {
  final String summary;
  final List<String> routine;
  final List<String> ingredients;
  final String seeDermatologist;

  const Recommendations({
    this.summary = '',
    this.routine = const [],
    this.ingredients = const [],
    this.seeDermatologist = '',
  });

  factory Recommendations.fromJson(
    Map<String, dynamic>? json, {
    String? fallbackText,
  }) {
    if (json == null) {
      return Recommendations(summary: fallbackText ?? '');
    }

    List<String> readList(dynamic value) {
      if (value is List) {
        return value
            .map((item) => item.toString().trim())
            .where((item) => item.isNotEmpty)
            .toList();
      }
      if (value is String && value.trim().isNotEmpty) {
        return [value.trim()];
      }
      return const [];
    }

    return Recommendations(
      summary: (json['summary'] ?? fallbackText ?? '').toString().trim(),
      routine: readList(json['routine']),
      ingredients: readList(json['ingredients']),
      seeDermatologist: (json['see_dermatologist'] ?? '').toString().trim(),
    );
  }

  factory Recommendations.fromRawText(String text) {
    if (text.trim().isEmpty) return const Recommendations();
    return Recommendations(
      summary: text,
      routine: text
          .split('\n')
          .map((line) => line.replaceFirst(RegExp(r'^[-*•\s]+'), '').trim())
          .where((line) => line.isNotEmpty)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'summary': summary,
        'routine': routine,
        'ingredients': ingredients,
        'see_dermatologist': seeDermatologist,
      };

  String get contextText {
    final buffer = StringBuffer();
    if (summary.isNotEmpty) buffer.writeln(summary);
    if (routine.isNotEmpty) {
      buffer.writeln('Routine: ${routine.join('; ')}');
    }
    if (ingredients.isNotEmpty) {
      buffer.writeln('Ingredients: ${ingredients.join(', ')}');
    }
    if (seeDermatologist.isNotEmpty) buffer.writeln(seeDermatologist);
    return buffer.toString().trim();
  }
}
