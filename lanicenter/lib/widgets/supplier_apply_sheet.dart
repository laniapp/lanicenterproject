// File: lib/widgets/supplier_apply_sheet.dart
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/widgets/living_canvas.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/input_validators.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/marketplace_api.dart';

Future<bool> showSupplierApplySheet(BuildContext context) async {
  final result = await showLaniSheet<bool>(
    context: context,
    useSafeArea: true,
    framed: true,
    expandBody: true,
    mainAxisMaxRatio: 0.92,
    builder: (_) => const SupplierApplySheet(),
  );
  return result == true;
}

class SupplierApplySheet extends ConsumerStatefulWidget {
  const SupplierApplySheet({super.key});

  @override
  ConsumerState<SupplierApplySheet> createState() => _SupplierApplySheetState();
}

class _SupplierApplySheetState extends ConsumerState<SupplierApplySheet> {
  final _contact = TextEditingController();
  final _business = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _city = TextEditingController();
  final _categories = TextEditingController();
  final _message = TextEditingController();
  String _businessType = 'JWMLA_SELLER';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _contact.dispose();
    _business.dispose();
    _phone.dispose();
    _email.dispose();
    _city.dispose();
    _categories.dispose();
    _message.dispose();
    super.dispose();
  }

  String? _validateFields(AsyncValue<AppStrings> s) {
    return InputValidators.requiredMin(_contact.text, 2, s.tr('required')) ??
        InputValidators.requiredMin(_business.text, 2, s.tr('required')) ??
        InputValidators.iraqPhone(_phone.text, s.tr('required')) ??
        InputValidators.optionalEmail(_email.text, s.tr('required')) ??
        InputValidators.requiredMin(_categories.text, 2, s.tr('required'));
  }

  Future<void> _submit() async {
    final s = ref.read(stringsProvider);
    final err = _validateFields(s);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    HapticFeedback.mediumImpact();
    try {
      final email = _email.text.trim();
      final city = _city.text.trim();
      final message = _message.text.trim();
      await MarketplaceApi(ref.read(apiClientProvider).dio).applyAsSupplier(
        contactName: _contact.text.trim(),
        businessName: _business.text.trim(),
        phone: _phone.text.trim(),
        email: email.isEmpty ? null : email,
        city: city.isEmpty ? null : city,
        categories: _categories.text.trim(),
        message: message.isEmpty ? null : message,
        businessType: _businessType,
      );
      if (!mounted) return;
      showLaniToast(context, title: s.tr('supplier_apply_sent'));
      Navigator.of(context).pop(true);
    } on DioException catch (e) {
      if (!mounted) return;
      showLaniErrorToast(context, ApiErrors.message(e, s.valueOrNull));
    } catch (_) {
      if (!mounted) return;
      showLaniErrorToast(context, s.tr('supplier_apply_failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final bottom = laniSheetBottomInset(context, breath: 8);

    return LayoutBuilder(
      builder: (context, constraints) {
        final kb = MediaQuery.viewInsetsOf(context).bottom;
        final screen = MediaQuery.sizeOf(context).height;
        final lifted = constraints.maxHeight.isFinite &&
            constraints.maxHeight <= screen - kb + 8;
        return Stack(
      fit: StackFit.expand,
      children: [
        const LaniLivingCanvas(vivid: true),
        Padding(
        padding: EdgeInsets.only(bottom: lifted ? 0 : kb),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  Text(
                    s.tr('supplier_apply_form_title'),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.tr('supplier_apply_form_body'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    s.tr('supplier_apply_type'),
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.tr('supplier_apply_type_hint'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      height: 1.35,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 8),
                  LaniChoiceGroup(
                    children: [
                      LaniFilterChip(
                        label: s.tr('biz_type_jwmla_short'),
                        selected: _businessType == 'JWMLA_SELLER',
                        onSelected: (_) {
                          if (_busy) return;
                          setState(() => _businessType = 'JWMLA_SELLER');
                        },
                      ),
                      LaniFilterChip(
                        label: s.tr('biz_type_divider_short'),
                        selected: _businessType == 'DIVIDER',
                        onSelected: (_) {
                          if (_busy) return;
                          setState(() => _businessType = 'DIVIDER');
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LaniTextField(
                    controller: _contact,
                    label: s.tr('supplier_apply_contact'),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                  const SizedBox(height: 12),
                  LaniTextField(
                    controller: _business,
                    label: s.tr('supplier_apply_business'),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                  const SizedBox(height: 12),
                  LaniTextField(
                    controller: _phone,
                    label: s.tr('supplier_apply_phone'),
                    keyboardType: TextInputType.phone,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                  const SizedBox(height: 12),
                  LaniTextField(
                    controller: _email,
                    label: s.tr('supplier_apply_email'),
                    keyboardType: TextInputType.emailAddress,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                  const SizedBox(height: 12),
                  LaniTextField(
                    controller: _city,
                    label: s.tr('supplier_apply_city'),
                  ),
                  const SizedBox(height: 12),
                  LaniTextField(
                    controller: _categories,
                    label: s.tr('supplier_apply_categories'),
                    hint: s.tr('supplier_apply_categories_hint'),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                  const SizedBox(height: 12),
                  LaniTextField(
                    controller: _message,
                    label: s.tr('supplier_apply_message'),
                    maxLines: 3,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: context.theme.colors.destructive,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, bottom),
              child: _busy
                  ? Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: FCircularProgress(),
                      ),
                    )
                  : LaniPrimaryButton(
                      icon: FLucideIcons.store,
                      label: s.tr('supplier_apply_submit'),
                      onPress: _submit,
                    ),
            ),
          ],
        ),
      ),
      ],
    );
      },
    );
  }
}
