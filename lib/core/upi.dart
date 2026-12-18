final RegExp upiIdPattern = RegExp(r'^[a-zA-Z0-9.\-_]{2,256}@[a-zA-Z]{2,64}$');

bool isValidUpiId(String v) => upiIdPattern.hasMatch(v.trim());

/// Builds the standard UPI deep link:
/// upi://pay?pa=<vpa>&pn=<name>&am=<amount>&cu=INR&tn=<note>
/// encodeComponent keeps spaces as %20 (some UPI apps mishandle '+').
Uri buildUpiUri({
  required String upiId,
  required String name,
  required int amountPaise,
  String note = '',
}) {
  final amount = (amountPaise / 100).toStringAsFixed(2);
  final b = StringBuffer('upi://pay?')
    ..write('pa=${Uri.encodeComponent(upiId.trim())}')
    ..write('&pn=${Uri.encodeComponent(name)}')
    ..write('&am=$amount')
    ..write('&cu=INR');
  if (note.isNotEmpty) b.write('&tn=${Uri.encodeComponent(note)}');
  return Uri.parse(b.toString());
}
