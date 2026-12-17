import 'package:mixgo/services/auth_service.dart';

class MemoryAuthSessionStore implements AuthSessionStore {
  int? userId;

  @override
  Future<int?> readUserId() async => userId;

  @override
  Future<void> writeUserId(int userId) async {
    this.userId = userId;
  }

  @override
  Future<void> clear() async {
    userId = null;
  }
}
