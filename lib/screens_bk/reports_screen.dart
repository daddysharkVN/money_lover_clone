import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../main.dart';
import '../database/app_database.dart';

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  Future<Map<String, double>> _getCategoryBreakdown() async {
    final txns = await database.select(database.transactions).get();
    final cats = await database.select(database.categories).get();
    final catMap = {for (final c in cats) c.id: c.name};

    final Map<String, double> totals = {};
    for (final t in txns) {
      if (t.type == 'expense') {
        final name = catMap[t.categoryId] ?? 'Other';
        totals[name] = (totals[name] ?? 0) + t.amount;
      }
    }
    return totals;
  }

  @override
  Widget build(BuildContext context) {
    final colors = [Colors.orange, Colors.blue, Colors.purple, Colors.pink, Colors.teal, Colors.amber];
    final fmt = NumberFormat('#,##0', 'en_US');

    return Scaffold(
      appBar: AppBar(title: const Text('Expense Breakdown')),
      body: FutureBuilder<Map<String, double>>(
        future: _getCategoryBreakdown(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final data = snapshot.data!;
          if (data.isEmpty) return const Center(child: Text('Add some expenses to see charts.'));

          final entries = data.entries.toList();
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                SizedBox(
                  height: 240,
                  child: PieChart(
                    PieChartData(
                      sectionsSpace: 2,
                      centerSpaceRadius: 45,
                      sections: List.generate(entries.length, (i) {
                        return PieChartSectionData(
                          color: colors[i % colors.length],
                          value: entries[i].value,
                          title: entries[i].key,
                          radius: 65,
                          titleStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                        );
                      }),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Expanded(
                  child: ListView.builder(
                    itemCount: entries.length,
                    itemBuilder: (_, i) => ListTile(
                      leading: CircleAvatar(backgroundColor: colors[i % colors.length], radius: 8),
                      title: Text(entries[i].key),
                      trailing: Text('${fmt.format(entries[i].value)} ₫', style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}


