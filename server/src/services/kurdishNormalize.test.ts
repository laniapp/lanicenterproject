import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import {
  normalizeKurdishText,
  resolveKurdishDialect,
} from './kurdishNormalize.js';

describe('normalizeKurdishText', () => {
  it('replaces Arabic/Persian lookalikes (Sorani sample)', () => {
    // ك ي ة أ إ ؤ + final ه as vowel
    const dirty =
      'داواكاري\u064A\u0629 ل\u0647\u200cلاي\u0646 فر\u0624شيار\u0647';
    const out = normalizeKurdishText(dirty);
    assert.equal(out.includes('\u0643'), false, 'no Arabic kaf');
    assert.equal(out.includes('\u064A'), false, 'no Arabic yeh');
    assert.equal(out.includes('\u0629'), false, 'no teh marbuta');
    assert.equal(out.includes('\u0624'), false, 'no waw with hamza');
    assert.ok(out.includes('\u06A9') || /ک/.test(out));
    assert.ok(out.includes('\u06CC') || /ی/.test(out));
  });

  it('keeps a native Badini marketplace sentence clean', () => {
    const good =
      'فرۆشیاری داواکارییا تە فرێکرییە و ب زووترین دەم دێ گەهیتە دەستێ تە.';
    const out = normalizeKurdishText(good);
    assert.equal(out.includes('\u0643'), false);
    assert.equal(out.includes('\u064A'), false);
    assert.equal(out.includes('\u0629'), false);
    assert.match(out, /فرۆشیاری/);
    assert.match(out, /داواکارییا/);
  });

  it('strips ZWNJ after vowel ە', () => {
    assert.equal(normalizeKurdishText('باشە\u200c'), 'باشە');
  });

  it('maps أ/إ to ئـ + vowel', () => {
    assert.equal(normalizeKurdishText('\u0623مە'), 'ئامە');
    assert.equal(normalizeKurdishText('\u0625مڕۆ'), 'ئیمڕۆ');
  });

  it('resolves dialects', () => {
    assert.equal(resolveKurdishDialect('ckb'), 'ckb');
    assert.equal(resolveKurdishDialect('bad'), 'badini');
    assert.equal(resolveKurdishDialect('kmr-Arab'), 'badini');
    assert.equal(resolveKurdishDialect('ku-badini'), 'badini');
  });
});
