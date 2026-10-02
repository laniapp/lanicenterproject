import { toIntegerIqd } from '../payments/iqd.js';

export type SettlementAmounts = {
  grossIqd: number;
  feePercent: number;
  feeIqd: number;
  netSellerIqd: number;
};

/** Round IQD fees; fee is retained by platform, net goes to seller. */
export function calculateSettlement(
  grossIqd: number,
  feePercentRaw: number | string | null | undefined
): SettlementAmounts {
  const gross = toIntegerIqd(grossIqd);
  let feePercent = Number(feePercentRaw);
  if (!Number.isFinite(feePercent) || feePercent < 0) feePercent = 0;
  if (feePercent > 100) feePercent = 100;
  const feeIqd = toIntegerIqd((gross * feePercent) / 100);
  const netSellerIqd = Math.max(0, gross - feeIqd);
  return { grossIqd: gross, feePercent, feeIqd, netSellerIqd };
}
