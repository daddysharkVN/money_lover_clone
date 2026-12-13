import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:drift/drift.dart' as drift;
import 'database/app_database.dart';
import 'l10n/app_localizations.dart';
import 'screens/home_screen.dart';
import 'screens/transactions_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/planning_screen.dart';
import 'screens/add_transaction_screen.dart';
import 'services/recurring_engine_service.dart';
import 'services/icloud_sync_service.dart';
import 'services/app_lock_service.dart';
import 'widgets/app_lock_gate.dart';

late AppDatabase database;
final AppLocaleController localeController = AppLocaleController();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load saved language preference (en, vi, zh)
  await localeController.loadSavedLanguage();

  // Pull newer iCloud snapshot before opening SQLite
  await ICloudSyncService().autoSyncOnLaunch();

  // Initialize Drift database & seed defaults
  database = AppDatabase();
  await _seedInitialData();

  // Generate any overdue recurring transactions
  await RecurringEngineService(database).processDueRecurringTransactions();

  runApp(const MoneyLoverApp());
}

Future<void> _seedInitialData() async {
  final existingWallets = await database.select(database.wallets).get();
  if (existingWallets.isEmpty) {
    await database.into(database.wallets).insert(
      WalletsCompanion.insert(
        name: 'Cash Wallet',
        type: 'cash',
        currencyCode: const drift.Value('VND'),
        initialBalance: const drift.Value(5000000),
      ),
    );
  }

  final existingCats = await database.select(database.categories).get();
  if (existingCats.isEmpty) {
    final defaults = [
      CategoriesCompanion.insert(name: 'Food & Beverage', type: 'expense', iconName: 'restaurant', colorHex: 0xFFFF7043),
      CategoriesCompanion.insert(name: 'Transportation', type: 'expense', iconName: 'directions_car', colorHex: 0xFF42A5F5),
      CategoriesCompanion.insert(name: 'Bills & Utilities', type: 'expense', iconName: 'receipt_long', colorHex: 0xFFAB47BC),
      CategoriesCompanion.insert(name: 'Shopping', type: 'expense', iconName: 'shopping_bag', colorHex: 0xFFEC407A),
      CategoriesCompanion.insert(name: 'Salary', type: 'income', iconName: 'payments', colorHex: 0xFF66BB6A),
      CategoriesCompanion.insert(name: 'Bonus', type: 'income', iconName: 'card_giftcard', colorHex: 0xFF26A69A),
      CategoriesCompanion.insert(name: 'Debt / Loan', type: 'debt_loan', iconName: 'handshake', colorHex: 0xFFFFA726),
    ];
    await database.batch((batch) => batch.insertAll(database.categories, defaults));
  }
}

class MoneyLoverApp extends StatelessWidget {
  const MoneyLoverApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: localeController,
      builder: (context, _) {
        return MaterialApp(
          title: 'Money Lover Clone',
          debugShowCheckedModeBanner: false,
          locale: localeController.locale,
          supportedLocales: const [
            Locale('en'),
            Locale('vi'),
            Locale('zh'),
          ],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: ThemeData(
            useMaterial3: true,
            colorSchemeSeed: const Color(0xFF2DB84C),
            scaffoldBackgroundColor: const Color(0xFFF4F6F8),
          ),
          home: const AppLockGate(child: MainShell()),
        );
      },
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;

  void _refresh() {
    setState(() {});
    ICloudSyncService().uploadDatabase();
  }

  Future<void> _openSecuritySheet() async {
    final lockService = AppLockService();
    bool enabled = await lockService.isLockEnabled();
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Security & iCloud Settings', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                SwitchListTile(
                  title: const Text('Face ID / Touch ID App Lock'),
                  subtitle: const Text('Require authentication when opening the app'),
                  value: enabled,
                  onChanged: (val) async {
                    if (val) {
                      final ok = await lockService.authenticate();
                      if (!ok) return;
                    }
                    await lockService.setLockEnabled(val);
                    setModalState(() => enabled = val);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.cloud_upload_outlined, color: Color(0xFF2DB84C)),
                  title: const Text('Backup Now to iCloud'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await ICloudSyncService().uploadDatabase();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('iCloud backup triggered')),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final screens = [
      HomeScreen(onDataChanged: _refresh),
      TransactionsScreen(onDataChanged: _refresh),
      const ReportsScreen(),
      PlanningScreen(onDataChanged: _refresh),
    ];

    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: screens),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFF2DB84C),
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
        onPressed: () async {
          final added = await Navigator.push<bool>(
            context,
            MaterialPageRoute(builder: (_) => const AddTransactionScreen()),
          );
          if (added == true) _refresh();
        },
        child: const Icon(Icons.add, size: 30),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _navItem(Icons.home_rounded, s.navHome, 0),
            _navItem(Icons.receipt_long_rounded, s.navTransactions, 1),
            const SizedBox(width: 40),
            _navItem(Icons.pie_chart_rounded, s.navReports, 2),
            GestureDetector(
              onLongPress: _openSecuritySheet,
              child: _navItem(Icons.account_balance_wallet_rounded, s.navPlanning, 3),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navItem(IconData icon, String label, int index) {
    final isSelected = _currentIndex == index;
    final color = isSelected ? const Color(0xFF2DB84C) : Colors.grey;
    return InkWell(
      onTap: () => setState(() => _currentIndex = index),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: color,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}
