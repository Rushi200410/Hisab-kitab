import 'package:cloud_functions/cloud_functions.dart';

import '../core/categories.dart';
import '../models/expense.dart';

class AiException implements Exception {
  AiException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// What the AI understood from a sentence like
/// "Dinner 1800, I paid, split with Rahul and Priya".
class ParsedExpense {
  const ParsedExpense({
    required this.description,
    required this.amountPaise,
    required this.category,
    required this.paidBy,
    required this.splitType,
    required this.participants,
  });

  final String description;
  final int amountPaise;
  final String category;
  final String paidBy; // member name or "me"
  final SplitType splitType;

  /// (name or "me") -> value (rupees / percent / shares; null for equal)
  final List<ParsedParticipant> participants;
}

class ParsedParticipant {
  const ParsedParticipant(this.name, this.value);
  final String name;
  final double? value;
}

/// Thin client for the AI Cloud Functions. The AI key never touches the app.
class AiService {
  AiService([FirebaseFunctions? fn])
    : _fn = fn ?? FirebaseFunctions.instanceFor(region: 'asia-south1');

  final FirebaseFunctions _fn;

  Future<String> tripSummary(Map<String, dynamic> digest) async {
    try {
      final res = await _fn
          .httpsCallable(
            'tripSummary',
            options: HttpsCallableOptions(timeout: const Duration(seconds: 60)),
          )
          .call(<String, dynamic>{'digest': digest});
      final data = Map<String, dynamic>.from(res.data as Map);
      return (data['summary'] as String?)?.trim() ?? '';
    } on FirebaseFunctionsException catch (e) {
      throw AiException(_friendly(e));
    } catch (_) {
      throw AiException('AI features need an internet connection.');
    }
  }

  Future<ParsedExpense> parseExpense({
    required String text,
    required List<String> memberNames,
    required String meName,
  }) async {
    try {
      final res = await _fn
          .httpsCallable(
            'parseExpense',
            options: HttpsCallableOptions(timeout: const Duration(seconds: 30)),
          )
          .call(<String, dynamic>{
            'text': text,
            'members': memberNames,
            'meName': meName,
          });
      final d = Map<String, dynamic>.from(res.data as Map);
      final amount = (d['amount'] as num).toDouble();
      final category = d['category'] as String? ?? 'other';
      return ParsedExpense(
        description: (d['description'] as String?) ?? 'Expense',
        amountPaise: (amount * 100).round(),
        category: Categories.all.any((c) => c.id == category)
            ? category
            : 'other',
        paidBy: (d['paidBy'] as String?) ?? 'me',
        splitType: SplitTypeX.parse(d['splitType'] as String?),
        participants: ((d['participants'] as List?) ?? const [])
            .map((p) {
              final m = Map<String, dynamic>.from(p as Map);
              return ParsedParticipant(
                (m['name'] as String?) ?? '',
                (m['value'] as num?)?.toDouble(),
              );
            })
            .where((p) => p.name.isNotEmpty)
            .toList(),
      );
    } on FirebaseFunctionsException catch (e) {
      throw AiException(_friendly(e));
    } catch (_) {
      throw AiException(
        'Could not understand that. Try rephrasing, or fill the form manually.',
      );
    }
  }

  static String _friendly(FirebaseFunctionsException e) {
    switch (e.code) {
      case 'resource-exhausted':
      case 'failed-precondition':
      case 'invalid-argument':
        return e.message ?? 'Request rejected.';
      case 'unauthenticated':
        return 'Please sign in again.';
      case 'unavailable':
      case 'deadline-exceeded':
        return 'AI is unreachable right now (are you online?).';
    }
    return e.message ?? 'AI request failed.';
  }
}
