import 'package:material_ui/material_ui.dart';

import 'currency_format.dart';

class AppFormField extends StatelessWidget {
  const AppFormField({
    super.key,
    required this.controller,
    required this.label,
    this.hintText,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.onFieldSubmitted,
    this.obscureText = false,
    this.requiredField = false,
    this.validator,
    this.prefixIcon,
    this.suffixIcon,
    this.maxLines = 1,
    this.currencyAmount = false,
    this.quantityAmount = false,
  });

  final TextEditingController controller;
  final String label;
  final String? hintText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;
  final bool obscureText;
  final bool requiredField;
  final String? Function(String?)? validator;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final int maxLines;
  final bool currencyAmount;
  final bool quantityAmount;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onChanged: onChanged,
      onFieldSubmitted: onFieldSubmitted,
      obscureText: obscureText,
      maxLines: obscureText ? 1 : maxLines,
      inputFormatters: currencyAmount
          ? const [CurrencyInputFormatter()]
          : quantityAmount
          ? const [QuantityInputFormatter()]
          : null,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        prefixText: currencyAmount ? 'Rp ' : null,
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
      ),
      validator: (value) {
        if (requiredField && (value?.trim().isEmpty ?? true)) {
          return '$label wajib diisi';
        }
        return validator?.call(value);
      },
    );
  }
}
