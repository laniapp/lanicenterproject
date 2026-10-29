/**
 * PUBLIC vs TEST data isolation — same apps, filter by login lane.
 * Guests default to PUBLIC. Products inherit lane via seller.dataLane.
 */
export type DataLane = 'PUBLIC' | 'TEST';

export const parseDataLane = (raw: unknown): DataLane =>
  String(raw || '').toUpperCase() === 'TEST' ? 'TEST' : 'PUBLIC';

/** Lane for the current request: buyer / platform / seller tenant / guest→PUBLIC. */
export const requestDataLane = (req: {
  buyer?: { dataLane?: string | null } | null;
  user?: { dataLane?: string | null; sellerId?: string | null } | null;
  PlatformOperator?: { dataLane?: string | null } | null;
  dataLane?: string | null;
}): DataLane => {
  if (req.dataLane) return parseDataLane(req.dataLane);
  if (req.buyer?.dataLane) return parseDataLane(req.buyer.dataLane);
  if (req.PlatformOperator?.dataLane) return parseDataLane(req.PlatformOperator.dataLane);
  if (req.user?.dataLane) return parseDataLane(req.user.dataLane);
  return 'PUBLIC';
};

/** Prisma where fragment for Seller / Buyer / PlatformOperator rows. */
export const actorLaneWhere = (lane: DataLane) => ({ dataLane: lane });

/**
 * Product list filter: only active sellers in this lane.
 * Orphan products (null sellerId) are never listed — they would leak across lanes.
 * Platform taxonomy categories stay shared (no seller).
 * Legal-hold archives and suspended/closed sellers never appear in buyer catalog.
 */
export const productLaneAnd = (lane: DataLane) => ({
  archivedAt: null,
  seller: {
    is: {
      dataLane: lane,
      isActive: true,
      archivedAt: null,
      suspendedAt: null,
      verificationStatus: 'APPROVED' as const
    }
  }
});

/** Buyer catalog where: available + lane + archive/KYC-safe seller. */
export const buyerProductWhere = (lane: DataLane, extra: Record<string, unknown> = {}) => ({
  isAvailable: true,
  archivedAt: null,
  ...extra,
  AND: [productLaneAnd(lane)]
});

/** Orders belong to a seller tenant — inherit that seller's lane. */
export const orderLaneWhere = (lane: DataLane, extra: Record<string, unknown> = {}) => ({
  ...extra,
  seller: { is: { dataLane: lane } },
});

/** Seller list / supplier cards. */
export const sellerLaneWhere = (lane: DataLane, extra: Record<string, unknown> = {}) => ({
  ...extra,
  dataLane: lane,
});

/** Buyer ops lists. */
export const buyerLaneWhere = (lane: DataLane, extra: Record<string, unknown> = {}) => ({
  ...extra,
  dataLane: lane,
});
