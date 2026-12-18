import 'package:flutter_test/flutter_test.dart';
import 'package:hisab_kitab/core/csv_safety.dart';
import 'package:hisab_kitab/core/upi.dart';

void main() {
  group('UPI deep link', () {
    test('contains recipient, name, exact amount, INR and note', () {
      final u = buildUpiUri(
        upiId: 'rahul@okaxis',
        name: 'Rahul Sharma',
        amountPaise: 45050,
        note: 'Hisab-Kitab Goa trip',
      );
      expect(u.scheme, 'upi');
      expect(u.host, 'pay');
      expect(u.queryParameters['pa'], 'rahul@okaxis');
      expect(u.queryParameters['pn'], 'Rahul Sharma');
      expect(u.queryParameters['am'], '450.50');
      expect(u.queryParameters['cu'], 'INR');
      expect(u.queryParameters['tn'], 'Hisab-Kitab Goa trip');
    });

    test(
      'spaces are %20 (not +) and special characters survive a round trip',
      () {
        final u = buildUpiUri(
          upiId: 'a.b-c_d@ybl',
          name: 'Rahul & Sons #1',
          amountPaise: 100,
          note: 'Dinner 50% off?',
        );
        final s = u.toString();
        expect(s.contains('+'), isFalse);
        expect(s.contains('%20'), isTrue);
        expect(u.queryParameters['pn'], 'Rahul & Sons #1');
        expect(u.queryParameters['tn'], 'Dinner 50% off?');
        expect(u.queryParameters['pa'], 'a.b-c_d@ybl');
      },
    );

    test('amount is always two decimals, never exponent or float noise', () {
      expect(
        buildUpiUri(
          upiId: 'a@b',
          name: 'x',
          amountPaise: 1,
        ).queryParameters['am'],
        '0.01',
      );
      expect(
        buildUpiUri(
          upiId: 'a@b',
          name: 'x',
          amountPaise: 100000000,
        ).queryParameters['am'],
        '1000000.00',
      );
      expect(
        buildUpiUri(
          upiId: 'a@b',
          name: 'x',
          amountPaise: 10,
        ).queryParameters['am'],
        '0.10',
      );
      expect(
        buildUpiUri(
          upiId: 'a@b',
          name: 'x',
          amountPaise: 33333,
        ).queryParameters['am'],
        '333.33',
      );
    });

    test('note is omitted when empty; UPI id is trimmed', () {
      final u = buildUpiUri(upiId: '  x@upi ', name: 'x', amountPaise: 100);
      expect(u.queryParameters.containsKey('tn'), isFalse);
      expect(u.queryParameters['pa'], 'x@upi');
    });

    test('UPI id validation', () {
      for (final ok in [
        'rahul@okaxis',
        'a.b@ybl',
        '9876543210@paytm',
        'x_y-z@oksbi',
      ]) {
        expect(isValidUpiId(ok), isTrue);
      }
      for (final bad in [
        '',
        'rahul',
        '@bank',
        'rahul@',
        'ra hul@bank',
        'rahul@bank/evil',
        'a@b@c',
        'x@1bank',
      ]) {
        expect(isValidUpiId(bad), isFalse);
      }
    });
  });

  group('CSV formula-injection guard', () {
    test('neutralises every dangerous leading character', () {
      for (final bad in [
        '=SUM(A1)',
        '+1+1',
        '-2+3',
        '@cmd',
        '\t=1',
        '\r=1',
        ' =1',
        '  +1',
        '=HYPERLINK("http://evil","x")',
      ]) {
        expect(csvSafe(bad).startsWith("'"), isTrue);
      }
    });
    test('leaves normal text alone', () {
      for (final ok in [
        'Dinner',
        'Rahul',
        'a=b',
        'x-y',
        'Cab (airport)',
        '₹500 snacks',
        'राहुल',
        '',
      ]) {
        expect(csvSafe(ok), ok);
      }
    });
  });
}
