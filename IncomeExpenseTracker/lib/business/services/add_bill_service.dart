import '../../domain/domain.dart';

/// Use case: add a bill to the pending list (Wallet → Төлбөр → "Төлбөр нэмэх").
///
/// Adding a bill does not touch the balance. The money only moves when the
/// bill is paid from the pending list ([PayBillService]), which also creates
/// the receipt.
///
/// Rules:
/// - needs a title and a positive price;
/// - 10% VAT (НӨАТ) is added on top as the fee ("Хураамж"), so Bill Details,
///   the payment and the receipt show Үнэ + Хураамж = Нийт like the design.
class AddBillService {
  AddBillService(this._bills);

  /// НӨАТ — Mongolia's standard VAT rate.
  static const vatRate = 0.10;

  final BillRepo _bills;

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
    if (title.trim().isEmpty) {
      throw const DomainException('Гүйлгээний нэр оруулна уу');
    }
    if (price <= 0) {
      throw const DomainException('Дүн 0-ээс их байх ёстой');
    }
    final bill = Bill(
      id: id,
      title: title,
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
