import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../main.dart';
import '../database/app_database.dart';

class PlanningScreen extends StatefulWidget {
  final VoidCallback onDataChanged;
  const PlanningScreen({super.key, required this.onDataChanged});

  @override
  State<PlanningScreen> createState() => _PlanningScreenState();
}

class _PlanningScreenState extends State<PlanningScreen> {
  final _fmt = NumberFormat('#,##0', 'en_US');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Debts, Loans & Budgets')),
      body: FutureBuilder<List<Transaction>>(
        future: database.select(database.transactions).get(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final debtsLoans = snapshot.data!.where((t) => t.type == 'debt' || t.type == 'loan').toList();

          if (debtsLoans.isEmpty) {
            return const Center(child: Text('No active debts or loans. Add one via + -> Debt/Loan.'));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: debtsLoans.length,
            itemBuilder: (_, i) {
              final item = debtsLoans[i];
              return Card(
                elevation: 0,
                color: Colors.white,
                child: ListTile(
                  leading: Icon(
                    item.type == 'debt' ? Icons.call_received : Icons.call_made,
                    color: item.type == 'debt' ? Colors.orange : Colors.green,
                  ),
                  title: Text('${item.personName ?? 'Unknown'} (${item.type.toUpperCase()})'),
                  subtitle: Text(item.isSettled ? 'Settled' : 'Unpaid'),
                  trailing: Text('${_fmt.format(item.amount)} ₫', style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              );
            },
          );
        },
      ),
    );
  }
}


