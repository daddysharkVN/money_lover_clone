import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

part 'app_database.g.dart';

class Wallets extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get type => text()(); // 'cash', 'bank', 'ewallet'
  TextColumn get currencyCode => text().withDefault(const Constant('VND'))();
  RealColumn get initialBalance => real().withDefault(const Constant(0.0))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get type => text()(); // 'income', 'expense', 'debt_loan'
  TextColumn get iconName => text()();
  IntColumn get colorHex => integer()();
}

class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get walletId => integer().references(Wallets, #id)();
  IntColumn get targetWalletId => integer().nullable().references(Wallets, #id)(); // For transfers
  IntColumn get categoryId => integer().nullable().references(Categories, #id)();
  TextColumn get type => text()(); // 'income', 'expense', 'transfer', 'debt', 'loan'
  RealColumn get amount => real()();
  RealColumn get exchangeRate => real().withDefault(const Constant(1.0))();
  TextColumn get note => text().nullable()();
  TextColumn get personName => text().nullable()(); // For Debt/Loan tracking
  TextColumn get receiptPath => text().nullable()(); // Local image path for OCR receipt
  BoolColumn get isSettled => boolean().withDefault(const Constant(false))(); // For Debt/Loan
  DateTimeColumn get date => dateTime()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

class Budgets extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get categoryId => integer().references(Categories, #id)();
  IntColumn get walletId => integer().nullable().references(Wallets, #id)();
  RealColumn get limitAmount => real()();
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get endDate => dateTime()();
}

class RecurringRules extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get walletId => integer().references(Wallets, #id)();
  IntColumn get categoryId => integer().references(Categories, #id)();
  TextColumn get type => text()();
  RealColumn get amount => real()();
  TextColumn get frequency => text()(); // 'daily', 'weekly', 'monthly', 'yearly'
  DateTimeColumn get nextRunDate => dateTime()();
  TextColumn get note => text().nullable()();
}

@DriftDatabase(tables: [Wallets, Categories, Transactions, Budgets, RecurringRules])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 1;

  // Calculate live wallet balance dynamically
  Future<double> getWalletBalance(int walletId) async {
    final wallet = await (select(wallets)..where((w) => w.id.equals(walletId))).getSingle();
    final txns = await (select(transactions)
          ..where((t) => t.walletId.equals(walletId) | t.targetWalletId.equals(walletId)))
        .get();

    double balance = wallet.initialBalance;
    for (final t in txns) {
      if (t.type == 'income' || t.type == 'debt') {
        balance += t.amount;
      } else if (t.type == 'expense' || t.type == 'loan') {
        balance -= t.amount;
      } else if (t.type == 'transfer') {
        if (t.walletId == walletId) balance -= t.amount;
        if (t.targetWalletId == walletId) balance += (t.amount * t.exchangeRate);
      }
    }
    return balance;
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'moneylover_clone.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}

