#!/usr/bin/env node
/** Brute-probe ASIN image endpoints (CDN + adsystem). No PDP required. */
const UA =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

const asins = [
  // Known good controls
  'B09JQMJHXY',
  'B09V3KXJPB',
  'B08CFSZLQ4',
  'B0CWXNS552',
  'B07ZPKN6YR',
  // Footwear / fashion candidates (popular DPs historically)
  'B0014C0LSK',
  'B01GI8S1EA',
  'B00CRE4Z2S',
  'B0000C3215',
  'B07NYY5YV6',
  'B078GP29T6',
  'B01N5UOYC2',
  'B07G6Y2P4H',
  'B08L3S9K7X',
  'B07TD8L8J1',
  'B07N7R6H62',
  'B08BX6K7N7',
  'B07XJ8C8F5',
  'B08HJZP3YQ',
  'B09B8V5QM8',
  'B08Y1HNB4S',
  'B09B96TG33',
  'B07FQ4Q7MG',
  'B08N5WRWNW',
  'B0BDHWDR12',
  'B07PXGQC1Q',
  'B0BSHF7WHW',
  'B0BDJ279KF',
  'B08C1W5N87',
  'B08F7PTF54',
  'B07H7MGGR8',
  'B07TWFYLLC',
  'B07H9PZ42W',
  'B00TTD9BRC',
  'B07RF3J6K4',
  'B08MQZXN1X',
  'B07S92HPBC',
  'B09XS7JWHH',
  'B0B7CPSN2P',
  'B0B7BP6CJN',
  'B0C7CWL8R9',
  'B0CRJ1F2QN',
  'B0CHX1W1XY',
  'B0D1XD1ZV3',
  'B0BSHF7LLM',
  'B09G9HD6DP',
  'B0CMPMY9ZZ',
  'B0C1H26C46',
  'B0B2SH4CN6',
  'B09BSBBP7Q',
  'B079QYYGFK',
  'B08KTZ8249',
  'B07FZ8S74R',
  'B00FLYWNYQ',
  'B09B8RRTFS',
  'B08PZHYWJS',
  'B09BKCDXZC',
  'B08C7KG5LP',
  'B07H65KP63',
  'B07H8QMZPV',
  'B07S85TPLG',
  'B07G9QWXXH',
  'B07WDP2Q6H',
  'B07G3YNLJB',
  'B00004OCIP',
  'B00006JSUA',
  'B0000CF3Q6',
  'B00004SABB',
  'B07SRM5CJQ',
  'B07T9BQQK9',
  'B07PFFMPM9',
  // Extra shoe/sandal/slipper guesses from common catalogs
  'B08CF6WF9K',
  'B07S65V8Y7',
  'B09V3FPL2T',
  'B0B6Y3Q8X8',
  'B07ZPKBL9V',
  'B08L5WG9W3',
  'B09B8V1V8V',
  'B01M0QJQVZ',
  'B07W7K5Q8X',
  'B0009PUQPY',
  'B0009V1YR8',
  'B000052Y5O',
  'B00006ADEL',
  'B00006IEEV',
  'B00004YVAO',
  'B00006IFAH',
];

function urls(asin) {
  return [
    ['P', `https://m.media-amazon.com/images/P/${asin}.01.LZZZZZZZ.jpg`],
    ['Psc', `https://m.media-amazon.com/images/P/${asin}.01._SCLZZZZZZZ_.jpg`],
    ['ads', `https://ws-na.amazon-adsystem.com/widgets/q?_encoding=UTF8&MarketPlace=US&ASIN=${asin}&ServiceVersion=20070822&ID=AsinImage&WS=1&Format=_SL500_`],
  ];
}

async function check(url) {
  try {
    const r = await fetch(url, {
      headers: { 'User-Agent': UA, Accept: 'image/*,*/*;q=0.8' },
      redirect: 'follow',
    });
    const b = Buffer.from(await r.arrayBuffer());
    const ok = b.length > 500 && b[0] === 0xff && b[1] === 0xd8;
    return { ok, len: b.length, type: r.headers.get('content-type') || '?', final: r.url };
  } catch (e) {
    return { ok: false, len: 0, type: e.message, final: '' };
  }
}

const good = [];
for (const asin of asins) {
  let hit = null;
  for (const [label, url] of urls(asin)) {
    const r = await check(url);
    if (r.ok) {
      hit = { label, len: r.len, final: r.final.slice(0, 100) };
      break;
    }
  }
  if (hit) {
    good.push(asin);
    console.log(`[ok] ${asin} via=${hit.label} ${hit.len}B`);
  } else {
    process.stdout.write('x');
  }
  await new Promise((r) => setTimeout(r, 80));
}
console.log('');
console.log(JSON.stringify({ good: good.length, asins: good }, null, 2));
