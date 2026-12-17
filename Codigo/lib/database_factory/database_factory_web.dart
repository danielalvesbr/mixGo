import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart' as ffi_web;

Future<DatabaseFactory> createDatabaseFactory() async =>
    ffi_web.databaseFactoryFfiWeb;
