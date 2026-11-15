/**
 * Operator dossier and outbound notes.
 * publicId is created by the database and cannot be edited here.
 * IMEI is not collected. Device ban uses the OS id each system gives the app.
 */
import type { Request, Response } from 'express';
import { prisma } from '../db.js';
import { isFcmConfigured, sendFcm } from './fcmSend.js';
import { notifySellerStaff } from './sellerPush.js';
import {
  readPublishedAppVersion,
  readPublishedSellerAppVersion
} from '../utils/publishedAppVersion.js';
import { requirePlatformPermission, writePlatformAudit } from '../modules/platformShared.js';
import { devicesForAccounts, setBanForAccounts } from './deviceBan.js';
import { listStaffStores } from './staffStores.js';

const BUYER_CHANNEL = 'lani_orders_v2';
const SELLER_CHANNEL = 'lani_seller_alarm_v2';

type Lang = 'en' | 'ckb' | 'ar' | 'bad';

function langOf(raw?: string | null): Lang {
  const v = String(raw || '').toLowerCase();
  if (v.startsWith('ar')) return 'ar';
  if (v.startsWith('bad') || v.includes('badini')) return 'bad';
  if (v.startsWith('ckb') || v.startsWith('ku')) return 'ckb';
  return 'en';
}

function decorate(title: string, emoji: string): string {
  const t = title.trim();
  if (!t) return emoji;
  if (/\p{Extended_Pictographic}/u.test(t)) return t;
  return `${emoji} ${t}`;
}

function deviceHint(ua: string | null | undefined): string | null {
  const raw = String(ua || '').trim();
  if (!raw) return null;
  const paren = raw.match(/\(([^)]+)\)/);
  return (paren ? paren[1] : raw).slice(0, 140);
}

async function rows<T = any>(sql: string, ...args: unknown[]): Promise<T[]> {
  return prisma.$queryRawUnsafe<T[]>(sql, ...args);
}

function phoneVariants(raw: string): { variants: string[]; last10: string } {
  const digits = raw.replace(/\D/g, '');
  const variants = new Set<string>();
  const trimmed = raw.trim();
  if (trimmed) variants.add(trimmed);
  if (digits) variants.add(digits);
  if (digits.startsWith('964') && digits.length > 3) {
    variants.add(`0${digits.slice(3)}`);
    variants.add(digits.slice(3));
  }
  if (digits.startsWith('0') && digits.length > 1) variants.add(`964${digits.slice(1)}`);
  return { variants: [...variants], last10: digits.length >= 10 ? digits.slice(-10) : '' };
}

function phoneMatch(column: string): string {
  return `(${column} = ANY($2::text[]) OR ($3 <> '' AND right(regexp_replace(coalesce(${column}, ''), '[^0-9]', '', 'g'), 10) = $3))`;
}

async function findBuyer(key: string) {
  const phone = phoneVariants(key);
  const list = await rows(
    `SELECT id, "publicId", name, phone, email, "phoneVerified", "phoneVerifiedAt", "googleSub", "avatarUrl",
            "isActive", "mfaEnabled", "deletionRequestedAt", "createdAt"
     FROM buyers
     WHERE NOT ("isActive" = false AND name = 'Deleted')
       AND (upper("publicId") = upper($1) OR id = $1 OR ${phoneMatch('phone')})
     LIMIT 1`,
    key,
    phone.variants,
    phone.last10
  );
  return list[0] || null;
}

async function findStaff(key: string) {
  const phone = phoneVariants(key);
  const list = await rows(
    `SELECT id, "publicId", name, username, email, "phoneNumber", "avatarUrl", "isActive", status, role,
            "mfaEnabled", "phoneVerified", "lockoutUntil", "sellerId", "createdAt"
     FROM seller_staff
     WHERE upper("publicId") = upper($1) OR id = $1 OR username = $1 OR ${phoneMatch('"phoneNumber"')}
     LIMIT 1`,
    key,
    phone.variants,
    phone.last10
  );
  return list[0] || null;
}

async function findSeller(key: string) {
  const phone = phoneVariants(key);
  const list = await rows(
    `SELECT id, "publicId", name, phone, "businessType", "isActive", "verificationStatus", "platformFeePercent",
            "verifiedAt", "suspendedAt", "suspendedReason", "rejectionReason", "archivedAt", "createdAt"
     FROM sellers
     WHERE upper("publicId") = upper($1) OR id = $1 OR ${phoneMatch('phone')}
     LIMIT 1`,
    key,
    phone.variants,
    phone.last10
  );
  return list[0] || null;
}

export async function buyerIdsForQuery(q: string): Promise<string[]> {
  const phone = phoneVariants(q);
  const list = await rows<{ id: string }>(
    `SELECT id FROM buyers
     WHERE NOT ("isActive" = false AND name = 'Deleted')
       AND (upper("publicId") = upper($1) OR id = $1 OR ${phoneMatch('phone')})
     LIMIT 40`,
    q.trim(),
    phone.variants,
    phone.last10
  );
  return list.map((row) => row.id);
}

export async function sellerIdsForQuery(q: string): Promise<string[]> {
  const phone = phoneVariants(q);
  const list = await rows<{ id: string }>(
    `SELECT id FROM sellers
     WHERE upper("publicId") = upper($1) OR id = $1 OR ${phoneMatch('phone')}
     UNION
     SELECT "sellerId" FROM seller_staff
     WHERE "sellerId" IS NOT NULL AND (
       upper("publicId") = upper($1) OR id = $1 OR username = $1 OR ${phoneMatch('"phoneNumber"')}
     )
     LIMIT 40`,
    q.trim(),
    phone.variants,
    phone.last10
  );
  return list.map((row) => row.id);
}

export async function publicIdsFor(table: 'buyers' | 'sellers', ids: string[]): Promise<Map<string, string>> {
  if (!ids.length) return new Map();
  const sql =
    table === 'buyers'
      ? `SELECT id, "publicId" FROM buyers WHERE id = ANY($1::text[])`
      : `SELECT id, "publicId" FROM sellers WHERE id = ANY($1::text[])`;
  const list = await rows<{ id: string; publicId: string | null }>(sql, ids);
  return new Map(list.map((row) => [row.id, row.publicId || '']));
}

async function buyerOrders(buyerId: string) {
  return rows(
    `SELECT id, status, "paymentStatus", "paymentMethod", phone, "codAmountIqd" AS "totalIqd", "customerName",
            governorate, district, landmark, latitude, longitude, "createdAt",
            ("paymentMeta"->>'notReceivedAt') AS "notReceivedAt", "sellerId"
     FROM orders
     WHERE "buyerId" = $1
     ORDER BY "createdAt" DESC
     LIMIT 20`,
    buyerId
  );
}

async function buyerWalletIqd(buyerId: string): Promise<number> {
  const list = await rows<{ bal: string | number | null }>(
    `SELECT COALESCE(SUM(CASE WHEN direction = 'credit' THEN "amountIqd" ELSE -"amountIqd" END), 0) AS bal
     FROM buyer_wallet_ledger_entries
     WHERE "buyerId" = $1`,
    buyerId
  );
  return Number(list[0]?.bal || 0);
}

async function walletIqd(sellerId: string): Promise<number> {
  const list = await rows<{ bal: string | number | null }>(
    `SELECT COALESCE(SUM(CASE WHEN direction = 'credit' THEN "amountIqd" ELSE -"amountIqd" END), 0) AS bal
     FROM wallet_ledger_entries
     WHERE "sellerId" = $1`,
    sellerId
  );
  return Number(list[0]?.bal || 0);
}

function openOrders(orders: any[]) {
  return orders.filter((o) => {
    const status = String(o.status || '');
    const paid = String(o.paymentStatus || '') === 'PAID';
    const closed = ['DELIVERED', 'RETURNED', 'CANCELLED', 'FAILED'].includes(status);
    return !closed && (paid || status === 'DISPATCHED' || status === 'SHIPPED' || status === 'PROCESSING');
  });
}

async function buyerDossier(buyer: any) {
  const [addresses, devices, loyalty, orders, productReviews, storeReviews, membership, wallet] = await Promise.all([
    rows(
      `SELECT "fullName", phone, governorate, district, landmark, latitude, longitude, "isDefault"
       FROM buyer_addresses WHERE "buyerId" = $1 ORDER BY "isDefault" DESC, "updatedAt" DESC LIMIT 8`,
      buyer.id
    ),
    rows(
      `SELECT platform, lang, "updatedAt" FROM buyer_device_tokens WHERE "buyerId" = $1 ORDER BY "updatedAt" DESC LIMIT 8`,
      buyer.id
    ),
    rows(`SELECT points, tier FROM loyalty_accounts WHERE "buyerId" = $1 LIMIT 1`, buyer.id),
    buyerOrders(buyer.id),
    rows(
      `SELECT rating, comment, "createdAt" FROM product_reviews WHERE "buyerId" = $1 ORDER BY "createdAt" DESC LIMIT 8`,
      buyer.id
    ),
    rows(
      `SELECT rating, comment, "createdAt" FROM seller_reviews WHERE "buyerId" = $1 ORDER BY "createdAt" DESC LIMIT 8`,
      buyer.id
    ),
    rows(
      `SELECT plan, "endsAt", "isActive", "amountIqd" FROM buyer_memberships
       WHERE "buyerId" = $1 ORDER BY "endsAt" DESC LIMIT 1`,
      buyer.id
    ),
    buyerWalletIqd(buyer.id)
  ]);
  const current = devices[0] || null;
  const plan = membership[0] || null;
  return {
    kind: 'buyer',
    imei: null,
    person: {
      publicId: buyer.publicId,
      id: buyer.id,
      name: buyer.name,
      phone: buyer.phone,
      email: buyer.email,
      phoneVerified: buyer.phoneVerified,
      phoneVerifiedAt: buyer.phoneVerifiedAt,
      googleLinked: Boolean(buyer.googleSub),
      googleSub: buyer.googleSub,
      avatarUrl: buyer.avatarUrl,
      isActive: buyer.isActive,
      mfaEnabled: buyer.mfaEnabled,
      deletionRequestedAt: buyer.deletionRequestedAt,
      createdAt: buyer.createdAt
    },
    membership: plan,
    loyalty: loyalty[0] || null,
    walletIqd: wallet,
    addresses,
    devices,
    currentDevice: current,
    orders,
    notReceived: openOrders(orders),
    reviews: { products: productReviews, stores: storeReviews },
    flags: storeReviews.filter((r: any) => Number(r.rating) <= 2),
    hardware: await devicesForAccounts([buyer.id], [], buyer.id)
  };
}

async function staffSessions(staffId: string) {
  const [sessions, trusted] = await Promise.all([
    rows(
      `SELECT "ipAddress", "userAgent", "deviceLabel", "lastSeenAt", "createdAt"
       FROM seller_security_sessions
       WHERE "sellerStaffId" = $1
       ORDER BY "lastSeenAt" DESC
       LIMIT 8`,
      staffId
    ),
    rows(
      `SELECT label, "ipAddress", "userAgent", "lastSeenAt"
       FROM seller_trusted_devices
       WHERE "sellerStaffId" = $1 AND "revokedAt" IS NULL
       ORDER BY "lastSeenAt" DESC
       LIMIT 8`,
      staffId
    )
  ]);
  return { sessions, trusted };
}

async function sellerSlice(sellerId: string) {
  const seller = await findSeller(sellerId);
  if (!seller) return null;
  const [wallet, reviews, orders] = await Promise.all([
    walletIqd(sellerId),
    rows(
      `SELECT rating, comment, "createdAt" FROM seller_reviews WHERE "sellerId" = $1 ORDER BY "createdAt" DESC LIMIT 8`,
      sellerId
    ),
    rows(
      `SELECT id, status, "paymentStatus", "paymentMethod", phone, "codAmountIqd" AS "totalIqd", "customerName",
              governorate, district, landmark, latitude, longitude, "createdAt",
              ("paymentMeta"->>'notReceivedAt') AS "notReceivedAt"
       FROM orders WHERE "sellerId" = $1 ORDER BY "createdAt" DESC LIMIT 12`,
      sellerId
    )
  ]);
  return {
    publicId: seller.publicId,
    id: seller.id,
    name: seller.name,
    phone: seller.phone,
    isActive: seller.isActive,
    verificationStatus: seller.verificationStatus,
    suspendedAt: seller.suspendedAt,
    suspendedReason: seller.suspendedReason,
    rejectionReason: seller.rejectionReason,
    businessType: seller.businessType,
    platformFeePercent: seller.platformFeePercent,
    verifiedAt: seller.verifiedAt,
    archivedAt: seller.archivedAt,
    walletIqd: wallet,
    reviews,
    flags: reviews.filter((r: any) => Number(r.rating) <= 2),
    orders,
    notReceived: openOrders(orders)
  };
}

async function sellerIdentity(sellerId: string) {
  const [kyc, legal, forensic, sessions, tokens] = await Promise.all([
    rows(
      `SELECT "accountType", "legalFullName", "dateOfBirth", "phoneE164", "phoneVerifiedAt",
              "walletRail", "walletNumber", "nationalIdNumber", governorate, city, district,
              "addressDetail", "tradeName", "storeAddress", "storeLat", "storeLng", "submittedAt"
       FROM seller_kyc_profiles WHERE "sellerId" = $1 LIMIT 1`,
      sellerId
    ),
    rows(
      `SELECT "deviceModel" AS model, "osVersion" AS os, "deviceId", "ipAddress" AS ip, "userAgent", "acceptedAt" AS "updatedAt"
       FROM seller_legal_acceptances WHERE "sellerId" = $1 ORDER BY "acceptedAt" DESC LIMIT 5`,
      sellerId
    ),
    rows(
      `SELECT action, "deviceModel" AS model, "osVersion" AS os, "deviceId", "ipAddress" AS ip, "userAgent", "createdAt" AS "updatedAt"
       FROM seller_forensic_events WHERE "sellerId" = $1 ORDER BY "createdAt" DESC LIMIT 8`,
      sellerId
    ),
    rows(
      `SELECT s."ipAddress" AS ip, s."userAgent", s."deviceLabel" AS label, s."lastSeenAt" AS "updatedAt"
       FROM seller_security_sessions s
       JOIN seller_staff st ON st.id = s."sellerStaffId"
       WHERE st."sellerId" = $1
       ORDER BY s."lastSeenAt" DESC
       LIMIT 8`,
      sellerId
    ),
    rows(
      `SELECT t.platform, t.lang, t."updatedAt"
       FROM seller_device_tokens t
       JOIN seller_staff st ON st.id = t."sellerStaffId"
       WHERE st."sellerId" = $1
       ORDER BY t."updatedAt" DESC
       LIMIT 8`,
      sellerId
    )
  ]);
  const devices = [
    ...sessions.map((s: any) => ({
      platform: 'session',
      model: deviceHint(s.userAgent),
      os: null,
      deviceId: null,
      ip: s.ip,
      label: s.label,
      updatedAt: s.updatedAt
    })),
    ...legal.map((row: any) => ({
      platform: 'signup',
      model: row.model,
      os: row.os,
      deviceId: row.deviceId,
      ip: row.ip,
      label: deviceHint(row.userAgent),
      updatedAt: row.updatedAt
    })),
    ...forensic.map((row: any) => ({
      platform: row.action,
      model: row.model,
      os: row.os,
      deviceId: row.deviceId,
      ip: row.ip,
      label: deviceHint(row.userAgent),
      updatedAt: row.updatedAt
    })),
    ...tokens
  ];
  return { kyc: kyc[0] || null, devices, currentDevice: devices[0] || null };
}

export async function lookupDossier(key: string) {
  const needle = key.trim();
  if (needle.length < 4) return null;

  const buyer = await findBuyer(needle);
  if (buyer) return buyerDossier(buyer);

  const staff = await findStaff(needle);
  if (staff) {
    const [devices, seen, store, identity, stores] = await Promise.all([
      rows(
        `SELECT platform, lang, "updatedAt" FROM seller_device_tokens WHERE "sellerStaffId" = $1 ORDER BY "updatedAt" DESC LIMIT 8`,
        staff.id
      ),
      staffSessions(staff.id),
      staff.sellerId ? sellerSlice(staff.sellerId) : Promise.resolve(null),
      staff.sellerId ? sellerIdentity(staff.sellerId) : Promise.resolve(null),
      listStaffStores(staff.id, staff.sellerId)
    ]);
    const latestSession = seen.sessions[0] || null;
    return {
      kind: 'seller_staff',
      imei: null,
      person: {
        publicId: staff.publicId,
        id: staff.id,
        name: staff.name,
        username: staff.username,
        phone: staff.phoneNumber,
        email: staff.email,
        googleLinked: false,
        googleSub: null,
        avatarUrl: staff.avatarUrl,
        isActive: staff.isActive,
        status: staff.status,
        role: staff.role,
        phoneVerified: staff.phoneVerified,
        mfaEnabled: staff.mfaEnabled,
        lockoutUntil: staff.lockoutUntil,
        createdAt: staff.createdAt
      },
      kyc: identity?.kyc || null,
      devices: [...(identity?.devices || []), ...devices],
      currentDevice: identity?.currentDevice
        || (devices[0]
          ? { ...devices[0], model: deviceHint(latestSession?.userAgent), ip: latestSession?.ipAddress || null }
          : latestSession
            ? { platform: 'session', model: deviceHint(latestSession.userAgent), label: latestSession.deviceLabel, ip: latestSession.ipAddress, updatedAt: latestSession.lastSeenAt }
            : null),
      sessions: seen.sessions.map((s: any) => ({
        ip: s.ipAddress,
        model: deviceHint(s.userAgent),
        label: s.deviceLabel,
        lastSeenAt: s.lastSeenAt
      })),
      trustedDevices: seen.trusted.map((d: any) => ({
        label: d.label,
        ip: d.ipAddress,
        model: deviceHint(d.userAgent),
        lastSeenAt: d.lastSeenAt
      })),
      store,
      walletIqd: store?.walletIqd ?? null,
      orders: store?.orders || [],
      notReceived: store?.notReceived || [],
      reviews: store?.reviews || [],
      flags: store?.flags || [],
      stores,
      hardware: await devicesForAccounts([], [staff.id], staff.id)
    };
  }

  const seller = await findSeller(needle);
  if (!seller) return null;
  const [store, people, identity] = await Promise.all([
    sellerSlice(seller.id),
    rows(
      `SELECT id, "publicId", name, username, email, "phoneNumber", role, status, "mfaEnabled", "phoneVerified"
       FROM seller_staff WHERE "sellerId" = $1 ORDER BY "createdAt" ASC LIMIT 20`,
      seller.id
    ),
    sellerIdentity(seller.id)
  ]);
  return {
    kind: 'seller',
    imei: null,
    person: {
      publicId: seller.publicId,
      id: seller.id,
      name: seller.name,
      phone: seller.phone,
      email: people[0]?.email || null,
      googleLinked: false,
      avatarUrl: null,
      isActive: seller.isActive,
      businessType: seller.businessType,
      verificationStatus: seller.verificationStatus,
      suspendedReason: seller.suspendedReason,
      rejectionReason: seller.rejectionReason,
      createdAt: seller.createdAt
    },
    kyc: identity.kyc,
    devices: identity.devices,
    currentDevice: identity.currentDevice,
    staff: people,
    store,
    walletIqd: store?.walletIqd ?? null,
    orders: store?.orders || [],
    notReceived: store?.notReceived || [],
    reviews: store?.reviews || [],
    flags: [
      ...(store?.flags || []),
      ...(seller.suspendedReason ? [{ rating: 0, comment: seller.suspendedReason, createdAt: seller.suspendedAt }] : []),
      ...(seller.rejectionReason ? [{ rating: 0, comment: seller.rejectionReason, createdAt: null }] : [])
    ],
    hardware: await devicesForAccounts(
      [],
      people.map((row: { id?: string }) => String(row.id || '')).filter((id: string) => id.length > 0),
      seller.id
    )
  };
}

const VERSION_COPY: Record<Lang, { title: string; body: string }> = {
  en: { title: 'New version', body: 'Version {version} is ready. Update the app.' },
  ckb: { title: 'وەشانی نوێ', body: 'وەشانی {version} ئامادەیە. ئەپەکە نوێ بکەرەوە.' },
  ar: { title: 'إصدار جديد', body: 'الإصدار {version} جاهز. حدّث التطبيق.' },
  bad: { title: 'وەشانەکا نوێ', body: 'وەشانا {version} ئامادەیە. ئەپێ نوێ بکە.' }
};

const MISSING_COPY: Record<Lang, { title: string; body: string }> = {
  en: { title: 'Order not received', body: 'We opened a case because this order was not received.' },
  ckb: { title: 'کاڵاکە نەگەیشت', body: 'دۆسیەیەکمان کردەوە چونکە ئەم داواکارییە نەگەیشت.' },
  ar: { title: 'لم يصل الطلب', body: 'فتحنا ملفاً لأن هذا الطلب لم يصل.' },
  bad: { title: 'کاڵا نەگەھشت', body: 'دۆسیەیەک ڤەکر چونکە ئەڤ داواکارییە نەگەھشت.' }
};

async function pushRows(
  list: { token: string; lang?: string | null }[],
  channelId: string,
  titleFor: (lang: Lang) => string,
  bodyFor: (lang: Lang) => string,
  data: Record<string, string>
) {
  let sent = 0;
  for (const row of list) {
    const token = String(row.token || '');
    if (!token || token.startsWith('ntfy:') || token.startsWith('lani-')) continue;
    const lang = langOf(row.lang);
    const result = await sendFcm({
      token,
      title: titleFor(lang),
      body: bodyFor(lang),
      data,
      channelId,
      sound: 'default'
    });
    if (result === 'ok') sent += 1;
  }
  return sent;
}

async function audienceTokens(audience: string, id: string | null) {
  if (audience === 'buyer' && id) {
    const buyer = await findBuyer(id);
    if (!buyer) return { error: 'buyer not found' as const, tokens: [], channel: BUYER_CHANNEL };
    const tokens = await rows(
      `SELECT token, lang FROM buyer_device_tokens WHERE "buyerId" = $1 ORDER BY "updatedAt" DESC LIMIT 6`,
      buyer.id
    );
    return { tokens, channel: BUYER_CHANNEL, targetId: buyer.publicId as string };
  }
  if (audience === 'seller' && id) {
    const staff = await findStaff(id);
    const seller = staff ? null : await findSeller(id);
    if (staff) {
      const tokens = await rows(
        `SELECT token, lang FROM seller_device_tokens WHERE "sellerStaffId" = $1 ORDER BY "updatedAt" DESC LIMIT 6`,
        staff.id
      );
      return { tokens, channel: SELLER_CHANNEL, targetId: staff.publicId as string };
    }
    if (seller) {
      const tokens = await rows(
        `SELECT t.token, t.lang
         FROM seller_device_tokens t
         JOIN seller_staff s ON s.id = t."sellerStaffId"
         WHERE s."sellerId" = $1
         ORDER BY t."updatedAt" DESC
         LIMIT 12`,
        seller.id
      );
      return { tokens, channel: SELLER_CHANNEL, targetId: seller.publicId as string };
    }
    return { error: 'seller not found' as const, tokens: [], channel: SELLER_CHANNEL };
  }
  if (audience === 'all-buyers') {
    const tokens = await rows(
      `SELECT DISTINCT ON ("buyerId") token, lang
       FROM buyer_device_tokens
       WHERE platform <> 'ntfy'
         AND token NOT LIKE 'lani-%'
         AND "updatedAt" > NOW() - INTERVAL '45 days'
       ORDER BY "buyerId", "updatedAt" DESC
       LIMIT 300`
    );
    return { tokens, channel: BUYER_CHANNEL, targetId: 'all-buyers' };
  }
  if (audience === 'all-sellers') {
    const tokens = await rows(
      `SELECT DISTINCT ON ("sellerStaffId") token, lang
       FROM seller_device_tokens
       WHERE platform <> 'ntfy'
         AND token NOT LIKE 'lani-%'
         AND "updatedAt" > NOW() - INTERVAL '45 days'
       ORDER BY "sellerStaffId", "updatedAt" DESC
       LIMIT 300`
    );
    return { tokens, channel: SELLER_CHANNEL, targetId: 'all-sellers' };
  }
  return { error: 'audience' as const, tokens: [], channel: BUYER_CHANNEL };
}

export async function sendPeopleNote(opts: {
  audience: string;
  id?: string | null;
  title?: string;
  body?: string;
  kind?: string;
}) {
  if (!isFcmConfigured()) return { error: 'push is not configured', sent: 0 };
  const audience = String(opts.audience || '').trim();
  const found = await audienceTokens(audience, opts.id ? String(opts.id).trim() : null);
  if (found.error) return { error: found.error, sent: 0 };
  const kind = opts.kind === 'version' ? 'version' : 'custom';
  const version =
    audience.includes('seller')
      ? readPublishedSellerAppVersion()?.version || ''
      : readPublishedAppVersion()?.version || '';
  const sent = await pushRows(
    found.tokens,
    found.channel,
    (lang) => {
      if (kind === 'version') return decorate(VERSION_COPY[lang].title, '🆕');
      return decorate(String(opts.title || '').slice(0, 80), '📣');
    },
    (lang) => {
      if (kind === 'version') {
        const v = version || '—';
        return VERSION_COPY[lang].body.replace('{version}', v);
      }
      return String(opts.body || '').trim().slice(0, 240);
    },
    { type: kind, audience, route: kind === 'version' ? '/settings' : '/' }
  );
  return { sent, targeted: found.tokens.length, targetId: found.targetId || null, version: version || null };
}

export async function markOrderNotReceived(orderId: string) {
  const list = await rows(
    `SELECT id, "buyerId", "sellerId" FROM orders WHERE id = $1 LIMIT 1`,
    orderId
  );
  const order = list[0];
  if (!order) return null;
  await prisma.$executeRawUnsafe(
    `UPDATE orders
     SET "paymentMeta" = COALESCE("paymentMeta"::jsonb, '{}'::jsonb) || jsonb_build_object('notReceivedAt', to_jsonb(NOW()::text)),
         "updatedAt" = NOW()
     WHERE id = $1`,
    orderId
  );
  if (order.sellerId) {
    await notifySellerStaff({
      sellerId: String(order.sellerId),
      type: 'not_received',
      payload: { orderId }
    });
  }
  if (order.buyerId) {
    const tokens = await rows(
      `SELECT token, lang FROM buyer_device_tokens WHERE "buyerId" = $1 ORDER BY "updatedAt" DESC LIMIT 4`,
      order.buyerId
    );
    await pushRows(
      tokens,
      BUYER_CHANNEL,
      (lang) => decorate(MISSING_COPY[lang].title, '📦'),
      (lang) => MISSING_COPY[lang].body,
      { type: 'not_received', orderId, route: '/orders' }
    );
  }
  return { orderId, buyerId: order.buyerId, sellerId: order.sellerId };
}

export async function lookupPerson(req: Request, res: Response) {
  try {
    if (!requirePlatformPermission(req, res, 'buyers.read')) return;
    const id = String(req.query.id || '').trim();
    const dossier = await lookupDossier(id);
    if (!dossier) return res.status(404).json({ error: 'No account for that id' });
    res.json({ status: 'ok', dossier });
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'lookup failed' });
  }
}

export async function banPersonDevices(req: Request, res: Response) {
  try {
    if (!requirePlatformPermission(req, res, 'buyers.write')) return;
    const id = String(req.body?.id || '').trim();
    if (id.length < 4 || id.length > 80) return res.status(400).json({ error: 'id required' });
    if (typeof req.body?.active !== 'boolean') {
      return res.status(400).json({ error: 'active required', errorKey: 'err_validation' });
    }
    const dossier = await lookupDossier(id);
    if (!dossier) return res.status(404).json({ error: 'No account for that id' });
    const person = dossier.person as { id?: string };
    const sourceId = String(person?.id || '').trim();
    if (!sourceId) return res.status(404).json({ error: 'No account for that id' });
    const buyerIds = dossier.kind === 'buyer' ? [sourceId] : [];
    const staffRows =
      dossier.kind === 'seller' && 'staff' in dossier && Array.isArray(dossier.staff) ? dossier.staff : [];
    const staffIds =
      dossier.kind === 'seller_staff'
        ? [sourceId]
        : staffRows
            .map((row: { id?: string }) => String(row.id || ''))
            .filter((rowId: string) => rowId.length > 0);
    const reason = String(req.body?.reason || '').trim().slice(0, 240) || null;
    const count = await setBanForAccounts({
      buyerIds,
      staffIds,
      active: req.body.active,
      reason,
      sourceKind: String(dossier.kind || ''),
      sourceId
    });
    if (req.body.active === true && count === 0) {
      return res.status(409).json({
        error: 'This account has not opened the app yet.',
        errorKey: 'err_no_device'
      });
    }
    await writePlatformAudit(req, req.body.active ? 'device_ban' : 'device_unban', String(dossier.kind), sourceId, {
      devices: count
    });
    res.json({ status: 'ok', active: req.body.active, devices: count });
  } catch (err: unknown) {
    const message = err instanceof Error ? err.message : 'device ban failed';
    res.status(500).json({ error: message });
  }
}

export async function sendPersonNote(req: Request, res: Response) {
  try {
    if (!requirePlatformPermission(req, res, 'buyers.write')) return;
    const audience = String(req.body?.audience || '').trim();
    const id = req.body?.id != null ? String(req.body.id) : null;
    const kind = String(req.body?.kind || 'custom');
    const title = String(req.body?.title || '');
    const body = String(req.body?.body || '');
    if (!['buyer', 'seller', 'all-buyers', 'all-sellers'].includes(audience)) {
      return res.status(400).json({ error: 'audience' });
    }
    if ((audience === 'buyer' || audience === 'seller') && !id) {
      return res.status(400).json({ error: 'id required' });
    }
    if (kind !== 'version' && title.trim().length < 2) {
      return res.status(400).json({ error: 'title required' });
    }
    const result = await sendPeopleNote({ audience, id, title, body, kind });
    if (result.error) return res.status(400).json(result);
    await writePlatformAudit(req, 'people_note', audience, id, { kind, sent: result.sent });
    res.json({ status: 'ok', ...result });
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'send failed' });
  }
}

export async function flagNotReceived(req: Request, res: Response) {
  try {
    if (!requirePlatformPermission(req, res, 'orders.write')) return;
    const orderId = String(req.params.id || req.body?.orderId || '').trim();
    if (!orderId) return res.status(400).json({ error: 'order id required' });
    const result = await markOrderNotReceived(orderId);
    if (!result) return res.status(404).json({ error: 'order not found' });
    await writePlatformAudit(req, 'order_not_received', 'order', orderId, result);
    res.json({ status: 'ok', ...result });
  } catch (err: any) {
    res.status(500).json({ error: err?.message || 'flag failed' });
  }
}
