#!/usr/bin/env node
/** Probe P/{ASIN} CDN + PDP og:image for candidate ASINs. */
const UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

const asins = (process.argv.slice(2).length
  ? process.argv.slice(2)
  : [
      'B07ZPKN6YR',
      'B07ZPKBL9V',
      'B09V3KXJPB',
      'B08CFSZLQ4',
      'B0014C0LSK',
      'B07G5J5Q8X',
      'B08L5WG9W3',
      'B01GI8S1EA',
      'B00CRE4Z2S',
      'B0000C3215',
      'B078GP29T6',
      'B07NYY5YV6',
      'B08N5WRWNW',
      'B09JQMJHXY',
      'B0CWXNS552',
    ]
).map((a) => a.toUpperCase());

async function isJpeg(url) {
  try {
    const r = await fetch(url, {
      headers: { 'User-Agent': UA, Accept: 'image/*,*/*;q=0.8' },
      redirect: 'follow',
    });
    const b = Buffer.from(await r.arrayBuffer());
    if (b.length > 500 && b[0] === 0xff && b[1] === 0xd8) return `jpeg:${b.length}`;
    return `${b.length}b/${r.headers.get('content-type') || '?'}`;
  } catch (e) {
    return `err:${e.message}`;
  }
}

async function probe(asin) {
  const cdn = await isJpeg(`https://m.media-amazon.com/images/P/${asin}.01.LZZZZZZZ.jpg`);
  let title = '-';
  let ogImg = '-';
  let ogJpeg = '-';
  try {
    const r = await fetch(`https://www.amazon.com/dp/${asin}`, {
      headers: { 'User-Agent': UA, 'Accept-Language': 'en-US,en;q=0.9' },
      redirect: 'follow',
    });
    const html = await r.text();
    const tm =
      html.match(/property="og:title"\s+content="([^"]+)"/i) ||
      html.match(/content="([^"]+)"\s+property="og:title"/i);
    const im =
      html.match(/property="og:image"\s+content="([^"]+)"/i) ||
      html.match(/content="([^"]+)"\s+property="og:image"/i);
    title = tm ? tm[1].slice(0, 72) : `http${r.status}`;
    ogImg = im ? im[1].slice(0, 90) : '-';
    if (im?.[1]) ogJpeg = await isJpeg(im[1]);
  } catch (e) {
    title = `err:${e.message}`;
  }
  console.log(`${asin}\tcdn=${cdn}\tog=${ogJpeg}\t${title}\t${ogImg}`);
}

for (const a of asins) {
  await probe(a);
  await new Promise((r) => setTimeout(r, 450));
}
