import 'package:drift/drift.dart' as drift;
import '../database/app_database.dart';

class BudgetProgress {
  final Budget budget;
  final Category category;
  final double spent;
  final double remaining;
  final double progressRatio;

  BudgetProgress({
    required this.budget,
    required this.category,
    required this.spent,
    required this.remaining,
    required this.progressRatio,
  });

  bool get isOverBudget => spent > budget.limitAmount;
}

class FinancialEngineService {
  final AppDatabase db;
  FinancialEngineService(this.db);

  /// Calculates real-time spending progress against active budgets.
  Future<List<BudgetProgress>> getBudgetProgressList() async {
    final budgets = await db.select(db.budgets).get();
    final categories = await db.select(db.categories).get();
    final transactions = await db.select(db.transactions).get();

    final catMap = {for (final c in categories) c.id: c};
    final List<BudgetProgress> results = [];

    for (final b in budgets) {
      final cat = catMap[b.categoryId];
      if (cat == null) continue;

      double spent = 0;
      for (final t in transactions) {
        if (t.type != 'expense') continue;
        if (t.categoryId != b.categoryId) continue;
        if (b.walletId != null && t.walletId != b.walletId) continue;
        if (t.date.isBefore(b.startDate) || t.date.isAfter(b.endDate)) continue;
        spent += t.amount;
      }

      final remaining = b.limitAmount - spent;
      final ratio = b.limitAmount > 0 ? (spent / b.limitAmount) : 0.0;

      results.add(
        BudgetProgress(
          budget: b,
          category: cat,
          spent: spent,
          remaining: remaining,
          progressRatio: ratio,
        ),
      );
    }

    return results;
  }

  /// Marks a debt/loan as settled and records the corresponding repayment transaction.
  Future<void> settleDebtOrLoan({
    required Transaction debtLoanTxn,
    required int settlementWalletId,
  }) async {
    if (debtLoanTxn.isSettled) return;

    // If I borrowed ('debt'), repaying it is an 'expense'.
    // If I lent ('loan'), collecting it back is an 'income'.
    final repaymentType = debtLoanTxn.type == 'debt' ? 'expense' : 'income';
    final label = debtLoanTxn.type == 'debt' ? 'Debt repayment to' : 'Loan collection from';

    await db.transaction(() async {
      await (db.update(db.transactions)..where((t) => t.id.equals(debtLoanTxn.id))).write(
        const TransactionsCompanion(isSettled: drift.Value(true)),
      );

      await db.into(db.transactions).insert(
        TransactionsCompanion.insert(
          walletId: settlementWalletId,
          categoryId: drift.Value(debtLoanTxn.categoryId),
          type: repaymentType,
          amount: debtLoanTxn.amount,
          note: drift.Value('$label ${debtLoanTxn.personName ?? 'Contact'}'),
          personName: drift.Value(debtLoanTxn.personName),
          date: DateTime.now(),
        ),
      );
    });
  }
}
