import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../features/investments/quantity_precision.dart';

class InvestmentQuantityField extends StatefulWidget {
  const InvestmentQuantityField({
    super.key,
    required this.controller,
    this.focusNode,
    this.label = '수량',
    this.enabled = true,
    this.textInputAction,
    this.onSubmitted,
    this.maximum,
  });
  final TextEditingController controller;
  final FocusNode? focusNode;
  final String label;
  final bool enabled;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final double? maximum;
  @override
  State<InvestmentQuantityField> createState() =>
      _InvestmentQuantityFieldState();
}

class _InvestmentQuantityFieldState extends State<InvestmentQuantityField> {
  void _setMaximum() {
    final text = formatInvestmentQuantity(widget.maximum!);
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _scheduleClamp() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.maximum == null) return;
      final value = double.tryParse(widget.controller.text.trim());
      if (value != null && value > widget.maximum!) _setMaximum();
    });
  }

  @override
  void initState() {
    super.initState();
    _scheduleClamp();
  }

  @override
  void didUpdateWidget(covariant InvestmentQuantityField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.maximum != widget.maximum ||
        oldWidget.controller != widget.controller) {
      _scheduleClamp();
    }
  }

  @override
  Widget build(BuildContext context) => TextField(
    key: const ValueKey('investment-quantity-field'),
    controller: widget.controller,
    focusNode: widget.focusNode,
    enabled: widget.enabled,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    textInputAction: widget.textInputAction,
    onSubmitted: widget.onSubmitted,
    inputFormatters: [
      if (widget.maximum != null)
        TextInputFormatter.withFunction((oldValue, newValue) {
          final value = double.tryParse(newValue.text.trim());
          if (value == null || value <= widget.maximum!) return newValue;
          final text = formatInvestmentQuantity(widget.maximum!);
          return TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
        }),
    ],
    decoration: InputDecoration(
      labelText: widget.label,
      helperText: widget.maximum == null
          ? null
          : '매도 가능 ${formatInvestmentQuantity(widget.maximum!)}',
      suffixIcon: widget.maximum == null
          ? null
          : TextButton(
              onPressed: widget.enabled && widget.maximum! > 0
                  ? _setMaximum
                  : null,
              child: const Text('최대'),
            ),
    ),
  );
}
