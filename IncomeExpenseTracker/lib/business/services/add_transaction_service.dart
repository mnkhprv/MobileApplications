import '../../domain/domain.dart';

/// Use case: record an income or expense (used by the upcoming
/// "Add Expense" screen). Rules: needs a title and a positive amount.
class AddTransactionService {
  AddTransactionService(this._transactions);

  final TransactionRepo _transactions;

  Future<void> execute(Transaction transaction) async {
    InputRules.title(transaction.title);
    InputRules.amount(transaction.amount);
    await _transactions.save(transaction);
  }
}
