import '../../domain/domain.dart';

/// Form field validators for the auth screens.
/// Each returns an error message, or null when the value is valid.
///
/// They run the same [InputRules] the services enforce, so the message
/// under a field is exactly what the service would answer.
class Validators {
  static String? required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Заавал бөглөнө үү' : null;

  static String? fullName(String? v) => _check(v, InputRules.fullName);

  static String? email(String? v) => _check(v, InputRules.email);

  /// Register: 6–64 characters with a letter and a digit.
  static String? newPassword(String? v) => _check(v, InputRules.newPassword);

  /// Login: only that a password was typed.
  static String? loginPassword(String? v) =>
      _check(v, InputRules.loginPassword);

  static String? Function(String?) matches(String Function() other) =>
      (v) {
        if (v == null || v.isEmpty) return 'Нууц үгээ давтан оруулна уу';
        return v != other() ? 'Нууц үг таарахгүй байна' : null;
      };

  static String? _check(String? v, void Function(String) rule) {
    final empty = required(v);
    if (empty != null) return empty;
    try {
      rule(v!);
      return null;
    } on DomainException catch (e) {
      return e.message;
    }
  }
}
