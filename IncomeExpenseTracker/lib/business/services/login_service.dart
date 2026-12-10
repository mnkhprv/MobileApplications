import '../../domain/domain.dart';

/// Use cases for the session: sign in, sign out, and "who is signed in"
/// (so an earlier session skips the login screen).
class LoginService {
  LoginService(this._auth);

  final AuthRepo _auth;

  /// Checks the input before asking Firebase, so a typo gets a clear message
  /// instead of a failed sign-in attempt.
  Future<User> execute({
    required String email,
    required String password,
  }) async {
    InputRules.email(email);
    InputRules.loginPassword(password);
    return _auth.login(email: email.trim(), password: password);
  }

  Future<void> logout() => _auth.logout();

  User? get currentUser => _auth.currentUser;
}
