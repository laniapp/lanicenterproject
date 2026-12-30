/**
 * Decide what an expired online-checkout hold should do after the provider
 * has been asked. Stock is released only for an unpaid hold. A captured
 * payment is left for markOrderPaid. A provider failure that already closed
 * the row is not released a second time.
 */

export type HoldInquiry = { ok: boolean; reason?: string };

export type ExpiredHoldOrder = { id: string };

/** What to do after the provider has been asked and the hold window is closed. */
export function unpaidHoldAction(result: HoldInquiry): 'release' | 'keep' | 'already_closed' {
  if (result.ok) return 'keep';
  const reason = result.reason || '';
  if (reason === 'failed' || reason === 'expired') return 'already_closed';
  if (reason === 'still_pending' || reason === 'missing_refs') return 'release';
  return 'keep';
}

export async function releaseExpiredPaymentHolds(deps: {
  list: () => Promise<ExpiredHoldOrder[]>;
  inquire: (order: ExpiredHoldOrder) => Promise<HoldInquiry>;
  expire: (orderId: string) => Promise<void>;
}): Promise<number> {
  const orders = await deps.list();
  let released = 0;
  for (const order of orders) {
    let result: HoldInquiry;
    try {
      result = await deps.inquire(order);
    } catch {
      continue;
    }
    if (unpaidHoldAction(result) !== 'release') continue;
    await deps.expire(order.id);
    released += 1;
  }
  return released;
}
