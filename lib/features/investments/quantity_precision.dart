const investmentQuantityScale = 10000;

int quantityUnits(double quantity) =>
    (quantity * investmentQuantityScale).round();

double normalizeQuantity(double quantity) =>
    quantityUnits(quantity) / investmentQuantityScale;

String formatInvestmentQuantity(double quantity) =>
    normalizeQuantity(quantity).toStringAsFixed(4);

bool quantityUnitsLte(double left, double right) =>
    quantityUnits(left) <= quantityUnits(right);

double availableSellQuantity({
  required String ticker,
  required Map<String, double> holdings,
  String? originalTicker,
  double originalSellQuantity = 0,
}) {
  final name = ticker.trim();
  final held =
      (holdings[name] ?? 0) +
      (originalTicker == name ? originalSellQuantity : 0);
  return normalizeQuantity(held < 0 ? 0 : held);
}
