'use strict';
// Minimal in-memory Firestore double, just enough for the functions under test.
const admin = require('firebase-admin');

const opName = (v) => (v && v.constructor ? v.constructor.name : '');
const isOp = (v, n) => opName(v) === n;

function applyUpdate(existing, upd) {
  const out = { ...(existing || {}) };
  for (const [k, v] of Object.entries(upd)) {
    if (isOp(v, 'ArrayUnionTransform')) {
      const cur = out[k] || [];
      out[k] = [...cur, ...v.elements.filter((e) => !cur.includes(e))];
    } else if (isOp(v, 'ArrayRemoveTransform')) {
      out[k] = (out[k] || []).filter((e) => !v.elements.includes(e));
    } else if (isOp(v, 'DeleteTransform')) {
      delete out[k];
    } else if (isOp(v, 'ServerTimestampTransform')) {
      out[k] = new Date();
    } else {
      out[k] = v;
    }
  }
  return out;
}

class Ref {
  constructor(db, path) {
    this.db = db; this.path = path; this.id = path.split('/').pop();
  }
  async get() {
    const d = this.db.data.get(this.path);
    return { exists: d !== undefined, id: this.id, ref: this, data: () => (d ? { ...d } : undefined) };
  }
  collection(name) { return new Query(this.db, `${this.path}/${name}`, [], null); }
  _setSync(v) { this.db.data.set(this.path, applyUpdate({}, v)); }
  _updateSync(v) {
    if (!this.db.data.has(this.path)) throw new Error(`NOT_FOUND ${this.path}`);
    this.db.data.set(this.path, applyUpdate(this.db.data.get(this.path), v));
  }
  async set(v) { this._setSync(v); }
  async update(v) { this._updateSync(v); }
}

class Query {
  constructor(db, path, filters, lim) { this.db = db; this.path = path; this.filters = filters; this.lim = lim; }
  where(f, op, v) { return new Query(this.db, this.path, [...this.filters, [f, op, v]], this.lim); }
  limit(n) { return new Query(this.db, this.path, this.filters, n); }
  doc(id) { return new Ref(this.db, `${this.path}/${id || `auto${++this.db.n}`}`); }
  async get() {
    let docs = [];
    for (const [k, v] of this.db.data.entries()) {
      if (!k.startsWith(`${this.path}/`)) continue;
      if (k.slice(this.path.length + 1).includes('/')) continue;
      const ok = this.filters.every(([f, op, val]) => {
        if (op === '==') return v[f] === val;
        if (op === 'array-contains') return Array.isArray(v[f]) && v[f].includes(val);
        throw new Error(`unsupported op ${op}`);
      });
      if (ok) { const ref = new Ref(this.db, k); docs.push({ id: ref.id, ref, exists: true, data: () => ({ ...v }) }); }
    }
    if (this.lim != null) docs = docs.slice(0, this.lim);
    return { docs, empty: docs.length === 0, size: docs.length };
  }
}

/** Replaces the methods of the real (cached) default Firestore instance with in-memory ones. */
function install() {
  const fs = admin.firestore();
  fs.data = new Map();
  fs.n = 0;
  fs.doc = (p) => new Ref(fs, p);
  fs.collection = (p) => new Query(fs, p, [], null);
  fs.runTransaction = async (fn) => fn({
    get: async (r) => r.get(),
    set: (r, v) => r._setSync(v),
    update: (r, v) => r._updateSync(v),
  });
  fs.batch = () => {
    const ops = [];
    return { update: (r, v) => ops.push(() => r._updateSync(v)), commit: async () => ops.forEach((f) => f()) };
  };
  fs.recursiveDelete = async (ref) => {
    for (const k of [...fs.data.keys()]) if (k === ref.path || k.startsWith(`${ref.path}/`)) fs.data.delete(k);
  };
  fs.put = (path, v) => fs.data.set(path, v);
  fs.read = (path) => fs.data.get(path);
  fs.reset = () => { fs.data.clear(); };
  return fs;
}

module.exports = { install };
