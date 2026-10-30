import { prisma } from '../db.js';
import { memoryText, readBuyerMemory } from './aiBuyerMemory.js';
import { buyerMembershipTier } from './promotions.js';
import { publicProductId } from '../utils/productVariants.js';

export type AssistantCartLine = {
  name: string;
  qty: number;
  price: number;
  id: string;
};

export type AssistantOrderSnap = {
  day: string;
  status: string;
  items: string;
  total: number;
};

export type AssistantFacts = {
  text: string;
  productIds: string[];
  cart: AssistantCartLine[];
  orders: AssistantOrderSnap[];
};

/**
 * Buyer-scoped facts for the shopping assistant.
 * Orders, cart, wishlist, and addresses are this buyer only.
 * Catalog hits are public storefront rows that match the message.
 */
export async function loadAssistantFacts(
  buyerId: string,
  catalogQuery: string | null
): Promise<AssistantFacts> {
  const lines: string[] = [];
  const productIds: string[] = [];
  const cart: AssistantCartLine[] = [];
  const orders: AssistantOrderSnap[] = [];

  try {
    const buyer = await prisma.buyer.findUnique({
      where: { id: buyerId },
      select: { name: true, phone: true, phoneVerified: true, email: true },
    });
    const tier = await buyerMembershipTier(buyerId);
    lines.push(
      `ACCOUNT name=${buyer?.name || ''} phone=${buyer?.phone || ''} verified=${buyer?.phoneVerified === true} email=${buyer?.email || ''} plan=${tier || 'FREE'}`
    );
    const memory = await readBuyerMemory(buyerId);
    const mem = memoryText(memory);
    if (mem) lines.push(mem);
  } catch (err: any) {
    console.warn('[ai-chat] account facts', err?.message || err);
  }

  try {
    const orderRows = await prisma.order.findMany({
      where: { buyerId },
      orderBy: { createdAt: 'desc' },
      take: 8,
      select: {
        status: true,
        paymentMethod: true,
        paymentStatus: true,
        codAmountIqd: true,
        governorate: true,
        district: true,
        createdAt: true,
        lines: { take: 3, select: { name: true, quantity: true } },
      },
    });
    if (!orderRows.length) {
      lines.push('ORDERS none');
    } else {
      for (const o of orderRows) {
        orders.push({
          day: o.createdAt.toISOString().slice(0, 10),
          status: String(o.status || ''),
          items: o.lines.map((l) => `${l.quantity}x ${l.name}`).join(', '),
          total: Number(o.codAmountIqd || 0),
        });
      }
      lines.push(
        'ORDERS ' +
          orderRows
            .map((o, i) => {
              const snap = orders[i];
              const iqd = Number(o.codAmountIqd || 0);
              return `${snap?.day} ${snap?.status} ${o.paymentMethod}/${o.paymentStatus} ${iqd} IQD ${o.governorate}/${o.district} [${snap?.items}]`;
            })
            .join(' || ')
      );
    }
  } catch (err: any) {
    console.warn('[ai-chat] order facts', err?.message || err);
  }

  try {
    const cartRows = await prisma.cartItem.findMany({
      where: { buyerId },
      take: 12,
      include: {
        product: { select: { nameCkb: true, nameEn: true, nameAr: true, salePrice: true, variants: { take: 1, select: { sku: true, retailPrice: true } } } },
        variant: { select: { sku: true, retailPrice: true } },
      },
    });
    if (!cartRows.length) lines.push('CART empty');
    else {
      for (const c of cartRows) {
        const p = c.product as any;
        const name = p?.nameCkb || p?.nameEn || p?.nameAr || 'item';
        const price = Number(c.variant?.retailPrice ?? p?.salePrice ?? 0);
        const id = publicProductId(p) || c.productId;
        cart.push({ name, qty: c.quantity, price, id });
      }
      lines.push(
        'CART ' +
          cart
            .map((c) => `${c.qty}x ${c.name} ${c.price} IQD id=${c.id}`)
            .join(' | ')
      );
    }
  } catch (err: any) {
    console.warn('[ai-chat] cart facts', err?.message || err);
  }

  try {
    const wishes = await prisma.wishlistItem.findMany({
      where: { buyerId },
      take: 8,
      include: {
        product: { select: { nameCkb: true, nameEn: true, variants: { take: 1, select: { sku: true } } } },
      },
    });
    if (!wishes.length) lines.push('WISHLIST empty');
    else {
      lines.push(
        'WISHLIST ' +
          wishes
            .map((w) => {
              const p = w.product as any;
              return `${p?.nameCkb || p?.nameEn || 'item'} id=${publicProductId(p) || w.productId}`;
            })
            .join(' | ')
      );
    }
  } catch (err: any) {
    console.warn('[ai-chat] wishlist facts', err?.message || err);
  }

  try {
    const addresses = await prisma.buyerAddress.findMany({
      where: { buyerId },
      take: 4,
      select: { fullName: true, governorate: true, district: true, landmark: true, isDefault: true },
    });
    if (!addresses.length) lines.push('ADDRESSES none');
    else {
      lines.push(
        'ADDRESSES ' +
          addresses
            .map(
              (a) =>
                `${a.isDefault ? 'default ' : ''}${a.governorate}/${a.district} ${a.landmark}`
            )
            .join(' | ')
      );
    }
  } catch (err: any) {
    console.warn('[ai-chat] address facts', err?.message || err);
  }

  try {
    const { MARKETPLACE_SEARCH_SCOPE, getSearchIndex } = await import('./searchIndex.js');
    const { aiRankProducts } = await import('./productI18n.js');
    const needle = String(catalogQuery || '').trim();
    if (needle.length >= 2) {
      const indexRows = await getSearchIndex(MARKETPLACE_SEARCH_SCOPE);
      const catalog = indexRows.map((p) => ({
        id: p.id,
        sku: p.sku,
        name: p.name,
        nameCkb: p.nameCkb,
        nameAr: p.nameAr,
        brand: p.brand,
        category: p.category,
        type: p.type,
        colors: p.colors,
        size: p.size,
        summary: p.summary,
        model: p.model,
        searchDocument: p.searchDocument,
        embedding: p.embedding,
      }));
      const ranked = await aiRankProducts(needle, catalog);
      const ids = (ranked.ids || []).slice(0, 8);
      productIds.push(...ids);
      const byId = new Map(indexRows.map((p) => [p.id, p]));
      const bits = ids.map((id) => {
        const p = byId.get(id);
        if (!p) return id;
        return `${p.nameCkb || p.name} id=${id} ${p.brand || ''} ${p.category || ''}`.trim();
      });
      lines.push(bits.length ? `CATALOG_MATCHES ${bits.join(' | ')}` : 'CATALOG_MATCHES none');
    }
  } catch (err: any) {
    console.warn('[ai-chat] catalog facts', err?.message || err);
  }

  const text = lines.join('\n').slice(0, 3800);
  return { text, productIds, cart, orders };
}
