import 'package:flutter/material.dart';
import 'package:drift/drift.dart' as drift;
import 'package:intl/intl.dart';
import '../main.dart';
import '../database/app_database.dart';
import '../l10n/app_localizations.dart';
import '../services/app_theme_service.dart';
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
  String _debtFilter = 'unpaid'; // 'unpaid', 'settled', 'all'
  final _fmt = NumberFormat('#,##0', 'en_US');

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

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isDarkCard = !appThemeController.hasWallpaper &&
        appThemeController.backgroundColorHex == 0xFF1E242B;
    final cardColor = isDarkCard ? const Color(0xFF2A323D) : Colors.white.withValues(alpha: 0.92);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(s.t('planning_title')),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: s.t('budgets_tab')),
            Tab(text: s.t('debts_loans_tab')),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildBudgetsTab(s, cardColor),
          _buildDebtsLoansTab(s, cardColor),
        ],
      ),
    );
  }

  Widget _buildBudgetsTab(AppStrings s, Color cardColor) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _loadBudgetsData(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final data = snapshot.data!;
        final List<BudgetProgress> items = data['progressList'];
        final Map<int, Category> catMap = data['catMap'];
        final Map<int, Wallet> walletMap = data['walletMap'];

        double totalLimit = 0;
        double totalSpent = 0;
        for (final p in items) {
          totalLimit += p.budget.limitAmount;
          totalSpent += p.spentAmount;
        }
        final remaining = totalLimit - totalSpent;

        return RefreshIndicator(
          onRefresh: () async => setState(() {}),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Summary Card
              Card(
                elevation: 0,
                color: cardColor,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: _metricBox(s.t('total_limit'), _fmt.format(totalLimit), Colors.blue)),
                          Expanded(child: _metricBox(s.t('total_spent'), _fmt.format(totalSpent), Colors.orange)),
                          Expanded(
                            child: _metricBox(
                              s.t('remaining'),
                              _fmt.format(remaining),
                              remaining >= 0 ? const Color(0xFF2DB84C) : Colors.red,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => _showBudgetDialog(s),
                          icon: const Icon(Icons.add),
                          label: Text(s.t('add_budget')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36),
                  child: Center(child: Text(s.t('no_budgets'))),
                )
              else
                ...items.map((item) {
                  final b = item.budget;
                  final cat = catMap[b.categoryId];
                  final wallet = b.walletId != null ? walletMap[b.walletId] : null;
                  final ratio = b.limitAmount > 0 ? (item.spentAmount / b.limitAmount).clamp(0.0, 1.0) : 0.0;
                  final pctText = b.limitAmount > 0
                      ? '${((item.spentAmount / b.limitAmount) * 100).toStringAsFixed(0)}%'
                      : '0%';
                  final isOver = item.spentAmount > b.limitAmount;
                  final barColor = isOver
                      ? Colors.red
                      : ratio >= 0.8
                          ? Colors.orange
                          : const Color(0xFF2DB84C);

                  return Card(
                    elevation: 0,
                    color: cardColor,
                    margin: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _showBudgetDialog(s, existing: b),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: Color(cat?.colorHex ?? 0xFF2DB84C).withValues(alpha: 0.15),
                                  child: Icon(Icons.pie_chart, color: Color(cat?.colorHex ?? 0xFF2DB84C), size: 20),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        cat?.name ?? s.t('category'),
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                      ),
                                      Text(
                                        '${wallet?.name ?? s.t('all_wallets')} • ${DateFormat('dd/MM').format(b.startDate)} - ${DateFormat('dd/MM').format(b.endDate)}',
                                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: barColor.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    isOver ? '${s.t('over_budget')} ($pctText)' : pctText,
                                    style: TextStyle(color: barColor, fontWeight: FontWeight.bold, fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 8,
                                backgroundColor: Colors.grey.withValues(alpha: 0.2),
                                color: barColor,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '${s.t('spent_label')}: ${_fmt.format(item.spentAmount)}',
                                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                                ),
                                Text(
                                  '${s.t('limit_amount')}: ${_fmt.format(b.limitAmount)}',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }

  Future<Map<String, dynamic>> _loadBudgetsData() async {
    final progressList = await FinancialEngineService(database).getAllBudgetProgress();
    final cats = await database.select(database.categories).get();
    final wallets = await database.select(database.wallets).get();
    return {
      'progressList': progressList,
      'catMap': {for (final c in cats) c.id: c},
      'walletMap': {for (final w in wallets) w.id: w},
    };
  }

  Future<void> _showBudgetDialog(AppStrings s, {Budget? existing}) async {
    final cats = (await database.select(database.categories).get())
        .where((c) => c.type == 'expense')
        .toList();
    final wallets = await database.select(database.wallets).get();
    if (!mounted) return;

    int? selectedCatId = existing?.categoryId ?? (cats.isNotEmpty ? cats.first.id : null);
    int? selectedWalletId = existing?.walletId;
    final limitCtrl = TextEditingController(
      text: existing != null ? existing.limitAmount.toStringAsFixed(0) : '',
    );
    final now = DateTime.now();
    DateTime startDate = existing?.startDate ?? DateTime(now.year, now.month, 1);
    DateTime endDate = existing?.endDate ?? DateTime(now.year, now.month + 1, 0);

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? s.t('add_budget') : s.t('edit_budget')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: selectedCatId,
                  decoration: InputDecoration(labelText: s.t('category'), border: const OutlineInputBorder()),
                  items: cats.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))).toList(),
                  onChanged: (val) => setDialogState(() => selectedCatId = val),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  initialValue: selectedWalletId,
                  decoration: InputDecoration(labelText: s.t('wallet'), border: const OutlineInputBorder()),
                  items: [
                    DropdownMenuItem<int?>(value: null, child: Text(s.t('all_wallets'))),
                    ...wallets.map((w) => DropdownMenuItem<int?>(value: w.id, child: Text(w.name))),
                  ],
                  onChanged: (val) => setDialogState(() => selectedWalletId = val),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: limitCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: s.t('limit_amount'), border: const OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.date_range),
                  title: Text('${DateFormat('dd/MM/yyyy').format(startDate)} → ${DateFormat('dd/MM/yyyy').format(endDate)}'),
                  onTap: () async {
                    final range = await showDateRangePicker(
                      context: ctx,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                      initialDateRange: DateTimeRange(start: startDate, end: endDate),
                    );
                    if (range != null) {
                      setDialogState(() {
                        startDate = range.start;
                        endDate = range.end;
                      });
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () async {
                  await (database.delete(database.budgets)..where((b) => b.id.equals(existing.id))).go();
                  if (ctx.mounted) Navigator.pop(ctx);
                  setState(() {});
                  widget.onDataChanged();
                },
                child: Text(s.t('delete'), style: const TextStyle(color: Colors.red)),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.t('cancel'))),
            FilledButton(
              onPressed: () async {
                final limit = double.tryParse(limitCtrl.text.replaceAll(',', ''));
                if (limit == null || limit <= 0 || selectedCatId == null) return;

                if (existing == null) {
                  await database.into(database.budgets).insert(
                        BudgetsCompanion.insert(
                          categoryId: selectedCatId!,
                          walletId: drift.Value(selectedWalletId),
                          limitAmount: limit,
                          startDate: startDate,
                          endDate: endDate,
                        ),
                      );
                } else {
                  await (database.update(database.budgets)..where((b) => b.id.equals(existing.id))).write(
                    BudgetsCompanion(
                      categoryId: drift.Value(selectedCatId!),
                      walletId: drift.Value(selectedWalletId),
                      limitAmount: drift.Value(limit),
                      startDate: drift.Value(startDate),
                      endDate: drift.Value(endDate),
                    ),
                  );
                }
                if (ctx.mounted) Navigator.pop(ctx);
                setState(() {});
                widget.onDataChanged();
              },
              child: Text(s.t('save')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDebtsLoansTab(AppStrings s, Color cardColor) {
    return FutureBuilder<List<Transaction>>(
      future: database.select(database.transactions).get(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final allItems = snapshot.data!.where((t) => t.type == 'debt' || t.type == 'loan').toList()
          ..sort((a, b) => b.date.compareTo(a.date));

        double unpaidPayable = 0;
        double unpaidReceivable = 0;
        for (final t in allItems) {
          if (!t.isSettled) {
            if (t.type == 'debt') unpaidPayable += t.amount;
            if (t.type == 'loan') unpaidReceivable += t.amount;
          }
        }

        final filtered = allItems.where((t) {
          if (_debtFilter == 'unpaid') return !t.isSettled;
          if (_debtFilter == 'settled') return t.isSettled;
          return true;
        }).toList();

        return RefreshIndicator(
          onRefresh: () async => setState(() {}),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Payable / Receivable Summary
              Card(
                elevation: 0,
                color: cardColor,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(child: _metricBox(s.t('i_owe'), _fmt.format(unpaidPayable), Colors.orange)),
                      Expanded(child: _metricBox(s.t('owed_to_me'), _fmt.format(unpaidReceivable), const Color(0xFF2DB84C))),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Filter Chips
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'unpaid', label: Text(s.t('unpaid'))),
                  ButtonSegment(value: 'settled', label: Text(s.t('settled'))),
                  ButtonSegment(value: 'all', label: Text(s.t('all'))),
                ],
                selected: {_debtFilter},
                onSelectionChanged: (val) => setState(() => _debtFilter = val.first),
              ),
              const SizedBox(height: 12),

              if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36),
                  child: Center(child: Text(s.t('no_debts_loans'))),
                )
              else
                ...filtered.map((item) {
                  final isDebt = item.type == 'debt';
                  return Card(
                    elevation: 0,
                    color: cardColor,
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      onTap: () async {
                        final updated = await Navigator.push<bool>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AddTransactionScreen(existingTransaction: item),
                          ),
                        );
                        if (updated == true) {
                          setState(() {});
                          widget.onDataChanged();
                        }
                      },
                      leading: CircleAvatar(
                        backgroundColor: (isDebt ? Colors.orange : Colors.green).withValues(alpha: 0.15),
                        child: Icon(
                          isDebt ? Icons.call_received : Icons.call_made,
                          color: isDebt ? Colors.orange : Colors.green,
                        ),
                      ),
                      title: Text(
                        '${item.personName?.isNotEmpty == true ? item.personName! : '---'} • ${isDebt ? s.t('i_borrowed') : s.t('i_lent')}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        '${DateFormat('dd/MM/yyyy').format(item.date)} • ${item.isSettled ? s.t('settled') : s.t('unpaid')}',
                      ),
                      trailing: item.isSettled
                          ? Text(
                              _fmt.format(item.amount),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                decoration: TextDecoration.lineThrough,
                                color: Colors.grey,
                              ),
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  _fmt.format(item.amount),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: isDebt ? Colors.orange : Colors.green,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                InkWell(
                                  onTap: () async {
                                    await FinancialEngineService(database).settleDebtOrLoan(item);
                                    setState(() {});
                                    widget.onDataChanged();
                                  },
                                  child: Text(
                                    isDebt ? s.t('repay_debt') : s.t('mark_collected'),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blue,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }

  Widget _metricBox(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: color),
        ),
      ],
    );
  }
}
