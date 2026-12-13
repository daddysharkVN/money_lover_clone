import 'package:flutter/material.dart';
import 'package:drift/drift.dart' as drift;
import 'package:intl/intl.dart';
import '../main.dart';
import '../database/app_database.dart';
import '../l10n/app_localizations.dart';
import '../services/app_theme_service.dart';
import 'add_transaction_screen.dart';

class TransactionsScreen extends StatefulWidget {
  final VoidCallback onDataChanged;
  const TransactionsScreen({super.key, required this.onDataChanged});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final _fmt = NumberFormat('#,##0.##', 'en_US');

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isDarkCard = !appThemeController.hasWallpaper &&
        appThemeController.backgroundColorHex == 0xFF1E242B;
    final cardColor = isDarkCard ? const Color(0xFF2A323D) : Colors.white.withValues(alpha: 0.92);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: Text(s.t('tx_history'))),
      body: FutureBuilder<List<Transaction>>(
        future: (database.select(database.transactions)..orderBy([(t) => drift.OrderingTerm.desc(t.date)])).get(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final items = snapshot.data!;
          if (items.isEmpty) return Center(child: Text(s.t('no_tx_recorded')));

          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 6),
            itemBuilder: (context, i) {
              final t = items[i];
              final isPositive = t.type == 'income' || t.type == 'debt';
              final typeLabel = switch (t.type) {
                'income' => s.t('income'),
                'expense' => s.t('expense'),
                'transfer' => s.t('transfer'),
                'debt' => s.t('i_borrowed'),
                'loan' => s.t('i_lent'),
                _ => t.type.toUpperCase(),
              };

              return Dismissible(
                key: ValueKey(t.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  color: Colors.red,
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  child: const Icon(Icons.delete, color: Colors.white),
                ),
                onDismissed: (_) async {
                  await (database.delete(database.transactions)..where((row) => row.id.equals(t.id))).go();
                  setState(() {});
                  widget.onDataChanged();
                },
                child: Card(
                  elevation: 0,
                  color: cardColor,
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
                    leading: CircleAvatar(
                      backgroundColor: (isPositive ? Colors.blue : Colors.red).withValues(alpha: 0.12),
                      child: Icon(
                        isPositive ? Icons.arrow_downward : Icons.arrow_upward,
                        color: isPositive ? Colors.blue : Colors.red,
                        size: 20,
                      ),
                    ),
                    title: Text(
                      t.note?.isNotEmpty == true ? t.note! : typeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${DateFormat('dd/MM/yyyy').format(t.date)}'
                      '${t.personName != null && t.personName!.isNotEmpty ? ' • ${t.personName}' : ''}'
                      ' • ${s.t('tap_to_edit')}',
                    ),
                    trailing: Text(
                      '${isPositive ? '+' : '-'}${_fmt.format(t.amount)}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: isPositive ? Colors.blue : Colors.red,
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
