import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:income_expense_tracker/main.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

// Same wiring as the real app (main.dart's composition root), on fake
// Firebase Auth and Firestore instead of the real project.
Widget buildApp() => MultiProvider(
      providers: buildDependencies(auth: MockFirebaseAuth(), db: FakeFirebaseFirestore()),
      child: const IncomeExpenseApp(),
    );

void main() {
  testWidgets('Splash → Onboarding → Register → Login → Home', (tester) async {
    // Phone-sized screen from the Figma frames (414 x 896).
    tester.view.physicalSize = const Size(414, 896);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildApp());
    expect(find.text('Сайн уу?'), findsOneWidget);

    // Splash moves on by itself after 2 seconds.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Эхлэх'), findsOneWidget);

    await tester.tap(find.text('Эхлэх'));
    await tester.pumpAndSettle();
    expect(find.text('Бүтэн нэрээ оруулна уу?'), findsOneWidget);

    // Empty form shows validation errors instead of continuing.
    await tester.tap(find.widgetWithText(InkWell, 'Бүртгүүлэх'));
    await tester.pumpAndSettle();
    expect(find.text('Заавал бөглөнө үү'), findsWidgets);

    // Fill in and register.
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Н.Даваа');
    await tester.enterText(fields.at(1), 'davaa@mail.mn');
    await tester.enterText(fields.at(2), 'secret1');
    await tester.enterText(fields.at(3), 'secret1');
    await tester.tap(find.widgetWithText(InkWell, 'Бүртгүүлэх'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your email address'), findsOneWidget);

    // Log in → a brand-new account: no history yet, everything is 0.
    await tester.enterText(find.byType(TextFormField).at(0), 'davaa@mail.mn');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret1');
    await tester.tap(find.widgetWithText(InkWell, 'Нэвтрэх'));
    await tester.pumpAndSettle();

    expect(find.text('Н.Даваа'), findsOneWidget);
    expect(find.text('Гүйлгээний Түүх'), findsOneWidget);
    expect(find.text('\$ 0.00'), findsNWidgets(3)); // balance, income, expense

    // Wallet tab in the bottom bar → screen 6 (transactions tab).
    await tester.tap(find.bySemanticsLabel('wallet'));
    await tester.pumpAndSettle();
    expect(find.text('Түрийвч'), findsOneWidget);
    expect(find.text('\$ 0.00'), findsOneWidget);

    // Earlier snackbars would sit over the bottom buttons (they time out
    // after 4 s in the app; the test clock doesn't run that long).
    void clearSnackBars() =>
        tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).clearSnackBars();
    clearSnackBars();

    // Нэмэх → "Түрийвч цэнэглэх": link a card and top up 100.
    await tester.tap(find.bySemanticsLabel('Нэмэх'));
    await tester.pumpAndSettle();
    expect(find.text('Түрийвч цэнэглэх'), findsOneWidget);
    final cardFields = find.byType(TextField);
    await tester.enterText(cardFields.at(0), 'Bat Dorj');
    await tester.enterText(cardFields.at(1), '4242424242424242');
    await tester.enterText(cardFields.at(2), '123');
    await tester.enterText(cardFields.at(3), '202801');
    await tester.enterText(cardFields.at(4), '100');
    await tester.pump();
    expect(find.text('BAT DORJ'), findsOneWidget); // live preview
    await tester.ensureVisible(find.text('ИЛГЭЭХ'));
    await tester.tap(find.text('ИЛГЭЭХ'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Карт •4242'), findsOneWidget);

    clearSnackBars();
    // Аккаунт tab → pick Paypal → ДАРААХ returns to Wallet with the top-up.
    await tester.tap(find.text('Аккаунт'));
    await tester.pumpAndSettle();
    expect(find.text('Түрийвчтэй холбох'), findsOneWidget);
    await tester.tap(find.text('Paypal'));
    await tester.tap(find.text('ДАРААХ'));
    await tester.pumpAndSettle();
    expect(find.text('Түрийвч'), findsOneWidget);
    expect(find.text('\$ 100.00'), findsOneWidget);

    clearSnackBars();
    // Screen 7 (pending bills: the account's starter bills) → Youtube Premium.
    await tester.tap(find.text('Хүлээгдэж буй гүйлгээ'));
    await tester.pumpAndSettle();
    expect(find.text('Youtube Premium'), findsOneWidget);
    expect(find.text('Цахилгаан'), findsOneWidget);
    await tester.tap(find.text('Төлөх').first);
    await tester.pumpAndSettle();

    // Bill Details: price, fee, total, payment method.
    expect(find.text('Bill Details'), findsOneWidget);
    expect(find.text('\$ 11.99'), findsOneWidget);
    expect(find.text('\$ 1.99'), findsOneWidget);
    expect(find.text('\$ 13.98'), findsOneWidget);
    // Both methods are listed; Дебит карт is refused right here.
    expect(find.text('Дебит карт'), findsOneWidget);
    expect(find.text('Түрийвч'), findsOneWidget);
    await tester.tap(find.text('Дебит карт'));
    await tester.pump();
    await tester.tap(find.text('Төлөх'));
    await tester.pumpAndSettle();
    expect(find.text('Дебит картаар төлөх боломжгүй. Түрийвчээр төлнө үү'), findsOneWidget);
    expect(find.text('Bill Details'), findsOneWidget); // did not move on
    clearSnackBars();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Түрийвч'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Төлөх'));
    await tester.pumpAndSettle();

    // Bill Payment (confirm) → Баталгаажуулах → receipt.
    expect(find.text('Баталгаажуулах'), findsOneWidget);
    await tester.tap(find.text('Баталгаажуулах'));
    await tester.pumpAndSettle();
    expect(find.text('Амжилттай Төлөгдлөө'), findsOneWidget);
    expect(find.text('Хийгдсэн'), findsOneWidget);
    expect(find.text('Түрийвч'), findsOneWidget); // paid from the wallet

    // Back from the receipt goes straight to Wallet; the bill is gone and
    // the balance dropped by the total (11.99 + 1.99).
    await tester.tap(find.bySemanticsLabel('Буцах'));
    await tester.pumpAndSettle();
    expect(find.text('Түрийвч'), findsOneWidget);
    expect(find.text('Youtube Premium'), findsNothing);
    expect(find.text('\$ 86.02'), findsOneWidget);

    // The receipt was saved: tapping the payment in the history reopens it,
    // with its QR code.
    await tester.tap(find.text('Гүйлгээнүүд'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Youtube Premium').first);
    await tester.pumpAndSettle();
    expect(find.text('Амжилттай Төлөгдлөө'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Буцах'));
    await tester.pumpAndSettle();
    expect(find.text('Түрийвч'), findsOneWidget);

    clearSnackBars();
    // Төлбөр (QR) → "Төлбөр нэмэх": a 20 Netflix bill goes onto the pending
    // list. Nothing is paid yet, so the balance stays the same.
    await tester.tap(find.bySemanticsLabel('Төлбөр'));
    await tester.pumpAndSettle();
    expect(find.text('ҮНИЙН ДҮН'), findsOneWidget);
    expect(find.text('Netflix'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '20');
    await tester.tap(find.widgetWithText(InkWell, 'Төлбөр нэмэх'));
    await tester.pumpAndSettle();
    expect(find.text('Түрийвч'), findsOneWidget);
    expect(find.text('\$ 86.02'), findsOneWidget);
    expect(find.text('Netflix'), findsOneWidget); // on the pending tab
    expect(find.text('Цахилгаан'), findsOneWidget);

    clearSnackBars();
    // Pay it from the list (due today, so it is first) → receipt.
    await tester.tap(find.text('Төлөх').first);
    await tester.pumpAndSettle();
    expect(find.text('Bill Details'), findsOneWidget);
    expect(find.text('Netflix'), findsOneWidget);
    expect(find.text('\$ 20.00'), findsOneWidget); // Үнэ
    expect(find.text('\$ 2.00'), findsOneWidget); // Хураамж: 10% VAT
    expect(find.text('\$ 22.00'), findsOneWidget); // Нийт
    await tester.tap(find.text('Төлөх'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Баталгаажуулах'));
    await tester.pumpAndSettle();
    expect(find.text('Амжилттай Төлөгдлөө'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Буцах'));
    await tester.pumpAndSettle();
    expect(find.text('Түрийвч'), findsOneWidget);
    expect(find.text('\$ 64.02'), findsOneWidget); // 86.02 - 22.00

    clearSnackBars();
    // Rent (600) is far more than the 64.02 left: the payment is refused
    // and nothing changes.
    await tester.tap(find.text('Хүлээгдэж буй гүйлгээ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Байрны түрээс'));
    await tester.pumpAndSettle();
    expect(find.text('Bill Details'), findsOneWidget);
    await tester.tap(find.text('Төлөх'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Баталгаажуулах'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Үлдэгдэл хүрэлцэхгүй байна'), findsOneWidget);
    expect(find.text('Амжилттай Төлөгдлөө'), findsNothing);
    expect(find.text('Баталгаажуулах'), findsOneWidget); // still on confirm
    clearSnackBars();
    await tester.tap(find.bySemanticsLabel('Буцах'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Буцах'));
    await tester.pumpAndSettle();
    expect(find.text('Түрийвч'), findsOneWidget);
    expect(find.text('\$ 64.02'), findsOneWidget);
    expect(find.text('Байрны түрээс'), findsOneWidget); // still pending
  });
}
