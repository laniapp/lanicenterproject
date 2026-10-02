import { exploreMarketplaceProducts } from '../src/services/dropship/explore.ts';

const r = await exploreMarketplaceProducts({
  query: 'wireless earbuds',
  store: 'AMAZON',
  limit: 3,
});
console.log(JSON.stringify(r, null, 2));
