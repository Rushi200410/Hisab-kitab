import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../core/money.dart';
import '../models/app_user.dart';
import '../models/expense.dart';
import '../models/group.dart';
import '../models/history_entry.dart';
import '../models/member.dart';
import '../models/parse_utils.dart';
import '../models/settlement.dart';
import '../services/write_errors.dart';

/// All group data access.
///
/// OFFLINE-FIRST: Firestore persistence is enabled in main.dart, so every write
/// below is applied to the local cache immediately and synced when the network
/// returns. We therefore never `await` a write (the future only completes once
/// the SERVER acknowledges it, which never happens offline) — we fire it and
/// the live streams update instantly from the local cache. Each model exposes
/// `pending` (metadata.hasPendingWrites) so the UI can show "not synced yet".
class GroupRepository {
  GroupRepository([FirebaseFirestore? fs]) : _injected = fs;

  final FirebaseFirestore? _injected;

  /// Resolved lazily so the repository can be constructed in widget tests
  /// without Firebase being initialised.
  FirebaseFirestore get _db => _injected ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _groups =>
      _db.collection('groups');
  DocumentReference<Map<String, dynamic>> _group(String id) => _groups.doc(id);

  static String _newInviteCode() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // no 0/O/1/I
    final r = Random.secure();
    return List.generate(8, (_) => alphabet[r.nextInt(alphabet.length)]).join();
  }

  // ------------------------------------------------------------------ streams

  Stream<List<Group>> watchGroups(String uid) => _groups
      .where('memberUids', arrayContains: uid)
      .snapshots(includeMetadataChanges: true)
      .map((s) {
        final list = s.docs.map(Group.fromDoc).toList();
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return list;
      });

  Stream<Group?> watchGroup(String id) =>
      _group(id)
          .snapshots(includeMetadataChanges: true)
          .map((d) => d.exists ? Group.fromDoc(d) : null);

  Stream<List<Member>> watchMembers(String gid) =>
      _group(gid)
          .collection('members')
          .snapshots(includeMetadataChanges: true)
          .map((s) => s.docs.map(Member.fromDoc).toList());

  Stream<List<Expense>> watchExpenses(String gid) =>
      _group(gid)
          .collection('expenses')
          .orderBy('date', descending: true)
          .snapshots(includeMetadataChanges: true)
          .map((s) => s.docs.map(Expense.fromDoc).toList());

  Stream<List<Settlement>> watchSettlements(String gid) =>
      _group(gid)
          .collection('settlements')
          .orderBy('date', descending: true)
          .snapshots(includeMetadataChanges: true)
          .map((s) => s.docs.map(Settlement.fromDoc).toList());

  Stream<List<HistoryEntry>> watchHistory(String gid, String expenseId) =>
      _group(gid)
          .collection('expenses')
          .doc(expenseId)
          .collection('history')
          .orderBy('at', descending: true)
          .snapshots()
          .map((s) => s.docs.map(HistoryEntry.fromDoc).toList());

  // ------------------------------------------------------------------ groups & members

  /// Creates the group and the creator's member record atomically. Works offline.
  String createGroup({
    required String name,
    required String emoji,
    required AppUser me,
  }) {
    final ref = _groups.doc();
    final memberRef = ref.collection('members').doc();
    final batch = _db.batch();
    batch.set(ref, {
      'name': name.trim(),
      'emoji': emoji,
      'createdBy': me.uid,
      'memberUids': [me.uid],
      'inviteCode': _newInviteCode(),
      'createdAt': Timestamp.now(),
    });
    batch.set(
      memberRef,
      Member(
        id: memberRef.id,
        name: me.name,
        uid: me.uid,
        isGuest: false,
        email: me.email,
        phone: me.phone,
        upiId: me.upiId,
      ).toMap(),
    );
    fireWrite(batch.commit(), 'createGroup');
    return ref.id;
  }

  /// Adds a friend by name only — no account needed. Claimable later via invite code.
  String addGuest(
    String gid, {
    required String name,
    String? email,
    String? phone,
    String? upiId,
  }) {
    final ref = _group(gid).collection('members').doc();
    fireWrite(
      ref.set({
        'name': name.trim(),
        'uid': null,
        'isGuest': true,
        'email': nullIfEmpty(email)?.toLowerCase(),
        'phone': nullIfEmpty(phone),
        'upiId': nullIfEmpty(upiId),
      }),
      'addGuest',
    );
    return ref.id;
  }

  void updateMember(String gid, Member m) {
    fireWrite(
      _group(gid).collection('members').doc(m.id).update({
        'name': m.name.trim(),
        'email': nullIfEmpty(m.email)?.toLowerCase(),
        'phone': nullIfEmpty(m.phone),
        'upiId': nullIfEmpty(m.upiId),
      }),
      'updateMember',
    );
  }

  /// Archive / unarchive (creator only, enforced by security rules). Archived
  /// groups are read-only but keep every balance and history record.
  void setGroupArchived(String gid, bool archived) {
    fireWrite(_group(gid).update({'archived': archived}), 'archive');
  }

  // ------------------------------------------------------------------ expenses (with audit trail)

  String addExpense(
    String gid,
    Expense e, {
    required String byUid,
    required String byName,
  }) {
    final ref = _group(gid).collection('expenses').doc();
    final hist = ref.collection('history').doc();
    final batch = _db.batch();
    batch.set(ref, e.toMap());
    batch.set(
      hist,
      HistoryEntry.create(
        action: 'created',
        byUid: byUid,
        byName: byName,
        summary: 'Added "${e.description}" for ${Money.format(e.amount)}',
        snapshot: e.toMap(),
      ),
    );
    fireWrite(batch.commit(), 'addExpense');
    return ref.id;
  }

  void updateExpense(
    String gid, {
    required Expense old,
    required Expense updated,
    required String byUid,
    required String byName,
  }) {
    final ref = _group(gid).collection('expenses').doc(old.id);
    final hist = ref.collection('history').doc();
    final changes = _describeChanges(old, updated);
    final batch = _db.batch();
    // rev + 1: the server rejects this edit if the expense changed since `old` was loaded.
    final next = <String, dynamic>{...updated.toMap(), 'rev': old.rev + 1};
    batch.set(ref, next);
    batch.set(
      hist,
      HistoryEntry.create(
        action: 'edited',
        byUid: byUid,
        byName: byName,
        summary: changes.isEmpty ? 'Saved without changes' : changes.join('; '),
        snapshot: next,
      ),
    );
    fireWrite(batch.commit(), 'updateExpense');
  }

  /// Soft delete / restore – nothing is ever lost, and history records who did it.
  void setExpenseDeleted(
    String gid,
    Expense e, {
    required bool deleted,
    required String byUid,
    required String byName,
  }) {
    final ref = _group(gid).collection('expenses').doc(e.id);
    final hist = ref.collection('history').doc();
    final batch = _db.batch();
    batch.update(ref, {
      'deleted': deleted,
      'updatedAt': Timestamp.now(),
      'rev': e.rev + 1,
    });
    batch.set(
      hist,
      HistoryEntry.create(
        action: deleted ? 'deleted' : 'restored',
        byUid: byUid,
        byName: byName,
        summary: deleted
            ? 'Deleted "${e.description}" (${Money.format(e.amount)})'
            : 'Restored "${e.description}" (${Money.format(e.amount)})',
        snapshot: e.toMap(),
      ),
    );
    fireWrite(batch.commit(), 'setExpenseDeleted');
  }

  static List<String> _describeChanges(Expense a, Expense b) {
    final out = <String>[];
    if (a.description != b.description) {
      out.add('Description "${a.description}" → "${b.description}"');
    }
    if (a.amount != b.amount) {
      out.add('Amount ${Money.format(a.amount)} → ${Money.format(b.amount)}');
    }
    if (a.category != b.category)
      out.add('Category ${a.category} → ${b.category}');
    if (a.date != b.date) out.add('Date changed');
    if (!mapEquals(a.payers, b.payers)) out.add('Payers changed');
    if (a.splitType != b.splitType) {
      out.add('Split ${a.splitType.label} → ${b.splitType.label}');
    } else if (!mapEquals(a.splits, b.splits)) {
      out.add('Split amounts changed');
    }
    return out;
  }

  // ------------------------------------------------------------------ settlements

  String addSettlement(String gid, Settlement s) {
    final ref = _group(gid).collection('settlements').doc();
    fireWrite(ref.set(s.toMap()), 'addSettlement');
    return ref.id;
  }

  void setSettlementDeleted(String gid, String settlementId, bool deleted) {
    fireWrite(
      _group(gid)
          .collection('settlements')
          .doc(settlementId)
          .update({'deleted': deleted}),
      'setSettlementDeleted',
    );
  }
}
