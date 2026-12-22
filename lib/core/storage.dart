import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Local SQLite storage for health metrics, workouts, saved watch faces, and app settings.
class WatchStorage {
  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    if (!kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    final dbPath = p.join(dir.path, 'wristforge.db');
    _db = await openDatabase(
      dbPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE daily_health (
            day TEXT PRIMARY KEY,
            steps INTEGER NOT NULL DEFAULT 0,
            step_goal INTEGER NOT NULL DEFAULT 10000,
            calories REAL NOT NULL DEFAULT 0,
            distance_m INTEGER NOT NULL DEFAULT 0,
            avg_hr INTEGER NOT NULL DEFAULT 0,
            min_hr INTEGER NOT NULL DEFAULT 0,
            max_hr INTEGER NOT NULL DEFAULT 0,
            spo2 INTEGER NOT NULL DEFAULT 0,
            stress INTEGER NOT NULL DEFAULT 0,
            sleep_min INTEGER NOT NULL DEFAULT 0,
            deep_min INTEGER NOT NULL DEFAULT 0,
            light_min INTEGER NOT NULL DEFAULT 0,
            rem_min INTEGER NOT NULL DEFAULT 0,
            awake_min INTEGER NOT NULL DEFAULT 0
          );
        ''');
        await db.execute('''
          CREATE TABLE workouts (
            id TEXT PRIMARY KEY,
            start_time TEXT NOT NULL,
            duration_s INTEGER NOT NULL,
            mode INTEGER NOT NULL,
            sport_name TEXT NOT NULL,
            category TEXT NOT NULL,
            steps INTEGER NOT NULL DEFAULT 0,
            distance_m INTEGER NOT NULL DEFAULT 0,
            calories REAL NOT NULL DEFAULT 0,
            avg_hr INTEGER NOT NULL DEFAULT 0,
            max_hr INTEGER NOT NULL DEFAULT 0,
            min_hr INTEGER NOT NULL DEFAULT 0,
            cadence_spm INTEGER NOT NULL DEFAULT 0,
            notes TEXT NOT NULL DEFAULT ''
          );
        ''');
        await db.execute('''
          CREATE TABLE saved_faces (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            device_id TEXT NOT NULL,
            spec_json TEXT NOT NULL,
            updated_at TEXT NOT NULL
          );
        ''');
        await db.execute('''
          CREATE TABLE kv_settings (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          );
        ''');
      },
    );
    return _db!;
  }

  // ---------------------------------------------------------------------------
  // KV Settings (last watch, theme mode, preferences)
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>?> getJsonSetting(String key) async {
    final db = await database;
    final rows = await db.query('kv_settings', where: 'key = ?', whereArgs: [key]);
    if (rows.isEmpty) return null;
    try {
      return jsonDecode(rows.first['value'] as String) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> setJsonSetting(String key, Map<String, dynamic> value) async {
    final db = await database;
    await db.insert(
      'kv_settings',
      {'key': key, 'value': jsonEncode(value)},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ---------------------------------------------------------------------------
  // Health Metrics
  // ---------------------------------------------------------------------------

  Future<void> upsertDailyHealth(Map<String, dynamic> row) async {
    final db = await database;
    await db.insert('daily_health', row, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, dynamic>>> getHealthRange({int limit = 60}) async {
    final db = await database;
    return db.query('daily_health', orderBy: 'day DESC', limit: limit);
  }

  Future<Map<String, dynamic>> getDayHealth(String day) async {
    final db = await database;
    final rows = await db.query('daily_health', where: 'day = ?', whereArgs: [day]);
    if (rows.isNotEmpty) return Map<String, dynamic>.from(rows.first);
    return {
      'day': day,
      'steps': 0,
      'step_goal': 10000,
      'calories': 0.0,
      'distance_m': 0,
      'avg_hr': 0,
      'min_hr': 0,
      'max_hr': 0,
      'spo2': 0,
      'stress': 0,
      'sleep_min': 0,
      'deep_min': 0,
      'light_min': 0,
      'rem_min': 0,
      'awake_min': 0,
    };
  }

  Future<void> ingestSync(Map<String, dynamic> syncData) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final cur = await getDayHealth(today);

    final rt = syncData['realtime'] as Map<String, dynamic>?;
    if (rt != null) {
      final steps = (rt['steps'] as num?)?.toInt() ?? 0;
      if (steps > (cur['steps'] as int)) cur['steps'] = steps;
      final cal = (rt['calories'] as num?)?.toDouble() ?? 0.0;
      if (cal > (cur['calories'] as num).toDouble()) cur['calories'] = cal;
      final dist = (rt['distance_m'] as num?)?.toInt() ?? 0;
      if (dist > (cur['distance_m'] as int)) cur['distance_m'] = dist;
    }

    final hrs = (syncData['heart_rate'] as List<dynamic>?) ?? const [];
    if (hrs.isNotEmpty) {
      final bpms = hrs.map((e) => ((e as Map)['bpm'] as num).toInt()).toList();
      cur['avg_hr'] = (bpms.reduce((a, b) => a + b) / bpms.length).round();
      cur['min_hr'] = bpms.reduce((a, b) => a < b ? a : b);
      cur['max_hr'] = bpms.reduce((a, b) => a > b ? a : b);
    }

    final spo2s = (syncData['spo2'] as List<dynamic>?) ?? const [];
    if (spo2s.isNotEmpty) {
      cur['spo2'] = ((spo2s.last as Map)['spo2'] as num).toInt();
    }

    final stresses = (syncData['stress'] as List<dynamic>?) ?? const [];
    if (stresses.isNotEmpty) {
      cur['stress'] = ((stresses.last as Map)['stress'] as num).toInt();
    }

    final sleeps = (syncData['sleep'] as List<dynamic>?) ?? const [];
    if (sleeps.isNotEmpty) {
      int deep = 0, light = 0, rem = 0, awake = 0;
      for (final s in sleeps) {
        final st = (s as Map)['stage']?.toString() ?? 'light';
        if (st == 'deep') {
          deep += 15;
        } else if (st == 'rem') {
          rem += 15;
        } else if (st == 'awake') {
          awake += 10;
        } else {
          light += 15;
        }
      }
      cur['deep_min'] = deep;
      cur['light_min'] = light;
      cur['rem_min'] = rem;
      cur['awake_min'] = awake;
      cur['sleep_min'] = deep + light + rem;
    }

    await upsertDailyHealth(cur);

    final workouts = (syncData['workouts'] as List<dynamic>?) ?? const [];
    for (final w in workouts) {
      final wm = w as Map<String, dynamic>;
      final start = wm['start_time']?.toString() ?? DateTime.now().toIso8601String();
      await insertWorkout({
        'id': 'wk_${start.hashCode.abs()}',
        'start_time': start,
        'duration_s': (wm['duration_s'] as num?)?.toInt() ?? 0,
        'mode': (wm['mode'] as num?)?.toInt() ?? 0x08,
        'sport_name': wm['sport_name']?.toString() ?? 'Workout',
        'category': wm['category']?.toString() ?? 'Fitness',
        'steps': (wm['steps'] as num?)?.toInt() ?? 0,
        'distance_m': (wm['distance_m'] as num?)?.toInt() ?? 0,
        'calories': (wm['calories'] as num?)?.toDouble() ?? 0.0,
        'avg_hr': (wm['avg_hr'] as num?)?.toInt() ?? 0,
        'max_hr': (wm['max_hr'] as num?)?.toInt() ?? 0,
        'min_hr': (wm['min_hr'] as num?)?.toInt() ?? 0,
        'cadence_spm': (wm['cadence_spm'] as num?)?.toInt() ?? 0,
        'notes': '',
      });
    }
  }

  // ---------------------------------------------------------------------------
  // Workouts
  // ---------------------------------------------------------------------------

  Future<void> insertWorkout(Map<String, dynamic> w) async {
    final db = await database;
    await db.insert('workouts', w, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, dynamic>>> listWorkouts({int limit = 100}) async {
    final db = await database;
    return db.query('workouts', orderBy: 'start_time DESC', limit: limit);
  }

  Future<void> deleteWorkout(String id) async {
    final db = await database;
    await db.delete('workouts', where: 'id = ?', whereArgs: [id]);
  }

  // ---------------------------------------------------------------------------
  // Saved Watch Faces
  // ---------------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> listSavedFaces() async {
    final db = await database;
    final rows = await db.query('saved_faces', orderBy: 'updated_at DESC');
    return rows
        .map((r) => {
              'id': r['id'],
              'name': r['name'],
              'device_id': r['device_id'],
              'updated_at': r['updated_at'],
              'spec': jsonDecode(r['spec_json'] as String) as Map<String, dynamic>,
            })
        .toList();
  }

  Future<void> saveFace({
    required String id,
    required String name,
    required String deviceId,
    required Map<String, dynamic> spec,
  }) async {
    final db = await database;
    await db.insert(
      'saved_faces',
      {
        'id': id,
        'name': name,
        'device_id': deviceId,
        'spec_json': jsonEncode(spec),
        'updated_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteSavedFace(String id) async {
    final db = await database;
    await db.delete('saved_faces', where: 'id = ?', whereArgs: [id]);
  }

  // ---------------------------------------------------------------------------
  // Exports (CSV / JSON / GPX / TCX)
  // ---------------------------------------------------------------------------

  static String exportHealthCsv(List<Map<String, dynamic>> rows) {
    final sb = StringBuffer('day,steps,step_goal,calories,distance_m,avg_hr,spo2,stress,sleep_min,deep_min,light_min,rem_min\n');
    for (final r in rows) {
      sb.writeln(
        '${r['day']},${r['steps']},${r['step_goal']},${r['calories']},${r['distance_m']},${r['avg_hr']},${r['spo2']},${r['stress']},${r['sleep_min']},${r['deep_min']},${r['light_min']},${r['rem_min']}',
      );
    }
    return sb.toString();
  }

  static String exportWorkoutCsv(Map<String, dynamic> w) {
    return 'id,start_time,sport_name,duration_s,distance_m,calories,steps,avg_hr,max_hr\n'
        '${w['id']},${w['start_time']},"${w['sport_name']}",${w['duration_s']},${w['distance_m']},${w['calories']},${w['steps']},${w['avg_hr']},${w['max_hr']}\n';
  }

  static String exportWorkoutGpx(Map<String, dynamic> w) {
    final name = w['sport_name'] ?? 'Workout';
    final time = w['start_time'] ?? DateTime.now().toIso8601String();
    return '''<?xml version="1.0" encoding="UTF-8"?>
<gpx version="1.1" creator="QWatch (Unofficial QCY Companion)">
  <metadata><name>$name</name><time>$time</time></metadata>
  <trk><name>$name</name><trkseg></trkseg></trk>
</gpx>
''';
  }

  static String exportWorkoutTcx(Map<String, dynamic> w) {
    final sport = w['sport_name'] ?? 'Other';
    final time = w['start_time'] ?? DateTime.now().toIso8601String();
    return '''<?xml version="1.0" encoding="UTF-8"?>
<TrainingCenterDatabase xmlns="http://www.garmin.com/xmlschemas/TrainingCenterDatabase/v2">
  <Activities>
    <Activity Sport="$sport">
      <Id>$time</Id>
      <Lap StartTime="$time">
        <TotalTimeSeconds>${w['duration_s'] ?? 0}</TotalTimeSeconds>
        <DistanceMeters>${w['distance_m'] ?? 0}</DistanceMeters>
        <Calories>${((w['calories'] as num?) ?? 0).round()}</Calories>
      </Lap>
    </Activity>
  </Activities>
</TrainingCenterDatabase>
''';
  }
}
