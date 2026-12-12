import 'package:drift/drift.dart' as drift;
import '../database/app_database.dart';

class RecurringEngineService {
  final AppDatabase db;
  RecurringEngineService(this.db);

  /// Checks all active recurring rules and inserts due transactions up to today.
  Future<int> processDueRecurringTransactions() async {
    final now = DateTime.now();
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
    final rules = await db.select(db.recurringRules).get();
    int generatedCount = 0;

    for (final rule in rules) {
      DateTime cursor = rule.nextRunDate;
      bool updated = false;

      while (!cursor.isAfter(todayEnd)) {
        await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            walletId: rule.walletId,
            categoryId: drift.Value(rule.categoryId),
            type: rule.type,
            amount: rule.amount,
            note: drift.Value(
              rule.note?.isNotEmpty == true
                  ? '${rule.note} (Recurring)'
                  : 'Recurring ${rule.frequency}',
            ),
            date: cursor,
          ),
        );
        generatedCount++;
        cursor = _advanceDate(cursor, rule.frequency);
        updated = true;
      }

      if (updated) {
        await (db.update(db.recurringRules)..where((r) => r.id.equals(rule.id))).write(
          RecurringRulesCompanion(nextRunDate: drift.Value(cursor)),
        );
      }
    }

    return generatedCount;
  }

  DateTime _advanceDate(DateTime current, String frequency) {
    switch (frequency) {
      case 'daily':
        return current.add(const Duration(days: 1));
      case 'weekly':
        return current.add(const Duration(days: 7));
      case 'monthly':
        final nextMonth = current.month == 12 ? 1 : current.month + 1;
        final nextYear = current.month == 12 ? current.year + 1 : current.year;
        final maxDay = DateTime(nextYear, nextMonth + 1, 0).day;
        final clampedDay = current.day > maxDay ? maxDay : current.day;
        return DateTime(nextYear, nextMonth, clampedDay, current.hour, current.minute);
      case 'yearly':
        final nextYear = current.year + 1;
        final maxDay = DateTime(nextYear, current.month + 1, 0).day;
        final clampedDay = current.day > maxDay ? maxDay : current.day;
        return DateTime(nextYear, current.month, clampedDay, current.hour, current.minute);
      default:
        return current.add(const Duration(days: 30));
    }
  }
}
