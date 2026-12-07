import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

/// Durable local cache: SQLite on Android, browser local storage on Web.
class LocalListingStore {
  Database? _database;
  static const _webKey = 'reusa_cocha.approved_listings';

  Future<void> save(List<Map<String, dynamic>> listings) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_webKey, jsonEncode(listings));
      return;
    }
    final db = await _open();
    await db.transaction((txn) async {
      await txn.delete('listings');
      final batch = txn.batch();
      for (final listing in listings) {
        batch.insert('listings', {
          'id': listing['id'] as String? ?? '',
          'payload': jsonEncode(listing),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<Map<String, dynamic>>> read() async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getString(_webKey);
      if (value == null) return [];
      return (jsonDecode(value) as List).cast<Map<String, dynamic>>();
    }
    final rows = await (await _open()).query('listings');
    return rows
        .map(
          (row) => jsonDecode(row['payload'] as String) as Map<String, dynamic>,
        )
        .toList();
  }

  Future<Database> _open() async {
    if (_database != null) return _database!;
    final directory = await getDatabasesPath();
    _database = await openDatabase(
      p.join(directory, 'reusa_cocha.db'),
      version: 1,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE listings (id TEXT PRIMARY KEY, payload TEXT NOT NULL)',
        );
      },
    );
    return _database!;
  }
}
