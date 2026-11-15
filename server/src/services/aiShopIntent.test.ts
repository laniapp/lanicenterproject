import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import {
  extractOrderCode,
  inventedPrices,
  kurdishReplyProblems,
  parseQty,
  parseShopFollow,
} from './aiShopIntent.js';

describe('shop follow-ups', () => {
  it('reads two of those as quantity 2', () => {
    assert.equal(parseShopFollow('two of those')?.kind, 'qty');
    assert.equal(parseQty('two of those'), 2);
    assert.equal(parseQty('دوو دانە'), 2);
  });

  it('keeps cheaper, remove, and compare distinct', () => {
    assert.equal(parseShopFollow('the cheaper one')?.kind, 'cheaper');
    assert.equal(parseShopFollow('remove it')?.kind, 'remove');
    assert.equal(parseShopFollow('compare these')?.kind, 'compare');
  });

  it('does not treat a greeting as a shop command', () => {
    assert.equal(parseShopFollow('choni'), null);
    assert.equal(parseShopFollow('چۆنی'), null);
  });

  it('reads Latin Sorani cancel as cancel', () => {
    assert.equal(parseShopFollow('dawakaryyakam hallbwashenarawa')?.kind, 'cancel');
  });

  it('reads spaced Latin please-cancel as cancel', () => {
    assert.equal(parseShopFollow('tkaya hally bwashena')?.kind, 'cancel');
  });

  it('reads a named order cancel instead of a product code', () => {
    const text = 'داواکاری C355DBF ھەڵبوەشێنەرەوە';
    assert.equal(parseShopFollow(text)?.kind, 'cancel');
    assert.equal(extractOrderCode(text), 'C355DBF');
  });
});

describe('Badini guard', () => {
  it('rejects Sorani suffixes in a Badini reply', () => {
    const problems = kurdishReplyProblems('bad', 'ئەم کاڵایەکە دەکڕم');
    assert.ok(problems.includes('sorani-in-badini'));
  });

  it('accepts a Badini sentence', () => {
    const problems = kurdishReplyProblems(
      'bad',
      'مە ئەڤ کاڵایە خستە سەبەتێ. نوکە دچیتە پارەدانێ.'
    );
    assert.deepEqual(problems, []);
  });

  it('rejects Arabic kaf', () => {
    assert.ok(kurdishReplyProblems('ckb', 'كاڵا').includes('arabic-letter'));
  });
});

describe('grounding', () => {
  it('flags a price that is not in the facts', () => {
    const invented = inventedPrices('نرخەکە 25000 دینارە', [15000]);
    assert.deepEqual(invented, [25000]);
  });

  it('allows a price that is in the facts', () => {
    assert.deepEqual(inventedPrices('نرخ 15,000 دینار', [15000]), []);
  });
});
