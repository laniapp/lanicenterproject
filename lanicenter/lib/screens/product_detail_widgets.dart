part of 'product_detail_screen.dart';

class _ProductFeatureRow extends ConsumerWidget {
  const _ProductFeatureRow({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final protection = ref.watch(_orderProtectionProvider).valueOrNull;
    final items = <({IconData icon, String label})>[];

    final material = (product.material ?? '').trim();
    if (material.isNotEmpty) {
      items.add((icon: FLucideIcons.layers, label: material));
    }
    for (final attr in product.attributes) {
      final v = attr.displayValue.trim();
      if (v.isEmpty) continue;
      items.add((icon: FLucideIcons.circleCheck, label: v));
      if (items.length >= 2) break;
    }
    // Order protection is payments/refunds/support — never a free-delivery promise.
    if (protection?['freeShipping'] == true) {
      items.add((
        icon: FLucideIcons.truck,
        label: s.tr('feature_free_shipping'),
      ));
    }
    if (items.isEmpty) return const SizedBox.shrink();
    final shown = items.take(4).toList();

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: LaniBuyerPanel(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Row(
          children: [
            for (var i = 0; i < shown.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      shown[i].icon,
                      size: 20,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      shown[i].label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SellerRow extends ConsumerWidget {
  const _SellerRow({required this.sellerId, required this.viewLabel});

  final String sellerId;
  final String viewLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(supplierDetailProvider(sellerId));
    final data = async.valueOrNull;
    final raw = (data?['supplier'] as Map?) ?? const {};
    final storeName = '${raw['name'] ?? ''}'.trim();
    final logo = storefrontMediaUrl((raw['logo'] ?? raw['image'])?.toString());
    final hasLogo = logo.isNotEmpty;
    final displayName = storeName.isNotEmpty ? storeName : viewLabel;

    return LaniSpringTap(
      onTap: () {
        HapticFeedback.selectionClick();
        context.push('/supplier/$sellerId');
      },
      child: DecoratedBox(
        decoration: LaniSurfaces.panel().copyWith(
          color: LaniSurfaces.fillOf(context),
          boxShadow: LaniColors.sheetLift,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              ClipOval(
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: hasLogo
                      ? AppNetworkImage(url: logo, fit: BoxFit.cover)
                      : Container(
                          color: LaniColors.primary.withValues(alpha: 0.12),
                          alignment: Alignment.center,
                          child: Icon(
                            FLucideIcons.store,
                            size: 20,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Theme.of(context).colorScheme.primary,
                        fontSize: 14,
                      ),
                    ),
                    if (storeName.isNotEmpty)
                      Text(
                        viewLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              DecoratedBox(
                decoration: const BoxDecoration(
                  color: LaniOcean.primary,
                  shape: BoxShape.circle,
                ),
                child: SizedBox(
                  width: 32,
                  height: 32,
                  child: Center(
                    child: LaniDirectionalIcons.chevronForward(
                      size: 18,
                      color: LaniOcean.onPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModelPreviewStrip extends StatelessWidget {
  const _ModelPreviewStrip({
    required this.product,
    required this.selectedId,
    required this.onSelect,
  });

  final Product product;
  final String? selectedId;
  final ValueChanged<ProductVariant> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 86,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: product.variants.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (_, i) {
          final v = product.variants[i];
          final selected = v.id == selectedId;
          final thumb = (v.imageUrl ?? '').isNotEmpty
              ? v.imageUrl
              : product.image;
          return PressScale(
            onTap: () => onSelect(v),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: 74,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: Theme.of(context).colorScheme.surfaceContainerLowest,
                // Selected marked by overlay/check; soft lift only (no fringe).
                boxShadow: LaniSurfaces.elevationSoft,
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AppNetworkImage(
                    url: thumb,
                    fit: BoxFit.cover,
                    width: 74,
                    height: 86,
                  ),
                  if (selected)
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        color: LaniColors.accent.withValues(alpha: 0.92),
                        child: Icon(
                          FLucideIcons.check,
                          size: 14,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      ),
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

class _BottomBuyBar extends StatelessWidget {
  const _BottomBuyBar({
    required this.canBuy,
    required this.addLabel,
    required this.buyLabel,
    required this.onAdd,
    required this.onBuy,
    this.single = false,
    this.singleLabel,
    this.onSingle,
    this.unavailableLabel,
  });

  final bool canBuy;
  final String addLabel;
  final String buyLabel;
  final VoidCallback onAdd;
  final VoidCallback onBuy;

  /// When true, render one full-width primary CTA (used for multi-SKU
  /// products so the bottom bar always opens the variations sheet, avoiding
  /// the double model picker flow).
  final bool single;
  final String? singleLabel;
  final VoidCallback? onSingle;
  final String? unavailableLabel;

  @override
  Widget build(BuildContext context) {
    if (!canBuy) {
      final scheme = Theme.of(context).colorScheme;
      return SizedBox(
        width: double.infinity,
        child: LaniFrostBuyBar(
          child: Text(
            unavailableLabel ?? addLabel,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: scheme.onSurface,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
        ),
      );
    }
    final cta = single
        ? LaniPrimaryButton(
            icon: FLucideIcons.shoppingBag,
            label: singleLabel ?? buyLabel,
            onPress: canBuy ? onSingle : null,
          )
        : LaniDualActionBar(
            secondaryLabel: addLabel,
            primaryLabel: buyLabel,
            enabled: canBuy,
            onSecondary: onAdd,
            onPrimary: onBuy,
          );

    return LaniFrostBuyBar(child: cta);
  }
}

class _SpecRow extends StatelessWidget {
  const _SpecRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(value, style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

class _InquirySheet extends StatefulWidget {
  const _InquirySheet({
    required this.title,
    required this.subtitle,
    required this.messageHint,
    required this.quantityLabel,
    required this.cancelLabel,
    required this.sendLabel,
    required this.restrictedError,
    required this.initialQty,
  });

  final String title;
  final String subtitle;
  final String messageHint;
  final String quantityLabel;
  final String cancelLabel;
  final String sendLabel;
  final String restrictedError;
  final int initialQty;

  @override
  State<_InquirySheet> createState() => _InquirySheetState();
}

class _InquirySheetState extends State<_InquirySheet> {
  late final TextEditingController _msg;
  late final TextEditingController _qty;
  String? _error;

  @override
  void initState() {
    super.initState();
    _msg = TextEditingController();
    _qty = TextEditingController(
      text: widget.initialQty > 0 ? '${widget.initialQty}' : '',
    );
  }

  @override
  void dispose() {
    _msg.dispose();
    _qty.dispose();
    super.dispose();
  }

  void _submit() {
    final message = _msg.text.trim();
    if (message.isEmpty) return;
    if (inquiryMessageRestricted(message)) {
      setState(() => _error = widget.restrictedError);
      return;
    }
    final q = int.tryParse(_qty.text.trim());
    Navigator.pop<({String message, int? qty})>(context, (
      message: message,
      qty: (q != null && q > 0) ? q : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.title,
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          const SizedBox(height: 8),
          Text(
            widget.subtitle,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.35,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 14),
          LaniTextField(
            controller: _msg,
            hint: widget.messageHint,
            maxLines: 4,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 13,
              ),
            ),
          ],
          const SizedBox(height: 12),
          LaniTextField(
            controller: _qty,
            label: widget.quantityLabel,
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: LaniOutlineButton(
                  label: widget.cancelLabel,
                  onPress: () => Navigator.pop(context),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: LaniPrimaryButton(
                  icon: FLucideIcons.send,
                  label: widget.sendLabel,
                  onPress: _submit,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

final _orderProtectionProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      try {
        return await MarketplaceApi(
          ref.read(apiClientProvider).dio,
        ).orderProtection();
      } catch (e, st) {
        debugPrint('[orderProtection] $e\n$st');
        return const <String, dynamic>{};
      }
    });

class _OrderProtectionCard extends ConsumerWidget {
  const _OrderProtectionCard();

  static String _humanizePaymentCopy(String raw, AsyncValue<AppStrings> s) {
    var t = raw;
    // Replace cryptic COD acronym with plain language users understand.
    final plain = s.tr('payment_cod');
    t = t.replaceAllMapped(
      RegExp(r'\bCOD\b', caseSensitive: false),
      (_) => plain,
    );
    t = t.replaceAll('Ú©Û†Ø¯', plain); // accidental Kurdish lettering of COD
    return t;
  }

  static String _localizedField(
    dynamic value,
    AppLang lang, {
    String? fallback,
  }) {
    if (value == null) return fallback ?? '';
    if (value is String) {
      final t = value.trim();
      return t.isNotEmpty ? t : (fallback ?? '');
    }
    if (value is Map) {
      String? pick(String key) {
        final v = value[key];
        if (v == null) return null;
        final t = '$v'.trim();
        return t.isEmpty ? null : t;
      }

      return pick(lang.code) ??
          pick('en') ??
          pick('ckb') ??
          pick('ar') ??
          fallback ??
          '';
    }
    final t = '$value'.trim();
    // Guard against Map.toString() leaks like "{en: ..., ckb: ...}".
    if (t.startsWith('{') && (t.contains('en:') || t.contains('ckb:'))) {
      return fallback ?? '';
    }
    return t.isNotEmpty ? t : (fallback ?? '');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(stringsProvider);
    final lang = ref.watch(localeProvider);
    final async = ref.watch(_orderProtectionProvider);
    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (data) {
        if (data.isEmpty) return const SizedBox.shrink();
        final title = _localizedField(
          data['title'] ?? data['headline'],
          lang,
          fallback: s.tr('order_protection'),
        );
        var body = _localizedField(
          data['summary'] ?? data['description'] ?? data['body'],
          lang,
        );
        if (body.isEmpty) {
          final sections = data['sections'];
          if (sections is List && sections.isNotEmpty) {
            final first = sections.first;
            if (first is Map) {
              body = _localizedField(first, lang);
            }
          }
        }
        if (body.isEmpty && title == s.tr('order_protection')) {
          return const SizedBox.shrink();
        }
        body = _humanizePaymentCopy(body, s);
        return DecoratedBox(
          decoration: LaniSurfaces.cardM3(Theme.of(context).colorScheme),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  FLucideIcons.shieldCheck,
                  color: Theme.of(context).colorScheme.primary,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      if (body.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          body,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BnplStrip extends ConsumerWidget {
  // Kept unused — PDP installment strip removed; checkout may re-enable later.
  const _BnplStrip({required this.price});

  final double price;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const SizedBox.shrink();
  }
}

/// Fixed tap target inside the PDP glass action pill (liquid spring press).
class _PdpGlassAction extends StatelessWidget {
  const _PdpGlassAction({required this.icon, required this.onTap, this.color});

  final IconData icon;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? Theme.of(context).colorScheme.onSurface;
    return LaniLiquidPress(
      pressedScale: 0.88,
      onTap: onTap,
      child: SizedBox(
        width: 42,
        height: 42,
        child: Icon(icon, size: 20, color: ink),
      ),
    );
  }
}
