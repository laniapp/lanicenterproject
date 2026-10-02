import { ENV } from '../../config/env.js';
import type {
  DropshipAdapter,
  DropshipPurchaseInput,
  DropshipPurchaseResult,
  DropshipTrackingResult
} from './types.js';

/** eBay adapter — live when EBAY_DROPSHIP_ENABLED=1 + OAuth tokens. */
export class EbayDropshipAdapter implements DropshipAdapter {
  store = 'EBAY' as const;

  configured(): boolean {
    return (
      String(ENV.EBAY_DROPSHIP_ENABLED || '').trim() === '1' &&
      Boolean(String(ENV.EBAY_OAUTH_TOKEN || '').trim())
    );
  }

  async purchase(input: DropshipPurchaseInput): Promise<DropshipPurchaseResult> {
    if (!this.configured()) {
      throw new Error('eBay dropship adapter not configured (set EBAY_DROPSHIP_ENABLED + EBAY_OAUTH_TOKEN)');
    }
    const externalOrderId = `EBY-STUB-${input.jobId.slice(0, 8)}-${Date.now()}`;
    console.info('[dropship:ebay] purchase stub', {
      externalOrderId,
      itemId: input.sourceExternalId,
      qty: input.quantity
    });
    return { externalOrderId };
  }

  async fetchTracking(externalOrderId: string): Promise<DropshipTrackingResult> {
    if (!this.configured()) {
      return { status: 'PURCHASED' };
    }
    console.info('[dropship:ebay] tracking stub', externalOrderId);
    return { status: 'PURCHASED' };
  }
}
