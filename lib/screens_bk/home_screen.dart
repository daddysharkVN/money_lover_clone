import 'package:flutter/material.dart';
import 'package:drift/drift.dart' as drift;
import 'package:intl/intl.dart';
import '../main.dart';
import '../database/app_database.dart';
import '../services/icloud_sync_service.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback onDataChanged;
  const HomeScreen({super.key, required this.onDataChanged});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _currencyFmt = NumberFormat('#,##0', 'en_US');

  Future<Map<String, dynamic>> _loadDashboard() async {
    final wallets = await database.select(database.wallets).get();
    double totalBalance = 0;
    final Map<int, double> walletBalances = {};

    for (final w in wallets) {
      final bal = await database.getWalletBalance(w.id);
      walletBalances[w.id] = bal;
      totalBalance += bal;
    }

    final now = DateTime.now();
    final txns = await database.select(database.transactions).get();
    double monthIncome = 0;
    double monthExpense = 0;

    for (final t in txns) {
      if (t.date.year == now.year && t.date.month == now.month) {
        if (t.type == 'income') monthIncome += t.amount;
        if (t.type == 'expense') monthExpense += t.amount;
      }
    }

    txns.sort((a, b) => b.date.compareTo(a.date));

    return {
      'wallets': wallets,
      'walletBalances': walletBalances,
      'totalBalance': totalBalance,
      'monthIncome': monthIncome,
      'monthExpense': monthExpense,
      'recentTxns': txns.take(5).toList(),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Total Balance', style: TextStyle(fontSize: 15, color: Colors.grey)),
        actions: [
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
          final balances = data['walletBalances'] as Map<int, double>;
          final recentTxns = data['recentTxns'] as List<Transaction>;

          return RefreshIndicator(
            onRefresh: () async => setState(() {}),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  '${_currencyFmt.format(data['totalBalance'])} ₫',
                  style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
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
                        ...wallets.map((w) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFF2DB84C).withValues(alpha: 0.15),
                                child: const Icon(Icons.account_balance_wallet, color: Color(0xFF2DB84C)),
                              ),
                              title: Text(w.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                              subtitle: Text(w.currencyCode),
                              trailing: Text(
                                '${_currencyFmt.format(balances[w.id] ?? 0)} ${w.currencyCode}',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                            )),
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
                        const Text('This Month Overview', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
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
                  ...recentTxns.map((t) => Card(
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
                            '${t.type == 'income' ? '+' : '-'}${_currencyFmt.format(t.amount)}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: t.type == 'income' ? Colors.blue : Colors.red,
                            ),
                          ),
                        ),
                      )),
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
          '${_currencyFmt.format(amount)} ₫',
          style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ],
    );
  }

  void _showAddWalletDialog() {
    final nameCtrl = TextEditingController();
    final balCtrl = TextEditingController(text: '0');
    String currency = 'VND';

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
              items: ['VND', 'USD', 'EUR', 'JPY'].map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
              onChanged: (val) => currency = val ?? 'VND',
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
