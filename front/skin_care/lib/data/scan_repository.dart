import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/analyze_result.dart';
import '../models/chat_message.dart';
import '../models/scan_record.dart';
import 'app_database.dart';

class ScanStats {
  final int total;
  final double average;
  final double? last;
  final double? previous;
  final int uncertainCount;

  const ScanStats({
    required this.total,
    required this.average,
    required this.last,
    required this.previous,
    required this.uncertainCount,
  });

  static const empty = ScanStats(
    total: 0,
    average: 0,
    last: null,
    previous: null,
    uncertainCount: 0,
  );

  double? get delta =>
      (last == null || previous == null) ? null : last! - previous!;
}

class ScanRepository {
  ScanRepository._();

  static final ScanRepository instance = ScanRepository._();

  Future<Database> get _db => AppDatabase.instance.database;

  // ------------------------------------------------------------------
  // Images
  // ------------------------------------------------------------------
  Future<Directory> _imageDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'scan_images'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<String?> _writeImage(Uint8List? bytes, String name) async {
    if (bytes == null || bytes.isEmpty) return null;
    final dir = await _imageDir();
    final file = File(p.join(dir.path, name));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  Future<void> _deleteFile(String? path) async {
    if (path == null || path.isEmpty) return;
    final file = File(path);
    if (await file.exists()) {
      try {
        await file.delete();
      } catch (_) {
        // A missing file is fine.
      }
    }
  }

  // ------------------------------------------------------------------
  // Scans
  // ------------------------------------------------------------------
  Future<ScanRecord> saveScan({
    required AnalyzeResult result,
    Uint8List? originalBytes,
    String? originalFileName,
  }) async {
    final db = await _db;
    final record = ScanRecord(
      createdAt: DateTime.now(),
      severity: result.severity,
      tier: result.tier,
      isUncertain: result.isUncertain,
      conditions: result.conditions,
      detections: result.detections,
      recommendations: result.recommendations,
      disclaimer: result.disclaimer,
    );

    final id = await db.insert('scans', record.toMap());

    final originalPath = await _writeImage(
      originalBytes,
      'scan_${id}_original.jpg',
    );
    final annotationExt = result.annotatedMime.contains('jpeg') ||
            result.annotatedMime.contains('jpg')
        ? 'jpg'
        : 'webp';
    final annotatedPath = await _writeImage(
      result.annotatedImage,
      'scan_${id}_annotated.$annotationExt',
    );

    await db.update(
      'scans',
      {
        'original_image_path': originalPath,
        'annotated_image_path': annotatedPath,
      },
      where: 'id = ?',
      whereArgs: [id],
    );

    return record.copyWith(
      id: id,
      originalImagePath: originalPath,
      annotatedImagePath: annotatedPath,
    );
  }

  Future<List<ScanRecord>> listScans({
    String query = '',
    String? tier,
    bool uncertainOnly = false,
  }) async {
    final db = await _db;
    final where = <String>[];
    final args = <Object?>[];

    final trimmed = query.trim();
    if (trimmed.isNotEmpty) {
      where.add('(conditions LIKE ? OR recommendations_json LIKE ?)');
      args
        ..add('%$trimmed%')
        ..add('%$trimmed%');
    }
    if (tier != null && tier.isNotEmpty) {
      where.add('tier = ?');
      args.add(tier);
    }
    if (uncertainOnly) {
      where.add('is_uncertain = 1');
    }

    final rows = await db.query(
      'scans',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'created_at DESC',
    );
    return rows.map(ScanRecord.fromMap).toList();
  }

  Future<ScanRecord?> getScan(int id) async {
    final db = await _db;
    final rows = await db.query('scans', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return ScanRecord.fromMap(rows.first);
  }

  Future<void> deleteScan(int id) async {
    final db = await _db;
    final rows = await db.query(
      'scans',
      columns: ['original_image_path', 'annotated_image_path'],
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isNotEmpty) {
      await _deleteFile(rows.first['original_image_path'] as String?);
      await _deleteFile(rows.first['annotated_image_path'] as String?);
    }
    await db.delete('messages', where: 'scan_id = ?', whereArgs: [id]);
    await db.delete('scans', where: 'id = ?', whereArgs: [id]);
  }

  Future<ScanStats> stats() async {
    final scans = await listScans();
    if (scans.isEmpty) return ScanStats.empty;

    final total = scans.length;
    final sum = scans.fold<double>(0, (acc, scan) => acc + scan.severity);
    return ScanStats(
      total: total,
      average: sum / total,
      last: scans.first.severity,
      previous: total > 1 ? scans[1].severity : null,
      uncertainCount: scans.where((scan) => scan.isUncertain).length,
    );
  }

  // ------------------------------------------------------------------
  // Chat
  // ------------------------------------------------------------------
  Future<List<ChatMessage>> loadMessages({int? scanId}) async {
    final db = await _db;
    final rows = await db.query(
      'messages',
      where: scanId == null ? 'scan_id IS NULL' : 'scan_id = ?',
      whereArgs: scanId == null ? null : [scanId],
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(ChatMessage.fromMap).toList();
  }

  Future<ChatMessage> addMessage(ChatMessage message) async {
    final db = await _db;
    final id = await db.insert('messages', message.toMap());
    return message.copyWith(id: id);
  }

  Future<void> clearMessages({int? scanId}) async {
    final db = await _db;
    await db.delete(
      'messages',
      where: scanId == null ? 'scan_id IS NULL' : 'scan_id = ?',
      whereArgs: scanId == null ? null : [scanId],
    );
  }

  Future<void> clearAllMessages() async {
    final db = await _db;
    await db.delete('messages');
  }

  Future<void> clearAllScans() async {
    final db = await _db;
    final rows = await db.query(
      'scans',
      columns: ['original_image_path', 'annotated_image_path'],
    );
    for (final row in rows) {
      await _deleteFile(row['original_image_path'] as String?);
      await _deleteFile(row['annotated_image_path'] as String?);
    }
    await db.delete('messages');
    await db.delete('scans');
    final dir = await _imageDir();
    if (await dir.exists()) {
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    }
  }
}
