import 'dart:io';

import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:mixgo/sql_helper.dart';

class SqliteTestDatabase {
  Directory? _directory;

  static void initialize() => sqfliteFfiInit();

  Future<void> setUp() async {
    final directory = await Directory.systemTemp.createTemp('mixgo-widget-');
    _directory = directory;
    await SQLHelper.configureForTesting(
      factory: databaseFactoryFfi,
      path: path.join(directory.path, 'test.db'),
    );
  }

  Future<void> tearDown() async {
    await SQLHelper.resetForTesting();
    final directory = _directory;
    _directory = null;
    if (directory != null) await directory.delete(recursive: true);
  }
}
