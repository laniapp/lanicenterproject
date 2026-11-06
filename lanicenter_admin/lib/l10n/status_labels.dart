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
    'CANCELLED' || 'CANCELED' => 'pay_status_cancelled',
    'EXPIRED' => 'pay_status_expired',
    _ => '',
  };
  if (key.isEmpty) return raw;
  return s.softMin(key, raw);
}

String monetizationPlanLabel(AsyncValue<AppStrings> s, String raw) {
  final slug = raw.trim().toLowerCase();
  final key = switch (slug) {
    'plus_30' || 'pro_30' => 'plan_plus_30',
    'plus_90' => 'plan_plus_90',
    'plus_365' => 'plan_plus_365',
    _ => '',
  };
  if (key.isEmpty) return raw;
  return _mapped(s, key, raw);
}

String permissionLabel(AsyncValue<AppStrings> s, String raw) {
  final key = switch (raw) {
    'money.read' => 'perm_money_read',
    'money.write' => 'perm_money_write',
    'orders.read' => 'perm_orders_read',
    'orders.write' => 'perm_orders_write',
    'catalog.read' => 'perm_catalog_read',
    'catalog.write' => 'perm_catalog_write',
    'kyc.review' => 'perm_kyc_review',
    _ => '',
  };
  if (key.isEmpty) return raw;
  return _mapped(s, key, raw);
}

String buyerFieldLabel(AsyncValue<AppStrings> s, String key) {
  final trKey = 'buyer_field_$key';
  return _mapped(s, trKey, key);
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

String _mapped(AsyncValue<AppStrings> s, String key, String raw) {
  final v = s.tr(key);
  return v == key ? raw : v;
}

String kycStatusLabel(AsyncValue<AppStrings> s, String raw) {
  final key = switch (raw.toUpperCase()) {
    'PENDING_REVIEW' => 'kyc_filter_pending_review',
    'APPROVED' || 'VERIFIED' => 'kyc_filter_approved',
    'REJECTED' => 'kyc_filter_rejected',
    'SUSPENDED' => 'kyc_filter_suspended',
    'DRAFT' => 'kyc_filter_draft',
    'ALL' => 'kyc_filter_all',
    _ => '',
  };
  if (key.isEmpty) return raw;
  return _mapped(s, key, raw);
}

String kycKindLabel(AsyncValue<AppStrings> s, String raw) {
  final slug = raw.trim().toLowerCase();
  if (slug.isEmpty) return raw;
  return _mapped(s, 'kyc_kind_$slug', raw);
}

String kycAccountLabel(AsyncValue<AppStrings> s, String raw) {
  final key = switch (raw.toUpperCase()) {
    'INDIVIDUAL' || 'PERSON' || 'RETAIL' => 'kyc_account_individual',
    'COMPANY' || 'BUSINESS' => 'kyc_account_company',
    'JWMLA_SELLER' || 'WHOLESALE' => 'biz_type_jwmla',
    'MWFRED_SELLER' => 'biz_type_mwfred',
    'DIVIDER' => 'biz_type_divider',
    _ => '',
  };
  if (key.isEmpty) return raw;
  return _mapped(s, key, raw);
}

String ledgerTokenLabel(AsyncValue<AppStrings> s, String raw) {
  final slug = raw.trim().toLowerCase();
  if (slug.isEmpty) return raw;
  return _mapped(s, 'ledger_$slug', raw);
}

String dropshipStatusLabel(AsyncValue<AppStrings> s, String raw) {
  final key = switch (raw.toUpperCase()) {
    'PAUSED' => 'dropship_status_paused',
    'READY' || 'ACTIVE' || 'LIVE' => 'dropship_status_ready',
    _ => '',
  };
  if (key.isEmpty) return raw;
  return _mapped(s, key, raw);
}

String knownStoredReason(AsyncValue<AppStrings> s, String raw) {
  if (raw.trim().toLowerCase() == 'suspended by platform') {
    return s.tr('suspended_by_platform');
  }
  return raw;
}

String auditActionLabel(AsyncValue<AppStrings> s, String raw) {
  final key = switch (raw) {
    'support_desk.invite_create' => 'audit_support_invite',
    'order.payment_exception' => 'audit_payment_exception',
    'order.delete' => 'audit_order_delete',
    'order.force_cancel' => 'audit_order_cancel',
    'order.note' => 'audit_order_note',
    'order.mark_return' => 'audit_order_return',
    'organization.suspend' => 'audit_org_suspend',
    'organization.activate' => 'audit_org_activate',
    'supplier.flags' => 'audit_supplier_flags',
    'product.hide' => 'audit_product_hide',
    'product.unhide' => 'audit_product_unhide',
    'buyer.ban' => 'audit_buyer_ban',
    'buyer.activate' => 'audit_buyer_activate',
    _ => '',
  };
  if (key.isEmpty) return raw.replaceAll('.', ' · ');
  return _mapped(s, key, raw);
}

String healthFieldLabel(AsyncValue<AppStrings> s, String raw) {
  final key = switch (raw) {
    'ordersLast24h' => 'orders_24h',
    'failedOrExceptionPayments' => 'failed_payments',
    'pendingPayouts' => 'pending_payouts',
    'settlementJob' => 'settlement_job',
    'serverTime' => 'server_time',
    'gemini' => 'health_gemini',
    'status' || 'ok' => 'health_status',
    _ => '',
  };
  if (key.isEmpty) return raw;
  return _mapped(s, key, raw);
}

String accountRoleLabel(
  AsyncValue<AppStrings> s,
  String raw, {
  bool store = false,
}) {
  final key = switch (raw.trim().toUpperCase()) {
    'OWNER' || 'SUPER_ADMIN' => store ? 'store_role_owner' : 'role_owner',
    'CO_OWNER' => 'store_role_co_owner',
    'STAFF' || 'ADMIN' => store ? 'store_role_staff' : 'role_staff',
    _ => '',
  };
  if (key.isEmpty) return raw;
  final label = s.softMin(key, raw);
  return label == key ? raw : label;
}

String healthValueLabel(AsyncValue<AppStrings> s, String raw) {
  final key = switch (raw.trim().toLowerCase()) {
    'ok' || 'true' || 'healthy' || 'up' => 'health_value_ok',
    'down' || 'false' || 'unhealthy' || 'error' => 'health_value_down',
    _ => '',
  };
  if (key.isEmpty) return raw;
  final label = s.softMin(key, raw);
  return label == key ? raw : label;
}

String paymentMethodLabel(AsyncValue<AppStrings> s, String raw) {
  final key = switch (raw.toUpperCase()) {
    'COD' || 'CASH_ON_DELIVERY' => 'pay_method_cod',
    'CASH' => 'pay_method_cash',
    'QI' || 'QI_CARD' || 'QICARD' => 'pay_method_qi',
    'FIB' || 'FIB_CARD' => 'pay_method_fib',
    'ZAIN' || 'ZAINCASH' || 'ZAIN_CASH' => 'pay_method_zain',
    'FASTPAY' => 'pay_method_fastpay',
    'ASIAPAY' || 'ASIA_PAY' => 'pay_method_asiapay',
    'OPS' => 'pay_method_ops',
    'BANK' => 'pay_method_bank',
    'CARD' || 'CREDIT_CARD' => 'pay_method_card',
    'WALLET' || 'LANI_WALLET' => 'pay_method_wallet',
    _ => '',
  };
  if (key.isEmpty) return raw;
  return s.softMin(key, raw);
}
