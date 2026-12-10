import '../../domain/domain.dart';

/// Use case: create a new account.
/// Rules ([InputRules]): a real name, a valid e-mail, and a password of
/// 6–64 characters with a letter and a digit.
/// "One account per e-mail" is enforced by the [AuthRepo] (Firebase Auth).
class RegisterService {
  RegisterService(this._auth);

  final AuthRepo _auth;

  Future<void> execute({
    required String fullName,
    required String email,
    required String password,
  }) async {
    InputRules.fullName(fullName);
    InputRules.email(email);
    InputRules.newPassword(password);
    await _auth.register(
      fullName: fullName.trim(),
      email: email.trim(),
      password: password,
    );
  }
}
