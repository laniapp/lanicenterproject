import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/money/sana_money.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/widgets/payment_provider_logo.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// Professional promote/badge checkout: Lani Bank + wallets + SuperQi card.
Future<bool?> showPromoteCheckoutSheet(
  BuildContext context, {
  required String title,
  required String subtitle,
  required int priceIqd,
  required int walletBalanceIqd,
  required List<Map<String, dynamic>> paymentMethods,
  required Future<Map<String, dynamic>> Function(String paymentMethod) onPay,
  required Future<Map<String, dynamic>> Function(String purchaseId) onPoll,
  required Future<Map<String, dynamic>> Function({
    required String purchaseId,
    required String cardHolder,
    required String pan,
    required String expiry,
    required String cvc,
  }) onQiCharge,
}) {
  return showLaniSheet<bool>(
    context: context,
    useSafeArea: true,
    framed: false,
    barrierDismissible: false,
    dragDismissible: false,
    mainAxisMaxRatio: 0.92,
    builder: (_) => _PromoteCheckoutSheet(
      title: title,
      subtitle: subtitle,
      priceIqd: priceIqd,
      walletBalanceIqd: walletBalanceIqd,
      paymentMethods: paymentMethods,
      onPay: onPay,
      onPoll: onPoll,
      onQiCharge: onQiCharge,
    ),
  );
}

class _PromoteCheckoutSheet extends ConsumerStatefulWidget {
  const _PromoteCheckoutSheet({
    required this.title,
    required this.subtitle,
    required this.priceIqd,
    required this.walletBalanceIqd,
    required this.paymentMethods,
    required this.onPay,
    required this.onPoll,
    required this.onQiCharge,
  });

  final String title;
  final String subtitle;
  final int priceIqd;
  final int walletBalanceIqd;
  final List<Map<String, dynamic>> paymentMethods;
  final Future<Map<String, dynamic>> Function(String paymentMethod) onPay;
  final Future<Map<String, dynamic>> Function(String purchaseId) onPoll;
  final Future<Map<String, dynamic>> Function({
    required String purchaseId,
    required String cardHolder,
    required String pan,
    required String expiry,
    required String cvc,
  }) onQiCharge;

  @override
  ConsumerState<_PromoteCheckoutSheet> createState() =>
      _PromoteCheckoutSheetState();
}

class _PromoteCheckoutSheetState extends ConsumerState<_PromoteCheckoutSheet> {
  late String _method;
  var _busy = false;
  var _phase = _CheckoutPhase.pick;
  String? _purchaseId;
  Map<String, dynamic>? _payment;
  Timer? _poll;
  String _status = 'PENDING';

  final _holderCtrl = TextEditingController();
  final _panCtrl = TextEditingController();
  final _cvcCtrl = TextEditingController();
  final _expiryCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final methods = widget.paymentMethods;
    final walletOk = widget.walletBalanceIqd >= widget.priceIqd;
    _method = walletOk
        ? 'WALLET'
        : (methods
            .map((m) => '${m['id']}'.toUpperCase())
            .firstWhere((id) => id != 'WALLET', orElse: () => 'WALLET'));
    if (methods.isNotEmpty &&
        !methods.any((m) => '${m['id']}'.toUpperCase() == _method)) {
      _method = '${methods.first['id']}'.toUpperCase();
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _holderCtrl.dispose();
    _panCtrl.dispose();
    _cvcCtrl.dispose();
    _expiryCtrl.dispose();
    super.dispose();
  }

  Color _tone(String id) {
    return switch (id.toUpperCase()) {
      'WALLET' => LaniColors.primarySoft,
      'FIB' => const Color(0xFFF0FDFA),
      'FASTPAY' => const Color(0xFFFFF5F7),
      'ZAIN' => const Color(0xFFFFFBEB),
      'QI' => const Color(0xFF111111),
      'ASIAPAY' => const Color(0xFFEFF6FF),
      _ => LaniOcean.surface2,
    };
  }

  Color _borderTone(String id, bool selected) {
    if (!selected) return LaniOcean.line;
    return switch (id.toUpperCase()) {
      'WALLET' => LaniColors.primary,
      'FIB' => const Color(0xFF0D9488),
      'FASTPAY' => const Color(0xFFE11D48),
      'ZAIN' => const Color(0xFF854D0E),
      'QI' => const Color(0xFF525252),
      'ASIAPAY' => const Color(0xFF2563EB),
      _ => LaniColors.primary,
    };
  }

  IconData _fallbackIcon(String id) {
    return switch (id.toUpperCase()) {
      'WALLET' => FLucideIcons.landmark,
      'FIB' => FLucideIcons.building2,
      'FASTPAY' => FLucideIcons.zap,
      'ZAIN' => FLucideIcons.smartphone,
      'QI' => FLucideIcons.creditCard,
      'ASIAPAY' => FLucideIcons.globe,
      _ => FLucideIcons.banknote,
    };
  }

  String _labelFor(
    Map<String, dynamic> m,
    String Function(String key, [Map<String, String>? vars]) tr,
  ) {
    final id = '${m['id']}'.toUpperCase();
    if (id == 'WALLET') return tr('pay_with_lani_bank');
    if (id == 'QI') return tr('pay_qi');
    if (id == 'FIB') return tr('pay_fib');
    if (id == 'FASTPAY') return tr('pay_fastpay');
    if (id == 'ZAIN') return tr('pay_zain');
    if (id == 'ASIAPAY') return tr('pay_asiapay');
    final label = '${m['label'] ?? id}'.trim();
    return label.isEmpty ? id : label;
  }

  String _subtitleFor(
    String id,
    String Function(String key, [Map<String, String>? vars]) tr,
  ) {
    return switch (id.toUpperCase()) {
      'WALLET' => SanaMoney.formatIqd(widget.walletBalanceIqd),
      'QI' => tr('pay_qi_desc'),
      'FIB' => tr('payment_wallet_desc'),
      'FASTPAY' => tr('payment_wallet_desc'),
      'ZAIN' => tr('payment_wallet_desc'),
      'ASIAPAY' => tr('pay_asiapay_desc'),
      _ => tr('payment_wallet_desc'),
    };
  }

  void _formatPan(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    final clipped = digits.length > 19 ? digits.substring(0, 19) : digits;
    final buf = StringBuffer();
    for (var i = 0; i < clipped.length; i++) {
      if (i > 0 && i % 4 == 0) buf.write(' ');
      buf.write(clipped[i]);
    }
    final next = buf.toString();
    if (next != _panCtrl.text) {
      _panCtrl.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    }
  }

  void _formatExpiry(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    final clipped = digits.length > 4 ? digits.substring(0, 4) : digits;
    var next = clipped;
    if (clipped.length >= 3) {
      next = '${clipped.substring(0, 2)}/${clipped.substring(2)}';
    }
    if (next != _expiryCtrl.text) {
      _expiryCtrl.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final strings = ref.read(stringsProvider);
    if (_method == 'WALLET' && widget.walletBalanceIqd < widget.priceIqd) {
      ApiErrors.showMessage(context, strings.tr('promote_insufficient_wallet'));
      return;
    }
    setState(() => _busy = true);
    LaniMotion.mediumHaptic();
    try {
      final res = await widget.onPay(_method);
      final purchase = Map<String, dynamic>.from(
        (res['purchase'] as Map?) ?? const {},
      );
      final payment = res['payment'] is Map
          ? Map<String, dynamic>.from(res['payment'] as Map)
          : (purchase['payment'] is Map
              ? Map<String, dynamic>.from(purchase['payment'] as Map)
              : null);
      final status = '${purchase['paymentStatus'] ?? res['ok']}'.toUpperCase();
      final id = '${purchase['id'] ?? ''}'.trim();
      final mode = '${payment?['mode'] ?? ''}'.toUpperCase();

      if (_method == 'WALLET' || status == 'PAID') {
        if (!mounted) return;
        Navigator.pop(context, true);
        return;
      }

      if (_method == 'QI' && (mode == 'IN_APP_CARD' || payment == null)) {
        setState(() {
          _phase = _CheckoutPhase.qiCard;
          _purchaseId = id;
          _payment = payment;
          _status = 'PENDING';
          _busy = false;
        });
        return;
      }

      if (payment == null) {
        if (!mounted) return;
        Navigator.pop(context, true);
        return;
      }

      setState(() {
        _phase = _CheckoutPhase.pay;
        _purchaseId = id;
        _payment = payment;
        _status = 'PENDING';
        _busy = false;
      });
      _startPoll();
      final payUrl =
          '${payment['payUrl'] ?? payment['personalAppLink'] ?? ''}'.trim();
      if (payUrl.isNotEmpty) {
        final uri = Uri.tryParse(payUrl);
        if (uri != null) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ApiErrors.showSnack(context, ref, e);
      }
    }
  }

  Future<void> _submitQiCard() async {
    if (_busy) return;
    final id = _purchaseId;
    if (id == null || id.isEmpty) return;
    setState(() => _busy = true);
    LaniMotion.mediumHaptic();
    try {
      final res = await widget.onQiCharge(
        purchaseId: id,
        cardHolder: _holderCtrl.text,
        pan: _panCtrl.text,
        expiry: _expiryCtrl.text,
        cvc: _cvcCtrl.text,
      );
      final st = '${res['paymentStatus'] ?? ''}'.toUpperCase();
      if (!mounted) return;
      if (st == 'PAID') {
        Navigator.pop(context, true);
        return;
      }
      setState(() {
        _busy = false;
        _status = st.isEmpty ? 'PENDING' : st;
      });
      ApiErrors.showMessage(
        context,
        ref.read(stringsProvider).tr('promote_payment_failed'),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ApiErrors.showSnack(context, ref, e);
      }
    }
  }

  void _startPoll() {
    _poll?.cancel();
    final id = _purchaseId;
    if (id == null || id.isEmpty) return;
    _poll = Timer.periodic(const Duration(seconds: 3), (_) async {
      try {
        final row = await widget.onPoll(id);
        final st = '${row['paymentStatus'] ?? ''}'.toUpperCase();
        if (!mounted) return;
        setState(() => _status = st);
        if (st == 'PAID') {
          _poll?.cancel();
          LaniMotion.mediumHaptic();
          Navigator.pop(context, true);
        } else if (st == 'FAILED' || st == 'EXPIRED' || st == 'CANCELLED') {
          _poll?.cancel();
          setState(() => _phase = _CheckoutPhase.pick);
          final strings = ref.read(stringsProvider);
          ApiErrors.showMessage(
            context,
            strings.tr('promote_payment_failed'),
          );
        }
      } catch (_) {
        /* keep polling */
      }
    });
  }

  Widget _methodCard({
    required Map<String, dynamic> m,
    required String Function(String key, [Map<String, String>? vars]) tr,
  }) {
    final id = '${m['id']}'.toUpperCase();
    final selected = _method == id;
    final walletShort =
        id == 'WALLET' && widget.walletBalanceIqd < widget.priceIqd;
    final dark = id == 'QI';
    final tone = _tone(id);
    final border = _borderTone(id, selected && !walletShort);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Opacity(
        opacity: walletShort ? 0.55 : 1,
        child: LaniSpringTap(
          enabled: !walletShort,
          onTap: walletShort
              ? null
              : () {
                  LaniMotion.lightHaptic();
                  setState(() => _method = id);
                },
          child: AnimatedContainer(
            duration: LaniMotion.fast,
            curve: LaniMotion.easeOut,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            decoration: BoxDecoration(
              color: tone,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: border, width: selected ? 2 : 1),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: border.withValues(alpha: 0.18),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      selected
                          ? FLucideIcons.circleCheck
                          : FLucideIcons.circle,
                      size: 22,
                      color: dark
                          ? (selected ? Colors.white : Colors.white54)
                          : (selected
                              ? border
                              : LaniOcean.mutedSoft),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _labelFor(m, tr),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15.5,
                              color: dark ? Colors.white : LaniOcean.ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            walletShort
                                ? tr('promote_insufficient_wallet')
                                : _subtitleFor(id, tr),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.35,
                              color: dark
                                  ? Colors.white70
                                  : LaniOcean.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    PaymentProviderLogo(
                      providerId: id,
                      size: 52,
                      fallbackIcon: _fallbackIcon(id),
                    ),
                  ],
                ),
                if (id == 'QI') ...[
                  const SizedBox(height: 10),
                  Text(
                    tr('powered_by_superqi'),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                      color: dark ? Colors.white60 : LaniOcean.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _qiCardForm(
    String Function(String key, [Map<String, String>? vars]) tr,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PaymentProviderLogo(providerId: 'QI', size: 48),
        const SizedBox(height: 10),
        Text(
          tr('powered_by_superqi'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: LaniOcean.muted,
            fontSize: 12.5,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          tr('payment_waiting_qi_card'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: LaniOcean.muted,
            height: 1.45,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 14),
        LaniTextField(
          label: tr('qi_card_holder'),
          hint: tr('qi_card_holder_hint'),
          controller: _holderCtrl,
          keyboardType: TextInputType.name,
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.words,
          enabled: !_busy,
        ),
        const SizedBox(height: 12),
        LaniTextField(
          label: tr('qi_card_number'),
          hint: '0000 0000 0000 0000',
          controller: _panCtrl,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          enabled: !_busy,
          onChanged: _formatPan,
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: LaniTextField(
                label: tr('qi_card_cvc'),
                hint: '000',
                controller: _cvcCtrl,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                obscure: true,
                enabled: !_busy,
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
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: LaniTextField(
                label: tr('qi_card_expire'),
                hint: 'MM/YY',
                controller: _expiryCtrl,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                enabled: !_busy,
                onChanged: _formatExpiry,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        LaniPrimaryButton(
          label: _busy ? tr('loading') : tr('promote_pay_now'),
          onPress: _busy ? null : _submitQiCard,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final tr = strings.tr;
    final methods = widget.paymentMethods;
    final qr = '${_payment?['qrCode'] ?? ''}'.trim();
    final payUrl =
        '${_payment?['payUrl'] ?? _payment?['personalAppLink'] ?? ''}'.trim();
    final code = '${_payment?['readableCode'] ?? ''}'.trim();

    return LaniSheetFrame(
      title: tr('promote_checkout_title'),
      expandBody: false,
      onClose: _busy
          ? null
          : () {
              _poll?.cancel();
              Navigator.pop(context, false);
            },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaniFadeRise(
            child: LaniPanel(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: LaniOcean.ink,
                    ),
                  ),
                  if (widget.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      widget.subtitle,
                      style: const TextStyle(
                        color: LaniOcean.muted,
                        fontSize: 13,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        tr('promote_price'),
                        style: const TextStyle(color: LaniOcean.muted),
                      ),
                      const Spacer(),
                      Text(
                        SanaMoney.formatIqd(widget.priceIqd),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: LaniColors.primary,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        tr('wallet_balance'),
                        style: const TextStyle(
                          color: LaniOcean.muted,
                          fontSize: 13,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        SanaMoney.formatIqd(widget.walletBalanceIqd),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: LaniOcean.ink,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_phase == _CheckoutPhase.pick) ...[
            Text(
              tr('promote_pay_with'),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: LaniOcean.ink,
              ),
            ),
            const SizedBox(height: 10),
            for (final m in methods) _methodCard(m: m, tr: tr),
            const SizedBox(height: 4),
            Text(
              tr('promote_pay_methods_hint'),
              style: const TextStyle(
                color: LaniOcean.muted,
                fontSize: 12,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 14),
            LaniPrimaryButton(
              label: _busy ? tr('loading') : tr('promote_pay_now'),
              onPress: _busy ? null : _submit,
            ),
          ] else if (_phase == _CheckoutPhase.qiCard) ...[
            LaniPanel(
              padding: const EdgeInsets.all(16),
              child: _qiCardForm(tr),
            ),
          ] else ...[
            LaniPanel(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  if (_method.isNotEmpty)
                    PaymentProviderLogo(
                      providerId: _method,
                      size: 44,
                      fallbackIcon: _fallbackIcon(_method),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    tr('promote_awaiting_payment'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: LaniOcean.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _status,
                    style: TextStyle(
                      color: LaniColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (qr.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    QrImageView(
                      data: qr,
                      size: 160,
                      backgroundColor: Colors.white,
                    ),
                  ],
                  if (code.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    LaniSpringTap(
                      onTap: () async {
                        await Clipboard.setData(ClipboardData(text: code));
                        LaniMotion.lightHaptic();
                      },
                      child: Text(
                        code,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                  ],
                  if (payUrl.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    LaniOutlineButton(
                      label: tr('promote_open_wallet'),
                      onPress: () async {
                        final uri = Uri.tryParse(payUrl);
                        if (uri != null) {
                          await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          );
                        }
                      },
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    tr('promote_payment_hint'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: LaniOcean.muted,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

enum _CheckoutPhase { pick, pay, qiCard }
