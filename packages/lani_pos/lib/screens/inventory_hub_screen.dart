import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lani_design/lani_design.dart';
import 'package:provider/provider.dart';
import '../helpers/app_localizations.dart';
import '../helpers/responsive.dart';
import '../models/inventory_models.dart';
import '../models/product.dart';
import '../models/supplier.dart';
import '../providers/inventory_analytics_provider.dart';
import '../providers/inventory_ops_provider.dart';
import '../providers/product_provider.dart';
import '../providers/stock_ledger_provider.dart';
import '../providers/user_provider.dart';
import '../providers/invoice_provider.dart';
import '../providers/settings_provider.dart';
import '../models/invoice.dart';
import '../models/invoice_item.dart';
import '../helpers/inventory_pdf_helper.dart';
import '../widgets/elegant_logo_animation.dart';
import '../widgets/product_search_picker.dart';
import 'admin_count_desk_view.dart';

/// Central inventory hub: KPIs + sub-pages for counts, transfers, purchases, reports.
class InventoryHubScreen extends StatefulWidget {
  static const routeName = '/inventory-hub';
  const InventoryHubScreen({super.key});

  @override
  State<InventoryHubScreen> createState() => _InventoryHubScreenState();
}

class _InventoryHubScreenState extends State<InventoryHubScreen> {
  String _page = 'home';
  Map<String, dynamic> _kpis = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = context.read<UserProvider>();
      if (user.isStockCounter) {
        setState(() => _page = 'counts');
      }
      _reload();
    });
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    final ledger = context.read<StockLedgerProvider>();
    final ops = context.read<InventoryOpsProvider>();
    await ledger.refresh();
    await ops.refreshAll();
    _kpis = await ledger.hubKpis();
    if (mounted) setState(() => _loading = false);
  }

  String _t(String key, [String fallback = '']) =>
      AppLocalizations.of(context)?.translate(key) ?? fallback;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final padding = AppResponsive.pagePadding(context);

    return Column(
      children: [
        if (_page != 'home')
          LaniSpringTap(
            onTap: () => setState(() => _page = 'home'),
            child: Material(
              color: LaniPos.primarySoft.withValues(alpha: 0.55),
              child: ListTile(
                dense: true,
                leading: Icon(Icons.arrow_back, color: LaniPos.primary),
                title: Text(
                  _pageTitle(),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: LaniPos.primaryDeep,
                  ),
                ),
              ),
            ),
          ),
        Expanded(
          child: _loading
              ? Center(
                  child: ElegantLogoAnimation(
                    size: AppResponsive.splashLogoSize(context).clamp(100, 160),
                  ),
                )
              : Padding(
                  padding: padding,
                  child: _buildPage(loc),
                ),
        ),
      ],
    );
  }

  String _pageTitle() {
    switch (_page) {
      case 'stock':
        return _t('stock_by_location', 'Stock by location');
      case 'movements':
        return _t('stock_movements', 'Stock movements');
      case 'locations':
        return _t('locations', 'Locations');
      case 'counts':
        return _t('stocktaking', 'Stocktaking');
      case 'count_desk':
        return _t('count_control_desk', 'Count control desk');
      case 'transfers':
        return _t('stock_transfers', 'Transfers');
      case 'adjust':
        return _t('stock_adjustments', 'Adjustments');
      case 'purchase':
        return _t('purchase_invoice', 'Purchases');
      case 'suppliers':
        return _t('suppliers', 'Suppliers');
      case 'reserve':
        return _t('reservations', 'Reservations');
      case 'reorder':
        return _t('reorder_suggestions', 'Reorder');
      case 'reports':
        return _t('inventory_reports', 'Reports');
      case 'rma':
        return _t('supplier_returns', 'Supplier returns');
      case 'pack':
        return _t('pack_unpack', 'Pack / Unpack');
      default:
        return _t('inventory', 'Inventory');
    }
  }

  Widget _buildPage(AppLocalizations? loc) {
    final counterOnly = context.watch<UserProvider>().isStockCounter;
    final page = counterOnly && !['home', 'counts', 'stock', 'locations'].contains(_page)
        ? 'counts'
        : _page;
    switch (page) {
      case 'stock':
        return _StockByLocationView(onRefresh: _reload);
      case 'movements':
        return _MovementsView();
      case 'locations':
        return _LocationsView(onChanged: _reload);
      case 'counts':
        return _CountsView(
          onChanged: _reload,
          onOpenDesk: () => setState(() => _page = 'count_desk'),
        );
      case 'count_desk':
        return AdminCountDeskView(onChanged: _reload);
      case 'transfers':
        return _TransfersView(onChanged: _reload);
      case 'adjust':
        return _AdjustView(onChanged: _reload);
      case 'purchase':
        return _PurchaseView(onChanged: _reload);
      case 'suppliers':
        return _SuppliersView(onChanged: _reload);
      case 'reserve':
        return _ReserveView(onChanged: _reload);
      case 'reorder':
        return _ReorderView();
      case 'reports':
        return _ReportsView();
      case 'rma':
        return _RmaView(onChanged: _reload);
      case 'pack':
        return _PackView(onChanged: _reload);
      default:
        return _home(loc);
    }
  }

  Widget _home(AppLocalizations? loc) {
    final ops = context.watch<InventoryOpsProvider>();
    final user = context.watch<UserProvider>();
    final currency = NumberFormat.decimalPattern();
    final counterOnly = user.isStockCounter;

    return RefreshIndicator(
      onRefresh: _reload,
      child: LaniFadeRise(
        child: ListView(
          children: [
            Text(
              counterOnly
                  ? (loc?.translate('stocktaking') ?? 'Stocktaking')
                  : (loc?.translate('inventory') ?? 'Inventory'),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: LaniOcean.ink,
                  ),
            ),
            if (counterOnly) ...[
              const SizedBox(height: 8),
              Text(
                loc?.translate('stock_counter_hint') ??
                    'Phone counting mode. Find products by name and enter quantities.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: LaniOcean.muted),
              ),
            ],
            const SizedBox(height: 8),
            if (ops.monthlyCountDue || ops.yearlyCountDue)
              LaniPanel(
                padding: EdgeInsets.zero,
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.notification_important_outlined, color: LaniOcean.warning),
                  title: Text(loc?.translate('count_reminder') ?? 'Count reminder'),
                  subtitle: Text([
                    if (ops.monthlyCountDue) (loc?.translate('monthly_count_due') ?? 'Monthly count due'),
                    if (ops.yearlyCountDue) (loc?.translate('yearly_count_due') ?? 'Yearly count due'),
                  ].join(' · ')),
                  trailing: TextButton(
                    onPressed: () => setState(() => _page = 'counts'),
                    style: TextButton.styleFrom(foregroundColor: LaniPos.primary),
                    child: Text(loc?.translate('start') ?? 'Start'),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            if (!counterOnly)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _kpi(loc?.translate('sku_count') ?? 'SKUs', '${_kpis['skuCount'] ?? 0}', Icons.qr_code_2, LaniTone.primary),
                  _kpi(loc?.translate('sellable_units') ?? 'Sellable', '${_kpis['sellableUnits'] ?? 0}', Icons.inventory_2_outlined, LaniTone.success),
                  _kpi(loc?.translate('quarantine_units') ?? 'Quarantine', '${_kpis['quarantineUnits'] ?? 0}', Icons.health_and_safety_outlined, LaniTone.danger),
                  _kpi(
                    loc?.translate('inventory_value') ?? 'Value',
                    currency.format((_kpis['inventoryValue'] as num?)?.toDouble() ?? 0),
                    Icons.payments_outlined,
                    LaniTone.info,
                  ),
                  _kpi(loc?.translate('low_stock') ?? 'Low stock', '${_kpis['lowStockCount'] ?? 0}', Icons.warning_amber_rounded, LaniTone.warning),
                  _kpi(loc?.translate('open_counts') ?? 'Open counts', '${_kpis['openCounts'] ?? 0}', Icons.fact_check_outlined, LaniTone.primary),
                  _kpi(loc?.translate('reservations') ?? 'Reservations', '${_kpis['activeReservations'] ?? 0}', Icons.bookmark_added_outlined, LaniTone.muted),
                  _kpi(loc?.translate('lots_expiring') ?? 'Lots expiring', '${_kpis['lotsExpiring'] ?? 0}', Icons.event_busy_outlined, LaniTone.warning),
                ],
              ),
            if (counterOnly)
              _kpi(loc?.translate('open_counts') ?? 'Open counts', '${_kpis['openCounts'] ?? 0}', Icons.fact_check_outlined, LaniTone.primary),
            const SizedBox(height: 16),
            Text(
              loc?.translate('quick_actions') ?? 'Quick actions',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: LaniOcean.ink,
                  ),
            ),
            const SizedBox(height: 8),
            LaniPanel(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: counterOnly
                    ? [
                        _action(Icons.fact_check, loc?.translate('stocktaking') ?? 'Stocktaking', 'counts'),
                        _action(Icons.place_outlined, loc?.translate('locations') ?? 'Places', 'locations'),
                        _action(Icons.warehouse_outlined, loc?.translate('stock_by_location') ?? 'Stock', 'stock'),
                      ]
                    : [
                        _action(Icons.fact_check, loc?.translate('stocktaking') ?? 'Stocktaking', 'counts'),
                        _action(
                          Icons.dashboard_customize_outlined,
                          loc?.translate('count_control_desk') ?? 'Count desk',
                          'count_desk',
                        ),
                        _action(Icons.swap_horiz, loc?.translate('stock_transfers') ?? 'Transfers', 'transfers'),
                        _action(Icons.shopping_cart_checkout, loc?.translate('purchase_invoice') ?? 'Purchase', 'purchase'),
                        _action(Icons.tune, loc?.translate('stock_adjustments') ?? 'Adjust', 'adjust'),
                        _action(Icons.bookmark_added_outlined, loc?.translate('reservations') ?? 'Reserve', 'reserve'),
                        _action(Icons.inventory, loc?.translate('pack_unpack') ?? 'Pack', 'pack'),
                        _action(Icons.undo, loc?.translate('supplier_returns') ?? 'RMA', 'rma'),
                        _action(Icons.playlist_add_check, loc?.translate('reorder_suggestions') ?? 'Reorder', 'reorder'),
                        _action(Icons.warehouse_outlined, loc?.translate('stock_by_location') ?? 'Stock', 'stock'),
                        _action(Icons.history, loc?.translate('stock_movements') ?? 'Movements', 'movements'),
                        _action(Icons.place_outlined, loc?.translate('locations') ?? 'Locations', 'locations'),
                        _action(Icons.local_shipping_outlined, loc?.translate('suppliers') ?? 'Suppliers', 'suppliers'),
                        _action(Icons.assessment_outlined, loc?.translate('inventory_reports') ?? 'Reports', 'reports'),
                      ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kpi(String label, String value, IconData icon, LaniTone tone) {
    return SizedBox(
      width: AppResponsive.isCompact(context) ? double.infinity : 168,
      child: LaniStatCard(
        label: label,
        value: value,
        icon: icon,
        tone: tone,
      ),
    );
  }

  Widget _action(IconData icon, String label, String page) {
    return LaniQuickAction(
      icon: icon,
      label: label,
      onTap: () => setState(() => _page = page),
    );
  }
}

// ---------- Subviews ----------

class _StockByLocationView extends StatefulWidget {
  final Future<void> Function() onRefresh;
  const _StockByLocationView({required this.onRefresh});
  @override
  State<_StockByLocationView> createState() => _StockByLocationViewState();
}

class _StockByLocationViewState extends State<_StockByLocationView> {
  String? _locationId;
  String _search = '';
  bool _lowOnly = false;
  List<Map<String, dynamic>> _rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ledger = context.read<StockLedgerProvider>();
    _rows = await ledger.stockByLocationReport(
      locationId: _locationId,
      search: _search,
      lowOnly: _lowOnly,
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<StockLedgerProvider>();
    return Column(
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DropdownButton<String?>(
              value: _locationId,
              hint: const Text('All locations'),
              items: [
                const DropdownMenuItem(value: null, child: Text('All')),
                ...ledger.activeLocations.map(
                  (l) => DropdownMenuItem(value: l.id, child: Text(l.name)),
                ),
              ],
              onChanged: (v) {
                _locationId = v;
                _load();
              },
            ),
            SizedBox(
              width: 200,
              child: LaniTextField(
                hint: 'Search',
                prefix: const Icon(Icons.search),
                onChanged: (v) {
                  _search = v;
                  _load();
                },
              ),
            ),
            LaniFilterChip(
              label: 'Low only',
              selected: _lowOnly,
              onSelected: (v) {
                _lowOnly = v;
                _load();
              },
            ),
            TextButton.icon(
              onPressed: () async {
                final loc = AppLocalizations.of(context);
                if (loc == null) return;
                await InventoryPdfHelper.printShelfLabels(
                  _rows,
                  loc,
                  settings: Provider.of<SettingsProvider>(context, listen: false),
                );
              },
              icon: const Icon(Icons.label_outline),
              label: Text(AppLocalizations.of(context)?.translate('shelf_bin_labels') ?? 'Labels'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.separated(
            itemCount: _rows.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final r = _rows[i];
              return ListTile(
                title: Text('${r['name']}'),
                subtitle: Text(
                  '${r['barcode']} · ${r['locationName']} · qty ${r['locationQty']} · WAC ${r['currentWac']}',
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _MovementsView extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final moves = context.watch<StockLedgerProvider>().recentMovements;
    final products = context.watch<ProductProvider>();
    return ListView.separated(
      itemCount: moves.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final m = moves[i];
        final p = products.findById(m.productId);
        return ListTile(
          dense: true,
          title: Text('${p?.name ?? m.productId} · ${m.type.name}'),
          subtitle: Text(
            '${m.createdAt} · qty ${m.qty} · ${m.refType ?? ''} ${m.refId ?? ''} · ${m.note ?? ''}',
          ),
        );
      },
    );
  }
}

class _LocationsView extends StatelessWidget {
  final Future<void> Function() onChanged;
  const _LocationsView({required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final ledger = context.watch<StockLedgerProvider>();
    return Column(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: () async {
              final nameCtrl = TextEditingController();
              final codeCtrl = TextEditingController();
              var type = LocationType.shelf;
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('New location'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LaniTextField(controller: nameCtrl, label: 'Name'),
                      LaniTextField(controller: codeCtrl, label: 'Code'),
                      DropdownButtonFormField<LocationType>(
                        initialValue: type,
                        items: LocationType.values
                            .map((t) => DropdownMenuItem(value: t, child: Text(t.name)))
                            .toList(),
                        onChanged: (v) => type = v ?? type,
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
                  ],
                ),
              );
              if (ok == true && nameCtrl.text.trim().isNotEmpty) {
                await ledger.addLocation(InventoryLocation(
                  id: 'loc_${DateTime.now().millisecondsSinceEpoch}',
                  name: nameCtrl.text.trim(),
                  code: codeCtrl.text.trim().isEmpty ? nameCtrl.text.trim().toUpperCase() : codeCtrl.text.trim(),
                  type: type,
                  isSellable: type != LocationType.quarantine,
                ));
                await onChanged();
              }
            },
            icon: const Icon(Icons.add),
            label: const Text('Add location'),
          ),
        ),
        Expanded(
          child: ListView(
            children: ledger.locations
                .map(
                  (l) => ListTile(
                    title: Text(l.name),
                    subtitle: Text(
                      '${l.code} · ${l.type.name} · ${l.isSellable ? 'sellable' : 'quarantine'}${l.isDefaultSale ? ' · default sale' : ''}',
                    ),
                    trailing: Wrap(
                      spacing: 4,
                      children: [
                        IconButton(
                          tooltip: AppLocalizations.of(context)?.translate('rename_place') ??
                              'Rename place',
                          icon: const Icon(Icons.edit),
                          onPressed: () async {
                            final nameCtrl = TextEditingController(text: l.name);
                            final codeCtrl = TextEditingController(text: l.code);
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Text(
                                  AppLocalizations.of(context)?.translate('rename_place') ??
                                      'Rename place',
                                ),
                                content: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    LaniTextField(
                                      controller: nameCtrl,
                                      label: AppLocalizations.of(context)?.translate('place') ??
                                          'Place name',
                                    ),
                                    LaniTextField(
                                      controller: codeCtrl,
                                      label: 'Code',
                                    ),
                                  ],
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: const Text('Cancel'),
                                  ),
                                  FilledButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: const Text('Save'),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true && nameCtrl.text.trim().isNotEmpty) {
                              await ledger.updateLocation(
                                l.copyWith(
                                  name: nameCtrl.text.trim(),
                                  code: codeCtrl.text.trim().isEmpty
                                      ? nameCtrl.text.trim().toUpperCase()
                                      : codeCtrl.text.trim(),
                                ),
                              );
                              await onChanged();
                            }
                          },
                        ),
                        if (l.isDefaultSale)
                          const Icon(Icons.check_circle, color: LaniOcean.success)
                        else
                          TextButton(
                            onPressed: l.isSellable
                                ? () async {
                                    await ledger.setDefaultSaleLocation(l.id);
                                    await onChanged();
                                  }
                                : null,
                            child: const Text('Set default'),
                          ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }
}

class _CountsView extends StatefulWidget {
  final Future<void> Function() onChanged;
  final VoidCallback? onOpenDesk;
  const _CountsView({required this.onChanged, this.onOpenDesk});
  @override
  State<_CountsView> createState() => _CountsViewState();
}

class _CountsViewState extends State<_CountsView> {
  String? _activeCountId;
  final _scanCtrl = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final ops = context.watch<InventoryOpsProvider>();
    final user = context.watch<UserProvider>();
    final products = context.watch<ProductProvider>();
    final ledger = context.watch<StockLedgerProvider>();

    if (_activeCountId != null) {
      final count = ops.counts.where((c) => c.id == _activeCountId).firstOrNull;
      if (count == null) {
        _activeCountId = null;
      } else {
        return _countSession(count, ops, user, products);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            if (user.canApproveStockCount) ...[
              FilledButton.icon(
                onPressed: () => _create(ops, user, CountPeriodType.monthly),
                icon: const Icon(Icons.calendar_month),
                label: const Text('Monthly count'),
              ),
              FilledButton.tonalIcon(
                onPressed: () => _create(ops, user, CountPeriodType.yearly),
                icon: const Icon(Icons.event),
                label: const Text('Yearly count'),
              ),
              OutlinedButton.icon(
                onPressed: () => _create(ops, user, CountPeriodType.rolling, targetPercent: 20),
                icon: const Icon(Icons.loop),
                label: const Text('Rolling 20%'),
              ),
            ],
            OutlinedButton.icon(
              onPressed: () => _create(ops, user, CountPeriodType.adhoc),
              icon: const Icon(Icons.add),
              label: Text(
                user.isStockCounter
                    ? (AppLocalizations.of(context)?.translate('start_counting') ?? 'Start counting')
                    : 'Ad-hoc',
              ),
            ),
            if (user.canApproveStockCount && widget.onOpenDesk != null)
              FilledButton.tonalIcon(
                onPressed: widget.onOpenDesk,
                icon: const Icon(Icons.dashboard_customize_outlined),
                label: Text(
                  AppLocalizations.of(context)?.translate('count_control_desk') ??
                      'Count desk',
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.builder(
            itemCount: ops.counts.length,
            itemBuilder: (_, i) {
              final c = ops.counts[i];
              final place = ledger.findLocation(c.locationId ?? '')?.name;
              return ListTile(
                title: Text(c.name),
                subtitle: Text(
                  '${place ?? (AppLocalizations.of(context)?.translate('place') ?? 'Place')} · '
                  '${c.periodType.name} · ${c.status.name} · lines ${c.lines.length}',
                ),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    if (c.status == StockDocStatus.draft)
                      TextButton(
                        onPressed: () async {
                          await ops.startCount(c.id);
                          setState(() => _activeCountId = c.id);
                          await widget.onChanged();
                        },
                        child: const Text('Start'),
                      ),
                    if (c.status == StockDocStatus.inProgress || c.status == StockDocStatus.review)
                      TextButton(
                        onPressed: () => setState(() => _activeCountId = c.id),
                        child: const Text('Open'),
                      ),
                    if (c.status == StockDocStatus.posted)
                      TextButton(
                        onPressed: () async {
                          final report =
                              await context.read<InventoryAnalyticsProvider>().periodAccuracyReport(c.id);
                          if (!context.mounted) return;
                          await showDialog(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: Text(AppLocalizations.of(ctx)?.translate('period_accuracy') ?? 'Period accuracy'),
                              content: Text(
                                '${AppLocalizations.of(ctx)?.translate('perfect') ?? 'Perfect'} ${report['perfect']} (${(report['accuracyPct'] as num?)?.toStringAsFixed(1)}%)\n'
                                '${AppLocalizations.of(ctx)?.translate('shortage') ?? 'Shortage'} ${report['shortage']} · ${AppLocalizations.of(ctx)?.translate('value') ?? 'Value'} ${report['lossValue']}\n'
                                '${AppLocalizations.of(ctx)?.translate('surplus') ?? 'Surplus'} ${report['surplus']} · ${AppLocalizations.of(ctx)?.translate('value') ?? 'Value'} ${report['surplusValue']}\n'
                                '${AppLocalizations.of(ctx)?.translate('total') ?? 'Total'} ${report['netValue']}',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () {
                                    final loc = AppLocalizations.of(ctx);
                                    if (loc == null) return;
                                    InventoryPdfHelper.printPeriodReport(
                                      report,
                                      loc,
                                      settings: Provider.of<SettingsProvider>(ctx, listen: false),
                                    );
                                  },
                                  child: const Text('PDF'),
                                ),
                                TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLocalizations.of(ctx)?.translate('close') ?? 'OK')),
                              ],
                            ),
                          );
                        },
                        child: const Text('Report'),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _create(
    InventoryOpsProvider ops,
    UserProvider user,
    CountPeriodType type, {
    int? targetPercent,
  }) async {
    final ledger = context.read<StockLedgerProvider>();
    final locations = ledger.activeLocations;
    if (locations.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)?.translate('no_locations') ??
                'No places found. Add a place first in Locations.',
          ),
        ),
      );
      return;
    }

    String? selectedLocId = ledger.defaultSaleLocationId;
    if (!locations.any((l) => l.id == selectedLocId)) {
      selectedLocId = locations.first.id;
    }

    final loc = AppLocalizations.of(context);
    final countWord = loc?.translate('count') ?? 'Count';
    final selectPlaceTitle =
        loc?.translate('select_place_to_count') ?? 'Select place to count';
    final selectPlaceHint = loc?.translate('select_place_hint') ??
        'Choose which place you are counting. Counts for this place only; other places stay separate and totals sum across places.';
    final placeLabel = loc?.translate('place') ?? 'Place';
    final startCountingLabel =
        loc?.translate('start_counting') ?? 'Start counting';

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(selectPlaceTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                selectPlaceHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: selectedLocId,
                decoration: InputDecoration(
                  labelText: placeLabel,
                ),
                items: locations
                    .map((l) => DropdownMenuItem(value: l.id, child: Text(l.name)))
                    .toList(),
                onChanged: (v) => setLocal(() => selectedLocId = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(startCountingLabel),
            ),
          ],
        ),
      ),
    );
    if (ok != true || selectedLocId == null) return;
    if (!mounted) return;

    final placeName = ledger.findLocation(selectedLocId!)?.name ?? selectedLocId!;
    final now = DateTime.now();
    final key = type == CountPeriodType.yearly
        ? '${now.year}'
        : type == CountPeriodType.monthly
            ? '${now.year}-${now.month.toString().padLeft(2, '0')}'
            : null;
    final name = type == CountPeriodType.monthly
        ? 'Monthly $key · $placeName'
        : type == CountPeriodType.yearly
            ? 'Yearly $key · $placeName'
            : type == CountPeriodType.rolling
                ? 'Rolling ${targetPercent ?? 20}% · $placeName'
                : '$countWord · $placeName';
    final c = await ops.createCount(
      name: name,
      periodType: type,
      periodKey: key,
      locationId: selectedLocId,
      scope: 'location',
      targetPercent: targetPercent,
      freezeSales: type == CountPeriodType.yearly,
      createdBy: user.currentUser?.id,
    );
    await ops.startCount(c.id);
    setState(() => _activeCountId = c.id);
    await widget.onChanged();
  }

  Future<void> _promptAddQty({
    required StockCount count,
    required Product product,
    required InventoryOpsProvider ops,
    required UserProvider user,
  }) async {
    final line = count.lines.where((l) => l.productId == product.id).firstOrNull;
    if (line == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)?.translate('product_not_in_count') ??
                'Product not in this count',
          ),
        ),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => _CountQtySheet(
        count: count,
        product: product,
        ops: ops,
        user: user,
        initialCounted: line.countedQty ?? 0,
      ),
    );
  }

  Widget _countSession(
    StockCount count,
    InventoryOpsProvider ops,
    UserProvider user,
    ProductProvider products,
  ) {
    final counted = count.lines.where((l) => l.countedQty != null).length;
    final total = count.lines.length;
    final ledger = context.watch<StockLedgerProvider>();
    final placeName = ledger.findLocation(count.locationId ?? '')?.name ??
        (AppLocalizations.of(context)?.translate('place') ?? 'Place');
    return Column(
      children: [
        Material(
          color: Theme.of(context).colorScheme.primaryContainer,
          child: ListTile(
            dense: true,
            leading: const Icon(Icons.place),
            title: Text(placeName),
            subtitle: Text(
              AppLocalizations.of(context)?.translate('counting_this_place_only') ??
                  'Counting this place only · same product adds (sums)',
            ),
          ),
        ),
        LinearProgressIndicator(value: total == 0 ? 0 : counted / total),
        Text('$counted / $total'),
        if (count.status == StockDocStatus.inProgress) ...[
          LaniTextField(
            controller: _scanCtrl,
            label: AppLocalizations.of(context)?.translate('scan_or_search') ??
                'Barcode or press Search by name',
            prefix: const Icon(Icons.qr_code_scanner),
            suffix: IconButton(
                tooltip: AppLocalizations.of(context)?.translate('search_product_by_name') ??
                    'Search by name',
                icon: const Icon(Icons.search),
                onPressed: () async {
                  final p = await showProductSearchPicker(context);
                  if (p == null) return;
                  await _promptAddQty(count: count, product: p, ops: ops, user: user);
                },
              ),
            onSubmitted: (v) async {
              final q = v.trim();
              if (q.isEmpty) return;
              try {
                final byBarcode = products.findByBarcode(q);
                if (byBarcode != null) {
                  await ops.incrementCountedByProductId(
                    count.id,
                    byBarcode.id,
                    user.currentUser?.id,
                  );
                  _scanCtrl.clear();
                  return;
                }
                final matches = products.searchProducts(q, limit: 1);
                if (matches.length == 1 &&
                    matches.first.name.toLowerCase() == q.toLowerCase()) {
                  await _promptAddQty(
                    count: count,
                    product: matches.first,
                    ops: ops,
                    user: user,
                  );
                  _scanCtrl.clear();
                  return;
                }
                final picked = await showProductSearchPicker(
                  context,
                  initialQuery: q,
                );
                if (picked != null) {
                  await _promptAddQty(count: count, product: picked, ops: ops, user: user);
                }
                _scanCtrl.clear();
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('That did not save. Try again.')),
                );
                }
              }
            },
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () async {
                    final p = await showProductSearchPicker(context);
                    if (p == null) return;
                    await _promptAddQty(count: count, product: p, ops: ops, user: user);
                  },
                  icon: const Icon(Icons.search),
                  label: Text(
                    AppLocalizations.of(context)?.translate('search_product_by_name') ??
                        'Find by name',
                  ),
                ),
                TextButton(
                  onPressed: () {
                    final loc = AppLocalizations.of(context);
                    if (loc == null) return;
                    InventoryPdfHelper.printCountSheet(
                      count,
                      products,
                      loc,
                      settings: Provider.of<SettingsProvider>(context, listen: false),
                    );
                  },
                  child: Text(AppLocalizations.of(context)?.translate('count_sheet') ?? 'Print sheet'),
                ),
                FilledButton(
                  onPressed: () async {
                    await ops.submitCountForReview(count.id);
                    await widget.onChanged();
                  },
                  child: const Text('Submit for review'),
                ),
              ],
            ),
          ),
        ],
        if ((count.status == StockDocStatus.review || count.status == StockDocStatus.awaitingSecond) &&
            user.canApproveStockCount)
          FilledButton(
            onPressed: () async {
              final result = await ops.approveAndPostCount(
                countId: count.id,
                approverId: user.currentUser?.id ?? '',
                secondApproverId: count.status == StockDocStatus.awaitingSecond
                    ? user.currentUser?.id
                    : null,
              );
              if (!mounted) return;
              if (result == 'needs_second') {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Second approver required for large variances')),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Count posted')),
                );
                setState(() => _activeCountId = null);
              }
              await widget.onChanged();
            },
            child: Text(count.status == StockDocStatus.awaitingSecond
                ? 'Second approve & post'
                : 'Approve & post'),
          ),
        if ((count.status == StockDocStatus.review || count.status == StockDocStatus.awaitingSecond) &&
            user.isStockCounter)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              AppLocalizations.of(context)?.translate('waiting_supervisor_approve') ??
                  'Submitted. Waiting for supervisor/admin to approve.',
              textAlign: TextAlign.center,
            ),
          ),
        Expanded(
          child: ListView.builder(
            itemCount: count.lines.length,
            itemBuilder: (_, i) {
              final line = count.lines[i];
              final p = products.findById(line.productId);
              final showSystem = !count.blind;
              return ListTile(
                dense: true,
                title: Text(p?.name ?? line.productId),
                subtitle: Text(
                  '${p?.barcode ?? ''} · sys ${showSystem ? line.systemQty : '—'} · '
                  'counted ${line.countedQty ?? '—'} · ${line.matchStatus.name}',
                ),
                trailing: count.status == StockDocStatus.inProgress
                    ? IconButton(
                        icon: const Icon(Icons.add),
                        tooltip: AppLocalizations.of(context)?.translate('add_quantity') ??
                            'Add quantity',
                        onPressed: () async {
                          if (p == null) return;
                          await _promptAddQty(
                            count: count,
                            product: p,
                            ops: ops,
                            user: user,
                          );
                        },
                      )
                    : null,
              );
            },
          ),
        ),
      ],
    );
  }
}

extension _X<E> on Iterable<E> {
  E? get firstOrNull {
    final it = iterator;
    return it.moveNext() ? it.current : null;
  }
}

class _CountQtySheet extends StatefulWidget {
  final StockCount count;
  final Product product;
  final InventoryOpsProvider ops;
  final UserProvider user;
  final int initialCounted;

  const _CountQtySheet({
    required this.count,
    required this.product,
    required this.ops,
    required this.user,
    required this.initialCounted,
  });

  @override
  State<_CountQtySheet> createState() => _CountQtySheetState();
}

class _CountQtySheetState extends State<_CountQtySheet> {
  late final TextEditingController _pcsCtrl;
  late final TextEditingController _dozenCtrl;
  late int _runningTotal;
  bool _saving = false;
  String? _lastAddedMsg;
  int? _lastAddedQty;

  @override
  void initState() {
    super.initState();
    _pcsCtrl = TextEditingController();
    _dozenCtrl = TextEditingController();
    _runningTotal = widget.initialCounted;
  }

  @override
  void dispose() {
    _pcsCtrl.dispose();
    _dozenCtrl.dispose();
    super.dispose();
  }

  int get _addTotal {
    var pcs = int.tryParse(_pcsCtrl.text.trim()) ?? 0;
    var dozen = int.tryParse(_dozenCtrl.text.trim()) ?? 0;
    if (pcs < 0) pcs = 0;
    if (dozen < 0) dozen = 0;
    return pcs + (dozen * 12);
  }

  Future<void> _commitAdd({required bool closeAfter}) async {
    if (_saving) return;
    final addTotal = _addTotal;
    if (addTotal <= 0) {
      if (closeAfter && mounted) Navigator.pop(context);
      return;
    }
    setState(() {
      _saving = true;
      _lastAddedMsg = null;
    });
    final loc = AppLocalizations.of(context);
    try {
      await widget.ops.addCountedQty(
        countId: widget.count.id,
        productId: widget.product.id,
        qtyToAdd: addTotal,
        countedBy: widget.user.currentUser?.id,
        wac: widget.product.currentWac,
      );
      if (!mounted) return;
      _runningTotal += addTotal;
      _lastAddedQty = addTotal;
      final msg =
          '${loc?.translate('added') ?? 'Added'} $addTotal ${loc?.translate('pcs') ?? 'pcs'}';
      _pcsCtrl.clear();
      _dozenCtrl.clear();
      if (closeAfter) {
        Navigator.pop(context);
        return;
      }
      setState(() {
        _saving = false;
        _lastAddedMsg = msg;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('That did not save. Try again.')),
                );
    }
  }

  Future<void> _undoLastAdd() async {
    final undoQty = _lastAddedQty;
    if (_saving || undoQty == null || undoQty <= 0) return;
    final loc = AppLocalizations.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: Text(loc?.translate('undo_last_add') ?? 'Undo last add'),
        content: Text(
          loc?.translate('undo_last_add_confirm').replaceAll('{qty}', '$undoQty') ??
              'Remove the last $undoQty pcs you added?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: Text(loc?.translate('no') ?? 'No'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: Text(loc?.translate('yes') ?? 'Yes'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _saving = true);
    try {
      final newTotal = _runningTotal - undoQty;
      await widget.ops.setCountedQty(
        countId: widget.count.id,
        productId: widget.product.id,
        countedQty: newTotal < 0 ? 0 : newTotal,
        countedBy: widget.user.currentUser?.id,
        wac: widget.product.currentWac,
      );
      if (!mounted) return;
      setState(() {
        _runningTotal = newTotal < 0 ? 0 : newTotal;
        _saving = false;
        _lastAddedQty = null;
        _lastAddedMsg =
            '${loc?.translate('undone') ?? 'Undone'} (−$undoQty ${loc?.translate('pcs') ?? 'pcs'})';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('That did not save. Try again.')),
                );
    }
  }

  Future<void> _confirmCancel() async {
    if (_saving) return;
    final loc = AppLocalizations.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: Text(loc?.translate('cancel_counting') ?? 'Cancel counting'),
        content: Text(
          loc?.translate('cancel_counting_confirm') ??
              'Close without adding more for this product?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: Text(loc?.translate('no') ?? 'No'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: Text(loc?.translate('yes') ?? 'Yes'),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final pcs = int.tryParse(_pcsCtrl.text.trim()) ?? 0;
    final dozen = int.tryParse(_dozenCtrl.text.trim()) ?? 0;
    final addTotal = _addTotal;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.product.name,
              style: Theme.of(context).textTheme.titleMedium,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              '${loc?.translate('already_counted') ?? 'Already counted'}: $_runningTotal'
              '${addTotal > 0 ? '  →  ${loc?.translate('new_total') ?? 'New total'}: ${_runningTotal + addTotal}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (_lastAddedMsg != null) ...[
              const SizedBox(height: 4),
              Text(
                _lastAddedMsg!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: LaniTextField(
                    controller: _pcsCtrl,
                    enabled: !_saving,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    label: loc?.translate('pcs') ?? 'Pcs',
                    hint: '0',
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: LaniTextField(
                    controller: _dozenCtrl,
                    enabled: !_saving,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    label: loc?.translate('dozen') ?? 'Dozen',
                    hint: loc?.translate('dozen_times_12') ?? '×12',
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _commitAdd(closeAfter: false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${loc?.translate('will_add') ?? 'Will add'}: $addTotal '
              '${loc?.translate('pcs') ?? 'pcs'}'
              '${dozen > 0 || pcs > 0 ? '  (${dozen > 0 ? '$dozen×12' : ''}${dozen > 0 && pcs > 0 ? ' + ' : ''}${pcs > 0 ? '$pcs' : ''})' : ''}',
              style: Theme.of(context).textTheme.titleSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: (!_saving && addTotal > 0)
                  ? () => _commitAdd(closeAfter: false)
                  : null,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add_circle_outline),
              label: Text(loc?.translate('add_and_continue') ?? 'Add & continue'),
            ),
            if (_lastAddedQty != null && _lastAddedQty! > 0) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _saving ? null : _undoLastAdd,
                icon: const Icon(Icons.undo),
                label: Text(loc?.translate('undo') ?? 'Undo'),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton(
                  onPressed: _saving ? null : _confirmCancel,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: Theme.of(context).textTheme.labelMedium,
                  ),
                  child: Text(loc?.translate('cancel') ?? 'Cancel'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonal(
                    onPressed: _saving ? null : () => _commitAdd(closeAfter: true),
                    child: Text(loc?.translate('done') ?? 'Done'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TransfersView extends StatelessWidget {
  final Future<void> Function() onChanged;
  const _TransfersView({required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final ops = context.watch<InventoryOpsProvider>();
    final ledger = context.watch<StockLedgerProvider>();
    final products = context.watch<ProductProvider>();
    final user = context.watch<UserProvider>();

    return Column(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: () async {
              String? fromId = ledger.defaultSaleLocationId;
              String? toId = ledger.locations
                  .where((l) => l.id != fromId)
                  .map((l) => l.id)
                  .firstOrNull;
              final barcodeCtrl = TextEditingController();
              final qtyCtrl = TextEditingController(text: '1');
              final lines = <StockTransferLine>[];
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => StatefulBuilder(
                  builder: (ctx, setLocal) => AlertDialog(
                    title: const Text('New transfer'),
                    content: SizedBox(
                      width: 420,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DropdownButtonFormField<String>(
                            initialValue: fromId,
                            decoration: const InputDecoration(labelText: 'From'),
                            items: ledger.activeLocations
                                .map((l) => DropdownMenuItem(value: l.id, child: Text(l.name)))
                                .toList(),
                            onChanged: (v) => fromId = v,
                          ),
                          DropdownButtonFormField<String>(
                            initialValue: toId,
                            decoration: const InputDecoration(labelText: 'To'),
                            items: ledger.activeLocations
                                .map((l) => DropdownMenuItem(value: l.id, child: Text(l.name)))
                                .toList(),
                            onChanged: (v) => toId = v,
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: LaniTextField(
                                  controller: barcodeCtrl,
                                  label: 'Barcode',
                                ),
                              ),
                              SizedBox(
                                width: 80,
                                child: LaniTextField(
                                  controller: qtyCtrl,
                                  label: 'Qty',
                                  keyboardType: TextInputType.number,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.search),
                                tooltip: 'Find by name',
                                onPressed: () async {
                                  final p = await showProductSearchPicker(context);
                                  if (p == null) return;
                                  barcodeCtrl.text = p.barcode.isNotEmpty ? p.barcode : p.name;
                                  lines.add(StockTransferLine(
                                    transferId: '',
                                    productId: p.id,
                                    qty: int.tryParse(qtyCtrl.text) ?? 1,
                                  ));
                                  setLocal(() {});
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.add),
                                onPressed: () {
                                  final q = barcodeCtrl.text.trim();
                                  final p = products.findByBarcode(q) ??
                                      products.searchProducts(q, limit: 1).firstOrNull;
                                  if (p == null) return;
                                  lines.add(StockTransferLine(
                                    transferId: '',
                                    productId: p.id,
                                    qty: int.tryParse(qtyCtrl.text) ?? 1,
                                  ));
                                  setLocal(() {});
                                  barcodeCtrl.clear();
                                },
                              ),
                            ],
                          ),
                          ...lines.map((l) {
                            final p = products.findById(l.productId);
                            return ListTile(
                              dense: true,
                              title: Text('${p?.name} × ${l.qty}'),
                            );
                          }),
                        ],
                      ),
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create & post')),
                    ],
                  ),
                ),
              );
              if (ok == true && fromId != null && toId != null && lines.isNotEmpty) {
                final t = await ops.createTransfer(
                  fromLocationId: fromId!,
                  toLocationId: toId!,
                  lines: lines,
                  userId: user.currentUser?.id,
                );
                await ops.postTransfer(t.id);
                await onChanged();
              }
            },
            icon: const Icon(Icons.add),
            label: const Text('New transfer'),
          ),
        ),
        Expanded(
          child: ListView(
            children: ops.transfers
                .map(
                  (t) => ListTile(
                    title: Text('${t.fromLocationId} → ${t.toLocationId}'),
                    subtitle: Text('${t.status.name} · ${t.lines.length} lines · ${t.createdAt}'),
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }
}

class _AdjustView extends StatelessWidget {
  final Future<void> Function() onChanged;
  const _AdjustView({required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final ops = context.watch<InventoryOpsProvider>();
    final ledger = context.watch<StockLedgerProvider>();
    final products = context.watch<ProductProvider>();
    final user = context.watch<UserProvider>();

    return Column(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: () async {
              var reason = AdjustmentReason.correction;
              String? locId = ledger.defaultSaleLocationId;
              final barcodeCtrl = TextEditingController();
              final qtyCtrl = TextEditingController(text: '-1');
              final noteCtrl = TextEditingController();
              Product? selected;
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => StatefulBuilder(
                  builder: (ctx, setLocal) => AlertDialog(
                    title: const Text('Stock adjustment'),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        DropdownButtonFormField<AdjustmentReason>(
                          initialValue: reason,
                          items: AdjustmentReason.values
                              .map((r) => DropdownMenuItem(value: r, child: Text(r.name)))
                              .toList(),
                          onChanged: (v) => reason = v ?? reason,
                        ),
                        DropdownButtonFormField<String>(
                          initialValue: locId,
                          items: ledger.activeLocations
                              .map((l) => DropdownMenuItem(value: l.id, child: Text(l.name)))
                              .toList(),
                          onChanged: (v) => locId = v,
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: LaniTextField(
                                controller: barcodeCtrl,
                                label: selected?.name ?? 'Barcode or name',
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.search),
                              onPressed: () async {
                                final p = await showProductSearchPicker(context);
                                if (p == null) return;
                                selected = p;
                                barcodeCtrl.text = p.name;
                                setLocal(() {});
                              },
                            ),
                          ],
                        ),
                        LaniTextField(
                          controller: qtyCtrl,
                          label: 'Qty change (+/-)',
                          keyboardType: TextInputType.number,
                        ),
                        LaniTextField(controller: noteCtrl, label: 'Note'),
                      ],
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Post')),
                    ],
                  ),
                ),
              );
              if (ok == true) {
                final q = barcodeCtrl.text.trim();
                final p = selected ??
                    products.findByBarcode(q) ??
                    products.searchProducts(q, limit: 1).firstOrNull;
                if (p == null || locId == null) return;
                try {
                  await ops.createAndPostAdjustment(
                    locationId: locId!,
                    reason: reason,
                    lines: [
                      StockAdjustmentLine(
                        adjustmentId: '',
                        productId: p.id,
                        qtyChange: int.tryParse(qtyCtrl.text) ?? 0,
                      ),
                    ],
                    userId: user.currentUser?.id,
                    note: noteCtrl.text,
                    photoRequiredThreshold: 1e12,
                  );
                  await onChanged();
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('That did not save. Try again.')),
                );
                  }
                }
              }
            },
            icon: const Icon(Icons.add),
            label: const Text('New adjustment'),
          ),
        ),
        Expanded(
          child: ListView(
            children: ops.adjustments
                .map(
                  (a) => ListTile(
                    title: Text('${a.reason.name} · ${a.status.name}'),
                    subtitle: Text('${a.note ?? ''} · ${a.createdAt}'),
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }
}

class _SuppliersView extends StatelessWidget {
  final Future<void> Function() onChanged;
  const _SuppliersView({required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final ops = context.watch<InventoryOpsProvider>();
    return Column(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: () async {
              final name = TextEditingController();
              final phone = TextEditingController();
              final notes = TextEditingController();
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Supplier'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LaniTextField(controller: name, label: 'Name'),
                      LaniTextField(controller: phone, label: 'Phone'),
                      LaniTextField(controller: notes, label: 'Notes'),
                    ],
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
                  ],
                ),
              );
              if (ok == true && name.text.trim().isNotEmpty) {
                await ops.saveSupplier(Supplier(
                  id: DateTime.now().toIso8601String(),
                  name: name.text.trim(),
                  phone: phone.text.trim(),
                  address: '',
                  email: '',
                  notes: notes.text.trim(),
                ));
                await onChanged();
              }
            },
            icon: const Icon(Icons.add),
            label: const Text('Add supplier'),
          ),
        ),
        Expanded(
          child: ListView(
            children: ops.suppliers
                .map((s) => ListTile(title: Text(s.name), subtitle: Text(s.phone)))
                .toList(),
          ),
        ),
      ],
    );
  }
}

class _PurchaseView extends StatelessWidget {
  final Future<void> Function() onChanged;
  const _PurchaseView({required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final invoices = context.watch<InvoiceProvider>();
    final ops = context.watch<InventoryOpsProvider>();
    final products = context.watch<ProductProvider>();
    final user = context.watch<UserProvider>();
    final ledger = context.watch<StockLedgerProvider>();

    return Column(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: () async {
              Supplier? supplier = ops.suppliers.isEmpty ? null : ops.suppliers.first;
              final barcodeCtrl = TextEditingController();
              final qtyCtrl = TextEditingController(text: '1');
              final priceCtrl = TextEditingController();
              final items = <InvoiceItem>[];
              String? lotCode;
              String? expiry;
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => StatefulBuilder(
                  builder: (ctx, setLocal) => AlertDialog(
                    title: const Text('Purchase invoice'),
                    content: SizedBox(
                      width: 480,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DropdownButtonFormField<Supplier>(
                            initialValue: supplier,
                            decoration: const InputDecoration(labelText: 'Supplier'),
                            items: ops.suppliers
                                .map((s) => DropdownMenuItem(value: s, child: Text(s.name)))
                                .toList(),
                            onChanged: (v) => supplier = v,
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: LaniTextField(
                                  controller: barcodeCtrl,
                                  label: 'Barcode',
                                ),
                              ),
                              SizedBox(
                                width: 70,
                                child: LaniTextField(
                                  controller: qtyCtrl,
                                  label: 'Qty',
                                ),
                              ),
                              SizedBox(
                                width: 100,
                                child: LaniTextField(
                                  controller: priceCtrl,
                                  label: 'Cost',
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.search),
                                onPressed: () async {
                                  final p = await showProductSearchPicker(context);
                                  if (p == null) return;
                                  items.add(InvoiceItem(
                                    productId: p.id,
                                    productName: p.name,
                                    quantity: int.tryParse(qtyCtrl.text) ?? 1,
                                    purchasePrice: double.tryParse(priceCtrl.text) ?? p.currentWac,
                                    salePrice: p.price,
                                  ));
                                  setLocal(() {});
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.add),
                                onPressed: () {
                                  final q = barcodeCtrl.text.trim();
                                  final p = products.findByBarcode(q) ??
                                      products.searchProducts(q, limit: 1).firstOrNull;
                                  if (p == null) return;
                                  items.add(InvoiceItem(
                                    productId: p.id,
                                    productName: p.name,
                                    quantity: int.tryParse(qtyCtrl.text) ?? 1,
                                    purchasePrice: double.tryParse(priceCtrl.text) ?? p.currentWac,
                                    salePrice: p.price,
                                  ));
                                  setLocal(() {});
                                  barcodeCtrl.clear();
                                },
                              ),
                            ],
                          ),
                          LaniTextField(
                            label: 'Lot code (optional)',
                            onChanged: (v) => lotCode = v,
                          ),
                          LaniTextField(
                            label: 'Expiry YYYY-MM-DD (optional)',
                            onChanged: (v) => expiry = v,
                          ),
                          ...items.map((i) => ListTile(
                                dense: true,
                                title: Text('${i.productName} × ${i.quantity} @ ${i.purchasePrice}'),
                              )),
                        ],
                      ),
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Receive'),
                      ),
                    ],
                  ),
                ),
              );
              if (ok == true && items.isNotEmpty) {
                await invoices.addInvoice(Invoice(
                  id: '',
                  invoiceNumber: '',
                  supplierId: supplier?.id ?? '',
                  supplierName: supplier?.name ?? '',
                  date: DateTime.now(),
                  items: items,
                  userId: user.currentUser?.id ?? '',
                ));
                // Lots if provided
                if (lotCode != null && lotCode!.trim().isNotEmpty) {
                  for (final item in items) {
                    final p = products.findById(item.productId);
                    if (p?.trackLots == true || lotCode!.isNotEmpty) {
                      await ops.receiveLot(
                        productId: item.productId,
                        locationId: ledger.defaultReceiveLocationId,
                        lotCode: lotCode!.trim(),
                        qty: item.quantity,
                        expiryDate: expiry,
                        unitCost: item.purchasePrice,
                      );
                    }
                  }
                }
                await onChanged();
              }
            },
            icon: const Icon(Icons.add),
            label: const Text('New purchase'),
          ),
        ),
        Expanded(
          child: ListView(
            children: invoices.invoices
                .map(
                  (inv) => ListTile(
                    title: Text(inv.invoiceNumber),
                    subtitle: Text('${inv.supplierName} · ${inv.date} · ${inv.totalAmount}'),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        await invoices.deleteInvoice(inv.id);
                        await onChanged();
                      },
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }
}

class _ReserveView extends StatelessWidget {
  final Future<void> Function() onChanged;
  const _ReserveView({required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final ops = context.watch<InventoryOpsProvider>();
    final products = context.watch<ProductProvider>();
    final user = context.watch<UserProvider>();
    return Column(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: () async {
              final barcodeCtrl = TextEditingController();
              final qtyCtrl = TextEditingController(text: '1');
              final noteCtrl = TextEditingController();
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Reserve stock'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LaniTextField(controller: barcodeCtrl, label: 'Barcode'),
                      LaniTextField(controller: qtyCtrl, label: 'Qty'),
                      LaniTextField(controller: noteCtrl, label: 'Note'),
                    ],
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reserve')),
                  ],
                ),
              );
              if (ok == true) {
                final p = products.findByBarcode(barcodeCtrl.text.trim());
                if (p == null) return;
                try {
                  await ops.createReservation(
                    productId: p.id,
                    qty: int.tryParse(qtyCtrl.text) ?? 1,
                    note: noteCtrl.text,
                    userId: user.currentUser?.id,
                  );
                  await onChanged();
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('That did not save. Try again.')),
                );
                  }
                }
              }
            },
            icon: const Icon(Icons.add),
            label: const Text('New reservation'),
          ),
        ),
        Expanded(
          child: ListView(
            children: ops.activeReservations.map((r) {
              final p = products.findById(r.productId);
              return ListTile(
                title: Text('${p?.name ?? r.productId} × ${r.qty}'),
                subtitle: Text(r.note ?? ''),
                trailing: TextButton(
                  onPressed: () async {
                    await ops.releaseReservation(r.id);
                    await onChanged();
                  },
                  child: const Text('Release'),
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

class _ReorderView extends StatefulWidget {
  @override
  State<_ReorderView> createState() => _ReorderViewState();
}

class _ReorderViewState extends State<_ReorderView> {
  List<Map<String, dynamic>> _rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _rows = await context.read<InventoryAnalyticsProvider>().reorderSuggestions();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      itemCount: _rows.length,
      itemBuilder: (_, i) {
        final r = _rows[i];
        final p = r['product'];
        return ListTile(
          title: Text(p.name),
          subtitle: Text(
            'Stock ${r['available']} · reorder @ ${r['reorderPoint']} · suggest ${r['suggestedQty']}'
            '${r['daysOfCover'] != null ? ' · cover ${(r['daysOfCover'] as num).toStringAsFixed(1)}d' : ''}',
          ),
        );
      },
    );
  }
}

class _ReportsView extends StatefulWidget {
  @override
  State<_ReportsView> createState() => _ReportsViewState();
}

class _ReportsViewState extends State<_ReportsView> {
  String _summary = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final analytics = context.read<InventoryAnalyticsProvider>();
    final now = DateTime.now();
    final val = await analytics.inventoryValuation();
    final shrink = await analytics.shrinkageForMonth(now.year, now.month);
    final dead = await analytics.deadStock();
    final perf = await analytics.counterPerformance();
    final abc = await analytics.abcClassification();
    final aCount = abc.values.where((v) => v == 'A').length;
    setState(() {
      _summary = 'Valuation: ${val.toStringAsFixed(0)}\n'
          'Shrinkage this month: ${shrink['shrinkagePct']?.toStringAsFixed(2)}% '
          '(loss ${shrink['lossValue']})\n'
          'Dead stock (90d): ${dead.length} SKUs\n'
          'ABC class A: $aCount\n'
          'Counters tracked: ${perf.length}';
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        Text(_summary, style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _load,
          child: const Text('Refresh analytics'),
        ),
      ],
    );
  }
}

class _RmaView extends StatelessWidget {
  final Future<void> Function() onChanged;
  const _RmaView({required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final ops = context.watch<InventoryOpsProvider>();
    final products = context.watch<ProductProvider>();
    final ledger = context.watch<StockLedgerProvider>();
    final user = context.watch<UserProvider>();

    return Column(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: () async {
              if (ops.suppliers.isEmpty) return;
              final supplier = ops.suppliers.first;
              final barcodeCtrl = TextEditingController();
              final qtyCtrl = TextEditingController(text: '1');
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Supplier return (RMA)'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Supplier: ${supplier.name}'),
                      LaniTextField(controller: barcodeCtrl, label: 'Barcode'),
                      LaniTextField(controller: qtyCtrl, label: 'Qty'),
                    ],
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Post')),
                  ],
                ),
              );
              if (ok == true) {
                final p = products.findByBarcode(barcodeCtrl.text.trim());
                if (p == null) return;
                await ops.createAndPostRma(
                  supplierId: supplier.id,
                  supplierName: supplier.name,
                  locationId: ledger.defaultReceiveLocationId,
                  lines: [
                    SupplierReturnLine(
                      returnId: '',
                      productId: p.id,
                      qty: int.tryParse(qtyCtrl.text) ?? 1,
                      unitCost: p.currentWac,
                    ),
                  ],
                  userId: user.currentUser?.id,
                );
                await onChanged();
              }
            },
            icon: const Icon(Icons.add),
            label: const Text('New RMA'),
          ),
        ),
        Expanded(
          child: ListView(
            children: ops.rmas
                .map((r) => ListTile(
                      title: Text(r.supplierName),
                      subtitle: Text('${r.status.name} · ${r.createdAt}'),
                    ))
                .toList(),
          ),
        ),
      ],
    );
  }
}

class _PackView extends StatelessWidget {
  final Future<void> Function() onChanged;
  const _PackView({required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final ops = context.watch<InventoryOpsProvider>();
    final products = context.watch<ProductProvider>();
    final ledger = context.watch<StockLedgerProvider>();
    final user = context.watch<UserProvider>();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: () => _run(context, ops, products, ledger, user, pack: true),
              icon: const Icon(Icons.archive_outlined),
              label: const Text('Pack units → packs'),
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: () => _run(context, ops, products, ledger, user, pack: false),
              icon: const Icon(Icons.unarchive_outlined),
              label: const Text('Unpack packs → units'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _run(
    BuildContext context,
    InventoryOpsProvider ops,
    ProductProvider products,
    StockLedgerProvider ledger,
    UserProvider user, {
    required bool pack,
  }) async {
    final barcodeCtrl = TextEditingController();
    final packsCtrl = TextEditingController(text: '1');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(pack ? 'Pack' : 'Unpack'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LaniTextField(controller: barcodeCtrl, label: 'Barcode'),
            LaniTextField(controller: packsCtrl, label: 'Packs'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('OK')),
        ],
      ),
    );
    if (ok != true) return;
    final p = products.findByBarcode(barcodeCtrl.text.trim());
    if (p == null) return;
    final n = int.tryParse(packsCtrl.text) ?? 1;
    if (pack) {
      await ops.packUnits(
        productId: p.id,
        locationId: ledger.defaultSaleLocationId,
        packs: n,
        userId: user.currentUser?.id,
      );
    } else {
      await ops.unpackUnits(
        productId: p.id,
        locationId: ledger.defaultSaleLocationId,
        packs: n,
        userId: user.currentUser?.id,
      );
    }
    await onChanged();
  }
}
