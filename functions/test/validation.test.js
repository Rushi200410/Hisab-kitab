'use strict';
const { test } = require('node:test');
const assert = require('node:assert');
const { checkExpense, checkSettlement } = require('../validation');

const members = new Set(['a', 'b', 'c']);
const good = () => ({
  amount: 10000, splitType: 'equal', description: 'Dinner',
  payers: { a: 10000 }, splits: { a: 3334, b: 3333, c: 3333 },
});

test('valid expense passes', () => assert.strictEqual(checkExpense(good(), members), null));
test('multi-payer valid', () => {
  const d = good(); d.payers = { a: 4000, b: 6000 };
  assert.strictEqual(checkExpense(d, members), null);
});
test('payers must add up to total', () => {
  const d = good(); d.payers = { a: 9999 };
  assert.match(checkExpense(d, members), /Payer amounts/);
});
test('splits must add up to total', () => {
  const d = good(); d.splits = { a: 5000, b: 4000 };
  assert.match(checkExpense(d, members), /Split amounts/);
});
test('non-member in payers or splits is rejected', () => {
  let d = good(); d.payers = { zed: 10000 };
  assert.match(checkExpense(d, members), /not in the group/);
  d = good(); d.splits = { a: 5000, zed: 5000 };
  assert.match(checkExpense(d, members), /not in the group/);
});
test('rejects zero / negative / fractional / huge / wrong types', () => {
  for (const amount of [0, -5, 12.5, 2000000000, '100', null]) {
    const d = good(); d.amount = amount;
    assert.ok(checkExpense(d, members), `amount ${amount} should be invalid`);
  }
  let d = good(); d.splits = { a: -1, b: 10001 };
  assert.ok(checkExpense(d, members));
  d = good(); d.splitType = 'weird';
  assert.match(checkExpense(d, members), /split type/);
  d = good(); d.description = '   ';
  assert.match(checkExpense(d, members), /description/);
  d = good(); d.payers = {};
  assert.ok(checkExpense(d, members));
});
test('settlements', () => {
  const s = { fromId: 'a', toId: 'b', amount: 100, method: 'upi' };
  assert.strictEqual(checkSettlement(s, members), null);
  assert.match(checkSettlement({ ...s, toId: 'a' }, members), /same person/);
  assert.match(checkSettlement({ ...s, toId: 'zed' }, members), /not in the group/);
  assert.ok(checkSettlement({ ...s, amount: 0 }, members));
  assert.ok(checkSettlement({ ...s, amount: 1.5 }, members));
  assert.match(checkSettlement({ ...s, method: 'bitcoin' }, members), /method/);
});
