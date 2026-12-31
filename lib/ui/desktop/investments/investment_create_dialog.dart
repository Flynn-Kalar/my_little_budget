part of 'investments_screen.dart';

class _InvestmentCreateDialog extends ConsumerStatefulWidget {
  const _InvestmentCreateDialog({
    this.investment,
    this.initialSide = 'buy',
    this.initialTicker,
    this.lockSide = false,
  });

  final Investment? investment;
  final String initialSide;
  final String? initialTicker;
  final bool lockSide;

  static Future<void> show(
    BuildContext context, {
    Investment? investment,
    String initialSide = 'buy',
    String? initialTicker,
    bool lockSide = false,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => _InvestmentCreateDialog(
        investment: investment,
        initialSide: initialSide,
        initialTicker: initialTicker,
        lockSide: lockSide,
      ),
    );
  }

  @override
  ConsumerState<_InvestmentCreateDialog> createState() =>
      _InvestmentCreateDialogState();
}

class _InvestmentCreateDialogState
    extends ConsumerState<_InvestmentCreateDialog> {
  String _side = 'buy';
  final _date = TextEditingController(text: currentDateKey());
  final _ticker = TextEditingController();
  final _quantity = TextEditingController();
  final _totalAmount = TextEditingController();
  final _memo = TextEditingController();
  final _tickerFocus = FocusNode();
  final _quantityFocus = FocusNode();
  final _totalAmountFocus = FocusNode();
  final _memoFocus = FocusNode();
  bool _busy = false;

  bool get _tickerLocked => widget.initialTicker?.isNotEmpty == true;

  @override
  void initState() {
    super.initState();
    _side = widget.initialSide;
    _ticker.text = widget.initialTicker ?? '';
    final row = widget.investment;
    if (row == null) return;

    _side = row.side;
    _date.text = row.occurredOn;
    _ticker.text = row.ticker;
    _memo.text = row.memo ?? '';
    _totalAmount.text = row.totalAmount.toString();
    if (row.side != 'dividend') {
      _quantity.text = _formatQuantity(row.quantity);
    }
  }

  @override
  void dispose() {
    _date.dispose();
    _ticker.dispose();
    _quantity.dispose();
    _totalAmount.dispose();
    _memo.dispose();
    _tickerFocus.dispose();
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
      final holdings = await ref.read(currentHoldingsProvider.future);
      final heldQuantities = {
        for (final holding in holdings) holding.ticker: holding.quantity,
      };
      final original = widget.investment;
      if (original != null && original.side == 'sell') {
        heldQuantities[original.ticker] =
            (heldQuantities[original.ticker] ?? 0) + original.quantity;
      }
      if (_side == 'sell') {
        final maximum = availableSellQuantity(
          ticker: _ticker.text,
          holdings: heldQuantities,
        );
        final entered = double.tryParse(_quantity.text.trim());
        if (entered != null && entered > maximum) {
          _quantity.text = formatInvestmentQuantity(maximum);
        }
      }
      final rawQuantity = double.tryParse(_quantity.text.trim());
      final quantity = rawQuantity == null
          ? null
          : normalizeQuantity(rawQuantity);
      final totalAmount = parseKRW(_totalAmount.text);
      final result = validateInvestment(
        side: _side,
        occurredOn: _date.text.trim(),
        occurredTime: widget.investment?.occurredTime ?? nowTime(),
        ticker: _ticker.text,
        quantity: _side == 'dividend' ? 0 : quantity,
        totalAmount: totalAmount,
        memo: _memo.text,
      );

      if (result.isFail) {
        _showValidationSnack(result.errors.values.first);
        return;
      }

      final heldTickers = heldQuantities.keys.toSet();
      final tickerError = checkTradableTicker(
        side: _side,
        ticker: result.value!.ticker,
        heldTickers: heldTickers,
        existingTicker: widget.investment?.ticker,
      );
      if (tickerError != null) {
        _showValidationSnack(tickerError);
        return;
      }
      final quantityError = checkSellQuantity(
        side: _side,
        ticker: result.value!.ticker,
        quantity: result.value!.quantity,
        heldQuantities: heldQuantities,
      );
      if (quantityError != null) {
        _showValidationSnack(quantityError);
        return;
      }

      final linkedAccount = await ref.read(investmentAccountProvider.future);
      await ref
          .read(investmentsDaoProvider)
          .saveInvestment(id: widget.investment?.id, draft: result.value!);
      if (!mounted) return;
      refreshInvestments(ref, accountId: linkedAccount?.id);
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${_sideLabel(_side)} 거래를 저장했습니다.')),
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
    final account = ref.watch(investmentAccountProvider);
    final holdings = ref.watch(currentHoldingsProvider).asData?.value;
    final maximum = holdings == null
        ? null
        : availableSellQuantity(
            ticker: _ticker.text,
            holdings: {for (final h in holdings) h.ticker: h.quantity},
            originalTicker: widget.investment?.side == 'sell'
                ? widget.investment!.ticker
                : null,
            originalSellQuantity: widget.investment?.side == 'sell'
                ? widget.investment!.quantity
                : 0,
          );

    return AlertDialog(
      key: const ValueKey('investment-dialog'),
      title: Text('투자 거래 추가'),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: (MediaQuery.sizeOf(context).width - 48).clamp(280.0, 540.0),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.lockSide)
                _SidePill(side: _side)
              else
                SegmentedButton<String>(
                  key: const ValueKey('investment-dialog-side'),
                  segments: const [
                    ButtonSegment(value: 'buy', label: Text('매수')),
                    ButtonSegment(value: 'sell', label: Text('매도')),
                    ButtonSegment(value: 'dividend', label: Text('배당')),
                  ],
                  selected: {_side},
                  onSelectionChanged: _busy
                      ? null
                      : (values) => setState(() => _side = values.first),
                ),
              SizedBox(height: 12),
              TextField(
                key: const ValueKey('investment-date-field'),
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
              SizedBox(height: 12),
              TextField(
                key: const ValueKey('investment-name-field'),
                controller: _ticker,
                onChanged: (_) => setState(() {}),
                focusNode: _tickerFocus,
                enabled: !_busy && !_tickerLocked,
                textInputAction: TextInputAction.next,
                onSubmitted: (_) {
                  if (_side == 'buy' || _side == 'sell') {
                    _quantityFocus.requestFocus();
                  } else {
                    _totalAmountFocus.requestFocus();
                  }
                },
                decoration: const InputDecoration(labelText: '종목명'),
              ),
              SizedBox(height: 12),
              if (_side == 'buy' || _side == 'sell') ...[
                InvestmentQuantityField(
                  controller: _quantity,
                  focusNode: _quantityFocus,
                  label: _side == 'sell' ? '매도 수량' : '수량',
                  maximum: _side == 'sell' ? maximum : null,
                  enabled: !_busy,
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) => _totalAmountFocus.requestFocus(),
                ),
                SizedBox(height: 12),
              ],
              TextField(
                key: const ValueKey('investment-total-amount-field'),
                controller: _totalAmount,
                focusNode: _totalAmountFocus,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                inputFormatters: const [amountInputFormatter],
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _memoFocus.requestFocus(),
                decoration: InputDecoration(
                  labelText: switch (_side) {
                    'buy' => '구매 총액',
                    'sell' => '매도 총액',
                    _ => '배당금 총액',
                  },
                  suffixText: '원',
                ),
              ),
              SizedBox(height: 12),
              account.when(
                data: (value) => InputDecorator(
                  decoration: const InputDecoration(labelText: '연결 계좌'),
                  child: Text(value?.name ?? '활성 투자 계좌 없음'),
                ),
                loading: () => const LinearProgressIndicator(minHeight: 3),
                error: (error, _) => Text(
                  error.toString(),
                  style: TextStyle(color: context.desktopExpense),
                ),
              ),
              SizedBox(height: 12),
              TextField(
                key: const ValueKey('investment-memo-field'),
                controller: _memo,
                focusNode: _memoFocus,
                enabled: !_busy,
                minLines: 2,
                maxLines: 4,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _busy ? null : _save(),
                decoration: const InputDecoration(labelText: '메모'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('investment-cancel-button'),
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text('취소'),
        ),
        FilledButton(
          key: const ValueKey('investment-save-button'),
          onPressed: _busy ? null : _save,
          child: Text('저장'),
        ),
      ],
    );
  }
}
