import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../helpers/app_localizations.dart';
import '../providers/settings_provider.dart';

/// Beautiful live FX board for NRX Sulaymaniyah / Erbil rates.
class ExchangeRatesBoard {
  static Future<void> show(BuildContext context) {
    return showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Exchange rates',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (ctx, a1, a2) => const _ExchangeRatesBoardDialog(),
      transitionBuilder: (ctx, anim, _, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );
  }
}

class _ExchangeRatesBoardDialog extends StatefulWidget {
  const _ExchangeRatesBoardDialog();

  @override
  State<_ExchangeRatesBoardDialog> createState() =>
      _ExchangeRatesBoardDialogState();
}

class _ExchangeRatesBoardDialogState extends State<_ExchangeRatesBoardDialog>
    with SingleTickerProviderStateMixin {
  final _search = TextEditingController();
  late final TabController _tabs;
  bool _refreshing = false;

  // Calculator state
  String _fromCode = 'USD';
  String _toCode = 'IQD';
  String _amountText = '1';

  static const _currencyMeta = <String, String>{
    'USD': 'US Dollar',
    'IQD': 'Iraqi Dinar',
    'EUR': 'Euro',
    'GBP': 'British Pound',
    'CHF': 'Swiss Franc',
    'SEK': 'Swedish Krona',
    'NOK': 'Norwegian Krone',
    'DKK': 'Danish Krone',
    'PLN': 'Polish Zloty',
    'CAD': 'Canadian Dollar',
    'AUD': 'Australian Dollar',
    'NZD': 'New Zealand Dollar',
    'BRL': 'Brazilian Real',
    'MXN': 'Mexican Peso',
    'JPY': 'Japanese Yen',
    'CNY': 'Chinese Yuan',
    'INR': 'Indian Rupee',
    'SGD': 'Singapore Dollar',
    'HKD': 'Hong Kong Dollar',
    'PKR': 'Pakistani Rupee',
    'SAR': 'Saudi Riyal',
    'AED': 'UAE Dirham',
    'KWD': 'Kuwaiti Dinar',
    'OMR': 'Omani Rial',
    'QAR': 'Qatari Riyal',
    'BHD': 'Bahraini Dinar',
    'TRY': 'Turkish Lira',
    'JOD': 'Jordanian Dinar',
    'EGP': 'Egyptian Pound',
    'IRR': 'Iranian Rial',
    'MAD': 'Moroccan Dirham',
    'TND': 'Tunisian Dinar',
    'ZAR': 'South African Rand',
    'NGN': 'Nigerian Naira',
    'RUB': 'Russian Ruble',
  };

  static const _priority = [
    'IQD',
    'EUR',
    'GBP',
    'TRY',
    'AED',
    'SAR',
    'KWD',
    'JOD',
    'IRR',
    'CAD',
    'AUD',
    'CHF',
    'CNY',
    'JPY',
  ];

  static const _calcPriority = [
    'USD',
    'IQD',
    'EUR',
    'GBP',
    'TRY',
    'AED',
    'SAR',
    'KWD',
    'JOD',
    'IRR',
    'CAD',
    'AUD',
    'CHF',
    'CNY',
    'JPY',
  ];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final settings = context.read<SettingsProvider>();
      setState(() => _refreshing = true);
      await settings.refreshAllCityRates();
      if (mounted) setState(() => _refreshing = false);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _tabs.dispose();
    super.dispose();
  }

  String _fmt(double v) {
    if (v.abs() >= 1000000) {
      return v.toStringAsFixed(0);
    }
    if (v.abs() >= 1000) {
      return v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2);
    }
    if (v.abs() >= 10) return v.toStringAsFixed(2);
    if (v.abs() >= 1) return v.toStringAsFixed(3);
    if (v.abs() >= 0.01) return v.toStringAsFixed(4);
    return v.toStringAsFixed(6);
  }

  String _fmtPretty(double v) {
    final s = _fmt(v);
    final parts = s.split('.');
    final intPart = parts[0].replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (m) => ',',
    );
    if (parts.length == 1) return intPart;
    return '$intPart.${parts[1]}';
  }

  /// NRX rates are units of [code] per 1 USD.
  double _rateOf(Map<String, double> rates, String code) {
    if (code == 'USD') return 1.0;
    return rates[code] ?? 0.0;
  }

  double? _convert(Map<String, double> rates, double amount, String from, String to) {
    final fromRate = _rateOf(rates, from);
    final toRate = _rateOf(rates, to);
    if (fromRate <= 0 || toRate <= 0) return null;
    final inUsd = amount / fromRate;
    return inUsd * toRate;
  }

  List<MapEntry<String, double>> _sortedRates(Map<String, double> rates) {
    final q = _search.text.trim().toLowerCase();
    final entries = rates.entries.where((e) {
      if (e.key == 'USD') return false;
      if (q.isEmpty) return true;
      final name = (_currencyMeta[e.key] ?? '').toLowerCase();
      return e.key.toLowerCase().contains(q) || name.contains(q);
    }).toList();

    entries.sort((a, b) {
      final ai = _priority.indexOf(a.key);
      final bi = _priority.indexOf(b.key);
      if (ai >= 0 && bi >= 0) return ai.compareTo(bi);
      if (ai >= 0) return -1;
      if (bi >= 0) return 1;
      return a.key.compareTo(b.key);
    });
    return entries;
  }

  List<String> _calcCurrencies(Map<String, double> rates) {
    final codes = <String>{'USD', ...rates.keys};
    final ordered = <String>[];
    for (final c in _calcPriority) {
      if (codes.remove(c)) ordered.add(c);
    }
    ordered.addAll(codes.toList()..sort());
    return ordered;
  }

  void _pad(String key) {
    HapticFeedback.selectionClick();
    setState(() {
      if (key == 'C') {
        _amountText = '0';
        return;
      }
      if (key == '⌫') {
        if (_amountText.length <= 1) {
          _amountText = '0';
        } else {
          _amountText = _amountText.substring(0, _amountText.length - 1);
        }
        return;
      }
      if (key == '.') {
        if (_amountText.contains('.')) return;
        _amountText = '$_amountText.';
        return;
      }
      if (_amountText == '0') {
        _amountText = key;
      } else if (_amountText.length < 14) {
        _amountText = '$_amountText$key';
      }
    });
  }

  void _swapCurrencies() {
    HapticFeedback.lightImpact();
    setState(() {
      final tmp = _fromCode;
      _fromCode = _toCode;
      _toCode = tmp;
    });
  }

  void _openCalcWith(String code) {
    setState(() {
      _fromCode = 'USD';
      _toCode = code == 'USD' ? 'IQD' : code;
      _amountText = '1';
      _tabs.animateTo(0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    final wide = size.width > 720;

    return Center(
      child: Material(
        color: Colors.transparent,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: wide ? 820 : size.width * 0.96,
            maxHeight: size.height * 0.94,
          ),
          child: Consumer<SettingsProvider>(
            builder: (context, settings, _) {
              final city = settings.exchangeRateCity;
              final rates = settings.cityAllRatesFor(city).isNotEmpty
                  ? settings.cityAllRatesFor(city)
                  : settings.liveRates;
              final ratesWithUsd = <String, double>{'USD': 1.0, ...rates};
              final iqd = settings.cityIqdRates[city] ??
                  settings.getCurrentExchangeRate();
              final sul = settings.cityIqdRates[ExchangeRateCity.sulaymaniyah];
              final erb = settings.cityIqdRates[ExchangeRateCity.erbil];
              final updated = settings.usdToIqdUpdatedAt;
              final fresh = settings.isExchangeRateCurrent();
              final list = _sortedRates(ratesWithUsd);
              final calcCodes = _calcCurrencies(ratesWithUsd);
              if (!calcCodes.contains(_fromCode)) _fromCode = 'USD';
              if (!calcCodes.contains(_toCode)) _toCode = 'IQD';

              return ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.28),
                        blurRadius: 30,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      _buildHeader(
                        loc: loc,
                        settings: settings,
                        city: city,
                        iqd: iqd,
                        sul: sul,
                        erb: erb,
                        updated: updated,
                        fresh: fresh,
                      ),
                      Material(
                        color: theme.colorScheme.surface,
                        child: TabBar(
                          controller: _tabs,
                          labelColor: const Color(0xFF0F3D3E),
                          unselectedLabelColor: theme.colorScheme.onSurface
                              .withValues(alpha: 0.45),
                          indicatorColor: const Color(0xFF1A5F61),
                          indicatorWeight: 3,
                          labelStyle: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                          tabs: [
                            Tab(
                              icon: const Icon(Icons.calculate_outlined, size: 20),
                              text: loc?.translate('fx_calculator') ?? 'Calculator',
                            ),
                            Tab(
                              icon: const Icon(Icons.public, size: 20),
                              text: loc?.translate('all_currencies') ??
                                  'All currencies',
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: TabBarView(
                          controller: _tabs,
                          children: [
                            _buildCalculatorTab(
                              loc: loc,
                              theme: theme,
                              rates: ratesWithUsd,
                              codes: calcCodes,
                            ),
                            _buildRatesTab(
                              loc: loc,
                              theme: theme,
                              rates: ratesWithUsd,
                              iqd: iqd,
                              list: list,
                              refreshing: _refreshing,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeader({
    required AppLocalizations? loc,
    required SettingsProvider settings,
    required ExchangeRateCity city,
    required double iqd,
    required double? sul,
    required double? erb,
    required DateTime? updated,
    required bool fresh,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF0F3D3E),
            Color(0xFF1A5F61),
            Color(0xFF2A7A6A),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.currency_exchange, color: Colors.white, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  loc?.translate('live_exchange_board') ?? 'Live exchange rates',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: loc?.translate('refresh') ?? 'Refresh',
                onPressed: _refreshing
                    ? null
                    : () async {
                        setState(() => _refreshing = true);
                        await settings.refreshAllCityRates();
                        if (mounted) setState(() => _refreshing = false);
                      },
                icon: _refreshing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.refresh, color: Colors.white),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, color: Colors.white70),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: ExchangeRateCity.values.map((c) {
                final selected = c == city;
                return Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => settings.setExchangeRateCity(c),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: selected ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        c.displayNameKu,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: selected
                              ? const Color(0xFF0F3D3E)
                              : Colors.white,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  '1 USD = ${_fmtPretty(iqd)} IQD',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              if (sul != null && erb != null)
                Text(
                  'SL ${_fmt(sul)} · ER ${_fmt(erb)}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.75),
                    fontSize: 11,
                  ),
                ),
            ],
          ),
          if (updated != null) ...[
            const SizedBox(height: 4),
            Text(
              () {
                final next = settings.minutesUntilNextRateRefresh;
                final fetchedStr = updated.toLocal().toString().substring(11, 16);
                final nextPart = settings.autoRateEnabled
                    ? (loc?.translate('next_refresh_in_min') ??
                            'Next refresh in {m} min')
                        .replaceAll('{m}', '${next ?? 10}')
                    : '';
                return '${loc?.translate('app_refreshed') ?? 'App refreshed'}: $fetchedStr'
                    '${nextPart.isNotEmpty ? ' · $nextPart' : ''}'
                    '${fresh ? '' : ''}';
              }(),
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.7),
                fontSize: 11,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCalculatorTab({
    required AppLocalizations? loc,
    required ThemeData theme,
    required Map<String, double> rates,
    required List<String> codes,
  }) {
    final amount = double.tryParse(_amountText) ?? 0.0;
    final result = _convert(rates, amount, _fromCode, _toCode);
    final rateLine = () {
      final one = _convert(rates, 1, _fromCode, _toCode);
      if (one == null) return '';
      return '1 $_fromCode = ${_fmtPretty(one)} $_toCode';
    }();

    return LayoutBuilder(
      builder: (context, constraints) {
        final tall = constraints.maxHeight > 520;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            children: [
              // Result card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF0F3D3E),
                      Color(0xFF1F6B6C),
                      Color(0xFF2F8A78),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0F3D3E).withValues(alpha: 0.28),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      loc?.translate('you_get') ?? 'You get',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: Text(
                        result == null ? '—' : _fmtPretty(result),
                        key: ValueKey('$result-$_toCode-$_amountText'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 36,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.8,
                          height: 1.05,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _toCode,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (rateLine.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          rateLine,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.92),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // From / swap / to
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _CurrencyField(
                      label: loc?.translate('from') ?? 'From',
                      code: _fromCode,
                      codes: codes,
                      meta: _currencyMeta,
                      amountText: _amountText,
                      onCodeChanged: (c) => setState(() => _fromCode = c),
                      onAmountTap: () {},
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 28, left: 6, right: 6),
                    child: Material(
                      color: const Color(0xFF1A5F61).withValues(alpha: 0.12),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _swapCurrencies,
                        child: const Padding(
                          padding: EdgeInsets.all(10),
                          child: Icon(
                            Icons.swap_vert_rounded,
                            color: Color(0xFF0F3D3E),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: _CurrencyField(
                      label: loc?.translate('to') ?? 'To',
                      code: _toCode,
                      codes: codes,
                      meta: _currencyMeta,
                      amountText: result == null ? '—' : _fmtPretty(result),
                      readOnly: true,
                      onCodeChanged: (c) => setState(() => _toCode = c),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Quick amounts
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final q in ['1', '10', '100', '1000', '10000'])
                    ActionChip(
                      label: Text(q),
                      onPressed: () => setState(() => _amountText = q),
                      backgroundColor:
                          const Color(0xFF1A5F61).withValues(alpha: 0.08),
                      side: BorderSide(
                        color: const Color(0xFF1A5F61).withValues(alpha: 0.25),
                      ),
                      labelStyle: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F3D3E),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // Keypad
              _FxKeypad(onKey: _pad, compact: !tall),

              const SizedBox(height: 10),
              Text(
                loc?.translate('fx_calculator_hint') ??
                    'Uses live NRX city rates · amounts convert via USD',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRatesTab({
    required AppLocalizations? loc,
    required ThemeData theme,
    required Map<String, double> rates,
    required double iqd,
    required List<MapEntry<String, double>> list,
    required bool refreshing,
  }) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: loc?.translate('search_currency') ??
                  'Search currency (EUR, Turkey, …)',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              loc?.translate('tap_currency_to_calculate') ??
                  'Tap a currency to open calculator',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: rates.length <= 1
              ? Center(
                  child: refreshing
                      ? const CircularProgressIndicator()
                      : Text(
                          loc?.translate('no_rates_yet') ??
                              'No rates yet — tap refresh',
                        ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (ctx, i) {
                    final code = list[i].key;
                    final perUsd = list[i].value;
                    final name = _currencyMeta[code] ?? code;
                    final iqdPerUnit = perUsd > 0 ? iqd / perUsd : 0.0;
                    final isIqd = code == 'IQD';

                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _openCalcWith(code),
                        child: Ink(
                          decoration: BoxDecoration(
                            color: isIqd
                                ? const Color(0xFF0F3D3E).withValues(alpha: 0.08)
                                : theme.colorScheme.surfaceContainerHighest
                                    .withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isIqd
                                  ? const Color(0xFF1A5F61)
                                      .withValues(alpha: 0.35)
                                  : theme.dividerColor.withValues(alpha: 0.35),
                            ),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 4),
                            leading: CircleAvatar(
                              backgroundColor: isIqd
                                  ? const Color(0xFF1A5F61)
                                  : theme.colorScheme.primary
                                      .withValues(alpha: 0.15),
                              foregroundColor: isIqd
                                  ? Colors.white
                                  : theme.colorScheme.primary,
                              child: Text(
                                code.length > 3 ? code.substring(0, 3) : code,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            title: Text(
                              name,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              '1 USD = ${_fmt(perUsd)} $code',
                              style: TextStyle(
                                color: theme.colorScheme.onSurface
                                    .withValues(alpha: 0.65),
                              ),
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  isIqd ? _fmt(perUsd) : _fmt(iqdPerUnit),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                    color: isIqd
                                        ? const Color(0xFF0F3D3E)
                                        : theme.colorScheme.primary,
                                  ),
                                ),
                                Text(
                                  isIqd ? 'IQD / \$1' : 'IQD / 1 $code',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.55),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _CurrencyField extends StatelessWidget {
  final String label;
  final String code;
  final List<String> codes;
  final Map<String, String> meta;
  final String amountText;
  final bool readOnly;
  final ValueChanged<String> onCodeChanged;
  final VoidCallback? onAmountTap;

  const _CurrencyField({
    required this.label,
    required this.code,
    required this.codes,
    required this.meta,
    required this.amountText,
    required this.onCodeChanged,
    this.readOnly = false,
    this.onAmountTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Theme.of(context)
                .colorScheme
                .onSurface
                .withValues(alpha: 0.55),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
          decoration: BoxDecoration(
            color: Theme.of(context)
                .colorScheme
                .surfaceContainerHighest
                .withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: const Color(0xFF1A5F61).withValues(alpha: 0.2),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: codes.contains(code) ? code : codes.first,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(12),
                  items: codes
                      .map(
                        (c) => DropdownMenuItem(
                          value: c,
                          child: Text(
                            '$c · ${meta[c] ?? c}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) onCodeChanged(v);
                  },
                ),
              ),
              const SizedBox(height: 4),
              InkWell(
                onTap: readOnly ? null : onAmountTap,
                child: Text(
                  amountText,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: readOnly ? 20 : 22,
                    fontWeight: FontWeight.w800,
                    color: readOnly
                        ? const Color(0xFF0F3D3E)
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FxKeypad extends StatelessWidget {
  final void Function(String key) onKey;
  final bool compact;

  const _FxKeypad({required this.onKey, this.compact = false});

  @override
  Widget build(BuildContext context) {
    const keys = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['.', '0', '⌫'],
    ];
    final gap = compact ? 6.0 : 8.0;
    final height = compact ? 44.0 : 52.0;

    return Column(
      children: [
        for (final row in keys) ...[
          Row(
            children: [
              for (var i = 0; i < row.length; i++) ...[
                if (i > 0) SizedBox(width: gap),
                Expanded(
                  child: SizedBox(
                    height: height,
                    child: Material(
                      color: row[i] == '⌫'
                          ? const Color(0xFF1A5F61).withValues(alpha: 0.12)
                          : Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest
                              .withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => onKey(row[i]),
                        onLongPress:
                            row[i] == '⌫' ? () => onKey('C') : null,
                        child: Center(
                          child: Text(
                            row[i],
                            style: TextStyle(
                              fontSize: compact ? 20 : 22,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0F3D3E),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (row != keys.last) SizedBox(height: gap),
        ],
        SizedBox(height: gap),
        SizedBox(
          width: double.infinity,
          height: height - 4,
          child: OutlinedButton(
            onPressed: () => onKey('C'),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF0F3D3E),
              side: BorderSide(
                color: const Color(0xFF1A5F61).withValues(alpha: 0.35),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(
              AppLocalizations.of(context)?.translate('clear') ?? 'Clear',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}
