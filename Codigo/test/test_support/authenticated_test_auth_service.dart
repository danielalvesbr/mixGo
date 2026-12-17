import 'package:mixgo/models/usuario.dart';
import 'package:mixgo/repositories/user_repository.dart';
import 'package:mixgo/services/auth_service.dart';

import 'memory_auth_session_store.dart';

class _AuthenticatedTestUserRepository extends UserRepository {
  static final user = Usuario(
    id: 713,
    nome: 'Test DJ',
    email: 'test@example.com',
  );

  @override
  Future<Usuario?> getUserById(int id) async => id == user.id ? user : null;
}

Future<AuthService> createAuthenticatedTestAuthService() async {
  final sessionStore = MemoryAuthSessionStore()..userId = 713;
  final auth = AuthService(
    users: _AuthenticatedTestUserRepository(),
    sessionStore: sessionStore,
  );
  await auth.restoreSession();
  return auth;
}
