import 'package:flutter/material.dart';
import 'package:drift/drift.dart' as drift;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart';
import '../database/app_database.dart';
import '../services/icloud_sync_service.dart';
import '../services/currency_exchange_service.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback onDataChanged;
  const HomeScreen({super.key, required this.onDataChanged});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const String _baseCurrencyPrefKey = 'preferred_base_currency';
  static const List<String> _supportedCurrencies = ['VND', 'USD', 'EUR', 'JPY', 'GBP', 'SGD', 'KRW', 'THB'];

  String _baseCurrency = 'VND';
  final CurrencyExchangeService _fxService = CurrencyExchangeService();

  @override
  void initState() {
    super.initState();
    _loadPreferredCurrency();
  }

  Future<void> _loadPreferredCurrency() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_baseCurrencyPrefKey);
    if (saved != null && _supportedCurrencies.contains(saved) && mounted) {
      setState(() => _baseCurrency = saved);
    }
  }

  Future<void> _setBaseCurrency(String currency) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_baseCurrencyPrefKey, currency);
    if (mounted) {
      setState(() => _baseCurrency = currency);
    }
  }

  String _formatMoney(double amount, String currencyCode) {
    final noDecimals = currencyCode == 'VND' || currencyCode == 'JPY' || currencyCode == 'KRW';
    final fmt = NumberFormat(noDecimals ? '#,##0' : '#,##0.00', 'en_US');
    final symbol = switch (currencyCode) {
      'VND' => '₫',
      'USD' => '\$',
      'EUR' => '€',
      'JPY' => '¥',
      'GBP' => '£',
      'SGD' => 'S\$',
      'KRW' => '₩',
      'THB' => '฿',
      _ => currencyCode,
    };
    return noDecimals ? '${fmt.format(amount)} $symbol' : '$symbol${fmt.format(amount)}';
  }

  Future<Map<String, dynamic>> _loadDashboard() async {
    final wallets = await database.select(database.wallets).get();
    final ratesToBase = await _fxService.getRates(base: _baseCurrency);

    double convertToBase(double amount, String fromCurrency) {
      if (fromCurrency == _baseCurrency) return amount;
      final rateFromBase = ratesToBase[fromCurrency];
      if (rateFromBase == null || rateFromBase == 0) return amount;
      return amount / rateFromBase;
    }

    double consolidatedTotal = 0;
    final Map<int, double> nativeBalances = {};
    final Map<int, double> convertedBalances = {};
    final Map<int, String> walletCurrencyMap = {};

    for (final w in wallets) {
      final bal = await database.getWalletBalance(w.id);
      final converted = convertToBase(bal, w.currencyCode);
      nativeBalances[w.id] = bal;
      convertedBalances[w.id] = converted;
      walletCurrencyMap[w.id] = w.currencyCode;
      consolidatedTotal += converted;
    }

    final now = DateTime.now();
    final txns = await database.select(database.transactions).get();
    double monthIncome = 0;
    double monthExpense = 0;

    for (final t in txns) {
      if (t.date.year == now.year && t.date.month == now.month) {
        final wCurr = walletCurrencyMap[t.walletId] ?? _baseCurrency;
        final convertedAmt = convertToBase(t.amount, wCurr);
        if (t.type == 'income') monthIncome += convertedAmt;
        if (t.type == 'expense') monthExpense += convertedAmt;
      }
    }

    txns.sort((a, b) => b.date.compareTo(a.date));

    return {
      'wallets': wallets,
      'nativeBalances': nativeBalances,
      'convertedBalances': convertedBalances,
      'walletCurrencyMap': walletCurrencyMap,
      'consolidatedTotal': consolidatedTotal,
      'monthIncome': monthIncome,
      'monthExpense': monthExpense,
      'recentTxns': txns.take(5).toList(),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Consolidated Net Worth', style: TextStyle(fontSize: 15, color: Colors.grey)),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Base Currency',
            initialValue: _baseCurrency,
            onSelected: _setBaseCurrency,
            itemBuilder: (_) => _supportedCurrencies
                .map((c) => PopupMenuItem(value: c, child: Text('Display in $c')))
                .toList(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Chip(
                avatar: const Icon(Icons.currency_exchange, size: 16, color: Color(0xFF2DB84C)),
                label: Text(_baseCurrency, style: const TextStyle(fontWeight: FontWeight.bold)),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.cloud_sync_rounded),
            tooltip: 'Sync to iCloud',
            onPressed: () async {
              await ICloudSyncService().uploadDatabase();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Database synced (iOS iCloud / Local ready)')),
                );
              }
            },
          ),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _loadDashboard(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final data = snapshot.data!;
          final wallets = data['wallets'] as List<Wallet>;
          final nativeBalances = data['nativeBalances'] as Map<int, double>;
          final convertedBalances = data['convertedBalances'] as Map<int, double>;
          final walletCurrencyMap = data['walletCurrencyMap'] as Map<int, String>;
          final recentTxns = data['recentTxns'] as List<Transaction>;

          return RefreshIndicator(
            onRefresh: () async => setState(() {}),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  _formatMoney(data['consolidatedTotal'], _baseCurrency),
                  style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
                ),
                Text(
                  'All wallets converted to $_baseCurrency',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 16),

                // Wallets Card
                Card(
                  elevation: 0,
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('My Wallets', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            TextButton(
                              onPressed: () => _showAddWalletDialog(),
                              child: const Text('+ Add Wallet'),
                            ),
                          ],
                        ),
                        const Divider(),
                        ...wallets.map((w) {
                          final nativeBal = nativeBalances[w.id] ?? 0;
                          final convertedBal = convertedBalances[w.id] ?? 0;
                          final isForeign = w.currencyCode != _baseCurrency;

                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFF2DB84C).withValues(alpha: 0.15),
                              child: const Icon(Icons.account_balance_wallet, color: Color(0xFF2DB84C)),
                            ),
                            title: Text(w.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text(w.currencyCode),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  _formatMoney(nativeBal, w.currencyCode),
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                ),
                                if (isForeign)
                                  Text(
                                    '≈ ${_formatMoney(convertedBal, _baseCurrency)}',
                                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                                  ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Monthly Report Summary (Consolidated in Base Currency)
                Card(
                  elevation: 0,
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'This Month Overview ($_baseCurrency)',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _summaryTile('Income', data['monthIncome'], Colors.blue),
                            ),
                            Expanded(
                              child: _summaryTile('Expense', data['monthExpense'], Colors.red),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Recent Transactions
                const Text('Recent Transactions', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 8),
                if (recentTxns.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('No transactions yet. Tap + to add one!')),
                  )
                else
                  ...recentTxns.map((t) {
                    final wCurr = walletCurrencyMap[t.walletId] ?? _baseCurrency;
                    return Card(
                      elevation: 0,
                      color: Colors.white,
                      child: ListTile(
                        leading: Icon(
                          t.type == 'income' ? Icons.arrow_downward : Icons.arrow_upward,
                          color: t.type == 'income' ? Colors.blue : Colors.red,
                        ),
                        title: Text(t.note?.isNotEmpty == true ? t.note! : t.type.toUpperCase()),
                        subtitle: Text(DateFormat('dd MMM yyyy').format(t.date)),
                        trailing: Text(
                          '${t.type == 'income' ? '+' : '-'}${_formatMoney(t.amount, wCurr)}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: t.type == 'income' ? Colors.blue : Colors.red,
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _summaryTile(String label, double amount, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 13)),
        const SizedBox(height: 4),
        Text(
          _formatMoney(amount, _baseCurrency),
          style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ],
    );
  }

  void _showAddWalletDialog() {
    final nameCtrl = TextEditingController();
    final balCtrl = TextEditingController(text: '0');
    String currency = _baseCurrency;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Wallet'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Wallet Name')),
            TextField(
              controller: balCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Initial Balance'),
            ),
            DropdownButtonFormField<String>(
              initialValue: currency,
              items: _supportedCurrencies.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
              onChanged: (val) => currency = val ?? _baseCurrency,
              decoration: const InputDecoration(labelText: 'Currency'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              await database.into(database.wallets).insert(
                    WalletsCompanion.insert(
                      name: nameCtrl.text.trim(),
                      type: 'bank',
                      currencyCode: drift.Value(currency),
                      initialBalance: drift.Value(double.tryParse(balCtrl.text) ?? 0),
                    ),
                  );
              if (ctx.mounted) Navigator.pop(ctx);
              setState(() {});
              widget.onDataChanged();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
