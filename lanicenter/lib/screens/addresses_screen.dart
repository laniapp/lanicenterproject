// File: lib/screens/addresses_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lanicenter/core/theme/app_theme.dart';
import 'package:lanicenter/core/utils/api_errors.dart';
import 'package:lanicenter/core/utils/governorates.dart';
import 'package:lanicenter/core/utils/input_validators.dart';
import 'package:lanicenter/l10n/app_locale.dart';
import 'package:lanicenter/providers/app_providers.dart';
import 'package:lanicenter/services/address_service.dart';
import 'package:lanicenter/widgets/intl_phone_field.dart';
import 'package:lanicenter/widgets/native_glass/native_glass_tab_bar.dart';
import 'package:lanicenter/widgets/state_views.dart';
import 'package:lani_map/lani_map.dart';

class AddressesScreen extends ConsumerStatefulWidget {
  const AddressesScreen({super.key});

  @override
  ConsumerState<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends ConsumerState<AddressesScreen> {
  List<SavedAddress> _items = const [];
  bool _loading = true;

  AddressService get _svc => AddressService(ref.read(apiClientProvider));

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    final list = await _svc.load(preferRemote: true);
    if (!mounted) return;
    setState(() {
      _items = list;
      _loading = false;
    });
  }

  Future<void> _openEditor([SavedAddress? existing]) async {
    final s = ref.read(stringsProvider);
    final result = await showLaniSheet<SavedAddress>(
      context: context,
      framed: true,
      expandBody: true,
      mainAxisMaxRatio: 0.94,
      builder: (_) => _AddressEditorSheet(initial: existing, strings: s),
    );
    if (result == null || !mounted) return;
    try {
      await _svc.upsert(result);
      if (!mounted) return;
      showLaniToast(context, title: s.tr('address_saved'));
      await _reload();
    } catch (e) {
      if (!mounted) return;
      showLaniErrorToast(context, ApiErrors.message(e, s.valueOrNull));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    return LaniPage(
      nested: true,
      childPad: false,
      title: Text(s.tr('saved_addresses')),
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/profile');
        }
      },
      footer: _loading || _items.isEmpty
          ? null
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: LaniPrimaryButton(
                icon: FLucideIcons.mapPinPlus,
                label: s.tr('add_address'),
                onPress: () => _openEditor(),
              ),
            ),
      child: _loading
          ? const LoadingScaffold()
          : _items.isEmpty
              ? EmptyState(
                  message: s.tr('no_saved_addresses'),
                  icon: FLucideIcons.mapPinOff,
                  lottie: LaniLottieAsset.delivery,
                  actionLabel: s.tr('add_address'),
                  onAction: () => _openEditor(),
                )
              : ListView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    16,
                    16,
                    NativeGlassTabBar.contentBottomPadding(context),
                  ),
                  children: [
                    LaniFadeRise(
                      child: LaniTgSection(
                        children: [
                          for (var i = 0; i < _items.length; i++)
                            Builder(
                              builder: (context) {
                                final a = _items[i];
                                final point = a.geoPoint;
                                return LaniFadeRise(
                                  delay: Duration(
                                    milliseconds: 28 * i.clamp(0, 14),
                                  ),
                                  child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    LaniTgCell(
                                      title: a.fullName,
                                      subtitle: [
                                        a.phone,
                                        '${a.governorate} · ${a.district}',
                                        a.landmark,
                                      ].join(' · '),
                                      leading: Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          color: laniToneBg(LaniTone.primary),
                                          borderRadius:
                                              BorderRadius.circular(22),
                                          boxShadow: LaniSurfaces.elevationSoft,
                                        ),
                                        child: Icon(
                                          FLucideIcons.mapPin,
                                          color: Theme.of(context).colorScheme.primary,
                                          size: 22,
                                        ),
                                      ),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (a.isDefault)
                                            LaniStatusBadge(
                                              label: s.tr('set_default_address'),
                                              tone: LaniTone.primary,
                                            ),
                                          LaniSpringTap(
                                            onTap: () => _openEditor(a),
                                            child: const Padding(
                                              padding: EdgeInsets.all(8),
                                              child: Icon(
                                                FLucideIcons.pencil,
                                                size: 18,
                                              ),
                                            ),
                                          ),
                                          LaniSpringTap(
                                            onTap: () async {
                                              await _svc.delete(a.id);
                                              await _reload();
                                            },
                                            child: Padding(
                                              padding: const EdgeInsets.all(8),
                                              child: Icon(
                                                FLucideIcons.trash2,
                                                size: 18,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .error,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      onTap: () => _openEditor(a),
                                      showDivider:
                                          point == null && i < _items.length - 1,
                                    ),
                                    if (point != null) ...[
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          14,
                                          0,
                                          14,
                                          10,
                                        ),
                                        child: LaniStaticMapPreview(
                                          point: point,
                                          height: 160,
                                          markerColor: LaniColors.primary,
                                        ),
                                      ),
                                      if (i < _items.length - 1)
                                        const LaniDivider(),
                                    ],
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
    );
  }
}

class _AddressEditorSheet extends StatefulWidget {
  const _AddressEditorSheet({required this.strings, this.initial});

  final AsyncValue<AppStrings> strings;
  final SavedAddress? initial;

  @override
  State<_AddressEditorSheet> createState() => _AddressEditorSheetState();
}

class _AddressEditorSheetState extends State<_AddressEditorSheet> {
  late final TextEditingController _name;
  late final IntlPhoneController _phone;
  late final TextEditingController _gov;
  late final TextEditingController _district;
  late final TextEditingController _landmark;
  late bool _isDefault;
  double? _latitude;
  double? _longitude;
  String? _phoneError;

  @override
  void initState() {
    super.initState();
    final a = widget.initial;
    _name = TextEditingController(text: a?.fullName ?? '');
    _phone = IntlPhoneController(initialFull: a?.phone ?? '');
    _gov = TextEditingController(text: a?.governorate ?? '');
    _district = TextEditingController(text: a?.district ?? '');
    _landmark = TextEditingController(text: a?.landmark ?? '');
    _isDefault = a?.isDefault ?? false;
    _latitude = a?.latitude;
    _longitude = a?.longitude;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _gov.dispose();
    _district.dispose();
    _landmark.dispose();
    super.dispose();
  }

  /// Iraqi picker uses the strict local check; other countries fall back to
  /// length-against-dial and a minimum 8-digit E.164 sanity guard.
  String? _validatePhone(String message) {
    if (_phone.country.iso == 'IQ') {
      return InputValidators.iraqPhone(_phone.fullDigits, message);
    }
    final national = _phone.national;
    final country = _phone.country;
    if (national.length < country.min || national.length > country.max) {
      return message;
    }
    if (_phone.fullDigits.length < 8) return message;
    return null;
  }

  bool _validateAllFields() {
    final s = widget.strings;
    final phoneErr = _validatePhone(s.tr('validation_phone'));
    if (phoneErr != null) {
      setState(() => _phoneError = phoneErr);
      return false;
    }
    final err = InputValidators.requiredMin(
          _name.text,
          2,
          s.tr('validation_name'),
        ) ??
        InputValidators.requiredMin(_gov.text, 2, s.tr('required')) ??
        InputValidators.requiredMin(_district.text, 2, s.tr('required')) ??
        InputValidators.requiredMin(_landmark.text, 2, s.tr('required'));
    if (err != null) {
      showLaniErrorToast(context, err);
      return false;
    }
    if (_phoneError != null) setState(() => _phoneError = null);
    return true;
  }

  Future<void> _pickPin() async {
    final s = widget.strings;
    final lang = s.valueOrNull?.lang ?? AppLang.ckb;
    final result = await LaniPinPicker.open(
      context,
      initial: GeoPoint.tryParse(latitude: _latitude, longitude: _longitude),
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
      autoLocate: _latitude == null || _longitude == null,
      accentColor: LaniColors.primary,
      acceptLanguage: nominatimAcceptLanguage(lang),
    );
    if (result == null || !mounted) return;
    setState(() {
      _latitude = result.point.latitude;
      _longitude = result.point.longitude;
      // Always refresh labels from the new pin (platform geocoder).
      if (result.governorate?.isNotEmpty ?? false) {
        _gov.text = localizeGovernorate(result.governorate!, lang);
      }
      if (result.district?.isNotEmpty ?? false) {
        _district.text = result.district!;
      }
      if (result.landmark?.isNotEmpty ?? false) {
        _landmark.text = result.landmark!;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final bottom = laniSheetBottomInset(context, breath: 8);
    final point = GeoPoint.tryParse(latitude: _latitude, longitude: _longitude);
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.initial == null
                          ? s.tr('add_address')
                          : s.tr('edit_address'),
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const LaniFieldGap(),
                    LaniTextField(
                      controller: _name,
                      label: s.tr('full_name'),
                      hint: s.tr('full_name'),
                    ),
                    const LaniFieldGap(),
                    IntlPhoneField(
                      controller: _phone,
                      iraqOnly: true,
                      label: s.tr('phone'),
                      decoration: InputDecoration(
                        labelText: s.tr('phone'),
                        hintText: '770 123 4567',
                        errorText: _phoneError,
                      ),
                      onChanged: (_) {
                        if (_phoneError != null) {
                          setState(() => _phoneError = null);
                        }
                      },
                    ),
                    if (_phoneError != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        _phoneError!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const LaniFieldGap(),
                    LaniTextField(
                      controller: _gov,
                      label: s.tr('governorate'),
                      hint: s.tr('governorate'),
                    ),
                    const LaniFieldGap(),
                    LaniTextField(
                      controller: _district,
                      label: s.tr('district'),
                      hint: s.tr('district'),
                    ),
                    const LaniFieldGap(),
                    LaniTextField(
                      controller: _landmark,
                      label: s.tr('landmark'),
                      hint: s.tr('landmark'),
                    ),
                    const LaniFieldGap(),
                    if (point != null) ...[
                      LaniMapView(
                        markers: [LaniMapMarker(point: point)],
                        initialCenter: point,
                        initialZoom: 15,
                        height: 140,
                        interactive: false,
                        fitBounds: false,
                        markerColor: LaniColors.primary,
                      ),
                      const LaniFieldGap(),
                    ],
                    LaniOutlineButton(
                      label: point == null
                          ? s.tr('pin_on_map')
                          : s.tr('edit_map_pin'),
                      onPress: _pickPin,
                    ),
                    LaniSwitchTile(
                      title: s.tr('set_default_address'),
                      value: _isDefault,
                      onChange: (v) => setState(() => _isDefault = v),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(top: 8, bottom: bottom),
              child: LaniPrimaryButton(
                icon: FLucideIcons.check,
                label: s.tr('save_address'),
                onPress: () {
                  if (!_validateAllFields()) return;
                  HapticFeedback.selectionClick();
                  Navigator.pop(
                    context,
                    SavedAddress(
                      id: widget.initial?.id ?? '',
                      fullName: _name.text.trim(),
                      phone: _phone.fullDigits,
                      governorate: _gov.text.trim(),
                      district: _district.text.trim(),
                      landmark: _landmark.text.trim(),
                      latitude: _latitude,
                      longitude: _longitude,
                      isDefault: _isDefault,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
