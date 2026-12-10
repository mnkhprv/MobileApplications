import '../../domain/domain.dart';

/// Use case: pay a bill. Same shape as `BorrowBookService` in the course:
/// check the rules, let the entity check its own rule, then save every change.
///
/// Rules:
/// - bills are paid only from the wallet (Түрийвч). Дебит карт is still
///   shown on Bill Details, but paying with it is refused — a linked card
///   is only for topping the wallet up;
/// - the balance must cover price + fee — money only comes in through a
///   top-up, so a bill larger than the balance is refused and nothing
///   changes;
/// - a bill can only be paid once (checked by [Bill.markPaid]).
///
/// Paying marks the bill as paid, records an expense (so the balance on
/// Home and Wallet drops by the bill total) and saves the receipt.
class PayBillService {
  PayBillService(
    this._bills,
    this._transactions,
    this._receipts, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// Shown when Дебит карт is chosen.
  static const debitCardRefused =
      'Дебит картаар төлөх боломжгүй. Түрийвчээр төлнө үү';

  final BillRepo _bills;
  final TransactionRepo _transactions;
  final ReceiptRepo _receipts;
  final DateTime Function() _clock;

  Future<BillReceipt> execute(String billId, PaymentMethod method) async {
    if (method == PaymentMethod.debitCard) {
      throw const DomainException(debitCardRefused);
    }

    final bill = await _bills.findById(billId);
    if (bill == null) throw const DomainException('Төлбөр олдсонгүй');

    final balance = await _balance();
    // Compared in cents so equal amounts are not split by float rounding.
    if (_cents(balance) < _cents(bill.total)) {
      throw DomainException(
        'Үлдэгдэл хүрэлцэхгүй байна: '
        'төлөх \$${bill.total.toStringAsFixed(2)}, '
        'үлдэгдэл \$${balance.toStringAsFixed(2)}. '
        'Эхлээд түрийвчээ цэнэглэнэ үү',
      );
    }

    bill.markPaid(); // throws if it was already paid

    final now = _clock();
    final receipt = BillReceipt.forBill(bill, method, now);
    await _bills.save(bill);
    await _transactions.save(
      Transaction.expenseForBill(bill, now, receiptNumber: receipt.number),
    );
    await _receipts.save(receipt);
    return receipt;
  }

  static int _cents(double amount) => (amount * 100).round();

  Future<double> _balance() async {
    final all = await _transactions.watchAll().first;
    return all.fold<double>(0, (sum, t) => sum + t.signedAmount);
  }
}
