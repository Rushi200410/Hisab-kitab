/// Neutralises spreadsheet formula injection (CWE-1236).
///
/// Excel, LibreOffice and Google Sheets execute cells that start with
/// `=`, `+`, `-`, `@` (and tab / CR, which some versions strip before
/// evaluating). A friend who names an expense `=HYPERLINK("http://evil",...)`
/// must not be able to run it on whoever opens the exported CSV, so any such
/// user-typed text is prefixed with an apostrophe. Numeric columns are written
/// from integers by the exporter and never pass through here.
String csvSafe(String s) {
  if (s.isEmpty) return s;
  const risky = ['=', '+', '-', '@', '\t', '\r', '\n'];
  final trimmed = s.trimLeft();
  final firstTrimmed = trimmed.isEmpty ? '' : trimmed[0];
  if (risky.contains(s[0]) ||
      (firstTrimmed.isNotEmpty && risky.contains(firstTrimmed))) {
    return "'$s";
  }
  return s;
}
