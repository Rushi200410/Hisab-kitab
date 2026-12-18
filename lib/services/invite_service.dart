import 'package:cloud_functions/cloud_functions.dart';

class GuestOption {
  const GuestOption(this.id, this.name);
  final String id;
  final String name;
}

class InvitePreview {
  const InvitePreview({
    required this.name,
    required this.emoji,
    required this.memberCount,
    required this.guests,
  });
  final String name;
  final String emoji;
  final int memberCount;
  final List<GuestOption> guests;
}

class InviteException implements Exception {
  InviteException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Joining needs the network (it is a trusted server-side operation).
class InviteService {
  InviteService([FirebaseFunctions? fn])
    : _fn = fn ?? FirebaseFunctions.instanceFor(region: 'asia-south1');

  final FirebaseFunctions _fn;

  Future<InvitePreview> preview(String code) async {
    try {
      final res = await _fn.httpsCallable('previewGroup').call(
        <String, dynamic>{'code': code.trim().toUpperCase()},
      );
      final d = Map<String, dynamic>.from(res.data as Map);
      return InvitePreview(
        name: d['name'] as String? ?? 'Group',
        emoji: d['emoji'] as String? ?? '👥',
        memberCount: (d['memberCount'] as num?)?.toInt() ?? 0,
        guests: ((d['guests'] as List?) ?? const []).map((g) {
          final m = Map<String, dynamic>.from(g as Map);
          return GuestOption(
            m['id'] as String,
            m['name'] as String? ?? 'Guest',
          );
        }).toList(),
      );
    } on FirebaseFunctionsException catch (e) {
      throw InviteException(e.message ?? 'Could not look up that code.');
    } catch (_) {
      throw InviteException('You need an internet connection to join a group.');
    }
  }

  /// Returns the joined group's id.
  Future<String> join(String code, {String? claimMemberId}) async {
    try {
      final res = await _fn.httpsCallable('joinGroup').call(<String, dynamic>{
        'code': code.trim().toUpperCase(),
        'claimMemberId': claimMemberId,
      });
      final d = Map<String, dynamic>.from(res.data as Map);
      return d['groupId'] as String;
    } on FirebaseFunctionsException catch (e) {
      throw InviteException(e.message ?? 'Could not join the group.');
    } catch (_) {
      throw InviteException('You need an internet connection to join a group.');
    }
  }
}
