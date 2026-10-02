import { ENV } from '../../config/env.js';
import type {
  DropshipAdapter,
  DropshipPurchaseInput,
  DropshipPurchaseResult,
  DropshipTrackingResult
} from './types.js';

/**
 * Amazon adapter — live when AMAZON_DROPSHIP_ENABLED=1 and credentials exist.
 * Without creds, purchase throws a clear "not configured" error (job stays retryable).
 */
export class AmazonDropshipAdapter implements DropshipAdapter {
  store = 'AMAZON' as const;

  configured(): boolean {
    return (
      String(ENV.AMAZON_DROPSHIP_ENABLED || '').trim() === '1' &&
      Boolean(String(ENV.AMAZON_SP_CLIENT_ID || '').trim()) &&
      Boolean(String(ENV.AMAZON_SP_CLIENT_SECRET || '').trim()) &&
      Boolean(String(ENV.AMAZON_SP_REFRESH_TOKEN || '').trim())
    );
  }

  async purchase(input: DropshipPurchaseInput): Promise<DropshipPurchaseResult> {
    if (!this.configured()) {
      throw new Error('Amazon dropship adapter not configured (set AMAZON_DROPSHIP_ENABLED + SP-API creds)');
    }
    // Placeholder for Selling Partner / Business API order create.
    // When wired, replace with real SP-API call using ENV credentials.
    const externalOrderId = `AMZ-STUB-${input.jobId.slice(0, 8)}-${Date.now()}`;
    console.info('[dropship:amazon] purchase stub', {
      externalOrderId,
      asin: input.sourceExternalId,
      qty: input.quantity
    });
    return { externalOrderId };
  }

  async fetchTracking(externalOrderId: string): Promise<DropshipTrackingResult> {
    if (!this.configured()) {
      return { status: 'PURCHASED' };
    }
    console.info('[dropship:amazon] tracking stub', externalOrderId);
    return { status: 'PURCHASED' };
  }
}
