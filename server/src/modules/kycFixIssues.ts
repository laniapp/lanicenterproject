/** Structured KYC “send back to fix” issue codes (allowlist). */

export type KycFixScope = 'document' | 'profile';

export type KycFixIssue = {
  code: string;
  scope: KycFixScope;
  target: string;
  note?: string;
};

export const KYC_DOC_KINDS = [
  'NATIONAL_ID_FRONT',
  'NATIONAL_ID_BACK',
  'RESIDENCE_CARD_FRONT',
  'RESIDENCE_CARD_BACK',
  'SELFIE_WITH_ID',
  'COMPANY_INCORPORATION',
  'COMMERCIAL_LICENSE'
] as const;

export const KYC_PROFILE_FIELDS = [
  'legalFullName',
  'dateOfBirth',
  'nationalIdNumber',
  'phoneE164',
  'walletRail',
  'walletNumber',
  'governorate',
  'city',
  'district',
  'addressDetail',
  'tradeName',
  'storeAddress',
  'storeLocation'
] as const;

/** code → default scope + l10n key suffix (apps use kyc_issue_<code>). */
export const KYC_FIX_CODES: Record<
  string,
  { scope: KycFixScope; l10nKey: string; defaultTarget?: string }
> = {
  doc_blurry: { scope: 'document', l10nKey: 'kyc_issue_doc_blurry' },
  doc_wrong_side: { scope: 'document', l10nKey: 'kyc_issue_doc_wrong_side' },
  doc_expired: { scope: 'document', l10nKey: 'kyc_issue_doc_expired' },
  doc_mismatch_name: { scope: 'document', l10nKey: 'kyc_issue_doc_mismatch_name' },
  doc_not_readable: { scope: 'document', l10nKey: 'kyc_issue_doc_not_readable' },
  doc_selfie_mismatch: { scope: 'document', l10nKey: 'kyc_issue_doc_selfie_mismatch' },
  doc_wrong_type: { scope: 'document', l10nKey: 'kyc_issue_doc_wrong_type' },
  doc_unspecified: { scope: 'document', l10nKey: 'kyc_issue_doc_unspecified' },
  profile_legal_name: {
    scope: 'profile',
    l10nKey: 'kyc_issue_profile_legal_name',
    defaultTarget: 'legalFullName'
  },
  profile_dob: {
    scope: 'profile',
    l10nKey: 'kyc_issue_profile_dob',
    defaultTarget: 'dateOfBirth'
  },
  profile_national_id: {
    scope: 'profile',
    l10nKey: 'kyc_issue_profile_national_id',
    defaultTarget: 'nationalIdNumber'
  },
  profile_phone: {
    scope: 'profile',
    l10nKey: 'kyc_issue_profile_phone',
    defaultTarget: 'phoneE164'
  },
  profile_address: {
    scope: 'profile',
    l10nKey: 'kyc_issue_profile_address',
    defaultTarget: 'addressDetail'
  },
  profile_wallet: {
    scope: 'profile',
    l10nKey: 'kyc_issue_profile_wallet',
    defaultTarget: 'walletNumber'
  },
  profile_trade_name: {
    scope: 'profile',
    l10nKey: 'kyc_issue_profile_trade_name',
    defaultTarget: 'tradeName'
  },
  profile_store_location: {
    scope: 'profile',
    l10nKey: 'kyc_issue_profile_store_location',
    defaultTarget: 'storeLocation'
  }
};

const DOC_KIND_SET = new Set<string>(KYC_DOC_KINDS);
const PROFILE_FIELD_SET = new Set<string>(KYC_PROFILE_FIELDS);

export function defaultRejectLabel(code: string): string {
  const meta = KYC_FIX_CODES[code];
  return meta?.l10nKey || code;
}

/**
 * Normalize reject body issues + legacy faultyKinds into validated KycFixIssue[].
 * Returns null if invalid (caller should 400).
 */
export function parseKycFixIssues(body: any): { issues: KycFixIssue[]; error?: string } {
  const rawIssues = Array.isArray(body?.issues) ? body.issues : null;
  const faultyKinds: string[] = Array.isArray(body?.faultyKinds)
    ? body.faultyKinds.map((k: any) => String(k).toUpperCase())
    : [];

  const out: KycFixIssue[] = [];

  if (rawIssues && rawIssues.length) {
    for (const row of rawIssues) {
      const code = String(row?.code || '').trim().toLowerCase();
      const meta = KYC_FIX_CODES[code];
      if (!meta) {
        return { issues: [], error: `Unknown issue code: ${code}` };
      }
      const scope = (String(row?.scope || meta.scope).toLowerCase() === 'profile'
        ? 'profile'
        : 'document') as KycFixScope;
      if (scope !== meta.scope) {
        return { issues: [], error: `Scope mismatch for ${code}` };
      }
      let target = String(row?.target || meta.defaultTarget || '').trim();
      if (scope === 'document') {
        target = target.toUpperCase();
        if (!DOC_KIND_SET.has(target)) {
          return { issues: [], error: `Invalid document target: ${target}` };
        }
      } else {
        if (!target) target = meta.defaultTarget || '';
        if (!PROFILE_FIELD_SET.has(target)) {
          return { issues: [], error: `Invalid profile target: ${target}` };
        }
      }
      const noteRaw = row?.note != null ? String(row.note).trim() : '';
      const note = noteRaw ? noteRaw.slice(0, 200) : undefined;
      out.push({ code, scope, target, ...(note ? { note } : {}) });
    }
  } else if (faultyKinds.length) {
    for (const kind of faultyKinds) {
      if (!DOC_KIND_SET.has(kind)) {
        return { issues: [], error: `Invalid faultyKinds entry: ${kind}` };
      }
      out.push({ code: 'doc_unspecified', scope: 'document', target: kind });
    }
  }

  return { issues: out };
}

export function serializeFixIssues(raw: unknown): KycFixIssue[] {
  if (!Array.isArray(raw)) return [];
  const out: KycFixIssue[] = [];
  for (const row of raw) {
    if (!row || typeof row !== 'object') continue;
    const code = String((row as any).code || '').trim();
    const scope = String((row as any).scope || '').trim() as KycFixScope;
    const target = String((row as any).target || '').trim();
    if (!code || !target) continue;
    if (scope !== 'document' && scope !== 'profile') continue;
    const note = (row as any).note != null ? String((row as any).note).slice(0, 200) : undefined;
    out.push({ code, scope, target, ...(note ? { note } : {}) });
  }
  return out;
}
