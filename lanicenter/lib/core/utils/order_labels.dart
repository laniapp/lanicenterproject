import 'package:lanicenter/l10n/app_locale.dart';

/// Localized order / payment labels — single source of truth for UI + push.
class OrderLabels {
  OrderLabels._();

  static String orderStatus(AppStrings? s, String status) {
    final st = status.trim().toUpperCase();
    if (s == null) return st.isEmpty ? '' : st;
    switch (st) {
      case 'PENDING':
        return s.t('order_status_pending');
      case 'AWAITING_PAYMENT':
        return s.t('order_status_awaiting');
      case 'PROCESSING':
      case 'CONFIRMED':
      case 'PAID':
        return s.t('order_status_confirmed');
      case 'SHIPPED':
      case 'DISPATCHED':
      case 'OUT_FOR_DELIVERY':
        return s.t('order_status_shipped');
      case 'DELIVERED':
        return s.t('order_status_delivered');
      case 'RETURNED':
        return s.t('order_status_returned');
      case 'CANCELLED':
      case 'CANCELED':
      case 'FAILED':
        return s.t('order_status_cancelled');
      case '':
        return s.t('order_status_unknown');
      default:
        return s.t('order_status_unknown');
    }
  }

  static String paymentStatus(AppStrings? s, String payStatus) {
    final st = payStatus.trim().toUpperCase();
    if (s == null) {
      return st.isEmpty ? '' : st;
    }
    switch (st) {
      case 'PENDING':
        return s.t('payment_status_pending');
      case 'PAID':
        return s.t('payment_status_paid');
      case 'FAILED':
        return s.t('payment_status_failed');
      case 'CANCELLED':
      case 'CANCELED':
        return s.t('payment_status_cancelled');
      case 'EXPIRED':
        return s.t('payment_status_expired');
      case 'NOT_REQUIRED':
        return s.t('payment_status_not_required');
      case '':
        return s.t('payment_status_unknown');
      default:
        return s.t('payment_status_unknown');
    }
  }

  static String paymentProvider(AppStrings? s, String provider) {
    switch (provider.trim().toUpperCase()) {
      case 'FIB':
        return s?.t('pay_fib') ?? 'FIB';
      case 'FASTPAY':
        return s?.t('pay_fastpay') ?? 'FastPay';
      case 'ZAIN':
        return s?.t('pay_zain') ?? 'ZainCash';
      case 'QI':
        return s?.t('pay_qi') ?? 'SuperQi';
      case 'ASIAPAY':
        return s?.t('pay_asiapay') ?? 'AsiaPay';
      case 'COD':
      case 'CASH':
      case 'WALLET':
        return s?.t('payment_cod') ?? 'Cash on delivery';
      default:
        return s?.t('payment_method') ?? 'Payment';
    }
  }

  static String orderPushBody(AppStrings s, {required String orderId, required String status}) {
    final shortId = orderId.length > 8 ? orderId.substring(0, 8) : orderId;
    return s.t('order_status_updated', {
      'id': shortId,
      'status': orderStatus(s, status),
    });
  }

  static String orderPushTitle(AppStrings s, String status) {
    final st = status.toUpperCase();
    final key = switch (st) {
      'PROCESSING' || 'CONFIRMED' || 'PAID' => 'order_push_confirmed',
      'DISPATCHED' || 'SHIPPED' || 'OUT_FOR_DELIVERY' => 'order_push_shipped',
      'DELIVERED' => 'order_push_delivered',
      'CANCELLED' || 'CANCELED' || 'FAILED' => 'order_push_cancelled',
      _ => 'notifications_orders',
    };
    return s.t(key);
  }
}
