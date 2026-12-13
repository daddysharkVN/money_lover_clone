import 'package:drift/drift.dart';
import '../database/app_database.dart';

class BudgetProgress {
  final Budget budget;
  final double spentAmount;

  BudgetProgress({
    required this.budget,
    required this.spentAmount,
  });

  double get remainingAmount => budget.limitAmount - spentAmount;
  double get progressRatio => budget.limitAmount > 0 ? (spentAmount / budget.limitAmount) : 0.0;
}

class FinancialEngineService {
  final AppDatabase db;
  FinancialEngineService(this.db);

  Future<List<BudgetProgress>> getBudgetProgressList() async {
    final budgets = await db.select(db.budgets).get();
    final txns = await db.select(db.transactions).get();

    final List<BudgetProgress> results = [];
    for (final b in budgets) {
      double spent = 0;
      for (final t in txns) {
        if (t.type != 'expense') continue;
        if (t.categoryId != b.categoryId) continue;
        if (b.walletId != null && t.walletId != b.walletId) continue;
        if (t.date.isBefore(b.startDate) || t.date.isAfter(b.endDate)) continue;
        spent += t.amount;
      }
      results.add(BudgetProgress(budget: b, spentAmount: spent));
    }
    return results;
  }

  Future<void> settleDebtOrLoan(Transaction record) async {
    if (record.isSettled) return;

    await db.transaction(() async {
      // 1. Mark debt or loan record as settled
      await (db.update(db.transactions)..where((t) => t.id.equals(record.id))).write(
        TransactionsCompanion(
          isSettled: const Value(true),
          updatedAt: Value(DateTime.now()),
        ),
      );

      // 2. Create offsetting cash-flow transaction
      final isDebt = record.type == 'debt';
      final offsetType = isDebt ? 'expense' : 'income';
      final contact = record.personName?.isNotEmpty == true ? record.personName! : 'Contact';
      final noteText = isDebt ? 'Debt repayment to $contact' : 'Loan collected from $contact';

      await db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              walletId: record.walletId,
              categoryId: Value(record.categoryId),
              type: offsetType,
              amount: record.amount,
              note: Value(noteText),
              date: DateTime.now(),
            ),
          );
    });
  }
}
