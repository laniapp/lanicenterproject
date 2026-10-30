import { prisma } from '../db.js';
import { parseMemoryHints } from './aiShopIntent.js';

export type BuyerMemory = {
  budgetIqd: number | null;
  city: string | null;
  sizes: string[];
  likedBrands: string[];
  rejectedBrands: string[];
};

const empty = (): BuyerMemory => ({
  budgetIqd: null,
  city: null,
  sizes: [],
  likedBrands: [],
  rejectedBrands: [],
});

export async function readBuyerMemory(buyerId: string): Promise<BuyerMemory> {
  try {
    const row = await (prisma as any).buyerAiMemory.findUnique({ where: { buyerId } });
    if (!row) return empty();
    return {
      budgetIqd: row.budgetIqd != null ? Number(row.budgetIqd) : null,
      city: row.city || null,
      sizes: Array.isArray(row.sizes) ? row.sizes : [],
      likedBrands: Array.isArray(row.likedBrands) ? row.likedBrands : [],
      rejectedBrands: Array.isArray(row.rejectedBrands) ? row.rejectedBrands : [],
    };
  } catch (err: any) {
    console.warn('[ai-chat] memory read', err?.message || err);
    return empty();
  }
}

export function memoryText(memory: BuyerMemory): string {
  const bits = [
    memory.budgetIqd ? `budget=${memory.budgetIqd}` : '',
    memory.city ? `city=${memory.city}` : '',
    memory.sizes.length ? `sizes=${memory.sizes.join(',')}` : '',
    memory.likedBrands.length ? `like=${memory.likedBrands.join(',')}` : '',
    memory.rejectedBrands.length ? `reject=${memory.rejectedBrands.join(',')}` : '',
  ].filter(Boolean);
  return bits.length ? `MEMORY ${bits.join(' ')}` : '';
}

export async function rememberFromMessage(buyerId: string, message: string): Promise<void> {
  const hints = parseMemoryHints(message);
  if (!hints.budgetIqd && !hints.city && !hints.size && !hints.rejectBrand && !hints.likeBrand) {
    return;
  }
  try {
    const current = await readBuyerMemory(buyerId);
    const sizes = hints.size && !current.sizes.includes(hints.size)
      ? [...current.sizes, hints.size].slice(-6)
      : current.sizes;
    const rejected = hints.rejectBrand && !current.rejectedBrands.includes(hints.rejectBrand)
      ? [...current.rejectedBrands, hints.rejectBrand].slice(-8)
      : current.rejectedBrands;
    const liked = hints.likeBrand && !current.likedBrands.includes(hints.likeBrand)
      ? [...current.likedBrands, hints.likeBrand].slice(-8)
      : current.likedBrands;
    await (prisma as any).buyerAiMemory.upsert({
      where: { buyerId },
      create: {
        buyerId,
        budgetIqd: hints.budgetIqd ?? null,
        city: hints.city ?? null,
        sizes,
        likedBrands: liked,
        rejectedBrands: rejected,
      },
      update: {
        budgetIqd: hints.budgetIqd ?? current.budgetIqd,
        city: hints.city ?? current.city,
        sizes,
        likedBrands: liked,
        rejectedBrands: rejected,
      },
    });
  } catch (err: any) {
    console.warn('[ai-chat] memory write', err?.message || err);
  }
}

export async function forgetBuyerMemory(buyerId: string): Promise<void> {
  try {
    await (prisma as any).buyerAiMemory.deleteMany({ where: { buyerId } });
  } catch (err: any) {
    console.warn('[ai-chat] memory forget', err?.message || err);
  }
}
