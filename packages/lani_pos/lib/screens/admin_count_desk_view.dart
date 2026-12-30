import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../helpers/app_localizations.dart';
import '../helpers/pos_user_label.dart';
import '../helpers/responsive.dart';
import '../models/inventory_models.dart';
import '../models/product.dart';
import '../providers/inventory_ops_provider.dart';
import '../providers/product_provider.dart';
import '../providers/stock_ledger_provider.dart';
import '../providers/user_provider.dart';

/// Advanced admin console for inspecting and editing stock counts.
class AdminCountDeskView extends StatefulWidget {
  final Future<void> Function() onChanged;
  const AdminCountDeskView({super.key, required this.onChanged});

  @override
  State<AdminCountDeskView> createState() => _AdminCountDeskViewState();
}

class _AdminCountDeskRow {
  final StockCount count;
  final StockCountLine line;
  final Product? product;

  _AdminCountDeskRow({
    required this.count,
    required this.line,
    required this.product,
  });
}

class _AdminCountDeskViewState extends State<AdminCountDeskView> {
  String? _countId; // null = all counts
  String? _placeId;
  String? _userId;
  CountMatchStatus? _match;
  String _query = '';
  bool _onlyCounted = false;
  bool _onlyVariance = false;
  DateTime? _from;
  DateTime? _to;
  String _sort = 'name'; // name | variance | time | counted

  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _t(String key, [String fallback = '']) =>
      AppLocalizations.of(context)?.translate(key) ?? fallback;

  String _userName(UserProvider users, String? id) {
    if (id == null || id.isEmpty) return '—';
    return posUserLabel(users, id, loc: AppLocalizations.of(context));
  }

  String _placeName(StockLedgerProvider ledger, String? id) {
    if (id == null || id.isEmpty) return '—';
    return ledger.findLocation(id)?.name ?? id;
  }

  DateTime? _parseTime(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  List<_AdminCountDeskRow> _buildRows({
    required InventoryOpsProvider ops,
    required ProductProvider products,
  }) {
    final counts = ops.counts.where((c) {
      if (_countId != null && c.id != _countId) return false;
      if (_placeId != null && c.locationId != _placeId) return false;
      return true;
    });

    final rows = <_AdminCountDeskRow>[];
    for (final c in counts) {
      for (final line in c.lines) {
        rows.add(_AdminCountDeskRow(
          count: c,
          line: line,
          product: products.findById(line.productId),
        ));
      }
    }

    return rows.where((r) {
      if (_onlyCounted && r.line.countedQty == null) return false;
      if (_onlyVariance &&
          (r.line.countedQty == null || r.line.variance == 0)) {
        return false;
      }
      if (_match != null && r.line.matchStatus != _match) return false;
      if (_userId != null && r.line.countedBy != _userId) return false;

      final at = _parseTime(r.line.countedAt) ?? _parseTime(r.count.createdAt);
      if (_from != null && at != null && at.isBefore(_from!)) return false;
      if (_to != null && at != null && at.isAfter(_to!.add(const Duration(days: 1)))) {
        return false;
      }
      if (_from != null && at == null) return false;

      final q = _query.trim().toLowerCase();
      if (q.isNotEmpty) {
        final name = (r.product?.name ?? '').toLowerCase();
        final barcode = (r.product?.barcode ?? '').toLowerCase();
        final countName = r.count.name.toLowerCase();
        if (!name.contains(q) && !barcode.contains(q) && !countName.contains(q)) {
          return false;
        }
      }
      return true;
    }).toList()
      ..sort((a, b) {
        switch (_sort) {
          case 'variance':
            return b.line.varianceValue.compareTo(a.line.varianceValue);
          case 'time':
            final ta = _parseTime(a.line.countedAt)?.millisecondsSinceEpoch ?? 0;
            final tb = _parseTime(b.line.countedAt)?.millisecondsSinceEpoch ?? 0;
            return tb.compareTo(ta);
          case 'counted':
            return (b.line.countedQty ?? -1).compareTo(a.line.countedQty ?? -1);
          default:
            return (a.product?.name ?? a.line.productId)
                .toLowerCase()
                .compareTo((b.product?.name ?? b.line.productId).toLowerCase());
        }
      });
  }

  Set<String> _counterIds(InventoryOpsProvider ops) {
    final ids = <String>{};
    for (final c in ops.counts) {
      for (final l in c.lines) {
        if (l.countedBy != null && l.countedBy!.isNotEmpty) ids.add(l.countedBy!);
      }
    }
    return ids;
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final initial = isFrom ? (_from ?? DateTime.now()) : (_to ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _from = DateTime(picked.year, picked.month, picked.day);
      } else {
        _to = DateTime(picked.year, picked.month, picked.day);
      }
    });
  }

  Future<void> _editLine(_AdminCountDeskRow row) async {
    final user = context.read<UserProvider>();
    if (!user.canApproveStockCount) return;
    final ops = context.read<InventoryOpsProvider>();
    final loc = AppLocalizations.of(context);

    if (row.count.status == StockDocStatus.posted ||
        row.count.status == StockDocStatus.cancelled) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(_t('edit_locked_count', 'Edit locked count?')),
          content: Text(
            _t(
              'edit_locked_count_hint',
              'This count is ${row.count.status.name}. Changes will not reverse posted stock. Continue?',
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_t('no', 'No'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_t('yes', 'Yes'))),
          ],
        ),
      );
      if (ok != true) return;
      if (!mounted) return;
    }

    final sysCtrl = TextEditingController(text: '${row.line.systemQty}');
    final pcsCtrl = TextEditingController(
      text: row.line.countedQty == null ? '' : '${row.line.countedQty}',
    );
    final dozenCtrl = TextEditingController();

    if (!mounted) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            16 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: StatefulBuilder(
            builder: (ctx, setLocal) {
              final pcs = int.tryParse(pcsCtrl.text.trim());
              final dozen = int.tryParse(dozenCtrl.text.trim()) ?? 0;
              final base = pcs ?? 0;
              final preview = base + (dozen < 0 ? 0 : dozen) * 12;
              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      row.product?.name ?? row.line.productId,
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                    Text(
                      '${row.product?.barcode ?? ''} · ${row.count.name}',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: sysCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: _t('system_qty', 'System qty'),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) => setLocal(() {}),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: pcsCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: _t('counted_pcs', 'Counted pcs'),
                              border: const OutlineInputBorder(),
                              isDense: true,
                              hintText: _t('leave_empty_unchecked', 'Empty = unchecked'),
                            ),
                            onChanged: (_) => setLocal(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: dozenCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: _t('dozen', 'Dozen'),
                              helperText: _t('dozen_times_12', '×12'),
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                            onChanged: (_) => setLocal(() {}),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      pcsCtrl.text.trim().isEmpty && dozenCtrl.text.trim().isEmpty
                          ? _t('will_mark_unchecked', 'Will mark as unchecked')
                          : '${_t('will_set_counted', 'Will set counted')}: $preview',
                      style: Theme.of(ctx).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: Text(loc?.translate('cancel') ?? 'Cancel'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: Text(loc?.translate('save') ?? 'Save'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );

    if (saved != true) return;
    final sys = int.tryParse(sysCtrl.text.trim()) ?? row.line.systemQty;
    final pcsRaw = pcsCtrl.text.trim();
    final dozen = int.tryParse(dozenCtrl.text.trim()) ?? 0;
    int? counted;
    if (pcsRaw.isEmpty && dozen == 0) {
      counted = null;
    } else {
      counted = (int.tryParse(pcsRaw) ?? 0) + (dozen < 0 ? 0 : dozen) * 12;
    }
    await ops.adminUpdateCountLine(
      countId: row.count.id,
      productId: row.line.productId,
      systemQty: sys < 0 ? 0 : sys,
      countedQty: counted,
      countedBy: user.currentUser?.id,
      wac: row.product?.currentWac,
    );
    await widget.onChanged();
  }

  Color _matchColor(BuildContext context, CountMatchStatus s) {
    final cs = Theme.of(context).colorScheme;
    switch (s) {
      case CountMatchStatus.perfect:
        return Colors.green.shade700;
      case CountMatchStatus.shortage:
        return cs.error;
      case CountMatchStatus.surplus:
        return Colors.orange.shade800;
      case CountMatchStatus.unchecked:
        return cs.outline;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ops = context.watch<InventoryOpsProvider>();
    final products = context.watch<ProductProvider>();
    final ledger = context.watch<StockLedgerProvider>();
    final users = context.watch<UserProvider>();
    final dateFmt = DateFormat.yMMMd().add_Hm();
    final compact = AppResponsive.isCompact(context);

    final rows = _buildRows(ops: ops, products: products);
    final counted = rows.where((r) => r.line.countedQty != null).length;
    final perfect = rows.where((r) => r.line.matchStatus == CountMatchStatus.perfect).length;
    final shortage = rows.where((r) => r.line.matchStatus == CountMatchStatus.shortage).length;
    final surplus = rows.where((r) => r.line.matchStatus == CountMatchStatus.surplus).length;
    final lossValue = rows
        .where((r) => r.line.variance < 0)
        .fold<double>(0, (s, r) => s + r.line.varianceValue);
    final counterIds = _counterIds(ops);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _t('count_control_desk', 'Count control desk'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(
          _t(
            'count_control_desk_hint',
            'Filter by place, counter, and time. Edit any counted numbers.',
          ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        _filterPanel(ops, ledger, users, counterIds, compact),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _statChip(_t('lines', 'Lines'), '${rows.length}'),
            _statChip(_t('counted', 'Counted'), '$counted'),
            _statChip(_t('perfect', 'Perfect'), '$perfect', Colors.green.shade700),
            _statChip(_t('shortage', 'Shortage'), '$shortage', Theme.of(context).colorScheme.error),
            _statChip(_t('surplus', 'Surplus'), '$surplus', Colors.orange.shade800),
            _statChip(
              _t('loss_value', 'Loss value'),
              lossValue.toStringAsFixed(0),
              Theme.of(context).colorScheme.error,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(_t('sort_by', 'Sort'), style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(width: 8),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'name', label: Text(_t('name', 'Name'))),
                    ButtonSegment(value: 'variance', label: Text(_t('variance', 'Variance'))),
                    ButtonSegment(value: 'time', label: Text(_t('time', 'Time'))),
                    ButtonSegment(value: 'counted', label: Text(_t('counted_qty', 'Counted'))),
                  ],
                  selected: {_sort},
                  onSelectionChanged: (s) => setState(() => _sort = s.first),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: rows.isEmpty
              ? Center(child: Text(_t('no_matching_lines', 'No matching lines')))
              : ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final r = rows[i];
                    final at = _parseTime(r.line.countedAt);
                    final canEdit = users.canApproveStockCount;
                    return ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      title: Text(
                        r.product?.name ?? r.line.productId,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        [
                          r.product?.barcode ?? '',
                          _placeName(ledger, r.count.locationId),
                          r.count.name,
                          '${_t('sys', 'Sys')} ${r.line.systemQty}',
                          '${_t('counted', 'Counted')} ${r.line.countedQty ?? '—'}',
                          '${_t('var', 'Var')} ${r.line.variance}',
                          '${_t('counter', 'Counter')}: ${_userName(users, r.line.countedBy)}',
                          if (at != null) dateFmt.format(at.toLocal()),
                          r.count.status.name,
                        ].where((e) => e.toString().trim().isNotEmpty).join(' · '),
                        maxLines: compact ? 3 : 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      leading: CircleAvatar(
                        radius: 16,
                        backgroundColor: _matchColor(context, r.line.matchStatus).withValues(alpha: 0.15),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontSize: 11,
                            color: _matchColor(context, r.line.matchStatus),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      trailing: canEdit
                          ? IconButton(
                              tooltip: _t('edit', 'Edit'),
                              icon: const Icon(Icons.edit_note),
                              onPressed: () => _editLine(r),
                            )
                          : null,
                      onTap: canEdit ? () => _editLine(r) : null,
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _statChip(String label, String value, [Color? color]) {
    return Chip(
      visualDensity: VisualDensity.compact,
      label: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: '$label: '),
            TextSpan(
              text: value,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterPanel(
    InventoryOpsProvider ops,
    StockLedgerProvider ledger,
    UserProvider users,
    Set<String> counterIds,
    bool compact,
  ) {
    final dateFmt = DateFormat.yMMMd();
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search),
                hintText: _t('search_product_or_count', 'Search product / barcode / count'),
                border: const OutlineInputBorder(),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SizedBox(
                  width: compact ? double.infinity : 220,
                  child: DropdownButtonFormField<String?>(
                    value: _countId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: _t('count_session', 'Count session'),
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      DropdownMenuItem(value: null, child: Text(_t('all_counts', 'All counts'))),
                      ...ops.counts.map(
                        (c) => DropdownMenuItem(
                          value: c.id,
                          child: Text(
                            '${c.name} (${c.status.name})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _countId = v),
                  ),
                ),
                SizedBox(
                  width: compact ? double.infinity : 180,
                  child: DropdownButtonFormField<String?>(
                    value: _placeId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: _t('place', 'Place'),
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      DropdownMenuItem(value: null, child: Text(_t('all_places', 'All places'))),
                      ...ledger.activeLocations.map(
                        (l) => DropdownMenuItem(value: l.id, child: Text(l.name)),
                      ),
                    ],
                    onChanged: (v) => setState(() => _placeId = v),
                  ),
                ),
                SizedBox(
                  width: compact ? double.infinity : 180,
                  child: DropdownButtonFormField<String?>(
                    value: _userId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: _t('counter', 'Counter'),
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      DropdownMenuItem(value: null, child: Text(_t('all_counters', 'All counters'))),
                      ...counterIds.map(
                        (id) => DropdownMenuItem(
                          value: id,
                          child: Text(_userName(users, id)),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _userId = v),
                  ),
                ),
                SizedBox(
                  width: compact ? double.infinity : 160,
                  child: DropdownButtonFormField<CountMatchStatus?>(
                    value: _match,
                    isExpanded: true,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: _t('match_status', 'Match'),
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      DropdownMenuItem(value: null, child: Text(_t('all', 'All'))),
                      ...CountMatchStatus.values.map(
                        (m) => DropdownMenuItem(value: m, child: Text(m.name)),
                      ),
                    ],
                    onChanged: (v) => setState(() => _match = v),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _pickDate(isFrom: true),
                  icon: const Icon(Icons.event, size: 18),
                  label: Text(
                    _from == null
                        ? _t('from_date', 'From date')
                        : dateFmt.format(_from!),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _pickDate(isFrom: false),
                  icon: const Icon(Icons.event_available, size: 18),
                  label: Text(
                    _to == null ? _t('to_date', 'To date') : dateFmt.format(_to!),
                  ),
                ),
                FilterChip(
                  label: Text(_t('only_counted', 'Only counted')),
                  selected: _onlyCounted,
                  onSelected: (v) => setState(() => _onlyCounted = v),
                ),
                FilterChip(
                  label: Text(_t('only_variance', 'Only variance')),
                  selected: _onlyVariance,
                  onSelected: (v) => setState(() => _onlyVariance = v),
                ),
                TextButton.icon(
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() {
                      _countId = null;
                      _placeId = null;
                      _userId = null;
                      _match = null;
                      _query = '';
                      _onlyCounted = false;
                      _onlyVariance = false;
                      _from = null;
                      _to = null;
                      _sort = 'name';
                    });
                  },
                  icon: const Icon(Icons.filter_alt_off, size: 18),
                  label: Text(_t('clear_filters', 'Clear filters')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
