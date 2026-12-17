import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

Future<DatabaseFactory> createDatabaseFactory() async {
  if (defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux) {
    ffi.sqfliteFfiInit();
    return ffi.databaseFactoryFfi;
  }
  return databaseFactorySqflitePlugin;
}
