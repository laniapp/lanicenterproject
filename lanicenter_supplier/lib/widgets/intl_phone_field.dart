import 'package:flutter/material.dart';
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
    _national = parsed.national;
    notifyListeners();
  }

  void setCountry(PhoneCountry country) {
    if (_country.iso == country.iso && _country.dial == country.dial) return;
    _country = country;
    notifyListeners();
  }

  void setNational(String national) {
    final next = digitsOnly(national);
    if (next == _national) return;
    _national = next;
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
  });

  final IntlPhoneController? controller;
  final String? initialFull;
  final String? label;
  final ValueChanged<String>? onChanged;
  final bool enabled;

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
    _nationalCtrl = TextEditingController(text: _c.national);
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
  }

  void _onControllerChanged() {
    if (!mounted) return;
    if (_nationalCtrl.text != _c.national) {
      _nationalCtrl.value = TextEditingValue(
        text: _c.national,
        selection: TextSelection.collapsed(offset: _c.national.length),
      );
    }
    setState(() {});
    widget.onChanged?.call(_c.fullDigits);
  }

  void _syncNationalText() {
    _nationalCtrl.text = _c.national;
  }

  @override
  void dispose() {
    _c.removeListener(_onControllerChanged);
    _nationalCtrl.dispose();
    if (_ownsController) _owned.dispose();
    super.dispose();
  }

  Future<void> _pickCountry() async {
    if (!widget.enabled) return;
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

  Widget _countryPrefix(PhoneCountry country) {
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
        controller: _nationalCtrl,
        enabled: widget.enabled,
        keyboardType: TextInputType.phone,
        prefix: _countryPrefix(country),
        onChanged: (v) => _c.setNational(v),
      ),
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
