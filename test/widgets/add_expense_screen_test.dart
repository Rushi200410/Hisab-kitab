// NOTE: widget tests need the Flutter SDK. Run with `flutter test`.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:hisab_kitab/models/member.dart';
import 'package:hisab_kitab/repositories/group_repository.dart';
import 'package:hisab_kitab/state/group_state.dart';
import 'package:hisab_kitab/ui/screens/add_expense_screen.dart';

Finder _field(String labelStart) => find.byWidgetPredicate(
  (w) =>
      w is TextField && (w.decoration?.labelText ?? '').startsWith(labelStart),
);
Finder _splitInputs() => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.hintText == '0',
);
Finder _save() => find.widgetWithText(FilledButton, 'Save expense');
bool _saveEnabled(WidgetTester t) =>
    t.widget<FilledButton>(_save()).onPressed != null;

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 3200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final state = GroupState(GroupRepository(), 'g1', 'u1', 'Me')
    ..members = const [
      Member(id: 'm1', name: 'Me', uid: 'u1'),
      Member(id: 'm2', name: 'Priya', isGuest: true),
      Member(id: 'm3', name: 'Rahul', isGuest: true),
    ];
  await tester.pumpWidget(
    MaterialApp(
      home: MultiProvider(
        providers: [
          ChangeNotifierProvider<GroupState>.value(value: state),
          Provider<GroupRepository>.value(value: GroupRepository()),
        ],
        child: const AddExpenseScreen(),
      ),
    ),
  );
}

void main() {
  testWidgets('Save is disabled until amount and description are valid', (
    tester,
  ) async {
    await _pump(tester);
    expect(_saveEnabled(tester), isFalse);
    await tester.enterText(_field('Amount'), '300');
    await tester.pump();
    expect(_saveEnabled(tester), isFalse); // still needs a description
    await tester.enterText(_field('Description'), 'Dinner');
    await tester.pump();
    expect(_saveEnabled(tester), isTrue); // equal split among everyone adds up
  });

  testWidgets('zero, negative and malformed amounts are rejected', (
    tester,
  ) async {
    await _pump(tester);
    await tester.enterText(_field('Description'), 'Dinner');
    for (final bad in ['0', '-50', 'abc', '1.234', '']) {
      await tester.enterText(_field('Amount'), bad);
      await tester.pump();
      expect(
        _saveEnabled(tester),
        isFalse,
        reason: 'amount "$bad" must not be saveable',
      );
    }
  });

  testWidgets('Exact split must add up to the bill to the paisa', (
    tester,
  ) async {
    await _pump(tester);
    await tester.enterText(_field('Amount'), '300');
    await tester.enterText(_field('Description'), 'Cab');
    await tester.tap(find.text('Exact'));
    await tester.pump();
    final inputs = _splitInputs();
    expect(inputs, findsNWidgets(3));
    await tester.enterText(inputs.at(0), '100');
    await tester.enterText(inputs.at(1), '100');
    await tester.enterText(inputs.at(2), '99.99');
    await tester.pump();
    expect(_saveEnabled(tester), isFalse);
    expect(find.textContaining('still to assign'), findsOneWidget);
    await tester.enterText(inputs.at(2), '100');
    await tester.pump();
    expect(_saveEnabled(tester), isTrue);
  });

  testWidgets('Percent split must total exactly 100%', (tester) async {
    await _pump(tester);
    await tester.enterText(_field('Amount'), '1000');
    await tester.enterText(_field('Description'), 'Hotel');
    await tester.tap(find.text('%'));
    await tester.pump();
    final inputs = _splitInputs();
    await tester.enterText(inputs.at(0), '50');
    await tester.enterText(inputs.at(1), '30');
    await tester.enterText(inputs.at(2), '10');
    await tester.pump();
    expect(_saveEnabled(tester), isFalse);
    expect(find.textContaining('need 100%'), findsOneWidget);
    await tester.enterText(inputs.at(2), '20');
    await tester.pump();
    expect(_saveEnabled(tester), isTrue);
  });

  testWidgets('Shares split previews proportional amounts', (tester) async {
    await _pump(tester);
    await tester.enterText(_field('Amount'), '300');
    await tester.enterText(_field('Description'), 'Groceries');
    await tester.tap(find.text('Shares'));
    await tester.pump();
    final inputs = _splitInputs();
    await tester.enterText(inputs.at(0), '1');
    await tester.enterText(inputs.at(1), '2');
    await tester.enterText(inputs.at(2), '0');
    await tester.pump();
    expect(find.text('₹100'), findsOneWidget);
    expect(find.text('₹200'), findsOneWidget);
    expect(_saveEnabled(tester), isTrue);
  });

  testWidgets('Multiple payers must add up to the total', (tester) async {
    await _pump(tester);
    await tester.enterText(_field('Amount'), '300');
    await tester.enterText(_field('Description'), 'Fuel');
    await tester.tap(find.text('Multiple payers'));
    await tester.pump();
    final payerFields = find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          w.decoration?.prefixText == '₹ ' &&
          w.decoration?.hintText == '0',
    );
    await tester.enterText(payerFields.at(0), '100');
    await tester.enterText(payerFields.at(1), '100');
    await tester.pump();
    expect(_saveEnabled(tester), isFalse);
    await tester.enterText(payerFields.at(1), '200');
    await tester.pump();
    expect(_saveEnabled(tester), isTrue);
  });

  testWidgets('deselecting everyone blocks saving', (tester) async {
    await _pump(tester);
    await tester.enterText(_field('Amount'), '300');
    await tester.enterText(_field('Description'), 'Snacks');
    await tester.tap(find.text('None'));
    await tester.pump();
    expect(_saveEnabled(tester), isFalse);
  });
}
