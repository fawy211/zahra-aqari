import 'package:flutter/services.dart';

/// Formats integer input with thousands separators while preserving cursor position.
class ThousandsSeparatorInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }
    final digitsBeforeCursor = newValue.text
        .substring(0, newValue.selection.baseOffset.clamp(0, newValue.text.length).toInt())
        .replaceAll(RegExp(r'[^0-9]'), '')
        .length;
    final formatted = formatGroupedNumber(digits);
    var cursor = 0;
    var countedDigits = 0;
    while (cursor < formatted.length && countedDigits < digitsBeforeCursor) {
      if (RegExp(r'[0-9]').hasMatch(formatted[cursor])) countedDigits++;
      cursor++;
    }
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: cursor),
    );
  }
}

String formatGroupedNumber(String value) {
  final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return '';
  final result = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) result.write(',');
    result.write(digits[i]);
  }
  return result.toString();
}

double? parseGroupedNumber(String? value) {
  if (value == null) return null;
  return double.tryParse(value.replaceAll(',', '').trim());
}
