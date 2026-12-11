import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();
  static const String fileName = 'derma_scan.db';

  Database? _database;

  Future<Database> get database async {
    final existing = _database;
    if (existing != null) return existing;
    final opened = await _open();
    _database = opened;
    return opened;
  }

  Future<Database> _open() async {
    final dir = await getApplicationDocumentsDirectory();
    final dbPath = p.join(dir.path, fileName);
    final db = await openDatabase(
      dbPath,
      version: 1,
      onCreate: (database, version) async {
        await database.execute('''
          CREATE TABLE scans (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            created_at INTEGER NOT NULL,
            severity REAL NOT NULL,
            tier TEXT NOT NULL,
            is_uncertain INTEGER NOT NULL DEFAULT 0,
            conditions TEXT NOT NULL,
            detections_json TEXT NOT NULL,
            recommendations_json TEXT NOT NULL,
            disclaimer TEXT NOT NULL,
            original_image_path TEXT,
            annotated_image_path TEXT
          )
        ''');
        await database.execute('''
          CREATE TABLE messages (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            scan_id INTEGER,
            role TEXT NOT NULL,
            content TEXT NOT NULL,
            created_at INTEGER NOT NULL
          )
        ''');
        await database.execute(
          'CREATE INDEX idx_scans_created ON scans (created_at DESC)',
        );
        await database.execute(
          'CREATE INDEX idx_messages_scan ON messages (scan_id, created_at)',
        );
      },
    );
    await _dropLegacyPreferences();
    return db;
  }

  /// Old versions stored scan history and chat as base64 blobs inside
  /// SharedPreferences. They are not used anymore, so remove them.
  Future<void> _dropLegacyPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    const legacyKeys = [
      'scan_history',
      'chat_history',
      'messages',
      'last_scan_ts',
      'scan_count',
      'avg_severity',
      'auth_token',
      'ollamaBaseUrl',
    ];
    for (final key in legacyKeys) {
      await prefs.remove(key);
    }
  }
}
