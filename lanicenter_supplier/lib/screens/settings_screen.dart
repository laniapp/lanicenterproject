import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lanicenter_supplier/core/constants/api_constants.dart';
import 'package:lanicenter_supplier/core/money/lani_money.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/core/utils/network_image_headers.dart';
import 'package:lanicenter_supplier/features/id_scan/id_card_scanner_screen.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/models/catalog_extra.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/providers/live_alarm_provider.dart';
import 'package:lanicenter_supplier/providers/theme_provider.dart';
import 'package:lanicenter_supplier/widgets/app_update_gate.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';
import 'package:lanicenter_supplier/widgets/phone_verify_gate.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';
import 'package:lani_map/lani_map.dart';
import 'package:lani_kyant_glass/lani_kyant_glass.dart';
import 'package:shared_preferences/shared_preferences.dart';

final settingsProvider = FutureProvider.autoDispose<List<SettingRow>>((ref) {
  return ref.watch(sellerApiProvider).getSettings();
});

/// Professional sectioned store settings (no empty tabs).
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  static const _nrxCities = ['Erbil', 'Sulaymaniyah', 'Duhok'];
  static const _currencies = ['IQD', 'USD', 'EUR'];
  bool _prefsHydrated = false;

  Map<String, String> _mapOf(List<SettingRow> rows) => {
        for (final r in rows) r.key: r.value,
      };

  String _get(Map<String, String> m, String key, [String fallback = '']) {
    final v = (m[key] ?? '').trim();
    return v.isEmpty ? fallback : v;
  }

  bool _truthy(String? raw) {
    final v = (raw ?? '').trim().toLowerCase();
    return v == 'true' || v == '1' || v == 'yes';
  }

  Future<void> _refresh() async {
    ref.invalidate(settingsProvider);
    invalidateMoneyProviders(ref);
  }

  void _hydratePrefsFromApi(Map<String, String> map) {
    if (_prefsHydrated) return;
    _prefsHydrated = true;
    // Do NOT force API sysLang over the device language preference — that
    // flipped fonts when language changed under the user.
    // Fonts: only seed unset local keys; never overwrite a saved pick.
    ref.read(uiFontProvider.notifier).seedFromApiIfUnset(
          en: _get(map, 'sysFontEn'),
          ar: _get(map, 'sysFontAr'),
          ckb: _get(map, 'sysFontCkb'),
        );
  }

  Future<void> _saveSetting(
    Map<String, dynamic> body, {
    bool alsoInvalidateExchangeRate = false,
    bool showSaved = true,
  }) async {
    if (!ensurePhoneVerified(context, ref)) return;
    final strings = ref.read(stringsProvider);
    try {
      await ref.read(sellerApiProvider).updateSettings(body);
      ref.invalidate(settingsProvider);
      if (alsoInvalidateExchangeRate) invalidateMoneyProviders(ref);
      if (showSaved && mounted) {
        ApiErrors.showMessage(context, strings.tr('saved'));
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
      rethrow;
    }
  }

  Future<void> _editBranches(String storeBranchesRaw) async {
    if (!ensurePhoneVerified(context, ref)) return;
    final strings = ref.read(stringsProvider);
    List<Map<String, dynamic>> branches = [];
    try {
      final decoded = jsonDecode(storeBranchesRaw.isEmpty ? '[]' : storeBranchesRaw);
      if (decoded is List) {
        branches = decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {
      branches = [];
    }

    final nameCtrls = <String, TextEditingController>{};
    final nameCkbCtrls = <String, TextEditingController>{};
    final addressCtrls = <String, TextEditingController>{};
    for (final b in branches) {
      final id = '${b['id'] ?? ''}';
      nameCtrls[id] =
          TextEditingController(text: '${b['name'] ?? ''}');
      nameCkbCtrls[id] =
          TextEditingController(text: '${b['nameCkb'] ?? ''}');
      addressCtrls[id] =
          TextEditingController(text: '${b['address'] ?? ''}');
    }

    final saved = await showAppFormSheetSave(
      context: context,
      title: Text(strings.tr('store_branches')),
      cancelLabel: strings.tr('cancel'),
      saveLabel: strings.tr('save'),
      body: (ctx, setLocal) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < branches.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              LaniPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${strings.tr('branch')} ${i + 1}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: LaniColors.text,
                            ),
                          ),
                        ),
                        LaniBarIcon(
                          tooltip: strings.tr('delete'),
                          icon: FLucideIcons.trash2,
                          color: LaniColors.danger,
                          onTap: () => setLocal(() {
                            final id = '${branches[i]['id'] ?? ''}';
                            nameCtrls.remove(id)?.dispose();
                            nameCkbCtrls.remove(id)?.dispose();
                            addressCtrls.remove(id)?.dispose();
                            branches.removeAt(i);
                          }),
                        ),
                      ],
                    ),
                    LaniTextField(
                      controller: nameCtrls['${branches[i]['id'] ?? ''}'],
                      label: strings.tr('branch_name'),
                      onChanged: (v) => branches[i]['name'] = v.trim(),
                    ),
                    const SizedBox(height: 8),
                    LaniTextField(
                      controller: nameCkbCtrls['${branches[i]['id'] ?? ''}'],
                      label: strings.tr('branch_name_ckb'),
                      onChanged: (v) => branches[i]['nameCkb'] = v.trim(),
                    ),
                    const SizedBox(height: 8),
                    LaniTextField(
                      controller: addressCtrls['${branches[i]['id'] ?? ''}'],
                      label: strings.tr('branch_address'),
                      onChanged: (v) => branches[i]['address'] = v.trim(),
                    ),
                    const SizedBox(height: 8),
                    LaniOutlineButton(
                      label: (branches[i]['latitude'] == null)
                          ? strings.tr('pin_on_map')
                          : strings.tr('edit_map_pin'),
                      onPress: () async {
                        final lat = (branches[i]['latitude'] as num?)?.toDouble();
                        final lng = (branches[i]['longitude'] as num?)?.toDouble();
                        final picked = await LaniPinPicker.open(
                          ctx,
                          initial: GeoPoint.tryParse(
                            latitude: lat,
                            longitude: lng,
                          ),
                          title: strings.tr('pin_location'),
                          confirmLabel: strings.tr('confirm_location'),
                          useMyLocationLabel: strings.tr('use_my_location'),
                          hintLabel: strings.tr('map_pin_hint'),
                          locationLabels: LaniLocationLabels(
                            permissionRequired:
                                strings.tr('location_permission_required'),
                            openSettings: strings.tr('open_settings'),
                            locationDisabled:
                                strings.tr('location_services_disabled'),
                            enableLocation: strings.tr('enable_location'),
                            locationFailed: strings.tr('location_failed'),
                            locating: strings.tr('getting_location'),
                          ),
                          autoLocate: lat == null || lng == null,
                          accentColor: LaniColors.primary,
                        );
                        if (picked == null) return;
                        setLocal(() {
                          branches[i]['latitude'] = picked.point.latitude;
                          branches[i]['longitude'] = picked.point.longitude;
                          final parts = [
                            if (picked.district?.isNotEmpty ?? false)
                              picked.district,
                            if (picked.landmark?.isNotEmpty ?? false)
                              picked.landmark,
                          ];
                          if (parts.isNotEmpty) {
                            final addr = parts.join(' · ');
                            branches[i]['address'] = addr;
                            addressCtrls['${branches[i]['id'] ?? ''}']?.text =
                                addr;
                          }
                        });
                      },
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            LaniOutlineButton(
              label: strings.tr('add_branch'),
              onPress: () => setLocal(() {
                final id = 'b_${DateTime.now().millisecondsSinceEpoch}';
                nameCtrls[id] = TextEditingController();
                nameCkbCtrls[id] = TextEditingController();
                addressCtrls[id] = TextEditingController();
                branches.add({
                  'id': id,
                  'name': '',
                  'nameCkb': '',
                  'address': '',
                  'latitude': null,
                  'longitude': null,
                });
              }),
            ),
          ],
        );
      },
    );
    for (final c in [
      ...nameCtrls.values,
      ...nameCkbCtrls.values,
      ...addressCtrls.values,
    ]) {
      c.dispose();
    }
    if (saved != true || !mounted) return;
    final cleaned = branches
        .map((b) => {
              'id': (b['id'] ?? 'b_${DateTime.now().millisecondsSinceEpoch}').toString(),
              'name': '${b['name'] ?? ''}'.trim(),
              'nameCkb': '${b['nameCkb'] ?? ''}'.trim(),
              'address': '${b['address'] ?? ''}'.trim(),
              'latitude': b['latitude'],
              'longitude': b['longitude'],
            })
        .where((b) =>
            (b['name'] as String).isNotEmpty ||
            (b['nameCkb'] as String).isNotEmpty ||
            (b['address'] as String).isNotEmpty)
        .toList();
    await _saveSetting({'storeBranches': jsonEncode(cleaned)});
  }

  Future<void> _editText({
    required String key,
    required String title,
    required String current,
    int maxLines = 1,
    TextInputType? keyboardType,
  }) async {
    if (!ensurePhoneVerified(context, ref)) return;
    final strings = ref.read(stringsProvider);
    final controller = TextEditingController(text: current);
    final next = await showAppFormSheetValue(
      context: context,
      title: Text(title),
      cancelLabel: strings.tr('cancel'),
      saveLabel: strings.tr('save'),
      value: () => controller.text.trim(),
      body: (ctx, _) => LaniTextField(
        controller: controller,
        label: title,
        maxLines: maxLines,
        keyboardType: keyboardType ?? TextInputType.text,
      ),
    );
    if (next == null || !mounted) return;
    await _saveSetting({key: next});
  }

  String? _resolveMediaUrl(String? url) {
    final raw = (url ?? '').trim();
    if (raw.isEmpty) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    if (raw.startsWith('/')) return '${ApiConstants.baseUrl}$raw';
    return raw;
  }

  Future<void> _changeStoreLogo(String current) async {
    if (!ensurePhoneVerified(context, ref)) return;
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 88,
    );
    if (file == null) return;
    try {
      final bytes = await file.readAsBytes();
      final dataUrl = 'data:image/jpeg;base64,${base64Encode(bytes)}';
      await _saveSetting({'companyLogo': dataUrl});
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _captureSupplierIdCards() async {
    if (!ensurePhoneVerified(context, ref)) return;
    final strings = ref.read(stringsProvider);
    final photos = await openIdCardScanner(context);
    if (photos == null || !mounted || !photos.isComplete) return;
    try {
      final api = ref.read(sellerApiProvider);
      await api.uploadSellerKycDocument(
        kind: 'NATIONAL_ID_FRONT',
        dataUrl:
            'data:image/jpeg;base64,${base64Encode(photos.frontBytes)}',
      );
      await api.uploadSellerKycDocument(
        kind: 'NATIONAL_ID_BACK',
        dataUrl: 'data:image/jpeg;base64,${base64Encode(photos.backBytes)}',
      );
      if (mounted) {
        ApiErrors.showMessage(context, strings.tr('id_scan_saved'));
        context.push('/kyc');
      }
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<String?> _pickOption({
    required String title,
    required List<String> options,
    required String current,
  }) {
    return showLaniOptionSheet<String>(
      context: context,
      title: title,
      selected: current,
      options: [
        for (final opt in options) (value: opt, label: opt),
      ],
    );
  }

  Future<void> _setLanguage(AppLang lang, {required bool canPersist}) async {
    await ref.read(localeProvider.notifier).setLang(lang);
    if (!canPersist || !mounted) return;
    if (!ensurePhoneVerified(context, ref)) return;
    try {
      await _saveSetting({'sysLang': lang.code}, showSaved: false);
    } catch (_) {
      /* local already applied */
    }
  }

  Future<void> _setUiFont(LaniUiFont font, {required bool canPersist}) async {
    final lang = ref.read(localeProvider);
    // Always persist locally so reopen keeps the choice.
    await ref.read(uiFontProvider.notifier).setForLang(lang.code, font);
    if (!canPersist || !mounted) return;
    if (!ensurePhoneVerified(context, ref)) return;
    final key = switch (lang) {
      AppLang.en => 'sysFontEn',
      AppLang.ar => 'sysFontAr',
      AppLang.ckb || AppLang.bad => 'sysFontCkb',
    };
    try {
      await _saveSetting({key: font.id}, showSaved: false);
    } catch (_) {
      /* local already applied */
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final async = ref.watch(settingsProvider);
    final rateAsync = ref.watch(exchangeRateProvider);
    final user = ref.watch(authProvider).user;
    final canEdit = user?.hasPermission('settings.write') ?? false;
    final lang = ref.watch(localeProvider);
    final uiFont = ref.watch(uiFontProvider).forLang(lang.code);
    final money = NumberFormat.decimalPattern();

    ref.listen(settingsProvider, (prev, next) {
      next.whenData((rows) {
        if (mounted) _hydratePrefsFromApi(_mapOf(rows));
      });
    });

    return FScaffold(
      header: SellerTopBar(
        showBack: true,
        title: strings.tr('store_settings'),
      ),
      childPad: false,
      child: AsyncBody(
        async: async,
        onRetry: () => ref.invalidate(settingsProvider),
        builder: (rows) {
          final map = _mapOf(rows);

          final city = _get(map, 'sysExchangeCity', 'Erbil');
          final currency = _get(map, 'sysExchangeCurrency', 'IQD').toUpperCase();
          final paused = _truthy(map['sysStorePaused']);
          final company = _get(map, 'companyName');
          final companyLogo = _get(map, 'companyLogo');
          final supportPhone = _get(map, 'sysSupportPhone');
          final supportWa = _get(map, 'sysSupportWhatsapp');
          final storeBranchesRaw = _get(map, 'storeBranches', '[]');

          return RefreshIndicator(
            color: LaniColors.primary,
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                // —— About / updates (first so desktop users see it) ——
                LaniFadeRise(
                  child: LaniTgSection(
                  header: strings.tr('sec_about'),
                  children: [
                    LaniTgCell(
                      leading: Icon(
                        FLucideIcons.refreshCw,
                        color: LaniColors.textMuted,
                        size: 22,
                      ),
                      title: strings.tr('settings_check_update'),
                      subtitle: strings.tr('settings_check_update_sub'),
                      onTap: () async {
                        LaniMotion.mediumHaptic();
                        await AppUpdateGate.checkAndPrompt(
                          context,
                          ref,
                          ignoreSoftDismiss: true,
                          notifyIfCurrent: true,
                        );
                      },
                    ),
                    LaniTgCell(
                      leading: Icon(
                        FLucideIcons.layers,
                        color: LaniColors.textMuted,
                        size: 22,
                      ),
                      title: 'Liquid Glass Lab',
                      subtitle: 'Kyant buttons, tabs, toggle, settings',
                      onTap: () async {
                        LaniMotion.mediumHaptic();
                        await LaniGlassLabLauncher.open();
                      },
                    ),
                    LaniTgCell(
                      title: strings.tr('app_name'),
                      subtitle:
                          '${strings.tr('about_app')}\n${strings.tr('about_meta', {'version': ApiConstants.appVersion})}',
                      showDivider: false,
                      trailing: const SizedBox.shrink(),
                    ),
                  ],
                ),
                ),

                const SizedBox(height: 10),
                // —— Store status ——
                LaniFadeRise(
                  delay: const Duration(milliseconds: 40),
                  child: LaniTgSection(
                  header: strings.tr('sec_store_status'),
                  children: [
                    LaniSwitchTile(
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: laniToneBg(
                              paused ? LaniTone.warning : LaniTone.success,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            paused
                                ? FLucideIcons.pause
                                : FLucideIcons.store,
                            color: laniToneFg(
                              paused ? LaniTone.warning : LaniTone.success,
                            ),
                            size: 20,
                          ),
                        ),
                        title: strings.tr('pause_store'),
                        subtitle: strings.tr('pause_store_hint'),
                        value: paused,
                        enabled: canEdit,
                        onChange: !canEdit
                            ? null
                            : (v) async {
                                try {
                                  await _saveSetting({
                                    'sysStorePaused': v ? 'true' : 'false',
                                  });
                                } catch (_) {}
                              },
                      ),
                      const Divider(height: 1),
                      LaniTgCell(
                        title: strings.tr('company_name'),
                        subtitle: company.isEmpty ? '—' : company,
                        showDivider: true,
                        onTap: !canEdit
                            ? null
                            : () => _editText(
                                  key: 'companyName',
                                  title: strings.tr('company_name'),
                                  current: company,
                                ),
                        trailing: canEdit
                            ? Icon(
                                FLucideIcons.pencil,
                                color: LaniColors.textMuted,
                                size: 18,
                              )
                            : const SizedBox.shrink(),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _StoreLogoThumb(
                              url: _resolveMediaUrl(companyLogo),
                              size: 72,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${strings.tr('store_logo')} *',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: companyLogo.isEmpty
                                          ? LaniColors.danger
                                          : LaniColors.text,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    companyLogo.isEmpty
                                        ? strings.tr('store_logo_required_hint')
                                        : strings.tr('store_logo_hint'),
                                    style: TextStyle(
                                      color: companyLogo.isEmpty
                                          ? LaniColors.danger
                                          : LaniColors.textSecondary,
                                      fontSize: 12.5,
                                      height: 1.35,
                                    ),
                                  ),
                                  if (canEdit) ...[
                                    const SizedBox(height: 10),
                                    LaniOutlineButton(
                                      label: companyLogo.isEmpty
                                          ? strings.tr('upload_store_logo')
                                          : strings.tr('change_store_logo'),
                                      expand: false,
                                      onPress: () =>
                                          _changeStoreLogo(companyLogo),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (companyLogo.isEmpty && canEdit)
                        const SizedBox(height: 4),
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              strings.tr('id_scan_supplier_section'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: LaniColors.text,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              strings.tr('id_scan_supplier_hint'),
                              style: TextStyle(
                                color: LaniColors.textSecondary,
                                fontSize: 12.5,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: _IdCardThumb(
                                    label: strings.tr('id_scan_side_front'),
                                    url: _resolveMediaUrl(
                                      _get(map, 'idCardFront'),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _IdCardThumb(
                                    label: strings.tr('id_scan_side_back'),
                                    url: _resolveMediaUrl(
                                      _get(map, 'idCardBack'),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (canEdit) ...[
                              const SizedBox(height: 10),
                              LaniOutlineButton(
                                label: strings.tr('id_scan_cta'),
                                expand: false,
                                onPress: _captureSupplierIdCards,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      LaniTgCell(
                        title: 'Public city',
                        subtitle: () {
                          final v = _get(map, 'publicCity');
                          return v.isEmpty ? '—' : v;
                        }(),
                        showDivider: true,
                        onTap: !canEdit
                            ? null
                            : () => _editText(
                                  key: 'publicCity',
                                  title: 'Public city',
                                  current: _get(map, 'publicCity'),
                                ),
                        trailing: canEdit
                            ? Icon(
                                FLucideIcons.pencil,
                                color: LaniColors.textMuted,
                                size: 18,
                              )
                            : const SizedBox.shrink(),
                      ),
                      LaniTgCell(
                        title: 'Public bio (EN)',
                        subtitle: () {
                          final v = _get(map, 'publicBioEn');
                          return v.isEmpty ? '—' : v;
                        }(),
                        showDivider: true,
                        onTap: !canEdit
                            ? null
                            : () => _editText(
                                  key: 'publicBioEn',
                                  title: 'Public bio (EN)',
                                  current: _get(map, 'publicBioEn'),
                                  maxLines: 4,
                                ),
                        trailing: canEdit
                            ? Icon(
                                FLucideIcons.pencil,
                                color: LaniColors.textMuted,
                                size: 18,
                              )
                            : const SizedBox.shrink(),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(0, 8, 0, 4),
                        child: Text(
                          'Buyers contact you only via Ask about product (no phone or chat on the storefront).',
                          style: TextStyle(
                            color: LaniColors.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      LaniTgCell(
                        title: strings.tr('support_phone'),
                        subtitle: supportPhone.isEmpty ? '—' : supportPhone,
                        showDivider: true,
                        onTap: !canEdit
                            ? null
                            : () => _editText(
                                  key: 'sysSupportPhone',
                                  title: strings.tr('support_phone'),
                                  current: supportPhone,
                                  keyboardType: TextInputType.phone,
                                ),
                        trailing: canEdit
                            ? Icon(
                                FLucideIcons.pencil,
                                color: LaniColors.textMuted,
                                size: 18,
                              )
                            : const SizedBox.shrink(),
                      ),
                      LaniTgCell(
                        title: strings.tr('support_whatsapp'),
                        subtitle: supportWa.isEmpty ? '—' : supportWa,
                        showDivider: true,
                        onTap: !canEdit
                            ? null
                            : () => _editText(
                                  key: 'sysSupportWhatsapp',
                                  title: strings.tr('support_whatsapp'),
                                  current: supportWa,
                                  keyboardType: TextInputType.phone,
                                ),
                        trailing: canEdit
                            ? Icon(
                                FLucideIcons.pencil,
                                color: LaniColors.textMuted,
                                size: 18,
                              )
                            : const SizedBox.shrink(),
                      ),
                      LaniTgCell(
                        title: strings.tr('store_branches'),
                        subtitle: strings.tr('store_branches_hint'),
                        showDivider: false,
                        onTap: !canEdit
                            ? null
                            : () => _editBranches(storeBranchesRaw),
                        trailing: canEdit
                            ? Icon(
                                FLucideIcons.mapPin,
                                color: LaniColors.textMuted,
                                size: 18,
                              )
                            : const SizedBox.shrink(),
                      ),
                  ],
                ),
                ),

                const SizedBox(height: 4),
                // —— Store badges (paid) ——
                LaniFadeRise(
                  delay: const Duration(milliseconds: 80),
                  child: LaniTgSection(
                  header: strings.tr('store_badges'),
                  children: [
                    LaniTgCell(
                      title: strings.tr('badge_verified'),
                      subtitle: strings.tr('badge_verified_hint'),
                      showDivider: true,
                      onTap: !canEdit
                          ? null
                          : () {
                              context.push(
                                '/promote',
                                extra: {
                                  'productId': '',
                                  'productName': '',
                                },
                              );
                            },
                      trailing: Icon(
                        FLucideIcons.badgeCheck,
                        color: LaniColors.primary,
                      ),
                    ),
                    LaniTgCell(
                      title: strings.tr('badge_fast'),
                      subtitle: strings.tr('badge_fast_hint'),
                      showDivider: false,
                      onTap: !canEdit
                          ? null
                          : () {
                              context.push(
                                '/promote',
                                extra: {
                                  'productId': '',
                                  'productName': '',
                                },
                              );
                            },
                      trailing: Icon(
                        FLucideIcons.zap,
                        color: LaniColors.primary,
                      ),
                    ),
                  ],
                ),
                ),

                const SizedBox(height: 4),
                // —— Money ——
                LaniFadeRise(
                  delay: const Duration(milliseconds: 120),
                  child: LaniTgSection(
                  header: strings.tr('sec_money'),
                  children: [
                    LaniTgCell(
                      title: strings.tr('lbl_exchange_city'),
                      subtitle: city,
                      showDivider: true,
                      onTap: !canEdit
                          ? null
                          : () async {
                              final options = {
                                ..._nrxCities,
                                if (city.isNotEmpty) city,
                              }.toList();
                              final next = await _pickOption(
                                title: strings.tr('lbl_exchange_city'),
                                options: options,
                                current: city,
                              );
                              if (next == null || next == city) return;
                              try {
                                await _saveSetting(
                                  {'sysExchangeCity': next},
                                  alsoInvalidateExchangeRate: true,
                                );
                              } catch (_) {}
                            },
                      trailing: canEdit
                          ? Icon(
                              FLucideIcons.pencil,
                              color: LaniColors.textMuted,
                              size: 18,
                            )
                          : const SizedBox.shrink(),
                    ),
                    LaniTgCell(
                      title: strings.tr('lbl_exchange_currency'),
                      subtitle: currency,
                      showDivider: false,
                      onTap: !canEdit
                          ? null
                          : () async {
                              final options = {
                                ..._currencies,
                                if (currency.isNotEmpty) currency,
                              }.toList();
                              final next = await _pickOption(
                                title: strings.tr('lbl_exchange_currency'),
                                options: options,
                                current: currency,
                              );
                              if (next == null || next == currency) return;
                              try {
                                await _saveSetting(
                                  {'sysExchangeCurrency': next},
                                  alsoInvalidateExchangeRate: true,
                                );
                              } catch (_) {}
                            },
                      trailing: canEdit
                          ? Icon(
                              FLucideIcons.pencil,
                              color: LaniColors.textMuted,
                              size: 18,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
                ),
                const SizedBox(height: 10),
                rateAsync.when(
                  data: (rate) {
                    return LaniPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                FLucideIcons.arrowLeftRight,
                                size: 20,
                                color: LaniColors.primary,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                strings.tr('exchange_rate'),
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: LaniColors.text,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: LaniColors.background,
                              borderRadius:
                                  BorderRadius.circular(AppTheme.radiusSm),
                              border: Border.all(color: LaniColors.border),
                            ),
                            child: Text(
                              [
                                '1 USD = ${money.format(rate.usdToIqd)} IQD',
                                if (city.isNotEmpty) city,
                                currency,
                                if (rate.source.isNotEmpty) rate.source,
                              ].join(' · '),
                              style: TextStyle(
                                color: LaniColors.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                  loading: () => LaniPanel(
                    child: SizedBox(
                      height: 48,
                      child: Center(child: FCircularProgress()),
                    ),
                  ),
                  error: (_, _) => LaniPanel(
                    child: Text(
                      strings.tr('exchange_rate'),
                      style: TextStyle(color: LaniColors.textMuted),
                    ),
                  ),
                ),

                const SizedBox(height: 18),
                // —— Preferences ——
                LaniSectionTitle(strings.tr('sec_preferences')),
                LaniPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        strings.tr('language'),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: LaniColors.text,
                        ),
                      ),
                      const SizedBox(height: 10),
                      LaniChoiceGroup(
                        children: [
                          for (final l in AppLang.picker)
                            LaniFilterChip(
                              label: l.nativeLabel,
                              selected: lang == l,
                              onSelected: (_) => _setLanguage(
                                l,
                                canPersist: canEdit,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        strings.tr('ui_font'),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: LaniColors.text,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        strings.tr('ui_font_hint'),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: LaniColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      LaniChoiceGroup(
                        children: [
                          for (final font in LaniUiFont.settingsChoices)
                            LaniFilterChip(
                              label: font.labelFor(lang.code),
                              selected: uiFont == font,
                              onSelected: (_) => _setUiFont(
                                font,
                                canPersist: canEdit,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                LaniPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.tr('sec_notifications'),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: LaniColors.text,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        strings.tr('notif_prefs_hint'),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: LaniColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const _NotifPrefsPanel(),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _NotifPrefsPanel extends ConsumerStatefulWidget {
  const _NotifPrefsPanel();

  @override
  ConsumerState<_NotifPrefsPanel> createState() => _NotifPrefsPanelState();
}

class _NotifPrefsPanelState extends ConsumerState<_NotifPrefsPanel> {
  static const _prefsKey = 'seller_notif_prefs';
  static const _keys = <String>[
    'new_order',
    'order_status',
    'order_cancelled',
    'payment_received',
    'chat_message',
    'low_stock',
    'review_received',
    'staff_login',
  ];
  Map<String, bool> _prefs = {
    for (final k in _keys) k: k != 'staff_login',
    'orders': true,
    'chat': true,
    'stock': true,
  };
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_prefsKey);
    if (raw != null) {
      try {
        final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        _prefs = {
          for (final e in _prefs.entries)
            e.key: map[e.key] is bool ? map[e.key] as bool : e.value,
        };
      } catch (_) {}
    }
    try {
      final remote = await ref.read(sellerApiProvider).getNotifPrefs();
      _prefs = {
        for (final e in _prefs.entries) e.key: remote[e.key] ?? e.value,
      };
      // Legacy → fine-grained
      if (remote.containsKey('orders') && !remote.containsKey('new_order')) {
        _prefs['new_order'] = remote['orders'] ?? true;
        _prefs['order_status'] = remote['orders'] ?? true;
      }
      if (remote.containsKey('chat') && !remote.containsKey('chat_message')) {
        _prefs['chat_message'] = remote['chat'] ?? true;
      }
      if (remote.containsKey('stock') && !remote.containsKey('low_stock')) {
        _prefs['low_stock'] = remote['stock'] ?? true;
      }
      await sp.setString(_prefsKey, jsonEncode(_prefs));
      ref.read(liveAlarmProvider).applyNotifPrefs(_prefs);
    } catch (_) {
      /* keep local cache */
    }
    if (mounted) setState(() => _loaded = true);
  }

  Future<void> _set(String key, bool value) async {
    if (!ensurePhoneVerified(context, ref)) return;
    final next = {..._prefs, key: value};
    // Keep legacy mirrors in sync
    if (key == 'new_order' || key == 'order_status' || key == 'order_cancelled') {
      next['orders'] = (next['new_order'] ?? true) ||
          (next['order_status'] ?? true) ||
          (next['order_cancelled'] ?? true);
    }
    if (key == 'chat_message') next['chat'] = value;
    if (key == 'low_stock') next['stock'] = value;
    setState(() => _prefs = next);
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_prefsKey, jsonEncode(next));
    ref.read(liveAlarmProvider).applyNotifPrefs(next);
    try {
      await ref.read(sellerApiProvider).updateNotifPrefs(next);
    } catch (e) {
      if (mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    if (!_loaded) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Center(child: FCircularProgress()),
      );
    }
    Widget tile(String key, String labelKey) {
      return LaniSwitchTile(
        title: strings.tr(labelKey),
        value: _prefs[key] ?? true,
        onChange: (v) => _set(key, v),
      );
    }

    return Column(
      children: [
        tile('new_order', 'pref_new_order'),
        tile('order_status', 'pref_order_status'),
        tile('order_cancelled', 'pref_order_cancelled'),
        tile('payment_received', 'pref_payment_received'),
        tile('low_stock', 'pref_stock'),
        tile('review_received', 'pref_review_received'),
        tile('staff_login', 'pref_staff_login'),
      ],
    );
  }
}

class _StoreLogoThumb extends StatelessWidget {
  const _StoreLogoThumb({this.url, this.size = 44});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final resolved = (url ?? '').trim();
    const fallbackAsset = 'assets/brand/default-store-logo-LM.png';

    Widget frame(Widget child) => ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: size,
            height: size,
            child: child,
          ),
        );

    Widget placeholder() => frame(
          Container(
            color: LaniColors.primarySoft,
            padding: EdgeInsets.all(size * 0.14),
            child: Image.asset(
              fallbackAsset,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => Icon(
                FLucideIcons.store,
                color: LaniColors.primary,
                size: size * 0.45,
              ),
            ),
          ),
        );

    if (resolved.isEmpty) return placeholder();

    // Settings may persist logos as data: URLs — CachedNetworkImage can't load those.
    if (resolved.startsWith('data:image')) {
      try {
        final b64 = resolved.split(',').last;
        final bytes = base64Decode(b64);
        return frame(
          Image.memory(
            bytes,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => placeholder(),
          ),
        );
      } catch (_) {
        return placeholder();
      }
    }

    return frame(
      CachedNetworkImage(
        imageUrl: resolved,
        httpHeaders: networkImageHeadersFor(resolved),
        fit: BoxFit.cover,
        placeholder: (_, _) => Container(color: LaniColors.primarySoft),
        errorWidget: (_, _, _) => placeholder(),
      ),
    );
  }
}

class _IdCardThumb extends StatelessWidget {
  const _IdCardThumb({required this.label, this.url});

  final String label;
  final String? url;

  @override
  Widget build(BuildContext context) {
    final resolved = (url ?? '').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: LaniColors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        AspectRatio(
          aspectRatio: 85.6 / 54,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: resolved.isEmpty
                ? ColoredBox(
                    color: LaniColors.primarySoft,
                    child: Icon(
                      FLucideIcons.idCard,
                      color: LaniColors.primary,
                    ),
                  )
                : resolved.startsWith('data:image')
                    ? Image.memory(
                        base64Decode(resolved.split(',').last),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => ColoredBox(
                          color: LaniColors.primarySoft,
                          child: Icon(
                            FLucideIcons.idCard,
                            color: LaniColors.primary,
                          ),
                        ),
                      )
                    : CachedNetworkImage(
                        imageUrl: resolved,
                        httpHeaders: networkImageHeadersFor(resolved),
                        fit: BoxFit.cover,
                        placeholder: (_, _) =>
                            Container(color: LaniColors.primarySoft),
                        errorWidget: (_, _, _) => ColoredBox(
                          color: LaniColors.primarySoft,
                          child: Icon(
                            FLucideIcons.idCard,
                            color: LaniColors.primary,
                          ),
                        ),
                      ),
          ),
        ),
      ],
    );
  }
}
