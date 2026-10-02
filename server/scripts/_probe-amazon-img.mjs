#!/usr/bin/env node
/** Probe Amazon image URL patterns for a known ASIN. */
const ASIN = process.argv[2] || 'B0BDHWDR12';
const patterns = [
  `https://m.media-amazon.com/images/P/${ASIN}.01.LZZZZZZZ.jpg`,
  `https://m.media-amazon.com/images/P/${ASIN}.01._SCLZZZZZZZ_.jpg`,
  `https://images-na.ssl-images-amazon.com/images/P/${ASIN}.01.LZZZZZZZ.jpg`,
  `https://images-eu.ssl-images-amazon.com/images/P/${ASIN}.01.LZZZZZZZ.jpg`,
  `https://images-na.ssl-images-amazon.com/images/P/${ASIN}.01._SCLZZZZZZZ_SX300_.jpg`,
  `https://ws-na.amazon-adsystem.com/widgets/q?_encoding=UTF8&MarketPlace=US&ASIN=${ASIN}&ServiceVersion=20070822&ID=AsinImage&WS=1&Format=_SL500_`,
  `https://images.amazon.com/images/P/${ASIN}.01.LZZZZZZZ.jpg`,
];

async function probe(url) {
  try {
    const r = await fetch(url, {
      method: 'GET',
      redirect: 'follow',
      headers: {
        'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
        Accept: 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
      },
    });
    const buf = Buffer.from(await r.arrayBuffer());
    return {
      status: r.status,
      type: r.headers.get('content-type'),
      bytes: buf.length,
      final: r.url,
      magic: buf.slice(0, 3).toString('hex'),
    };
  } catch (e) {
    return { error: String(e.message || e) };
  }
}

console.log('ASIN', ASIN);
for (const u of patterns) {
  const r = await probe(u);
  console.log(JSON.stringify({ url: u.slice(0, 90), ...r }));
}
