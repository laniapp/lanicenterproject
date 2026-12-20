/** Collect unique non-empty ids used to find a wallet top-up from a provider callback. */
export function walletTopupLookupRefs(
  ...ids: Array<string | undefined | null>
): string[] {
  const out: string[] = [];
  for (const raw of ids) {
    const id = String(raw || '').trim();
    if (id && !out.includes(id)) out.push(id);
  }
  return out;
}
