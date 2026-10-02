/**
 * Play Store + closed-testing + Google Group links for buyer / supplier / admin.
 * Website never serves APKs — only these destinations (+ app deeplinks).
 */
export type LaniPlayApp = 'buyer' | 'supplier' | 'admin';

export type PlayAppLinks = {
  id: LaniPlayApp;
  packageName: string;
  label: string;
  /** Public Play listing (may require closed-test opt-in until production). */
  storeUrl: string;
  /** Closed testing opt-in page on Play. */
  testingUrl: string;
  /** Google Group used as Play closed-test membership source. */
  groupEmail: string;
  /** Group home — "Ask to join" when membership is request-only. */
  groupUrl: string;
  /** Custom-scheme deeplink into the native app. */
  deepLink: string;
};

export const PLAY_APPS: Record<LaniPlayApp, PlayAppLinks> = {
  buyer: {
    id: 'buyer',
    packageName: 'com.lanicenter.app',
    label: 'Lani Center',
    storeUrl: 'https://play.google.com/store/apps/details?id=com.lanicenter.app',
    testingUrl: 'https://play.google.com/apps/testing/com.lanicenter.app',
    groupEmail: 'lanicenter-testers@googlegroups.com',
    groupUrl: 'https://groups.google.com/g/lanicenter-testers',
    deepLink: 'lanicenter://app',
  },
  supplier: {
    id: 'supplier',
    packageName: 'com.lanicenter.supplier',
    label: 'Lani Center Supplier',
    storeUrl: 'https://play.google.com/store/apps/details?id=com.lanicenter.supplier',
    testingUrl: 'https://play.google.com/apps/testing/com.lanicenter.supplier',
    groupEmail: 'lanicenter-supplier-testers@googlegroups.com',
    groupUrl: 'https://groups.google.com/g/lanicenter-supplier-testers',
    deepLink: 'lanicenter-supplier://app',
  },
  admin: {
    id: 'admin',
    packageName: 'com.lanicenter.admin',
    label: 'Lani Center Admin',
    storeUrl: 'https://play.google.com/store/apps/details?id=com.lanicenter.admin',
    testingUrl: 'https://play.google.com/apps/testing/com.lanicenter.admin',
    groupEmail: 'lanicenter-admin-testers@googlegroups.com',
    groupUrl: 'https://groups.google.com/g/lanicenter-admin-testers',
    deepLink: 'lanicenter-admin://app',
  },
};

export const PLAY_APP_LIST: PlayAppLinks[] = [
  PLAY_APPS.buyer,
  PLAY_APPS.supplier,
  PLAY_APPS.admin,
];

export function resolvePlayApp(raw: string | undefined | null): PlayAppLinks {
  const q = String(raw || '').toLowerCase().trim();
  if (q === 'supplier' || q === 'seller' || q === 'sellers') return PLAY_APPS.supplier;
  if (q === 'admin' || q === 'staff') return PLAY_APPS.admin;
  return PLAY_APPS.buyer;
}
