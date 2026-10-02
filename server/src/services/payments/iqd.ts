// File: server/src/services/payments/iqd.ts
/** IQD is whole dinars only — never send fractional amounts to providers. */
export const toIntegerIqd = (value: unknown): number => {
  const n = Number(value);
  if (!Number.isFinite(n) || n < 0) return 0;
  return Math.round(n);
};

export const amountsMatchIqd = (a: unknown, b: unknown, tolerance = 0): boolean => {
  return Math.abs(toIntegerIqd(a) - toIntegerIqd(b)) <= tolerance;
};
