import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lanicenter_supplier/features/counter/counter_role.dart';
import 'package:lanicenter_supplier/features/counter/day/day_session.dart';
import 'package:lanicenter_supplier/features/counter/queue/sale_outbox.dart';
import 'package:lanicenter_supplier/features/counter/order/online_order.dart';
import 'package:lanicenter_supplier/features/counter/sale/sale_draft.dart';
import 'package:lanicenter_supplier/features/counter/shelf/stock_movement.dart';
import 'package:lanicenter_supplier/models/product_item.dart';
import 'package:lanicenter_supplier/core/utils/api_errors.dart';
import 'package:lanicenter_supplier/l10n/app_strings.dart';
import 'package:lanicenter_supplier/providers/auth_provider.dart';

class CounterState {
  const CounterState({
    this.ready = false,
    this.loadingCatalog = false,
    this.busy = false,
    this.error = '',
    this.notice = '',
    this.query = '',
    this.day,
    this.lines = const [],
    this.held = const [],
    this.products = const [],
    this.sales = const [],
    this.onlineOrders = const [],
    this.role = CounterRole.counter,
  });

  final bool ready;
  final bool loadingCatalog;
  final bool busy;
  final String error;
  final String notice;
  final String query;
  final DaySession? day;
  final List<SaleLine> lines;
  final List<SaleLine> held;
  final List<CounterProduct> products;
  final List<QueuedSale> sales;
  final List<OnlineOrder> onlineOrders;
  final CounterRole role;

  int reservedQty(String productId) {
    var qty = 0;
    for (final order in onlineOrders) {
      if (!order.reservesStock) continue;
      for (final line in order.lines) {
        if (line.productId == productId) qty += line.qty;
      }
    }
    return qty;
  }

  int availableQty(CounterProduct product) {
    final left = product.stock - reservedQty(product.id);
    return left < 0 ? 0 : left;
  }

  int get totalIqd => lines.fold(0, (sum, line) => sum + line.lineIqd);

  bool get payBlocked =>
      lines.isEmpty || lines.any((line) => line.outOfStock);

  int _methodTotal(String dayId, String method) {
    var taken = 0;
    for (final sale in sales) {
      if (sale.dayId == dayId &&
          sale.status != 'rejected' &&
          sale.method == method) {
        taken += sale.totalIqd;
      }
    }
    return taken;
  }

  int expectedCashIqd(DaySession day) =>
      day.cashOpenIqd + _methodTotal(day.id, 'cash');

  int cardTotalIqd(DaySession day) => _methodTotal(day.id, 'card');

  int debtAddedIqd(DaySession day) => _methodTotal(day.id, 'debt');

  List<CounterProduct> get visible {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return products.take(12).toList();
    return products.where((product) {
      final blob =
          '${product.nameCkb} ${product.nameEn} ${product.nameAr}'.toLowerCase();
      return blob.contains(q);
    }).take(30).toList();
  }

  CounterState copyWith({
    bool? ready,
    bool? loadingCatalog,
    bool? busy,
    String? error,
    String? notice,
    String? query,
    DaySession? day,
    bool clearDay = false,
    List<SaleLine>? lines,
    List<SaleLine>? held,
    List<CounterProduct>? products,
    List<QueuedSale>? sales,
    List<OnlineOrder>? onlineOrders,
    CounterRole? role,
  }) {
    return CounterState(
      ready: ready ?? this.ready,
      loadingCatalog: loadingCatalog ?? this.loadingCatalog,
      busy: busy ?? this.busy,
      error: error ?? this.error,
      notice: notice ?? this.notice,
      query: query ?? this.query,
      day: clearDay ? null : (day ?? this.day),
      lines: lines ?? this.lines,
      held: held ?? this.held,
      products: products ?? this.products,
      sales: sales ?? this.sales,
      onlineOrders: onlineOrders ?? this.onlineOrders,
      role: role ?? this.role,
    );
  }
}

class CounterNotifier extends StateNotifier<CounterState> {
  CounterNotifier(this._ref) : super(const CounterState()) {
    _boot();
  }

  final Ref _ref;
  String _sellerId = 'local';

  String get sellerId => _sellerId;

  Future<void> _boot() async {
    final user = _ref.read(authProvider).user;
    _sellerId = (user?.sellerId ?? user?.id ?? 'local').trim();
    if (_sellerId.isEmpty) _sellerId = 'local';
    final snap = await SaleOutbox.load(_sellerId);
    final day = snap.day != null && snap.day!.isOpen ? snap.day : null;
    final orders = snap.onlineSeeded ? snap.onlineOrders : OnlineOrder.demo();
    state = state.copyWith(
      ready: true,
      role: counterRoleOf(user),
      day: day,
      clearDay: day == null,
      lines: const [],
      held: snap.held,
      products: snap.catalog,
      sales: snap.sales,
      onlineOrders: orders,
    );
    if (!snap.onlineSeeded) await _persist(seedOnline: true);
    await refreshCatalog();
  }

  Future<void> refreshCatalog() async {
    state = state.copyWith(loadingCatalog: true, error: '');
    try {
      final items = await _ref.read(sellerApiProvider).listProducts(lite: true);
      final products = items.map(_fromItem).where((p) => p.id.isNotEmpty).toList();
      state = state.copyWith(loadingCatalog: false, products: products);
      await _persist();
    } catch (e) {
      state = state.copyWith(
        loadingCatalog: false,
        error: state.products.isEmpty
            ? ApiErrors.message(e, _ref.read(stringsProvider).valueOrNull)
            : '',
      );
    }
  }

  Future<void> openDay({
    required int cashIqd,
    required String person,
    String note = '',
  }) async {
    if (state.busy || state.day != null) return;
    state = state.copyWith(busy: true, error: '');
    final day = DaySession(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      openedAt: DateTime.now(),
      cashOpenIqd: cashIqd,
      personName: person.trim(),
      note: note.trim(),
    );
    state = state.copyWith(busy: false, day: day, lines: const []);
    await _persist();
  }

  void setQuery(String value) {
    state = state.copyWith(query: value);
  }

  String? addProduct(CounterProduct product, String lang) {
    final available = state.availableQty(product);
    final lines = [...state.lines];
    final index = lines.indexWhere((line) => line.productId == product.id);
    if (available <= 0 && index < 0) {
      lines.add(
        SaleLine(
          productId: product.id,
          name: product.nameFor(lang),
          unitIqd: product.priceIqd,
          qty: 1,
          stock: 0,
        ),
      );
      state = state.copyWith(lines: lines, notice: '');
      return 'out';
    }
    if (index >= 0) {
      if (lines[index].qty + 1 > available) return 'out';
      lines[index] = lines[index].copyWith(qty: lines[index].qty + 1, stock: available);
    } else {
      lines.add(
        SaleLine(
          productId: product.id,
          name: product.nameFor(lang),
          unitIqd: product.priceIqd,
          qty: 1,
          stock: available,
        ),
      );
    }
    state = state.copyWith(lines: lines, notice: '');
    return null;
  }

  Future<void> advanceOnline(String orderId) async {
    const next = {'new': 'packing', 'packing': 'ready'};
    final orders = [
      for (final order in state.onlineOrders)
        order.id == orderId && next.containsKey(order.status)
            ? order.copyWith(status: next[order.status])
            : order,
    ];
    state = state.copyWith(onlineOrders: orders);
    await _persist();
  }

  Future<void> handOver(String orderId) async {
    final orders = [
      for (final order in state.onlineOrders)
        if (order.id == orderId) order.copyWith(status: 'handed') else order,
    ];
    state = state.copyWith(onlineOrders: orders);
    await _persist();
  }

  Future<void> markOut(String orderId) async {
    final orders = [
      for (final order in state.onlineOrders)
        if (order.id == orderId && order.status == 'ready')
          order.copyWith(status: 'out')
        else
          order,
    ];
    state = state.copyWith(onlineOrders: orders);
    await _persist();
  }

  Future<void> reloadQueue() async {
    final sales = await SaleOutbox.getPendingSales(_sellerId);
    final snap = await SaleOutbox.load(_sellerId);
    state = state.copyWith(
      sales: sales,
      notice: sales.isEmpty ? '' : state.notice,
      products: snap.catalog.isEmpty ? state.products : snap.catalog,
    );
  }

  void setQty(String productId, int qty) {
    final lines = [...state.lines];
    final index = lines.indexWhere((line) => line.productId == productId);
    if (index < 0) return;
    if (qty <= 0) {
      lines.removeAt(index);
    } else if (qty <= lines[index].stock) {
      lines[index] = lines[index].copyWith(qty: qty);
    }
    state = state.copyWith(lines: lines);
  }

  Future<void> hold() async {
    if (state.lines.isEmpty) return;
    state = state.copyWith(held: [...state.lines], lines: const []);
    await _persist();
  }

  void resumeHeld() {
    if (state.held.isEmpty) return;
    state = state.copyWith(lines: [...state.held], held: const []);
  }

  void setLineNote(String productId, String note) {
    final lines = [...state.lines];
    final index = lines.indexWhere((line) => line.productId == productId);
    if (index < 0) return;
    lines[index] = lines[index].copyWith(note: note.trim());
    state = state.copyWith(lines: lines);
  }

  Future<void> finalizeSale({
    required String method,
    String customerName = '',
  }) async {
    final day = state.day;
    if (state.busy || day == null || state.payBlocked) return;
    final sale = QueuedSale(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      dayId: day.id,
      lines: state.lines,
      totalIqd: state.totalIqd,
      at: DateTime.now(),
      method: method,
      customerName: customerName,
    );
    state = state.copyWith(busy: true, lines: const [], notice: '');
    await SaleOutbox.addSaleToQueue(_sellerId, sale);
    final products = [...state.products];
    for (final line in sale.lines) {
      final index = products.indexWhere((p) => p.id == line.productId);
      if (index < 0) continue;
      final left = products[index].stock - line.qty;
      products[index] = CounterProduct(
        id: products[index].id,
        nameCkb: products[index].nameCkb,
        nameEn: products[index].nameEn,
        nameAr: products[index].nameAr,
        priceIqd: products[index].priceIqd,
        stock: left < 0 ? 0 : left,
      );
    }
    state = state.copyWith(
      busy: false,
      sales: [...state.sales, sale],
      products: products,
      notice: 'queued',
    );
    await _persist();
  }

  Future<String?> closeDay({required int countedIqd, required String reason}) async {
    final day = state.day;
    if (state.busy || day == null) return 'closed';
    final expected = state.expectedCashIqd(day);
    final words = reason
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .length;
    if (countedIqd != expected && words < 3) return 'reason';
    final closed = day.close(cashCloseIqd: countedIqd, reason: reason.trim());
    state = state.copyWith(busy: true);
    state = state.copyWith(busy: false, clearDay: true, lines: const []);
    await _persist(lastClosed: closed);
    return null;
  }

  Future<void> recordCount(CounterProduct product, int counted, String lang) async {
    if (state.busy || counted < 0) return;
    final movement = StockMovement(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      productId: product.id,
      name: product.nameFor(lang),
      previous: product.stock,
      counted: counted,
      at: DateTime.now(),
    );
    final products = [...state.products];
    final index = products.indexWhere((row) => row.id == product.id);
    if (index >= 0) {
      products[index] = CounterProduct(
        id: product.id,
        nameCkb: product.nameCkb,
        nameEn: product.nameEn,
        nameAr: product.nameAr,
        priceIqd: product.priceIqd,
        stock: counted,
      );
    }
    state = state.copyWith(products: products, notice: 'counted');
    await SaleOutbox.addStockMovement(_sellerId, movement);
    await _persist();
  }

  Future<void> _persist({DaySession? lastClosed, bool seedOnline = false}) async {
    final snap = await SaleOutbox.load(_sellerId);
    await SaleOutbox.save(
      _sellerId,
      CounterSnapshot(
        day: state.day,
        sales: state.sales.isEmpty ? snap.sales : state.sales,
        held: state.held,
        catalog: state.products,
        movements: snap.movements,
        onlineOrders: state.onlineOrders,
        onlineSeeded: seedOnline || snap.onlineSeeded,
        lastClosed: lastClosed ?? snap.lastClosed,
      ),
    );
  }

  CounterProduct _fromItem(ProductItem item) {
    final price = item.priceTiers.isNotEmpty
        ? item.priceTiers.first.price.round()
        : item.retailPriceUsd.round();
    return CounterProduct(
      id: item.id,
      nameCkb: item.nameCkb,
      nameEn: item.nameEn,
      nameAr: item.nameAr,
      priceIqd: price < 0 ? 0 : price,
      stock: item.totalStock < 0 ? 0 : item.totalStock,
    );
  }
}

final counterProvider =
    StateNotifierProvider<CounterNotifier, CounterState>((ref) {
  return CounterNotifier(ref);
});
