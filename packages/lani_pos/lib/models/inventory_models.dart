/// Core inventory / stocktaking models for the advanced inventory system.
library;

enum LocationType { store, warehouse, shelf, quarantine }

enum StockMovementType {
  sale,
  returnIn,
  purchase,
  transferOut,
  transferIn,
  adjustment,
  countAdjustment,
  opening,
  reserve,
  unreserve,
  pack,
  unpack,
  supplierReturn,
  quarantineIn,
  quarantineOut,
}

enum StockDocStatus { draft, inProgress, review, awaitingSecond, posted, cancelled }

enum CountPeriodType { adhoc, monthly, yearly, rolling }

enum CountMatchStatus { perfect, shortage, surplus, unchecked }

enum ReservationStatus { active, released, consumed }

enum AdjustmentReason { damage, loss, found, correction }

String _enumName(Object e) => e.toString().split('.').last;

T _enumFrom<T extends Enum>(List<T> values, String? raw, T fallback) {
  if (raw == null || raw.isEmpty) return fallback;
  return values.firstWhere(
    (v) => _enumName(v).toLowerCase() == raw.toLowerCase(),
    orElse: () => fallback,
  );
}

class InventoryLocation {
  final String id;
  final String name;
  final String code;
  final LocationType type;
  final bool isSellable;
  final bool isActive;
  final bool isDefaultSale;
  final int sortOrder;

  InventoryLocation({
    required this.id,
    required this.name,
    required this.code,
    required this.type,
    this.isSellable = true,
    this.isActive = true,
    this.isDefaultSale = false,
    this.sortOrder = 0,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'code': code,
        'type': _enumName(type),
        'isSellable': isSellable ? 1 : 0,
        'isActive': isActive ? 1 : 0,
        'isDefaultSale': isDefaultSale ? 1 : 0,
        'sortOrder': sortOrder,
      };

  factory InventoryLocation.fromMap(Map<String, dynamic> map) => InventoryLocation(
        id: map['id'] as String,
        name: map['name'] as String? ?? '',
        code: map['code'] as String? ?? '',
        type: _enumFrom(LocationType.values, map['type'] as String?, LocationType.store),
        isSellable: (map['isSellable'] as int? ?? 1) == 1,
        isActive: (map['isActive'] as int? ?? 1) == 1,
        isDefaultSale: (map['isDefaultSale'] as int? ?? 0) == 1,
        sortOrder: (map['sortOrder'] as num?)?.toInt() ?? 0,
      );

  InventoryLocation copyWith({
    String? name,
    String? code,
    LocationType? type,
    bool? isSellable,
    bool? isActive,
    bool? isDefaultSale,
    int? sortOrder,
  }) =>
      InventoryLocation(
        id: id,
        name: name ?? this.name,
        code: code ?? this.code,
        type: type ?? this.type,
        isSellable: isSellable ?? this.isSellable,
        isActive: isActive ?? this.isActive,
        isDefaultSale: isDefaultSale ?? this.isDefaultSale,
        sortOrder: sortOrder ?? this.sortOrder,
      );
}

class StockBalance {
  final String productId;
  final String locationId;
  final int qty;
  final String updatedAt;

  StockBalance({
    required this.productId,
    required this.locationId,
    required this.qty,
    required this.updatedAt,
  });

  factory StockBalance.fromMap(Map<String, dynamic> map) => StockBalance(
        productId: map['productId'] as String,
        locationId: map['locationId'] as String,
        qty: (map['qty'] as num?)?.toInt() ?? 0,
        updatedAt: map['updatedAt'] as String? ?? '',
      );
}

class StockMovement {
  final String id;
  final String productId;
  final String locationId;
  final String? toLocationId;
  final String? lotId;
  final int qty;
  final StockMovementType type;
  final String? refType;
  final String? refId;
  final String? userId;
  final String? note;
  final String createdAt;
  final double unitCost;

  StockMovement({
    required this.id,
    required this.productId,
    required this.locationId,
    this.toLocationId,
    this.lotId,
    required this.qty,
    required this.type,
    this.refType,
    this.refId,
    this.userId,
    this.note,
    required this.createdAt,
    this.unitCost = 0,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'productId': productId,
        'locationId': locationId,
        'toLocationId': toLocationId,
        'lotId': lotId,
        'qty': qty,
        'type': _enumName(type),
        'refType': refType,
        'refId': refId,
        'userId': userId,
        'note': note,
        'createdAt': createdAt,
        'unitCost': unitCost,
      };

  factory StockMovement.fromMap(Map<String, dynamic> map) => StockMovement(
        id: map['id'] as String,
        productId: map['productId'] as String,
        locationId: map['locationId'] as String,
        toLocationId: map['toLocationId'] as String?,
        lotId: map['lotId'] as String?,
        qty: (map['qty'] as num?)?.toInt() ?? 0,
        type: _enumFrom(StockMovementType.values, map['type'] as String?, StockMovementType.adjustment),
        refType: map['refType'] as String?,
        refId: map['refId'] as String?,
        userId: map['userId'] as String?,
        note: map['note'] as String?,
        createdAt: map['createdAt'] as String? ?? '',
        unitCost: (map['unitCost'] as num?)?.toDouble() ?? 0,
      );
}

class StockLot {
  final String id;
  final String productId;
  final String locationId;
  final String lotCode;
  final String? expiryDate;
  final int qty;
  final double unitCost;
  final String createdAt;

  StockLot({
    required this.id,
    required this.productId,
    required this.locationId,
    required this.lotCode,
    this.expiryDate,
    required this.qty,
    this.unitCost = 0,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'productId': productId,
        'locationId': locationId,
        'lotCode': lotCode,
        'expiryDate': expiryDate,
        'qty': qty,
        'unitCost': unitCost,
        'createdAt': createdAt,
      };

  factory StockLot.fromMap(Map<String, dynamic> map) => StockLot(
        id: map['id'] as String,
        productId: map['productId'] as String,
        locationId: map['locationId'] as String,
        lotCode: map['lotCode'] as String? ?? '',
        expiryDate: map['expiryDate'] as String?,
        qty: (map['qty'] as num?)?.toInt() ?? 0,
        unitCost: (map['unitCost'] as num?)?.toDouble() ?? 0,
        createdAt: map['createdAt'] as String? ?? '',
      );
}

class StockReservation {
  final String id;
  final String productId;
  final int qty;
  final String? customerId;
  final String? note;
  final ReservationStatus status;
  final String? userId;
  final String createdAt;
  final String? expiresAt;

  StockReservation({
    required this.id,
    required this.productId,
    required this.qty,
    this.customerId,
    this.note,
    this.status = ReservationStatus.active,
    this.userId,
    required this.createdAt,
    this.expiresAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'productId': productId,
        'qty': qty,
        'customerId': customerId,
        'note': note,
        'status': _enumName(status),
        'userId': userId,
        'createdAt': createdAt,
        'expiresAt': expiresAt,
      };

  factory StockReservation.fromMap(Map<String, dynamic> map) => StockReservation(
        id: map['id'] as String,
        productId: map['productId'] as String,
        qty: (map['qty'] as num?)?.toInt() ?? 0,
        customerId: map['customerId'] as String?,
        note: map['note'] as String?,
        status: _enumFrom(ReservationStatus.values, map['status'] as String?, ReservationStatus.active),
        userId: map['userId'] as String?,
        createdAt: map['createdAt'] as String? ?? '',
        expiresAt: map['expiresAt'] as String?,
      );
}

class StockTransfer {
  final String id;
  final String fromLocationId;
  final String toLocationId;
  final StockDocStatus status;
  final String? userId;
  final String createdAt;
  final String? postedAt;
  final String? note;
  final List<StockTransferLine> lines;

  StockTransfer({
    required this.id,
    required this.fromLocationId,
    required this.toLocationId,
    this.status = StockDocStatus.draft,
    this.userId,
    required this.createdAt,
    this.postedAt,
    this.note,
    this.lines = const [],
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'fromLocationId': fromLocationId,
        'toLocationId': toLocationId,
        'status': _enumName(status),
        'userId': userId,
        'createdAt': createdAt,
        'postedAt': postedAt,
        'note': note,
      };

  factory StockTransfer.fromMap(Map<String, dynamic> map, [List<StockTransferLine> lines = const []]) =>
      StockTransfer(
        id: map['id'] as String,
        fromLocationId: map['fromLocationId'] as String,
        toLocationId: map['toLocationId'] as String,
        status: _enumFrom(StockDocStatus.values, map['status'] as String?, StockDocStatus.draft),
        userId: map['userId'] as String?,
        createdAt: map['createdAt'] as String? ?? '',
        postedAt: map['postedAt'] as String?,
        note: map['note'] as String?,
        lines: lines,
      );
}

class StockTransferLine {
  final int? id;
  final String transferId;
  final String productId;
  final int qty;

  StockTransferLine({
    this.id,
    required this.transferId,
    required this.productId,
    required this.qty,
  });

  Map<String, dynamic> toMap() => {
        'transferId': transferId,
        'productId': productId,
        'qty': qty,
      };

  factory StockTransferLine.fromMap(Map<String, dynamic> map) => StockTransferLine(
        id: map['id'] as int?,
        transferId: map['transferId'] as String,
        productId: map['productId'] as String,
        qty: (map['qty'] as num?)?.toInt() ?? 0,
      );
}

class StockAdjustment {
  final String id;
  final String locationId;
  final AdjustmentReason reason;
  final StockDocStatus status;
  final String? userId;
  final String? note;
  final String? photoPath;
  final String createdAt;
  final String? postedAt;
  final List<StockAdjustmentLine> lines;

  StockAdjustment({
    required this.id,
    required this.locationId,
    required this.reason,
    this.status = StockDocStatus.draft,
    this.userId,
    this.note,
    this.photoPath,
    required this.createdAt,
    this.postedAt,
    this.lines = const [],
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'locationId': locationId,
        'reason': _enumName(reason),
        'status': _enumName(status),
        'userId': userId,
        'note': note,
        'photoPath': photoPath,
        'createdAt': createdAt,
        'postedAt': postedAt,
      };

  factory StockAdjustment.fromMap(Map<String, dynamic> map, [List<StockAdjustmentLine> lines = const []]) =>
      StockAdjustment(
        id: map['id'] as String,
        locationId: map['locationId'] as String,
        reason: _enumFrom(AdjustmentReason.values, map['reason'] as String?, AdjustmentReason.correction),
        status: _enumFrom(StockDocStatus.values, map['status'] as String?, StockDocStatus.draft),
        userId: map['userId'] as String?,
        note: map['note'] as String?,
        photoPath: map['photoPath'] as String?,
        createdAt: map['createdAt'] as String? ?? '',
        postedAt: map['postedAt'] as String?,
        lines: lines,
      );
}

class StockAdjustmentLine {
  final int? id;
  final String adjustmentId;
  final String productId;
  final int qtyChange;

  StockAdjustmentLine({
    this.id,
    required this.adjustmentId,
    required this.productId,
    required this.qtyChange,
  });

  Map<String, dynamic> toMap() => {
        'adjustmentId': adjustmentId,
        'productId': productId,
        'qtyChange': qtyChange,
      };

  factory StockAdjustmentLine.fromMap(Map<String, dynamic> map) => StockAdjustmentLine(
        id: map['id'] as int?,
        adjustmentId: map['adjustmentId'] as String,
        productId: map['productId'] as String,
        qtyChange: (map['qtyChange'] as num?)?.toInt() ?? 0,
      );
}

class StockCount {
  final String id;
  final String name;
  final CountPeriodType periodType;
  final String? periodKey;
  final String scope;
  final String? categoryName;
  final String? locationId;
  final String? abcClass;
  final int? targetPercent;
  final bool blind;
  final bool freezeSales;
  final StockDocStatus status;
  final String? freezeSnapshotAt;
  final String? createdBy;
  final String? countedByUsers;
  final String? approvedBy;
  final String? secondApproverId;
  final String createdAt;
  final String? postedAt;
  final List<StockCountLine> lines;

  StockCount({
    required this.id,
    required this.name,
    this.periodType = CountPeriodType.adhoc,
    this.periodKey,
    this.scope = 'all',
    this.categoryName,
    this.locationId,
    this.abcClass,
    this.targetPercent,
    this.blind = false,
    this.freezeSales = false,
    this.status = StockDocStatus.draft,
    this.freezeSnapshotAt,
    this.createdBy,
    this.countedByUsers,
    this.approvedBy,
    this.secondApproverId,
    required this.createdAt,
    this.postedAt,
    this.lines = const [],
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'periodType': _enumName(periodType),
        'periodKey': periodKey,
        'scope': scope,
        'categoryName': categoryName,
        'locationId': locationId,
        'abcClass': abcClass,
        'targetPercent': targetPercent,
        'blind': blind ? 1 : 0,
        'freezeSales': freezeSales ? 1 : 0,
        'status': _enumName(status),
        'freezeSnapshotAt': freezeSnapshotAt,
        'createdBy': createdBy,
        'countedByUsers': countedByUsers,
        'approvedBy': approvedBy,
        'secondApproverId': secondApproverId,
        'createdAt': createdAt,
        'postedAt': postedAt,
      };

  factory StockCount.fromMap(Map<String, dynamic> map, [List<StockCountLine> lines = const []]) => StockCount(
        id: map['id'] as String,
        name: map['name'] as String? ?? '',
        periodType: _enumFrom(CountPeriodType.values, map['periodType'] as String?, CountPeriodType.adhoc),
        periodKey: map['periodKey'] as String?,
        scope: map['scope'] as String? ?? 'all',
        categoryName: map['categoryName'] as String?,
        locationId: map['locationId'] as String?,
        abcClass: map['abcClass'] as String?,
        targetPercent: (map['targetPercent'] as num?)?.toInt(),
        blind: (map['blind'] as int? ?? 0) == 1,
        freezeSales: (map['freezeSales'] as int? ?? 0) == 1,
        status: _enumFrom(StockDocStatus.values, map['status'] as String?, StockDocStatus.draft),
        freezeSnapshotAt: map['freezeSnapshotAt'] as String?,
        createdBy: map['createdBy'] as String?,
        countedByUsers: map['countedByUsers'] as String?,
        approvedBy: map['approvedBy'] as String?,
        secondApproverId: map['secondApproverId'] as String?,
        createdAt: map['createdAt'] as String? ?? '',
        postedAt: map['postedAt'] as String?,
        lines: lines,
      );
}

class StockCountLine {
  final int? id;
  final String countId;
  final String productId;
  final int systemQty;
  final int? countedQty;
  final int variance;
  final double varianceValue;
  final CountMatchStatus matchStatus;
  final String? note;
  final String? countedBy;
  final String? countedAt;

  StockCountLine({
    this.id,
    required this.countId,
    required this.productId,
    required this.systemQty,
    this.countedQty,
    this.variance = 0,
    this.varianceValue = 0,
    this.matchStatus = CountMatchStatus.unchecked,
    this.note,
    this.countedBy,
    this.countedAt,
  });

  Map<String, dynamic> toMap() => {
        'countId': countId,
        'productId': productId,
        'systemQty': systemQty,
        'countedQty': countedQty,
        'variance': variance,
        'varianceValue': varianceValue,
        'matchStatus': _enumName(matchStatus),
        'note': note,
        'countedBy': countedBy,
        'countedAt': countedAt,
      };

  factory StockCountLine.fromMap(Map<String, dynamic> map) => StockCountLine(
        id: map['id'] as int?,
        countId: map['countId'] as String,
        productId: map['productId'] as String,
        systemQty: (map['systemQty'] as num?)?.toInt() ?? 0,
        countedQty: (map['countedQty'] as num?)?.toInt(),
        variance: (map['variance'] as num?)?.toInt() ?? 0,
        varianceValue: (map['varianceValue'] as num?)?.toDouble() ?? 0,
        matchStatus: _enumFrom(CountMatchStatus.values, map['matchStatus'] as String?, CountMatchStatus.unchecked),
        note: map['note'] as String?,
        countedBy: map['countedBy'] as String?,
        countedAt: map['countedAt'] as String?,
      );

  StockCountLine copyWith({
    int? countedQty,
    int? variance,
    double? varianceValue,
    CountMatchStatus? matchStatus,
    String? note,
    String? countedBy,
    String? countedAt,
  }) =>
      StockCountLine(
        id: id,
        countId: countId,
        productId: productId,
        systemQty: systemQty,
        countedQty: countedQty ?? this.countedQty,
        variance: variance ?? this.variance,
        varianceValue: varianceValue ?? this.varianceValue,
        matchStatus: matchStatus ?? this.matchStatus,
        note: note ?? this.note,
        countedBy: countedBy ?? this.countedBy,
        countedAt: countedAt ?? this.countedAt,
      );
}

class SupplierReturn {
  final String id;
  final String supplierId;
  final String supplierName;
  final String locationId;
  final StockDocStatus status;
  final String? userId;
  final String? note;
  final String? purchaseInvoiceId;
  final String createdAt;
  final String? postedAt;
  final List<SupplierReturnLine> lines;

  SupplierReturn({
    required this.id,
    required this.supplierId,
    required this.supplierName,
    required this.locationId,
    this.status = StockDocStatus.draft,
    this.userId,
    this.note,
    this.purchaseInvoiceId,
    required this.createdAt,
    this.postedAt,
    this.lines = const [],
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'supplierId': supplierId,
        'supplierName': supplierName,
        'locationId': locationId,
        'status': _enumName(status),
        'userId': userId,
        'note': note,
        'purchaseInvoiceId': purchaseInvoiceId,
        'createdAt': createdAt,
        'postedAt': postedAt,
      };

  factory SupplierReturn.fromMap(Map<String, dynamic> map, [List<SupplierReturnLine> lines = const []]) =>
      SupplierReturn(
        id: map['id'] as String,
        supplierId: map['supplierId'] as String? ?? '',
        supplierName: map['supplierName'] as String? ?? '',
        locationId: map['locationId'] as String,
        status: _enumFrom(StockDocStatus.values, map['status'] as String?, StockDocStatus.draft),
        userId: map['userId'] as String?,
        note: map['note'] as String?,
        purchaseInvoiceId: map['purchaseInvoiceId'] as String?,
        createdAt: map['createdAt'] as String? ?? '',
        postedAt: map['postedAt'] as String?,
        lines: lines,
      );
}

class SupplierReturnLine {
  final int? id;
  final String returnId;
  final String productId;
  final int qty;
  final double unitCost;
  final String? lotId;

  SupplierReturnLine({
    this.id,
    required this.returnId,
    required this.productId,
    required this.qty,
    this.unitCost = 0,
    this.lotId,
  });

  Map<String, dynamic> toMap() => {
        'returnId': returnId,
        'productId': productId,
        'qty': qty,
        'unitCost': unitCost,
        'lotId': lotId,
      };

  factory SupplierReturnLine.fromMap(Map<String, dynamic> map) => SupplierReturnLine(
        id: map['id'] as int?,
        returnId: map['returnId'] as String,
        productId: map['productId'] as String,
        qty: (map['qty'] as num?)?.toInt() ?? 0,
        unitCost: (map['unitCost'] as num?)?.toDouble() ?? 0,
        lotId: map['lotId'] as String?,
      );
}
