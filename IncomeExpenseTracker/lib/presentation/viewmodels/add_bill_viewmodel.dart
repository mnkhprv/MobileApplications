import 'package:flutter/foundation.dart';

import '../../business/services/add_bill_service.dart';
import '../../domain/domain.dart';

/// A payee the user can pick in "ГҮЙЛГЭЭНИЙ НЭР". Display data only.
class BillPayee {
  const BillPayee(this.title, this.iconAsset, this.iconSize);
  final String title;
  final String iconAsset;
  final double iconSize;
}

/// ViewModel for "Төлбөр нэмэх" (Wallet → Төлбөр): the form's state.
/// Saving adds a bill to the pending list; nothing is paid yet.
/// Turning text into a number happens here (a UI concern); whether the
/// bill is allowed is decided by [AddBillService].
class AddBillViewModel extends ChangeNotifier {
  AddBillViewModel(this._add, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    _date = _today();
  }

  final AddBillService _add;
  final DateTime Function() _clock;

  static const payees = [
    BillPayee('Netflix', 'assets/images/transactions/netflix.png', 32),
    BillPayee('Youtube Premium', 'assets/images/bills/youtube.png', 35),
    BillPayee('Spotify', 'assets/images/bills/spotify.png', 30),
    BillPayee('Цахилгаан', 'assets/svg/wallet/lightning.svg', 28),
    BillPayee('Байрны түрээс', 'assets/svg/wallet/house.svg', 30),
  ];

  BillPayee _payee = payees.first;
  late DateTime _date;
  bool _isSaving = false;
  String? _errorMessage;

  BillPayee get payee => _payee;
  DateTime get date => _date;
  bool get isSaving => _isSaving;
  String? get errorMessage => _errorMessage;

  Bill? _saved;

  /// The bill from the last successful [save], with VAT included.
  Bill? get saved => _saved;

  void selectPayee(BillPayee payee) {
    _payee = payee;
    notifyListeners();
  }

  void selectDate(DateTime date) {
    _date = DateTime(date.year, date.month, date.day);
    notifyListeners();
  }

  void reset() {
    _payee = payees.first;
    _date = _today();
    _errorMessage = null;
    notifyListeners();
  }

  /// Returns true on success. On failure [errorMessage] is set.
  Future<bool> save(String amountText) async {
    if (_isSaving) return false;
    final amount = double.tryParse(
      amountText.replaceAll(',', '.').replaceAll(RegExp(r'[^\d.]'), ''),
    );
    if (amount == null) {
      _errorMessage = 'Үнийн дүнгээ оруулна уу';
      notifyListeners();
      return false;
    }
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final now = _clock();
      _saved = await _add.execute(
        id: 'bill-${now.microsecondsSinceEpoch}',
        title: _payee.title,
        price: amount,
        dueDate: _date,
        iconAsset: _payee.iconAsset,
        iconSize: _payee.iconSize,
      );
      return true;
    } on DomainException catch (e) {
      _errorMessage = e.message;
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  DateTime _today() {
    final now = _clock();
    return DateTime(now.year, now.month, now.day);
  }
}
