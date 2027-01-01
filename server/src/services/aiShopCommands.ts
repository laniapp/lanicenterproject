import { prisma } from '../db.js';
import { quoteCoupon } from './couponService.js';
import { photoSearchAllowed } from './membershipPlan.js';
import { buyerMembershipTier } from './promotions.js';
import { appendTimeline } from './orderTracking.js';
import { releaseStock } from './payments/stock.js';
import { isOnlineMethod } from './payments/onlineMethod.js';
import { toIntegerIqd } from './payments/iqd.js';
import { publicProductId } from '../utils/productVariants.js';
import type { UiLocale } from './kurdishDialects.js';
import { extractOrderCode, parseShopFollow } from './aiShopIntent.js';
import { forgetBuyerMemory, readBuyerMemory } from './aiBuyerMemory.js';
import {
  addAssistantCartLine,
  cartCardFromFacts,
  productCards,
  setAssistantCartQty,
  type AssistantCard,
  type AssistantProductCard,
} from './aiAssistantCart.js';
import { loadAssistantFacts } from './aiAssistantFacts.js';

export type ShopAction = { type: string; query?: string; productId?: string; orderId?: string };

export type ShopTurn = {
  reply: string;
  cards: AssistantCard[];
  actions: ShopAction[];
  productIds: string[];
  openCheckout?: boolean;
  openPlus?: boolean;
  searchQuery?: string | null;
  suggestions?: string[];
  research?: boolean;
};

function say(
  locale: UiLocale,
  pack: { ckb: string; bad: string; en: string; ar?: string; kmr?: string }
): string {
  if (locale === 'bad' || locale === 'hac') return pack.bad;
  if (locale === 'ar') return pack.ar || pack.en;
  if (locale === 'kmr') return pack.kmr || pack.en;
  if (locale === 'en') return pack.en;
  return pack.ckb;
}

async function cartBundle(buyerId: string, card?: AssistantProductCard | null): Promise<AssistantCard[]> {
  const facts = await loadAssistantFacts(buyerId, null);
  const cart = cartCardFromFacts(facts);
  const out: AssistantCard[] = [];
  if (card) out.push(card);
  if (cart) out.push(cart);
  return out;
}

async function focusIds(explicit: string[], buyerId: string): Promise<string[]> {
  const clean = explicit.map((id) => String(id || '').trim()).filter(Boolean);
  if (clean.length) return clean.slice(0, 3);
  const only = await loadAssistantFacts(buyerId, null);
  return only.cart.slice(0, 1).map((c) => c.id);
}

export async function handleShopTurn(opts: {
  buyerId: string;
  message: string;
  locale: UiLocale;
  focusProductIds?: string[];
  variantId?: string | null;
  orderId?: string | null;
  command?: Record<string, unknown> | null;
  imageBase64?: string | null;
}): Promise<ShopTurn | null> {
  const command = opts.command && typeof opts.command === 'object' ? opts.command : null;
  const kind = command ? String(command.type || '') : '';
  const follow = kind ? null : parseShopFollow(opts.message);
  if (!kind && !follow && !opts.imageBase64) return null;

  const focus = opts.focusProductIds || [];
  const variantId = String(command?.variantId || opts.variantId || '').trim() || null;
  const orderId = String(command?.orderId || opts.orderId || '').trim() || null;
  const productId = String(command?.productId || focus[0] || '').trim();

  if (kind === 'set_qty' || follow?.kind === 'qty' || follow?.kind === 'remove') {
    const qty = follow?.kind === 'remove' ? 0 : Number(command?.qty ?? (follow && 'qty' in follow ? follow.qty : 1));
    const id = productId || (await focusIds(focus, opts.buyerId))[0];
    if (!id) {
      return {
        reply: say(opts.locale, {
          ckb: 'کام کاڵا؟ لە کارتەکە کرتە بکە.',
          bad: 'کام کاڵا؟ ل کارتێ لێبدە.',
          en: 'Which item? Tap the card.',
        }),
        cards: [],
        actions: [],
        productIds: [],
      };
    }
    const set = await setAssistantCartQty(opts.buyerId, id, qty, variantId);
    if (!set.ok) {
      return {
        reply: say(opts.locale, {
          ckb: set.reason === 'stock' ? 'ئەم کاڵایە لە کۆگادا نەماوە.' : 'ئەم کاڵایەم نەدۆزییەوە.',
          bad: set.reason === 'stock' ? 'ئەڤ کاڵایە بەردەست نینە.' : 'مە ئەڤ کاڵایە نەدیت.',
          en: set.reason === 'stock' ? 'That item is out of stock.' : 'I could not find that item.',
        }),
        cards: [],
        actions: [],
        productIds: [],
      };
    }
    return {
      reply: say(opts.locale, {
        ckb: qty === 0 ? `${set.card.name}م لە سەبەتە لابرد.` : `${set.card.name}: ${set.qty} دانە لە سەبەتەدایە.`,
        bad: qty === 0 ? `مە ${set.card.name} ژ سەبەتێ راکر.` : `${set.card.name}: ${set.qty} دانە د سەبەتێ دا.`,
        en: qty === 0 ? `Removed ${set.card.name} from the cart.` : `${set.card.name}: ${set.qty} in the cart.`,
      }),
      cards: await cartBundle(opts.buyerId, set.card),
      actions: qty === 0 ? [] : [{ type: 'open_checkout' }],
      productIds: [set.card.id],
      openCheckout: false,
    };
  }

  if (kind === 'add_to_cart') {
    const qty = Math.max(1, Number(command?.qty || 1));
    const id = productId || focus[0];
    if (!id) return null;
    const set = qty === 1 && !variantId
      ? await addAssistantCartLine(opts.buyerId, id)
      : await setAssistantCartQty(opts.buyerId, id, qty, variantId);
    if (!set.ok) {
      return {
        reply: say(opts.locale, {
          ckb: 'نەمتوانی بیخەمە سەبەتە.',
          bad: 'مە نەشیا ب خەمە سەبەتێ.',
          en: 'I could not add it to the cart.',
        }),
        cards: [],
        actions: [],
        productIds: [],
      };
    }
    return {
      reply: say(opts.locale, {
        ckb: `خستمە سەبەتە: ${set.card.name}.`,
        bad: `مە خستە سەبەتێ: ${set.card.name}.`,
        en: `Added to your cart: ${set.card.name}.`,
      }),
      cards: await cartBundle(opts.buyerId, set.card),
      actions: [{ type: 'open_cart' }],
      productIds: [set.card.id],
    };
  }

  if (kind === 'toggle_wishlist' || follow?.kind === 'wishlist') {
    const id = productId || focus[0];
    if (!id) return null;
    const wished = await toggleWish(opts.buyerId, id);
    const cards = await productCards([id]);
    return {
      reply: say(opts.locale, {
        ckb: wished ? 'خستمە دڵخوازەکان.' : 'لە دڵخوازەکان لابردم.',
        bad: wished ? 'مە خستە دڵخوازا.' : 'مە ژ دڵخوازا راکر.',
        en: wished ? 'Saved to your wishlist.' : 'Removed from your wishlist.',
      }),
      cards,
      actions: [{ type: 'open_wishlist' }],
      productIds: cards.map((c) => c.id),
    };
  }

  if (kind === 'reorder' || follow?.kind === 'reorder') {
    const added = await reorder(opts.buyerId, orderId);
    if (!added) {
      return {
        reply: say(opts.locale, {
          ckb: 'داواکارییەکم نەدۆزییەوە بۆ دووبارەکردنەوە.',
          bad: 'داواکارییا تە نەھاتە دیتن.',
          en: 'I could not find an order to repeat.',
        }),
        cards: [],
        actions: [{ type: 'open_orders' }],
        productIds: [],
      };
    }
    return {
      reply: say(opts.locale, {
        ckb: 'ھەمان کاڵاکانم خستەوە سەبەتە. دەتوانیت بچیتە پارەدان.',
        bad: 'ھەمان کاڵا مە خستنە سەبەتێ. دشی بچیە پارەدانێ.',
        en: 'Those items are back in the cart. You can go to checkout.',
      }),
      cards: await cartBundle(opts.buyerId),
      actions: [{ type: 'open_checkout' }, { type: 'open_cart' }],
      productIds: [],
      openCheckout: true,
    };
  }

  if (kind === 'cancel_order' || follow?.kind === 'cancel') {
    return cancelOrder(opts.buyerId, opts.locale, orderId || extractOrderCode(opts.message));
  }

  if (kind === 'request_return' || follow?.kind === 'return') {
    const reason = String(command?.reason || opts.message || 'buyer requested').slice(0, 240);
    return returnOrder(opts.buyerId, opts.locale, orderId, reason);
  }

  if (kind === 'preview_coupon' || follow?.kind === 'coupon') {
    const code = String(command?.code || (follow && follow.kind === 'coupon' ? follow.code : '')).trim();
    return preview(opts.buyerId, opts.locale, code);
  }

  if (kind === 'pick_address' || follow?.kind === 'address') {
    const addressId = String(command?.addressId || '').trim();
    if (addressId) await chooseAddress(opts.buyerId, addressId);
    const cards = await addressCards(opts.buyerId);
    return {
      reply: say(opts.locale, {
        ckb: addressId ? 'ئەم ناونیشانەم کردە سەرەکی. دەچیتە پارەدان.' : 'ناونیشانێک ھەڵبژێرە.',
        bad: addressId ? 'ئەڤ ناڤونیشانە بوو یا سەرەکی. دچیتە پارەدانێ.' : 'ناڤونیشانەکێ ھەلبژێرە.',
        en: addressId ? 'That address is now the default. Opening checkout.' : 'Choose an address.',
      }),
      cards,
      actions: addressId ? [{ type: 'open_checkout' }] : [],
      productIds: [],
      openCheckout: Boolean(addressId),
    };
  }

  if (kind === 'forget' || follow?.kind === 'forget') {
    await forgetBuyerMemory(opts.buyerId);
    return {
      reply: say(opts.locale, {
        ckb: 'ئەو شتانەم لەبیر چووەوە کە پێم گوتبوویت.',
        bad: 'ئەو تشتێت تە گۆتی مە ژ بیر کرن.',
        en: 'I forgot the preferences you told me.',
      }),
      cards: [],
      actions: [],
      productIds: [],
    };
  }

  if (follow?.kind === 'plan' || kind === 'plan') {
    const tier = (await buyerMembershipTier(opts.buyerId)) || 'FREE';
    return {
      reply: say(opts.locale, {
        ckb: `پلانت ئێستا ${tier} ـە.`,
        bad: `پلانا تە نوکە ${tier} ـە.`,
        en: `Your plan is ${tier}.`,
      }),
      cards: [{ type: 'plan', plan: tier }],
      actions: tier === 'FREE' ? [{ type: 'open_plus' }] : [],
      productIds: [],
    };
  }

  if (follow?.kind === 'upgrade' || kind === 'upgrade') {
    return {
      reply: say(opts.locale, {
        ckb: 'پلانی مارکێت پڵەس و پڕۆ دەکەمەوە.',
        bad: 'پلانا مارکێت پڵەس و پڕۆ دڤەکمە.',
        en: 'Opening Plus and Pro.',
      }),
      cards: [],
      actions: [{ type: 'open_plus' }],
      productIds: [],
      openPlus: true,
    };
  }

  if (follow?.kind === 'cheaper') {
    const ids = await focusIds(focus, opts.buyerId);
    const cards = await productCards(ids);
    const sorted = [...cards].sort((a, b) => a.price - b.price);
    const pick = sorted[0];
    if (!pick) {
      return {
        reply: say(opts.locale, {
          ckb: 'کاڵایەکی ھەرزانترم لەم لیستەدا نییە.',
          bad: 'کاڵایەکا ئەرزانتر د ڤێ لیستێ دا نینە.',
          en: 'There is no cheaper item in this list.',
        }),
        cards: [],
        actions: [],
        productIds: [],
      };
    }
    return {
      reply: say(opts.locale, {
        ckb: `ھەرزانترینیان ${pick.name} ـە.`,
        bad: `یا ئەرزانتر ${pick.name} ـە.`,
        en: `The cheaper one is ${pick.name}.`,
      }),
      cards: [pick],
      actions: [],
      productIds: [pick.id],
    };
  }

  if (follow?.kind === 'budget') {
    const memory = await readBuyerMemory(opts.buyerId);
    const cap = follow.iqd || memory.budgetIqd;
    const facts = await loadAssistantFacts(opts.buyerId, opts.message);
    const cards = await productCards(facts.productIds);
    const priced = cap ? cards.filter((c) => c.price > 0 && c.price <= cap) : cards;
    return {
      reply: say(opts.locale, {
        ckb: cap ? `لە ژێر ${cap} دینار ئەمانە ھەن.` : 'نرخێک بنووسە.',
        bad: cap ? `د بن ${cap} دینارا ئەڤانە ھەنە.` : 'بھایەکێ بنڤیسە.',
        en: cap ? `These are under ${cap} IQD.` : 'Tell me a price.',
      }),
      cards: priced,
      actions: [],
      productIds: priced.map((c) => c.id),
      searchQuery: opts.message.slice(0, 80),
    };
  }

  if (follow?.kind === 'compare' || kind === 'compare' || follow?.kind === 'best' || follow?.kind === 'reviews' || kind === 'reviews') {
    const ids = (focus.length ? focus : productId ? [productId] : []).slice(0, 3);
    const rows = await productCards(ids);
    const withReviews = await attachRatings(rows);
    const research = follow?.kind === 'compare' || follow?.kind === 'best' || follow?.kind === 'reviews' || kind === 'compare' || kind === 'reviews';
    const reviewCards = follow?.kind === 'reviews' || kind === 'reviews' ? await reviewCardsFor(withReviews) : [];
    const compare: AssistantCard[] = withReviews.length
      ? [{ type: 'compare', rows: withReviews }, ...reviewCards]
      : reviewCards;
    return {
      reply: say(opts.locale, {
        ckb: withReviews.length ? 'بەراوردەکە لەسەر نرخ و کۆگا و ھەڵسەنگاندنی ڕاستەقینەیە.' : 'کاڵام نییە بۆ بەراورد.',
        bad: withReviews.length ? 'بەراورد ل سەر بھایێ ڕاست و کۆگایێ ڕاستە.' : 'کاڵا بۆ بەراوردێ نینە.',
        en: withReviews.length ? 'This compare uses the real price, stock, and ratings.' : 'I need products to compare.',
      }),
      cards: compare,
      actions: [],
      productIds: withReviews.map((c) => c.id),
      research,
    };
  }

  if (follow?.kind === 'track' || kind === 'track') {
    const track = await trackCard(opts.buyerId, orderId);
    if (!track) {
      return {
        reply: say(opts.locale, {
          ckb: 'داواکارییەکم نییە.',
          bad: 'داواکارییا تە نینە.',
          en: 'You have no orders.',
        }),
        cards: [],
        actions: [{ type: 'open_orders' }],
        productIds: [],
      };
    }
    return {
      reply: say(opts.locale, {
        ckb: `دۆخی داواکاری: ${track.status}.`,
        bad: `بارێ داواکاریێ: ${track.status}.`,
        en: `Order status: ${track.status}.`,
      }),
      cards: [track],
      actions: [{ type: 'open_orders', orderId: track.orderId }],
      productIds: [],
    };
  }

  if (opts.imageBase64) {
    return photoSearch(opts.buyerId, opts.locale, opts.imageBase64);
  }

  return null;
}

async function toggleWish(buyerId: string, productRef: string): Promise<boolean> {
  const { findProductByPublicRef } = await import('../utils/productVariants.js');
  const product = await findProductByPublicRef(productRef, { where: { isAvailable: true } });
  if (!product) return false;
  const existing = await prisma.wishlistItem.findUnique({
    where: { buyerId_productId: { buyerId, productId: product.id } },
  });
  if (existing) {
    await prisma.wishlistItem.delete({ where: { id: existing.id } });
    return false;
  }
  await prisma.wishlistItem.create({ data: { buyerId, productId: product.id } });
  return true;
}

async function reorder(buyerId: string, orderId: string | null): Promise<boolean> {
  const order = await prisma.order.findFirst({
    where: { buyerId, ...(orderId ? { id: orderId } : {}) },
    orderBy: { createdAt: 'desc' },
    include: { lines: true },
  });
  if (!order?.lines?.length) return false;
  let any = false;
  for (const line of order.lines) {
    const ref = line.sku || line.productId;
    const set = await setAssistantCartQty(buyerId, String(ref), Number(line.quantity) || 1, line.variantId);
    if (set.ok) any = true;
  }
  return any;
}

function orderStateLine(locale: UiLocale, status: string): string {
  const st = status.toUpperCase();
  const ckb: Record<string, string> = {
    PENDING: 'چاوەڕوانە',
    AWAITING_PAYMENT: 'چاوەڕوانی پارەدانە',
    PROCESSING: 'لە ئامادەکردندایە',
    DISPATCHED: 'نێردراوە',
    DELIVERED: 'گەیشتووە',
    CANCELLED: 'پێشتر ھەڵوەشاوەتەوە',
    RETURNED: 'گەڕێندراوەتەوە',
    FAILED: 'سەرنەکەوت',
  };
  const bad: Record<string, string> = {
    PENDING: 'ل چاوەڕوانیێ یە',
    AWAITING_PAYMENT: 'ل چاوەڕوانیا پارەدانێ یە',
    PROCESSING: 'د ئامادەکرنێ دا یە',
    DISPATCHED: 'ھاتیە ھنارتن',
    DELIVERED: 'گەھشتیە',
    CANCELLED: 'بەری نوکە ھاتیە ھەلوەشاندن',
    RETURNED: 'ھاتیە زڤراندن',
    FAILED: 'سەرنەکەت',
  };
  const en: Record<string, string> = {
    PENDING: 'is still waiting',
    AWAITING_PAYMENT: 'is waiting for payment',
    PROCESSING: 'is being prepared',
    DISPATCHED: 'has been sent',
    DELIVERED: 'has arrived',
    CANCELLED: 'was already cancelled',
    RETURNED: 'was returned',
    FAILED: 'did not go through',
  };
  const table = locale === 'bad' || locale === 'hac' ? bad : locale === 'en' || locale === 'kmr' || locale === 'ar' ? en : ckb;
  return table[st] || (locale === 'ckb' ? 'دۆخەکەی گۆڕاوە' : 'has moved on');
}

async function findBuyerOrder(buyerId: string, hint: string | null) {
  if (!hint) {
    return prisma.order.findFirst({
      where: { buyerId },
      orderBy: { createdAt: 'desc' },
    });
  }
  const direct = await prisma.order.findFirst({
    where: { buyerId, id: hint },
  });
  if (direct) return direct;
  const needle = hint.replace(/-/g, '').toUpperCase();
  const rows = await prisma.order.findMany({
    where: { buyerId },
    orderBy: { createdAt: 'desc' },
    take: 40,
  });
  return (
    rows.find((row: any) => {
      const id = String(row.id || '').replace(/-/g, '').toUpperCase();
      return id.endsWith(needle) || id.includes(needle);
    }) || null
  );
}

async function cancelOrder(buyerId: string, locale: UiLocale, orderId: string | null): Promise<ShopTurn> {
  const order = await findBuyerOrder(buyerId, orderId);
  const label = orderId ? orderId.toUpperCase() : '';
  if (!order) {
    return {
      reply: say(locale, {
        ckb: label ? `داواکاری ${label}م نەدۆزییەوە.` : 'داواکارییەکم نییە.',
        bad: label ? `داواکارییا ${label} نەهاتە دیتن.` : 'داواکارییا تە نینە.',
        en: label ? `I could not find order ${label}.` : 'You have no order.',
      }),
      cards: [],
      actions: [{ type: 'open_orders' }],
      productIds: [],
    };
  }
  let status = String(order.status || '').toUpperCase();
  if (
    (status === 'PENDING' || status === 'AWAITING_PAYMENT') &&
    String(order.paymentStatus || '').toUpperCase() === 'PENDING' &&
    isOnlineMethod(String(order.paymentMethod || ''))
  ) {
    const { PaymentWebhookController } = await import('../modules/paymentWebhookController.js');
    const captured = await PaymentWebhookController.captureIfProviderPaid(order);
    if (captured) status = 'PROCESSING';
  }
  const state = orderStateLine(locale, status);
  if (status !== 'PENDING' && status !== 'AWAITING_PAYMENT') {
    return {
      reply: say(locale, {
        ckb: `ئەم داواکارییە ${state}. ھەڵوەشاندنەوەی بۆ نەماوە.`,
        bad: `ئەڤ داواکارییە ${state}. ھەلوەشاندنا وێ نەما.`,
        en: `This order ${state}. It can no longer be cancelled.`,
      }),
      cards: [],
      actions: [{ type: 'open_orders' }],
      productIds: [],
    };
  }
  const { stockLinesFromMeta, codStockHeld } = await import('./payments/stockMeta.js');
  const closingCodHold =
    String(order.paymentMethod || '').toUpperCase() === 'COD' &&
    codStockHeld(order.paymentMeta) &&
    String(order.status || '').toUpperCase() !== 'DELIVERED';
  const meta = appendTimeline(order.paymentMeta, 'CANCELLED', { by: 'buyer', note: 'Cancelled in assistant' });
  const claimed = await prisma.order.updateMany({
    where: {
      id: order.id,
      status: { in: ['PENDING', 'AWAITING_PAYMENT'] },
    },
    data: {
      status: 'CANCELLED',
      paymentStatus: order.paymentStatus === 'PENDING' ? 'CANCELLED' : order.paymentStatus,
      reservedUntil: null,
      paymentMeta: {
        ...meta,
        cancelledAt: new Date().toISOString(),
        cancelledBy: 'buyer',
        ...(closingCodHold ? { stockClosedAt: new Date().toISOString() } : {}),
      },
    },
  });
  if (!claimed.count) {
    return {
      reply: say(locale, {
        ckb: 'ئەم داواکارییە ھەڵوەشاندنەوەی بۆ نەماوە.',
        bad: 'ھەلوەشاندنا ڤێ داواکاریێ نەما.',
        en: 'This order can no longer be cancelled.',
      }),
      cards: [],
      actions: [{ type: 'open_orders' }],
      productIds: [],
    };
  }
  const { holdLinesFromMeta } = await import('./payments/unpaidHold.js');
  const lines = holdLinesFromMeta(order.paymentMeta);
  if (lines.length && order.paymentStatus === 'PENDING') {
    await releaseStock(lines).catch(() => undefined);
  }
  if (closingCodHold) {
    const held = stockLinesFromMeta(order.paymentMeta);
    if (held.length) await releaseStock(held).catch(() => undefined);
  }
  return {
    reply: say(locale, {
      ckb: 'داواکارییەکە ھەڵوەشایەوە.',
      bad: 'داواکاری ھاتە ھەلوەشاندن.',
      en: 'The order is cancelled.',
    }),
    cards: [],
    actions: [{ type: 'open_orders' }],
    productIds: [],
  };
}

async function returnOrder(
  buyerId: string,
  locale: UiLocale,
  orderId: string | null,
  reason: string
): Promise<ShopTurn> {
  const order = await prisma.order.findFirst({
    where: { buyerId, ...(orderId ? { id: orderId } : {}) },
    orderBy: { createdAt: 'desc' },
  });
  if (!order || String(order.status).toUpperCase() !== 'DELIVERED') {
    return {
      reply: say(locale, {
        ckb: 'گەڕاندنەوە تەنھا بۆ داواکاری گەیشتووە.',
        bad: 'زڤراندن تەنھا بۆ داواکارییا گەھشتی.',
        en: 'Returns are only for delivered orders.',
      }),
      cards: [],
      actions: [{ type: 'open_orders' }],
      productIds: [],
    };
  }
  if (reason.trim().length < 3) {
    return {
      reply: say(locale, {
        ckb: 'بڵێ بۆچی دەتەوێت بیگەڕێنیتەوە.',
        bad: 'بێژە بۆچی دڤێت بزڤرینی.',
        en: 'Tell me why you want to return it.',
      }),
      cards: [],
      actions: [],
      productIds: [],
    };
  }
  const { refundPaidWalletOrder } = await import('./laniBank.js');
  const refunded = await refundPaidWalletOrder(order);
  if (!refunded.ok) {
    return {
      reply: say(locale, {
        ckb: 'جزدانەکە نەگەڕایەوە. دووبارە هەوڵ بدەرەوە.',
        bad: 'جزدان نەزڤڕی. جارەکا دی هەول بدە.',
        en: 'The wallet refund did not go through. Try again.',
      }),
      cards: [],
      actions: [{ type: 'open_orders' }],
      productIds: [],
    };
  }
  const meta = appendTimeline(order.paymentMeta, 'RETURNED', { by: 'buyer', note: reason });
  await prisma.order.update({
    where: { id: order.id },
    data: {
      status: 'RETURNED',
      paymentMeta: { ...meta, returnRequestedAt: new Date().toISOString(), returnReason: reason, returnBy: 'buyer' },
    },
  });
  const { applyOrderStockClose } = await import('./payments/stock.js');
  await applyOrderStockClose(order.id).catch(() => undefined);
  return {
    reply: say(locale, {
      ckb: 'داواکاری گەڕاندنەوە تۆمار کرا.',
      bad: 'داخوازا زڤراندنێ ھاتە تۆمارکرن.',
      en: 'The return request is recorded.',
    }),
    cards: [],
    actions: [{ type: 'open_orders' }],
    productIds: [],
  };
}

async function preview(buyerId: string, locale: UiLocale, code: string): Promise<ShopTurn> {
  const facts = await loadAssistantFacts(buyerId, null);
  const subtotal = facts.cart.reduce((sum, line) => sum + line.price * line.qty, 0);
  if (!facts.cart.length) {
    return {
      reply: say(locale, { ckb: 'سەبەتەکەت بەتاڵە.', bad: 'سەبەتا تە یا بەتاڵە.', en: 'Your cart is empty.' }),
      cards: [],
      actions: [],
      productIds: [],
    };
  }
  const sellerId = await cartSellerId(buyerId);
  if (!sellerId) {
    return {
      reply: say(locale, {
        ckb: 'کۆپۆن تەنھا بۆ سەبەتەی یەک فرۆشیارە.',
        bad: 'کۆپۆن تەنھا بۆ سەبەتا ئێک فرۆشیارییە.',
        en: 'Coupons apply to a single-supplier cart.',
      }),
      cards: await cartBundle(buyerId),
      actions: [],
      productIds: [],
    };
  }
  const quoted = await quoteCoupon({ sellerId, code, subtotalIqd: toIntegerIqd(subtotal) });
  if (!quoted.ok) {
    return {
      reply: say(locale, { ckb: 'ئەم کۆدە کار ناکات.', bad: 'ئەڤ کۆدە کار ناکەت.', en: 'That code does not work.' }),
      cards: await cartBundle(buyerId),
      actions: [],
      productIds: [],
    };
  }
  return {
    reply: say(locale, {
      ckb: `داشکاندن ${quoted.quote.discountIqd} دینار. کۆی نوێ ${quoted.quote.totalIqd} دینار. لە پارەداندا جێبەجێ دەبێت.`,
      bad: `داشکاندن ${quoted.quote.discountIqd} دینار. کۆ ${quoted.quote.totalIqd} دینار. د پارەدانێ دا دێ ھێتە جێبەجێکرن.`,
      en: `Discount ${quoted.quote.discountIqd} IQD. New total ${quoted.quote.totalIqd} IQD. It applies at checkout.`,
    }),
    cards: await cartBundle(buyerId),
    actions: [{ type: 'open_checkout' }],
    productIds: [],
  };
}

async function cartSellerId(buyerId: string): Promise<string | null> {
  const items = await prisma.cartItem.findMany({
    where: { buyerId },
    include: { product: { select: { sellerId: true } } },
  });
  const ids = new Set<string>();
  for (const item of items) {
    const sid = String(item.product?.sellerId || '').trim();
    if (sid) ids.add(sid);
  }
  if (ids.size !== 1) return null;
  return [...ids][0] || null;
}

async function addressCards(buyerId: string): Promise<AssistantCard[]> {
  const rows = await prisma.buyerAddress.findMany({
    where: { buyerId },
    orderBy: { isDefault: 'desc' },
    take: 4,
  });
  return rows.map((a: any) => ({
    type: 'address' as const,
    id: String(a.id),
    label: `${a.governorate} / ${a.district} ${a.landmark || ''}`.trim(),
    isDefault: a.isDefault === true,
  }));
}

async function chooseAddress(buyerId: string, addressId: string): Promise<void> {
  const row = await prisma.buyerAddress.findFirst({ where: { id: addressId, buyerId } });
  if (!row) return;
  await prisma.buyerAddress.updateMany({ where: { buyerId }, data: { isDefault: false } });
  await prisma.buyerAddress.update({ where: { id: row.id }, data: { isDefault: true } });
}

async function attachRatings(rows: AssistantProductCard[]): Promise<AssistantProductCard[]> {
  const out: AssistantProductCard[] = [];
  for (const row of rows) {
    const product = await prisma.product.findFirst({
      where: { OR: [{ id: row.id }, { variants: { some: { sku: row.id } } }] },
      select: { id: true },
    });
    if (!product) {
      out.push(row);
      continue;
    }
    const agg = await prisma.productReview.aggregate({
      where: { productId: product.id },
      _avg: { rating: true },
      _count: { rating: true },
    });
    out.push({
      ...row,
      rating: agg._avg?.rating != null ? Number(agg._avg.rating) : null,
      ratingCount: Number(agg._count?.rating || 0),
    });
  }
  return out;
}

async function reviewCardsFor(rows: AssistantProductCard[]): Promise<AssistantCard[]> {
  const cards: AssistantCard[] = [];
  for (const row of rows.slice(0, 2)) {
    const product = await prisma.product.findFirst({
      where: { OR: [{ id: row.id }, { variants: { some: { sku: row.id } } }] },
      select: { id: true },
    });
    if (!product) continue;
    const reviews = await prisma.productReview.findMany({
      where: { productId: product.id },
      orderBy: { createdAt: 'desc' },
      take: 5,
      select: { rating: true, comment: true },
    });
    const count = reviews.length;
    const average = count
      ? reviews.reduce((sum: number, r: any) => sum + Number(r.rating || 0), 0) / count
      : null;
    const summary = count
      ? reviews.map((r: any) => String(r.comment || '').trim()).filter(Boolean).slice(0, 2).join(' · ')
      : '';
    cards.push({
      type: 'reviews',
      productId: row.id,
      name: row.name,
      average,
      count: row.ratingCount || count,
      summary,
    });
  }
  return cards;
}

async function trackCard(buyerId: string, orderId: string | null) {
  const order = await prisma.order.findFirst({
    where: { buyerId, ...(orderId ? { id: orderId } : {}) },
    orderBy: { createdAt: 'desc' },
  });
  if (!order) return null;
  const rawMeta = order.paymentMeta;
  const meta =
    rawMeta && typeof rawMeta === 'object' && !Array.isArray(rawMeta) ? rawMeta : null;
  const timeline = meta && Array.isArray(meta.timeline) ? meta.timeline : [];
  const steps = timeline.length
    ? timeline.map((step) => {
        const row = step && typeof step === 'object' && !Array.isArray(step) ? step : null;
        return {
          status: String(row?.status ?? ''),
          at: String(row?.at ?? ''),
        };
      })
    : [{ status: String(order.status || ''), at: order.createdAt.toISOString() }];
  return {
    type: 'track' as const,
    orderId: String(order.id),
    status: String(order.status || ''),
    steps,
  };
}

async function photoSearch(buyerId: string, locale: UiLocale, imageBase64: string): Promise<ShopTurn> {
  const tier = await buyerMembershipTier(buyerId);
  if (!photoSearchAllowed(tier)) {
    return {
      reply: say(locale, {
        ckb: 'گەڕان بە وێنە بۆ مارکێت پڵەس و پڕۆیە.',
        bad: 'گەڕانا ب وێنەی بۆ مارکێت پڵەس و پڕۆ یە.',
        en: 'Photo search is part of Plus and Pro.',
      }),
      cards: [],
      actions: [{ type: 'open_plus' }],
      productIds: [],
      openPlus: true,
    };
  }
  const buf = Buffer.from(imageBase64, 'base64');
  const { rankProductsByPhoto } = await import('./visualHashSearch.js');
  const rows = await rankProductsByPhoto({ image: buf, lane: 'PUBLIC', take: 4 });
  const ids = rows.map((row: any) => publicProductId(row) || String(row.id)).filter(Boolean);
  const cards = await productCards(ids);
  return {
    reply: say(locale, {
      ckb: cards.length ? 'ئەم کاڵایانە لە وێنەکە نزیکن.' : 'کاڵایەکی وەک ئەم وێنەیەم نەدۆزییەوە.',
      bad: cards.length ? 'ئەڤ کاڵایە نێزیکی وێنەیێ تەنە.' : 'کاڵایەک وەک ڤێ وێنەیێ نەھاتە دیتن.',
      en: cards.length ? 'These are the closest products.' : 'Nothing matched that photo.',
    }),
    cards,
    actions: [],
    productIds: cards.map((c) => c.id),
  };
}

