import 'package:flutter/services.dart';

class CurrencyInputFormatter extends TextInputFormatter {
  const CurrencyInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.composing.isCollapsed) return newValue;

    final digitsBeforeCaret = _digitsBeforeCaret(newValue);
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final formatted = _groupDigits(digits);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(
        offset: _offsetAfterDigits(formatted, digitsBeforeCaret),
      ),
    );
  }
}

class QuantityInputFormatter extends TextInputFormatter {
  const QuantityInputFormatter({this.allowNegative = false});

  final bool allowNegative;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.composing.isCollapsed) return newValue;
    final caret = newValue.selection.extentOffset.clamp(
      0,
      newValue.text.length,
    );
    final raw = newValue.text;
    final negative = allowNegative && raw.trimLeft().startsWith('-');
    final commaIndex = raw.indexOf(',');
    final dotIsDecimal = commaIndex < 0 && _usesDotAsDecimal(raw);
    final decimalIndex = commaIndex >= 0
        ? commaIndex
        : dotIsDecimal
        ? raw.lastIndexOf('.')
        : -1;
    final hasDecimal = decimalIndex >= 0;
    final integerPart = hasDecimal ? raw.substring(0, decimalIndex) : raw;
    final fractionPart = hasDecimal ? raw.substring(decimalIndex + 1) : '';
    final integerDigitsBeforeCaret = raw
        .substring(0, caret.clamp(0, hasDecimal ? decimalIndex : caret))
        .replaceAll(RegExp(r'\D'), '')
        .length;
    final hasDecimalBeforeCaret = hasDecimal && caret > decimalIndex;
    final decimalCountBeforeCaret = hasDecimalBeforeCaret
        ? raw
              .substring(decimalIndex + 1, caret)
              .replaceAll(RegExp(r'\D'), '')
              .length
        : 0;
    final integerDigits = integerPart
        .replaceAll('.', '')
        .replaceAll(RegExp(r'\D'), '');
    final fractionDigits = fractionPart.replaceAll(RegExp(r'\D'), '');
    final formattedInteger = _groupDigits(
      integerDigits.isEmpty && hasDecimal ? '0' : integerDigits,
    );
    final formatted =
        '${negative ? '-' : ''}$formattedInteger'
        '${hasDecimal ? ',$fractionDigits' : ''}';
    final newCaret = hasDecimalBeforeCaret
        ? formatted.indexOf(',') + 1 + decimalCountBeforeCaret
        : _offsetAfterDigits(
            formatted,
            integerDigitsBeforeCaret,
            skipLeadingSign: negative,
          );
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(
        offset: newCaret.clamp(negative ? 1 : 0, formatted.length),
      ),
    );
  }
}

int? parseCurrencyInput(String? value) {
  final digits = value?.replaceAll(RegExp(r'\D'), '') ?? '';
  return digits.isEmpty ? null : int.tryParse(digits);
}

double? parseQuantityInput(String? value) {
  var input = (value ?? '').trim();
  if (_usesDotAsDecimal(input)) {
    final decimalIndex = input.lastIndexOf('.');
    input =
        '${input.substring(0, decimalIndex)},${input.substring(decimalIndex + 1)}';
  }
  final normalized = input
      .replaceAll('.', '')
      .replaceAll(',', '.')
      .replaceAll(RegExp(r'[^0-9.-]'), '');
  if (normalized.isEmpty || normalized == '-' || normalized == '.') {
    return null;
  }
  final quantity = double.tryParse(normalized);
  return quantity != null && quantity.isFinite ? quantity : null;
}

String formatCurrencyInput(int value) => _groupDigits(value.abs().toString());

String formatRupiah(int value) {
  final amount = formatCurrencyInput(value);
  return value < 0 ? 'Rp -$amount,-' : 'Rp $amount,-';
}

String formatQuantity(double value) {
  final isNegative = value < 0;
  final parts = value.abs().toString().split('.');
  final fraction = parts.length > 1
      ? parts[1].replaceFirst(RegExp(r'0+$'), '')
      : '';
  return '${isNegative ? '-' : ''}${_groupDigits(parts.first)}'
      '${fraction.isEmpty ? '' : ',$fraction'}';
}

String _groupDigits(String digits) {
  if (digits.isEmpty) return '';
  final buffer = StringBuffer();
  for (var index = 0; index < digits.length; index++) {
    if (index > 0 && (digits.length - index) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(digits[index]);
  }
  return buffer.toString();
}

bool _usesDotAsDecimal(String value) {
  if (!value.contains('.') || value.contains(',')) return false;
  final groups = value.replaceFirst(RegExp(r'^-'), '').split('.');
  final validThousandsGrouping =
      groups.length > 1 &&
      groups.first.isNotEmpty &&
      groups.first.length <= 3 &&
      RegExp(r'^\d+$').hasMatch(groups.first) &&
      groups.skip(1).every(
        (group) => group.length == 3 && RegExp(r'^\d+$').hasMatch(group),
      );
  return !validThousandsGrouping;
}

int _digitsBeforeCaret(TextEditingValue value) {
  return value.text
      .substring(0, value.selection.extentOffset.clamp(0, value.text.length))
      .replaceAll(RegExp(r'\D'), '')
      .length;
}

int _offsetAfterDigits(
  String formatted,
  int digitCount, {
  bool skipLeadingSign = false,
}) {
  if (digitCount == 0) return skipLeadingSign ? 1 : 0;
  var seenDigits = 0;
  for (var index = skipLeadingSign ? 1 : 0; index < formatted.length; index++) {
    if (RegExp(r'\d').hasMatch(formatted[index])) seenDigits++;
    if (seenDigits == digitCount) return index + 1;
  }
  return formatted.length;
}
