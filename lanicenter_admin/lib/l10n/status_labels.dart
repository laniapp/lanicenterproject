import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_admin/l10n/app_strings.dart';

/// Localized labels for machine status enums shown in admin lists.
String orderStatusLabel(AsyncValue<AppStrings> s, String raw) {
  final key = switch (raw.toUpperCase()) {
    'PENDING' => 'status_pending',
    'AWAITING_PAYMENT' => 'status_awaiting_payment',
    'PROCESSING' => 'status_processing',
    'DISPATCHED' || 'SHIPPED' => 'status_dispatched',
    'DELIVERED' => 'status_delivered',
    'RETURNED' => 'status_returned',
    'FAILED' => 'status_failed',
    'CANCELLED' || 'CANCELED' => 'status_cancelled',
    'PAID' => 'status_paid',
    _ => '',
  };
  if (key.isEmpty) return raw;
  return s.softMin(key, raw);
}

String payStatusLabel(AsyncValue<AppStrings> s, String raw) {
  final key = switch (raw.toUpperCase()) {
    'PENDING' => 'pay_status_pending',
    'PAID' => 'pay_status_paid',
    'FAILED' => 'pay_status_failed',
    'NOT_REQUIRED' => 'pay_status_not_required',
    _ => '',
  };
  if (key.isEmpty) return raw;
  return s.softMin(key, raw);
}

String applicationStatusLabel(AsyncValue<AppStrings> s, String raw) {
  final key = switch (raw.toUpperCase()) {
    'PENDING' => 'status_pending',
    'REVIEWING' => 'status_reviewing',
    'APPROVED' => 'status_approved',
    'REJECTED' => 'status_rejected',
    _ => '',
  };
  if (key.isEmpty) return raw;
  return s.softMin(key, raw);
}

String settlementStatusLabel(AsyncValue<AppStrings> s, String raw) {
  final key = switch (raw.toUpperCase()) {
    'HELD' => 'settlement_status_held',
    'RELEASABLE' => 'settlement_status_releasable',
    'RELEASED' => 'settlement_status_released',
    'CANCELLED' || 'CANCELED' => 'settlement_status_cancelled',
    'REFUNDED' => 'settlement_status_refunded',
    _ => '',
  };
  if (key.isEmpty) return raw;
  return s.softMin(key, raw);
}

String payoutStatusLabel(AsyncValue<AppStrings> s, String raw) {
  final key = switch (raw.toUpperCase()) {
    'PENDING' => 'payout_status_pending',
    'PROCESSING' => 'payout_status_processing',
    'PAID' => 'payout_status_paid',
    'FAILED' => 'payout_status_failed',
    'CANCELLED' || 'CANCELED' => 'payout_status_cancelled',
    _ => '',
  };
  if (key.isEmpty) return raw;
  return s.softMin(key, raw);
}

String dropshipJobStatusLabel(AsyncValue<AppStrings> s, String raw) {
  final key = switch (raw.toUpperCase()) {
    'QUEUED' || 'PENDING' => 'job_status_queued',
    'PROCESSING' || 'RUNNING' => 'job_status_processing',
    'SUCCEEDED' || 'SUCCESS' || 'DONE' || 'COMPLETED' => 'job_status_succeeded',
    'FAILED' || 'ERROR' => 'job_status_failed',
    'CANCELLED' || 'CANCELED' => 'job_status_cancelled',
    _ => '',
  };
  if (key.isEmpty) return raw;
  return s.softMin(key, raw);
}

String inquiryStatusLabel(AsyncValue<AppStrings> s, String raw) {
  final key = switch (raw.toUpperCase()) {
    'OPEN' || 'NEW' || 'PENDING' => 'inquiry_status_open',
    'ANSWERED' || 'REPLIED' => 'inquiry_status_answered',
    'CLOSED' || 'RESOLVED' => 'inquiry_status_closed',
    _ => '',
  };
  if (key.isEmpty) return raw;
  return s.softMin(key, raw);
}

String paymentMethodLabel(AsyncValue<AppStrings> s, String raw) {
  final key = switch (raw.toUpperCase()) {
    'COD' || 'CASH' || 'CASH_ON_DELIVERY' => 'pay_method_cod',
    'QI' || 'QI_CARD' || 'QICARD' => 'pay_method_qi',
    'ZAIN' || 'ZAINCASH' || 'ZAIN_CASH' => 'pay_method_zain',
    'CARD' || 'CREDIT_CARD' => 'pay_method_card',
    'WALLET' => 'pay_method_wallet',
    _ => '',
  };
  if (key.isEmpty) return raw;
  return s.softMin(key, raw);
}
