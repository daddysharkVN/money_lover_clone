import 'dart:convert';
import 'package:http/http.dart' as http;

class CurrencyExchangeService {
  // Fallback rates relative to 1 USD (updated periodically as offline safety net)
  static const Map<String, double> _fallbackUsdRates = {
    'USD': 1.0,
    'VND': 25450.0,
    'EUR': 0.92,
    'JPY': 153.0,
    'GBP': 0.79,
    'SGD': 1.34,
    'KRW': 1380.0,
    'THB': 34.5,
  };

  static Map<String, double>? _cachedRates;
  static DateTime? _lastFetched;

  Future<Map<String, double>> getRates({String base = 'USD'}) async {
    if (_cachedRates != null &&
        _lastFetched != null &&
        DateTime.now().difference(_lastFetched!).inHours < 6) {
      return _rebase(_cachedRates!, base);
    }

    try {
      final uri = Uri.parse('https://open.er-api.com/v6/latest/USD');
      final response = await http.get(uri).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final jsonMap = jsonDecode(response.body) as Map<String, dynamic>;
        final rawRates = jsonMap['rates'] as Map<String, dynamic>;
        _cachedRates = rawRates.map((k, v) => MapEntry(k, (v as num).toDouble()));
        _lastFetched = DateTime.now();
        return _rebase(_cachedRates!, base);
      }
    } catch (_) {
      // Offline or timeout: seamlessly fall back to local table
    }

    return _rebase(_fallbackUsdRates, base);
  }

  Future<double> getExchangeRate({required String from, required String to}) async {
    if (from == to) return 1.0;
    final rates = await getRates(base: from);
    return rates[to] ?? 1.0;
  }

  Future<double> convert({
    required double amount,
    required String from,
    required String to,
  }) async {
    final rate = await getExchangeRate(from: from, to: to);
    return amount * rate;
  }

  Map<String, double> _rebase(Map<String, double> usdRates, String targetBase) {
    final baseRate = usdRates[targetBase];
    if (baseRate == null || baseRate == 0) return usdRates;
    return usdRates.map((k, v) => MapEntry(k, v / baseRate));
  }
}
