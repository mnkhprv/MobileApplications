import '../../domain/domain.dart';

/// Use case: add a bill to the pending list (Wallet → Төлбөр → "Төлбөр нэмэх").
///
/// Adding a bill does not touch the balance. The money only moves when the
/// bill is paid from the pending list ([PayBillService]), which also creates
/// the receipt.
///
/// Rules ([InputRules]):
/// - a title of at most 40 characters;
/// - a price above 0, at most $1,000,000, in whole cents;
/// - a due date from today up to 5 years ahead;
/// - 10% VAT (НӨАТ) is added on top as the fee ("Хураамж"), so Bill Details,
///   the payment and the receipt show Үнэ + Хураамж = Нийт like the design.
class AddBillService {
  AddBillService(this._bills, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// НӨАТ — Mongolia's standard VAT rate.
  static const vatRate = 0.10;

  final BillRepo _bills;
  final DateTime Function() _clock;

  /// VAT on [price], rounded to cents.
  static double vatOn(double price) => (price * vatRate * 100).round() / 100;

  /// Saves the bill and returns it with its fee filled in.
  Future<Bill> execute({
    required String id,
    required String title,
    required double price,
    required DateTime dueDate,
    required String iconAsset,
    required double iconSize,
  }) async {
    InputRules.title(title);
    InputRules.amount(price);
    InputRules.dueDate(dueDate, _clock());
    final bill = Bill(
      id: id,
      title: title.trim(),
      amount: price,
      fee: vatOn(price),
      dueDate: dueDate,
      iconAsset: iconAsset,
      iconSize: iconSize,
    );
    await _bills.save(bill);
    return bill;
  }
}
