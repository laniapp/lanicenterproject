// File: lib/screens/checkout_screen.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/governorates.dart';
import 'package:lanicenter/core/utils/input_validators.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/l10n/localized_text.dart';
import 'package:lanicenter/models/cart_models.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/providers/connectivity_provider.dart';
import 'package:lanicenter/services/address_service.dart';
import 'package:lanicenter/services/marketplace_api.dart';
import 'package:lanicenter/services/payment_prefs.dart';
import 'package:lanicenter/services/funnel_analytics.dart';
import 'package:lanicenter/widgets/profile/subscription_card.dart';
import 'package:lanicenter/services/telemetry.dart';
import 'package:lanicenter/widgets/app_network_image.dart';
import 'package:lanicenter/widgets/intl_phone_field.dart';

import 'package:lanicenter/widgets/payment_pending_sheet.dart';
import 'package:lanicenter/widgets/payment_provider_logo.dart';
import 'package:lanicenter/widgets/price_text.dart';
import 'package:lanicenter/widgets/lani_buyer_panel.dart';
import 'package:lani_map/lani_map.dart';

part 'checkout_widgets.dart';

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  final _page = PageController();
  final _name = TextEditingController();
  final _phone = IntlPhoneController();
  final _gov = TextEditingController();
  final _district = TextEditingController();
  final _landmark = TextEditingController();
  final _coupon = TextEditingController();
  String? _phoneError;

  AddressService get _addressSvc => AddressService(ref.read(apiClientProvider));
  final _paymentPrefs = PaymentPrefs();

  int _step = 0;
  bool _busy = false;
  bool _saveAddress = true;
  bool _savePaymentMethod = true;
  bool _couponBusy = false;
  String _paymentMethod = 'FIB';
  String? _couponError;
  Map<String, dynamic>? _couponQuote;
  /// Preview from POST /shipping-quote (summed per seller). Null until quoted.
  double? _shippingIqd;
  bool _shippingFree = false;
  bool _shippingQuoteBusy = false;
  // Wallet methods only — COD removed from buyer checkout.
  List<Map<String, dynamic>> _methods = const [];
  bool _methodsLoadFailed = false;
  List<SavedAddress> _saved = const [];
  String? _selectedAddressId;
  double? _latitude;
  double? _longitude;

  static const _stepKeys = [
    'checkout_step_address',
    'checkout_step_summary',
    'checkout_step_payment',
  ];

  @override
  void initState() {
    super.initState();
    _phone.lockIraq();
    // Clear cart / PDP toasts so they don't stick over checkout (video).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      dismissAllLaniToasts();
      unawaited(FunnelAnalytics.instance.checkoutStart());
    });
    final buyer = ref.read(authProvider).buyer;
    if (buyer != null) {
      _name.text = buyer.name;
      _phone.setFull(buyer.phone ?? '');
    }
    _loadMethods();
    _loadAddresses();
    _loadPaymentPrefs();
  }

  Future<void> _loadPaymentPrefs() async {
    try {
      final remember = await _paymentPrefs.rememberPayment;
      if (!mounted) return;
      setState(() => _savePaymentMethod = remember);
    } catch (e, st) {
      debugPrint('[checkout] loadPaymentPrefs failed: $e\n$st');
    }
  }

  Future<void> _applySavedPaymentMethod(List<Map<String, dynamic>> methods) async {
    try {
      final saved = await _paymentPrefs.loadPreferredMethod();
      if (saved == null || !mounted) return;
      if (saved == 'COD') {
        await _paymentPrefs.clearPreferredMethod();
        return;
      }
      if (methods.any((m) => '${m['id']}' == saved)) {
        setState(() => _paymentMethod = saved);
      }
    } catch (e, st) {
      debugPrint('[checkout] applySavedPaymentMethod failed: $e\n$st');
    }
  }

  Future<void> _persistPaymentMethod(String methodId) async {
    if (!_savePaymentMethod) {
      await _paymentPrefs.setRememberPayment(false);
      await _paymentPrefs.clearPreferredMethod();
      return;
    }
    await _paymentPrefs.setRememberPayment(true);
    await _paymentPrefs.savePreferredMethod(methodId);
  }

  Future<void> _loadAddresses() async {
    try {
      final list = await _addressSvc
          .load()
          .timeout(const Duration(seconds: 8), onTimeout: () => const []);
      if (!mounted) return;
      setState(() {
        _saved = list;
        if (list.isNotEmpty && _name.text.trim().isEmpty) {
          _applyAddress(list.first);
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _saved = const []);
    }
  }

  void _applyAddress(SavedAddress a) {
    final lang = ref.read(localeProvider);
    _selectedAddressId = a.id.trim().isEmpty ? null : a.id;
    _name.text = a.fullName;
    _phone.setFull(a.phone);
    _gov.text = localizeGovernorate(a.governorate, lang);
    _district.text = a.district;
    _landmark.text = a.landmark;
    _latitude = a.latitude;
    _longitude = a.longitude;
  }

  Future<void> _loadMethods() async {
    try {
      final raw = await ref
          .read(cartServiceProvider)
          .fetchPaymentMethods()
          .timeout(const Duration(seconds: 8), onTimeout: () => const []);
      if (!mounted) return;
      // Buyer checkout is wallet-only (no cash on delivery).
      final list = raw
          .where((m) => '${m['id'] ?? ''}'.toUpperCase() != 'COD')
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
      if (list.isEmpty) {
        setState(() => _methodsLoadFailed = true);
        return;
      }
      final strings = ref.read(stringsProvider);
      list.insert(0, {
        'id': 'WALLET',
        'label': strings.tr('pay_with_wallet'),
      });
      setState(() {
        _methodsLoadFailed = false;
        _methods = list;
        if (!_methods.any((m) => m['id'] == _paymentMethod)) {
          _paymentMethod = '${list.first['id'] ?? 'FIB'}';
        }
      });
      await _applySavedPaymentMethod(list);
    } catch (_) {
      if (!mounted) return;
      setState(() => _methodsLoadFailed = true);
      final s = ref.read(stringsProvider);
      showLaniErrorToast(context, s.tr('payment_methods_load_failed'));
    }
  }

  @override
  void dispose() {
    _page.dispose();
    _name.dispose();
    _phone.dispose();
    _gov.dispose();
    _district.dispose();
    _landmark.dispose();
    _coupon.dispose();
    super.dispose();
  }

  Future<void> _applyCoupon() async {
    final code = _coupon.text.trim();
    if (code.isEmpty) {
      setState(() {
        _couponQuote = null;
        _couponError = null;
      });
      return;
    }
    setState(() {
      _couponBusy = true;
      _couponError = null;
    });
    HapticFeedback.selectionClick();
    final s = ref.read(stringsProvider);
    try {
      final quote = await ref.read(cartServiceProvider).previewCoupon(code);
      if (!mounted) return;
      setState(() {
        _couponQuote = quote;
        _couponBusy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _couponQuote = null;
        _couponBusy = false;
        _couponError = ApiErrors.message(e, s.valueOrNull);
      });
    }
  }

  String _methodLabel(AppStrings? app, Map<String, dynamic> m) {
    final id = '${m['id'] ?? ''}';
    switch (id) {
      case 'COD':
        return app?.t('payment_cod') ?? 'COD';
      case 'FIB':
        return app?.t('pay_fib') ?? 'FIB';
      case 'FASTPAY':
        return app?.t('pay_fastpay') ?? 'FastPay';
      case 'ZAIN':
        return app?.t('pay_zain') ?? 'ZainCash';
      case 'QI':
        return app?.t('pay_qi') ?? 'SuperQi';
      case 'ASIAPAY':
        return app?.t('pay_asiapay') ?? 'AsiaPay';
      default:
        return m['label']?.toString() ?? id;
    }
  }

  /// Iraq mobiles only (`07…` / `+9647…`).
  String? _validatePhoneMessage(AsyncValue<AppStrings> s) {
    return InputValidators.iraqPhone(
      _phone.fullDigits,
      s.tr('validation_phone'),
    );
  }

  bool _validateAddressFields() {
    return _name.text.trim().length >= 2 &&
        _gov.text.trim().isNotEmpty &&
        _district.text.trim().isNotEmpty &&
        _landmark.text.trim().isNotEmpty &&
        _latitude != null &&
        _longitude != null;
  }

  Future<void> _go(int step) async {
    final s = ref.read(stringsProvider);
    final cart = ref.read(cartProvider).valueOrNull;
    if (cart == null || cart.items.isEmpty) {
      if (!mounted) return;
      showLaniErrorToast(context, s.tr('cart_empty'));
      return;
    }
    // Address is step 0 — validate before entering Summary (1).
    if (step == 1) {
      final s = ref.read(stringsProvider);
      final phoneErr = _validatePhoneMessage(s);
      if (phoneErr != null) {
        setState(() => _phoneError = phoneErr);
        return;
      }
      if (!_validateAddressFields()) {
        final missingPin = _latitude == null || _longitude == null;
        showLaniErrorToast(
          context,
          missingPin ? s.tr('map_pin_required') : s.tr('required'),
        );
        return;
      }
      if (_phoneError != null) setState(() => _phoneError = null);
      await _refreshShippingQuote();
    }
    // Stock check before Payment (last step).
    if (step == 2) {
      final ok = await _checkStock();
      if (!ok) return;
    }
    setState(() => _step = step);
    if (!_page.hasClients) return;
    await _page.animateToPage(
      step,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  /// Sum shipping quotes for each distinct seller (matches server checkout).
  Future<void> _refreshShippingQuote() async {
    final cart = ref.read(cartProvider).valueOrNull;
    final gov = canonicalGovernorate(_gov.text.trim());
    if (cart == null || cart.items.isEmpty || gov.isEmpty) {
      if (mounted) {
        setState(() {
          _shippingIqd = null;
          _shippingFree = false;
        });
      }
      return;
    }
    final plusFree =
        ref.read(membershipPlusProvider).valueOrNull?['active'] == true;
    if (mounted) setState(() => _shippingQuoteBusy = true);
    try {
      final api = MarketplaceApi(ref.read(apiClientProvider).dio);
      final sellers = <String>{};
      for (final line in cart.items) {
        final sid = (line.sellerId ?? line.product.sellerId)?.trim() ?? '';
        if (sid.isNotEmpty) sellers.add(sid);
      }
      // No seller ids → still show platform default so buyer isn't surprised.
      if (sellers.isEmpty) {
        if (mounted) {
          setState(() {
            _shippingIqd = plusFree ? 0 : 5000;
            _shippingFree = plusFree;
            _shippingQuoteBusy = false;
          });
        }
        return;
      }
      var feeSum = 0.0;
      var allFree = true;
      final merchandise = _couponQuote?['totalIqd'] is num
          ? (_couponQuote!['totalIqd'] as num).toDouble()
          : cart.subtotal;
      for (final sid in sellers) {
        final q = await api.shippingQuote(
          sellerId: sid,
          governorate: gov,
          cartTotal: merchandise,
        );
        final fee = (q['feeIqd'] is num)
            ? (q['feeIqd'] as num).toDouble()
            : double.tryParse('${q['feeIqd']}') ?? 5000;
        final free = q['freeShippingApplied'] == true || fee <= 0;
        if (!free) allFree = false;
        feeSum += free ? 0 : fee;
      }
      if (plusFree) {
        feeSum = 0;
        allFree = true;
      }
      if (!mounted) return;
      setState(() {
        _shippingIqd = feeSum;
        _shippingFree = allFree || feeSum <= 0;
        _shippingQuoteBusy = false;
      });
    } catch (e, st) {
      debugPrint('[checkout] shipping quote failed: $e\n$st');
      if (!mounted) return;
      // Match server default so summary never understates FIB.
      setState(() {
        _shippingIqd = plusFree ? 0 : 5000;
        _shippingFree = plusFree;
        _shippingQuoteBusy = false;
      });
    }
  }

  Future<bool> _checkStock() async {
    final s = ref.read(stringsProvider);
    final cart = ref.read(cartProvider).valueOrNull;
    if (cart == null || cart.items.isEmpty) {
      if (!mounted) return false;
      showLaniErrorToast(context, s.tr('cart_empty'));
      return false;
    }
    try {
      for (final line in cart.items) {
        final p = await ref
            .read(catalogServiceProvider)
            .fetchProduct(line.productId);
        final variant = p.findVariant(id: line.variantId);
        final priced = p.pricedFor(variant);
        if (!priced.isAvailable || !priced.inStock) {
          if (!mounted) return false;
          showLaniErrorToast(context, s.tr('err_out_of_stock'));
          return false;
        }
        if (p.tracksInventory) {
          final avail = variant?.availableStock ??
              (priced.inStock ? priced.stockTotal : 0);
          if (avail <= 0) {
            if (!mounted) return false;
            showLaniErrorToast(context, s.tr('err_out_of_stock'));
            return false;
          }
          if (line.quantity > avail) {
            if (!mounted) return false;
            showLaniErrorToast(context, s.tr('err_insufficient_stock'));
            return false;
          }
        }
      }
      return true;
    } catch (_) {
      if (!mounted) return false;
      showLaniErrorToast(context, s.tr('stock_check_failed'));
      return false;
    }
  }

  Future<void> _submit() async {
    final sEarly = ref.read(stringsProvider);
    final cartEarly = ref.read(cartProvider).valueOrNull;
    if (cartEarly == null || cartEarly.items.isEmpty) {
      if (!mounted) return;
      showLaniErrorToast(context, sEarly.tr('cart_empty'));
      return;
    }
    final buyer = ref.read(authProvider).buyer;
    if (buyer == null || !buyer.phoneVerified) {
      if (!mounted) return;
      showLaniErrorToast(context, sEarly.tr('phone_verify_required'));
      context.push('/profile/edit');
      return;
    }
    if (!_validateAddressFields()) {
      await _go(0);
      return;
    }
    final online = ref.read(connectivityOnlineProvider).valueOrNull;
    if (online == false) {
      final s = ref.read(stringsProvider);
      if (!mounted) return;
      showLaniErrorToast(context, s.tr('offline_checkout_blocked'));
      return;
    }
    final phoneDigits = InputValidators.normalizeIraqPhone(_phone.fullDigits);
    final phoneErr = _validatePhoneMessage(ref.read(stringsProvider));
    if (phoneErr != null) {
      setState(() => _phoneError = phoneErr);
      await _go(0);
      return;
    }
    setState(() {
      _busy = true;
      _phoneError = null;
    });
    HapticFeedback.mediumImpact();
    // Snapshot lines so Back/X on the payment sheet can restore the cart
    // and keep the buyer on checkout (rechoose method) instead of dumping
    // them on an empty cart.
    final restoreLines = List<CartLine>.from(cartEarly.items);
    final s = ref.read(stringsProvider);
    try {
      if (_saveAddress) {
        try {
          await _addressSvc.upsert(
            SavedAddress(
              id: _selectedAddressId ?? '',
              fullName: _name.text.trim(),
              phone: phoneDigits,
              governorate: _gov.text.trim(),
              district: _district.text.trim(),
              landmark: _landmark.text.trim(),
              latitude: _latitude,
              longitude: _longitude,
            ),
          );
        } catch (e) {
          // Saving address is best-effort; checkout must still proceed.
          debugPrint('[checkout] save address failed: $e');
          if (mounted) {
            showLaniErrorToast(context, s.tr('address_save_failed'));
          }
        }
      }

      final cartSvc = ref.read(cartServiceProvider);
      // Always collect Qi card inside Lani — no WebView / external browser.
      final result = await cartSvc.checkout(
        customerName: _name.text.trim(),
        phone: phoneDigits,
        governorate: _gov.text.trim(),
        district: _district.text.trim(),
        landmark: _landmark.text.trim(),
        latitude: _latitude,
        longitude: _longitude,
        paymentMethod: _paymentMethod,
        couponCode: _couponQuote != null ? _coupon.text.trim() : null,
        qiInAppCard: _paymentMethod == 'QI',
      );
      // Don't remember the method until payment succeeds — otherwise Back/X
      // after opening FIB locks the next checkout to that wallet.

      final order = result['order'];
      final orderMap = order is Map ? Map<String, dynamic>.from(order) : null;
      final id = orderMap?['id']?.toString() ?? '';
      final total = (orderMap?['total'] is num)
          ? (orderMap!['total'] as num).toDouble()
          : 0.0;
      final shippingPaid = (orderMap?['shippingIqd'] is num)
          ? (orderMap!['shippingIqd'] as num).toDouble()
          : (_shippingIqd ?? 0);
      final subtotalPaid = (orderMap?['subtotalIqd'] is num)
          ? (orderMap!['subtotalIqd'] as num).toDouble()
          : (total - shippingPaid).clamp(0.0, double.infinity).toDouble();
      unawaited(
        Telemetry.instance.logEvent('checkout_success', {
          'orderId': id,
          'method': _paymentMethod,
        }),
      );
      unawaited(
        FunnelAnalytics.instance.orderComplete(
          orderId: id,
          paymentMethod: _paymentMethod,
        ),
      );
      final payment = result['payment'];
      final paymentMap = payment is Map
          ? Map<String, dynamic>.from(payment)
          : null;

      // Checkout cleared the server cart — sync local state so rechoose /
      // payment UI never reads stale doubled lines.
      await ref.read(cartProvider.notifier).refresh(showLoading: false);

      if (paymentMap != null && id.isNotEmpty && mounted) {
        final outcome = await PaymentPendingSheet.show(
          context,
          orderId: id,
          total: total,
          payment: paymentMap,
          shippingIqd: shippingPaid,
          subtotalIqd: subtotalPaid,
        );
        await ref.read(cartProvider.notifier).refresh();
        if (!mounted) return;
        if (outcome == 'PAID') {
          await _persistPaymentMethod(_paymentMethod);
          await showLaniMessageDialog(
            context,
            title: s.tr('order_placed'),
            message: s.tr('payment_success'),
            actionLabel: s.tr('done'),
          );
          if (!mounted) return;
          // Land on the created order so the buyer sees status/receipt,
          // never a bare/black home route.
          context.go('/orders/$id');
          return;
        }
        if (outcome == 'CANCEL_RECHOOSE' || outcome == null) {
          if (!mounted) return;
          // null = system Back / unexpected dismiss — never leave an unpaid
          // lock behind; cancel if the sheet did not already.
          if (outcome == null && id.isNotEmpty) {
            try {
              await ref.read(cartServiceProvider).cancelOrder(
                    id,
                    reason:
                        'Buyer abandoned unpaid checkout (back / dismiss)',
                  );
            } catch (e) {
              debugPrint('[checkout] abandon-cancel failed: $e');
            }
          }
          await _paymentPrefs.clearPreferredMethod();
          // Let the payment sheet route fully dispose before we mutate the
          // checkout tree (avoids InheritedWidget/_dependents crashes).
          await Future<void>.delayed(Duration.zero);
          if (!mounted) return;
          FocusManager.instance.primaryFocus?.unfocus();
          // Exact restore — never cartNotifier.add() here (that is additive and
          // doubled qty whenever the server still had the pre-checkout lines).
          await ref.read(cartProvider.notifier).restoreExact(restoreLines);
          if (!mounted) return;
          showLaniToast(context, title: s.tr('payment_rechoose_hint'));
          setState(() => _step = 2);
          if (_page.hasClients) {
            _page.jumpToPage(2);
          }
          return;
        }
        if (outcome == 'DISMISS') {
          // Explicit "pay later" — unpaid order stays; buyer can change
          // method from order details.
          showLaniToast(context, title: s.tr('payment_pending_hint'));
          if (!mounted) return;
          context.go(id.isNotEmpty ? '/orders/$id' : '/orders');
          return;
        }
        if (outcome == 'FAILED' || outcome == 'EXPIRED') {
          try {
            final recheck = await ref
                .read(cartServiceProvider)
                .fetchPaymentStatus(id);
            if ('${recheck['paymentStatus']}' == 'PAID') {
              if (!mounted) return;
              await showLaniMessageDialog(
                context,
                title: s.tr('order_placed'),
                message: s.tr('payment_success'),
                actionLabel: s.tr('done'),
              );
              if (!mounted) return;
              context.go('/orders/$id');
              return;
            }
          } catch (e) {
            // Network glitch while confirming — don't call it a failed payment.
            debugPrint('[checkout] payment confirm probe failed: $e');
            if (!mounted) return;
            showLaniToast(context, title: s.tr('payment_pending_hint'));
            context.go(id.isNotEmpty ? '/orders/$id' : '/orders');
            return;
          }
          if (!mounted) return;
          showLaniErrorToast(context, s.tr('payment_failed'));
          // Keep the order reachable — never leave buyers stranded on checkout.
          context.go(id.isNotEmpty ? '/orders/$id' : '/orders');
          return;
        }
        showLaniToast(context, title: s.tr('payment_pending_hint'));
        if (!mounted) return;
        context.go(id.isNotEmpty ? '/orders/$id' : '/orders');
        return;
      }

      await ref.read(cartProvider.notifier).refresh();
      if (!mounted) return;
      await _persistPaymentMethod(_paymentMethod);
      await showLaniMessageDialog(
        context,
        title: s.tr('order_placed'),
        message: id.isEmpty
            ? s.tr('order_placed_msg')
            : s.tr('order_placed_id', {'id': id}),
        actionLabel: s.tr('done'),
      );
      if (!mounted) return;
      // Navigate to the concrete order when we have one, otherwise the
      // orders list — never leave the buyer on a black route.
      context.go(id.isNotEmpty ? '/orders/$id' : '/orders');
    } catch (e) {
      if (!mounted) return;
      final msg = ApiErrors.message(e, s.valueOrNull);
      showLaniErrorToast(context, msg);
    } finally {
      // Always clear busy so the "Place order" button re-enables even if
      // something above throws or navigation is cancelled.
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider).valueOrNull;
    final cartEmpty = cart == null || cart.items.isEmpty;
    final s = ref.watch(stringsProvider);
    final appStrings = s.valueOrNull;

    return Scaffold(
      backgroundColor: LaniColors.canvasOf(context),
      resizeToAvoidBottomInset: true,
      appBar: LaniCompactBar.of(
        context,
        title: s.tr('checkout_title'),
        onBack: () {
          if (_busy) return;
          if (_step > 0) {
            _go(_step - 1);
          } else {
            Navigator.of(context).maybePop();
          }
        },
      ),
      body: Stack(
        children: [
          SafeArea(
            top: false,
            bottom: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Keyboard and large type can leave too little room for the form.
                final tight = constraints.maxHeight < 420;
                return Column(
              children: [
                if (!tight)
                  Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      s.tr('checkout_subtitle'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        height: 1.35,
                      ),
                    ),
                  ),
                ),
                if (!tight && ref.watch(authProvider).buyer?.phoneVerified != true)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: LaniBuyerPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            s.tr('phone_unverified_status'),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                          const SizedBox(height: 10),
                          LaniPrimaryButton(
                            icon: FLucideIcons.badgeCheck,
                            label: s.tr('phone_verify_cta'),
                            onPress: () => context.push('/profile/edit'),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (!tight)
                  Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: LaniProgressSteps(
                    labels: [
                      for (final key in _stepKeys) s.tr(key),
                    ],
                    currentIndex: _step,
                    padding: EdgeInsets.zero,
                  ),
                ),
                Expanded(
                  child: PageView(
                    controller: _page,
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      _AddressStep(
                        name: _name,
                        phone: _phone,
                        phoneError: _phoneError,
                        onPhoneErrorClear: () {
                          if (_phoneError != null) {
                            setState(() => _phoneError = null);
                          }
                        },
                        gov: _gov,
                        district: _district,
                        landmark: _landmark,
                        latitude: _latitude,
                        longitude: _longitude,
                        onCoordsChanged: (lat, lng) => setState(() {
                          _latitude = lat;
                          _longitude = lng;
                        }),
                        saved: _saved,
                        saveAddress: _saveAddress,
                        onSaveChanged: (v) =>
                            setState(() => _saveAddress = v),
                        onPickSaved: (a) =>
                            setState(() => _applyAddress(a)),
                        s: s,
                      ),
                      _SummaryStep(
                        cart: cart,
                        s: s,
                        lang: ref.watch(localeProvider),
                      ),
                      _PaymentStep(
                        methods: _methods,
                        paymentMethod: _paymentMethod,
                        methodsLoadFailed: _methodsLoadFailed,
                        onRetryMethods: _loadMethods,
                        methodLabel: (m) => _methodLabel(appStrings, m),
                        onMethod: (v) {
                          setState(() => _paymentMethod = v);
                          // Do not persist on tap — only after PAID (or when
                          // the "remember" toggle is on and payment succeeds).
                          unawaited(
                            FunnelAnalytics.instance.paymentMethodSelect(v),
                          );
                        },
                        savePaymentMethod: _savePaymentMethod,
                        onSavePaymentChanged: (v) async {
                          setState(() => _savePaymentMethod = v);
                          if (v) {
                            await _persistPaymentMethod(_paymentMethod);
                          } else {
                            await _paymentPrefs.setRememberPayment(false);
                            await _paymentPrefs.clearPreferredMethod();
                          }
                        },
                        coupon: _coupon,
                        couponBusy: _couponBusy,
                        couponError: _couponError,
                        couponQuote: _couponQuote,
                        onApplyCoupon: _applyCoupon,
                        onClearCoupon: () {
                          _coupon.clear();
                          setState(() {
                            _couponQuote = null;
                            _couponError = null;
                          });
                        },
                        cartTotal: cart?.subtotal ?? 0,
                        shippingIqd: _shippingIqd,
                        shippingFree: _shippingFree,
                        shippingQuoteBusy: _shippingQuoteBusy,
                        deliveryName: _name.text.trim(),
                        deliveryPhone: _phone.fullDigits.isEmpty
                            ? ''
                            : '\u2066+${_phone.fullDigits}\u2069',
                        deliveryAddress:
                            '${_gov.text}, ${_district.text}\n${_landmark.text}',
                        s: s,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    8,
                    16,
                    10 + laniSheetBottomInset(context, breath: 0),
                  ),
                  child: _step > 0
                      ? LaniDialogActions(
                          secondaryLabel: s.tr('checkout_back'),
                          primaryLabel: _step < 2
                              ? s.tr('checkout_next')
                              : s.tr('pay_now'),
                          onSecondary: _busy ? null : () => _go(_step - 1),
                          onPrimary: _busy || cartEmpty
                              ? null
                              : () {
                                  if (_step < 2) {
                                    _go(_step + 1);
                                  } else {
                                    _submit();
                                  }
                                },
                        )
                      : LaniPrimaryButton(
                          icon: FLucideIcons.arrowRight,
                          label: s.tr('checkout_next'),
                          onPress: _busy || cartEmpty
                              ? null
                              : () => _go(_step + 1),
                        ),
                ),
              ],
                );
              },
            ),
          ),
          if (_busy)
            Positioned.fill(
              child: AbsorbPointer(
                child: ColoredBox(
                  color: LaniOcean.ink.withValues(alpha: 0.28),
                  child: Center(
                    child: Container(
                      decoration: LaniSurfaces.cardM3(Theme.of(context).colorScheme),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 22,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 28,
                            height: 28,
                            child: FCircularProgress(),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            s.tr('please_wait'),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

