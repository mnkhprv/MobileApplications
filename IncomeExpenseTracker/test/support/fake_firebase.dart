import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:income_expense_tracker/domain/domain.dart';
import 'package:income_expense_tracker/infrastructure/repositories/firebase/firebase_auth_repo.dart';
import 'package:income_expense_tracker/infrastructure/repositories/firebase/firestore_repos.dart';

/// The app's real Firebase adapters running on fake Firebase Auth and
/// Cloud Firestore, with a user already registered and signed in.
/// The user has the starter bills every new account gets.
class FakeFirebase {
  FakeFirebase._(this.auth, this.db, this.authRepo);

  final MockFirebaseAuth auth;
  final FakeFirebaseFirestore db;
  final FirebaseAuthRepo authRepo;

  late final transactions = FirestoreTransactionRepo(db, auth);
  late final bills = FirestoreBillRepo(db, auth);
  late final wallet = FirestoreWalletRepo(db, auth);
  late final receipts = FirestoreReceiptRepo(db, auth);

  /// Registers and signs in a user. With [withHistory], also saves the
  /// design's four transactions (balance 2,159.01) and its "Irvan Moses" card.
  static Future<FakeFirebase> signedIn({
    required DateTime now,
    bool withHistory = true,
  }) async {
    final auth = MockFirebaseAuth();
    final db = FakeFirebaseFirestore();
    final authRepo = FirebaseAuthRepo(auth, db, clock: () => now);
    await authRepo.register(
      fullName: 'Бат Дорж',
      email: 'bat@mail.mn',
      password: 'secret1',
    );
    await authRepo.login(email: 'bat@mail.mn', password: 'secret1');
    final fake = FakeFirebase._(auth, db, authRepo);
    if (withHistory) await fake._saveHistory(now);
    return fake;
  }

  Future<void> _saveHistory(DateTime now) async {
    for (final t in [
      Transaction(
        id: 'seed-1',
        title: 'Upwork',
        amount: 850,
        type: TransactionType.income,
        date: now,
        iconAsset: 'assets/images/transactions/upwork.png',
      ),
      Transaction(
        id: 'seed-2',
        title: 'Шилжүүлэг',
        amount: 85,
        type: TransactionType.expense,
        date: now.subtract(const Duration(days: 1)),
        iconAsset: 'assets/images/transactions/transfer.png',
      ),
      Transaction(
        id: 'seed-3',
        title: 'Paypal',
        amount: 1406,
        type: TransactionType.income,
        date: DateTime(2022, 1, 30),
        iconAsset: 'assets/images/transactions/paypal.png',
      ),
      Transaction(
        id: 'seed-4',
        title: 'Youtube',
        amount: 11.99,
        type: TransactionType.expense,
        date: DateTime(2022, 1, 16),
        iconAsset: 'assets/images/transactions/youtube.png',
      ),
    ]) {
      await transactions.save(t);
    }
    await wallet.saveCard(
      PaymentCard(
        id: 'card-seed',
        holderName: 'Irvan Moses',
        last4: '8075',
        expiryYear: now.year + 2,
        expiryMonth: 1,
      ),
    );
  }
}
