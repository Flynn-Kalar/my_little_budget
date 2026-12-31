part of 'investments_screen.dart';

class _HoldingInlineForm extends ConsumerStatefulWidget {
  const _HoldingInlineForm({
    super.key,
    required this.side,
    required this.holding,
    required this.onSaved,
  });

  final String side;
  final CurrentHolding holding;
  final VoidCallback onSaved;

  @override
  ConsumerState<_HoldingInlineForm> createState() => _HoldingInlineFormState();
}

class _HoldingInlineFormState extends ConsumerState<_HoldingInlineForm> {
  final _date = TextEditingController(text: currentDateKey());
  final _quantity = TextEditingController();
  final _totalAmount = TextEditingController();
  final _memo = TextEditingController();
  final _quantityFocus = FocusNode();
  final _totalAmountFocus = FocusNode();
  final _memoFocus = FocusNode();
  bool _busy = false;

  bool get _isSell => widget.side == 'sell';

  @override
  void dispose() {
    _date.dispose();
    _quantity.dispose();
    _totalAmount.dispose();
    _memo.dispose();
    _quantityFocus.dispose();
    _totalAmountFocus.dispose();
    _memoFocus.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: parseDateKey(_date.text),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) _date.text = toDateKey(picked);
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final rawQuantity = double.tryParse(_quantity.text.trim());
      final quantity = _isSell && rawQuantity != null
          ? normalizeQuantity(rawQuantity)
          : (_isSell ? null : 0.0);
      final totalAmount = parseKRW(_totalAmount.text);

      final result = validateInvestment(
        side: widget.side,
        occurredOn: _date.text.trim(),
        occurredTime: nowTime(),
        ticker: widget.holding.ticker,
        quantity: quantity,
        totalAmount: totalAmount,
        memo: _memo.text,
      );
      if (result.isFail) {
        _showValidationSnack(result.errors.values.first);
        return;
      }

      final quantityError = checkSellQuantity(
        side: widget.side,
        ticker: widget.holding.ticker,
        quantity: result.value!.quantity,
        heldQuantities: {widget.holding.ticker: widget.holding.quantity},
      );
      if (quantityError != null) {
        _showValidationSnack(quantityError);
        return;
      }

      final linkedAccount = await ref.read(investmentAccountProvider.future);
      await ref
          .read(investmentsDaoProvider)
          .saveInvestment(draft: result.value!);
      if (!mounted) return;
      refreshInvestments(ref, accountId: linkedAccount?.id);
      widget.onSaved();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${_sideLabel(widget.side)} 거래를 저장했습니다.')),
      );
    } catch (e) {
      if (mounted) _showSnack('저장에 실패했습니다: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _showValidationSnack(String message) {
    _showSnack('입력값을 확인해 주세요. $message');
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.desktopSurface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: context.desktopBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _sideIcon(widget.side),
                  size: 16,
                  color: _sideColor(context, widget.side),
                ),
                SizedBox(width: 6),
                Text(
                  _isSell ? '매도 입력' : '배당 입력',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            SizedBox(height: 10),
            TextField(
              controller: _date,
              readOnly: true,
              decoration: InputDecoration(
                labelText: '거래일',
                suffixIcon: IconButton(
                  onPressed: _busy ? null : _pickDate,
                  icon: Icon(Icons.calendar_month_outlined),
                ),
              ),
            ),
            SizedBox(height: 10),
            if (_isSell) ...[
              InvestmentQuantityField(
                controller: _quantity,
                focusNode: _quantityFocus,
                label: '매도 수량',
                maximum: widget.holding.quantity,
                enabled: !_busy,
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _totalAmountFocus.requestFocus(),
              ),
              SizedBox(height: 10),
            ],
            TextField(
              key: ValueKey('holding-${widget.side}-total-amount-field'),
              controller: _totalAmount,
              focusNode: _totalAmountFocus,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              inputFormatters: const [amountInputFormatter],
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _memoFocus.requestFocus(),
              decoration: InputDecoration(
                labelText: _isSell ? '매도 총액' : '배당금 총액',
                suffixText: '원',
              ),
            ),
            SizedBox(height: 10),
            TextField(
              controller: _memo,
              focusNode: _memoFocus,
              enabled: !_busy,
              minLines: 2,
              maxLines: 3,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _busy ? null : _save(),
              decoration: const InputDecoration(labelText: '메모'),
            ),
            SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _busy ? null : _save,
                icon: _busy
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(_sideIcon(widget.side), size: 16),
                label: Text(_isSell ? '매도 저장' : '배당 저장'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
