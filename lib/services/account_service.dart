import 'package:cloud_functions/cloud_functions.dart';

class AccountException implements Exception {
  AccountException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Permanently deletes the signed-in account (server-side). Your name stays in
/// shared groups as an anonymous guest so other people's balances remain correct.
class AccountService {
  AccountService([FirebaseFunctions? fn])
    : _fn = fn ?? FirebaseFunctions.instanceFor(region: 'asia-south1');

  final FirebaseFunctions _fn;

  Future<void> deleteAccount() async {
    try {
      await _fn
          .httpsCallable(
            'deleteAccount',
            options: HttpsCallableOptions(
              timeout: const Duration(seconds: 120),
            ),
          )
          .call();
    } on FirebaseFunctionsException catch (e) {
      throw AccountException(e.message ?? 'Could not delete the account.');
    } catch (_) {
      throw AccountException(
        'Deleting your account needs an internet connection.',
      );
    }
  }
}
