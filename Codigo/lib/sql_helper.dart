import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'database_factory/database_factory.dart' as platform;

class SQLHelper {
  SQLHelper._();

  static const databaseName = 'mixgo.db';
  static const databaseVersion = 5;
  static const usersTable = 'usuarios';
  static const importedSongsTable = 'musicas_importadas';

  static Database? _database;
  static Future<Database>? _openingDatabase;
  static Future<DatabaseFactory>? _platformFactory;
  static DatabaseFactory? _factoryOverride;
  static String? _pathOverride;
  static String? _resolvedDatabaseDirectory;

  static Future<void> initialize() async =>
      _platformFactory ??= platform.createDatabaseFactory();

  static Future<String> databaseDirectory() async {
    final pathOverride = _pathOverride;
    if (pathOverride != null) return dirname(pathOverride);
    final resolved = _resolvedDatabaseDirectory;
    if (resolved != null) return resolved;
    final factory =
        _factoryOverride ??
        await (_platformFactory ??= platform.createDatabaseFactory());
    return _resolvedDatabaseDirectory = await factory.getDatabasesPath();
  }

  static Future<Database> get database {
    final openDatabase = _database;
    if (openDatabase != null) return Future.value(openDatabase);
    return _openingDatabase ??= _openDatabase();
  }

  static Future<Database> _openDatabase() async {
    try {
      final factory =
          _factoryOverride ??
          await (_platformFactory ??= platform.createDatabaseFactory());
      final path =
          _pathOverride ?? join(await factory.getDatabasesPath(), databaseName);
      _resolvedDatabaseDirectory = dirname(path);
      final openedDatabase = await factory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: databaseVersion,
          onCreate: _createSchema,
          onUpgrade: _upgradeSchema,
        ),
      );
      _database = openedDatabase;
      return openedDatabase;
    } catch (_) {
      _openingDatabase = null;
      rethrow;
    }
  }

  static Future<void> _createSchema(Database database, int version) =>
      _createAllTables(database);

  static Future<void> _upgradeSchema(
    Database database,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await database.execute('''
        CREATE INDEX IF NOT EXISTS usuarios_email_nocase_idx
        ON $usersTable (email COLLATE NOCASE)
      ''');
    }
    if (oldVersion < 3) {
      await _createImportedSongsTable(database);
    }
    if (oldVersion >= 3 && oldVersion < 4) {
      await _upgradeImportedSongsTable(database);
    }
    if (oldVersion >= 3 && oldVersion < 5) {
      await database.execute(
        'ALTER TABLE $importedSongsTable ADD COLUMN audio_path TEXT',
      );
    }
  }

  static Future<void> _createAllTables(Database database) async {
    await _createUsersTable(database);
    await _createImportedSongsTable(database);
  }

  static Future<void> _createUsersTable(Database database) async {
    await database.execute('''
      CREATE TABLE $usersTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nome TEXT NOT NULL,
        email TEXT NOT NULL COLLATE NOCASE UNIQUE,
        senha TEXT NOT NULL
      )
    ''');
  }

  static Future<void> _createImportedSongsTable(Database database) async {
    await database.execute('''
        CREATE TABLE IF NOT EXISTS $importedSongsTable (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          artist TEXT NOT NULL,
          duration TEXT NOT NULL,
          bpm INTEGER NOT NULL,
          genre TEXT NOT NULL,
          song_key TEXT NOT NULL,
          energy INTEGER NOT NULL,
          file_name TEXT NOT NULL,
          audio_bytes BLOB NOT NULL,
          source_song_id INTEGER UNIQUE,
          file_hash TEXT,
          album TEXT,
          duration_seconds INTEGER,
          track_number INTEGER,
          year INTEGER,
          metadata_sources TEXT NOT NULL DEFAULT '{}',
          analysis_status TEXT NOT NULL DEFAULT 'pending',
          bpm_confidence REAL,
          cover_image BLOB,
          audio_path TEXT
        )
      ''');
    await _createAudioHashIndex(database);
  }

  static Future<void> _upgradeImportedSongsTable(Database database) async {
    await database.execute(
      'ALTER TABLE $importedSongsTable ADD COLUMN file_hash TEXT',
    );
    await database.execute(
      'ALTER TABLE $importedSongsTable ADD COLUMN album TEXT',
    );
    await database.execute(
      'ALTER TABLE $importedSongsTable ADD COLUMN duration_seconds INTEGER',
    );
    await database.execute(
      'ALTER TABLE $importedSongsTable ADD COLUMN track_number INTEGER',
    );
    await database.execute(
      'ALTER TABLE $importedSongsTable ADD COLUMN year INTEGER',
    );
    await database.execute(
      "ALTER TABLE $importedSongsTable ADD COLUMN metadata_sources TEXT NOT NULL DEFAULT '{}'",
    );
    await database.execute(
      "ALTER TABLE $importedSongsTable ADD COLUMN analysis_status TEXT NOT NULL DEFAULT 'pending'",
    );
    await database.execute(
      'ALTER TABLE $importedSongsTable ADD COLUMN bpm_confidence REAL',
    );
    await database.execute(
      'ALTER TABLE $importedSongsTable ADD COLUMN cover_image BLOB',
    );
    await _createAudioHashIndex(database);
  }

  static Future<void> _createAudioHashIndex(Database database) =>
      database.execute('''
        CREATE UNIQUE INDEX IF NOT EXISTS imported_audio_hash_idx
        ON $importedSongsTable (file_hash)
        WHERE file_hash IS NOT NULL
      ''');

  static Future<void> close() async {
    final openingDatabase = _openingDatabase;
    if (openingDatabase != null) await openingDatabase;
    final openDatabase = _database;
    _database = null;
    _openingDatabase = null;
    if (openDatabase != null) await openDatabase.close();
  }

  static Future<void> configureForTesting({
    required DatabaseFactory factory,
    required String path,
  }) async {
    await close();
    _factoryOverride = factory;
    _pathOverride = path;
  }

  static Future<void> resetForTesting() async {
    await close();
    _factoryOverride = null;
    _pathOverride = null;
    _platformFactory = null;
    _resolvedDatabaseDirectory = null;
  }
}
