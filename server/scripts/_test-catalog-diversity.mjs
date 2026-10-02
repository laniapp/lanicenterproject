import {
  diversifyRoundRobinIds,
  diversifyPublicProducts,
} from '../dist/utils/catalogDiversity.js';

const rows = [
  { id: 'a1', image: '/uploads/amz-aaaaaaaaaa-1.webp', nameEn: 'Book' },
  { id: 'a2', image: '/uploads/amz-aaaaaaaaaa-2.webp', nameEn: 'Book' },
  { id: 'b1', image: '/uploads/amz-bbbbbbbbbb-1.webp', nameEn: 'AirPods' },
  { id: 'c1', image: '/uploads/amz-cccccccccc-1.webp', nameEn: 'MacBook' },
];
const ids = diversifyRoundRobinIds(rows);
if (ids.join(',') !== 'a1,b1,c1,a2') {
  console.error('FAIL', ids);
  process.exit(1);
}
const pubs = diversifyPublicProducts([
  { id: 'a1', image: '/uploads/amz-aaaaaaaaaa-1.webp', nameEn: 'Book' },
  { id: 'a2', image: '/uploads/amz-aaaaaaaaaa-2.webp', nameEn: 'Book' },
  { id: 'b1', image: '/uploads/amz-bbbbbbbbbb-1.webp', nameEn: 'AirPods' },
]);
if (pubs.map((p) => p.id).join(',') !== 'a1,b1,a2') {
  console.error('FAIL pubs', pubs);
  process.exit(1);
}
console.log('OK catalogDiversity');
