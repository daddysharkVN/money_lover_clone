import 'package:drift/drift.dart' as drift;
import '../database/app_database.dart';

class BudgetProgress {
  final Budget budget;
  final double spentAmount;

  BudgetProgress({
    required this.budget,
    required this.spentAmount,
  });
}

class FinancialEngineService {
  final AppDatabase db;
  FinancialEngineService(this.db);

  Future<List<BudgetProgress>> getAllBudgetProgress() async {
    final budgets = await db.select(db.budgets).get();
    final txns = await db.select(db.transactions).get();

    final List<BudgetProgress> results = [];
    for (final b in budgets) {
      double spent = 0;
      for (final t in txns) {
        if (t.type == 'expense' && t.categoryId == b.categoryId) {
          final matchesWallet = b.walletId == null || t.walletId == b.walletId;
          final inRange = !t.date.isBefore(b.startDate) &&
              !t.date.isAfter(b.endDate.add(const Duration(days: 1)));
          if (matchesWallet && inRange) {
            spent += t.amount;
          }
        }
      }
      results.add(BudgetProgress(budget: b, spentAmount: spent));
    }
    return results;
  }

  Future<void> settleDebtOrLoan(Transaction item) async {
    if (item.isSettled) return;

    await db.transaction(() async {
      await (db.update(db.transactions)..where((t) => t.id.equals(item.id))).write(
        TransactionsCompanion(
          isSettled: const drift.Value(true),
          updatedAt: drift.Value(DateTime.now()),
        ),
      );

      final offsetType = item.type == 'debt' ? 'expense' : 'income';
      final label = item.type == 'debt'
          ? 'Debt Repayment (${item.personName ?? ''})'
          : 'Loan Collected (${item.personName ?? ''})';

      await db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              walletId: item.walletId,
              categoryId: drift.Value(item.categoryId),
              type: offsetType,
              amount: item.amount,
              note: drift.Value(label.trim()),
              personName: drift.Value(item.personName),
              date: DateTime.now(),
            ),
          );
    });
  }
}
