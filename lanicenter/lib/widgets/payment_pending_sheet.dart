// File: lib/widgets/payment_pending_sheet.dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/formatters.dart';
import 'package:lanicenter/core/utils/order_labels.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/screens/wallet_pay_webview_screen.dart';
import 'package:lanicenter/services/saved_card_store.dart';
import 'package:lanicenter/widgets/payment_provider_logo.dart';
import 'package:lanicenter/widgets/price_text.dart';
import 'package:lanicenter/widgets/lani_buyer_panel.dart';
import 'package:url_launcher/url_launcher.dart';

typedef PaymentStatusFetcher = Future<Map<String, dynamic>> Function(
  String paymentId,
);
typedef PaymentCancelHandler = Future<void> Function(
  String paymentId, {
  String? reason,
});

/// Polls server payment-status until PAID / FAILED / EXPIRED.
/// Qi: native Lani card form (no WebView) — card posted to our API → Qi.
///
/// Shared wallet plugin for checkout orders and Market Plus purchases.
class PaymentPendingSheet extends ConsumerStatefulWidget {
  const PaymentPendingSheet({
    super.key,
    required this.orderId,
    required this.total,
    required this.payment,
    this.shippingIqd = 0,
    this.subtotalIqd,
    this.fetchStatus,
    this.cancelUnpaid,
  });

  final String orderId;
  final double total;
  final Map<String, dynamic> payment;
  final double shippingIqd;
  final double? subtotalIqd;
  /// Override status poll (Market Plus purchase id). Defaults to order payment-status.
  final PaymentStatusFetcher? fetchStatus;
  /// Override cancel for unpaid attempts. Defaults to cancelOrder.
  final PaymentCancelHandler? cancelUnpaid;

  static Future<String?> show(
    BuildContext context, {
    required String orderId,
    required double total,
    required Map<String, dynamic> payment,
    double shippingIqd = 0,
    double? subtotalIqd,
    PaymentStatusFetcher? fetchStatus,
    PaymentCancelHandler? cancelUnpaid,
  }) {
    return showLaniSheet<String>(
      context: context,
      useSafeArea: true,
      framed: true,
      title: null,
      expandBody: false,
      // Force an explicit action — drag/barrier used to leave an unpaid
      // FIB order that "locked" the buyer to that method.
      barrierDismissible: false,
      dragDismissible: false,
      mainAxisMaxRatio: 0.92,
      builder: (_) => PaymentPendingSheet(
        orderId: orderId,
        total: total,
        payment: payment,
        shippingIqd: shippingIqd,
        subtotalIqd: subtotalIqd,
        fetchStatus: fetchStatus,
        cancelUnpaid: cancelUnpaid,
      ),
    );
  }

  @override
  ConsumerState<PaymentPendingSheet> createState() =>
      _PaymentPendingSheetState();
}

class _PaymentPendingSheetState extends ConsumerState<PaymentPendingSheet>
    with WidgetsBindingObserver {
  Timer? _timer;
  String _status = 'PENDING';
  bool _opening = false;
  var _pollError = false;
  var _failStreak = 0;
  var _browserReturned = false;
  var _copied = false;
  var _awaitingWalletReturn = false;
  var _cancelling = false;
  var _charging = false;
  var _chargeStarted = false;
  var _pollFailStreak = 0;
  var _rememberCard = true;
  final _cardStore = SavedCardStore();

  final _holderCtrl = TextEditingController();
  final _panCtrl = TextEditingController();
  final _expiryCtrl = TextEditingController();
  final _cvcCtrl = TextEditingController();

  String get _provider =>
      (widget.payment['provider']?.toString() ?? '').toUpperCase();

  bool get _isFib => _provider == 'FIB';

  bool get _isQi => _provider == 'QI';

  /// Native Lani card form — preferred path for SuperQi in the buyer app.
  bool get _isQiInAppCard {
    if (!_isQi) return false;
    final mode = widget.payment['mode']?.toString().toUpperCase() ?? '';
    if (mode == 'IN_APP_CARD') return true;
    // Fallback: QI checkout without a hosted pay URL.
    final url = _payUrl;
    return url == null || url.isEmpty;
  }

  String get _providerShort {
    switch (_provider) {
      case 'FIB':
        return 'FIB';
      case 'FASTPAY':
        return 'FastPay';
      case 'ZAIN':
        return 'ZainCash';
      case 'QI':
        return 'SuperQi';
      case 'ASIAPAY':
        return 'AsiaPay';
      default:
        return _provider.isEmpty ? '…' : _provider;
    }
  }

  String? get _readableCode {
    final c = widget.payment['readableCode']?.toString().trim();
    if (c == null || c.isEmpty) return null;
    return c;
  }

  String? get _payUrl {
    final a = widget.payment['payUrl']?.toString().trim();
    if (a != null && a.isNotEmpty) return a;
    final b = widget.payment['personalAppLink']?.toString().trim();
    if (b != null && b.isNotEmpty) return b;
    return null;
  }

  /// Native wallet scheme (fib://…) — best chance to return to Lani on Back.
  String? get _walletAppLink {
    for (final key in const [
      'personalAppLink',
      'appLink',
      'deepLink',
      'mobileAppLink',
    ]) {
      final v = widget.payment[key]?.toString().trim() ?? '';
      if (v.isEmpty) continue;
      final lower = v.toLowerCase();
      if (lower.startsWith('http://') || lower.startsWith('https://')) continue;
      return v;
    }
    return null;
  }

  bool get _hasPayAction =>
      _isQiInAppCard ||
      _payUrl != null ||
      _walletAppLink != null ||
      (_isQi && !_isQiInAppCard);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _poll();
      // Qi hosted URL only. FIB stays on this sheet (QR) until buyer taps.
      if (_isQi && !_isQiInAppCard && mounted) unawaited(_openPayUrl());
      if (_isQiInAppCard) unawaited(_loadSavedCard());
    });
  }

  Future<void> _loadSavedCard() async {
    final remember = await _cardStore.remember;
    final saved = await _cardStore.load();
    if (!mounted) return;
    setState(() => _rememberCard = remember);
    if (saved == null) return;
    if (saved.holder.isNotEmpty) _holderCtrl.text = saved.holder;
    if (saved.pan.isNotEmpty) _formatPan(saved.pan);
    if (saved.expiry.isNotEmpty) _formatExpiry(saved.expiry);
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _holderCtrl.dispose();
    _panCtrl.dispose();
    _expiryCtrl.dispose();
    _cvcCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (!_awaitingWalletReturn) return;
    _awaitingWalletReturn = false;
    unawaited(_pollAfterWalletBrowser());
  }

  Future<void> _poll({bool allowTerminalFail = true}) async {
    // SuperQi in-app card: nothing to confirm until the buyer taps Pay —
    // polling here only produces scary “check connection” errors.
    if (_isQiInAppCard && !_chargeStarted) {
      if (mounted && _pollError) setState(() => _pollError = false);
      return;
    }
    try {
      final data = widget.fetchStatus != null
          ? await widget.fetchStatus!(widget.orderId)
          : await ref
              .read(cartServiceProvider)
              .fetchPaymentStatus(widget.orderId);
      final ps = '${data['paymentStatus'] ?? ''}';
      if (!mounted) return;
      setState(() {
        _status = ps;
        _pollError = false;
        _pollFailStreak = 0;
      });
      if (ps == 'PAID') {
        _timer?.cancel();
        await ref.read(cartProvider.notifier).refresh(showLoading: false);
        if (mounted) Navigator.pop(context, ps);
        return;
      }
      if (ps == 'FAILED' || ps == 'EXPIRED') {
        if ((_provider == 'QI' ||
                _provider == 'ZAIN' ||
                _provider == 'FIB') &&
            _browserReturned &&
            allowTerminalFail) {
          _failStreak++;
          if (_failStreak < 3) return;
        }
        _timer?.cancel();
        if (mounted) Navigator.pop(context, ps);
      } else {
        _failStreak = 0;
      }
    } catch (_) {
      if (!mounted) return;
      _pollFailStreak++;
      // Need a couple of misses before alarming — Asiacell blips are common.
      if (_pollFailStreak >= 2) {
        setState(() => _pollError = true);
      }
    }
  }

  Future<void> _pollAfterWalletBrowser() async {
    _browserReturned = true;
    _failStreak = 0;
    const attempts = 24;
    for (var i = 0; i < attempts && mounted; i++) {
      await _poll(allowTerminalFail: i >= 6);
      if (_status == 'PAID') return;
      if ((_status == 'FAILED' || _status == 'EXPIRED') && _failStreak >= 3) {
        return;
      }
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }

  Future<bool> _launchExternal(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// Prefer in-app card WebView so Back always returns to Lani.
  /// Native fib:// is optional secondary (buyer can still open app).
  Future<void> _openFib() async {
    final s = ref.read(stringsProvider);
    final web = _payUrl;
    final appLink = _walletAppLink;
    final title = s.tr('pay_with_provider', {'provider': _providerShort});

    final https = web != null &&
        (web.startsWith('http://') || web.startsWith('https://'));
    if (https && mounted) {
      _awaitingWalletReturn = true;
      await WalletPayWebViewScreen.openSheet(
        context,
        payUrl: web,
        title: title,
      );
      await _pollAfterWalletBrowser();
      return;
    }

    var opened = false;
    if (appLink != null) {
      opened = await _launchExternal(appLink);
    }
    if (opened) {
      _awaitingWalletReturn = true;
      return;
    }
    if (!mounted) return;
    showLaniToast(
      context,
      title: s.tr('fib_app_unavailable'),
    );
  }

  Future<void> _openPayUrl() async {
    if (_cancelling || _isQiInAppCard) return;
    setState(() => _opening = true);
    try {
      final s = ref.read(stringsProvider);
      final title = s.tr('pay_with_provider', {'provider': _providerShort});

      // Legacy Qi hosted URL only if checkout did not use in-app card mode.
      if (_isQi) {
        final web = _payUrl;
        if (web != null &&
            (web.startsWith('http://') || web.startsWith('https://')) &&
            mounted) {
          _awaitingWalletReturn = true;
          await WalletPayWebViewScreen.open(
            context,
            payUrl: web,
            title: title,
          );
          await _pollAfterWalletBrowser();
        }
        return;
      }

      if (_isFib) {
        await _openFib();
        return;
      }

      final web = _payUrl;
      final appLink = _walletAppLink;
      if (web == null && appLink == null) return;
      final https = web != null &&
          (web.startsWith('http://') || web.startsWith('https://'));

      if (appLink != null) {
        _awaitingWalletReturn = true;
        final ok = await _launchExternal(appLink);
        if (!ok && https && web != null && mounted) {
          _awaitingWalletReturn = true;
          await _launchExternal(web);
        }
        return;
      }

      if (https && web != null) {
        _awaitingWalletReturn = true;
        if (mounted) {
          await WalletPayWebViewScreen.open(
            context,
            payUrl: web,
            title: title,
          );
          await _pollAfterWalletBrowser();
        }
        return;
      }

      if (web != null) {
        _awaitingWalletReturn = true;
        await _launchExternal(web);
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  void _formatPan(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    final buf = StringBuffer();
    for (var i = 0; i < digits.length && i < 19; i++) {
      if (i > 0 && i % 4 == 0) buf.write(' ');
      buf.write(digits[i]);
    }
    final next = buf.toString();
    if (next == _panCtrl.text) return;
    _panCtrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
  }

  void _formatExpiry(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    var out = digits;
    if (digits.length >= 3) {
      out = '${digits.substring(0, 2)}/${digits.substring(2, digits.length.clamp(2, 4))}';
    } else if (digits.isNotEmpty) {
      out = digits;
    }
    if (out.length > 5) out = out.substring(0, 5);
    if (out == _expiryCtrl.text) return;
    _expiryCtrl.value = TextEditingValue(
      text: out,
      selection: TextSelection.collapsed(offset: out.length),
    );
  }

  bool _luhnOk(String pan) {
    var sum = 0;
    var alt = false;
    for (var i = pan.length - 1; i >= 0; i--) {
      var n = pan.codeUnitAt(i) - 48;
      if (n < 0 || n > 9) return false;
      if (alt) {
        n *= 2;
        if (n > 9) n -= 9;
      }
      sum += n;
      alt = !alt;
    }
    return sum % 10 == 0;
  }

  /// Localize payment/card errors and show as top-center toast (same as app-wide).
  Future<void> _alertPaymentError(String message) async {
    if (!mounted) return;
    final msg = message.trim();
    if (msg.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    showLaniErrorToast(context, msg);
  }

  String _qiErr(AsyncValue<AppStrings> s, String key, String fallback) {
    final v = s.tr(key);
    if (v != key) return v;
    return s.softMin(key, fallback);
  }

  /// Field-level validation — returns a localized message, never English hardcode.
  String? _validateQiCard(AsyncValue<AppStrings> s) {
    final holder = _holderCtrl.text.trim();
    final pan = _panCtrl.text.replaceAll(RegExp(r'\D'), '');
    final cvc = _cvcCtrl.text.replaceAll(RegExp(r'\D'), '');
    final exp = _expiryCtrl.text.replaceAll(RegExp(r'\D'), '');

    if (holder.length < 2) {
      return _qiErr(s, 'err_qi_card_holder', 'Enter the cardholder name.');
    }
    if (pan.length < 13 || pan.length > 19 || !_luhnOk(pan)) {
      return _qiErr(s, 'err_qi_card_number', 'Enter a valid card number.');
    }
    if (cvc.length < 3 || cvc.length > 4) {
      return _qiErr(s, 'err_qi_card_cvc', 'Enter a valid CVC.');
    }
    if (exp.length != 4) {
      return _qiErr(s, 'err_qi_card_expiry', 'Enter a valid expiry (MM/YY).');
    }
    final mm = int.tryParse(exp.substring(0, 2)) ?? 0;
    if (mm < 1 || mm > 12) {
      return _qiErr(s, 'err_qi_card_expiry', 'Enter a valid expiry (MM/YY).');
    }
    return null;
  }

  Future<void> _chargeQiCard() async {
    if (_cancelling || _charging) return;
    final s = ref.read(stringsProvider);
    final localErr = _validateQiCard(s);
    if (localErr != null) {
      await _alertPaymentError(localErr);
      return;
    }
    setState(() {
      _charging = true;
      _chargeStarted = true;
      _pollError = false;
    });
    try {
      final data = await ref.read(cartServiceProvider).qiChargeCard(
            orderId: widget.orderId,
            cardHolder: _holderCtrl.text,
            pan: _panCtrl.text,
            expiry: _expiryCtrl.text,
            cvc: _cvcCtrl.text,
          );
      final ps = '${data['paymentStatus'] ?? ''}'.toUpperCase();
      if (!mounted) return;
      if (ps == 'PAID') {
        _timer?.cancel();
        if (_rememberCard) {
          await _cardStore.save(
            holder: _holderCtrl.text,
            pan: _panCtrl.text,
            expiry: _expiryCtrl.text,
          );
        } else {
          await _cardStore.clear();
        }
        // Offer OS autofill save (Google / Samsung Password Manager).
        TextInput.finishAutofillContext(shouldSave: true);
        _holderCtrl.clear();
        _panCtrl.clear();
        _expiryCtrl.clear();
        _cvcCtrl.clear();
        await ref.read(cartProvider.notifier).refresh(showLoading: false);
        if (mounted) Navigator.pop(context, 'PAID');
        return;
      }
      await _alertPaymentError(
        _qiErr(
          s,
          'err_qi_card_declined',
          'Card was declined. Check details or try another card.',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final strings = s.maybeWhen(data: (v) => v, orElse: () => null);
      await _alertPaymentError(ApiErrors.message(e, strings));
    } finally {
      if (mounted) setState(() => _charging = false);
    }
  }

  Future<void> _cancelAndRechoose() async {
    if (_cancelling) return;
    final s = ref.read(stringsProvider);
    try {
      setState(() {
        _cancelling = true;
        _opening = false;
      });
      _timer?.cancel();
      _awaitingWalletReturn = false;
      FocusManager.instance.primaryFocus?.unfocus();
      if (widget.cancelUnpaid != null) {
        await widget.cancelUnpaid!(
          widget.orderId,
          reason: 'Buyer cancelled unpaid payment to change method',
        );
      } else {
        await ref.read(cartServiceProvider).cancelOrder(
              widget.orderId,
              reason:
                  'Buyer cancelled unpaid checkout to change payment method',
            );
      }
      if (mounted) Navigator.pop(context, 'CANCEL_RECHOOSE');
    } catch (e) {
      if (!mounted) return;
      await _alertPaymentError(ApiErrors.message(e, s.valueOrNull));
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  String _clipboardPayload(String code) {
    return code.trim();
  }

  Future<void> _copyReadableCode(String code) async {
    final payload = _clipboardPayload(code);
    await Clipboard.setData(ClipboardData(text: payload));
    await HapticFeedback.lightImpact();
    if (!mounted) return;
    setState(() => _copied = true);
    final s = ref.read(stringsProvider);
    showLaniToast(context, title: s.tr('payment_code_copied'));
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Widget? _qrImage({double size = 188}) {
    final raw = widget.payment['qrCode']?.toString();
    if (raw == null || raw.isEmpty) return null;
    try {
      final b64 = raw.contains(',') ? raw.split(',').last : raw;
      final bytes = base64Decode(b64);
      return Image.memory(
        bytes,
        width: size,
        height: size,
        fit: BoxFit.contain,
        gaplessPlayback: true,
      );
    } catch (_) {
      return null;
    }
  }

  bool get _canPay => _payUrl != null || _qrImage() != null;

  bool get _isDemoCheckout {
    final url = _payUrl?.toLowerCase() ?? '';
    return url.contains('/api/payments/demo/');
  }

  String? _sandboxHint(AsyncValue<AppStrings> s) {
    if (_isDemoCheckout) return s.tr('pay_demo_sandbox_hint');
    switch (_provider) {
      case 'QI':
        return s.tr('pay_qi_sandbox_hint');
      case 'FIB':
        return s.tr('pay_fib_sandbox_hint');
      case 'FASTPAY':
        return s.tr('pay_fastpay_sandbox_hint');
      case 'ASIAPAY':
        return s.tr('pay_asiapay_sandbox_hint');
      default:
        return null;
    }
  }

  String _statusLabel(AsyncValue<AppStrings> s) {
    return s.maybeWhen(
      data: (strings) => OrderLabels.paymentStatus(strings, _status),
      orElse: () => OrderLabels.paymentStatus(null, _status),
    );
  }

  String _waitingCopy(AsyncValue<AppStrings> s) {
    if (_isQiInAppCard) {
      return s.softMin(
        'payment_waiting_qi_card',
        'Securely enter your card details below. Payment is handled in the app — we never store your card.',
      );
    }
    if (_isFib) {
      // Prefer QR/code guidance when we cannot deep-link into FIB Personal.
      if (_walletAppLink == null && _qrImage() != null) {
        return s.tr('payment_waiting_fib_qr');
      }
      return s.tr('payment_waiting_fib');
    }
    return s.tr('payment_waiting');
  }

  Widget _qiCardForm(AsyncValue<AppStrings> s) {
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            s.softMin(
              'qi_card_section',
              'Securely enter your card information to proceed with payment.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.45,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 14),
          LaniTextField(
            label: s.softMin('qi_card_holder', 'Cardholder name'),
            hint: s.softMin('qi_card_holder_hint', 'Enter the holder name'),
            controller: _holderCtrl,
            keyboardType: TextInputType.name,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.creditCardName],
            enabled: !_charging && !_cancelling,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          LaniTextField(
            label: s.softMin('qi_card_number', 'Card number'),
            hint: '0000 0000 0000 0000',
            controller: _panCtrl,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.creditCardNumber],
            enabled: !_charging && !_cancelling,
            onChanged: (v) {
              _formatPan(v);
              setState(() {});
            },
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: LaniTextField(
                  label: s.softMin('qi_card_cvc', 'CVC'),
                  hint: '000',
                  controller: _cvcCtrl,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.creditCardSecurityCode],
                  obscure: true,
                  enabled: !_charging && !_cancelling,
                  onChanged: (v) {
                    final d = v.replaceAll(RegExp(r'\D'), '');
                    final clipped = d.length > 4 ? d.substring(0, 4) : d;
                    if (clipped != _cvcCtrl.text) {
                      _cvcCtrl.value = TextEditingValue(
                        text: clipped,
                        selection:
                            TextSelection.collapsed(offset: clipped.length),
                      );
                    }
                    setState(() {});
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: LaniTextField(
                  label: s.softMin('qi_card_expire', 'Card expire'),
                  hint: 'MM/YY',
                  controller: _expiryCtrl,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [
                    AutofillHints.creditCardExpirationDate,
                  ],
                  enabled: !_charging && !_cancelling,
                  onChanged: (v) {
                    _formatExpiry(v);
                    setState(() {});
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          LaniSwitchTile(
            title: s.softMin(
              'qi_save_card',
              'Save card on this device for next time',
            ),
            value: _rememberCard,
            enabled: !_charging && !_cancelling,
            onChange: (v) async {
              setState(() => _rememberCard = v);
              await _cardStore.setRemember(v);
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                FLucideIcons.shieldCheck,
                size: 16,
                color: LaniColors.success.withValues(alpha: 0.9),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.softMin(
                    'qi_card_secure_note',
                    'All payment data is transmitted securely. CVC is never saved.',
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _codeBlock(AsyncValue<AppStrings> s, String code) {
    return LaniBuyerPanel(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 10, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.tr('payment_code_label'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 6),
                SelectableText(
                  code,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    letterSpacing: 0.8,
                    color: Theme.of(context).colorScheme.onSurface,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          LaniSpringTap(
            onTap: () => _copyReadableCode(code),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _copied
                    ? LaniColors.success.withValues(alpha: 0.12)
                    : LaniColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                boxShadow: LaniSurfaces.elevationSoft,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _copied ? FLucideIcons.circleCheck : FLucideIcons.copy,
                      size: 18,
                      color: _copied ? LaniColors.success : LaniColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _copied ? s.tr('copied') : s.tr('copy'),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color:
                            _copied ? LaniColors.success : LaniColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final code = _readableCode;
    final qr = _qrImage(size: _isFib ? 196 : 180);
    final canPay = _canPay || _hasPayAction;
    final hint = _sandboxHint(s);
    final maxH = MediaQuery.sizeOf(context).height;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        unawaited(_cancelAndRechoose());
      },
      child: Builder(
          builder: (context) {
          final kb = MediaQuery.viewInsetsOf(context).bottom;
          final avail = (maxH - kb).clamp(320.0, maxH);
          return SizedBox(
          height: (avail * 0.88).clamp(280.0, avail),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              laniSheetBottomInset(context, breath: 4),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.tr('pay_with_provider', {
                          'provider': _providerShort,
                        }),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                    LaniBarIcon(
                      tooltip: s.tr('payment_cancel_rechoose'),
                      icon: FLucideIcons.x,
                      onTap: _cancelling ? null : _cancelAndRechoose,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const LaniScrollPhysics(),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_provider.isNotEmpty && _provider != 'COD') ...[
                          PaymentProviderLogo(
                            providerId: _provider,
                            size: 44,
                          ),
                          const SizedBox(height: 12),
                        ],
                        PriceText(
                          widget.total,
                          tight: true,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 24,
                            color: Theme.of(context).colorScheme.primary,
                            height: 1.2,
                          ),
                        ),
                        if (widget.shippingIqd > 0) ...[
                          const SizedBox(height: 6),
                          Text(
                            s.tr('payment_includes_shipping', {
                              'amount': Money.formatIqd(widget.shippingIqd),
                            }),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                          if (widget.subtotalIqd != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              '${s.tr('subtotal')}: ${Money.formatIqd(widget.subtotalIqd!)}'
                              ' · ${s.tr('shipping_fee')}: ${Money.formatIqd(widget.shippingIqd)}',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant
                                    .withValues(alpha: 0.9),
                              ),
                            ),
                          ],
                        ],
                        const SizedBox(height: 10),
                        if (_isQiInAppCard)
                          _qiCardForm(s)
                        else
                          Text(
                            _waitingCopy(s),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              height: 1.45,
                              fontSize: 13,
                            ),
                          ),
                        if (_pollError) ...[
                          const SizedBox(height: 12),
                          Text(
                            s.tr('payment_status_check_failed'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: LaniColors.danger.withValues(alpha: 0.95),
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                          LaniSpringTap(
                            onTap: () => _poll(),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 8,
                              ),
                              child: Text(
                                s.tr('retry'),
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (!_isQiInAppCard && qr != null) ...[
                          const SizedBox(height: 18),
                          LaniBuyerPanel(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              children: [
                                qr,
                                if (_isFib) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    s.tr('payment_fib_scan_hint'),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12,
                                      height: 1.4,
                                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                        if (!_isQiInAppCard && code != null) ...[
                          const SizedBox(height: 16),
                          _codeBlock(s, code),
                        ],
                        if (hint != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            hint,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (!_isQiInAppCard &&
                            !canPay &&
                            _provider.isNotEmpty &&
                            _provider != 'COD') ...[
                          const SizedBox(height: 12),
                          Text(
                            s.tr('payment_link_missing'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.45,
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Text(
                          s.tr(
                            'payment_status_label',
                            {'status': _statusLabel(s)},
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                if (_isQiInAppCard)
                  LaniPrimaryButton(
                    icon: FLucideIcons.wallet,
                    label: _charging || _cancelling
                        ? s.tr('please_wait')
                        : s.softMin('qi_pay_now', 'Pay'),
                    onPress: (_charging || _cancelling) ? null : _chargeQiCard,
                  )
                else if (_hasPayAction)
                  LaniPrimaryButton(
                    icon: FLucideIcons.wallet,
                    label: _opening || _cancelling
                        ? s.tr('please_wait')
                        : (_isFib
                            ? s.softMin('continue_payment', 'Continue payment')
                            : s.tr('payment_open_again')),
                    onPress: (_opening || _cancelling) ? null : _openPayUrl,
                  ),
                if (_status == 'PENDING') ...[
                  const SizedBox(height: 10),
                  LaniSecondaryButton(
                    label: s.tr('payment_cancel_rechoose'),
                    onPress: (_cancelling || _charging)
                        ? null
                        : _cancelAndRechoose,
                  ),
                ],
                const SizedBox(height: 10),
                LaniSecondaryButton(
                  label: s.tr('pay_later_check_orders'),
                  onPress: (_opening || _cancelling || _charging)
                      ? null
                      : () => Navigator.pop(context, 'DISMISS'),
                ),
              ],
            ),
          ),
        );
          },
        ),
    );
  }
}
