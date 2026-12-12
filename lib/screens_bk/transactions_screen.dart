import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../main.dart';
import '../database/app_database.dart';

class TransactionsScreen extends StatefulWidget {
  final VoidCallback onDataChanged;
  const TransactionsScreen({super.key, required this.onDataChanged});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final _fmt = NumberFormat('#,##0', 'en_US');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Transaction History')),
      body: FutureBuilder<List<Transaction>>(
        future: (database.select(database.transactions)..orderBy([(t) => drift.OrderingTerm.desc(t.date)])).get(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final items = snapshot.data!;
          if (items.isEmpty) return const Center(child: Text('No transactions recorded.'));

          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 6),
            itemBuilder: (context, i) {
              final t = items[i];
              final isPositive = t.type == 'income' || t.type == 'debt';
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
                  widget.onDataChanged();
                },
                child: Card(
                  elevation: 0,
                  color: Colors.white,
                  child: ListTile(
                    title: Text(t.note?.isNotEmpty == true ? t.note! : t.type.toUpperCase()),
                    subtitle: Text(
                      '${DateFormat('dd/MM/yyyy').format(t.date)}'
                      '${t.personName != null ? ' • ${t.personName}' : ''}',
                    ),
                    trailing: Text(
                      '${isPositive ? '+' : '-'}${_fmt.format(t.amount)}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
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


