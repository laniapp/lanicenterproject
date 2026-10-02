import type {
  DropshipAdapter,
  DropshipPurchaseInput,
  DropshipPurchaseResult,
  DropshipStore,
  DropshipTrackingResult
} from './types.js';

/** AliExpress / OTHER — queue only until a real adapter is wired. */
class UnconfiguredAdapter implements DropshipAdapter {
  constructor(public store: DropshipStore) {}

  configured(): boolean {
    return false;
  }

  async purchase(_input: DropshipPurchaseInput): Promise<DropshipPurchaseResult> {
    throw new Error(`${this.store} dropship adapter not configured`);
  }

  async fetchTracking(_externalOrderId: string): Promise<DropshipTrackingResult> {
    return { status: 'PURCHASED' };
  }
}

import { AmazonDropshipAdapter } from './amazonAdapter.js';
import { EbayDropshipAdapter } from './ebayAdapter.js';

const amazon = new AmazonDropshipAdapter();
const ebay = new EbayDropshipAdapter();
const ali = new UnconfiguredAdapter('ALIEXPRESS');
const dhgate = new UnconfiguredAdapter('DHGATE');
const alibaba = new UnconfiguredAdapter('ALIBABA');
const printful = new UnconfiguredAdapter('PRINTFUL');
const cj = new UnconfiguredAdapter('CJ');
const other = new UnconfiguredAdapter('OTHER');

export function getDropshipAdapter(store: string): DropshipAdapter {
  switch (String(store || '').toUpperCase()) {
    case 'AMAZON':
      return amazon;
    case 'EBAY':
      return ebay;
    case 'ALIEXPRESS':
      return ali;
    case 'DHGATE':
      return dhgate;
    case 'ALIBABA':
      return alibaba;
    case 'PRINTFUL':
      return printful;
    case 'CJ':
      return cj;
    default:
      return other;
  }
}
