/**
 * Digital Asset Links statements for Android App Links + Credential Manager.
 * Google requires SHA-256 as colon-separated pairs (AA:BB:…). A bare hex
 * string makes every domain fail verification.
 *
 * Upload / sideload key is shared across buyer, supplier, and admin.
 * Play App Signing certs below are from Play Console for com.lanicenter.app;
 * override supplier/admin via ANDROID_SHA256_SUPPLIER / ANDROID_SHA256_ADMIN.
 */

const UPLOAD =
  'd2031dc084ef69a21aa2798ec625f0306d46d4f98774e9f7b1baed675cd8fd23';

/** Play App Signing certs observed for Lani Center buyer (classical / deployment / PQC). */
const PLAY_BUYER = [
  'be71f125d303d3d21d8be64bbf1c1ea712932d13096b9cf6e64d236dbfe07630',
  '6fafe801bc0fe80e66b67a977b8f32f347f9d22f3e52faec89bbb16354458eb1',
  'aef1d1340b8bc6833942ec2d0c990674bd1008973ceaa2cea7e6e96a61d4fc3a'
];

const uniq = (xs: string[]) => [
  ...new Set(xs.map((s) => s.replace(/:/g, '').toLowerCase()).filter(Boolean))
];

/** `AA:BB:…` form required by Digital Asset Links. Empty when the hex is not 32 bytes. */
export function colonSha256(raw: string): string {
  const hex = String(raw || '').replace(/:/g, '').trim().toLowerCase();
  if (!/^[0-9a-f]{64}$/.test(hex)) return '';
  return (hex.match(/.{2}/g) || []).join(':').toUpperCase();
}

const envFingerprints = (raw: string | undefined) =>
  uniq(
    String(raw || '')
      .split(/[,\s]+/)
      .map((s) => s.trim())
      .filter(Boolean)
  );

export type AndroidAppTarget = {
  packageName: string;
  sha256CertFingerprints: string[];
};

const statement = (
  target: AndroidAppTarget,
  relations: string[] = ['delegate_permission/common.handle_all_urls']
) => ({
  relation: relations,
  target: {
    namespace: 'android_app' as const,
    package_name: target.packageName,
    sha256_cert_fingerprints: uniq(target.sha256CertFingerprints)
      .map(colonSha256)
      .filter(Boolean)
  }
});

export const BUYER_PACKAGE = 'com.lanicenter.app';
export const SUPPLIER_PACKAGE = 'com.lanicenter.supplier';
export const ADMIN_PACKAGE = 'com.lanicenter.admin';

export function buyerFingerprints(): string[] {
  return uniq([UPLOAD, ...PLAY_BUYER, ...envFingerprints(process.env.ANDROID_SHA256_BUYER)]);
}

export function supplierFingerprints(): string[] {
  const play = envFingerprints(process.env.ANDROID_SHA256_SUPPLIER);
  // Play App Signing certs for com.lanicenter.supplier (from Play Console).
  const playDefault = [
    'f1ebebed2bd7ecfff68637bfa741201e65326f9f1522915cf89d29acb4619ebd',
    '57d6a7eda11da1e1c72051d732790f4c8aa71168bd9ace902116e7e206765560',
    'c13df027fc0ccfd2eec522aa6b4bf9be083c1b45504df250077218abe05ec8d8'
  ];
  return uniq([UPLOAD, ...(play.length ? play : playDefault)]);
}

export function adminFingerprints(): string[] {
  const play = envFingerprints(process.env.ANDROID_SHA256_ADMIN);
  // Play App Signing certs for com.lanicenter.admin (from Play Console).
  const playDefault = [
    '903f17e1b1933e06987f6d16a8b09d5ea884926c1dc41cde7147e000097d379f',
    '4b973a607bded2c04d342d148a4b4f7183321afa55ff1a63f783924051ae05ee',
    '2376979415e43e933bf542c2870f859713d2ed4b700cc44c29b8fb9140b050be'
  ];
  return uniq([UPLOAD, ...(play.length ? play : playDefault)]);
}

/** Host-specific DAL document (empty array → 404). */
export function assetLinksForHost(hostname: string): object[] {
  const host = String(hostname || '')
    .split(',')[0]
    .trim()
    .toLowerCase()
    .replace(/:\d+$/, '');

  const buyer = statement({
    packageName: BUYER_PACKAGE,
    sha256CertFingerprints: buyerFingerprints()
  });
  const supplier = statement(
    { packageName: SUPPLIER_PACKAGE, sha256CertFingerprints: supplierFingerprints() },
    ['delegate_permission/common.handle_all_urls', 'delegate_permission/common.get_login_creds']
  );
  const admin = statement({
    packageName: ADMIN_PACKAGE,
    sha256CertFingerprints: adminFingerprints()
  });

  if (host === 'lanicenter.com' || host === 'www.lanicenter.com' || host === 'app.lanicenter.com' || host === 'm.lanicenter.com') {
    return [buyer];
  }

  if (host === 'supplier.lanicenter.com' || host === 'sellers.lanicenter.com') {
    return [supplier];
  }

  if (host === 'admin.lanicenter.com' || host === 'staff.lanicenter.com') {
    return [admin];
  }

  // API RP: declare all three for App Links / Credential Manager probes.
  if (host === 'api.lanicenter.com') {
    return [
      statement(
        { packageName: BUYER_PACKAGE, sha256CertFingerprints: buyerFingerprints() },
        ['delegate_permission/common.handle_all_urls', 'delegate_permission/common.get_login_creds']
      ),
      supplier,
      admin
    ];
  }

  return [];
}

export const isDigitalAssetLinksPath = (path: string) =>
  path === '/.well-known/assetlinks.json' || path === '/.well-known/apple-app-site-association';
