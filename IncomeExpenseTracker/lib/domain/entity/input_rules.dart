import 'domain_exception.dart';

/// Rules for what a user may type, shared by the whole app.
///
/// The business services call these and throw a [DomainException] with a
/// message the user can read. The forms (`presentation/core/validators.dart`)
/// reuse the same functions, so a field shows exactly the message the
/// service would give — one source of truth for every rule.
class InputRules {
  InputRules._();

  // Names
  static const nameMinLength = 2;
  static const nameMaxLength = 50;

  // Passwords (Firebase itself needs at least 6 characters)
  static const passwordMinLength = 6;
  static const passwordMaxLength = 64;

  // Bill / transaction titles
  static const titleMaxLength = 40;

  // Money, in dollars
  static const maxAmount = 1000000.0; // one bill or transaction
  static const maxTopUp = 10000.0; // one top-up

  // A bill may be due at most this many years ahead.
  static const maxYearsAhead = 5;

  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$');
  // Letters of any alphabet (Latin, Cyrillic…), spaces, dots, hyphens and
  // apostrophes, starting with a letter: "Н.Даваа", "Mary-Ann O'Neil".
  static final _name = RegExp(r"^\p{L}[\p{L} .'\-]*$", unicode: true);
  static final _letter = RegExp(r'\p{L}', unicode: true);
  static final _digit = RegExp(r'\d');

  /// Full name on the account.
  static void fullName(String value) {
    final name = value.trim();
    if (name.isEmpty) throw const DomainException('Нэрээ оруулна уу');
    if (name.length < nameMinLength) {
      throw const DomainException('Нэр хамгийн багадаа 2 тэмдэгт');
    }
    if (name.length > nameMaxLength) {
      throw const DomainException('Нэр 50 тэмдэгтээс хэтрэхгүй');
    }
    if (!_name.hasMatch(name)) {
      throw const DomainException('Нэрэнд зөвхөн үсэг, зай, цэг, зураас орно');
    }
  }

  static void email(String value) {
    final email = value.trim();
    if (email.isEmpty) throw const DomainException('Имэйлээ оруулна уу');
    if (email.length > 100 || !_email.hasMatch(email)) {
      throw const DomainException('Имэйл хаяг буруу байна');
    }
  }

  /// A password for a new account: long enough, with a letter and a digit.
  static void newPassword(String value) {
    if (value.length < passwordMinLength) {
      throw const DomainException('Нууц үг хамгийн багадаа 6 тэмдэгт');
    }
    if (value.length > passwordMaxLength) {
      throw const DomainException('Нууц үг 64 тэмдэгтээс хэтрэхгүй');
    }
    if (value.trim() != value) {
      throw const DomainException('Нууц үг зайгаар эхлэх, төгсөх ёсгүй');
    }
    if (!_letter.hasMatch(value) || !_digit.hasMatch(value)) {
      throw const DomainException('Нууц үгэнд үсэг болон тоо орсон байх ёстой');
    }
  }

  /// A password typed to log in: only that it is there.
  static void loginPassword(String value) {
    if (value.isEmpty) throw const DomainException('Нууц үгээ оруулна уу');
  }

  /// The name of a bill or transaction.
  static void title(String value) {
    final title = value.trim();
    if (title.isEmpty) {
      throw const DomainException('Гүйлгээний нэр оруулна уу');
    }
    if (title.length > titleMaxLength) {
      throw const DomainException('Гүйлгээний нэр 40 тэмдэгтээс хэтрэхгүй');
    }
  }

  /// A price or transaction amount: positive, whole cents, not too large.
  static void amount(double value) => _money(
    value,
    max: maxAmount,
    tooSmall: 'Дүн 0-ээс их байх ёстой',
    tooLarge: 'Дүн \$1,000,000-оос хэтрэхгүй байх ёстой',
  );

  /// One top-up from a card.
  static void topUp(double value) => _money(
    value,
    max: maxTopUp,
    tooSmall: 'Цэнэглэх дүн 0-ээс их байх ёстой',
    tooLarge: 'Нэг удаад \$10,000-оос ихгүй цэнэглэнэ',
  );

  /// A bill's due date: from today up to [maxYearsAhead] years ahead.
  static void dueDate(DateTime date, DateTime now) {
    final day = DateTime(date.year, date.month, date.day);
    final today = DateTime(now.year, now.month, now.day);
    if (day.isBefore(today)) {
      throw const DomainException('Төлөх огноо өнгөрсөн байж болохгүй');
    }
    if (day.isAfter(DateTime(now.year + maxYearsAhead, now.month, now.day))) {
      throw const DomainException('Төлөх огноо 5 жилээс хол байж болохгүй');
    }
  }

  static void _money(
    double value, {
    required double max,
    required String tooSmall,
    required String tooLarge,
  }) {
    if (value.isNaN || value.isInfinite) {
      throw const DomainException('Дүн буруу байна');
    }
    if (value <= 0) throw DomainException(tooSmall);
    if (value > max) throw DomainException(tooLarge);
    if (((value * 100) - (value * 100).round()).abs() > 1e-6) {
      throw const DomainException('Дүн хамгийн ихдээ 2 оронтой бутархайтай');
    }
  }
}
