import 'dart:convert';

/// Skin profile saved on this device. It gives the assistant useful context.
class UserProfile {
  final String displayName;
  final String ageGroup;
  final String skinType;
  final List<String> concerns;
  final String allergies;
  final bool reminderEnabled;
  final int reminderMinutes;

  const UserProfile({
    this.displayName = '',
    this.ageGroup = '',
    this.skinType = '',
    this.concerns = const [],
    this.allergies = '',
    this.reminderEnabled = false,
    this.reminderMinutes = 20 * 60,
  });

  static const List<String> ageGroups = [
    'Under 18',
    '18 - 24',
    '25 - 34',
    '35 - 44',
    '45 - 54',
    '55+',
  ];

  static const List<String> skinTypes = [
    'Oily',
    'Dry',
    'Combination',
    'Sensitive',
    'Normal',
  ];

  static const List<String> concernOptions = [
    'Acne',
    'Dark spots',
    'Dryness',
    'Oiliness',
    'Redness',
    'Sensitivity',
    'Wrinkles',
    'Eczema',
  ];

  bool get hasName => displayName.trim().isNotEmpty;

  String get firstName {
    final name = displayName.trim();
    if (name.isEmpty) return '';
    return name.split(RegExp(r'\s+')).first;
  }

  bool get isComplete =>
      hasName && skinType.isNotEmpty && concerns.isNotEmpty;

  /// Short line for the home header.
  String get summary {
    if (skinType.isEmpty && concerns.isEmpty) {
      return 'Add your skin profile to get more personal advice.';
    }
    final parts = <String>[
      if (skinType.isNotEmpty) '$skinType skin',
      if (concerns.isNotEmpty) concerns.join(', '),
    ];
    return parts.join(' - ');
  }

  /// Context block for the chat system prompt.
  String get promptContext {
    final lines = <String>[];
    if (hasName) lines.add('Name: ${displayName.trim()}');
    if (ageGroup.isNotEmpty) lines.add('Age group: $ageGroup');
    if (skinType.isNotEmpty) lines.add('Skin type: $skinType');
    if (concerns.isNotEmpty) lines.add('Main concerns: ${concerns.join(', ')}');
    if (allergies.trim().isNotEmpty) {
      lines.add('Allergies or sensitivities: ${allergies.trim()}');
    }
    return lines.join('\n');
  }

  UserProfile copyWith({
    String? displayName,
    String? ageGroup,
    String? skinType,
    List<String>? concerns,
    String? allergies,
    bool? reminderEnabled,
    int? reminderMinutes,
  }) {
    return UserProfile(
      displayName: displayName ?? this.displayName,
      ageGroup: ageGroup ?? this.ageGroup,
      skinType: skinType ?? this.skinType,
      concerns: concerns ?? this.concerns,
      allergies: allergies ?? this.allergies,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      reminderMinutes: reminderMinutes ?? this.reminderMinutes,
    );
  }

  String toJsonString() => jsonEncode({
        'displayName': displayName,
        'ageGroup': ageGroup,
        'skinType': skinType,
        'concerns': concerns,
        'allergies': allergies,
        'reminderEnabled': reminderEnabled,
        'reminderMinutes': reminderMinutes,
      });

  factory UserProfile.fromJsonString(String raw) {
    try {
      final value = jsonDecode(raw);
      if (value is Map<String, dynamic>) return UserProfile.fromJson(value);
    } catch (_) {
      // A broken value must not stop the app.
    }
    return const UserProfile();
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      displayName: (json['displayName'] ?? '').toString(),
      ageGroup: (json['ageGroup'] ?? '').toString(),
      skinType: (json['skinType'] ?? '').toString(),
      concerns: (json['concerns'] as List? ?? const [])
          .map((item) => item.toString())
          .toList(),
      allergies: (json['allergies'] ?? '').toString(),
      reminderEnabled: json['reminderEnabled'] == true,
      reminderMinutes: (json['reminderMinutes'] as num?)?.toInt() ?? 20 * 60,
    );
  }
}
