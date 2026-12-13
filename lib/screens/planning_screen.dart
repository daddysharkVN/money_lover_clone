import 'package:flutter/material.dart';
import 'package:drift/drift.dart' as drift;
import 'package:intl/intl.dart';
import '../main.dart';
import '../database/app_database.dart';
import '../services/financial_engine_service.dart';
import 'add_transaction_screen.dart';

class PlanningScreen extends StatefulWidget {
  final VoidCallback onDataChanged;
  const PlanningScreen({super.key, required this.onDataChanged});

  @override
  State<PlanningScreen> createState() => _PlanningScreenState();
}

class _PlanningScreenState extends State<PlanningScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _fmt = NumberFormat('#,##0.##', 'en_US');

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _notifyChange() {
    if (mounted) setState(() {});
    widget.onDataChanged();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Planning & Ledgers', style: TextStyle(fontWeight: FontWeight.bold)),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: const Color(0xFF2DB84C),
          labelColor: const Color(0xFF2DB84C),
          unselectedLabelColor: Colors.grey.shade600,
          tabs: const [
            Tab(icon: Icon(Icons.pie_chart_outline), text: 'Budgets'),
            Tab(icon: Icon(Icons.handshake_outlined), text: 'Debts & Loans'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _BudgetsTab(fmt: _fmt, onChanged: _notifyChange),
          _DebtsLoansTab(fmt: _fmt, onChanged: _notifyChange),
        ],
      ),
    );
  }
}

class _BudgetsTab extends StatelessWidget {
  final NumberFormat fmt;
  final VoidCallback onChanged;

  const _BudgetsTab({required this.fmt, required this.onChanged});

  Future<Map<String, dynamic>> _loadBudgetsData() async {
    final engine = FinancialEngineService(database);
    final progressList = await engine.getBudgetProgressList();
    final budgets = await database.select(database.budgets).get();
    final categories = await database.select(database.categories).get();
    final wallets = await database.select(database.wallets).get();

    final catMap = {for (final c in categories) c.id: c.name};
    final walletMap = {for (final w in wallets) w.id: '${w.name} (${w.currencyCode})'};

    return {
      'progressList': progressList,
      'budgets': budgets,
      'catMap': catMap,
      'walletMap': walletMap,
    };
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _loadBudgetsData(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final data = snapshot.data!;
        final progressList = data['progressList'] as List<BudgetProgress>;
        final budgets = data['budgets'] as List<Budget>;
        final catMap = data['catMap'] as Map<int, String>;
        final walletMap = data['walletMap'] as Map<int, String>;

        double totalLimit = 0;
        double totalSpent = 0;
        for (final p in progressList) {
          totalLimit += p.budget.limitAmount;
          totalSpent += p.spentAmount;
        }
        final totalRemaining = totalLimit - totalSpent;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Summary Card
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
                        const Text(
                          'Active Budgets Overview',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF2DB84C),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => _showBudgetFormDialog(context, null),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('New Budget'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _metricColumn('Total Limit', fmt.format(totalLimit), Colors.black87),
                        ),
                        Expanded(
                          child: _metricColumn('Total Spent', fmt.format(totalSpent), Colors.orange.shade800),
                        ),
                        Expanded(
                          child: _metricColumn(
                            'Remaining',
                            fmt.format(totalRemaining),
                            totalRemaining >= 0 ? const Color(0xFF2DB84C) : Colors.red,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            if (budgets.isEmpty)
              Card(
                elevation: 0,
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    children: [
                      Icon(Icons.savings_outlined, size: 48, color: Colors.grey.shade400),
                      const SizedBox(height: 12),
                      const Text(
                        'No Budgets Created Yet',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Set spending limits per category to stay on track each month.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...progressList.map((item) {
                final b = item.budget;
                final catName = catMap[b.categoryId] ?? 'Category';
                final walletLabel = b.walletId != null ? (walletMap[b.walletId!] ?? 'Wallet') : 'All Wallets';
                final ratio = b.limitAmount > 0 ? (item.spentAmount / b.limitAmount).clamp(0.0, 1.0) : 0.0;
                final percentText = b.limitAmount > 0
                    ? '${((item.spentAmount / b.limitAmount) * 100).toStringAsFixed(0)}%'
                    : '0%';
                final isOver = item.spentAmount > b.limitAmount;
                final barColor = isOver
                    ? Colors.red
                    : (ratio >= 0.8 ? Colors.orange : const Color(0xFF2DB84C));

                return Card(
                  elevation: 0,
                  color: Colors.white,
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    catName,
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$walletLabel • ${DateFormat('dd MMM').format(b.startDate)} - ${DateFormat('dd MMM yyyy').format(b.endDate)}',
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: barColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                isOver ? 'Over Budget ($percentText)' : percentText,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: barColor,
                                ),
                              ),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (val) async {
                                if (val == 'edit') {
                                  _showBudgetFormDialog(context, b);
                                } else if (val == 'delete') {
                                  await (database.delete(database.budgets)..where((row) => row.id.equals(b.id))).go();
                                  onChanged();
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'edit', child: Text('Edit Budget')),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete Budget', style: TextStyle(color: Colors.red)),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: ratio,
                            minHeight: 8,
                            backgroundColor: Colors.grey.shade200,
                            color: barColor,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Spent: ${fmt.format(item.spentAmount)}',
                              style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                            ),
                            Text(
                              'Limit: ${fmt.format(b.limitAmount)}',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        );
      },
    );
  }

  Widget _metricColumn(String label, String value, Color valueColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: valueColor),
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Future<void> _showBudgetFormDialog(BuildContext context, Budget? existing) async {
    final cats = await database.select(database.categories).get();
    final expenseCats = cats.where((c) => c.type == 'expense').toList();
    final wallets = await database.select(database.wallets).get();

    if (expenseCats.isEmpty || !context.mounted) return;

    int selectedCatId = existing?.categoryId ?? expenseCats.first.id;
    int? selectedWalletId = existing?.walletId;
    final limitCtrl = TextEditingController(
      text: existing != null ? existing.limitAmount.toStringAsFixed(0) : '',
    );

    final now = DateTime.now();
    DateTime startDate = existing?.startDate ?? DateTime(now.year, now.month, 1);
    DateTime endDate = existing?.endDate ?? DateTime(now.year, now.month + 1, 0, 23, 59, 59);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Create Budget' : 'Edit Budget'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: selectedCatId,
                  decoration: const InputDecoration(labelText: 'Expense Category', border: OutlineInputBorder()),
                  items: expenseCats
                      .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                      .toList(),
                  onChanged: (val) => setDialogState(() => selectedCatId = val ?? selectedCatId),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  initialValue: selectedWalletId,
                  decoration: const InputDecoration(labelText: 'Wallet Scope', border: OutlineInputBorder()),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('All Wallets')),
                    ...wallets.map((w) => DropdownMenuItem<int?>(value: w.id, child: Text(w.name))),
                  ],
                  onChanged: (val) => setDialogState(() => selectedWalletId = val),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: limitCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Spending Limit', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.date_range),
                  title: const Text('Period', style: TextStyle(fontSize: 13)),
                  subtitle: Text('${DateFormat('dd/MM/yyyy').format(startDate)} → ${DateFormat('dd/MM/yyyy').format(endDate)}'),
                  onTap: () async {
                    final picked = await showDateRangePicker(
                      context: ctx,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                      initialDateRange: DateTimeRange(start: startDate, end: endDate),
                    );
                    if (picked != null) {
                      setDialogState(() {
                        startDate = picked.start;
                        endDate = DateTime(picked.end.year, picked.end.month, picked.end.day, 23, 59, 59);
                      });
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2DB84C)),
              onPressed: () async {
                final limit = double.tryParse(limitCtrl.text.replaceAll(',', ''));
                if (limit == null || limit <= 0) return;

                if (existing == null) {
                  await database.into(database.budgets).insert(
                        BudgetsCompanion.insert(
                          categoryId: selectedCatId,
                          walletId: drift.Value(selectedWalletId),
                          limitAmount: limit,
                          startDate: startDate,
                          endDate: endDate,
                        ),
                      );
                } else {
                  await (database.update(database.budgets)..where((b) => b.id.equals(existing.id))).write(
                    BudgetsCompanion(
                      categoryId: drift.Value(selectedCatId),
                      walletId: drift.Value(selectedWalletId),
                      limitAmount: drift.Value(limit),
                      startDate: drift.Value(startDate),
                      endDate: drift.Value(endDate),
                    ),
                  );
                }

                if (ctx.mounted) Navigator.pop(ctx);
                onChanged();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DebtsLoansTab extends StatefulWidget {
  final NumberFormat fmt;
  final VoidCallback onChanged;

  const _DebtsLoansTab({required this.fmt, required this.onChanged});

  @override
  State<_DebtsLoansTab> createState() => _DebtsLoansTabState();
}

class _DebtsLoansTabState extends State<_DebtsLoansTab> {
  String _filter = 'unpaid'; // 'unpaid', 'settled', 'all'

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Transaction>>(
      future: (database.select(database.transactions)
            ..where((t) => t.type.equals('debt') | t.type.equals('loan'))
            ..orderBy([(t) => drift.OrderingTerm.desc(t.date)]))
          .get(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final allRecords = snapshot.data!;
        double unpaidDebtTotal = 0; // I owe others
        double unpaidLoanTotal = 0; // Others owe me

        for (final r in allRecords) {
          if (!r.isSettled) {
            if (r.type == 'debt') unpaidDebtTotal += r.amount;
            if (r.type == 'loan') unpaidLoanTotal += r.amount;
          }
        }

        final filtered = allRecords.where((r) {
          if (_filter == 'unpaid') return !r.isSettled;
          if (_filter == 'settled') return r.isSettled;
          return true;
        }).toList();

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Summary Overview Card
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
                        const Text(
                          'Debts & Loans Summary',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF2DB84C),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () async {
                            final added = await Navigator.push<bool>(
                              context,
                              MaterialPageRoute(builder: (_) => const AddTransactionScreen()),
                            );
                            if (added == true) widget.onChanged();
                          },
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add Record'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _summaryBox(
                            title: 'I Owe (Payable)',
                            amount: widget.fmt.format(unpaidDebtTotal),
                            color: Colors.orange.shade800,
                            icon: Icons.call_received,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _summaryBox(
                            title: 'Owed to Me (Receivable)',
                            amount: widget.fmt.format(unpaidLoanTotal),
                            color: const Color(0xFF2DB84C),
                            icon: Icons.call_made,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Filter Chips
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'unpaid', label: Text('Unpaid')),
                ButtonSegment(value: 'settled', label: Text('Settled')),
                ButtonSegment(value: 'all', label: Text('All')),
              ],
              selected: {_filter},
              onSelectionChanged: (sel) => setState(() => _filter = sel.first),
            ),
            const SizedBox(height: 12),

            if (filtered.isEmpty)
              Card(
                elevation: 0,
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    children: [
                      Icon(Icons.handshake_outlined, size: 48, color: Colors.grey.shade400),
                      const SizedBox(height: 12),
                      Text(
                        'No ${_filter == 'all' ? '' : _filter} debts or loans found.',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...filtered.map((item) {
                final isDebt = item.type == 'debt';
                final badgeColor = isDebt ? Colors.orange.shade800 : const Color(0xFF2DB84C);

                return Card(
                  elevation: 0,
                  color: Colors.white,
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: badgeColor.withValues(alpha: 0.12),
                              child: Icon(
                                isDebt ? Icons.call_received : Icons.call_made,
                                color: badgeColor,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.personName?.isNotEmpty == true ? item.personName! : 'Unnamed Contact',
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${isDebt ? 'Borrowed (Debt)' : 'Lent (Loan)'} • ${DateFormat('dd MMM yyyy').format(item.date)}',
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  widget.fmt.format(item.amount),
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: badgeColor,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: item.isSettled
                                        ? Colors.grey.shade200
                                        : Colors.amber.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    item.isSettled ? 'Settled' : 'Unpaid',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: item.isSettled ? Colors.grey.shade700 : Colors.amber.shade900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        if (item.note?.isNotEmpty == true) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Note: ${item.note!}',
                            style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                          ),
                        ],
                        const Divider(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton.icon(
                              onPressed: () async {
                                final updated = await Navigator.push<bool>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => AddTransactionScreen(existingTransaction: item),
                                  ),
                                );
                                if (updated == true) widget.onChanged();
                              },
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: const Text('Edit'),
                            ),
                            if (!item.isSettled) ...[
                              const SizedBox(width: 8),
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF2DB84C),
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () => _confirmSettle(context, item),
                                icon: const Icon(Icons.check_circle_outline, size: 18),
                                label: Text(isDebt ? 'Repay Debt' : 'Mark Collected'),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        );
      },
    );
  }

  Widget _summaryBox({
    required String title,
    required String amount,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade800, fontWeight: FontWeight.w500),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            amount,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
          ),
        ],
      ),
    );
  }

  void _confirmSettle(BuildContext context, Transaction item) {
    final isDebt = item.type == 'debt';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isDebt ? 'Repay Debt?' : 'Collect Loan?'),
        content: Text(
          isDebt
              ? 'This will mark your debt to ${item.personName ?? 'contact'} as settled and record an offsetting expense transaction.'
              : 'This will mark the loan to ${item.personName ?? 'contact'} as settled and record an offsetting income transaction.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2DB84C)),
            onPressed: () async {
              await FinancialEngineService(database).settleDebtOrLoan(item);
              if (ctx.mounted) Navigator.pop(ctx);
              widget.onChanged();
            },
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }
}
