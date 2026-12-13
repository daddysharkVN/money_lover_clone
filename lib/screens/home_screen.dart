import 'package:flutter/material.dart';
import 'package:drift/drift.dart' as drift;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart';
import '../database/app_database.dart';
import '../l10n/app_localizations.dart';
import '../services/icloud_sync_service.dart';
import '../services/currency_exchange_service.dart';
import 'add_transaction_screen.dart';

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
    final s = AppStrings.of(context);
    final currentLang = localeController.languageCode;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Text(
          s.consolidatedNetWorth,
          style: const TextStyle(fontSize: 15, color: Colors.grey, fontWeight: FontWeight.w500),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          // Language Droplist (English, Vietnamese, Chinese)
          Container(
            margin: const EdgeInsets.symmetric(vertical: 8),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: Colors.grey.shade200,
              borderRadius: BorderRadius.circular(20),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: currentLang,
                isDense: true,
                icon: const Icon(Icons.arrow_drop_down, size: 18),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.black87),
                items: const [
                  DropdownMenuItem(value: 'en', child: Text('EN')),
                  DropdownMenuItem(value: 'vi', child: Text('VI')),
                  DropdownMenuItem(value: 'zh', child: Text('中文')),
                ],
                onChanged: (code) {
                  if (code != null) {
                    localeController.setLanguage(code);
                  }
                },
              ),
            ),
          ),
          const SizedBox(width: 6),

          // Base Currency Droplist
          Container(
            margin: const EdgeInsets.symmetric(vertical: 8),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF2DB84C).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _baseCurrency,
                isDense: true,
                icon: const Icon(Icons.arrow_drop_down, size: 18, color: Color(0xFF2DB84C)),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF2DB84C)),
                items: _supportedCurrencies
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) _setBaseCurrency(val);
                },
              ),
            ),
          ),

          IconButton(
            icon: const Icon(Icons.cloud_sync_rounded),
            tooltip: 'iCloud Sync',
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
                  s.allWalletsConvertedTo(_baseCurrency),
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 16),

                // My Wallets Card (Clean, non-wrapping layout)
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
                            Text(
                              s.myWallets,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                            TextButton(
                              onPressed: () => _showAddWalletDialog(s),
                              child: Text(s.addWallet),
                            ),
                          ],
                        ),
                        const Divider(),
                        ...List.generate(wallets.length, (index) {
                          final w = wallets[index];
                          final nativeBal = nativeBalances[w.id] ?? 0;
                          final convertedBal = convertedBalances[w.id] ?? 0;
                          final isForeign = w.currencyCode != _baseCurrency;

                          return Column(
                            children: [
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => _showWalletOptions(w, nativeBal, s),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      CircleAvatar(
                                        radius: 20,
                                        backgroundColor: const Color(0xFF2DB84C).withValues(alpha: 0.15),
                                        child: const Icon(
                                          Icons.account_balance_wallet,
                                          color: Color(0xFF2DB84C),
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      // Left Column: Wallet Name + Currency Badge
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              w.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 15,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.grey.shade100,
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                w.currencyCode,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.grey.shade700,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      // Right Column: Native Balance + Converted Equivalent
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            _formatMoney(nativeBal, w.currencyCode),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                            ),
                                          ),
                                          if (isForeign) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              '≈ ${_formatMoney(convertedBal, _baseCurrency)}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: Colors.grey.shade600,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(width: 4),
                                      PopupMenuButton<String>(
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                        icon: Icon(Icons.more_vert, size: 20, color: Colors.grey.shade600),
                                        onSelected: (action) {
                                          if (action == 'topup') _showAddCashDialog(w, s);
                                          if (action == 'delete') _confirmDeleteWallet(w, wallets.length, s);
                                        },
                                        itemBuilder: (_) => [
                                          PopupMenuItem(
                                            value: 'topup',
                                            child: Row(
                                              children: [
                                                const Icon(Icons.add_circle_outline, color: Color(0xFF2DB84C), size: 20),
                                                const SizedBox(width: 8),
                                                Text(s.addCashTopUp),
                                              ],
                                            ),
                                          ),
                                          PopupMenuItem(
                                            value: 'delete',
                                            child: Row(
                                              children: [
                                                const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                                const SizedBox(width: 8),
                                                Text(s.removeWallet, style: const TextStyle(color: Colors.red)),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (index < wallets.length - 1)
                                Divider(height: 1, color: Colors.grey.shade100),
                            ],
                          );
                        }),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Monthly Report Summary
                Card(
                  elevation: 0,
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.thisMonthOverview(_baseCurrency),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _summaryTile(s.income, data['monthIncome'], Colors.blue),
                            ),
                            Expanded(
                              child: _summaryTile(s.expense, data['monthExpense'], Colors.red),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Recent Transactions
                Text(s.recentTransactions, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 8),
                if (recentTxns.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(child: Text(s.noTransactionsYet)),
                  )
                else
                  ...recentTxns.map((t) {
                    final wCurr = walletCurrencyMap[t.walletId] ?? _baseCurrency;
                    final isPositive = t.type == 'income' || t.type == 'debt';
                    return Card(
                      elevation: 0,
                      color: Colors.white,
                      child: ListTile(
                        onTap: () async {
                          final updated = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => AddTransactionScreen(existingTransaction: t),
                            ),
                          );
                          if (updated == true) {
                            setState(() {});
                            widget.onDataChanged();
                          }
                        },
                        leading: Icon(
                          isPositive ? Icons.arrow_downward : Icons.arrow_upward,
                          color: isPositive ? Colors.blue : Colors.red,
                        ),
                        title: Text(
                          t.note?.isNotEmpty == true ? t.note! : t.type.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text('${DateFormat('dd MMM yyyy').format(t.date)} • ${s.tapToEdit}'),
                        trailing: Text(
                          '${isPositive ? '+' : '-'}${_formatMoney(t.amount, wCurr)}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isPositive ? Colors.blue : Colors.red,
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

  void _showWalletOptions(Wallet wallet, double currentBalance, AppStrings s) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(wallet.name, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(_formatMoney(currentBalance, wallet.currencyCode)),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.add_circle_outline, color: Color(0xFF2DB84C)),
              title: Text(s.addCashTopUp),
              onTap: () {
                Navigator.pop(ctx);
                _showAddCashDialog(wallet, s);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: Text(s.removeWallet, style: const TextStyle(color: Colors.red)),
              onTap: () async {
                Navigator.pop(ctx);
                final count = (await database.select(database.wallets).get()).length;
                if (mounted) _confirmDeleteWallet(wallet, count, s);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showAddCashDialog(Wallet wallet, AppStrings s) {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController(text: 'Cash Top-Up');
    bool recordAsIncome = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('${s.addCashTopUp} (${wallet.name})'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountCtrl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: '${s.amount} (${wallet.currencyCode})',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                decoration: InputDecoration(
                  labelText: s.note,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Record as Income transaction', style: TextStyle(fontSize: 13)),
                subtitle: const Text('Uncheck to adjust initial balance directly', style: TextStyle(fontSize: 11)),
                value: recordAsIncome,
                onChanged: (val) => setDialogState(() => recordAsIncome = val ?? true),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
            FilledButton(
              onPressed: () async {
                final addAmt = double.tryParse(amountCtrl.text.replaceAll(',', ''));
                if (addAmt == null || addAmt <= 0) return;

                if (recordAsIncome) {
                  final cats = await database.select(database.categories).get();
                  final incomeCat = cats.where((c) => c.type == 'income').firstOrNull;
                  await database.into(database.transactions).insert(
                        TransactionsCompanion.insert(
                          walletId: wallet.id,
                          categoryId: drift.Value(incomeCat?.id),
                          type: 'income',
                          amount: addAmt,
                          note: drift.Value(noteCtrl.text.trim().isEmpty ? 'Cash Top-Up' : noteCtrl.text.trim()),
                          date: DateTime.now(),
                        ),
                      );
                } else {
                  await (database.update(database.wallets)..where((w) => w.id.equals(wallet.id))).write(
                    WalletsCompanion(
                      initialBalance: drift.Value(wallet.initialBalance + addAmt),
                      updatedAt: drift.Value(DateTime.now()),
                    ),
                  );
                }

                if (ctx.mounted) Navigator.pop(ctx);
                setState(() {});
                widget.onDataChanged();
              },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteWallet(Wallet wallet, int totalWallets, AppStrings s) {
    if (totalWallets <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You must keep at least one wallet.')),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${s.removeWallet}: "${wallet.name}"?'),
        content: const Text(
          'This will permanently delete this wallet along with its transactions, budgets, and recurring rules.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await database.transaction(() async {
                await (database.delete(database.transactions)
                      ..where((t) => t.walletId.equals(wallet.id) | t.targetWalletId.equals(wallet.id)))
                    .go();
                await (database.delete(database.budgets)..where((b) => b.walletId.equals(wallet.id))).go();
                await (database.delete(database.recurringRules)..where((r) => r.walletId.equals(wallet.id))).go();
                await (database.delete(database.wallets)..where((w) => w.id.equals(wallet.id))).go();
              });

              if (ctx.mounted) Navigator.pop(ctx);
              setState(() {});
              widget.onDataChanged();
            },
            child: Text(s.delete),
          ),
        ],
      ),
    );
  }

  void _showAddWalletDialog(AppStrings s) {
    final nameCtrl = TextEditingController();
    final balCtrl = TextEditingController(text: '0');
    String currency = _baseCurrency;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.newWallet),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: InputDecoration(labelText: s.walletName)),
            TextField(
              controller: balCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: s.initialBalance),
            ),
            DropdownButtonFormField<String>(
              initialValue: currency,
              items: _supportedCurrencies.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
              onChanged: (val) => currency = val ?? _baseCurrency,
              decoration: InputDecoration(labelText: s.currency),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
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
            child: Text(s.save),
          ),
        ],
      ),
    );
  }
}
