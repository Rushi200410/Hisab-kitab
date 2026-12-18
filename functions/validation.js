'use strict';

/**
 * Server-side validation of financial records. Security rules cannot sum map
 * values, so a Firestore trigger (index.js) re-checks every expense and
 * settlement with these functions and flags inconsistent ones (`invalid: true`).
 * Clients exclude flagged records from balances and show a warning.
 */

const MAX_PAISE = 1000000000; // ₹1 crore
const SPLIT_TYPES = ['equal', 'exact', 'percent', 'shares'];

const isPosInt = (n) => Number.isInteger(n) && n > 0;

function sumMap(m, memberIds, label, allowZero) {
  if (!m || typeof m !== 'object' || Array.isArray(m)) return { error: `${label} are missing` };
  let sum = 0;
  let positive = 0;
  for (const [id, v] of Object.entries(m)) {
    if (!memberIds.has(id)) return { error: `${label} include someone who is not in the group` };
    if (!Number.isInteger(v) || v < 0 || (!allowZero && v === 0)) {
      return { error: `${label} contain an invalid amount` };
    }
    sum += v;
    if (v > 0) positive += 1;
  }
  return { sum, positive };
}

/** Returns null if valid, otherwise a short human-readable reason. */
function checkExpense(d, memberIds) {
  if (!d || typeof d !== 'object') return 'Malformed expense';
  if (!isPosInt(d.amount) || d.amount > MAX_PAISE) return 'Invalid total amount';
  if (!SPLIT_TYPES.includes(d.splitType)) return 'Invalid split type';
  if (typeof d.description !== 'string' || !d.description.trim()) return 'Missing description';
  const p = sumMap(d.payers, memberIds, 'Payers', false);
  if (p.error) return p.error;
  if (p.positive === 0) return 'Nobody is marked as paying';
  if (p.sum !== d.amount) return 'Payer amounts do not add up to the total';
  const s = sumMap(d.splits, memberIds, 'Splits', true);
  if (s.error) return s.error;
  if (s.positive === 0) return 'Nobody owes anything';
  if (s.sum !== d.amount) return 'Split amounts do not add up to the total';
  return null;
}

function checkSettlement(d, memberIds) {
  if (!d || typeof d !== 'object') return 'Malformed payment';
  if (!isPosInt(d.amount) || d.amount > MAX_PAISE) return 'Invalid payment amount';
  if (typeof d.fromId !== 'string' || typeof d.toId !== 'string') return 'Missing payer or receiver';
  if (d.fromId === d.toId) return 'Payer and receiver are the same person';
  if (!memberIds.has(d.fromId) || !memberIds.has(d.toId)) return 'Payment involves someone who is not in the group';
  if (d.method !== 'cash' && d.method !== 'upi') return 'Unknown payment method';
  return null;
}

module.exports = { checkExpense, checkSettlement, MAX_PAISE };
