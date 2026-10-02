import assert from 'node:assert/strict';
import { detectDeviceFromHeaders } from '../src/utils/deviceDetect.js';

const androidPhone = detectDeviceFromHeaders({
  headers: {
    'user-agent':
      'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
    'sec-ch-ua-mobile': '?1',
    'sec-ch-ua-platform': '"Android"'
  }
});
assert.equal(androidPhone.device, 'phone');
assert.equal(androidPhone.platform, 'android');
assert.equal(androidPhone.showApk, true);
assert.equal(androidPhone.preferMobileHost, true);

const desktopNarrow = detectDeviceFromHeaders({
  headers: {
    'user-agent':
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
    'sec-ch-ua-mobile': '?0',
    'sec-ch-ua-platform': '"Windows"'
  }
});
assert.equal(desktopNarrow.device, 'pc');
assert.equal(desktopNarrow.showApk, false);
assert.equal(desktopNarrow.preferMobileHost, false);

const iphone = detectDeviceFromHeaders({
  headers: {
    'user-agent':
      'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1',
    'sec-ch-ua-mobile': '?1',
    'sec-ch-ua-platform': '"iOS"'
  }
});
assert.equal(iphone.preferMobileHost, true);
assert.equal(iphone.showApk, false);

const m2w = detectDeviceFromHeaders({
  headers: {
    'user-agent':
      'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
    'sec-ch-ua-mobile': '?1',
    'sec-ch-ua-platform': '"Android"'
  },
  query: { m2w: '1' }
});
assert.equal(m2w.preferMobileHost, false);
assert.equal(m2w.showApk, false);

console.log('deviceDetect ok');
