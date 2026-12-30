import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lanicenter_supplier/core/money/lani_money.dart';
import 'package:lanicenter_supplier/core/theme/app_theme.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';
import 'package:lanicenter_supplier/widgets/async_body.dart';
import 'package:lanicenter_supplier/widgets/seller_top_bar.dart';
import 'package:url_launcher/url_launcher.dart';

final earningsSummaryProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  return ref.watch(sellerApiProvider).earningsSummary();
});

String _formatWhen(dynamic raw) {
  if (raw == null) return '';
  final dt = DateTime.tryParse('$raw');
  if (dt == null) return '$raw';
  return DateFormat.yMMMd().add_Hm().format(dt.toLocal());
}

String _shortId(String? id) {
  final s = (id ?? '').trim();
  if (s.length <= 10) return s;
  return '${s.substring(0, 8)}…';
}

num _asNum(dynamic raw) => LaniMoney.asNum(raw);

LaniTone _settlementTone(String status) {
  switch (status.toUpperCase()) {
    case 'RELEASED':
      return LaniTone.success;
    case 'RELEASABLE':
      return LaniTone.primary;
    case 'HELD':
      return LaniTone.warning;
    case 'REFUNDED':
    case 'CANCELLED':
      return LaniTone.danger;
    default:
      return LaniTone.muted;
  }
}

String _settlementLabel(AsyncValue<AppStrings> strings, String status) {
  final key = 'settlement_status_${status.toLowerCase()}';
  final v = strings.tr(key);
  return v == key ? status : v;
}

String _ledgerTitle(AsyncValue<AppStrings> strings, Map<String, dynamic> row) {
  final kind = '${row['kind'] ?? ''}';
  switch (kind) {
    case 'settlement_release':
      return strings.tr('ledger_kind_release');
    case 'staff_payout':
      return strings.tr('ledger_kind_staff_paid');
    case 'credit':
      return strings.tr('credits');
    case 'debit':
      return strings.tr('debits');
    default:
      final dir = '${row['direction'] ?? ''}'.toLowerCase();
      if (dir == 'credit') return strings.tr('credits');
      if (dir == 'debit') return strings.tr('debits');
      return strings.tr('ledger');
  }
}

class EarningsScreen extends ConsumerStatefulWidget {
  const EarningsScreen({super.key});

  @override
  ConsumerState<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends ConsumerState<EarningsScreen> {
  final _ledger = <Map<String, dynamic>>[];
  final _settlements = <Map<String, dynamic>>[];
  var _ledgerPage = 1;
  var _ledgerTotal = 0;
  var _settlementPage = 1;
  var _settlementTotal = 0;
  var _settlementFilter = 'OPEN';
  var _loadingLedger = false;
  var _loadingSettlements = false;
  var _loadingMoreLedger = false;
  var _loadingMoreSettlements = false;
  Object? _ledgerError;
  Object? _settlementError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reloadLedger();
      _reloadSettlements();
    });
  }

  Future<void> _topUp(BuildContext context) async {
    final strings = ref.read(stringsProvider);
    final amount = TextEditingController();
    var method = 'FIB';
    final ok = await showLaniSheet<bool>(
      context: context,
      title: strings.tr('wallet_topup'),
      expandBody: false,
      mainAxisMaxRatio: 0.5,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, laniSheetBottomInset(ctx, breath: 8)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LaniTextField(
                    controller: amount,
                    keyboardType: TextInputType.number,
                    label: strings.tr('wallet_amount'),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final id in const ['FIB', 'FASTPAY', 'ZAIN', 'QI', 'ASIAPAY'])
                        LaniFilterChip(
                          label: id,
                          selected: method == id,
                          onSelected: (_) => setLocal(() => method = id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  LaniPrimaryButton(
                    label: strings.tr('wallet_topup'),
                    onPress: () => Navigator.pop(ctx, true),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    final iqd = int.tryParse(amount.text.trim()) ?? 0;
    amount.dispose();
    if (ok != true || !context.mounted) return;
    if (iqd < 1000) {
      ApiErrors.showSnack(context, ref, strings.tr('wallet_amount'));
      return;
    }
    try {
      final started = await ref.read(sellerApiProvider).walletTopup(
            amountIqd: iqd,
            paymentMethod: method,
          );
      final topup = Map<String, dynamic>.from(started['topup'] as Map? ?? {});
      final payment = Map<String, dynamic>.from(topup['payment'] as Map? ?? {});
      final url = '${payment['payUrl'] ?? payment['personalAppLink'] ?? ''}'.trim();
      if (url.isNotEmpty) {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      }
      final id = '${topup['id'] ?? ''}';
      if (id.isEmpty || !context.mounted) return;
      ApiErrors.showMessage(context, strings.tr('wallet_pending'));
      for (var i = 0; i < 12; i++) {
        await Future<void>.delayed(const Duration(seconds: 2));
        if (!context.mounted) return;
        final status = await ref.read(sellerApiProvider).walletTopupStatus(id);
        final row = Map<String, dynamic>.from(status['topup'] as Map? ?? {});
        if ('${row['paymentStatus']}' == 'PAID') {
          await _reloadAll();
          if (context.mounted) ApiErrors.showMessage(context, strings.tr('wallet_paid'));
          return;
        }
      }
    } catch (e) {
      if (context.mounted) ApiErrors.showSnack(context, ref, e);
    }
  }

  Future<void> _reloadAll() async {
    ref.invalidate(earningsSummaryProvider);
    await Future.wait([_reloadLedger(), _reloadSettlements()]);
  }

  Future<void> _reloadLedger() async {
    setState(() {
      _loadingLedger = true;
      _ledgerError = null;
      _ledgerPage = 1;
    });
    try {
      final page = await ref.read(sellerApiProvider).earningsLedgerPage(page: 1);
      if (!mounted) return;
      setState(() {
        _ledger
          ..clear()
          ..addAll(page.items);
        _ledgerTotal = page.total;
        _ledgerPage = 1;
        _loadingLedger = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ledgerError = e;
        _loadingLedger = false;
      });
    }
  }

  Future<void> _loadMoreLedger() async {
    if (_loadingMoreLedger || _ledger.length >= _ledgerTotal) return;
    setState(() => _loadingMoreLedger = true);
    try {
      final next = _ledgerPage + 1;
      final page =
          await ref.read(sellerApiProvider).earningsLedgerPage(page: next);
      if (!mounted) return;
      setState(() {
        _ledger.addAll(page.items);
        _ledgerTotal = page.total;
        _ledgerPage = next;
        _loadingMoreLedger = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMoreLedger = false);
    }
  }

  Future<void> _reloadSettlements() async {
    setState(() {
      _loadingSettlements = true;
      _settlementError = null;
      _settlementPage = 1;
    });
    try {
      final page = await ref.read(sellerApiProvider).earningsSettlementsPage(
            page: 1,
            status: _settlementFilter,
          );
      if (!mounted) return;
      setState(() {
        _settlements
          ..clear()
          ..addAll(page.items);
        _settlementTotal = page.total;
        _settlementPage = 1;
        _loadingSettlements = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _settlementError = e;
        _loadingSettlements = false;
      });
    }
  }

  Future<void> _loadMoreSettlements() async {
    if (_loadingMoreSettlements || _settlements.length >= _settlementTotal) {
      return;
    }
    setState(() => _loadingMoreSettlements = true);
    try {
      final next = _settlementPage + 1;
      final page = await ref.read(sellerApiProvider).earningsSettlementsPage(
            page: next,
            status: _settlementFilter,
          );
      if (!mounted) return;
      setState(() {
        _settlements.addAll(page.items);
        _settlementTotal = page.total;
        _settlementPage = next;
        _loadingMoreSettlements = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMoreSettlements = false);
    }
  }

  Widget _sectionError({
    required Object error,
    required AsyncValue<AppStrings> strings,
    required VoidCallback onRetry,
  }) {
    if (ApiErrors.isForbidden(error)) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          strings.tr('no_access'),
          textAlign: TextAlign.center,
          style: TextStyle(color: LaniColors.textSecondary),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          Text(
            ApiErrors.message(error, strings.valueOrNull),
            textAlign: TextAlign.center,
            style: TextStyle(color: LaniColors.text),
          ),
          const SizedBox(height: 12),
          LaniPrimaryButton(
            label: strings.tr('retry'),
            onPress: onRetry,
            expand: false,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final summary = ref.watch(earningsSummaryProvider);
    final money = NumberFormat.decimalPattern();
    final hasMoreLedger = _ledger.length < _ledgerTotal;
    final hasMoreSettlements = _settlements.length < _settlementTotal;

    return FScaffold(
      header: SellerTopBar(
        showBack: true,
        title: strings.tr('earnings'),
      ),
      childPad: false,
      child: RefreshIndicator(
        color: LaniColors.primary,
        onRefresh: _reloadAll,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            LaniFadeRise(
              child: Text(
                strings.tr('earnings_hint'),
                style: TextStyle(
                  color: LaniColors.textMuted,
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
            ),
            const SizedBox(height: 14),
            AsyncBody(
              async: summary,
              onRetry: () => ref.invalidate(earningsSummaryProvider),
              builder: (data) {
                final earnings = Map<String, dynamic>.from(
                  data['earnings'] as Map? ?? {},
                );
                final period =
                    Map<String, dynamic>.from(data['period'] as Map? ?? {});
                return LaniFadeRise(
                  delay: const Duration(milliseconds: 40),
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _BalanceHero(
                      label: strings.tr('earnings_balance'),
                      amount: money.format(_asNum(earnings['balance'])),
                    ),
                    const SizedBox(height: 12),
                    LaniPrimaryButton(
                      label: strings.tr('wallet_topup'),
                      onPress: () => _topUp(context),
                    ),
                    const SizedBox(height: 12),
                    LaniTgSection(
                      margin: EdgeInsets.zero,
                      children: [
                        LaniTgCell(
                          title: strings.tr('earnings_released_net'),
                          leading: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: laniToneBg(LaniTone.success),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(
                              FLucideIcons.arrowDownLeft,
                              size: 18,
                              color: laniToneFg(LaniTone.success),
                            ),
                          ),
                          trailing: Text(
                            money.format(_asNum(earnings['releasedNet'])),
                            style: TextStyle(
                              color: LaniColors.text,
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                        LaniTgCell(
                          title: strings.tr('earnings_held_net'),
                          leading: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: laniToneBg(LaniTone.warning),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(
                              FLucideIcons.hourglass,
                              size: 18,
                              color: laniToneFg(LaniTone.warning),
                            ),
                          ),
                          trailing: Text(
                            money.format(_asNum(earnings['heldNet'])),
                            style: TextStyle(
                              color: LaniColors.text,
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                        LaniTgCell(
                          title: strings.tr('earnings_paid_out'),
                          leading: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: laniToneBg(LaniTone.muted),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(
                              FLucideIcons.wallet,
                              size: 18,
                              color: laniToneFg(LaniTone.muted),
                            ),
                          ),
                          trailing: Text(
                            money.format(_asNum(earnings['paidOut'])),
                            style: TextStyle(
                              color: LaniColors.text,
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                          showDivider: false,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    LaniPanel(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            strings.tr('period_summary'),
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: LaniColors.text,
                                ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: _PeriodPill(
                                  label: strings.tr('credits'),
                                  value: money.format(
                                    _asNum(period['credits']),
                                  ),
                                  color: LaniColors.success,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _PeriodPill(
                                  label: strings.tr('debits'),
                                  value: money.format(
                                    _asNum(period['debits']),
                                  ),
                                  color: LaniColors.danger,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _PeriodPill(
                                  label: strings.tr('period_net'),
                                  value: money.format(_asNum(period['net'])),
                                  color: LaniColors.primary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                );
              },
            ),
            const SizedBox(height: 20),
            _SectionLabel(
              title: strings.tr('order_settlements'),
              count: _settlementTotal > 0 ? '$_settlementTotal' : null,
            ),
            const SizedBox(height: 4),
            Text(
              strings.tr('order_settlements_hint'),
              style: TextStyle(
                color: LaniColors.textMuted,
                fontSize: 12.5,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final f in const [
                    ('OPEN', 'settlement_filter_open'),
                    ('ALL', 'all'),
                    ('RELEASED', 'settlement_status_released'),
                    ('HELD', 'settlement_status_held'),
                  ])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: LaniFilterChip(
                        label: strings.tr(f.$2),
                        selected: _settlementFilter == f.$1,
                        onSelected: (selected) {
                          if (!selected || _settlementFilter == f.$1) return;
                          LaniMotion.lightHaptic();
                          setState(() => _settlementFilter = f.$1);
                          _reloadSettlements();
                        },
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (_loadingSettlements)
              const Padding(
                padding: EdgeInsets.all(28),
                child: LaniRowSkeleton(rows: 3, padding: EdgeInsets.zero),
              )
            else if (_settlementError != null)
              LaniTgSection(
                margin: EdgeInsets.zero,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: _sectionError(
                      error: _settlementError!,
                      strings: strings,
                      onRetry: _reloadSettlements,
                    ),
                  ),
                ],
              )
            else if (_settlements.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  strings.tr('empty'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: LaniColors.textMuted),
                ),
              )
            else
              LaniTgListSurface(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < _settlements.length; i++)
                      LaniTgCell(
                        title: strings.tr('order_short', {
                          'id': _shortId('${_settlements[i]['orderId']}'),
                        }),
                        subtitle: [
                          strings.tr('earnings_fee_snapshot', {
                            'pct':
                                '${_asNum(_settlements[i]['feePercentSnapshot'])}',
                          }),
                          if (_settlements[i]['releasedAt'] != null)
                            _formatWhen(_settlements[i]['releasedAt'])
                          else if (_settlements[i]['releasableAt'] != null)
                            _formatWhen(_settlements[i]['releasableAt'])
                          else
                            _formatWhen(
                              _settlements[i]['capturedAt'] ??
                                  _settlements[i]['createdAt'],
                            ),
                        ].where((e) => e.isNotEmpty).join(' · '),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              money.format(
                                _asNum(_settlements[i]['netSellerIqd']),
                              ),
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: LaniColors.text,
                                fontSize: 14.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            LaniStatusBadge(
                              label: _settlementLabel(
                                strings,
                                '${_settlements[i]['status'] ?? ''}',
                              ),
                              tone: _settlementTone(
                                '${_settlements[i]['status'] ?? ''}',
                              ),
                            ),
                          ],
                        ),
                        showDivider: i < _settlements.length - 1,
                        onTap: () {
                          LaniMotion.lightHaptic();
                          final id =
                              '${_settlements[i]['orderId'] ?? ''}'.trim();
                          if (id.isNotEmpty) context.push('/orders/$id');
                        },
                      ),
                    if (hasMoreSettlements)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Center(
                          child: _loadingMoreSettlements
                              ? const SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: FCircularProgress(),
                                )
                              : LaniOutlineButton(
                                  expand: false,
                                  label: strings.tr('load_more'),
                                  onPress: _loadMoreSettlements,
                                ),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 20),
            _SectionLabel(
              title: strings.tr('ledger'),
              count: _ledger.isEmpty
                  ? null
                  : '${_ledger.length}/$_ledgerTotal',
            ),
            const SizedBox(height: 10),
            if (_loadingLedger)
              const Padding(
                padding: EdgeInsets.all(28),
                child: LaniRowSkeleton(rows: 3, padding: EdgeInsets.zero),
              )
            else if (_ledgerError != null)
              LaniTgSection(
                margin: EdgeInsets.zero,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: _sectionError(
                      error: _ledgerError!,
                      strings: strings,
                      onRetry: _reloadLedger,
                    ),
                  ),
                ],
              )
            else if (_ledger.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  strings.tr('empty'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: LaniColors.textMuted),
                ),
              )
            else
              LaniTgListSurface(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < _ledger.length; i++)
                      Builder(
                        builder: (context) {
                          final isCredit =
                              '${_ledger[i]['direction']}'.toLowerCase() ==
                                  'credit';
                          final color = isCredit
                              ? LaniColors.success
                              : LaniColors.danger;
                          final badge = '${_ledger[i]['kind']}' == 'staff_payout'
                              ? strings.tr('ledger_badge_staff')
                              : '${_ledger[i]['kind']}' == 'settlement_release'
                                  ? strings.tr('ledger_badge_released')
                                  : null;
                          return LaniFadeRise(
                            key: ValueKey(
                              'ledger-${_ledger[i]['id'] ?? i}',
                            ),
                            delay: Duration(
                              milliseconds: 28 * i.clamp(0, 14),
                            ),
                            child: LaniTgCell(
                            title: _ledgerTitle(strings, _ledger[i]),
                            subtitle: [
                              if ('${_ledger[i]['note'] ?? ''}'.isNotEmpty)
                                '${_ledger[i]['note']}',
                              if ('${_ledger[i]['orderId'] ?? ''}'.isNotEmpty)
                                strings.tr('order_short', {
                                  'id': _shortId('${_ledger[i]['orderId']}'),
                                }),
                              _formatWhen(_ledger[i]['createdAt']),
                              ?badge,
                            ].where((e) => e.isNotEmpty).join(' · '),
                            leading: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                isCredit
                                    ? FLucideIcons.arrowDown
                                    : FLucideIcons.arrowUp,
                                size: 18,
                                color: color,
                              ),
                            ),
                            trailing: Text(
                              '${isCredit ? '+' : '−'}${money.format(_asNum(_ledger[i]['amountIqd']))}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: color,
                                fontSize: 14.5,
                              ),
                            ),
                            showDivider: i < _ledger.length - 1,
                            onTap: () {
                              LaniMotion.lightHaptic();
                              final id =
                                  '${_ledger[i]['orderId'] ?? ''}'.trim();
                              if (id.isNotEmpty) context.push('/orders/$id');
                            },
                          ),
                          );
                        },
                      ),
                    if (hasMoreLedger)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Center(
                          child: _loadingMoreLedger
                              ? const SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: FCircularProgress(),
                                )
                              : LaniOutlineButton(
                                  expand: false,
                                  label: strings.tr('load_more'),
                                  onPress: _loadMoreLedger,
                                ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BalanceHero extends StatelessWidget {
  const _BalanceHero({required this.label, required this.amount});

  final String label;
  final String amount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            LaniColors.primary,
            Color.lerp(LaniColors.primary, LaniColors.primaryHover, 0.55)!,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: LaniColors.primaryShadow.withValues(alpha: 0.28),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: LaniColors.onPrimary.withValues(alpha: 0.78),
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            amount,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: LaniColors.onPrimary,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                  height: 1.05,
                ),
          ),
        ],
      ),
    );
  }
}

class _PeriodPill extends StatelessWidget {
  const _PeriodPill({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: LaniColors.text,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title, this.count});

  final String title;
  final String? count;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: LaniColors.text,
                ),
          ),
        ),
        if (count != null)
          Text(
            count!,
            style: TextStyle(
              color: LaniColors.textMuted,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}
