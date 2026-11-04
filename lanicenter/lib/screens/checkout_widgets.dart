part of 'checkout_screen.dart';

class _SummaryStep extends StatelessWidget {
  const _SummaryStep({
    required this.cart,
    required this.s,
    required this.lang,
  });

  final CartSnapshot? cart;
  final AsyncValue<AppStrings> s;
  final AppLang lang;

  @override
  Widget build(BuildContext context) {
    final cart = this.cart;
    if (cart == null) {
      return LaniEmptyBody(
        message: s.tr('cart_empty'),
        lottie: LaniLottieAsset.emptyCart,
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        LaniStagger(
          children: [
            LaniPanel(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
              child: Column(
                children: [
                  LaniTgCell(
                    title: s.tr('items_count', {'count': '${cart.itemCount}'}),
                    trailing: PriceText(
                      cart.subtotal,
                      tight: true,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    showDivider: cart.savings > 0 || cart.items.isNotEmpty,
                  ),
                  if (cart.savings > 0)
                    LaniTgCell(
                      title: s.tr('you_save'),
                      trailing: PriceText(
                        cart.savings,
                        tight: true,
                        style: TextStyle(
                          color: LaniColors.discount,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      showDivider: cart.items.isNotEmpty,
                    ),
                  for (var i = 0; i < cart.items.length; i++)
                    Builder(
                      builder: (context) {
                        final line = cart.items[i];
                        final name = line.product.localizedName(lang);
                        final thumb = line.thumbUrl;
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: SizedBox(
                                  width: 56,
                                  height: 56,
                                  child: thumb.isNotEmpty
                                      ? AppNetworkImage(
                                          url: thumb,
                                          fit: BoxFit.cover,
                                          width: 56,
                                          height: 56,
                                          memCacheWidth: 112,
                                        )
                                      : ColoredBox(
                                          color: laniToneBg(LaniTone.muted),
                                          child: Icon(
                                            FLucideIcons.shoppingBag,
                                            color: laniToneFg(LaniTone.muted),
                                            size: 22,
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                        height: 1.35,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '×${line.quantity}',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                        height: 1.3,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    PriceText(
                                      line.lineTotal,
                                      tight: true,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: Theme.of(context).colorScheme.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AddressStep extends StatelessWidget {
  const _AddressStep({
    required this.name,
    required this.phone,
    required this.phoneError,
    required this.onPhoneErrorClear,
    required this.gov,
    required this.district,
    required this.landmark,
    required this.latitude,
    required this.longitude,
    required this.onCoordsChanged,
    required this.saved,
    required this.saveAddress,
    required this.onSaveChanged,
    required this.onPickSaved,
    required this.s,
  });

  final TextEditingController name;
  final IntlPhoneController phone;
  final String? phoneError;
  final VoidCallback onPhoneErrorClear;
  final TextEditingController gov;
  final TextEditingController district;
  final TextEditingController landmark;
  final double? latitude;
  final double? longitude;
  final void Function(double? lat, double? lng) onCoordsChanged;
  final List<SavedAddress> saved;
  final bool saveAddress;
  final ValueChanged<bool> onSaveChanged;
  final ValueChanged<SavedAddress> onPickSaved;
  final AsyncValue<AppStrings> s;

  Future<void> _pickPin(BuildContext context) async {
    final lang = s.valueOrNull?.lang ?? AppLang.ckb;
    final result = await LaniPinPicker.open(
      context,
      initial: GeoPoint.tryParse(latitude: latitude, longitude: longitude),
      title: s.tr('pin_location'),
      confirmLabel: s.tr('confirm_location'),
      useMyLocationLabel: s.tr('use_my_location'),
      hintLabel: s.tr('map_pin_hint'),
      mapLoadingLabel: s.tr('map_loading'),
      mapFailedLabel: s.tr('map_failed'),
      retryLabel: s.tr('retry'),
      locationLabels: LaniLocationLabels(
        permissionRequired: s.tr('location_permission_required'),
        openSettings: s.tr('open_settings'),
        locationDisabled: s.tr('location_services_disabled'),
        enableLocation: s.tr('enable_location'),
        locationFailed: s.tr('location_failed'),
        locating: s.tr('getting_location'),
      ),
      autoLocate: latitude == null || longitude == null,
      accentColor: LaniColors.primary,
      acceptLanguage: nominatimAcceptLanguage(lang),
    );
    if (result == null) return;
    onCoordsChanged(result.point.latitude, result.point.longitude);
    // Always refresh labels from the new pin (platform geocoder).
    if (result.governorate?.isNotEmpty ?? false) {
      gov.text = localizeGovernorate(result.governorate!, lang);
    }
    if (result.district?.isNotEmpty ?? false) {
      district.text = result.district!;
    }
    if (result.landmark?.isNotEmpty ?? false) {
      landmark.text = result.landmark!;
    }
  }

  @override
  Widget build(BuildContext context) {
    final point = GeoPoint.tryParse(latitude: latitude, longitude: longitude);
    // No LaniStagger/FadeRise here — PageView + delayed fade left the
    // address form blank in the buyer video review.
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      children: [
        if (saved.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                s.tr('use_saved_address'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              // Same Ocean field fill as LaniTextField — not white Tg cells.
              _CheckoutFieldGroup(
                children: [
                  for (var i = 0; i < saved.take(3).length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: Theme.of(context)
                            .colorScheme
                            .outlineVariant
                            .withValues(alpha: 0.55),
                      ),
                    Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        onTap: () => onPickSaved(saved[i]),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                FLucideIcons.mapPinned,
                                size: 20,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      saved[i].fullName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${localizeGovernorate(saved[i].governorate, s.valueOrNull?.lang ?? AppLang.ckb)} · ${saved[i].district}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.chevron_right,
                                size: 22,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
            ],
          ),
        LaniTextField(
          label: s.tr('full_name'),
          hint: s.tr('full_name'),
          controller: name,
          prefix: Icon(FLucideIcons.user),
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.name],
        ),
        const LaniFieldGap(),
        IntlPhoneField(
          controller: phone,
          iraqOnly: true,
          label: s.tr('phone'),
          decoration: InputDecoration(
            labelText: s.tr('phone'),
            hintText: '770 123 4567',
            errorText: phoneError,
            prefixIcon: Icon(FLucideIcons.phone),
          ),
          onChanged: (_) => onPhoneErrorClear(),
        ),
        if (phoneError != null) ...[
          const SizedBox(height: 6),
          Text(
            phoneError!,
            style: TextStyle(
              color: Theme.of(context).colorScheme.error,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const LaniFieldGap(),
        LaniTextField(
          label: s.tr('governorate'),
          hint: s.tr('governorate'),
          controller: gov,
          prefix: Icon(FLucideIcons.mapPin),
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.addressState],
        ),
        const LaniFieldGap(),
        LaniTextField(
          label: s.tr('district'),
          hint: s.tr('district'),
          controller: district,
          prefix: Icon(FLucideIcons.building2),
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.addressCity],
        ),
        const LaniFieldGap(),
        LaniTextField(
          label: s.tr('landmark'),
          hint: s.tr('landmark'),
          controller: landmark,
          maxLines: 2,
          prefix: Icon(FLucideIcons.signpost),
          textInputAction: TextInputAction.done,
          autofillHints: const [
            AutofillHints.streetAddressLine1,
            AutofillHints.fullStreetAddress,
          ],
        ),
        if (point != null) ...[
          const LaniFieldGap(),
          LaniMapView(
            markers: [LaniMapMarker(point: point)],
            initialCenter: point,
            initialZoom: 15,
            height: 140,
            interactive: false,
            fitBounds: false,
            markerColor: LaniColors.primary,
          ),
        ],
        const LaniFieldGap(),
        LaniOutlineButton(
          label: point == null ? s.tr('pin_on_map') : s.tr('edit_map_pin'),
          onPress: () => _pickPin(context),
        ),
        LaniSwitchTile(
          title: s.tr('save_address'),
          value: saveAddress,
          onChange: onSaveChanged,
        ),
      ],
    );
  }
}

class _PaymentStep extends StatelessWidget {
  const _PaymentStep({
    required this.methods,
    required this.paymentMethod,
    required this.methodsLoadFailed,
    required this.onRetryMethods,
    required this.methodLabel,
    required this.onMethod,
    required this.coupon,
    required this.couponBusy,
    required this.couponError,
    required this.couponQuote,
    required this.onApplyCoupon,
    required this.onClearCoupon,
    required this.savePaymentMethod,
    required this.onSavePaymentChanged,
    required this.cartTotal,
    this.shippingIqd,
    this.shippingFree = false,
    this.shippingQuoteBusy = false,
    required this.deliveryName,
    required this.deliveryPhone,
    required this.deliveryAddress,
    required this.s,
  });

  final List<Map<String, dynamic>> methods;
  final String paymentMethod;
  final bool methodsLoadFailed;
  final VoidCallback onRetryMethods;
  final String Function(Map<String, dynamic>) methodLabel;
  final ValueChanged<String> onMethod;
  final bool savePaymentMethod;
  final ValueChanged<bool> onSavePaymentChanged;
  final TextEditingController coupon;
  final bool couponBusy;
  final String? couponError;
  final Map<String, dynamic>? couponQuote;
  final VoidCallback onApplyCoupon;
  final VoidCallback onClearCoupon;
  final double cartTotal;
  final double? shippingIqd;
  final bool shippingFree;
  final bool shippingQuoteBusy;
  final String deliveryName;
  final String deliveryPhone;
  final String deliveryAddress;
  final AsyncValue<AppStrings> s;

  IconData _walletIcon(String id) {
    switch (id) {
      case 'COD':
        return FLucideIcons.banknote;
      case 'FIB':
        return FLucideIcons.wallet;
      case 'FASTPAY':
        return FLucideIcons.zap;
      case 'ZAIN':
        return FLucideIcons.smartphone;
      case 'QI':
        return FLucideIcons.creditCard;
      case 'ASIAPAY':
        return FLucideIcons.landmark;
      default:
        return FLucideIcons.wallet;
    }
  }

  @override
  Widget build(BuildContext context) {
    final discount = couponQuote?['discountIqd'];
    final quotedTotal = couponQuote?['totalIqd'];
    final merchandise = quotedTotal is num
        ? quotedTotal.toDouble()
        : cartTotal;
    final ship = shippingIqd ?? 0;
    final payable = merchandise + (shippingFree ? 0 : ship);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        LaniStagger(
          children: [
            LaniPanel(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        FLucideIcons.shieldCheck,
                        size: 18,
                        color: LaniColors.success,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.tr('checkout_secure_pay'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    s.tr('payable_total'),
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  PriceText(
                    payable,
                    tight: true,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 28,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.tr('subtotal'),
                          style: TextStyle(
                            fontSize: 13,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      PriceText(
                        merchandise,
                        tight: true,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.tr('shipping_fee'),
                          style: TextStyle(
                            fontSize: 13,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (shippingQuoteBusy)
                        Text(
                          '…',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        )
                      else if (shippingFree || (shippingIqd != null && ship <= 0))
                        Text(
                          s.tr('shipping_quote_free'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: LaniOcean.success,
                          ),
                        )
                      else if (shippingIqd != null)
                        PriceText(
                          ship,
                          tight: true,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        )
                      else
                        Text(
                          s.tr('shipping_at_checkout'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                  if (discount is num && discount > 0) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.tr('you_save'),
                            style: TextStyle(
                              fontSize: 13,
                              color: LaniColors.discount,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        PriceText(
                          discount.toDouble(),
                          tight: true,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: LaniColors.discount,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (deliveryName.isNotEmpty ||
                      deliveryPhone.isNotEmpty ||
                      deliveryAddress.trim().isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const LaniDivider(),
                    const SizedBox(height: 12),
                    Text(
                      s.tr('checkout_step_address'),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (deliveryName.isNotEmpty) ...[
                      Text(
                        deliveryName,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    if (deliveryPhone.isNotEmpty) ...[
                      Text(
                        deliveryPhone,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    if (deliveryAddress.trim().isNotEmpty)
                      Text(
                        deliveryAddress,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.tr('payment_method'),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  s.tr('checkout_pick_payment_hint'),
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                if (methodsLoadFailed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            s.tr('payment_methods_load_failed'),
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(context).colorScheme.error,
                              height: 1.35,
                            ),
                          ),
                        ),
                        LaniSpringTap(
                          onTap: onRetryMethods,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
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
                    ),
                  )
                else if (methods.length <= 1)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      s.tr('payment_wallets_unavailable'),
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  )
                else
                  Column(
                    children: [
                      for (final m in methods) ...[
                        LaniChoiceCard(
                          title: methodLabel(m),
                          subtitle: '${m['id'] ?? 'COD'}' == 'COD'
                              ? s.tr('payment_cod_desc')
                              : '${m['id'] ?? 'COD'}' == 'QI'
                                  ? s.tr('pay_qi_desc')
                                  : '${m['id'] ?? 'COD'}' == 'ASIAPAY'
                                      ? s.tr('pay_asiapay_desc')
                                      : s.tr('payment_wallet_desc'),
                          selected: paymentMethod == '${m['id'] ?? 'COD'}',
                          onTap: () => onMethod('${m['id'] ?? 'COD'}'),
                          leading: Icon(
                            paymentMethod == '${m['id'] ?? 'COD'}'
                                ? FLucideIcons.circleDot
                                : FLucideIcons.circle,
                            color: paymentMethod == '${m['id'] ?? 'COD'}'
                                ? LaniColors.primary
                                : LaniColors.textMuted,
                            size: 24,
                          ),
                          trailing: PaymentProviderLogo(
                            providerId: '${m['id'] ?? 'COD'}',
                            size: 56,
                            fallbackIcon: _walletIcon('${m['id'] ?? 'COD'}'),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ],
                  ),
              ],
            ),
            LaniSwitchTile(
              title: s.tr('save_payment_method'),
              value: savePaymentMethod,
              onChange: onSavePaymentChanged,
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.tr('coupon_code'),
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                LaniTextField(
                  controller: coupon,
                  hint: s.tr('coupon_hint'),
                  textInputAction: TextInputAction.done,
                  onSubmitted: couponBusy ? null : (_) => onApplyCoupon(),
                ),
                if (couponError != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    couponError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 12,
                    ),
                  ),
                ],
                if (couponQuote != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.tr('coupon_applied', {
                            'code': '${couponQuote!['code'] ?? ''}',
                            'discount': '${discount ?? 0}',
                          }),
                          style: TextStyle(
                            color: LaniColors.success,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      LaniSpringTap(
                        onTap: onClearCoupon,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Text(
                            s.tr('coupon_clear'),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (quotedTotal != null)
                    Text(
                      s.tr('coupon_new_total', {'total': '$quotedTotal'}),
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                ],
              ],
            ),
          ],
        ),
      ],
    );
  }
}

/// Matches [LaniTextField] Ocean field chrome (grey fill, soft radius).
class _CheckoutFieldGroup extends StatelessWidget {
  const _CheckoutFieldGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fill =
        dark ? LaniOcean.darkFieldFill : LaniOcean.fieldFill;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: LaniOcean.slateLine),
        boxShadow: LaniSurfaces.elevationSoft,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}
