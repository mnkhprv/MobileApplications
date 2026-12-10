import 'package:flutter_test/flutter_test.dart';
import 'package:income_expense_tracker/business/services/add_bill_service.dart';
import 'package:income_expense_tracker/business/services/add_card_service.dart';
import 'package:income_expense_tracker/business/services/add_transaction_service.dart';
import 'package:income_expense_tracker/business/services/connect_account_service.dart';
import 'package:income_expense_tracker/business/services/get_receipt_service.dart';
import 'package:income_expense_tracker/business/services/list_cards_service.dart';
import 'package:income_expense_tracker/business/services/login_service.dart';
import 'package:income_expense_tracker/business/services/pay_bill_service.dart';
import 'package:income_expense_tracker/business/services/register_service.dart';
import 'package:income_expense_tracker/business/services/top_up_wallet_service.dart';
import 'package:income_expense_tracker/domain/domain.dart';
import 'package:income_expense_tracker/infrastructure/repositories/firebase/firestore_repos.dart';

import 'support/fake_firebase.dart';

/// Business rules tested on their own — no Flutter, no ViewModels, no UI.
void main() {
  final now = DateTime(2026, 11, 19, 8, 15);

  group('Bill entity', () {
    test('can only be paid once', () {
      final bill = Bill(id: 'b', title: 'Spotify', amount: 9.99, dueDate: DateTime(2026), iconAsset: 'x', iconSize: 30);
      bill.markPaid();
      expect(bill.isPaid, isTrue);
      expect(bill.markPaid, throwsA(isA<DomainException>()));
    });

    test('total is price plus fee', () {
      final bill = Bill(id: 'b', title: 'Y', amount: 11.99, fee: 1.99, dueDate: DateTime(2026), iconAsset: 'x', iconSize: 30);
      expect(bill.total, closeTo(13.98, 1e-9));
    });
  });

  group('PaymentCard entity', () {
    PaymentCard create({
      String name = 'Bat Dorj',
      String number = '4242 4242 4242 4242',
      String cvc = '123',
      String expiry = '2028/01',
    }) =>
        PaymentCard.create(id: 'c', holderName: name, number: number, cvc: cvc, expiry: expiry, now: now);

    test('keeps only the last 4 digits', () {
      final card = create();
      expect(card.last4, '4242');
      expect(card.expiryYear, 2028);
      expect(card.expiryMonth, 1);
    });

    test('rejects a missing name', () {
      expect(() => create(name: ' '), throwsA(isA<DomainException>()));
    });

    test('rejects a wrong length or a failed checksum', () {
      expect(() => create(number: '4242 4242'), throwsA(isA<DomainException>()));
      expect(() => create(number: '4242 4242 4242 4241'), throwsA(isA<DomainException>()));
    });

    test('rejects a bad CVC', () {
      expect(() => create(cvc: '12'), throwsA(isA<DomainException>()));
    });

    test('rejects a malformed or expired date, accepts the current month', () {
      expect(() => create(expiry: '01/28'), throwsA(isA<DomainException>()));
      expect(() => create(expiry: '2028/13'), throwsA(isA<DomainException>()));
      expect(() => create(expiry: '2026/10'), throwsA(isA<DomainException>()));
      expect(create(expiry: '2026/11').expiryMonth, 11);
    });
  });

  group('PayBillService', () {
    late FirestoreBillRepo bills;
    late FirestoreTransactionRepo transactions;
    late FirestoreReceiptRepo receipts;
    late PayBillService service;

    setUp(() async {
      final firebase = await FakeFirebase.signedIn(now: now);
      bills = firebase.bills;
      transactions = firebase.transactions;
      receipts = firebase.receipts;
      service = PayBillService(bills, transactions, receipts, clock: () => now);
    });

    test('saves the receipt and links it from the expense', () async {
      final receipt = await service.execute('bill-youtube', PaymentMethod.wallet);
      expect((await GetReceiptService(receipts).execute(receipt.number)).total, closeTo(13.98, 1e-9));
      final expense = (await transactions.watchAll().first).firstWhere((t) => t.receiptNumber == receipt.number);
      expect(expense.kind, TransactionKind.billPayment);
    });

    test('an unknown receipt number is reported', () {
      expect(() => GetReceiptService(receipts).execute('nope'), throwsA(isA<DomainException>()));
    });

    test('returns a receipt and records the total as an expense', () async {
      final receipt = await service.execute('bill-youtube', PaymentMethod.wallet);
      expect(receipt.billTitle, 'Youtube Premium');
      expect(receipt.method, PaymentMethod.wallet);
      expect(receipt.paidAt, now);
      expect(receipt.price, 11.99);
      expect(receipt.fee, 1.99);
      expect(receipt.total, closeTo(13.98, 1e-9));
      expect(receipt.number, isNotEmpty);

      expect((await bills.findById('bill-youtube'))!.isPaid, isTrue);
      final expense = (await transactions.watchAll().first).firstWhere((t) => t.title == 'Youtube Premium' && t.date == now);
      expect(expense.amount, closeTo(13.98, 1e-9));
      expect(expense.type, TransactionType.expense);
    });

    test('refuses to pay the same bill twice', () async {
      await service.execute('bill-spotify', PaymentMethod.wallet);
      expect(() => service.execute('bill-spotify', PaymentMethod.wallet), throwsA(isA<DomainException>()));
    });

    test('refuses an unknown bill', () {
      expect(() => service.execute('nope', PaymentMethod.wallet), throwsA(isA<DomainException>()));
    });

    test('debit card is refused and nothing changes', () async {
      await expectLater(
        service.execute('bill-spotify', PaymentMethod.debitCard),
        throwsA(isA<DomainException>().having((e) => e.message, 'message', PayBillService.debitCardRefused)),
      );
      expect((await bills.findById('bill-spotify'))!.isPaid, isFalse, reason: 'nothing changes on failure');
      expect(await transactions.watchAll().first, hasLength(4), reason: 'no expense recorded');
    });

    test('a bill larger than the balance is refused', () async {
      // Seed balance is 2,159.01.
      await bills.save(Bill(id: 'big', title: 'Big', amount: 5000, dueDate: now, iconAsset: 'x', iconSize: 30));
      await expectLater(
        service.execute('big', PaymentMethod.wallet),
        throwsA(isA<DomainException>().having((e) => e.message, 'message', contains('Үлдэгдэл хүрэлцэхгүй'))),
      );
      expect((await bills.findById('big'))!.isPaid, isFalse);
      final balance = (await transactions.watchAll().first).fold<double>(0, (sum, t) => sum + t.signedAmount);
      expect(balance, closeTo(2159.01, 1e-9), reason: 'nothing is charged');
    });

    test('paying exactly the whole balance is allowed', () async {
      await bills.save(Bill(id: 'all', title: 'All', amount: 2159, fee: 0.01, dueDate: now, iconAsset: 'x', iconSize: 30));
      await service.execute('all', PaymentMethod.wallet);
      expect((await bills.findById('all'))!.isPaid, isTrue);
    });

    test('wallet needs enough balance', () async {
      // Seed balance is 2,159.01: rent (600) fits, then a huge bill does not.
      await service.execute('bill-rent', PaymentMethod.wallet);
      await bills.save(Bill(id: 'big', title: 'Big', amount: 5000, dueDate: now, iconAsset: 'x', iconSize: 30));
      await expectLater(service.execute('big', PaymentMethod.wallet), throwsA(isA<DomainException>()));
      expect((await bills.findById('big'))!.isPaid, isFalse);
    });
  });

  group('AddCardService', () {
    late FirestoreWalletRepo wallet;
    late FirestoreTransactionRepo transactions;
    late AddCardService service;

    setUp(() async {
      final firebase = await FakeFirebase.signedIn(now: now, withHistory: false);
      wallet = firebase.wallet;
      transactions = firebase.transactions;
      service = AddCardService(wallet, TopUpWalletService(wallet, transactions, clock: () => now), clock: () => now);
    });

    Future<PaymentCard> add({double? topUp}) => service.execute(
          holderName: 'Bat Dorj',
          number: '4242424242424242',
          cvc: '123',
          expiry: '2028/01',
          topUp: topUp,
        );

    test('links the card without a top-up', () async {
      final card = await add();
      expect((await wallet.findCards()).map((c) => c.id), [card.id]);
      expect(await transactions.watchAll().first, isEmpty);
    });

    test('a top-up is recorded as income of kind topUp', () async {
      await add(topUp: 100);
      final income = (await transactions.watchAll().first).single;
      expect(income.type, TransactionType.income);
      expect(income.kind, TransactionKind.topUp);
      expect(income.amount, 100);
    });

    test('TopUpWalletService needs a linked card and a positive amount', () async {
      final topUp = TopUpWalletService(wallet, transactions, clock: () => now);
      await expectLater(topUp.execute(cardId: 'nope', amount: 10), throwsA(isA<DomainException>()));
      final card = await add();
      await expectLater(topUp.execute(cardId: card.id, amount: -1), throwsA(isA<DomainException>()));
      expect((await topUp.execute(cardId: card.id, amount: 25)).title, contains('4242'));
    });

    test('the same card cannot be linked twice, and a top-up has a limit', () async {
      await add();
      await expectLater(add(), throwsA(isA<DomainException>().having((e) => e.message, 'message', contains('аль хэдийн'))));
      expect(await wallet.findCards(), hasLength(1));
      final card = (await wallet.findCards()).single;
      final topUp = TopUpWalletService(wallet, transactions, clock: () => now);
      await expectLater(topUp.execute(cardId: card.id, amount: 20000), throwsA(isA<DomainException>()));
    });

    test('rejects a zero top-up and saves nothing', () async {
      await expectLater(add(topUp: 0), throwsA(isA<DomainException>()));
      expect(await wallet.findCards(), isEmpty);
    });

    test('ListCardsService shows the newest card first', () async {
      await wallet.saveCard(PaymentCard(id: 'old', holderName: 'Irvan Moses', last4: '8075', expiryYear: 2028, expiryMonth: 1));
      final added = await add();
      expect((await ListCardsService(wallet).execute()).first.id, added.id);
    });
  });

  group('ConnectAccountService', () {
    test('remembers the chosen account', () async {
      final firebase = await FakeFirebase.signedIn(now: now, withHistory: false);
      final service = ConnectAccountService(firebase.wallet);
      expect(await service.current(), isNull);
      await service.execute(LinkedAccountType.paypal);
      expect(await service.current(), LinkedAccountType.paypal);
    });
  });

  group('AddTransactionService', () {
    late AddTransactionService service;
    setUp(() async {
      final firebase = await FakeFirebase.signedIn(now: now, withHistory: false);
      service = AddTransactionService(firebase.transactions);
    });
    Transaction tx({String title = 'Хоол', double amount = 10}) => Transaction(
          id: 't',
          title: title,
          amount: amount,
          type: TransactionType.expense,
          date: DateTime(2026),
        );

    test('rejects an empty title', () {
      expect(() => service.execute(tx(title: '  ')), throwsA(isA<DomainException>()));
    });

    test('rejects a zero or negative amount', () {
      expect(() => service.execute(tx(amount: 0)), throwsA(isA<DomainException>()));
      expect(() => service.execute(tx(amount: -5)), throwsA(isA<DomainException>()));
    });

    test('accepts a valid transaction', () async {
      await service.execute(tx());
    });
  });

  group('AddBillService', () {
    late FirestoreBillRepo bills;
    late AddBillService service;
    setUp(() async {
      bills = (await FakeFirebase.signedIn(now: now, withHistory: false)).bills;
      service = AddBillService(bills, clock: () => now);
    });
    Future<Bill> add({String title = 'Netflix', double price = 10, DateTime? due}) => service.execute(
          id: 'b',
          title: title,
          price: price,
          dueDate: due ?? DateTime(2026, 12),
          iconAsset: 'assets/images/transactions/netflix.png',
          iconSize: 32,
        );

    test('a new bill shows up as pending with 10% VAT as its fee', () async {
      final bill = await add(price: 48);
      final pending = (await bills.findPending()).singleWhere((b) => b.id == 'b');
      expect(pending.title, 'Netflix');
      expect(pending.fee, 4.8);
      expect(pending.total, closeTo(52.8, 1e-9));
      expect(bill.fee, pending.fee);
    });

    test('VAT is rounded to cents', () {
      expect(AddBillService.vatOn(11.99), 1.2);
      expect(AddBillService.vatOn(0.04), 0);
    });

    test('rejects an empty title or a non-positive price', () async {
      await expectLater(add(title: ' '), throwsA(isA<DomainException>()));
      await expectLater(add(price: 0), throwsA(isA<DomainException>()));
      expect(await bills.findById('b'), isNull);
    });

    test('rejects a past or far-future due date, a huge price and fractions of a cent', () async {
      await expectLater(add(due: DateTime(2026, 11, 18)), throwsA(isA<DomainException>()));
      await expectLater(add(due: DateTime(2032)), throwsA(isA<DomainException>()));
      await expectLater(add(price: 1000000.01), throwsA(isA<DomainException>()));
      await expectLater(add(price: 9.999), throwsA(isA<DomainException>()));
      await expectLater(add(title: 'x' * 41), throwsA(isA<DomainException>()));
      expect(await bills.findById('b'), isNull);
      await add(due: DateTime(2026, 11, 19)); // due today is fine
    });
  });

  group('InputRules', () {
    String? message(void Function() rule) {
      try {
        rule();
        return null;
      } on DomainException catch (e) {
        return e.message;
      }
    }

    test('names: letters of any alphabet, 2–50 characters', () {
      expect(message(() => InputRules.fullName('Н.Даваа')), isNull);
      expect(message(() => InputRules.fullName("Mary-Ann O'Neil")), isNull);
      expect(message(() => InputRules.fullName(' ')), 'Нэрээ оруулна уу');
      expect(message(() => InputRules.fullName('Б')), isNotNull);
      expect(message(() => InputRules.fullName('Bat123')), isNotNull);
      expect(message(() => InputRules.fullName('a' * 51)), isNotNull);
    });

    test('e-mail format', () {
      expect(message(() => InputRules.email(' bat@mail.mn ')), isNull);
      for (final bad in ['bat', 'bat@', 'bat@mail', 'bat @mail.mn', 'bat@mail.m']) {
        expect(message(() => InputRules.email(bad)), 'Имэйл хаяг буруу байна', reason: bad);
      }
    });

    test('new passwords need 6–64 characters, a letter and a digit', () {
      expect(message(() => InputRules.newPassword('secret1')), isNull);
      expect(message(() => InputRules.newPassword('abc12')), 'Нууц үг хамгийн багадаа 6 тэмдэгт');
      expect(message(() => InputRules.newPassword('secrets')), isNotNull);
      expect(message(() => InputRules.newPassword('1234567')), isNotNull);
      expect(message(() => InputRules.newPassword(' secret1')), isNotNull);
      expect(message(() => InputRules.newPassword('a1' * 33)), isNotNull);
    });

    test('amounts: positive, whole cents, under the limit', () {
      expect(message(() => InputRules.amount(0.01)), isNull);
      expect(message(() => InputRules.amount(1000000)), isNull);
      expect(message(() => InputRules.amount(0)), isNotNull);
      expect(message(() => InputRules.amount(double.nan)), isNotNull);
      expect(message(() => InputRules.amount(1.005)), isNotNull);
      expect(message(() => InputRules.topUp(10000)), isNull);
      expect(message(() => InputRules.topUp(10000.01)), isNotNull);
    });
  });

  group('Login and register rules run before Firebase', () {
    test('LoginService refuses a malformed e-mail or an empty password', () async {
      final firebase = await FakeFirebase.signedIn(now: now, withHistory: false);
      final login = LoginService(firebase.authRepo);
      await expectLater(login.execute(email: 'bat', password: 'secret1'), throwsA(isA<DomainException>()));
      await expectLater(login.execute(email: 'bat@mail.mn', password: ''), throwsA(isA<DomainException>()));
    });

    test('RegisterService refuses a weak password or a bad e-mail', () async {
      final firebase = await FakeFirebase.signedIn(now: now, withHistory: false);
      final register = RegisterService(firebase.authRepo);
      await expectLater(
          register.execute(fullName: 'Болд', email: 'bold@mail.mn', password: 'password'), throwsA(isA<DomainException>()));
      await expectLater(
          register.execute(fullName: 'Болд', email: 'bold@', password: 'secret1'), throwsA(isA<DomainException>()));
    });
  });
}
