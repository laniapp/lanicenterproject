/**
 * Fresh-clean demo transactional data so catalog wipe/reseed is unblocked.
 * Keeps: sellers, staff, platform operators, buyers, settings, categories, permissions.
 * Clears: orders (+ settlements/threads/dropship jobs), carts, wishlists, reviews,
 * inquiries, notifications, ledgers/payouts, OTPs, smoke promotions.
 *
 *   node scripts/fresh-clean-demo-data.mjs
 *   APPLY=1 node scripts/fresh-clean-demo-data.mjs
 */
import { PrismaClient } from '@prisma/client';

const APPLY = process.env.APPLY === '1';
const prisma = new PrismaClient();

async function countSafe(label, fn) {
  try {
    const n = await fn();
    return [label, n];
  } catch {
    return [label, null];
  }
}

async function del(label, fn) {
  try {
    const res = await fn();
    const n = typeof res === 'number' ? res : res?.count ?? 0;
    console.log(`  ${label}: ${n}`);
    return n;
  } catch (e) {
    console.log(`  ${label}: skip (${e?.message?.split('\n')[0] || e})`);
    return 0;
  }
}

async function main() {
  const snapshot = Object.fromEntries(
    await Promise.all([
      countSafe('orders', () => prisma.order.count()),
      countSafe('orderLines', () => prisma.orderLine.count()),
      countSafe('dropship', () => prisma.dropshipFulfillment.count()),
      countSafe('settlements', () => prisma.orderSettlement.count()),
      countSafe('cartItems', () => prisma.cartItem.count()),
      countSafe('wishlist', () => prisma.wishlistItem.count()),
      countSafe('inquiries', () => prisma.inquiry.count()),
      countSafe('products', () => prisma.product.count()),
      countSafe('dropshipProducts', () =>
        prisma.product.count({ where: { fulfillmentMode: 'DROPSHIP' } }),
      ),
    ]),
  );
  console.log(JSON.stringify({ mode: APPLY ? 'APPLY' : 'DRY_RUN', snapshot }, null, 2));
  if (!APPLY) {
    console.log('Set APPLY=1 to wipe transactional demo data (keeps accounts/settings/categories).');
    return;
  }

  console.log('Clearing transactional demo data…');

  // Money / ops tied to orders first
  await del('dropshipFulfillments', () => prisma.dropshipFulfillment.deleteMany({}));
  await del('orderSettlements', () => prisma.orderSettlement.deleteMany({}));
  await del('platformLedgerEntries', () => prisma.platformLedgerEntry.deleteMany({}));
  await del('walletLedgerEntries', () => prisma.walletLedgerEntry.deleteMany({}));
  await del('payoutRequests', () => prisma.payoutRequest.deleteMany({}));
  await del('financialLedger', () => prisma.financialLedger.deleteMany({}));

  // Order chat cascades with threads; delete threads via messages or cascade
  await del('orderMessages', () => prisma.orderMessage.deleteMany({}));
  await del('orderThreads', () => prisma.orderThread.deleteMany({}));
  await del('orderLines', () => prisma.orderLine.deleteMany({}));
  await del('orders', () => prisma.order.deleteMany({}));

  // Buyer shopping state
  await del('cartItems', () => prisma.cartItem.deleteMany({}));
  await del('wishlistItems', () => prisma.wishlistItem.deleteMany({}));
  await del('productReviews', () => prisma.productReview.deleteMany({}));
  await del('sellerReviews', () => prisma.sellerReview.deleteMany({}));
  await del('productQuestions', () => prisma.productQuestion.deleteMany({}));
  await del('savedSellers', () => prisma.savedSeller.deleteMany({}));
  await del('membershipPurchases', () => prisma.membershipPurchase.deleteMany({}));
  await del('buyerMemberships', () => prisma.buyerMembership.deleteMany({}));

  // Seller inbox / marketing / insights
  await del('inquiries', () => prisma.inquiry.deleteMany({}));
  await del('sellerNotifications', () => prisma.sellerNotification.deleteMany({}));
  await del('productInsightEvents', () => prisma.productInsightEvent.deleteMany({}));
  await del('listingPromotions', () => prisma.listingPromotion.deleteMany({}));
  await del('dealCampaigns', () => prisma.dealCampaign.deleteMany({}));
  await del('coupons', () => prisma.coupon.deleteMany({}));
  await del('rfqQuotes', () => prisma.rfqQuote.deleteMany({}));
  await del('rfqs', () => prisma.rfq.deleteMany({}));
  await del('supplierApplications', () => prisma.supplierApplication.deleteMany({}));

  // Ephemeral auth noise (not accounts)
  await del('phoneOtps', () => prisma.phoneOtp.deleteMany({}));
  await del('verifySpeedPending', () => prisma.verifySpeedPending.deleteMany({}));
  await del('dailyAbuseCounters', () => prisma.dailyAbuseCounter.deleteMany({}));
  await del('buyerRefreshTokens', () => prisma.buyerRefreshToken.deleteMany({}));

  const after = Object.fromEntries(
    await Promise.all([
      countSafe('orders', () => prisma.order.count()),
      countSafe('cartItems', () => prisma.cartItem.count()),
      countSafe('products', () => prisma.product.count()),
      countSafe('dropshipProducts', () =>
        prisma.product.count({ where: { fulfillmentMode: 'DROPSHIP' } }),
      ),
      countSafe('sellers', () => prisma.seller.count()),
      countSafe('settings', () => prisma.setting.count()),
    ]),
  );
  console.log(JSON.stringify({ done: true, after }, null, 2));
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());
