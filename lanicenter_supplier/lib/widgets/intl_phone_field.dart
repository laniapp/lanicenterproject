import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/core/phone/phone_countries.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';

/// Holds dial+national digits for form submit (website auth-ui parity).
class IntlPhoneController extends ChangeNotifier {
  IntlPhoneController({String? initialFull}) {
    setFull(initialFull ?? '');
  }

  PhoneCountry _country = kPhoneCountries.first;
  String _national = '';

  PhoneCountry get country => _country;
  String get national => _national;

  /// Dial + national digits (no `+`).
  String get fullDigits => fullE164Digits(_country.dial, _national);

  /// Alias used by some callers.
  String get text => fullDigits;

  void setFull(String raw) {
    final parsed = parseFullPhone(raw);
    _country = parsed.country;
    _national = _country.iso == 'IQ'
        ? normalizeIqNationalDigits(parsed.national)
        : parsed.national;
    notifyListeners();
  }

  void setCountry(PhoneCountry country) {
    if (_country.iso == country.iso && _country.dial == country.dial) return;
    _country = country;
    if (_country.iso == 'IQ') {
      _national = normalizeIqNationalDigits(_national);
    }
    notifyListeners();
  }

  void setNational(String national) {
    var next = digitsOnly(national);
    if (_country.iso == 'IQ') {
      next = normalizeIqNationalDigits(next);
    }
    if (next == _national) return;
    _national = next;
    notifyListeners();
  }

  void lockIraq() {
    final iq = findCountryByIso('IQ');
    final changed = _country.iso != iq.iso;
    _country = iq;
    final cleaned = normalizeIqNationalDigits(_national);
    if (!changed && cleaned == _national) return;
    _national = cleaned;
    notifyListeners();
  }
}

class IntlPhoneField extends ConsumerStatefulWidget {
  const IntlPhoneField({
    super.key,
    this.controller,
    this.initialFull,
    this.label,
    this.onChanged,
    this.enabled = true,

    /// Iraq mobiles only (+964). Grouped national digits (`770 123 4567`),
    /// no trunk `0`, phone keypad.
    this.iraqOnly = false,
  });

  final IntlPhoneController? controller;
  final String? initialFull;
  final String? label;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final bool iraqOnly;

  @override
  ConsumerState<IntlPhoneField> createState() => _IntlPhoneFieldState();
}

class _IntlPhoneFieldState extends ConsumerState<IntlPhoneField> {
  late final IntlPhoneController _owned;
  late final TextEditingController _nationalCtrl;
  late final bool _ownsController;

  IntlPhoneController get _c => widget.controller ?? _owned;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _owned = IntlPhoneController(
      initialFull: widget.initialFull ?? widget.controller?.fullDigits ?? '',
    );
    if (widget.controller != null &&
        (widget.initialFull ?? '').trim().isNotEmpty) {
      widget.controller!.setFull(widget.initialFull!);
    }
    if (widget.iraqOnly) {
      _c.lockIraq();
    }
    _nationalCtrl = TextEditingController(text: _displayFromController());
    _c.addListener(_onControllerChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onChanged?.call(_c.fullDigits);
    });
  }

  @override
  void didUpdateWidget(covariant IntlPhoneField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onControllerChanged);
      if (_ownsController) {
        // keep owned
      }
      _c.addListener(_onControllerChanged);
      _syncNationalText();
    }
    if (widget.iraqOnly && !oldWidget.iraqOnly) {
      _c.lockIraq();
      _syncNationalText();
    }
  }

  String _displayFromController() {
    if (widget.iraqOnly || _c.country.iso == 'IQ') {
      return formatIqNationalGrouped(_c.national);
    }
    return _c.national;
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final display = _displayFromController();
    if (_nationalCtrl.text != display) {
      _nationalCtrl.value = TextEditingValue(
        text: display,
        selection: TextSelection.collapsed(offset: display.length),
      );
    }
    setState(() {});
    widget.onChanged?.call(_c.fullDigits);
  }

  void _syncNationalText() {
    _nationalCtrl.text = _displayFromController();
  }

  @override
  void dispose() {
    _c.removeListener(_onControllerChanged);
    _nationalCtrl.dispose();
    if (_ownsController) _owned.dispose();
    super.dispose();
  }

  Future<void> _pickCountry() async {
    if (!widget.enabled || widget.iraqOnly) return;
    final strings = ref.read(stringsProvider);
    final lang = ref.read(localeProvider).code;
    final selected = await showLaniSheet<PhoneCountry>(
      context: context,
      builder: (ctx) => _CountryPickerSheet(
        lang: lang,
        searchHint: strings.tr('search_country'),
        currentIso: _c.country.iso,
      ),
    );
    if (selected == null || !mounted) return;
    _c.setCountry(selected);
  }

  void _onNationalChanged(String v) {
    if (widget.iraqOnly || _c.country.iso == 'IQ') {
      final digits = normalizeIqNationalDigits(v);
      final display = formatIqNationalGrouped(digits);
      if (_nationalCtrl.text != display) {
        _nationalCtrl.value = TextEditingValue(
          text: display,
          selection: TextSelection.collapsed(offset: display.length),
        );
      }
      _c.setNational(digits);
      return;
    }
    final digits = digitsOnly(v);
    if (digits != v) {
      _nationalCtrl.value = TextEditingValue(
        text: digits,
        selection: TextSelection.collapsed(offset: digits.length),
      );
    }
    _c.setNational(digits);
  }

  Widget _countryPrefix(PhoneCountry country) {
    if (widget.iraqOnly) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(flagEmoji('IQ'), style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 6),
            Text(
              '+964',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 14,
              ),
            ),
          ],
        ),
      );
    }
    return LaniSpringTap(
      enabled: widget.enabled,
      onTap: _pickCountry,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 4, end: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(flagEmoji(country.iso), style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 6),
            Text(
              '+${country.dial}',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: LaniColors.text,
                fontSize: 14,
              ),
            ),
            Icon(
              FLucideIcons.chevronDown,
              size: 18,
              color: LaniColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final country = _c.country;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: LaniTextField(
        label: widget.label,
        hint: widget.iraqOnly ? '770 123 4567' : null,
        controller: _nationalCtrl,
        enabled: widget.enabled,
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.telephoneNumber],
        enableSuggestions: false,
        autocorrect: false,
        inputFormatters: widget.iraqOnly
            ? <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]')),
                _RejectLeadingZeroFormatter(),
              ]
            : null,
        prefix: _countryPrefix(country),
        onChanged: _onNationalChanged,
      ),
    );
  }
}

/// Drops a typed leading `0` and groups Iraq nationals as `770 123 4567`.
class _RejectLeadingZeroFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = normalizeIqNationalDigits(newValue.text);
    final display = formatIqNationalGrouped(digits);
    return TextEditingValue(
      text: display,
      selection: TextSelection.collapsed(offset: display.length),
    );
  }
}

class _CountryPickerSheet extends StatefulWidget {
  const _CountryPickerSheet({
    required this.lang,
    required this.searchHint,
    required this.currentIso,
  });

  final String lang;
  final String searchHint;
  final String currentIso;

  @override
  State<_CountryPickerSheet> createState() => _CountryPickerSheetState();
}

class _CountryPickerSheetState extends State<_CountryPickerSheet> {
  String _query = '';
  late final TextEditingController _searchCtrl;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = kPhoneCountries.where((c) {
      if (q.isEmpty) return true;
      final name = c.nameFor(widget.lang).toLowerCase();
      return name.contains(q) ||
          c.en.toLowerCase().contains(q) ||
          c.iso.toLowerCase().contains(q) ||
          c.dial.contains(q);
    }).toList();

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.7,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: LaniSearchField(
                controller: _searchCtrl,
                hint: widget.searchHint,
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: filtered.length,
              itemBuilder: (ctx, i) {
                final c = filtered[i];
                final selected = c.iso == widget.currentIso;
                return LaniTgCell(
                  title: c.nameFor(widget.lang),
                  subtitle: '+${c.dial}',
                  showDivider: i < filtered.length - 1,
                  leading: Text(
                    flagEmoji(c.iso),
                    style: const TextStyle(fontSize: 22),
                  ),
                  trailing: selected
                      ? Icon(FLucideIcons.check, color: LaniColors.primary)
                      : const SizedBox.shrink(),
                  onTap: () => Navigator.pop(ctx, c),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
