import 'dart:convert';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class OfflineOperation {
  const OfflineOperation({
    required this.operationId,
    required this.payload,
    required this.attempts,
  });
  final String operationId;
  final Map<String, dynamic> payload;
  final int attempts;
}

/// Durable, account-partitioned queue. Access tokens are never written here.
class OfflineOperationStore {
  Database? _database;

  Future<Database> _db() async {
    final existing = _database;
    if (existing != null) return existing;
    final directory = await getDatabasesPath();
    final db = await openDatabase(
      p.join(directory, 'meditrack_offline.db'),
      version: 1,
      onCreate: (database, version) async {
        await database.execute('''
          CREATE TABLE offline_operations (
            operation_id TEXT PRIMARY KEY,
            account_id TEXT NOT NULL,
            operation_type TEXT NOT NULL,
            payload TEXT NOT NULL,
            status TEXT NOT NULL CHECK(status IN ('pending','syncing','rejected')),
            attempts INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL,
            last_error TEXT
          )
        ''');
        await database.execute(
          'CREATE INDEX ix_offline_operations_account_status ON offline_operations(account_id, status, created_at)',
        );
      },
    );
    _database = db;
    return db;
  }

  Future<void> enqueueDoseStatus({
    required String accountId,
    required String scheduleId,
    required String status,
  }) async {
    if (status != 'taken' && status != 'skipped') {
      throw ArgumentError.value(
        status,
        'status',
        'Only taken/skipped can be queued offline',
      );
    }
    final payload = <String, dynamic>{
      'type': 'dose_status',
      'schedule_id': scheduleId,
      'status': status,
    };
    final db = await _db();
    final existing = await db.query(
      'offline_operations',
      columns: ['operation_id'],
      where: 'account_id = ? AND operation_type = ? AND payload = ? AND status = ?',
      whereArgs: [accountId, 'dose_status', jsonEncode(payload), 'pending'],
      limit: 1,
    );
    if (existing.isNotEmpty) return; // repeated taps do not enqueue duplicates
    final id = _uuidV4();
    await db.insert('offline_operations', {
      'operation_id': id,
      'account_id': accountId,
      'operation_type': 'dose_status',
      'payload': jsonEncode(payload),
      'status': 'pending',
      'attempts': 0,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<List<OfflineOperation>> pending(String accountId) async {
    final db = await _db();
    final rows = await db.query(
      'offline_operations',
      where: 'account_id = ? AND status = ?',
      whereArgs: [accountId, 'pending'],
      orderBy: 'created_at ASC',
    );
    return [
      for (final row in rows)
        OfflineOperation(
          operationId: row['operation_id'] as String,
          payload: Map<String, dynamic>.from(
            jsonDecode(row['payload'] as String) as Map,
          ),
          attempts: row['attempts'] as int,
        ),
    ];
  }

  Future<int> count(String accountId) async {
    final db = await _db();
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM offline_operations WHERE account_id = ? AND status = ?',
      [accountId, 'pending'],
    );
    return Sqflite.firstIntValue(rows) ?? 0;
  }

  Future<void> markSynced(String operationId) async {
    final db = await _db();
    await db.delete(
      'offline_operations',
      where: 'operation_id = ?',
      whereArgs: [operationId],
    );
  }

  Future<void> markRetry(String operationId, String reason) async {
    final db = await _db();
    await db.update(
      'offline_operations',
      {'status': 'pending', 'attempts': 1, 'last_error': reason},
      where: 'operation_id = ?',
      whereArgs: [operationId],
    );
  }

  Future<void> markRejected(String operationId, String reason) async {
    final db = await _db();
    await db.update(
      'offline_operations',
      {'status': 'rejected', 'last_error': reason},
      where: 'operation_id = ?',
      whereArgs: [operationId],
    );
  }

  Future<int> rejectedCount(String accountId) async {
    final db = await _db();
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM offline_operations WHERE account_id = ? AND status = ?',
      [accountId, 'rejected'],
    );
    return Sqflite.firstIntValue(rows) ?? 0;
  }

  Future<void> retryRejected(String accountId) async {
    final db = await _db();
    await db.update(
      'offline_operations',
      {'status': 'pending', 'last_error': null},
      where: 'account_id = ? AND status = ?',
      whereArgs: [accountId, 'rejected'],
    );
  }

  static String _uuidV4() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
