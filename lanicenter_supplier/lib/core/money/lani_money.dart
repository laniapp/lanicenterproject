import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lanicenter_supplier/models/catalog_extra.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';

/// Catalog money is always stored as IQD (fields historically named *Usd).
/// [displayCurrency] only affects what suppliers see/type in the UI.
class LaniMoney {
  LaniMoney._();

  /// IQD per 1 USD (live rate).
  static double rateIqd = 1500;

  /// IQD per 1 EUR (live rate). Zero when the server does not supply it.
  static double eurToIqd = 0;

  /// IQD | USD | EUR (from sysExchangeCurrency).
  static String displayCurrency = 'IQD';

  static final _iqdFmt = NumberFormat('#,##0');
  static final _fxFmt = NumberFormat('#,##0.00');

  static bool get _isFx {
    final c = displayCurrency.toUpperCase();
    return c == 'USD' || c == 'EUR';
  }

  /// Convert stored IQD amount to the active display currency number.
  static double toDisplay(double iqdStored) {
    if (!_isFx) return iqdStored;
    if (displayCurrency.toUpperCase() == 'EUR' && eurToIqd > 0) {
      return iqdStored / eurToIqd;
    }
    final rate = rateIqd > 0 ? rateIqd : 1500;
    return iqdStored / rate;
  }

  static String formatIqd(num amount) => '${_iqdFmt.format(amount.round())} IQD';

  static String formatFromUsdField(num value) => format(value);

  static String format(num amount) {
    final code = displayCurrency.toUpperCase();
    if (code == 'USD') {
      return '\$${_fxFmt.format(toDisplay(amount.toDouble()))}';
    }
    if (code == 'EUR') {
      return '€${_fxFmt.format(toDisplay(amount.toDouble()))}';
    }
    return formatIqd(amount);
  }

  static String currencyCode() => displayCurrency.toUpperCase();

  /// Label suffix for price fields, e.g. `(IQD)` / `(USD)`.
  static String currencySuffix() => '(${currencyCode()})';

  static num asNum(dynamic raw) {
    if (raw is num) return raw;
    if (raw == null) return 0;
    return num.tryParse('$raw'.trim().replaceAll(',', '')) ?? 0;
  }

  static int decimals() => _isFx ? 2 : 0;

  /// Display-currency amount → IQD for storage.
  static double toIqd(dynamic displayAmount) {
    double amount;
    if (displayAmount is num) {
      amount = displayAmount.toDouble();
    } else {
      amount = double.tryParse(
            '$displayAmount'.trim().replaceAll(',', ''),
          ) ??
          0;
    }
    if (!_isFx) return amount;
    if (displayCurrency.toUpperCase() == 'EUR' && eurToIqd > 0) {
      return amount * eurToIqd;
    }
    final rate = rateIqd > 0 ? rateIqd : 1500;
    return amount * rate;
  }

  /// Prefill for money TextFields.
  static String inputValue(num iqdAmount) {
    final n = toDisplay(iqdAmount.toDouble());
    final dec = decimals();
    if (dec == 0) return '${n.round()}';
    return '${(n * 100).round() / 100}';
  }
}

typedef MoneyDisplay = ({
  String currency,
  double usdToIqd,
  String Function(num) format,
});

/// Tick every 10 minutes so rate (and display) refresh like the seller website.
final exchangeRateTickerProvider = StreamProvider.autoDispose<int>((ref) {
  return Stream<int>.periodic(const Duration(minutes: 10), (i) => i);
});

final exchangeRateProvider =
    FutureProvider.autoDispose<ExchangeRateInfo>((ref) {
  ref.watch(exchangeRateTickerProvider);
  return ref.watch(sellerApiProvider).exchangeRate();
});

final _displayCurrencyProvider = FutureProvider.autoDispose<String>((ref) async {
  final rows = await ref.watch(sellerApiProvider).getSettings();
  for (final r in rows) {
    if (r.key == 'sysExchangeCurrency') {
      final v = r.value.trim().toUpperCase();
      if (v.isNotEmpty) return v;
    }
  }
  return 'IQD';
});

/// Live money formatting for lists / dashboard (falls back while async loads).
final moneyDisplayProvider = Provider<MoneyDisplay>((ref) {
  final rate = ref.watch(exchangeRateProvider).valueOrNull;
  final currency =
      ref.watch(_displayCurrencyProvider).valueOrNull ?? LaniMoney.displayCurrency;
  final usdToIqd =
      (rate != null && rate.usdToIqd > 0) ? rate.usdToIqd : LaniMoney.rateIqd;
  final eurToIqd = (rate != null && rate.eurToIqd > 0) ? rate.eurToIqd : 0.0;

  LaniMoney.rateIqd = usdToIqd;
  LaniMoney.eurToIqd = eurToIqd;
  LaniMoney.displayCurrency = currency;

  return (
    currency: currency,
    usdToIqd: usdToIqd,
    format: (num amount) {
      final code = currency.toUpperCase();
      if (code == 'EUR') {
        // Use the dedicated EUR rate when available; fall back to USD rate.
        final r = eurToIqd > 0 ? eurToIqd : usdToIqd;
        if (r > 0) {
          return '€${NumberFormat('#,##0.00').format(amount.toDouble() / r)}';
        }
      }
      if (code == 'USD' && usdToIqd > 0) {
        return '\$${NumberFormat('#,##0.00').format(amount.toDouble() / usdToIqd)}';
      }
      return LaniMoney.formatIqd(amount);
    },
  );
});

void invalidateMoneyProviders(WidgetRef ref) {
  ref.invalidate(exchangeRateProvider);
  ref.invalidate(_displayCurrencyProvider);
}
