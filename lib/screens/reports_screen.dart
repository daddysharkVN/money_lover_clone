import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../main.dart';
import '../database/app_database.dart';
import '../l10n/app_localizations.dart';
import '../services/app_theme_service.dart';
import '../services/export_service.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  String _pieType = 'expense';
  int _touchedIndex = -1;
  final _fmt = NumberFormat('#,##0', 'en_US');

  void _changeMonth(int delta) {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + delta);
      _touchedIndex = -1;
    });
  }

  Future<Map<String, dynamic>> _loadReportData() async {
    final txns = await database.select(database.transactions).get();
    final cats = await database.select(database.categories).get();
    final catMap = {for (final c in cats) c.id: c};

    double monthIncome = 0;
    double monthExpense = 0;
    final Map<String, double> categoryTotals = {};
    final Map<String, Color> categoryColors = {};

    for (final t in txns) {
      if (t.date.year == _selectedMonth.year && t.date.month == _selectedMonth.month) {
        if (t.type == 'income') monthIncome += t.amount;
        if (t.type == 'expense') monthExpense += t.amount;

        if (t.type == _pieType) {
          final cat = catMap[t.categoryId];
          final name = cat?.name ?? 'Other';
          categoryTotals[name] = (categoryTotals[name] ?? 0) + t.amount;
          categoryColors[name] = cat != null ? Color(cat.colorHex) : Colors.blueGrey;
        }
      }
    }

    // Build 6-month trend ending at _selectedMonth
    final List<Map<String, dynamic>> trend = [];
    for (int i = 5; i >= 0; i--) {
      final m = DateTime(_selectedMonth.year, _selectedMonth.month - i);
      double inc = 0;
      double exp = 0;
      for (final t in txns) {
        if (t.date.year == m.year && t.date.month == m.month) {
          if (t.type == 'income') inc += t.amount;
          if (t.type == 'expense') exp += t.amount;
        }
      }
      trend.add({
        'label': DateFormat('MMM').format(m),
        'income': inc,
        'expense': exp,
      });
    }

    return {
      'monthIncome': monthIncome,
      'monthExpense': monthExpense,
      'netFlow': monthIncome - monthExpense,
      'categoryTotals': categoryTotals,
      'categoryColors': categoryColors,
      'trend': trend,
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isDarkCard = !appThemeController.hasWallpaper &&
        appThemeController.backgroundColorHex == 0xFF1E242B;
    final cardColor = isDarkCard ? const Color(0xFF2A323D) : Colors.white.withValues(alpha: 0.92);
    final fallbackColors = [Colors.orange, Colors.blue, Colors.purple, Colors.pink, Colors.teal, Colors.amber];

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(s.t('reports_title')),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.ios_share_rounded),
            onSelected: (format) async {
              final exporter = ExportService(database);
              if (format == 'csv') {
                await exporter.exportCsv(context);
              } else if (format == 'excel') {
                await exporter.exportExcel(context);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'csv', child: Text(s.t('export_csv'))),
              PopupMenuItem(value: 'excel', child: Text(s.t('export_excel'))),
            ],
          ),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _loadReportData(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final data = snapshot.data!;
          final double monthIncome = data['monthIncome'];
          final double monthExpense = data['monthExpense'];
          final double netFlow = data['netFlow'];
          final Map<String, double> categoryTotals = data['categoryTotals'];
          final Map<String, Color> categoryColors = data['categoryColors'];
          final List<Map<String, dynamic>> trend = data['trend'];

          final entries = categoryTotals.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value));
          final pieTotal = entries.fold<double>(0, (sum, e) => sum + e.value);

          double maxBarY = 10;
          for (final item in trend) {
            if ((item['income'] as double) > maxBarY) maxBarY = item['income'];
            if ((item['expense'] as double) > maxBarY) maxBarY = item['expense'];
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Month Selector
              Card(
                elevation: 0,
                color: cardColor,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left),
                        onPressed: () => _changeMonth(-1),
                      ),
                      Text(
                        DateFormat('MMMM yyyy', appLocaleController.locale.languageCode).format(_selectedMonth),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right),
                        onPressed: () => _changeMonth(1),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 3-Column Cash Flow Summary
              Card(
                elevation: 0,
                color: cardColor,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: _metricColumn(s.t('total_income'), monthIncome, Colors.blue),
                      ),
                      Expanded(
                        child: _metricColumn(s.t('total_expense'), monthExpense, Colors.red),
                      ),
                      Expanded(
                        child: _metricColumn(
                          s.t('net_flow'),
                          netFlow,
                          netFlow >= 0 ? const Color(0xFF2DB84C) : Colors.orange,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // 6-Month Bar Chart
              Card(
                elevation: 0,
                color: cardColor,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(s.t('six_month_trend'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                          Row(
                            children: [
                              _legendDot(Colors.blue, s.t('income')),
                              const SizedBox(width: 10),
                              _legendDot(Colors.red, s.t('expense')),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 190,
                        child: BarChart(
                          BarChartData(
                            maxY: maxBarY * 1.2,
                            gridData: const FlGridData(show: true, drawVerticalLine: false),
                            borderData: FlBorderData(show: false),
                            titlesData: FlTitlesData(
                              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  getTitlesWidget: (value, meta) {
                                    final idx = value.toInt();
                                    if (idx < 0 || idx >= trend.length) return const SizedBox.shrink();
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(trend[idx]['label'], style: const TextStyle(fontSize: 11)),
                                    );
                                  },
                                ),
                              ),
                            ),
                            barGroups: List.generate(trend.length, (i) {
                              return BarChartGroupData(
                                x: i,
                                barsSpace: 4,
                                barRods: [
                                  BarChartRodData(
                                    toY: trend[i]['income'],
                                    color: Colors.blue,
                                    width: 10,
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                  ),
                                  BarChartRodData(
                                    toY: trend[i]['expense'],
                                    color: Colors.red,
                                    width: 10,
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                  ),
                                ],
                              );
                            }),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Category Circle (Donut) Chart
              Card(
                elevation: 0,
                color: cardColor,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(s.t('category_breakdown'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                          SegmentedButton<String>(
                            segments: [
                              ButtonSegment(value: 'expense', label: Text(s.t('expense'), style: const TextStyle(fontSize: 12))),
                              ButtonSegment(value: 'income', label: Text(s.t('income'), style: const TextStyle(fontSize: 12))),
                            ],
                            selected: {_pieType},
                            onSelectionChanged: (val) {
                              setState(() {
                                _pieType = val.first;
                                _touchedIndex = -1;
                              });
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (entries.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 32),
                          child: Center(child: Text(s.t('no_data_period'))),
                        )
                      else ...[
                        SizedBox(
                          height: 220,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              PieChart(
                                PieChartData(
                                  pieTouchData: PieTouchData(
                                    touchCallback: (event, response) {
                                      setState(() {
                                        if (!event.isInterestedForInteractions ||
                                            response == null ||
                                            response.touchedSection == null) {
                                          _touchedIndex = -1;
                                          return;
                                        }
                                        _touchedIndex = response.touchedSection!.touchedSectionIndex;
                                      });
                                    },
                                  ),
                                  sectionsSpace: 2,
                                  centerSpaceRadius: 54,
                                  sections: List.generate(entries.length, (i) {
                                    final isTouched = i == _touchedIndex;
                                    final color = categoryColors[entries[i].key] ?? fallbackColors[i % fallbackColors.length];
                                    final pct = pieTotal > 0 ? (entries[i].value / pieTotal) * 100 : 0;
                                    return PieChartSectionData(
                                      color: color,
                                      value: entries[i].value,
                                      title: pct >= 8 ? '${pct.toStringAsFixed(0)}%' : '',
                                      radius: isTouched ? 64 : 54,
                                      titleStyle: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    );
                                  }),
                                ),
                              ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _pieType == 'expense' ? s.t('total_expense') : s.t('total_income'),
                                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _fmt.format(pieTotal),
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const Divider(),
                        ...List.generate(entries.length, (i) {
                          final item = entries[i];
                          final color = categoryColors[item.key] ?? fallbackColors[i % fallbackColors.length];
                          final pct = pieTotal > 0 ? (item.value / pieTotal) * 100 : 0;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                CircleAvatar(backgroundColor: color, radius: 7),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    item.key,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w500),
                                  ),
                                ),
                                Text(
                                  '${pct.toStringAsFixed(1)}%',
                                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  _fmt.format(item.value),
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _metricColumn(String label, double value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 4),
        Text(
          _fmt.format(value),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: color),
        ),
      ],
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(backgroundColor: color, radius: 5),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}
