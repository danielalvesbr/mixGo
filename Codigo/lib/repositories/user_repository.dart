import 'dart:convert';
import 'dart:isolate';

import 'package:bcrypt/bcrypt.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../models/usuario.dart';
import '../sql_helper.dart';

class UserValidationException implements Exception {
  const UserValidationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DuplicateUserEmailException implements Exception {
  const DuplicateUserEmailException();
}

class InvalidUserPasswordException implements Exception {
  const InvalidUserPasswordException();
}

class UserNotFoundException implements Exception {
  const UserNotFoundException();
}

abstract interface class PasswordHasher {
  Future<String> hash(String password);

  Future<bool> verify(String password, String hash);
}

class BcryptPasswordHasher implements PasswordHasher {
  static const workFactor = 12;

  @override
  Future<String> hash(String password) {
    final input = _PasswordHashInput(password, workFactor);
    if (kIsWeb) return Future.sync(() => _hashBcrypt(input));
    return Isolate.run(() => _hashBcrypt(input));
  }

  @override
  Future<bool> verify(String password, String hash) {
    final input = _PasswordVerifyInput(password, hash);
    if (kIsWeb) return Future.sync(() => _verifyBcrypt(input));
    return Isolate.run(() => _verifyBcrypt(input));
  }
}

String _hashBcrypt(_PasswordHashInput input) =>
    BCrypt.hashpw(input.password, BCrypt.gensalt(logRounds: input.workFactor));

bool _verifyBcrypt(_PasswordVerifyInput input) =>
    BCrypt.checkpw(input.password, input.hash);

class _PasswordHashInput {
  const _PasswordHashInput(this.password, this.workFactor);

  final String password;
  final int workFactor;
}

class _PasswordVerifyInput {
  const _PasswordVerifyInput(this.password, this.hash);

  final String password;
  final String hash;
}

class UserRepository {
  UserRepository({
    Future<Database> Function()? databaseProvider,
    PasswordHasher? passwordHasher,
  }) : _databaseProvider = databaseProvider ?? (() => SQLHelper.database),
       _passwordHasher = passwordHasher ?? BcryptPasswordHasher();

  final Future<Database> Function() _databaseProvider;
  final PasswordHasher _passwordHasher;

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static const _userColumns = ['id', 'nome', 'email'];

  static String normalizeEmail(String email) => email.trim().toLowerCase();

  Future<int> createUser({
    required String name,
    required String email,
    required String password,
  }) async {
    final normalizedName = _validateName(name);
    final normalizedEmail = _validateEmail(email);
    _validatePassword(password);
    if (await getUserByEmail(normalizedEmail) != null) {
      throw const DuplicateUserEmailException();
    }
    final passwordHash = await _passwordHasher.hash(password);
    final database = await _databaseProvider();

    try {
      return await database.insert(SQLHelper.usersTable, {
        'nome': normalizedName,
        'email': normalizedEmail,
        'senha': passwordHash,
      });
    } on DatabaseException catch (error) {
      if (error.isUniqueConstraintError()) {
        throw const DuplicateUserEmailException();
      }
      rethrow;
    }
  }

  Future<List<Usuario>> listUsers() async {
    final database = await _databaseProvider();
    final rows = await database.query(
      SQLHelper.usersTable,
      columns: _userColumns,
      orderBy: 'id',
    );
    return List.unmodifiable(rows.map(Usuario.fromMap));
  }

  Future<Usuario?> getUserById(int id) async {
    final database = await _databaseProvider();
    final rows = await database.query(
      SQLHelper.usersTable,
      columns: _userColumns,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : Usuario.fromMap(rows.first);
  }

  Future<Usuario?> getUserByEmail(String email) async {
    final normalizedEmail = normalizeEmail(email);
    final database = await _databaseProvider();
    final rows = await database.query(
      SQLHelper.usersTable,
      columns: _userColumns,
      where: 'email = ? COLLATE NOCASE',
      whereArgs: [normalizedEmail],
      limit: 1,
    );
    return rows.isEmpty ? null : Usuario.fromMap(rows.first);
  }

  Future<bool> authenticate({
    required String email,
    required String password,
  }) async => await authenticateUser(email: email, password: password) != null;

  Future<Usuario?> authenticateUser({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = normalizeEmail(email);
    if (!_emailPattern.hasMatch(normalizedEmail) ||
        password.isEmpty ||
        utf8.encode(password).length > 72) {
      return null;
    }

    final database = await _databaseProvider();
    final rows = await database.query(
      SQLHelper.usersTable,
      columns: ['id', 'nome', 'email', 'senha'],
      where: 'email = ? COLLATE NOCASE',
      whereArgs: [normalizedEmail],
      limit: 1,
    );
    if (rows.isEmpty) return null;

    final row = rows.single;
    if (!await _passwordHasher.verify(password, row['senha']! as String)) {
      return null;
    }

    return Usuario.fromMap(row);
  }

  Future<bool> updateUser(
    int id, {
    String? name,
    String? email,
    String? password,
  }) async {
    if (name == null && email == null && password == null) {
      throw const UserValidationException(
        'Informe pelo menos um campo para atualizar.',
      );
    }

    final currentUser = await getUserById(id);
    if (currentUser == null) return false;

    final values = <String, Object?>{};
    if (name != null) values['nome'] = _validateName(name);
    if (email != null) values['email'] = _validateEmail(email);
    if (password != null) {
      _validatePassword(password);
      values['senha'] = await _passwordHasher.hash(password);
    }

    final database = await _databaseProvider();
    try {
      return await database.update(
            SQLHelper.usersTable,
            values,
            where: 'id = ?',
            whereArgs: [id],
          ) >
          0;
    } on DatabaseException catch (error) {
      if (error.isUniqueConstraintError()) {
        throw const DuplicateUserEmailException();
      }
      rethrow;
    }
  }

  Future<Usuario> updateAccount({
    required int id,
    required String currentPassword,
    String? name,
    String? email,
  }) async {
    final normalizedName = name == null ? null : _validateName(name);
    final normalizedEmail = email == null ? null : _validateEmail(email);
    final database = await _databaseProvider();

    return database.transaction((transaction) async {
      final rows = await transaction.query(
        SQLHelper.usersTable,
        columns: ['id', 'nome', 'email', 'senha'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw const UserNotFoundException();

      final current = rows.single;
      if (!await _passwordHasher.verify(
        currentPassword,
        current['senha']! as String,
      )) {
        throw const InvalidUserPasswordException();
      }

      final values = <String, Object?>{};
      if (normalizedName != null && normalizedName != current['nome']) {
        values['nome'] = normalizedName;
      }
      if (normalizedEmail != null && normalizedEmail != current['email']) {
        values['email'] = normalizedEmail;
      }
      if (values.isNotEmpty) {
        try {
          await transaction.update(
            SQLHelper.usersTable,
            values,
            where: 'id = ?',
            whereArgs: [id],
          );
        } on DatabaseException catch (error) {
          if (error.isUniqueConstraintError()) {
            throw const DuplicateUserEmailException();
          }
          rethrow;
        }
      }

      return Usuario(
        id: id,
        nome: values['nome'] as String? ?? current['nome']! as String,
        email: values['email'] as String? ?? current['email']! as String,
      );
    });
  }

  Future<void> changePassword({
    required int id,
    required String currentPassword,
    required String newPassword,
  }) async {
    _validatePassword(newPassword);
    final database = await _databaseProvider();

    await database.transaction((transaction) async {
      final rows = await transaction.query(
        SQLHelper.usersTable,
        columns: ['senha'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw const UserNotFoundException();

      final currentHash = rows.single['senha']! as String;
      if (!await _passwordHasher.verify(currentPassword, currentHash)) {
        throw const InvalidUserPasswordException();
      }
      if (newPassword == currentPassword) {
        throw const UserValidationException(
          'A nova senha deve ser diferente da senha atual.',
        );
      }

      final newHash = await _passwordHasher.hash(newPassword);
      await transaction.update(
        SQLHelper.usersTable,
        {'senha': newHash},
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  Future<void> deleteUserWithPassword({
    required int id,
    required String currentPassword,
  }) async {
    final database = await _databaseProvider();

    await database.transaction((transaction) async {
      final rows = await transaction.query(
        SQLHelper.usersTable,
        columns: ['senha'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw const UserNotFoundException();
      if (!await _passwordHasher.verify(
        currentPassword,
        rows.single['senha']! as String,
      )) {
        throw const InvalidUserPasswordException();
      }

      final deleted = await transaction.delete(
        SQLHelper.usersTable,
        where: 'id = ?',
        whereArgs: [id],
      );
      if (deleted != 1) throw const UserNotFoundException();
    });
  }

  Future<bool> deleteUser(int id) async {
    final database = await _databaseProvider();
    return await database.delete(
          SQLHelper.usersTable,
          where: 'id = ?',
          whereArgs: [id],
        ) >
        0;
  }

  String _validateName(String name) {
    final value = name.trim();
    if (value.isEmpty) {
      throw const UserValidationException('O nome é obrigatório.');
    }
    return value;
  }

  String _validateEmail(String email) {
    final value = normalizeEmail(email);
    if (!_emailPattern.hasMatch(value)) {
      throw const UserValidationException('Informe um email válido.');
    }
    return value;
  }

  void _validatePassword(String password) {
    if (password.isEmpty) {
      throw const UserValidationException('A senha é obrigatória.');
    }
    if (utf8.encode(password).length > 72) {
      throw const UserValidationException(
        'A senha deve ter no máximo 72 bytes.',
      );
    }
  }
}
