/// One daily skin check-in. The date key is local: yyyy-MM-dd.
class DailyLog {
  final String date;
  final String note;
  final int feeling; // 0 = not set, 1 = rough, 2 = okay, 3 = good
  final DateTime updatedAt;

  const DailyLog({
    required this.date,
    this.note = '',
    this.feeling = 0,
    required this.updatedAt,
  });

  bool get isEmpty => note.trim().isEmpty && feeling == 0;

  String get feelingLabel {
    switch (feeling) {
      case 1:
        return 'Rough';
      case 2:
        return 'Okay';
      case 3:
        return 'Good';
      default:
        return 'Not set';
    }
  }

  factory DailyLog.fromMap(Map<String, Object?> map) {
    return DailyLog(
      date: (map['date'] ?? '').toString(),
      note: (map['note'] ?? '').toString(),
      feeling: (map['feeling'] as int?) ?? 0,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['updated_at'] as int?) ?? 0,
      ),
    );
  }

  Map<String, Object?> toMap() => {
        'date': date,
        'note': note,
        'feeling': feeling,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };
}
