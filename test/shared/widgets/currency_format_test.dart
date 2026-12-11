import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pos_apk/shared/widgets/currency_format.dart';

void main() {
  test('currency values use Indonesian thousands grouping', () {
    expect(formatRupiah(100000), 'Rp 100.000,-');
    expect(parseCurrencyInput('100.000'), 100000);
  });

  test('quantities group thousands and use comma decimals', () {
    expect(formatQuantity(1000), '1.000');
    expect(formatQuantity(1000.5), '1.000,5');
    expect(parseQuantityInput('1.000,5'), 1000.5);
  });

  test('quantities accept dot decimals without confusing valid grouping', () {
    expect(parseQuantityInput('1.5'), 1.5);
    expect(parseQuantityInput('1.500'), 1500);
    expect(parseQuantityInput('1000.5'), 1000.5);
  });

  test('input formatter groups integer currency while typing', () {
    const formatter = CurrencyInputFormatter();
    const value = TextEditingValue(
      text: '100000',
      selection: TextSelection.collapsed(offset: 6),
    );

    final formatted = formatter.formatEditUpdate(
      const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      ),
      value,
    );

    expect(formatted.text, '100.000');
    expect(formatted.selection.extentOffset, 7);
  });

  test('quantity input formatter preserves Indonesian decimal notation', () {
    const formatter = QuantityInputFormatter();
    const value = TextEditingValue(
      text: '1000,5',
      selection: TextSelection.collapsed(offset: 6),
    );

    final formatted = formatter.formatEditUpdate(
      const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      ),
      value,
    );

    expect(formatted.text, '1.000,5');
    expect(parseQuantityInput(formatted.text), 1000.5);
  });

  test('quantity input formatter converts dot decimals to comma decimals', () {
    const formatter = QuantityInputFormatter();
    const value = TextEditingValue(
      text: '1000.5',
      selection: TextSelection.collapsed(offset: 6),
    );

    final formatted = formatter.formatEditUpdate(
      const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      ),
      value,
    );

    expect(formatted.text, '1.000,5');
    expect(formatted.selection.extentOffset, 7);
    expect(parseQuantityInput(formatted.text), 1000.5);
  });
}
