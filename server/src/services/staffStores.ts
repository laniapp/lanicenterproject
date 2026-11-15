import crypto from 'crypto';
import fs from 'fs';
import path from 'path';
import bcrypt from 'bcryptjs';
import { prisma } from '../db.js';
import { defaultStoreLogoUrl } from '../utils/storeLogo.js';

export type StoreRole = 'OWNER' | 'CO_OWNER' | 'STAFF';

const HOUSE_NAME = 'Lani Center';
const HOUSE_PEOPLE: { email: string; name: string; storeRole: StoreRole; phone?: string }[] = [
  { email: 'shankarmardan2@gmail.com', name: 'Shankar Mardan', storeRole: 'OWNER' },
  {
    email: 'rand.bahadinpsn@gmail.com',
    name: 'Rand Bahadin',
    storeRole: 'CO_OWNER',
    phone: '9647711095000',
  },
];

export function parseStoreRole(raw: unknown): StoreRole {
  const s = String(raw || '').trim().toUpperCase();
  if (s === 'OWNER' || s === 'CO_OWNER' || s === 'STAFF') return s;
  return 'STAFF';
}

export function rankForStoreRole(role: StoreRole): 'SUPER_ADMIN' | 'ADMIN' {
  return role === 'STAFF' ? 'ADMIN' : 'SUPER_ADMIN';
}

export type StaffStoreRow = {
  sellerId: string;
  name: string;
  storeRole: string;
  active: boolean;
};

export async function listStaffStores(
  staffId: string,
  activeSellerId: string | null
): Promise<StaffStoreRow[]> {
  const rows = await prisma.sellerStaffStore.findMany({
    where: { sellerStaffId: staffId },
    include: { seller: { select: { name: true } } },
    orderBy: { createdAt: 'asc' },
  });
  return rows.map((row) => ({
    sellerId: row.sellerId,
    name: row.seller.name,
    storeRole: row.storeRole,
    active: row.sellerId === activeSellerId,
  }));
}

export async function ensureStaffStore(staffId: string, sellerId: string, storeRole: StoreRole) {
  await prisma.sellerStaffStore.upsert({
    where: { sellerStaffId_sellerId: { sellerStaffId: staffId, sellerId } },
    create: { sellerStaffId: staffId, sellerId, storeRole },
    update: { storeRole },
  });
}

export async function applyActiveStore(staffId: string, sellerId: string) {
  const row = await prisma.sellerStaffStore.findUnique({
    where: { sellerStaffId_sellerId: { sellerStaffId: staffId, sellerId } },
  });
  if (!row) return null;
  const storeRole = parseStoreRole(row.storeRole);
  const role = rankForStoreRole(storeRole);
  let sellerRoleId: string | null = null;
  if (role === 'SUPER_ADMIN') {
    const name = storeRole === 'CO_OWNER' ? 'Co-owner' : 'Owner';
    const existing = await prisma.sellerRole.findFirst({
      where: { sellerId, fullAccess: true },
      select: { id: true },
    });
    if (existing) {
      sellerRoleId = existing.id;
    } else {
      const named = await prisma.sellerRole.findFirst({
        where: { sellerId, name },
        select: { id: true },
      });
      if (named) {
        await prisma.sellerRole.update({ where: { id: named.id }, data: { fullAccess: true } });
        sellerRoleId = named.id;
      } else {
        const created = await prisma.sellerRole.create({
          data: { sellerId, name, fullAccess: true },
          select: { id: true },
        });
        sellerRoleId = created.id;
      }
    }
  }
  return prisma.sellerStaff.update({
    where: { id: staffId },
    data: { sellerId, role, sellerRoleId },
  });
}

export async function backfillStaffStores() {
  const staff = await prisma.sellerStaff.findMany({
    where: { sellerId: { not: null } },
    select: { id: true, sellerId: true, role: true },
  });
  for (const row of staff) {
    if (!row.sellerId) continue;
    const existing = await prisma.sellerStaffStore.findUnique({
      where: { sellerStaffId_sellerId: { sellerStaffId: row.id, sellerId: row.sellerId } },
      select: { id: true },
    });
    if (existing) continue;
    await prisma.sellerStaffStore.create({
      data: {
        sellerStaffId: row.id,
        sellerId: row.sellerId,
        storeRole: row.role === 'SUPER_ADMIN' ? 'OWNER' : 'STAFF',
      },
    });
  }
}

async function putSetting(sellerId: string, shortKey: string, value: string) {
  const key = `seller:${sellerId}:${shortKey}`;
  await prisma.setting.upsert({
    where: { key },
    update: { value },
    create: { key, value },
  });
}

async function freePhone(phone: string | null | undefined, exceptStaffId?: string) {
  const value = String(phone || '').trim();
  if (!value) return null;
  const taken = await prisma.sellerStaff.findFirst({
    where: {
      phoneNumber: value,
      ...(exceptStaffId ? { NOT: { id: exceptStaffId } } : {}),
    },
    select: { id: true },
  });
  return taken ? null : value;
}

async function firstFreePhone(candidates: Array<string | null | undefined>, exceptStaffId?: string) {
  for (const candidate of candidates) {
    const phone = await freePhone(candidate, exceptStaffId);
    if (phone) return phone;
  }
  return null;
}

function freshPassword() {
  const alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';
  const bytes = crypto.randomBytes(18);
  let out = '';
  for (const byte of bytes) out += alphabet[byte % alphabet.length];
  return out;
}

function rememberLogin(email: string, password: string) {
  const dir = '/opt/lanicenter/server/secrets';
  if (!fs.existsSync(dir)) return false;
  const file = path.join(dir, 'lani-center-supplier-logins.txt');
  fs.appendFileSync(file, `${new Date().toISOString()} ${email} ${password}\n`, { mode: 0o600 });
  try {
    fs.chmodSync(file, 0o600);
  } catch {
    /* the directory may already be locked down */
  }
  return true;
}

/** Verified Lani Center supplier store. Owner and co-owner keep their own passwords when one already exists. */
export async function ensureLaniCenterStore() {
  await backfillStaffStores();
  const lookedUp = await Promise.all(
    HOUSE_PEOPLE.map((person) =>
      process.env.LANI_SIDE === 'work' ? person : { ...person, phone: undefined }
    ).map(async (person) => {
      const staff = await prisma.sellerStaff.findUnique({ where: { email: person.email } });
      const buyer = await prisma.buyer.findFirst({
        where: { email: { equals: person.email, mode: 'insensitive' } },
        select: {
          passwordHash: true,
          phone: true,
          phoneVerified: true,
          name: true,
          avatarUrl: true,
        },
      });
      const operator = await prisma.platformOperator.findUnique({
        where: { email: person.email },
        select: { passwordHash: true, name: true, phone: true },
      });
      return { ...person, staff, buyer, operator };
    })
  );

  let seller = await prisma.seller.findUnique({ where: { name: HOUSE_NAME } });
  if (!seller) {
    const named = await prisma.seller.findFirst({
      where: { name: { equals: HOUSE_NAME, mode: 'insensitive' } },
    });
    seller = named;
  }
  const phone =
    lookedUp
      .map((row) => row.staff?.phoneNumber || row.phone || row.buyer?.phone || row.operator?.phone)
      .find((value) => value) ||
    seller?.phone ||
    '';
  if (!seller && !phone) {
    console.warn('[lani-center] skipped, no phone on the owner accounts');
    return;
  }
  if (!seller) {
    seller = await prisma.seller.create({
      data: {
        name: HOUSE_NAME,
        phone,
        businessType: 'JWMLA_SELLER',
        isActive: true,
        dataLane: 'PUBLIC',
        verificationStatus: 'APPROVED',
        verifiedAt: new Date(),
      },
    });
  } else if (seller.verificationStatus !== 'APPROVED' || !seller.isActive || seller.suspendedAt) {
    seller = await prisma.seller.update({
      where: { id: seller.id },
      data: {
        isActive: true,
        suspendedAt: null,
        suspendedReason: null,
        verificationStatus: 'APPROVED',
        verifiedAt: seller.verifiedAt || new Date(),
        rejectionReason: null,
      },
    });
  }

  const logo = defaultStoreLogoUrl();
  await putSetting(seller.id, 'companyName', HOUSE_NAME);
  await putSetting(seller.id, 'companyNameCkb', 'سەنتەری لانی');
  await putSetting(seller.id, 'companyNameAr', 'مركز لاني');
  await putSetting(seller.id, 'companyLogo', logo);
  await putSetting(seller.id, 'publicVerified', 'true');
  await putSetting(seller.id, 'publicTopRated', 'true');

  let wrotePassword = false;
  for (const row of lookedUp) {
    let staff = row.staff;
    if (!staff) {
      const hash = row.buyer?.passwordHash || row.operator?.passwordHash || '';
      let passwordHash = hash;
      if (!passwordHash) {
        const password = freshPassword();
        passwordHash = await bcrypt.hash(password, 10);
        wrotePassword = rememberLogin(row.email, password) || wrotePassword;
      }
      const phoneNumber = await firstFreePhone([
        row.phone,
        row.operator?.phone,
        row.buyer?.phone,
      ]);
      staff = await prisma.sellerStaff.create({
        data: {
          email: row.email,
          name: row.name,
          passwordHash,
          role: rankForStoreRole(row.storeRole),
          sellerId: seller.id,
          isActive: true,
          phoneNumber,
          phoneVerified: Boolean(phoneNumber),
          avatarUrl: row.buyer?.avatarUrl || null,
        },
      });
    } else if (!staff.phoneNumber || !staff.phoneVerified) {
      const phoneNumber =
        staff.phoneNumber ||
        (await firstFreePhone([row.phone, row.operator?.phone, row.buyer?.phone], staff.id));
      if (phoneNumber) {
        staff = await prisma.sellerStaff.update({
          where: { id: staff.id },
          data: { phoneNumber, phoneVerified: true },
        });
      }
    }
    await ensureStaffStore(staff.id, seller.id, row.storeRole);
    if (!staff.sellerId) await applyActiveStore(staff.id, seller.id);
  }

  console.log(`[lani-center] store ${seller.id} ready`);
  if (wrotePassword) {
    console.log('[lani-center] a new supplier password is in secrets/lani-center-supplier-logins.txt');
  }
}
