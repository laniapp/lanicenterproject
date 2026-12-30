import { Request, Response } from 'express';
import i18next from 'i18next';
import bcrypt from 'bcryptjs';
import { randomBytes } from 'crypto';
import { OrderStatus, Role, StaffStatus } from '@prisma/client';
import { ENV } from '../config/env.js';
import { cacheService } from '../middleware/cache.js';
import { prisma } from '../db.js';
import { consumePhoneOtpCode } from '../services/otpService.js';
import { persistUploadedImage, unlinkPublicUpload, unlinkPublicUploads } from '../utils/imageStore.js';
import { locationFromMeta, lookupIp } from '../utils/ipLookup.js';
import { signMediaAbsoluteUrl, normalizeUploadPath } from '../utils/signedMedia.js';
import {
  processProductVideoClip,
  safeUnlinkTemp,
  ProductVideoError
} from '../services/productVideoService.js';
import {
  localizeProductCopy,
  localizeLabelCopy,
  scheduleProductLocalization,
  unpackSummaryLocales,
  packSummaryLocales
} from '../services/productI18n.js';
import { parseOptionalCoords } from '../utils/geoCoords.js';
import {
  mapCategoryPublic,
  buildCategoryTree,
  prepareProductAttributeRows
} from '../services/categoryTaxonomy.js';

function withUnpackedSummary(p: any) {
  const locales = unpackSummaryLocales(p?.summary);
  return {
    ...p,
    summaryEn: locales.en || null,
    summaryCkb: locales.ckb || null,
    summaryAr: locales.ar || null
  };
}

function parseIncomingAttributes(body: any): Array<{ attributeId?: string; attribute_id?: string; value?: unknown }> {
  const raw = body?.attributes;
  if (!Array.isArray(raw)) return [];
  return raw.filter((r) => r && typeof r === 'object');
}

function mapProductAttributeValues(rows: any[] | undefined) {
  if (!Array.isArray(rows)) return [];
  return rows.map((r) => ({
    attributeId: r.attributeId,
    attribute_id: r.attributeId,
    attributeName: r.attribute?.attributeName || null,
    attributeType: r.attribute?.attributeType || null,
    value: r.value
  }));
}
import {
  enhanceProductUpload,
  normalizeImagesInput,
  removeProductBackground
} from '../services/productImageEnhance.js';
import { requireTenantSellerId } from '../middleware/sellerTenant.js';

const tenantOrThrow = (req: Request, res: Response): string | null => {
  try {
    return requireTenantSellerId(req);
  } catch (err: any) {
    res.status(err?.status || 403).json({
      error: err?.message || 'Seller organization required.',
      errorKey: err?.errorKey || 'err_tenant_required'
    });
    return null;
  }
};

const parsePositiveInt = (value: unknown, fallback: number) => {
  const parsed = Number.parseInt(String(value ?? ''), 10);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : fallback;
};

function mediaOrigin(): string {
  return String(ENV.API_PUBLIC_URL || ENV.APP_URL || 'https://api.lanicenter.com')
    .trim()
    .replace(/\/$/, '');
}

/** Best-effort: rebuild searchDocument + embedding after product writes. */
function scheduleSearchRefresh(productId: string) {
  void import('../services/searchIndex.js')
    .then(({ refreshProductSearchFields }) => refreshProductSearchFields(productId))
    .catch((err) => console.warn('[searchIndex] refresh failed', productId, err?.message || err));
}

/** Persist up to 5 gallery images as-is (optimize only — no auto Gemini/studio). */
async function persistEnhancedGallery(
  inputs: string[],
  stem: string,
  sellerId: string
): Promise<{ primary: string | null; images: string[] }> {
  const images: string[] = [];
  for (let i = 0; i < inputs.length && images.length < 5; i++) {
    const raw = String(inputs[i] || '').trim();
    if (!raw) continue;
    const slotStem = `${stem}-${i + 1}`;

    // New upload → store optimized (seller already edited in-app if they wanted)
    if (raw.startsWith('data:')) {
      const saved = await persistUploadedImage(raw, 'products', slotStem, sellerId, {
        watermark: false
      });
      if (saved) images.push(saved);
      continue;
    }

    // Already on our CDN/uploads (possibly signed absolute URL)
    const uploadPath = normalizeUploadPath(raw);
    if (uploadPath) {
      images.push(uploadPath);
      continue;
    }

    // External URLs are not stored — catalog must use /uploads only (saves + ownership).
    if (/^https?:\/\//i.test(raw)) {
      console.warn('[products] skipped external image URL');
      continue;
    }

    const kept = await persistUploadedImage(raw, 'products', slotStem, sellerId, {
      watermark: false
    });
    if (kept) images.push(kept);
  }
  return { primary: images[0] || null, images };
}

function collectProductUploadPaths(p: { image?: string | null; images?: unknown }): string[] {
  const out: string[] = [];
  const push = (v: unknown) => {
    const s = String(v || '').trim().split('?')[0];
    if (!s || out.includes(s)) return;
    if (/^https?:\/\//i.test(s) && !s.includes('/uploads/')) return;
    out.push(s);
  };
  push(p?.image);
  if (Array.isArray(p?.images)) {
    for (const item of p.images) push(item);
  }
  return out;
}

function signedProductMedia(p: any) {
  const collected: string[] = [];
  const push = (v: unknown) => {
    const s = String(v || '').trim();
    if (!s || collected.includes(s)) return;
    collected.push(s);
  };
  if (Array.isArray(p?.images)) {
    for (const item of p.images) push(item);
  }
  push(p?.image);
  const origin = mediaOrigin();
  const images = collected.slice(0, 5).map((u) => {
    if (/^https?:\/\//i.test(u) && !normalizeUploadPath(u)) return u;
    return signMediaAbsoluteUrl(u, origin);
  });
  const videoRaw = String(p?.videoUrl || '').trim();
  let videoUrl: string | null = null;
  if (videoRaw) {
    if (/^https?:\/\//i.test(videoRaw) && !normalizeUploadPath(videoRaw)) {
      videoUrl = videoRaw;
    } else {
      videoUrl = signMediaAbsoluteUrl(videoRaw, origin);
    }
  }
  return {
    image: images[0] || null,
    images,
    videoUrl,
    videoPath: normalizeUploadPath(videoRaw) || (videoRaw.startsWith('/uploads/') ? videoRaw.split('?')[0] : null)
  };
}

/**
 * Alibaba-style unit price by quantity:
 * retail < wholesale MOQ ≤ qty < divider MOQ → wholesale; qty ≥ divider MOQ → divider.
 */
import {
  buildPriceTiers,
  resolveUnitPriceForQty,
  normalizeMoqPriceTiers,
  legacyPricesFromTiers
} from '../utils/pricing.js';
import {
  normalizeVariantRows,
  replaceProductVariants,
  aggregateFromVariants,
  mapVariantPublic,
  deriveOptionsFromVariants,
  allocateVariantSku,
  parseAttributeOptions,
  publicProductId,
  resolveProductId
} from '../utils/productVariants.js';
import {
  normalizeColorOptions,
  legacyColorsFromOptions
} from '../utils/productColors.js';

const ORG_FOLDER_TYPES = ['products', 'orders', 'accounts', 'categories'];
const ensuredOrgFolders = new Set<string>();

/** Suggested permission keys (code-only — nothing is seeded into DB until assigned). */
const PERMISSION_SUGGESTIONS = [
  'products.read',
  'products.write',
  'products.delete',
  'products.import',
  'categories.read',
  'categories.write',
  'categories.delete',
  'orders.read',
  'orders.write',
  'orders.delete',
  'admins.read',
  'admins.write',
  'admins.delete',
  'roles.read',
  'roles.write',
  'roles.delete',
  'settings.read',
  'settings.write',
  'account.read',
  'account.write'
];

const normalizePermissionKeys = (raw: unknown): string[] => {
  const list = Array.isArray(raw) ? raw : [];
  const cleaned = list
    .map((k) => String(k || '').trim().toLowerCase())
    .filter((k) => /^[a-z0-9]+(?:[._-][a-z0-9]+)*$/.test(k));
  const unique = new Set(cleaned);
  // Create/edit/delete/import always imply view for that module.
  for (const key of [...unique]) {
    const dot = key.indexOf('.');
    if (dot <= 0) continue;
    const module = key.slice(0, dot);
    const action = key.slice(dot + 1);
    if (action && action !== 'read') unique.add(`${module}.read`);
  }
  return Array.from(unique);
};

const syncUserPermissions = async (userId: string, sellerId: string, keys: string[]) => {
  await prisma.sellerStaffPermission.deleteMany({ where: { sellerStaffId: userId } });
  if (!keys.length) return;

  for (const key of keys) {
    const permission = await prisma.permission.upsert({
      where: {
        sellerId_key: { sellerId, key }
      },
      update: {},
      create: { key, sellerId }
    });
    await prisma.sellerStaffPermission.create({
      data: { sellerStaffId: userId, permissionId: permission.id }
    });
  }
};

const syncRolePermissions = async (roleId: string, sellerId: string, keys: string[]) => {
  const owned = await (prisma as any).sellerRole.findFirst({
    where: { id: roleId, sellerId },
    select: { id: true }
  });
  if (!owned) {
    const err: any = new Error('Role not found');
    err.code = 'ROLE_NOT_FOUND';
    throw err;
  }

  const uniqueKeys = normalizePermissionKeys(keys);
  await (prisma as any).rolePermission.deleteMany({ where: { roleId } });
  if (!uniqueKeys.length) return;

  const rows: { roleId: string; permissionId: string }[] = [];
  for (const key of uniqueKeys) {
    const permission = await (prisma as any).permission.upsert({
      where: {
        sellerId_key: { sellerId, key }
      },
      update: {},
      create: { key, sellerId }
    });
    rows.push({ roleId, permissionId: permission.id });
  }

  if (rows.length) {
    await (prisma as any).rolePermission.createMany({
      data: rows,
      skipDuplicates: true
    });
  }
};

const applyOrgRoleToUser = async (userId: string, sellerId: string, sellerRoleId: string | null) => {
  if (!sellerRoleId) {
    await prisma.sellerStaff.updateMany({
      where: { id: userId, sellerId },
      data: { sellerRoleId: null }
    });
    return;
  }

  const role = await (prisma as any).sellerRole.findFirst({
    where: { id: sellerRoleId, sellerId },
    include: {
      permissions: { select: { permission: { select: { key: true } } } }
    }
  });
  if (!role) {
    throw new Error('Role not found');
  }

  await prisma.sellerStaff.updateMany({
    where: { id: userId, sellerId },
    data: { sellerRoleId: role.id }
  });

  if (role.fullAccess) {
    await syncUserPermissions(userId, sellerId, []);
  } else {
    const keys = (role.permissions || []).map((p: any) => p.permission?.key).filter(Boolean);
    await syncUserPermissions(userId, sellerId, keys);
  }
};

const resyncUsersForOrgRole = async (roleId: string, sellerId: string) => {
  const users = await prisma.sellerStaff.findMany({
    where: { sellerRoleId: roleId, sellerId },
    select: { id: true }
  });
  for (const u of users) {
    await applyOrgRoleToUser(u.id, sellerId, roleId);
  }
};

const mapOrgRole = (role: any) => ({
  id: role.id,
  name: role.name,
  fullAccess: Boolean(role.fullAccess),
  permissions: role.fullAccess
    ? []
    : (role.permissions || []).map((p: any) => p.permission?.key).filter(Boolean),
  userCount: Array.isArray(role.staff) ? role.staff.length : (role._count?.staff || 0),
  createdAt: role.createdAt,
  updatedAt: role.updatedAt
});

const loadAdminWithPermissions = async (userId: string, sellerId: string) => {
  const user = await prisma.sellerStaff.findFirst({
    where: { id: userId, sellerId },
    select: {
      id: true,
      email: true,
      name: true,
      username: true,
      role: true,
      isActive: true,
      status: true,
      bannedUntil: true,
      banReason: true,
      bannedAt: true,
      bannedById: true,
      phoneNumber: true,
      phoneVerified: true,
      createdAt: true,
      sellerRoleId: true,
      sellerRole: {
        select: {
          id: true,
          name: true,
          fullAccess: true
        }
      },
      permissions: {
        select: { permission: { select: { key: true } } }
      }
    }
  });
  if (!user) return null;
  return {
    id: user.id,
    email: user.email,
    name: user.name,
    username: user.username || null,
    role: user.role,
    isActive: user.isActive,
    status: user.status,
    bannedUntil: user.bannedUntil,
    banReason: user.banReason,
    bannedAt: user.bannedAt,
    bannedById: user.bannedById,
    phoneNumber: user.phoneNumber || null,
    phoneVerified: Boolean(user.phoneVerified),
    createdAt: user.createdAt,
    sellerRoleId: user.sellerRoleId || null,
    sellerRole: user.sellerRole
      ? { id: user.sellerRole.id, name: user.sellerRole.name, fullAccess: Boolean(user.sellerRole.fullAccess) }
      : null,
    permissions: user.sellerRole?.fullAccess
      ? []
      : (user.permissions || []).map((p: any) => p.permission?.key).filter(Boolean),
    fullAccess: Boolean(user.sellerRole?.fullAccess) || user.role === 'SUPER_ADMIN'
  };
};

const writeStaffAudit = async (
  actorId: string,
  action: string,
  metadata: Record<string, unknown>,
  ip = '127.0.0.1'
) => {
  await prisma.auditLog.create({
    data: {
      sellerStaffId: actorId,
      action,
      ipAddress: ip,
      metadata: metadata as any
    }
  }).catch((err) => console.error(`${action} audit failed:`, err));
};

const ensureOrganizationFolderSettings = async (sellerId: string | null) => {
  if (!sellerId) return;
  if (ensuredOrgFolders.has(sellerId)) return;

  await prisma.setting.createMany({
    data: ORG_FOLDER_TYPES.map((type) => ({
      key: `seller:${sellerId}:folder:${type}`,
      value: `organizations/${sellerId}/${type}`
    })),
    skipDuplicates: true
  });
  ensuredOrgFolders.add(sellerId);
};

const TENANT_SETTING_KEYS = [
  'companyName',
  'companyNameCkb',
  'companyNameAr',
  'companyLogo',
  /// Cropped supplier national-ID / passport photos (admin review later).
  'idCardFront',
  'idCardBack',
  'publicBioEn',
  'publicBioCkb',
  'publicBioAr',
  'publicCity',
  'publicCover',
  'publicWebsite',
  'publicCapabilities',
  'publicCertifications',
  'publicStaffBand',
  'publicFacilityM2',
  'publicYears',
  // publicVerified / publicTopRated / posEnabled are platform-only (not tenant-writable).
  'sys2FA',
  'showFibLedger',
  'showFastPayLedger',
  'showZainLedger',
  'showQiLedger',
  'showAsiaPayLedger',
  'walletFibConnected',
  'walletFastPayConnected',
  'walletZainConnected',
  'walletQiConnected',
  'walletAsiaPayConnected',
  'walletFibAccountId',
  'walletFastPayAccountId',
  'walletZainAccountId',
  'walletQiAccountId',
  'walletAsiaPayAccountId',
  'walletFibApiKey',
  'walletFastPayApiKey',
  'walletZainApiKey',
  'walletQiApiKey',
  'walletAsiaPayApiKey',
  'walletFibBalance',
  'walletFastPayBalance',
  'walletZainBalance',
  'walletQiBalance',
  'walletAsiaPayBalance',
  'sysExchangeCity',
  'sysExchangeCurrency',
  'sysLang',
  'sysTheme',
  'sysFontEn',
  'sysFontAr',
  'sysFontCkb',
  'sysFontSize',
  'sysStorePaused',
  'sysSupportPhone',
  'sysSupportWhatsapp',
  'productIdPrefix',
  'productIdNext',
  'pricesCanonicalIqd',
  'securityAuditScheduleEnabled',
  'securityAuditTargetUrl',
  'storeBranches'
];

const settingsResponseCache = new Map<string, { expiresAt: number; payload: any }>();
const SETTINGS_CACHE_TTL_MS = 30_000;
export const invalidateSettingsCache = (sellerId: string | null) => {
  settingsResponseCache.delete(String(sellerId || 'global'));
};

const ledgerNumber = (val: any) => {
  if (!val) return 0;
  return Number(val);
};

const parseNumber = (value: unknown, fallback = 0) => {
  const n = Number(value);
  return Number.isFinite(n) ? n : fallback;
};

const toBoolean = (value: unknown) => String(value || '').toLowerCase() === 'true';

const parseCsvRows = (input: string) => {
  const text = String(input || '').replace(/\r\n/g, '\n').trim();
  if (!text) return [];
  const lines = text.split('\n');
  if (lines.length < 2) return [];

  const splitLine = (line: string) => {
    const out: string[] = [];
    let current = '';
    let inQuotes = false;
    for (let i = 0; i < line.length; i += 1) {
      const ch = line[i];
      if (ch === '"') {
        if (inQuotes && line[i + 1] === '"') {
          current += '"';
          i += 1;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch === ',' && !inQuotes) {
        out.push(current.trim());
        current = '';
      } else {
        current += ch;
      }
    }
    out.push(current.trim());
    return out;
  };

  const headers = splitLine(lines[0]).map((h) => h.toLowerCase());
  const rows: Record<string, string>[] = [];
  for (let i = 1; i < lines.length; i += 1) {
    if (!lines[i].trim()) continue;
    const values = splitLine(lines[i]);
    const row: Record<string, string> = {};
    headers.forEach((h, idx) => {
      row[h] = values[idx] ?? '';
    });
    rows.push(row);
  }
  return rows;
};

const normalizeProductInput = (item: any) => {
  const name = String(item.name || item.nameEn || item.nameCkb || '').trim();
  const sku = String(item.sku || '').trim();
  const barcode = String(item.barcode || '').trim() || null;
  const category = String(item.category || item.categoryname || 'General').trim();
  const stock = parsePositiveInt(item.stock ?? item.stockSuly ?? 0, 0);

  const costPriceUsd = parseNumber(item.costPriceUsd ?? item.paidPriceUsd ?? item.paidprice ?? item.wholesalerprice, 0);
  const wholesalePriceUsd = parseNumber(item.wholesalePriceUsd ?? item.wholesaleprice ?? item.jwmlaPrice, 0);
  const retailPriceUsd = parseNumber(item.retailPriceUsd ?? item.price ?? item.mwfredPrice, 0);
  const basePriceUsd = parseNumber(item.basePriceUsd ?? retailPriceUsd, retailPriceUsd);

  return {
    sku,
    barcode,
    nameEn: name,
    nameCkb: name,
    nameAr: null,
    category,
    brand: String(item.brand || 'Lani').trim() || 'Lani',
    colors: String(item.colors || '').trim() || null,
    productType: null,
    productModel: null,
    size: String(item.size || '').trim() || null,
    summary: String(item.description || item.summary || '').trim() || null,
    paidPriceUsd: costPriceUsd,
    wholesalePriceUsd,
    retailPriceUsd,
    costPriceUsd,
    basePriceUsd,
    stockSuly: stock,
    stockErbil: 0
  };
};

const scopedSettingKey = (sellerId: string | null, key: string) => {
  if (!sellerId) return key;
  return `seller:${sellerId}:${key}`;
};

const readSettingValue = async (sellerId: string | null, key: string, fallback = '') => {
  const scoped = scopedSettingKey(sellerId, key);
  const row = await prisma.setting.findUnique({ where: { key: scoped } });
  if (row?.value != null && String(row.value).trim() !== '') return String(row.value);
  // Legacy prefix during migration
  if (sellerId) {
    const legacy = await prisma.setting.findUnique({
      where: { key: `org:${sellerId}:${key}` }
    });
    if (legacy?.value != null && String(legacy.value).trim() !== '') return String(legacy.value);
    const global = await prisma.setting.findUnique({ where: { key } });
    if (global?.value != null && String(global.value).trim() !== '') return String(global.value);
  }
  return fallback;
};

/** Allocate a display SKU (lives on ProductVariant after SPU/SKU split). Always `LC-********`. */
const allocateProductSku = async (sellerId: string | null) => {
  return allocateVariantSku(sellerId, 'LC');
};

/** Product IDs are locked to `LC`. Seller prefix settings are ignored. */
const normalizeProductIdPrefix = (_raw: unknown) => 'LC';

/**
 * When productIdPrefix changes, rewrite every variant SKU for the seller so the
 * leading segment matches the new prefix (`P-XXXX` → `LC-XXXX`).
 * Order-line SKU snapshots are left unchanged (historical).
 */
const ensureSellerSkuPrefix = async (sellerId: string, prefixRaw: unknown) => {
  const newPrefix = normalizeProductIdPrefix(prefixRaw);
  const variants = await (prisma as any).productVariant.findMany({
    where: { product: { sellerId } },
    select: { id: true, sku: true }
  });
  if (!Array.isArray(variants) || !variants.length) {
    return { updated: 0, prefix: newPrefix };
  }

  let updated = 0;
  for (const row of variants) {
    const sku = String(row.sku || '').trim();
    if (!sku) continue;
    const dash = sku.indexOf('-');
    const currentPrefix = dash > 0 ? sku.slice(0, dash) : '';
    const rest = dash > 0 ? sku.slice(dash + 1) : sku;
    if (currentPrefix === newPrefix) continue;

    let next = `${newPrefix}-${rest || cryptoRandomSkuTail()}`;
    if (next === sku) continue;

    for (let attempt = 0; attempt < 12; attempt += 1) {
      const clash = await (prisma as any).productVariant.findUnique({
        where: { sku: next },
        select: { id: true }
      });
      if (!clash || clash.id === row.id) break;
      next = `${newPrefix}-${rest || cryptoRandomSkuTail()}-${attempt + 1}`;
    }

    await (prisma as any).productVariant.update({
      where: { id: row.id },
      data: { sku: next }
    });
    updated += 1;
  }
  return { updated, prefix: newPrefix };
};

const cryptoRandomSkuTail = () => randomBytes(4).toString('hex').toUpperCase();


const parseMarketplaceMerch = (body: any) => {
  if (!body || typeof body !== 'object') return {} as Record<string, unknown>;
  const out: Record<string, unknown> = {};
  if (body.condition != null) {
    const c = String(body.condition || 'NEW').trim().toUpperCase();
    out.condition = ['NEW', 'NEW_OTHER', 'PREOWNED', 'REFURBISHED'].includes(c) ? c : 'NEW';
  }
  if (body.listPrice != null && body.listPrice !== '') {
    const n = Number(body.listPrice);
    out.listPrice = Number.isFinite(n) && n > 0 ? n : null;
  }
  if (body.salePrice != null && body.salePrice !== '') {
    const n = Number(body.salePrice);
    out.salePrice = Number.isFinite(n) && n > 0 ? n : null;
  }
  if (body.laniChoice != null) out.laniChoice = body.laniChoice === true || body.laniChoice === 'true';
  if (body.sampleAvailable != null) out.sampleAvailable = body.sampleAvailable === true || body.sampleAvailable === 'true';
  if (body.fastShipHours != null && body.fastShipHours !== '') {
    const n = Number(body.fastShipHours);
    out.fastShipHours = Number.isFinite(n) && n > 0 ? Math.floor(n) : null;
  }
  if (body.inTheBox != null) out.inTheBox = String(body.inTheBox || '').trim() || null;
  if (body.warrantyText != null) out.warrantyText = String(body.warrantyText || '').trim() || null;
  if (body.customization != null) out.customization = String(body.customization || '').trim() || null;
  if (body.keyAttributes != null) {
    if (typeof body.keyAttributes === 'string') {
      try { out.keyAttributes = JSON.parse(body.keyAttributes); } catch { out.keyAttributes = null; }
    } else {
      out.keyAttributes = body.keyAttributes;
    }
  }
  if (body.dealEndsAt != null && body.dealEndsAt !== '') {
    const d = new Date(body.dealEndsAt);
    out.dealEndsAt = Number.isFinite(d.getTime()) ? d : null;
  }
  return out;
};

const mapAdminProduct = (p: any) => {
  const variants = Array.isArray(p.variants) ? p.variants : [];
  const agg = aggregateFromVariants(variants, p);
  const media = signedProductMedia(p);
  const moqTiers = normalizeMoqPriceTiers(p.priceTiers);
  const legacy = moqTiers.length
    ? legacyPricesFromTiers(moqTiers)
    : {
        retailPrice: Number(agg.retailPrice || 0) || 0,
        wholesalePrice: agg.wholesalePrice,
        dividerPrice: agg.dividerPrice,
        wholesaleMoq: Math.max(1, Number(p.wholesaleMoq) || 1),
        dividerMoq: Math.max(1, Number(p.dividerMoq) || 1)
      };
  const cost = Number(p.costPrice ?? p.paidPriceUsd ?? p.costPriceUsd ?? 0) || 0;
  const lcId = publicProductId(p) || String(agg.sku || p.id);
  return withUnpackedSummary({
    ...p,
    id: lcId,
    sku: lcId,
    barcode: p.barcode || null,
    image: media.image,
    images: media.images,
    videoUrl: media.videoUrl || null,
    videoPath: media.videoPath || null,
    priceUnit: 'IQD',
    priceTiers: moqTiers.length ? moqTiers : buildPriceTiers({ ...p, ...agg, retailPrice: legacy.retailPrice }),
    retailPrice: legacy.retailPrice,
    retailPriceUsd: legacy.retailPrice,
    wholesalePrice: legacy.wholesalePrice,
    wholesalePriceUsd: legacy.wholesalePrice,
    dividerPrice: legacy.dividerPrice,
    dividerPriceUsd: legacy.dividerPrice,
    paidPriceUsd: cost,
    costPriceUsd: cost,
    costPrice: cost,
    stock: agg.stock,
    stockSuly: agg.stock,
    stockErbil: 0,
    variants: variants.map((v: any) => mapVariantPublic(v, lcId)),
    colorOptions: Array.isArray(p.colorOptions) ? p.colorOptions : [],
    attributeOptions: p.attributeOptions || null,
    categoryId: p.categoryId || null,
    attributes: mapProductAttributeValues(p.attributeValues),
    fulfillmentMode: p.fulfillmentMode || 'STOCK',
    trackInventory: p.trackInventory !== false,
    sourceStore: p.sourceStore || null,
    sourceUrl: p.sourceUrl || null,
    sourceExternalId: p.sourceExternalId || null,
    sourceCurrency: p.sourceCurrency || null,
    sourceCostIqd: p.sourceCostIqd != null ? Number(p.sourceCostIqd) : null,
    dropshipStatus: p.dropshipStatus || 'READY'
  });
};

const parseTenantSettings = (sellerId: string | null, rows: any[]) => {
  if (!sellerId) {
    return rows.filter((row) => TENANT_SETTING_KEYS.includes(row.key));
  }

  const prefix = `seller:${sellerId}:`;
  const legacyPrefix = `org:${sellerId}:`;
  const byKey = new Map<string, any>();

  for (const row of rows) {
    if (row.key.startsWith(prefix)) {
      byKey.set(row.key.slice(prefix.length), row);
      continue;
    }
    if (row.key.startsWith(legacyPrefix) && !byKey.has(row.key.slice(legacyPrefix.length))) {
      byKey.set(row.key.slice(legacyPrefix.length), row);
      continue;
    }

    if (TENANT_SETTING_KEYS.includes(row.key) && !byKey.has(row.key)) {
      byKey.set(row.key, row);
    }
  }

  return Array.from(byKey.entries()).map(([key, row]) => ({
    key,
    value: row.value,
    updatedAt: row.updatedAt
  }));
};

const EXCHANGE_RATE_CACHE_TTL_MS = 10 * 60 * 1000;

const normalizeNrxCity = (cityRaw: string) => {
  const city = String(cityRaw || '').trim().toLowerCase();
  if (city === 'sulaymaniyah' || city === 'sulaimaniyah' || city === 'suli' || city === 'slemani') {
    return 'sulaymaniyah';
  }
  // NRX currently supports erbil + sulaymaniyah only; map others to erbil.
  return 'erbil';
};

const NRX_FETCH_TIMEOUT_MS = 5000;

const buildFallbackRate = (cityRaw: string, currencyRaw: string) => {
  const fallbackRate = Number(ENV.BAZAAR_USD_IQD_RATE) || 1475;
  const currency = String(currencyRaw || 'USD').trim().toUpperCase() || 'USD';
  return {
    rate: currency === 'IQD' ? 1 : fallbackRate,
    usdToIqd: fallbackRate,
    city: normalizeNrxCity(cityRaw),
    currency,
    source: 'fallback' as const,
    updatedAt: null as string | null,
    rates: { USD: 1, IQD: fallbackRate }
  };
};

const fetchNrxRate = async (
  cityRaw: string,
  baseCurrencyRaw: string,
  options: { fresh?: boolean } = {}
) => {
  const city = normalizeNrxCity(cityRaw);
  const baseCurrency = String(baseCurrencyRaw || 'USD').trim().toUpperCase();
  const cacheKey = `nrx:${city}:${baseCurrency}`;

  if (!options.fresh) {
    const cached = cacheService.get<any>(cacheKey);
    if (cached) return cached;
  }

  const baseUrl = String(ENV.NRX_EXCHANGE_RATES_URL || '').trim();
  if (!baseUrl) {
    const result = buildFallbackRate(cityRaw, baseCurrencyRaw);
    cacheService.set(cacheKey, result, EXCHANGE_RATE_CACHE_TTL_MS);
    return result;
  }

  const requestUrl = `${baseUrl}?city=${encodeURIComponent(city)}`;
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), NRX_FETCH_TIMEOUT_MS);
  let response: globalThis.Response;
  try {
    response = await fetch(requestUrl, { signal: ctrl.signal });
  } catch (err: any) {
    if (err?.name === 'AbortError') {
      throw new Error(`NRX API timeout after ${NRX_FETCH_TIMEOUT_MS}ms`);
    }
    throw err;
  } finally {
    clearTimeout(timer);
  }

  const payload = await response.json().catch(() => ({}));

  if (!response.ok) {
    throw new Error(payload?.error || `NRX API error (${response.status})`);
  }

  const rates = payload?.rates || {};
  const usdToIqd = Number(rates?.IQD);
  if (!Number.isFinite(usdToIqd) || usdToIqd <= 0) {
    throw new Error('NRX returned invalid IQD rate');
  }

  // Conversion: IQD per 1 unit of selected base currency.
  let iqdPerBase = usdToIqd;
  if (baseCurrency === 'IQD') {
    iqdPerBase = 1;
  } else if (baseCurrency !== 'USD') {
    const currencyRate = Number(rates?.[baseCurrency]);
    if (!Number.isFinite(currencyRate) || currencyRate <= 0) {
      throw new Error(`NRX returned invalid ${baseCurrency} rate`);
    }
    iqdPerBase = usdToIqd / currencyRate;
  }

  const result = {
    city,
    currency: baseCurrency,
    usdToIqd,
    rate: iqdPerBase,
    rates,
    updatedAt: payload?.updatedAt || null,
    source: 'nrx' as const
  };

  cacheService.set(cacheKey, result, EXCHANGE_RATE_CACHE_TTL_MS);
  return result;
};

const resolveUsdToIqdRate = async (sellerId: string | null) => {
  const cacheKey = `rate:resolved:${sellerId || 'default'}`;
  const cached = cacheService.get<any>(cacheKey);
  if (cached) return cached;

  const scopedSettings = await prisma.setting.findMany({
    where: sellerId
      ? {
        OR: [
          { key: { startsWith: `seller:${sellerId}:` } },
          { key: { startsWith: `org:${sellerId}:` } },
          { key: { in: TENANT_SETTING_KEYS } }
        ]
      }
      : { key: { in: TENANT_SETTING_KEYS } }
  });

  const parsed = parseTenantSettings(sellerId, scopedSettings);
  const city = parsed.find((s) => s.key === 'sysExchangeCity')?.value || 'Erbil';
  const currency = parsed.find((s) => s.key === 'sysExchangeCurrency')?.value || 'USD';

  try {
    const payload = await fetchNrxRate(city, currency);
    const rate = Number(payload?.rate);
    const usdToIqd = Number(payload?.usdToIqd);

    if (!Number.isFinite(rate) || rate <= 0 || !Number.isFinite(usdToIqd) || usdToIqd <= 0) {
      throw new Error('NRX returned invalid IQD rate');
    }

    const result = {
      rate,
      usdToIqd,
      city: payload.city,
      currency: payload.currency,
      source: payload.source,
      updatedAt: payload.updatedAt,
      rates: payload.rates || null
    };

    cacheService.set(cacheKey, result, EXCHANGE_RATE_CACHE_TTL_MS);
    return result;
  } catch {
    const result = buildFallbackRate(city, currency);
    cacheService.set(cacheKey, result, EXCHANGE_RATE_CACHE_TTL_MS);
    return result;
  }
};

/** Legacy one-time USD→IQD migration — product price columns were moved to variants. */
const ensurePricesCanonicalIqd = async (sellerId: string | null) => {
  const flagKey = sellerId ? `seller:${sellerId}:pricesCanonicalIqd` : 'pricesCanonicalIqd';
  const existing = await prisma.setting.findUnique({ where: { key: flagKey } }).catch(() => null);
  if (existing?.value === 'true') return;
  await prisma.setting.upsert({
    where: { key: flagKey },
    update: { value: 'true' },
    create: { key: flagKey, value: 'true' }
  });
};

// Short in-memory cache — Neon round-trips dominate; avoid re-hitting on quick revisits.
let dashboardStatsCache: { orgKey: string; at: number; body: any } | null = null;
const DASHBOARD_CACHE_TTL_MS = 8_000;

export class AdminController {
  static async getDashboard(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const orgKey = String(sellerId);
      if (
        dashboardStatsCache &&
        dashboardStatsCache.orgKey === orgKey &&
        Date.now() - dashboardStatsCache.at < DASHBOARD_CACHE_TTL_MS
      ) {
        return res.json(dashboardStatsCache.body);
      }

      const settingsWhere = {
        OR: [
          { key: { startsWith: `seller:${sellerId}:` } },
          { key: { startsWith: `org:${sellerId}:` } },
          { key: { in: TENANT_SETTING_KEYS } }
        ]
      };

      // Neon is remote — run all reads in one round-trip wave.
      // Do NOT read global FinancialLedger (shared row) — wallets are tenant settings only.
      const [productCount, orderCount, phoneGroups, revenueAggregate, settingsRows] = await Promise.all([
        (prisma as any).product.count({ where: { sellerId } }),
        (prisma as any).order.count({ where: { sellerId } }),
        (prisma as any).order.groupBy({
          by: ['phone'],
          where: { sellerId, phone: { not: '' } }
        }),
        (prisma as any).order.aggregate({
          where: { sellerId },
          _sum: { codAmountIqd: true }
        }),
        prisma.setting.findMany({ where: settingsWhere })
      ]);
      const totalRevenueIqd = Number(revenueAggregate?._sum?.codAmountIqd || 0);
      const customerCount = Array.isArray(phoneGroups) ? phoneGroups.length : 0;

      parseTenantSettings(sellerId, settingsRows);

      const body = {
        message: i18next.t('welcome') || "Operations System",
        stats: {
          productCount,
          orderCount,
          // Back-compat keys + explicit IQD / customer fields for the Flutter app.
          userCount: customerCount,
          customerCount,
          totalRevenue: totalRevenueIqd,
          totalRevenueIqd,
          // Marketplace holds funds — seller dashboards no longer show wallet balances.
          wallet: { fib: 0, fastpay: 0, zain: 0, qi: 0 }
        },
      };
      dashboardStatsCache = { orgKey, at: Date.now(), body };
      res.json(body);
    } catch (err: any) {
      res.status(err?.status || 500).json({
        error: err.message,
        errorKey: err?.errorKey
      });
    }
  }

  static async listColors(_req: Request, res: Response) {
    try {
      const rows = await (prisma as any).productColor.findMany({
        where: { isActive: true },
        orderBy: [{ sortOrder: 'asc' }, { nameEn: 'asc' }]
      });
      if (Array.isArray(rows) && rows.length) {
        return res.json(
          rows.map((c: any) => ({
            id: c.id,
            slug: c.slug,
            nameEn: c.nameEn,
            nameCkb: c.nameCkb,
            nameAr: c.nameAr,
            hex: c.hex,
            sortOrder: c.sortOrder ?? 0
          }))
        );
      }
      const fallback = [
        ['Black', 'ڕەش', 'أسود', '#111827'],
        ['White', 'سپی', 'أبيض', '#F8FAFC'],
        ['Gray', 'خۆڵەمێشی', 'رمادي', '#6B7280'],
        ['Silver', 'زیو', 'فضي', '#C0C0C0'],
        ['Red', 'سوور', 'أحمر', '#DC2626'],
        ['Pink', 'پەمەیی', 'وردي', '#EC4899'],
        ['Orange', 'پرتەقاڵی', 'برتقالي', '#F97316'],
        ['Yellow', 'زەرد', 'أصفر', '#EAB308'],
        ['Green', 'سەوز', 'أخضر', '#16A34A'],
        ['Teal', 'شین-سەوز', 'أخضر مزرق', '#0D9488'],
        ['Blue', 'شین', 'أزرق', '#2563EB'],
        ['Navy', 'شینی تۆخ', 'كحلي', '#1E3A8A'],
        ['Purple', 'مۆر', 'بنفسجي', '#7C3AED'],
        ['Brown', 'قاوەیی', 'بني', '#92400E'],
        ['Beige', 'بێژ', 'بيج', '#D6C6A8'],
        ['Gold', 'زێڕین', 'ذهبي', '#D4A017']
      ] as const;
      return res.json(
        fallback.map(([nameEn, nameCkb, nameAr, hex], i) => ({
          id: nameEn,
          slug: nameEn.toLowerCase(),
          nameEn,
          nameCkb,
          nameAr,
          hex,
          sortOrder: i
        }))
      );
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to load colors.' });
    }
  }

  static async listProducts(req: Request, res: Response) {
    try {
      const sellerId = tenantOrThrow(req, res);
      if (!sellerId) return;
      const lite = String(req.query.lite || req.query.fields || '') === '1'
        || String(req.query.lite || req.query.fields || '').toLowerCase() === 'lite';
      const qtyHint = Number(req.query.qty);
      const withResolved = Number.isFinite(qtyHint) && qtyHint > 0;
      const pageRaw = req.query.page;
      const paginate = pageRaw !== undefined && String(pageRaw).trim() !== '';
      const page = Math.max(1, Number(pageRaw) || 1);
      const pageSize = Math.min(Math.max(1, Number(req.query.pageSize) || 20), 100);
      const search = String(req.query.search || req.query.q || '').trim();
      const availability = String(req.query.availability || 'ALL').toUpperCase();
      const sort = String(req.query.sort || 'updatedAt:desc');

      const searchOr = search
        ? [
            { nameEn: { contains: search, mode: 'insensitive' } },
            { nameCkb: { contains: search, mode: 'insensitive' } },
            { nameAr: { contains: search, mode: 'insensitive' } },
            { barcode: { contains: search, mode: 'insensitive' } },
            { brand: { contains: search, mode: 'insensitive' } },
            { variants: { some: { sku: { contains: search, mode: 'insensitive' } } } }
          ]
        : null;

      let where: any = { sellerId, archivedAt: null };
      if (availability === 'HIDDEN') {
        where = {
          sellerId,
          isAvailable: false,
          ...(searchOr ? { OR: searchOr } : {})
        };
      } else if (availability === 'IN_STOCK') {
        where = {
          AND: [
            { sellerId },
            { isAvailable: true },
            { variants: { some: { stock: { gt: 0 }, isAvailable: true } } },
            ...(searchOr ? [{ OR: searchOr }] : [])
          ]
        };
      } else if (availability === 'OUT') {
        where = {
          AND: [
            { sellerId },
            { isAvailable: true },
            { NOT: { variants: { some: { stock: { gt: 0 } } } } },
            ...(searchOr ? [{ OR: searchOr }] : [])
          ]
        };
      } else if (searchOr) {
        where = { sellerId, OR: searchOr };
      }
      // Legal-hold archives stay out of the seller catalog UI.
      where = { AND: [where, { archivedAt: null }] };

      const [sortField, sortDirRaw] = sort.split(':');
      const sortDir = sortDirRaw === 'asc' ? 'asc' : 'desc';
      // Default + Prisma-friendly orderBy. Price/stock sorted in memory via variants.
      let orderBy: any = [{ updatedAt: 'desc' as const }];
      if (sortField === 'name') {
        orderBy = [
          { nameCkb: sortDir },
          { nameEn: sortDir },
          { nameAr: sortDir }
        ];
      } else if (sortField === 'updatedAt') {
        orderBy = [{ updatedAt: sortDir }];
      }

      const variantsInclude = {
        variants: { orderBy: { createdAt: 'asc' as const } },
        attributeValues: { include: { attribute: true } }
      };

      const mapProduct = (p: any) => {
        const mapped = mapAdminProduct(p);
        if (withResolved) {
          return {
            ...mapped,
            resolvedPrice: resolveUnitPriceForQty(
              { ...mapped, priceTiers: mapped.priceTiers },
              qtyHint
            )
          };
        }
        return mapped;
      };

      // Paginated list for supplier app / large catalogs.
      if (paginate) {
        if (!lite) {
          await ensureOrganizationFolderSettings(sellerId);
          await ensurePricesCanonicalIqd(sellerId);
        }

        // Stock / price sort via variants in memory.
        if (sortField === 'stock' || sortField === 'price') {
          const all = await (prisma as any).product.findMany({
            where,
            include: variantsInclude
          });
          const dir = sortDir === 'asc' ? 1 : -1;
          all.sort((a: any, b: any) => {
            const aa = aggregateFromVariants(a.variants || [], a);
            const bb = aggregateFromVariants(b.variants || [], b);
            const ta = sortField === 'stock' ? Number(aa.stock || 0) : Number(aa.retailPrice || 0);
            const tb = sortField === 'stock' ? Number(bb.stock || 0) : Number(bb.retailPrice || 0);
            if (ta !== tb) return (ta - tb) * dir;
            return String(a.id).localeCompare(String(b.id)) * dir;
          });
          const total = all.length;
          const pageRows = all.slice((page - 1) * pageSize, page * pageSize);
          return res.json({
            items: pageRows.map(mapProduct),
            total,
            page,
            pageSize,
            totalPages: Math.max(1, Math.ceil(total / pageSize))
          });
        }

        const [raw, total] = await Promise.all([
          (prisma as any).product.findMany({
            where,
            include: variantsInclude,
            orderBy,
            skip: (page - 1) * pageSize,
            take: pageSize
          }),
          (prisma as any).product.count({ where })
        ]);
        return res.json({
          items: raw.map(mapProduct),
          total,
          page,
          pageSize,
          totalPages: Math.max(1, Math.ceil(total / pageSize))
        });
      }

      // Fast path for dashboard widgets.
      if (lite) {
        const products = await (prisma as any).product.findMany({
          where: { sellerId },
          include: variantsInclude,
          take: 500,
          orderBy: { updatedAt: 'desc' }
        });
        return res.json(products.map(mapProduct));
      }

      await ensureOrganizationFolderSettings(sellerId);
      await ensurePricesCanonicalIqd(sellerId);
      const products = await (prisma as any).product.findMany({
        where: { sellerId },
        include: variantsInclude
      });
      res.json(products.map(mapProduct));
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** Live translate name/description into en/ckb/ar for seller form language switch. */
  static async translateCopy(req: Request, res: Response) {
    try {
      const kind = String(req.body?.kind || 'product').toLowerCase();
      const name = String(req.body?.name || req.body?.label || '').trim();
      const description = String(req.body?.description || req.body?.summary || '').trim();
      if (!name) {
        return res.status(400).json({ error: 'Name is required', errorKey: 'err_product_name_required' });
      }

      if (kind === 'category' || kind === 'label') {
        const loc = await localizeLabelCopy(name);
        return res.json({
          status: 'ok',
          nameEn: loc.nameEn,
          nameCkb: loc.nameCkb,
          nameAr: loc.nameAr
        });
      }

      const localized = await localizeProductCopy(
        {
          name,
          nameEn: req.body?.nameEn,
          nameCkb: req.body?.nameCkb,
          nameAr: req.body?.nameAr,
          summary: description || req.body?.summary,
          description,
          category: req.body?.category,
          brand: req.body?.brand,
          colors: req.body?.colors,
          size: req.body?.size
        },
        { force: true }
      );

      return res.json({
        status: 'ok',
        nameEn: localized.nameEn,
        nameCkb: localized.nameCkb,
        nameAr: localized.nameAr,
        summaryEn: localized.summaryEn,
        summaryCkb: localized.summaryCkb,
        summaryAr: localized.summaryAr,
        summary: localized.summary
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** POST /api/admin/ai/enhance-product-image — bg-remove (default) or auto enhance. */
  static async enhanceProductImage(req: Request, res: Response) {
    try {
      const image = req.body?.image ?? req.body?.dataUrl ?? req.body?.photo;
      if (!image || typeof image !== 'string' || !String(image).trim()) {
        return res.status(400).json({
          error: 'Image is required',
          errorKey: 'err_image_required'
        });
      }
      const mode = String(req.body?.mode || 'bg-remove').toLowerCase();
      const buf =
        mode === 'auto'
          ? await enhanceProductUpload(image)
          : await removeProductBackground(image);
      if (!buf || !buf.length) {
        return res.status(422).json({
          error: 'Could not enhance this image',
          errorKey: 'err_image_enhance_failed'
        });
      }
      return res.json({
        status: 'ok',
        mode: mode === 'auto' ? 'auto' : 'bg-remove',
        mimeType: 'image/jpeg',
        image: `data:image/jpeg;base64,${buf.toString('base64')}`
      });
    } catch (err: any) {
      res.status(500).json({
        error: err?.message || 'Image enhance failed',
        errorKey: 'err_image_enhance_failed'
      });
    }
  }

  static async createProduct(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const {
        name,
        nameEn,
        nameCkb,
        nameAr,
        barcode,
        category,
        brand,
        colors,
        size,
        description,
        summary,
        paidPriceUsd,
        wholesalePriceUsd,
        retailPriceUsd,
        dividerPriceUsd,
        costPriceUsd,
        costPrice,
        basePriceUsd,
        retailPrice,
        wholesalePrice,
        dividerPrice,
        wholesaleMoq,
        dividerMoq,
        priceTiers: priceTiersBody,
        colorOptions: colorOptionsBody,
        attributeOptions: attributeOptionsBody,
        variants: variantsBody,
        isAvailable,
        trackInventory,
        stock,
        stockSuly,
        videoUrl,
        skipAiLocalize
      } = req.body;

      const productName = String(name || nameEn || nameCkb || nameAr || '').trim();
      if (!productName) {
        return res.status(400).json({ error: 'Product name is required', errorKey: 'err_product_name_required' });
      }
      if (!sellerId) {
        return res.status(400).json({ error: 'Seller context required for product images.', errorKey: 'err_seller_context_images' });
      }

      const { assertSellerCanPublishProducts, writeSellerForensic } = await import('../services/sellerForensic.js');
      const gate = await assertSellerCanPublishProducts(sellerId);
      if (!gate.ok) {
        return res.status(gate.status).json({
          error: gate.error,
          errorKey: gate.errorKey,
          verificationStatus: gate.verificationStatus,
          rejectionReason: gate.rejectionReason
        });
      }

      const skuStem = await allocateProductSku(sellerId);
      const stockAmount = Number(stock ?? stockSuly ?? 0) || 0;
      const galleryInputs = normalizeImagesInput(req.body);
      const gallery = await persistEnhancedGallery(galleryInputs, skuStem, sellerId);
      const available = isAvailable === false || isAvailable === 'false' ? false : true;
      const tracksQty =
        trackInventory === false || trackInventory === 'false' ? false : true;
      const skipAi = skipAiLocalize === true || skipAiLocalize === 'true';
      const waitAi = req.body?.waitAi === true || req.body?.waitAi === 'true';
      const packedFromBody = packSummaryLocales({
        en: String(req.body?.summaryEn || '').trim(),
        ckb: String(req.body?.summaryCkb || '').trim(),
        ar: String(req.body?.summaryAr || '').trim()
      });
      const provisionalSummary =
        packedFromBody || String(description || summary || '').trim() || productName;

      let names = {
        nameEn: String(nameEn || productName).trim(),
        nameCkb: String(nameCkb || productName).trim(),
        nameAr: String(nameAr || productName).trim(),
        summary: provisionalSummary,
        searchAliases: ''
      };

      if (!skipAi && waitAi) {
        const localized = await localizeProductCopy({
          name: productName,
          nameEn,
          nameCkb,
          nameAr,
          summary,
          description,
          category,
          brand,
          colors,
          size
        });
        names = {
          nameEn: localized.nameEn,
          nameCkb: localized.nameCkb,
          nameAr: localized.nameAr,
          summary: localized.summary,
          searchAliases: localized.searchAliases || ''
        };
      }

      const colorOptions = normalizeColorOptions(colorOptionsBody);
      const moqTiers = normalizeMoqPriceTiers(
        priceTiersBody ?? [
          { moq: 1, price: retailPrice ?? retailPriceUsd ?? basePriceUsd },
          {
            moq: Math.max(1, Number(wholesaleMoq) || 1),
            price: wholesalePrice ?? wholesalePriceUsd
          },
          {
            moq: Math.max(1, Number(dividerMoq) || 1),
            price: dividerPrice ?? dividerPriceUsd
          }
        ]
      );
      const legacy = legacyPricesFromTiers(moqTiers);
      const attrOpts = parseAttributeOptions(attributeOptionsBody);
      const colorImages = Object.fromEntries(
        colorOptions.filter((c) => c.imageUrl).map((c) => [c.slug, String(c.imageUrl)])
      );

      const variantRows = await normalizeVariantRows(
        Object.prototype.hasOwnProperty.call(req.body || {}, 'variants')
          ? variantsBody ?? []
          : undefined,
        {
          sellerId,
          productPriceTiers: moqTiers,
          fallbackRetail: legacy.retailPrice,
          fallbackWholesale: legacy.wholesalePrice,
          fallbackDivider: legacy.dividerPrice,
          fallbackStock: stockAmount,
          attributeOptions: attrOpts,
          legacyColors: colors || legacyColorsFromOptions(colorOptions),
          legacySize: size || null,
          colorImages
        }
      );
      // Seed first blank SKU from allocated stem when single default row.
      if (variantRows.length === 1 && !String((variantsBody as any)?.[0]?.sku || '').trim()) {
        variantRows[0].sku = skuStem;
      }
      for (let i = 0; i < variantRows.length; i++) {
        const img = variantRows[i].imageUrl;
        if (img && String(img).startsWith('data:')) {
          const path = await persistUploadedImage(img, 'products', `${skuStem}-v${i}`, sellerId);
          if (path) variantRows[i].imageUrl = path;
        }
      }
      const derived = deriveOptionsFromVariants(variantRows);
      const cost = Number(costPrice ?? costPriceUsd ?? paidPriceUsd ?? 0) || 0;

      const categoryIdRaw = String(
        req.body?.category_id || req.body?.categoryId || ''
      ).trim();
      let resolvedCategoryId: string | null = categoryIdRaw || null;
      let resolvedCategoryName = String(category || '').trim() || 'General';
      let attributeRows: { attributeId: string; value: any }[] = [];
      if (resolvedCategoryId) {
        const prepared = await prepareProductAttributeRows(
          sellerId,
          resolvedCategoryId,
          parseIncomingAttributes(req.body)
        );
        if (!prepared.ok) {
          return res.status(prepared.status).json({
            error: prepared.error,
            errorKey: prepared.errorKey
          });
        }
        resolvedCategoryName = prepared.categoryName;
        attributeRows = prepared.rows;
      }

      const product = await prisma.$transaction(async (tx) => {
        const created = await (tx as any).product.create({
          data: {
            barcode: String(barcode || '').trim() || null,
            nameEn: names.nameEn,
            nameCkb: names.nameCkb,
            nameAr: names.nameAr,
            category: resolvedCategoryName,
            categoryId: resolvedCategoryId,
            brand: brand || 'Lani',
            colors: derived.colors || colors || legacyColorsFromOptions(colorOptions),
            colorOptions: colorOptions.length ? colorOptions : null,
            productType: null,
            productModel: names.searchAliases || null,
            size: derived.size || size || null,
            attributeOptions: derived.attributeOptions || (Object.keys(attrOpts).length ? attrOpts : null),
            summary: names.summary || null,
            priceTiers: moqTiers.length ? moqTiers : null,
            costPrice: cost > 0 ? cost : null,
            wholesaleMoq: Math.max(1, Number(wholesaleMoq) || legacy.wholesaleMoq || 1),
            dividerMoq: Math.max(1, Number(dividerMoq) || legacy.dividerMoq || 1),
            isAvailable: available,
            trackInventory: tracksQty,
            image: gallery.primary,
            images: gallery.images,
            videoUrl: String(videoUrl || '').trim() || null,
            sellerId,
            ...parseMarketplaceMerch(req.body)
            // Dropship is platform-only — sellers cannot set DROPSHIP fields.
          }
        });
        if (attributeRows.length) {
          await (tx as any).productAttributeValue.createMany({
            data: attributeRows.map((r) => ({
              productId: created.id,
              attributeId: r.attributeId,
              value: r.value
            }))
          });
        }
        return created;
      });

      await replaceProductVariants(product.id, variantRows);

      if (!skipAi && !waitAi) {
        scheduleProductLocalization(
          product.id,
          {
            name: productName,
            nameEn,
            nameCkb,
            nameAr,
            summary: provisionalSummary,
            description,
            category,
            brand,
            colors,
            size
          },
          async (data) =>
            (prisma as any).product.update({
              where: { id: product.id },
              data: {
                nameEn: data.nameEn,
                nameCkb: data.nameCkb,
                nameAr: data.nameAr,
                summary: data.summary,
                productModel: data.productModel
              }
            })
        );
      } else {
        scheduleSearchRefresh(product.id);
      }

      const full = await (prisma as any).product.findFirst({
        where: { id: product.id },
        include: {
          variants: { orderBy: { createdAt: 'asc' } },
          attributeValues: { include: { attribute: true } }
        }
      });
      res.json({
        status: 'ok',
        product: mapAdminProduct(full),
        localized: waitAi && !skipAi,
        localizing: !skipAi && !waitAi
      });
      try {
        const { publishLive } = await import('../services/liveBus.js');
        publishLive({ type: 'products', sellerId, payload: { action: 'create', id: product.id } });
        publishLive({ type: 'dashboard', sellerId, payload: { action: 'product-create' } });
      } catch { /* ignore */ }
      try {
        await writeSellerForensic({
          sellerId,
          action: 'PRODUCT_CREATE',
          req,
          sellerStaffId: (req as any).user?.id || null,
          entityType: 'Product',
          entityId: product.id,
          metadata: { name: productName }
        });
      } catch { /* ignore */ }
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** Dropship import/jobs moved to /api/platform/dropship/* (platform operators only). */

  static async updateProduct(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      if (sellerId) {
        const { assertSellerCanPublishProducts } = await import('../services/sellerForensic.js');
        const gate = await assertSellerCanPublishProducts(sellerId);
        if (!gate.ok) {
          return res.status(gate.status).json({
            error: gate.error,
            errorKey: gate.errorKey,
            verificationStatus: gate.verificationStatus,
            rejectionReason: gate.rejectionReason
          });
        }
      }
      const id = await resolveProductId(String(req.params.id || '').trim());
      if (!id) {
        return res.status(404).json({ error: 'Product not found for your organization.', errorKey: 'err_product_not_found_org' });
      }
      const {
        name,
        nameEn,
        nameCkb,
        nameAr,
        barcode,
        category,
        brand,
        colors,
        size,
        description,
        summary,
        paidPriceUsd,
        wholesalePriceUsd,
        retailPriceUsd,
        dividerPriceUsd,
        costPriceUsd,
        costPrice,
        basePriceUsd,
        retailPrice,
        wholesalePrice,
        dividerPrice,
        wholesaleMoq,
        dividerMoq,
        priceTiers: priceTiersBody,
        colorOptions: colorOptionsBody,
        attributeOptions: attributeOptionsBody,
        variants: variantsBody,
        isAvailable,
        trackInventory,
        stock,
        stockSuly,
        image,
        videoUrl,
        skipAiLocalize,
        forceAiLocalize
      } = req.body;

      const productName = String(name || nameEn || nameCkb || nameAr || '').trim();
      if (!productName && isAvailable === undefined) {
        return res.status(400).json({ error: 'Product name is required', errorKey: 'err_product_name_required' });
      }

      const stockAmount = Number(stock ?? stockSuly ?? 0) || 0;
      const existing = await (prisma as any).product.findFirst({
        where: { id, sellerId },
        select: {
          id: true,
          image: true,
          images: true,
          nameEn: true,
          nameCkb: true,
          nameAr: true,
          summary: true,
          productModel: true,
          priceTiers: true,
          costPrice: true
        }
      });
      if (!existing) {
        return res.status(404).json({ error: 'Product not found for your organization.', errorKey: 'err_product_not_found_org' });
      }

      // Availability-only toggle (list button)
      if (isAvailable !== undefined && !productName && name === undefined && nameEn === undefined) {
        const available = !(isAvailable === false || isAvailable === 'false');
        await (prisma as any).product.updateMany({
          where: { id, sellerId },
          data: { isAvailable: available }
        });
        const product = await (prisma as any).product.findFirst({
          where: { id, sellerId },
          include: { variants: { orderBy: { createdAt: 'asc' } } }
        });
        try {
          const { writeSellerForensic } = await import('../services/sellerForensic.js');
          await writeSellerForensic({
            sellerId: sellerId!,
            action: 'PRODUCT_UPDATE',
            req,
            sellerStaffId: (req as any).user?.id || null,
            entityType: 'Product',
            entityId: id,
            metadata: { isAvailable: available, toggleOnly: true }
          });
        } catch { /* ignore */ }
        return res.json({ status: 'ok', product: mapAdminProduct(product) });
      }

      const resolvedName = productName || existing.nameEn || existing.nameCkb;
      const skipAi = skipAiLocalize === true || skipAiLocalize === 'true';
      const forceAi = forceAiLocalize === true || forceAiLocalize === 'true';
      const waitAi = (req.body as any)?.waitAi === true || (req.body as any)?.waitAi === 'true';
      const packedFromBody = packSummaryLocales({
        en: String((req.body as any)?.summaryEn || '').trim(),
        ckb: String((req.body as any)?.summaryCkb || '').trim(),
        ar: String((req.body as any)?.summaryAr || '').trim()
      });
      const provisionalSummary =
        packedFromBody ||
        String(description || summary || existing.summary || '').trim() ||
        resolvedName;

      let localized = {
        nameEn: String(nameEn || resolvedName).trim(),
        nameCkb: String(nameCkb || resolvedName).trim(),
        nameAr: String(nameAr || existing.nameAr || resolvedName).trim(),
        summary: provisionalSummary,
        searchAliases: String(existing.productModel || '')
      };

      if (!skipAi && waitAi) {
        localized = await localizeProductCopy(
          {
            name: resolvedName,
            nameEn: nameEn || existing.nameEn,
            nameCkb: nameCkb || existing.nameCkb,
            nameAr: nameAr || existing.nameAr,
            summary: provisionalSummary,
            description,
            category,
            brand,
            colors,
            size
          },
          { force: forceAi || true }
        );
      }

      const colorOptions = Object.prototype.hasOwnProperty.call(req.body || {}, 'colorOptions')
        ? normalizeColorOptions(colorOptionsBody)
        : null;
      const moqTiers = Object.prototype.hasOwnProperty.call(req.body || {}, 'priceTiers')
        ? normalizeMoqPriceTiers(priceTiersBody)
        : normalizeMoqPriceTiers(existing.priceTiers).length
          ? normalizeMoqPriceTiers(existing.priceTiers)
          : normalizeMoqPriceTiers([
              { moq: 1, price: retailPrice ?? retailPriceUsd ?? basePriceUsd },
              {
                moq: Math.max(1, Number(wholesaleMoq) || 1),
                price: wholesalePrice ?? wholesalePriceUsd
              },
              {
                moq: Math.max(1, Number(dividerMoq) || 1),
                price: dividerPrice ?? dividerPriceUsd
              }
            ]);
      const legacy = legacyPricesFromTiers(moqTiers);
      const attrOpts = parseAttributeOptions(attributeOptionsBody);
      const colorImages = Object.fromEntries(
        (colorOptions || []).filter((c) => c.imageUrl).map((c) => [c.slug, String(c.imageUrl)])
      );
      const cost = Number(
        costPrice ?? costPriceUsd ?? paidPriceUsd ?? existing.costPrice ?? 0
      ) || 0;

      const data: any = {
        barcode: barcode !== undefined ? String(barcode || '').trim() || null : undefined,
        nameEn: localized.nameEn,
        nameCkb: localized.nameCkb,
        nameAr: localized.nameAr,
        category: category || undefined,
        brand: brand || 'Lani',
        productType: null,
        productModel: localized.searchAliases || existing.productModel || null,
        summary: localized.summary || null,
        priceTiers: moqTiers.length ? moqTiers : null,
        costPrice: cost > 0 ? cost : null,
        wholesaleMoq: Math.max(1, Number(wholesaleMoq) || legacy.wholesaleMoq || 1),
        dividerMoq: Math.max(1, Number(dividerMoq) || legacy.dividerMoq || 1),
        isAvailable: isAvailable === false || isAvailable === 'false' ? false : true
      };
      if (Object.prototype.hasOwnProperty.call(req.body || {}, 'trackInventory')) {
        data.trackInventory =
          trackInventory === false || trackInventory === 'false' ? false : true;
      }
      if (colorOptions) {
        data.colorOptions = colorOptions.length ? colorOptions : null;
        data.colors = colors || legacyColorsFromOptions(colorOptions);
      } else if (colors !== undefined) {
        data.colors = colors || null;
      }
      if (size !== undefined) data.size = size || null;
      if (videoUrl !== undefined) data.videoUrl = String(videoUrl || '').trim() || null;
      // Dropship fields are platform-managed only — ignore seller body keys.
      Object.assign(data, parseMarketplaceMerch(req.body));

      if (image !== undefined && image !== null && String(image).trim() !== '') {
        const imagePath = await persistUploadedImage(image, 'products', id, sellerId);
        if (imagePath) {
          if (existing.image && existing.image !== imagePath) {
            await unlinkPublicUpload(existing.image, sellerId);
          }
          data.image = imagePath;
        }
      }

      if (Object.prototype.hasOwnProperty.call(req.body || {}, 'images')) {
        const galleryInputs = normalizeImagesInput(req.body);
        const gallery = await persistEnhancedGallery(galleryInputs, id, sellerId);
        data.image = gallery.primary;
        data.images = gallery.images;
        const prev = Array.isArray((existing as any).images)
          ? ((existing as any).images as string[])
          : [];
        if (existing.image) prev.push(String(existing.image));
        await unlinkPublicUploads(
          prev.filter((old: string) => old && !gallery.images.includes(old)),
          sellerId
        );
      }


      const categoryIdRaw = Object.prototype.hasOwnProperty.call(req.body || {}, 'category_id')
        || Object.prototype.hasOwnProperty.call(req.body || {}, 'categoryId')
        ? String(req.body?.category_id || req.body?.categoryId || '').trim()
        : undefined;
      let attributeRows: { attributeId: string; value: any }[] | null = null;
      if (categoryIdRaw !== undefined) {
        if (!categoryIdRaw) {
          data.categoryId = null;
          if (category) data.category = category;
          attributeRows = [];
        } else {
          const prepared = await prepareProductAttributeRows(
            sellerId,
            categoryIdRaw,
            parseIncomingAttributes(req.body)
          );
          if (!prepared.ok) {
            return res.status(prepared.status).json({
              error: prepared.error,
              errorKey: prepared.errorKey
            });
          }
          data.categoryId = categoryIdRaw;
          data.category = prepared.categoryName;
          attributeRows = prepared.rows;
        }
      } else if (Array.isArray(req.body?.attributes)) {
        const current = await (prisma as any).product.findFirst({
          where: { id, sellerId },
          select: { categoryId: true }
        });
        if (current?.categoryId) {
          const prepared = await prepareProductAttributeRows(
            sellerId,
            current.categoryId,
            parseIncomingAttributes(req.body)
          );
          if (!prepared.ok) {
            return res.status(prepared.status).json({
              error: prepared.error,
              errorKey: prepared.errorKey
            });
          }
          attributeRows = prepared.rows;
        }
      }

      // Strip undefined keys so updateMany doesn't choke.
      for (const k of Object.keys(data)) {
        if (data[k] === undefined) delete data[k];
      }

      await prisma.$transaction(async (tx) => {
        await (tx as any).product.updateMany({
          where: { id, sellerId },
          data
        });
        if (attributeRows) {
          await (tx as any).productAttributeValue.deleteMany({ where: { productId: id } });
          if (attributeRows.length) {
            await (tx as any).productAttributeValue.createMany({
              data: attributeRows.map((r) => ({
                productId: id,
                attributeId: r.attributeId,
                value: r.value
              }))
            });
          }
        }
      });

      if (Object.prototype.hasOwnProperty.call(req.body || {}, 'variants')) {
        const variantRows = await normalizeVariantRows(variantsBody ?? [], {
          sellerId,
          productPriceTiers: moqTiers,
          fallbackRetail: legacy.retailPrice,
          fallbackWholesale: legacy.wholesalePrice,
          fallbackDivider: legacy.dividerPrice,
          fallbackStock: stockAmount,
          attributeOptions: attrOpts,
          legacyColors: data.colors ?? colors,
          legacySize: data.size ?? size,
          colorImages
        });
        for (let i = 0; i < variantRows.length; i++) {
          const img = variantRows[i].imageUrl;
          if (img && String(img).startsWith('data:')) {
            const path = await persistUploadedImage(img, 'products', `${id}-v${i}`, sellerId);
            if (path) variantRows[i].imageUrl = path;
          }
        }
        const derived = deriveOptionsFromVariants(variantRows);
        await replaceProductVariants(id, variantRows);
        await (prisma as any).product.updateMany({
          where: { id, sellerId },
          data: {
            attributeOptions: derived.attributeOptions,
            colors: derived.colors || data.colors || null,
            size: derived.size || data.size || null
          }
        });
      }

      if (!skipAi && !waitAi) {
        scheduleProductLocalization(
          id,
          {
            name: resolvedName,
            nameEn: nameEn || existing.nameEn,
            nameCkb: nameCkb || existing.nameCkb,
            nameAr: nameAr || existing.nameAr,
            summary: provisionalSummary,
            description,
            category,
            brand,
            colors,
            size
          },
          async (loc) =>
            (prisma as any).product.update({
              where: { id },
              data: {
                nameEn: loc.nameEn,
                nameCkb: loc.nameCkb,
                nameAr: loc.nameAr,
                summary: loc.summary,
                productModel: loc.productModel
              }
            })
        );
      } else {
        scheduleSearchRefresh(id);
      }

      const product = await (prisma as any).product.findFirst({
        where: { id, sellerId },
        include: {
          variants: { orderBy: { createdAt: 'asc' } },
          attributeValues: { include: { attribute: true } }
        }
      });
      res.json({ status: 'ok', product: mapAdminProduct(product), localizing: !skipAi && !waitAi });
      try {
        const { publishLive } = await import('../services/liveBus.js');
        publishLive({ type: 'products', sellerId, payload: { action: 'update', id } });
        publishLive({ type: 'dashboard', sellerId, payload: { action: 'product-update' } });
      } catch { /* ignore */ }
      try {
        const { writeSellerForensic } = await import('../services/sellerForensic.js');
        await writeSellerForensic({
          sellerId: sellerId!,
          action: 'PRODUCT_UPDATE',
          req,
          sellerStaffId: (req as any).user?.id || null,
          entityType: 'Product',
          entityId: id,
          metadata: {
            name: productName || undefined,
            isAvailable:
              isAvailable === undefined
                ? undefined
                : !(isAvailable === false || isAvailable === 'false')
          }
        });
      } catch { /* ignore */ }
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async toggleProductVisibility(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const id = await resolveProductId(String(req.params.id || '').trim());
      if (!id) {
        return res.status(404).json({ error: 'Product not found for your organization.', errorKey: 'err_product_not_found_org' });
      }
      const existing = await (prisma as any).product.findFirst({
        where: { id, sellerId },
        select: { id: true, isAvailable: true },
      });
      if (!existing) {
        return res.status(404).json({ error: 'Product not found for your organization.', errorKey: 'err_product_not_found_org' });
      }
      const isAvailable = typeof req.body?.isAvailable === 'boolean'
        ? req.body.isAvailable
        : !existing.isAvailable;
      const product = await (prisma as any).product.update({
        where: { id },
        data: { isAvailable },
      });
      void import('../services/searchIndex.js')
        .then(({ invalidateSearchIndex }) => invalidateSearchIndex('product-visibility'))
        .catch(() => {});
      res.json({ product });
      try {
        const { publishLive } = await import('../services/liveBus.js');
        publishLive({ type: 'products', sellerId, payload: { action: 'visibility', id, isAvailable } });
      } catch { /* ignore */ }
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async deleteProduct(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const id = await resolveProductId(String(req.params.id || '').trim());
      if (!id) {
        return res.status(404).json({ error: 'Product not found for your organization.', errorKey: 'err_product_not_found_org' });
      }
      // Legal hold: archive instead of hard-delete (keep images + row for evidence).
      const result = await (prisma as any).product.updateMany({
        where: { id, sellerId, archivedAt: null },
        data: {
          isAvailable: false,
          archivedAt: new Date(),
          archivedReason: String(req.body?.reason || 'seller_deleted').slice(0, 200)
        }
      });
      if (!result?.count) {
        return res.status(404).json({ error: 'Product not found for your organization.', errorKey: 'err_product_not_found_org' });
      }
      void import('../services/searchIndex.js')
        .then(({ invalidateSearchIndex }) => invalidateSearchIndex('product-archive'))
        .catch(() => {});
      res.json({ status: 'ok', archived: true });
      try {
        const { publishLive } = await import('../services/liveBus.js');
        publishLive({ type: 'products', sellerId, payload: { action: 'archive', id } });
        publishLive({ type: 'dashboard', sellerId, payload: { action: 'product-archive' } });
      } catch { /* ignore */ }
      try {
        const { writeSellerForensic } = await import('../services/sellerForensic.js');
        await writeSellerForensic({
          sellerId: sellerId!,
          action: 'PRODUCT_ARCHIVE',
          req,
          sellerStaffId: (req as any).user?.id || null,
          entityType: 'Product',
          entityId: id,
          metadata: { reason: req.body?.reason || 'seller_deleted' }
        });
      } catch { /* ignore */ }
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /**
   * POST /api/products/:id/video — multipart field `video`,
   * optional `startTime` + `duration` (seconds). Clip length 1–10s.
   * Encodes silent HEVC under /uploads/organizations/{sellerId}/videos/.
   */
  static async uploadProductVideo(req: Request, res: Response) {
    const sellerId = (req as any).user?.sellerId || null;
    const id = await resolveProductId(String(req.params.id || '').trim());
    const tempPath = (req as any).file?.path as string | undefined;

    try {
      if (!id) {
        return res.status(404).json({ error: 'Product not found for your organization.', errorKey: 'err_product_not_found_org' });
      }
      if (!sellerId) {
        return res.status(403).json({
          error: 'Organization context required.',
          errorKey: 'err_org_required'
        });
      }
      if (!tempPath) {
        return res.status(400).json({
          error: 'Missing video file. Use multipart field "video".',
          errorKey: 'err_product_video_invalid'
        });
      }

      const existing = await (prisma as any).product.findFirst({
        where: { id, sellerId },
        select: { id: true, videoUrl: true }
      });
      if (!existing) {
        return res.status(404).json({
          error: 'Product not found for your organization.',
          errorKey: 'err_product_not_found_org'
        });
      }

      const startRaw = (req.body as any)?.startTime ?? (req.body as any)?.startTimeSec ?? 0;
      const startTimeSec = Number.parseFloat(String(startRaw));
      const durRaw =
        (req.body as any)?.duration ??
        (req.body as any)?.durationSec ??
        (req.body as any)?.clipDuration ??
        10;
      const durationSec = Number.parseFloat(String(durRaw));

      const processed = await processProductVideoClip({
        inputPath: tempPath,
        sellerId,
        productId: id,
        startTimeSec: Number.isFinite(startTimeSec) ? startTimeSec : 0,
        durationSec: Number.isFinite(durationSec) ? durationSec : 10
      });

      const prevVideo = String(existing.videoUrl || '').trim();
      await (prisma as any).product.updateMany({
        where: { id, sellerId },
        data: { videoUrl: processed.publicUrl }
      });

      if (prevVideo && prevVideo !== processed.publicUrl) {
        await unlinkPublicUpload(prevVideo, sellerId);
      }

      const origin = mediaOrigin();
      const signed =
        /^https?:\/\//i.test(processed.publicUrl) && !normalizeUploadPath(processed.publicUrl)
          ? processed.publicUrl
          : signMediaAbsoluteUrl(processed.publicUrl, origin);

      try {
        const { publishLive } = await import('../services/liveBus.js');
        publishLive({ type: 'products', sellerId, payload: { action: 'video', id } });
      } catch {
        /* ignore */
      }

      return res.json({
        status: 'ok',
        videoUrl: signed,
        videoPath: processed.publicUrl,
        bytes: processed.bytes,
        startTimeSec: processed.startTimeSec,
        durationSec: processed.durationSec,
        youtube: null
      });
    } catch (err: any) {
      if (err instanceof ProductVideoError) {
        return res.status(err.status).json({ error: err.message, errorKey: err.errorKey });
      }
      return res.status(500).json({
        error: err?.message || 'Video upload failed.',
        errorKey: 'err_product_video_ffmpeg'
      });
    } finally {
      await safeUnlinkTemp(tempPath);
    }
  }

  /** DELETE /api/products/:id/video — clear product video and unlink owned file. */
  static async deleteProductVideo(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const id = await resolveProductId(String(req.params.id || '').trim());
      if (!id) {
        return res.status(404).json({ error: 'Product not found for your organization.', errorKey: 'err_product_not_found_org' });
      }
      if (!sellerId) {
        return res.status(403).json({
          error: 'Organization context required.',
          errorKey: 'err_org_required'
        });
      }
      const existing = await (prisma as any).product.findFirst({
        where: { id, sellerId },
        select: { id: true, videoUrl: true }
      });
      if (!existing) {
        return res.status(404).json({
          error: 'Product not found for your organization.',
          errorKey: 'err_product_not_found_org'
        });
      }
      const prev = String(existing.videoUrl || '').trim();
      await (prisma as any).product.updateMany({
        where: { id, sellerId },
        data: { videoUrl: null }
      });
      if (prev) await unlinkPublicUpload(prev, sellerId);
      try {
        const { publishLive } = await import('../services/liveBus.js');
        publishLive({ type: 'products', sellerId, payload: { action: 'video-clear', id } });
      } catch {
        /* ignore */
      }
      return res.json({ status: 'ok', videoUrl: null });
    } catch (err: any) {
      return res.status(500).json({ error: err?.message || 'Failed to clear video.' });
    }
  }

  /** Admin: invalidate in-memory search index; optionally refresh one product embed. */
  static async reindexSearch(req: Request, res: Response) {
    try {
      const productId = String(req.body?.productId || '').trim();
      const { invalidateSearchIndex, refreshProductSearchFields, getSearchIndex } = await import(
        '../services/searchIndex.js'
      );
      if (productId) {
        await refreshProductSearchFields(productId);
        console.info('[searchIndex] admin refresh', productId, (req as any).user?.id || '');
        return res.json({ status: 'ok', productId });
      }
      invalidateSearchIndex('admin-reindex');
      const sellerId = (req as any).user?.sellerId || null;
      let searchIndexCount: number | null = null;
      if (sellerId) {
        try {
          searchIndexCount = (await getSearchIndex(sellerId)).length;
        } catch {
          searchIndexCount = null;
        }
      }
      const withEmbedding = await (prisma as any).product.count({
        where: { isAvailable: true, searchEmbedding: { not: null } }
      });
      console.info('[searchIndex] admin invalidate', (req as any).user?.id || '', {
        withEmbedding,
        searchIndexCount
      });
      res.json({ status: 'ok', invalidated: true, withEmbedding, searchIndexCount });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Reindex failed' });
    }
  }

  static async importProducts(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      if (!sellerId) {
        return res.status(400).json({ error: 'Organization ID not found', errorKey: 'err_org_required' });
      }

      const format = String(req.body?.format || 'json').toLowerCase();
      const csvRaw = String(req.body?.csv || '').trim();
      const itemsRaw = Array.isArray(req.body?.items) ? req.body.items : [];

      const rows: any[] = format === 'csv' ? parseCsvRows(csvRaw) : itemsRaw;
      const normalized = rows
        .map((row: any) => normalizeProductInput(row))
        .filter((p: any) => p.nameEn);

      let created = 0;
      let skipped = 0;

      for (const p of normalized) {
        try {
          const skuStem = await allocateProductSku(sellerId);
          const localized = await localizeProductCopy({
            name: p.nameEn,
            nameEn: p.nameEn,
            nameCkb: p.nameCkb,
            nameAr: p.nameAr,
            summary: p.summary,
            category: p.category,
            brand: p.brand,
            colors: p.colors,
            size: p.size
          });
          const product = await (prisma as any).product.create({
            data: {
              barcode: p.barcode || null,
              nameEn: localized.nameEn,
              nameCkb: localized.nameCkb,
              nameAr: localized.nameAr,
              summary: localized.summary,
              productModel: localized.searchAliases || p.productModel || null,
              category: String(p.category || 'General').trim() || 'General',
              brand: String(p.brand || 'Lani').trim() || 'Lani',
              colors: p.colors || null,
              size: p.size || null,
              sellerId,
              isAvailable: true,
              costPrice:
                Number(p.costPriceUsd || p.paidPriceUsd || 0) > 0
                  ? Number(p.costPriceUsd || p.paidPriceUsd || 0)
                  : null
            }
          });
          const retail = Number(p.retailPriceUsd ?? p.basePriceUsd ?? 0) || 0;
          const wholesale = Number(p.wholesalePriceUsd ?? 0) || 0;
          const stock = Math.max(0, Number(p.stockSuly ?? 0) || 0);
          await replaceProductVariants(product.id, [
            {
              sku: skuStem,
              attributes: {},
              titleEn: null,
              titleCkb: null,
              titleAr: null,
              description: null,
              customText: null,
              imageUrl: null,
              retailPrice: retail,
              wholesalePrice: wholesale,
              dividerPrice: wholesale,
              priceTiers: null,
              stock,
              isAvailable: true
            }
          ]);
          created += 1;
        } catch {
          skipped += 1;
        }
      }

      res.json({ status: 'ok', created, skipped, total: normalized.length });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** Backfill en/ckb/ar (+ search aliases) for products missing translations. */
  static async localizeMissingProducts(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      if (!sellerId) {
        return res.status(400).json({ error: 'Organization ID not found', errorKey: 'err_org_required' });
      }
      const limit = Math.min(50, Math.max(1, Number((req.body as any)?.limit) || 20));
      const force = (req.body as any)?.force === true;

      const all = await (prisma as any).product.findMany({
        where: { sellerId },
        take: 300,
        orderBy: { updatedAt: 'desc' }
      });

      const candidates = (
        force
          ? all
          : all.filter((p: any) => {
              const ar = String(p.nameAr || '').trim();
              const en = String(p.nameEn || '').trim();
              const ckb = String(p.nameCkb || '').trim();
              return !ar || en === ckb || !String(p.productModel || '').trim();
            })
      ).slice(0, limit);

      let updated = 0;
      const errors: string[] = [];
      for (const p of candidates) {
        try {
          const localized = await localizeProductCopy(
            {
              name: p.nameEn || p.nameCkb,
              nameEn: p.nameEn,
              nameCkb: p.nameCkb,
              nameAr: p.nameAr,
              summary: p.summary,
              category: p.category,
              brand: p.brand,
              colors: p.colors,
              size: p.size,
              productType: p.productType
            },
            { force: true }
          );
          await (prisma as any).product.update({
            where: { id: p.id },
            data: {
              nameEn: localized.nameEn,
              nameCkb: localized.nameCkb,
              nameAr: localized.nameAr,
              summary: localized.summary,
              productModel: localized.searchAliases || p.productModel
            }
          });
          updated += 1;
        } catch (e: any) {
          errors.push(`${p.sku}: ${e?.message || 'failed'}`);
        }
      }

      res.json({ status: 'ok', updated, scanned: candidates.length, errors });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async listLowStock(req: Request, res: Response) {
    try {
      const sellerId = tenantOrThrow(req, res);
      if (!sellerId) return;
      const threshold = Math.min(Math.max(1, Number(req.query.threshold) || 5), 100);
      const limit = Math.min(Math.max(1, Number(req.query.limit) || 8), 50);

      // Variant-era stock: sum available units across SKUs (stock - reserved).
      const idRows = await prisma.$queryRawUnsafe<Array<{ id: string; stock: number }>>(
        `SELECT p.id,
                COALESCE(SUM(GREATEST(v.stock - COALESCE(v."stockReserved", 0), 0)), 0)::int AS stock
         FROM products p
         LEFT JOIN product_variants v ON v."productId" = p.id
         WHERE p."sellerId" = $1
           AND p."isAvailable" = true
         GROUP BY p.id
         HAVING COALESCE(SUM(GREATEST(v.stock - COALESCE(v."stockReserved", 0), 0)), 0) > 0
            AND COALESCE(SUM(GREATEST(v.stock - COALESCE(v."stockReserved", 0), 0)), 0) <= $2
         ORDER BY stock ASC, p.id ASC
         LIMIT $3`,
        sellerId,
        threshold,
        limit
      );
      const ids = (idRows || []).map((r) => r.id);
      if (!ids.length) {
        return res.json({ items: [], threshold, total: 0 });
      }
      const stockById = new Map((idRows || []).map((r) => [r.id, Number(r.stock) || 0]));
      const raw = await (prisma as any).product.findMany({
        where: { id: { in: ids }, sellerId },
        include: { variants: { orderBy: { createdAt: 'asc' } } }
      });
      const byId = new Map(raw.map((p: any) => [p.id, p]));
      const items = ids
        .map((id) => byId.get(id))
        .filter(Boolean)
        .map((p: any) => {
          const media = signedProductMedia(p);
          const stock = stockById.get(p.id) ?? 0;
          return withUnpackedSummary({
            ...p,
            image: media.image,
            images: media.images,
            videoUrl: media.videoUrl,
            stock,
            stockSuly: stock,
            stockErbil: 0,
            priceUnit: 'IQD'
          });
        });
      res.json({ items, threshold, total: items.length });
    } catch (err: any) {
      res.status(err?.status || 500).json({
        error: err.message,
        errorKey: err?.errorKey
      });
    }
  }

  static async exportProducts(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const format = String(req.query.format || 'json').toLowerCase();
      const products = await (prisma as any).product.findMany({
        where: { sellerId },
        orderBy: { createdAt: 'desc' }
      });

      const payload = products.map((p: any) => ({
        id: p.sku,
        barcode: p.barcode || '',
        name: p.nameEn || p.nameCkb || '',
        category: p.category,
        colors: p.colors || '',
        size: p.size || '',
        description: p.summary || '',
        paidPriceUsd: Number(p.paidPriceUsd ?? p.costPriceUsd ?? 0),
        wholesalePriceUsd: Number(p.wholesalePriceUsd ?? p.basePriceUsd ?? 0),
        retailPriceUsd: Number(p.retailPriceUsd ?? p.basePriceUsd ?? 0),
        stock: Number(p.stockSuly || 0)
      }));

      if (format === 'csv') {
        const headers = [
          'id', 'barcode', 'name', 'category', 'colors', 'size', 'description',
          'paidPriceUsd', 'wholesalePriceUsd', 'retailPriceUsd', 'stock'
        ];
        const escapeCsv = (v: any) => {
          const s = String(v ?? '');
          return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
        };
        const lines = [headers.join(',')].concat(
          payload.map((row: any) => headers.map((h) => escapeCsv(row[h])).join(','))
        );
        res.setHeader('Content-Type', 'text/csv; charset=utf-8');
        res.setHeader('Content-Disposition', 'attachment; filename="products.csv"');
        return res.send(lines.join('\n'));
      }

      res.json(payload);
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async listAdmins(req: Request, res: Response) {
    try {
      const sellerId = tenantOrThrow(req, res);
      if (!sellerId) return;
      await ensureOrganizationFolderSettings(sellerId);
      const includeRemoved = String(req.query?.includeRemoved || '') === '1';
      const users = await prisma.sellerStaff.findMany({
        where: {
          sellerId,
          ...(includeRemoved ? {} : { NOT: { status: StaffStatus.REMOVED } })
        },
        select: {
          id: true,
          email: true,
          name: true,
          username: true,
          role: true,
          isActive: true,
          status: true,
          bannedUntil: true,
          banReason: true,
          bannedAt: true,
          bannedById: true,
          createdAt: true,
          phoneNumber: true,
          phoneVerified: true,
          sellerRoleId: true,
          sellerRole: { select: { id: true, name: true, fullAccess: true } },
          permissions: {
            select: {
              permission: { select: { key: true } }
            }
          }
        },
        orderBy: { createdAt: 'asc' }
      });

      res.json(users.map((u: any) => ({
        id: u.id,
        email: u.email,
        name: u.name,
        username: u.username || null,
        role: u.role,
        isActive: u.isActive,
        status: u.status,
        bannedUntil: u.bannedUntil,
        banReason: u.banReason,
        bannedAt: u.bannedAt,
        bannedById: u.bannedById,
        createdAt: u.createdAt,
        phoneNumber: u.phoneNumber || null,
        phoneVerified: Boolean(u.phoneVerified),
        sellerRoleId: u.sellerRoleId || null,
        sellerRole: u.sellerRole
          ? { id: u.sellerRole.id, name: u.sellerRole.name, fullAccess: Boolean(u.sellerRole.fullAccess) }
          : null,
        fullAccess: Boolean(u.sellerRole?.fullAccess) || u.role === 'SUPER_ADMIN',
        permissions: u.sellerRole?.fullAccess
          ? []
          : (u.permissions || []).map((p: any) => p.permission?.key).filter(Boolean)
      })));
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async createAdmin(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      if (!sellerId) {
        return res.status(400).json({ error: 'Organization ID not found', errorKey: 'err_org_required' });
      }

      const email = String(req.body?.email || '').trim().toLowerCase();
      const name = String(req.body?.name || '').trim();
      const usernameRaw = String(req.body?.username || '').trim();
      const phoneNumber = String(req.body?.phoneNumber || '').trim() || null;
      const phoneCode = String(req.body?.phoneCode || '').trim();
      const password = String(req.body?.password || '');
      // Staff rank is always ADMIN; fine-grained access comes from owner-created OrgRoles / permissions.
      const roleRaw = Role.ADMIN;
      const orgRoleIdRaw = Object.prototype.hasOwnProperty.call(req.body || {}, 'sellerRoleId')
        ? (String(req.body?.sellerRoleId || '').trim() || null)
        : null;
      const permissions = normalizePermissionKeys(req.body?.permissions);

      if (!email || !name) {
        return res.status(400).json({ error: 'Name and email are required', errorKey: 'err_name_email_required' });
      }

      const username = String(usernameRaw || '').trim().toLowerCase() || null;
      if (username && !/^[a-z0-9][a-z0-9_-]{1,18}[a-z0-9]$/.test(username)) {
        return res.status(400).json({
          error: 'Username must be 3–20 lowercase letters/numbers; _ or - allowed in the middle only.', errorKey: 'err_username_format'
        });
      }

      let phoneVerified = false;
      if (phoneNumber && phoneCode) {
        if (!(await consumePhoneOtpCode(phoneNumber, phoneCode))) {
          return res.status(400).json({ error: 'Invalid verification code', errorKey: 'err_otp_invalid' });
        }
        phoneVerified = true;
      }

      const passwordHash = password
        ? await bcrypt.hash(password, 10)
        : await bcrypt.hash(`temp_${Date.now()}`, 10);

      const user = await prisma.sellerStaff.create({
        data: {
          email,
          name,
          username,
          phoneNumber,
          phoneVerified,
          role: roleRaw,
          passwordHash,
          sellerId,
          status: StaffStatus.ACTIVE,
          isActive: true
        }
      });

      if (orgRoleIdRaw) {
        await applyOrgRoleToUser(user.id, sellerId, orgRoleIdRaw);
      } else {
        await syncUserPermissions(user.id, sellerId, permissions);
      }

      const withPerms = await loadAdminWithPermissions(user.id, sellerId);
      res.json({ status: 'ok', user: withPerms });
    } catch (err: any) {
      if (String(err?.code) === 'P2002') {
        return res.status(400).json({ error: 'Email already exists.', errorKey: 'err_email_exists' });
      }
      res.status(500).json({ error: err.message });
    }
  }

  static async updateAdmin(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const { id } = req.params;
      const currentUser = (req as any).user;

      if (!sellerId) {
        return res.status(400).json({ error: 'Organization ID not found', errorKey: 'err_org_required' });
      }

      const existing = await prisma.sellerStaff.findFirst({
        where: { id, sellerId }
      });
      if (!existing) {
        return res.status(404).json({ error: 'Admin not found for your organization.', errorKey: 'err_admin_not_found' });
      }

      if (existing.role === Role.SUPER_ADMIN && currentUser?.id !== id) {
        return res.status(403).json({ error: 'Cannot modify the owner account.', errorKey: 'err_cannot_modify_owner' });
      }
      if (existing.status === StaffStatus.REMOVED) {
        return res.status(400).json({ error: 'Removed staff cannot be edited.', errorKey: 'err_removed_staff_edit' });
      }

      const data: any = {};
      if (Object.prototype.hasOwnProperty.call(req.body || {}, 'name')) {
        const name = String(req.body.name || '').trim();
        if (!name) return res.status(400).json({ error: 'Name is required', errorKey: 'err_name_required' });
        data.name = name;
      }
      if (Object.prototype.hasOwnProperty.call(req.body || {}, 'email')) {
        const email = String(req.body.email || '').trim().toLowerCase();
        if (!email) return res.status(400).json({ error: 'Email is required', errorKey: 'err_email_required' });
        data.email = email;
      }
      // Status changes go through /api/admins/:id/status — ignore raw isActive here.
      if (Object.prototype.hasOwnProperty.call(req.body || {}, 'username')) {
        const usernameRaw = String(req.body.username || '').trim().toLowerCase();
        const username = usernameRaw || null;
        if (username && !/^[a-z0-9][a-z0-9_-]{1,18}[a-z0-9]$/.test(username)) {
          return res.status(400).json({
            error: 'Username must be 3–20 lowercase letters/numbers; _ or - allowed in the middle only.', errorKey: 'err_username_format'
          });
        }
        data.username = username;
      }
      if (Object.prototype.hasOwnProperty.call(req.body || {}, 'phoneNumber')) {
        const phoneNumber = String(req.body.phoneNumber || '').trim() || null;
        const phoneCode = String(req.body.phoneCode || '').trim();
        const prev = String(existing.phoneNumber || '').trim() || null;
        data.phoneNumber = phoneNumber;
        if (!phoneNumber) {
          data.phoneVerified = false;
        } else if (phoneNumber !== prev) {
          if (phoneCode && (await consumePhoneOtpCode(phoneNumber, phoneCode))) {
            data.phoneVerified = true;
          } else {
            data.phoneVerified = false;
          }
        }
      }
      if (Object.prototype.hasOwnProperty.call(req.body || {}, 'password')) {
        const password = String(req.body.password || '');
        if (password) data.passwordHash = await bcrypt.hash(password, 10);
      }
      if (Object.prototype.hasOwnProperty.call(req.body || {}, 'role')) {
        const roleRaw = String(req.body.role || '').trim();
        if (currentUser?.id === id && existing.role === Role.SUPER_ADMIN) {
          return res.status(400).json({ error: 'Owner cannot demote their own role.', errorKey: 'err_owner_cannot_demote_self' });
        }
        if (roleRaw === Role.SUPER_ADMIN && existing.role !== Role.SUPER_ADMIN) {
          return res.status(400).json({ error: 'Cannot promote users to owner.', errorKey: 'err_cannot_promote_owner' });
        }
        // Only owner keeps SUPER_ADMIN; everyone else uses ADMIN + SellerRole/permissions.
        data.role = existing.role === Role.SUPER_ADMIN ? Role.SUPER_ADMIN : Role.ADMIN;
      }

      if (Object.keys(data).length) {
        await prisma.sellerStaff.updateMany({
          where: { id, sellerId },
          data
        });
      }

      if (Object.prototype.hasOwnProperty.call(req.body || {}, 'sellerRoleId')) {
        const sellerRoleId = String(req.body.sellerRoleId || '').trim() || null;
        if (existing.role === Role.SUPER_ADMIN || data.role === Role.SUPER_ADMIN) {
          await applyOrgRoleToUser(id, sellerId, null);
          await syncUserPermissions(id, sellerId, []);
        } else {
          await applyOrgRoleToUser(id, sellerId, sellerRoleId);
          if (!sellerRoleId && Object.prototype.hasOwnProperty.call(req.body || {}, 'permissions')) {
            await syncUserPermissions(id, sellerId, normalizePermissionKeys(req.body.permissions));
          }
        }
      } else if (Object.prototype.hasOwnProperty.call(req.body || {}, 'permissions')) {
        if (existing.role === Role.SUPER_ADMIN || data.role === Role.SUPER_ADMIN) {
          await syncUserPermissions(id, sellerId, []);
        } else {
          await prisma.sellerStaff.updateMany({
            where: { id, sellerId },
            data: { sellerRoleId: null }
          });
          await syncUserPermissions(id, sellerId, normalizePermissionKeys(req.body.permissions));
        }
      }

      const withPerms = await loadAdminWithPermissions(id, sellerId);
      res.json({ status: 'ok', user: withPerms });
    } catch (err: any) {
      if (String(err?.code) === 'P2002') {
        return res.status(400).json({ error: 'Email already exists.', errorKey: 'err_email_exists' });
      }
      res.status(500).json({ error: err.message });
    }
  }

  static async deleteAdmin(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const { id } = req.params;
      const currentUser = (req as any).user;

      if (currentUser && currentUser.id === id) {
        return res.status(400).json({ error: 'Owner cannot delete their own profile.', errorKey: 'err_owner_cannot_delete_self' });
      }

      const existing = await prisma.sellerStaff.findFirst({
        where: { id, sellerId },
        select: { id: true, role: true, email: true, name: true, avatarUrl: true }
      });
      if (!existing) {
        return res.status(404).json({ error: 'Admin not found for your organization.', errorKey: 'err_admin_not_found' });
      }
      if (existing.role === Role.SUPER_ADMIN) {
        return res.status(403).json({ error: 'Cannot delete the owner account.', errorKey: 'err_cannot_delete_owner' });
      }

      await writeStaffAudit(currentUser?.id || id, 'staff.deleted', {
        targetId: id,
        email: existing.email,
        name: existing.name
      });

      // AuditLog FK is RESTRICT — clear those rows, then hard-delete staff.
      await prisma.auditLog.deleteMany({ where: { sellerStaffId: id } });
      await prisma.sellerStaff.delete({ where: { id } });
      await unlinkPublicUpload(existing.avatarUrl, sellerId);

      res.json({ status: 'ok', deleted: true, id });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** Owner laws: TEMP_BANNED | PERM_BANNED | ACTIVE (reinstate). */
  static async setStaffStatus(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const currentUser = (req as any).user;
      const { id } = req.params;
      const action = String(req.body?.action || '').trim().toLowerCase();
      const reason = String(req.body?.reason || '').trim();
      const bannedUntilRaw = req.body?.bannedUntil;

      if (!sellerId || !currentUser?.id) {
        return res.status(401).json({ error: 'Unauthorized request', errorKey: 'err_unauthorized' });
      }
      if (currentUser.id === id) {
        return res.status(400).json({ error: 'Owner cannot ban or reinstate their own account.', errorKey: 'err_owner_cannot_ban_self' });
      }

      const existing = await prisma.sellerStaff.findFirst({
        where: { id, sellerId },
        select: { id: true, role: true, status: true, email: true, name: true }
      });
      if (!existing) {
        return res.status(404).json({ error: 'Admin not found for your organization.', errorKey: 'err_admin_not_found' });
      }
      if (existing.role === Role.SUPER_ADMIN) {
        return res.status(403).json({ error: 'Cannot change status of the owner account.', errorKey: 'err_cannot_change_owner_status' });
      }
      if (existing.status === StaffStatus.REMOVED) {
        return res.status(400).json({ error: 'Removed staff cannot be reinstated here. Create a new account.', errorKey: 'err_removed_staff_reinstate' });
      }

      let data: any = {};
      let auditAction = '';

      if (action === 'temp_ban' || action === 'temp_banned') {
        if (!reason) {
          return res.status(400).json({ error: 'A reason is required for temporary ban.', errorKey: 'err_reason_temp_ban' });
        }
        const until = bannedUntilRaw ? new Date(bannedUntilRaw) : null;
        if (!until || !Number.isFinite(until.getTime()) || until.getTime() <= Date.now()) {
          return res.status(400).json({ error: 'bannedUntil must be a future date/time.', errorKey: 'err_ban_until_future' });
        }
        data = {
          status: StaffStatus.TEMP_BANNED,
          isActive: false,
          bannedUntil: until,
          banReason: reason.slice(0, 500),
          bannedAt: new Date(),
          bannedById: currentUser.id
        };
        auditAction = 'staff.temp_banned';
      } else if (action === 'perm_ban' || action === 'perm_banned' || action === 'permanent_ban') {
        if (!reason) {
          return res.status(400).json({ error: 'A reason is required for permanent ban.', errorKey: 'err_reason_perm_ban' });
        }
        data = {
          status: StaffStatus.PERM_BANNED,
          isActive: false,
          bannedUntil: null,
          banReason: reason.slice(0, 500),
          bannedAt: new Date(),
          bannedById: currentUser.id
        };
        auditAction = 'staff.perm_banned';
      } else if (action === 'reinstate' || action === 'active') {
        data = {
          status: StaffStatus.ACTIVE,
          isActive: true,
          bannedUntil: null,
          banReason: null,
          bannedAt: null,
          bannedById: null
        };
        auditAction = 'staff.reinstated';
      } else {
        return res.status(400).json({
          error: 'Invalid action. Use temp_ban, perm_ban, or reinstate.', errorKey: 'err_invalid_ban_action'
        });
      }

      await prisma.sellerStaff.updateMany({
        where: { id, sellerId },
        data
      });

      await writeStaffAudit(currentUser.id, auditAction, {
        targetId: id,
        email: existing.email,
        name: existing.name,
        reason: reason || null,
        bannedUntil: data.bannedUntil || null
      });

      const withPerms = await loadAdminWithPermissions(id, sellerId);
      res.json({ status: 'ok', user: withPerms });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async listOrgRoles(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      if (!sellerId) {
        return res.status(400).json({ error: 'Organization ID not found', errorKey: 'err_org_required' });
      }

      const roles = await (prisma as any).sellerRole.findMany({
        where: { sellerId },
        include: {
          permissions: { select: { permission: { select: { key: true } } } },
          _count: { select: { staff: true } }
        },
        orderBy: { name: 'asc' }
      });

      res.json(roles.map((r: any) => mapOrgRole({ ...r, staff: new Array(r._count?.staff || 0) })));
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async createOrgRole(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      if (!sellerId) {
        return res.status(400).json({ error: 'Organization ID not found', errorKey: 'err_org_required' });
      }

      const name = String(req.body?.name || '').trim();
      const fullAccess = Boolean(req.body?.fullAccess);
      const permissions = fullAccess ? [] : normalizePermissionKeys(req.body?.permissions);

      if (!name) {
        return res.status(400).json({ error: 'Role name is required', errorKey: 'err_role_name_required' });
      }

      const duplicate = await (prisma as any).sellerRole.findFirst({
        where: { sellerId, name },
        select: { id: true }
      });
      if (duplicate) {
        return res.status(400).json({ error: 'Role name already exists.', errorKey: 'toast_role_exists' });
      }

      const uniqueKeys = fullAccess ? [] : permissions;

      const role = await (prisma as any).sellerRole.create({
        data: { name, fullAccess, sellerId }
      });
      if (!fullAccess && uniqueKeys.length) {
        await syncRolePermissions(role.id, sellerId, uniqueKeys);
      }

      const loaded = await (prisma as any).sellerRole.findFirst({
        where: { id: role.id },
        include: {
          permissions: { select: { permission: { select: { key: true } } } },
          _count: { select: { staff: true } }
        }
      });
      res.json({ status: 'ok', role: mapOrgRole({ ...loaded, staff: new Array(loaded._count?.staff || 0) }) });
    } catch (err: any) {
      if (String(err?.code) === 'ROLE_NOT_FOUND') {
        return res.status(404).json({ error: 'Role not found', errorKey: 'err_role_not_found' });
      }
      if (String(err?.code) === 'P2002') {
        return res.status(400).json({ error: 'Role name already exists.', errorKey: 'toast_role_exists' });
      }
      res.status(500).json({ error: err.message });
    }
  }

  static async updateOrgRole(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const { id } = req.params;
      if (!sellerId) {
        return res.status(400).json({ error: 'Organization ID not found', errorKey: 'err_org_required' });
      }

      const existing = await (prisma as any).sellerRole.findFirst({
        where: { id, sellerId }
      });
      if (!existing) {
        return res.status(404).json({ error: 'Role not found', errorKey: 'err_role_not_found' });
      }

      const data: any = {};
      if (Object.prototype.hasOwnProperty.call(req.body || {}, 'name')) {
        const name = String(req.body.name || '').trim();
        if (!name) return res.status(400).json({ error: 'Role name is required', errorKey: 'err_role_name_required' });
        data.name = name;
      }
      if (Object.prototype.hasOwnProperty.call(req.body || {}, 'fullAccess')) {
        data.fullAccess = Boolean(req.body.fullAccess);
      }

      if (Object.keys(data).length) {
        await (prisma as any).sellerRole.updateMany({
          where: { id, sellerId },
          data
        });
      }

      const nextFullAccess = Object.prototype.hasOwnProperty.call(data, 'fullAccess')
        ? data.fullAccess
        : existing.fullAccess;

      if (nextFullAccess) {
        await syncRolePermissions(id, sellerId, []);
      } else if (Object.prototype.hasOwnProperty.call(req.body || {}, 'permissions')) {
        await syncRolePermissions(id, sellerId, normalizePermissionKeys(req.body.permissions));
      }

      await resyncUsersForOrgRole(id, sellerId);

      const loaded = await (prisma as any).sellerRole.findFirst({
        where: { id, sellerId },
        include: {
          permissions: { select: { permission: { select: { key: true } } } },
          _count: { select: { staff: true } }
        }
      });
      res.json({ status: 'ok', role: mapOrgRole({ ...loaded, staff: new Array(loaded._count?.staff || 0) }) });
    } catch (err: any) {
      if (String(err?.code) === 'ROLE_NOT_FOUND') {
        return res.status(404).json({ error: 'Role not found', errorKey: 'err_role_not_found' });
      }
      if (String(err?.code) === 'P2002') {
        return res.status(400).json({ error: 'Role name already exists.', errorKey: 'toast_role_exists' });
      }
      res.status(500).json({ error: err.message });
    }
  }

  static async deleteOrgRole(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const { id } = req.params;
      if (!sellerId) {
        return res.status(400).json({ error: 'Organization ID not found', errorKey: 'err_org_required' });
      }

      const assigned = await prisma.sellerStaff.count({
        where: { sellerRoleId: id, sellerId }
      });
      if (assigned > 0) {
        return res.status(400).json({ error: 'Role is assigned to admins. Reassign them first.', errorKey: 'err_role_assigned' });
      }

      await (prisma as any).rolePermission.deleteMany({ where: { roleId: id } });
      const result = await (prisma as any).sellerRole.deleteMany({
        where: { id, sellerId }
      });
      if (!result?.count) {
        return res.status(404).json({ error: 'Role not found', errorKey: 'err_role_not_found' });
      }
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async listPermissionSuggestions(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      if (!sellerId) {
        return res.status(400).json({ error: 'Organization ID not found', errorKey: 'err_org_required' });
      }

      // Static catalog is enough for the UI matrix — skip Neon round-trip for speed.
      // Optionally merge used keys when ?includeUsed=1
      const includeUsed = String(req.query.includeUsed || '') === '1';
      let usedKeys: string[] = [];
      if (includeUsed) {
        const used = await (prisma as any).permission.findMany({
          where: { sellerId },
          select: { key: true },
          orderBy: { key: 'asc' }
        });
        usedKeys = used.map((p: any) => p.key as string);
      }
      const suggested = Array.from(new Set([...PERMISSION_SUGGESTIONS, ...usedKeys])).sort();

      res.json({
        suggestions: suggested,
        used: usedKeys
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async listOrders(req: Request, res: Response) {
    try {
      const sellerId = tenantOrThrow(req, res);
      if (!sellerId) return;
      await ensureOrganizationFolderSettings(sellerId);
      const page = parsePositiveInt(req.query.page, 1);
      const pageSize = Math.min(parsePositiveInt(req.query.pageSize, 10), 100);
      const status = String(req.query.status || '').trim();
      const search = String(req.query.search || '').trim();
      const sortByRaw = String(req.query.sortBy || '').trim();
      const sortDirRaw = String(req.query.sortDir || '').trim().toLowerCase();
      const sortDir = sortDirRaw === 'asc' ? 'asc' : 'desc';
      const isGridQuery = !!(req.query.page || req.query.pageSize || req.query.status || req.query.search || req.query.sortBy || req.query.sortDir);

      const allowedSortColumns = new Set(['createdAt', 'totalUsd', 'codAmountIqd', 'customerName', 'status']);
      const sortBy = allowedSortColumns.has(sortByRaw) ? sortByRaw : 'createdAt';

      const where: any = { sellerId };
      const validOrderStatuses = new Set(Object.values(OrderStatus));
      if (status && status !== 'ALL' && validOrderStatuses.has(status as OrderStatus)) {
        where.status = status;
      }
      if (search) {
        where.OR = [
          { customerName: { contains: search, mode: 'insensitive' } },
          { phone: { contains: search, mode: 'insensitive' } },
          { governorate: { contains: search, mode: 'insensitive' } },
          { district: { contains: search, mode: 'insensitive' } }
        ];
      }

      const maskPhone = (raw: unknown) => {
        const d = String(raw || '').replace(/\D/g, '');
        if (d.length < 6) return '••••';
        return `${d.slice(0, 3)}••••${d.slice(-2)}`;
      };
      const sanitizeOrder = (o: any) => ({
        ...o,
        phone: maskPhone(o.phone),
        landmark: '',
        landmarkMasked: true
      });

      if (!isGridQuery) {
        const orders = await (prisma as any).order.findMany({ where });
        return res.json((orders as any[]).map(sanitizeOrder));
      }

      const [items, total] = await Promise.all([
        (prisma as any).order.findMany({
          where,
          orderBy: { [sortBy]: sortDir },
          skip: (page - 1) * pageSize,
          take: pageSize
        }),
        (prisma as any).order.count({ where })
      ]);

      return res.json({
        items: (items as any[]).map(sanitizeOrder),
        total,
        page,
        pageSize,
        totalPages: Math.max(1, Math.ceil(total / pageSize))
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async createOrder(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const {
        customerName,
        phone,
        governorate,
        district,
        landmark,
        parcelsCount,
        totalUsd,
        totalIqd,
        totalDisplay,
        displayCurrency,
        items,
        vip
      } = req.body;

      const parsedCoords = parseOptionalCoords(req.body);
      if (!parsedCoords.ok) {
        return res.status(400).json({ error: parsedCoords.error, errorKey: 'err_invalid_coords' });
      }
      const { latitude, longitude } = parsedCoords.coords;

      const rateDetails = await resolveUsdToIqdRate(sellerId);
      const exchangeRate = Number(rateDetails.usdToIqd || rateDetails.rate) || 1475;

      // Canonical storage: IQD. Accept display amount (USD/EUR/IQD) or legacy totalUsd.
      let codAmountIqd = Number(totalIqd);
      if (!Number.isFinite(codAmountIqd) || codAmountIqd <= 0) {
        const disp = Number(totalDisplay);
        const cur = String(displayCurrency || 'IQD').toUpperCase();
        if (Number.isFinite(disp) && disp > 0) {
          if (cur === 'IQD') codAmountIqd = disp;
          else if (cur === 'USD') codAmountIqd = disp * exchangeRate;
          else if (cur === 'EUR') {
            // EUR≈USD for NRX preview when no EUR rate (same as LaniMoney fallback)
            const eurPerUsd = Number(rateDetails?.rates?.EUR) || 1;
            codAmountIqd = (disp / (eurPerUsd > 0 ? eurPerUsd : 1)) * exchangeRate;
          } else codAmountIqd = disp * exchangeRate;
        } else {
          codAmountIqd = Number(totalUsd) * exchangeRate;
        }
      }
      if (!Number.isFinite(codAmountIqd) || codAmountIqd < 0) {
        return res.status(400).json({ error: 'Invalid order total', errorKey: 'err_order_total' });
      }

      const totalUsdStored = exchangeRate > 0 ? codAmountIqd / exchangeRate : Number(totalUsd) || 0;

      let lines = Array.isArray(items) ? items : [];
      lines = lines
        .map((row: any) => ({
          productId: String(row?.productId || '').trim() || null,
          name: String(row?.name || '').trim(),
          qty: Math.max(1, Number(row?.qty) || 1),
          unitIqd: Number(row?.unitIqd) || 0
        }))
        .filter((row: any) => row.name || row.productId);

      const qtyFromLines = lines.reduce((sum: number, row: any) => sum + row.qty, 0);
      const parcels = qtyFromLines > 0
        ? qtyFromLines
        : Math.max(1, Number(parcelsCount) || 1);

      const order = await (prisma as any).order.create({
        data: {
          status: OrderStatus.PENDING,
          customerName,
          phone: String(phone || '').replace(/\D/g, ''),
          governorate,
          district,
          landmark: landmark || '',
          latitude,
          longitude,
          parcelsCount: parcels,
          totalUsd: totalUsdStored,
          exchangeRate,
          codAmountIqd,
          vip: false,
          sellerId,
          paymentMeta: lines.length ? { items: lines, displayCurrency: displayCurrency || 'IQD' } : undefined
        } as any
      });
      const { publishLive } = await import('../services/liveBus.js');
      publishLive({ type: 'orders', sellerId, payload: { action: 'create', id: order.id } });
      try {
        const { notifySellerStaff } = await import('../services/sellerPush.js');
        void notifySellerStaff({
          sellerId,
          type: 'order_new',
          payload: { orderId: order.id, action: 'create' }
        });
      } catch {
        /* push is best-effort */
      }
      res.json({ status: 'ok', order });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async getOrder(req: Request, res: Response) {
    try {
      const sellerId = tenantOrThrow(req, res);
      if (!sellerId) return;
      const { id } = req.params;
      const order = await (prisma as any).order.findFirst({
        where: { id, sellerId }
      });
      if (!order) {
        return res.status(404).json({
          error: 'Order not found for your organization.',
          errorKey: 'err_order_not_found_org'
        });
      }
      const d = String(order.phone || '').replace(/\D/g, '');
      const phone =
        d.length < 6 ? '••••' : `${d.slice(0, 3)}••••${d.slice(-2)}`;
      return res.json({
        ...order,
        phone,
        landmark: '',
        landmarkMasked: true
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async deleteOrder(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const { id } = req.params;
      const { decideOrderDelete, linesForOrderDelete } = await import(
        '../services/payments/orderDelete.js'
      );
      const { releaseStock } = await import('../services/payments/stock.js');

      const outcome = await prisma.$transaction(async (tx) => {
        const fresh = await (tx as any).order.findFirst({
          where: { id, sellerId },
          include: { lines: true, settlement: true }
        });
        if (!fresh) return { code: 'missing' as const };
        const decision = decideOrderDelete({
          paymentStatus: fresh.paymentStatus,
          paymentMethod: fresh.paymentMethod,
          hasSettlement: Boolean(fresh.settlement),
          lines: linesForOrderDelete(fresh)
        });
        if (decision.action === 'refuse') return { code: 'blocked' as const };
        await (tx as any).order.delete({ where: { id: fresh.id } });
        return { code: 'deleted' as const, release: decision.release };
      });

      if (outcome.code === 'missing') {
        return res.status(404).json({
          error: 'Order not found for your organization.',
          errorKey: 'err_order_not_found_org'
        });
      }
      if (outcome.code === 'blocked') {
        return res.status(409).json({
          error: 'This order has a payment record. Cancel it instead of deleting it.',
          errorKey: 'err_order_delete_blocked'
        });
      }
      if (outcome.release.length) {
        await releaseStock(outcome.release);
      }
      const { publishLive } = await import('../services/liveBus.js');
      publishLive({ type: 'orders', sellerId, payload: { action: 'delete', id } });
      res.json({ status: 'ok' });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  /** Seller advances order status + optional courier tracking code. */
  static async updateOrderStatus(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const { id } = req.params;
      const status = String(req.body?.status || '').trim().toUpperCase();
      const note = String(req.body?.note || '').trim().slice(0, 240);
      const trackingCode = String(req.body?.trackingCode || '').trim().slice(0, 80);

      const { ALLOWED_SELLER_STATUSES, appendTimeline } = await import(
        '../services/orderTracking.js'
      );
      if (!ALLOWED_SELLER_STATUSES.has(status)) {
        return res.status(400).json({ error: 'Invalid order status.', errorKey: 'err_invalid_order_status' });
      }

      const order = await (prisma as any).order.findFirst({
        where: { id, sellerId }
      });
      if (!order) {
        return res.status(404).json({ error: 'Order not found for your organization.', errorKey: 'err_order_not_found_org' });
      }

      const meta = (order.paymentMeta as any) || {};
      if (status === 'FAILED' || status === 'RETURNED') {
        const { refundPaidWalletOrder } = await import('../services/laniBank.js');
        const refunded = await refundPaidWalletOrder(order);
        if (!refunded.ok) {
          return res.status(500).json({ error: 'Wallet refund failed.', errorKey: 'err_wallet_refund' });
        }
      }
      const prevStatus = String(order.status || '').toUpperCase();
      const method = String(order.paymentMethod || 'COD').toUpperCase();
      const updated = await (prisma as any).order.update({
        where: { id },
        data: {
          status,
          paymentMeta: appendTimeline(meta, status, {
            by: 'seller',
            note: note || null,
            trackingCode: trackingCode || null
          })
        }
      });

      if (status === 'FAILED' || status === 'RETURNED') {
        try {
          const { applyOrderStockClose } = await import('../services/payments/stock.js');
          await applyOrderStockClose(id);
        } catch (err) {
          console.error('[orderStatus] stock close failed', id, (err as any)?.message || err);
        }
      }
      if (method === 'COD' && prevStatus !== status) {
        const { finalizeStock, deductOnHandStock, releaseStock } = await import(
          '../services/payments/stock.js'
        );
        const { stockLinesFromMeta, codStockHeld } = await import('../services/payments/stockMeta.js');
        const heldLines = stockLinesFromMeta(meta);
        if (status === 'DELIVERED' && prevStatus !== 'DELIVERED' && heldLines.length) {
          if (codStockHeld(meta)) await finalizeStock(heldLines);
          else await deductOnHandStock(heldLines);
        } else if (
          status === 'FAILED' &&
          prevStatus !== 'DELIVERED' &&
          codStockHeld(meta) &&
          heldLines.length
        ) {
          await releaseStock(heldLines);
        }
      }

      const { publishLive } = await import('../services/liveBus.js');
      publishLive({
        type: 'orders',
        sellerId,
        payload: { action: 'status', id, status }
      });

      const { notifyBuyerOrderUpdate } = await import('../services/buyerPush.js');
      void notifyBuyerOrderUpdate({
        buyerId: updated.buyerId,
        orderId: id,
        status
      });

      if (sellerId) {
        const { notifySellerStaff } = await import('../services/sellerPush.js');
        void notifySellerStaff({
          sellerId,
          type: status === 'DELIVERED' ? 'order_status' : 'order_status',
          payload: { orderId: id, status, action: 'status' }
        });
        if (status === 'DELIVERED') {
          try {
            const method = String(updated.paymentMethod || 'COD').toUpperCase();
            const gross = Number(updated.codAmountIqd || 0);
            if (method === 'COD') {
              // COD cash collected at delivery → capture into escrow, then releasable.
              const { captureOrderPayment, markSettlementReleasableOnDelivered } =
                await import('../services/settlement/capture.js');
              await captureOrderPayment({
                orderId: id,
                sellerId,
                grossIqd: gross,
                paymentMethod: 'COD',
                captureKind: 'COD'
              });
              await markSettlementReleasableOnDelivered(id);
            } else if (String(updated.paymentStatus || '').toUpperCase() === 'PAID') {
              const { markSettlementReleasableOnDelivered } =
                await import('../services/settlement/capture.js');
              await markSettlementReleasableOnDelivered(id);
            }
          } catch (err) {
            console.error('[orderStatus] settlement on DELIVERED failed', id, (err as any)?.message || err);
          }
        }
        if (status === 'RETURNED' || status === 'FAILED' || status === 'CANCELLED') {
          try {
            const { cancelOrRefundSettlement } = await import('../services/settlement/release.js');
            await cancelOrRefundSettlement(
              id,
              status === 'RETURNED' ? 'REFUNDED' : 'CANCELLED'
            );
          } catch {
            /* optional */
          }
        }
      }

      res.json({ status: 'ok', order: updated });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to update order status.' });
    }
  }

  static async listCoupons(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const items = await (prisma as any).coupon.findMany({
        where: { sellerId },
        orderBy: { createdAt: 'desc' },
        take: 100
      });
      res.json({ items });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to list coupons.' });
    }
  }

  static async createCoupon(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      if (!sellerId) return res.status(400).json({ error: 'Seller required.', errorKey: 'err_seller_required' });
      const code = String(req.body?.code || '')
        .trim()
        .toUpperCase()
        .replace(/\s+/g, '');
      const type = String(req.body?.type || 'PERCENT').toUpperCase() === 'FIXED_IQD'
        ? 'FIXED_IQD'
        : 'PERCENT';
      const value = Math.max(0, Math.round(Number(req.body?.value) || 0));
      if (code.length < 2 || value <= 0) {
        return res.status(400).json({ error: 'code and value required.', errorKey: 'err_code_value_required' });
      }
      if (type === 'PERCENT' && value > 100) {
        return res.status(400).json({ error: 'Percent max is 100.', errorKey: 'err_percent_max' });
      }
      const coupon = await (prisma as any).coupon.create({
        data: {
          sellerId,
          code,
          type,
          value,
          minOrderIqd: Math.max(0, Math.round(Number(req.body?.minOrderIqd) || 0)),
          maxUses: req.body?.maxUses != null ? Math.max(1, Math.round(Number(req.body.maxUses))) : null,
          startsAt: req.body?.startsAt ? new Date(req.body.startsAt) : null,
          endsAt: req.body?.endsAt ? new Date(req.body.endsAt) : null,
          isActive: req.body?.isActive !== false
        }
      });
      res.json({ status: 'ok', coupon });
    } catch (err: any) {
      if (String(err?.code) === 'P2002') {
        return res.status(409).json({ error: 'Coupon code already exists.', errorKey: 'err_coupon_code_exists' });
      }
      res.status(500).json({ error: err.message || 'Failed to create coupon.' });
    }
  }

  static async updateCoupon(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const { id } = req.params;
      const existing = await (prisma as any).coupon.findFirst({ where: { id, sellerId } });
      if (!existing) return res.status(404).json({ error: 'Coupon not found.', errorKey: 'err_coupon_not_found' });
      const data: any = {};
      if (req.body?.code != null) {
        data.code = String(req.body.code).trim().toUpperCase().replace(/\s+/g, '');
      }
      if (req.body?.type != null) {
        data.type = String(req.body.type).toUpperCase() === 'FIXED_IQD' ? 'FIXED_IQD' : 'PERCENT';
      }
      if (req.body?.value != null) {
        data.value = Math.max(0, Math.round(Number(req.body.value) || 0));
        if (data.type === 'PERCENT' || (!data.type && existing.type === 'PERCENT')) {
          const t = data.type || existing.type;
          if (t === 'PERCENT' && data.value > 100) {
            return res.status(400).json({ error: 'Percent max is 100.', errorKey: 'err_percent_max' });
          }
        }
      }
      if (req.body?.isActive != null) data.isActive = Boolean(req.body.isActive);
      if (req.body?.maxUses !== undefined) {
        data.maxUses = req.body.maxUses == null || req.body.maxUses === ''
          ? null
          : Math.max(1, Math.round(Number(req.body.maxUses)));
      }
      if (req.body?.minOrderIqd != null) {
        data.minOrderIqd = Math.max(0, Math.round(Number(req.body.minOrderIqd)));
      }
      if (req.body?.endsAt !== undefined) {
        data.endsAt = req.body.endsAt ? new Date(req.body.endsAt) : null;
      }
      const coupon = await (prisma as any).coupon.update({ where: { id }, data });
      res.json({ status: 'ok', coupon });
    } catch (err: any) {
      res.status(500).json({ error: err.message || 'Failed to update coupon.' });
    }
  }

  static async getSettings(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const cacheKey = String(sellerId || 'global');
      const cached = settingsResponseCache.get(cacheKey);
      if (cached && cached.expiresAt > Date.now()) {
        return res.json(cached.payload);
      }

      const orgPrefix = sellerId ? `seller:${sellerId}:` : null;

      // Two simple queries avoid Neon pooler quirks with complex OR + startsWith.
      const [globalRows, orgRows] = await Promise.all([
        prisma.setting.findMany({
          where: { key: { in: TENANT_SETTING_KEYS } }
        }),
        orgPrefix
          ? prisma.setting.findMany({
            where: { key: { startsWith: orgPrefix } }
          })
          : Promise.resolve([])
      ]);

      const byKey = new Map<string, any>();
      for (const row of globalRows) {
        if (TENANT_SETTING_KEYS.includes(row.key)) byKey.set(row.key, row);
      }
      if (orgPrefix) {
        for (const row of orgRows) {
          const shortKey = row.key.slice(orgPrefix.length);
          // Prefer org-scoped values; skip folder:* metadata in tenant settings UI
          if (shortKey.startsWith('folder:')) continue;
          byKey.set(shortKey, row);
        }
      }

      const origin = `${String(req.headers['x-forwarded-proto'] || req.protocol || 'https').split(',')[0].trim()}://${String(req.headers['x-forwarded-host'] || req.headers.host || '').split(',')[0].trim()}`;
      const payload = Array.from(byKey.entries()).map(([key, row]) => {
        let value = row.value;
        if ((key === 'companyLogo' || key === 'idCardFront' || key === 'idCardBack') && value) {
          value = signMediaAbsoluteUrl(String(value), origin) || value;
        }
        return {
          key,
          value,
          updatedAt: row.updatedAt
        };
      });
      settingsResponseCache.set(cacheKey, { expiresAt: Date.now() + SETTINGS_CACHE_TTL_MS, payload });
      res.json(payload);
    } catch (err: any) {
      console.error('getSettings failed:', err?.message || err);
      res.status(500).json({ error: err.message });
    }
  }

  static async updateSettings(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const data = { ...req.body };

      // Sellers cannot edit wallet balances or payment merchant credentials
      // (customers pay platform Staff; credentials live in server env).
      delete data.walletFibBalance;
      delete data.walletFastPayBalance;
      delete data.walletZainBalance;
      delete data.walletQiBalance;
      delete data.walletAsiaPayBalance;
      delete data.walletFibConnected;
      delete data.walletFastPayConnected;
      delete data.walletZainConnected;
      delete data.walletQiConnected;
      delete data.walletAsiaPayConnected;
      delete data.walletFibAccountId;
      delete data.walletFastPayAccountId;
      delete data.walletZainAccountId;
      delete data.walletQiAccountId;
      delete data.walletAsiaPayAccountId;
      delete data.walletFibApiKey;
      delete data.walletFastPayApiKey;
      delete data.walletZainApiKey;
      delete data.walletQiApiKey;
      delete data.walletAsiaPayApiKey;

      // Enabling/disabling 2FA must go through Account OTP confirmation — never settings toggle alone.
      if (Object.prototype.hasOwnProperty.call(data, 'sys2FA')) {
        return res.status(400).json({
          error: 'Change 2FA from Account with SMS code confirmation.',
          errorKey: 'err_enable_2fa_account'
        });
      }

      // Website icon is platform-fixed (/favicon.png) — ignore client uploads.
      if (Object.prototype.hasOwnProperty.call(data, 'sysFavicon')) {
        delete data.sysFavicon;
      }

      // Store brand logo (distinct from staff avatarUrl on SellerStaff).
      if (Object.prototype.hasOwnProperty.call(data, 'companyLogo') && sellerId) {
        const raw = String(data.companyLogo || '').trim();
        if (!raw) {
          return res.status(400).json({
            error: 'Store logo is required.',
            errorKey: 'err_store_logo_required'
          });
        } else if (raw.startsWith('data:image/')) {
          const saved = await persistUploadedImage(raw, 'brand', 'store-logo', sellerId);
          if (!saved) {
            return res.status(400).json({
              error: 'Could not save store logo.',
              errorKey: 'err_store_logo_save'
            });
          }
          data.companyLogo = saved;
        } else {
          // Keep existing path / signed URL → normalize to uploads path when possible.
          const uploadPath = normalizeUploadPath(raw);
          data.companyLogo = uploadPath || raw.slice(0, 500);
        }
      }

      // ID card photos moved to private KYC docs — refuse dual-write via settings.
      if (
        Object.prototype.hasOwnProperty.call(data, 'idCardFront') ||
        Object.prototype.hasOwnProperty.call(data, 'idCardBack')
      ) {
        return res.status(400).json({
          error: 'Upload ID photos via Seller KYC (/api/seller/kyc/documents), not settings.',
          errorKey: 'err_kyc_use_documents_api'
        });
      }

      let skuReprefix: { updated: number; prefix: string } | null = null;
      if (Object.prototype.hasOwnProperty.call(data, 'productIdPrefix') && sellerId) {
        data.productIdPrefix = normalizeProductIdPrefix(data.productIdPrefix);
        skuReprefix = await ensureSellerSkuPrefix(sellerId, data.productIdPrefix);
      }

      const upserts = Object.keys(data)
        .filter((key) => TENANT_SETTING_KEYS.includes(key))
        .map(key =>
          prisma.setting.upsert({
            where: { key: scopedSettingKey(sellerId, key) },
            update: { value: String(data[key]) },
            create: {
              key: scopedSettingKey(sellerId, key),
              value: String(data[key])
            }
          })
        );

      await prisma.$transaction(upserts);
      invalidateSettingsCache(sellerId);
      res.json({
        status: 'ok',
        ...(skuReprefix
          ? { productIdPrefix: skuReprefix.prefix, skusReprefixed: skuReprefix.updated }
          : {})
      });
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async getLiveExchangeRate(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      const city = String(req.query.city || '').trim() || null;
      const currency = String(req.query.currency || '').trim() || null;
      const fresh = String(req.query.fresh || '') === '1' || String(req.query.fresh || '').toLowerCase() === 'true';

      if (city && currency) {
        try {
          const payload = await fetchNrxRate(city, currency, { fresh });
          const rate = Number(payload?.rate);
          const usdToIqd = Number(payload?.usdToIqd);

          if (!Number.isFinite(rate) || rate <= 0 || !Number.isFinite(usdToIqd) || usdToIqd <= 0) {
            throw new Error('NRX returned invalid IQD rate');
          }

          return res.json({
            city: payload.city,
            currency: payload.currency,
            usdToIqd,
            rate,
            rates: payload.rates || null,
            source: payload.source,
            updatedAt: payload.updatedAt,
            cached: !fresh
          });
        } catch (err: any) {
          // Do not re-call NRX via resolveUsdToIqdRate — that doubles hang risk and can 502 the proxy.
          console.warn(`Failed to fetch rate for ${city}/${currency}:`, err.message);
          const resolved = buildFallbackRate(city, currency);
          return res.json({
            city: resolved.city,
            currency: resolved.currency,
            usdToIqd: resolved.usdToIqd,
            rate: resolved.rate,
            rates: resolved.rates || null,
            source: resolved.source,
            updatedAt: resolved.updatedAt
          });
        }
      }

      const resolved = await resolveUsdToIqdRate(sellerId);
      return res.json({
        city: resolved.city,
        currency: resolved.currency,
        usdToIqd: resolved.usdToIqd,
        rate: resolved.rate,
        rates: resolved.rates || null,
        source: resolved.source,
        updatedAt: resolved.updatedAt
      });
    } catch (err: any) {
      console.error('getLiveExchangeRate error:', err);
      res.status(500).json({ error: err.message || 'Failed to fetch exchange rate' });
    }
  }

  // Categories Boards — platform-owned tree (read-only for suppliers).
  // Product isolation: never return other sellers' products; optional counts are own-tenant only.
  static async listCategories(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      if (!sellerId) {
        return res.status(400).json({ error: 'Organization ID not found', errorKey: 'err_org_required' });
      }

      await ensureOrganizationFolderSettings(sellerId);
      const { ensurePlatformTaxonomy, listPlatformCategories, filterCategoriesWithProducts } =
        await import('../services/categoryTaxonomy.js');
      await ensurePlatformTaxonomy();
      const categories = await listPlatformCategories();

      const withCounts =
        String(req.query.withProductCounts || '') === '1' ||
        String(req.query.withProductCounts || '').toLowerCase() === 'true';

      // Isolation: counts only include this seller's products.
      let rows = categories;
      if (withCounts) {
        const visible = await filterCategoriesWithProducts(sellerId, categories);
        const visibleIds = new Set(visible.map((c: any) => c.id));
        rows = categories.map((c: any) => ({
          ...c,
          hasOwnProducts: visibleIds.has(c.id)
        }));
      }

      const asTree =
        String(req.query.tree || '') === '1' ||
        String(req.query.tree || '').toLowerCase() === 'true';
      if (asTree) {
        return res.json(buildCategoryTree(rows));
      }
      res.json(rows.map((c: any) => ({
        ...mapCategoryPublic(c),
        ...(withCounts ? { hasOwnProducts: Boolean(c.hasOwnProducts) } : {})
      })));
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async createCategory(_req: Request, res: Response) {
    return res.status(403).json({
      error: 'Categories are managed by the platform. Contact Lani to add or edit categories.',
      errorKey: 'err_categories_platform_only'
    });
  }

  static async updateCategory(_req: Request, res: Response) {
    return res.status(403).json({
      error: 'Categories are managed by the platform. Contact Lani to add or edit categories.',
      errorKey: 'err_categories_platform_only'
    });
  }

  static async deleteCategory(_req: Request, res: Response) {
    return res.status(403).json({
      error: 'Categories are managed by the platform. Contact Lani to add or edit categories.',
      errorKey: 'err_categories_platform_only'
    });
  }

  static async seedStandardCategories(_req: Request, res: Response) {
    return res.status(403).json({
      error: 'Categories are managed by the platform.',
      errorKey: 'err_categories_platform_only'
    });
  }

  static async listCategoryAttributes(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      if (!sellerId) {
        return res.status(400).json({ error: 'Organization ID not found', errorKey: 'err_org_required' });
      }
      // Isolation: attribute definitions are platform-owned; no product rows returned.
      const categoryId = String(req.params.id || '').trim();
      const { platformCategoryWhere, mapAttributePublic } = await import(
        '../services/categoryTaxonomy.js'
      );
      const category = await (prisma as any).category.findFirst({
        where: { id: categoryId, ...platformCategoryWhere },
        select: { id: true, isLeaf: true }
      });
      if (!category) {
        return res.status(404).json({ error: 'Category not found.', errorKey: 'err_category_not_found' });
      }
      const attrs = await (prisma as any).categoryAttribute.findMany({
        where: { categoryId },
        orderBy: [{ sortOrder: 'asc' }, { createdAt: 'asc' }]
      });
      res.json(attrs.map(mapAttributePublic));
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async createCategoryAttribute(_req: Request, res: Response) {
    return res.status(403).json({
      error: 'Category attributes are managed by the platform.',
      errorKey: 'err_categories_platform_only'
    });
  }

  static async updateCategoryAttribute(_req: Request, res: Response) {
    return res.status(403).json({
      error: 'Category attributes are managed by the platform.',
      errorKey: 'err_categories_platform_only'
    });
  }

  static async deleteCategoryAttribute(_req: Request, res: Response) {
    return res.status(403).json({
      error: 'Category attributes are managed by the platform.',
      errorKey: 'err_categories_platform_only'
    });
  }

  // Telemetry Logs
  static async listLogs(req: Request, res: Response) {
    try {
      const sellerId = requireTenantSellerId(req);
      const limitRaw = Number(req.query.limit || 35);
      const take = Number.isFinite(limitRaw) ? Math.min(Math.max(limitRaw, 1), 50) : 35;
      const logs = await prisma.auditLog.findMany({
        where: {
          sellerStaff: {
            sellerId
          }
        },
        orderBy: { timestamp: 'desc' },
        take,
        select: {
          id: true,
          action: true,
          timestamp: true,
          metadata: true,
          ipAddress: true,
          sellerStaff: {
            select: {
              name: true,
              email: true
            }
          }
        }
      });

      const enriched = await Promise.all(logs.map(async (row) => {
        const meta = (row.metadata || {}) as Record<string, unknown>;
        let location = locationFromMeta(meta);
        let country = String(meta.country || '');
        let city = String(meta.city || '');
        if (!location && row.ipAddress) {
          const geo = await lookupIp(row.ipAddress);
          location = geo.label;
          country = geo.country;
          city = geo.city;
        }
        return {
          ...row,
          location: location || null,
          country: country || null,
          city: city || null
        };
      }));

      res.json(enriched);
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }

  static async getOrganizationFolders(req: Request, res: Response) {
    try {
      const sellerId = (req as any).user?.sellerId || null;
      if (!sellerId) {
        return res.status(400).json({ error: 'Organization ID not found', errorKey: 'err_org_required' });
      }

      await ensureOrganizationFolderSettings(sellerId);

      const rows = await prisma.setting.findMany({
        where: {
          key: { startsWith: `seller:${sellerId}:folder:` }
        },
        orderBy: { key: 'asc' }
      });

      const folders = rows.map((row) => ({
        type: row.key.split(':').pop(),
        path: row.value
      }));

      res.json(folders);
    } catch (err: any) {
      res.status(500).json({ error: err.message });
    }
  }
}
