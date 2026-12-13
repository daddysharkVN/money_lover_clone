import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../main.dart';
import '../database/app_database.dart';
import '../services/export_service.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  String _pieType = 'expense'; // 'expense' or 'income'
  int _touchedPieIndex = -1;
  final _fmt = NumberFormat('#,##0.##', 'en_US');

  final List<Color> _palette = const [
    Color(0xFFFF7043),
    Color(0xFF42A5F5),
    Color(0xFFAB47BC),
    Color(0xFFEC407A),
    Color(0xFF26A69A),
    Color(0xFFFFA726),
    Color(0xFF5C6BC0),
    Color(0xFF66BB6A),
  ];

  void _changeMonth(int delta) {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + delta);
      _touchedPieIndex = -1;
    });
  }

  Future<Map<String, dynamic>> _loadReportData() async {
    final txns = await database.select(database.transactions).get();
    final cats = await database.select(database.categories).get();
    final catMap = {for (final c in cats) c.id: c.name};

    double monthIncome = 0;
    double monthExpense = 0;
    final Map<String, double> categoryTotals = {};

    // Filter for selected month
    for (final t in txns) {
      if (t.date.year == _selectedMonth.year && t.date.month == _selectedMonth.month) {
        if (t.type == 'income') {
          monthIncome += t.amount;
        } else if (t.type == 'expense') {
          monthExpense += t.amount;
        }

        if (t.type == _pieType) {
          final name = catMap[t.categoryId] ?? 'Uncategorized';
          categoryTotals[name] = (categoryTotals[name] ?? 0) + t.amount;
        }
      }
    }

    // Sort category breakdown descending
    final sortedCategories = categoryTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    // Build 6-month trend for Bar Chart ending on _selectedMonth
    final List<Map<String, dynamic>> monthlyTrend = [];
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
      monthlyTrend.add({
        'label': DateFormat('MMM').format(m),
        'income': inc,
        'expense': exp,
      });
    }

    return {
      'monthIncome': monthIncome,
      'monthExpense': monthExpense,
      'netCashFlow': monthIncome - monthExpense,
      'sortedCategories': sortedCategories,
      'monthlyTrend': monthlyTrend,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Financial Reports', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.ios_share_rounded),
            tooltip: 'Export Report',
            onSelected: (format) async {
              final exporter = ExportService(database);
              if (format == 'csv') {
                await exporter.exportToCsv(context);
              } else if (format == 'excel') {
                await exporter.exportToExcel(context);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'csv',
                child: Row(
                  children: [
                    Icon(Icons.description_outlined, size: 20),
                    SizedBox(width: 8),
                    Text('Export to CSV'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'excel',
                child: Row(
                  children: [
                    Icon(Icons.table_chart_outlined, size: 20, color: Color(0xFF2DB84C)),
                    SizedBox(width: 8),
                    Text('Export to Excel (.xlsx)'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _loadReportData(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final data = snapshot.data!;
          final monthIncome = data['monthIncome'] as double;
          final monthExpense = data['monthExpense'] as double;
          final netCashFlow = data['netCashFlow'] as double;
          final sortedCategories = data['sortedCategories'] as List<MapEntry<String, double>>;
          final monthlyTrend = data['monthlyTrend'] as List<Map<String, dynamic>>;

          final pieTotal = sortedCategories.fold<double>(0, (sum, e) => sum + e.value);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Month Selector Bar
              Card(
                elevation: 0,
                color: Colors.white,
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
                        DateFormat('MMMM yyyy').format(_selectedMonth),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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

              // 3-Column Cash Flow Summary Card
              Card(
                elevation: 0,
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: _summaryStat('Total Income', _fmt.format(monthIncome), Colors.blue),
                      ),
                      Container(width: 1, height: 36, color: Colors.grey.shade200),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _summaryStat('Total Expense', _fmt.format(monthExpense), Colors.red),
                      ),
                      Container(width: 1, height: 36, color: Colors.grey.shade200),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _summaryStat(
                          'Net Flow',
                          '${netCashFlow >= 0 ? '+' : ''}${_fmt.format(netCashFlow)}',
                          netCashFlow >= 0 ? const Color(0xFF2DB84C) : Colors.red,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Section 1: Bar Chart (6-Month Income vs Expense)
              Card(
                elevation: 0,
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Income vs. Expense (6-Month Trend)',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Monthly comparison leading up to ${DateFormat('MMM yyyy').format(_selectedMonth)}',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _legendDot(Colors.blue, 'Income'),
                          const SizedBox(width: 16),
                          _legendDot(Colors.redAccent, 'Expense'),
                        ],
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 210,
                        child: _buildBarChart(monthlyTrend),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Section 2: Circle Chart (Category Breakdown)
              Card(
                elevation: 0,
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Category Breakdown',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                          SegmentedButton<String>(
                            style: const ButtonStyle(
                              visualDensity: VisualDensity.compact,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            segments: const [
                              ButtonSegment(value: 'expense', label: Text('Expense')),
                              ButtonSegment(value: 'income', label: Text('Income')),
                            ],
                            selected: {_pieType},
                            onSelectionChanged: (sel) {
                              setState(() {
                                _pieType = sel.first;
                                _touchedPieIndex = -1;
                              });
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      if (sortedCategories.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 36),
                          child: Center(
                            child: Text(
                              'No $_pieType records for ${DateFormat('MMMM yyyy').format(_selectedMonth)}.',
                              style: TextStyle(color: Colors.grey.shade600),
                            ),
                          ),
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
                                          _touchedPieIndex = -1;
                                          return;
                                        }
                                        _touchedPieIndex = response.touchedSection!.touchedSectionIndex;
                                      });
                                    },
                                  ),
                                  sectionsSpace: 2,
                                  centerSpaceRadius: 52,
                                  sections: List.generate(sortedCategories.length, (i) {
                                    final isTouched = i == _touchedPieIndex;
                                    final entry = sortedCategories[i];
                                    final pct = pieTotal > 0 ? (entry.value / pieTotal) * 100 : 0.0;
                                    return PieChartSectionData(
                                      color: _palette[i % _palette.length],
                                      value: entry.value,
                                      title: pct >= 7 ? '${pct.toStringAsFixed(0)}%' : '',
                                      radius: isTouched ? 64 : 54,
                                      titleStyle: const TextStyle(
                                        fontSize: 12,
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
                                    _pieType == 'expense' ? 'Total Spent' : 'Total Earned',
                                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _fmt.format(pieTotal),
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 24),
                        // Organized Category Breakdown Table
                        ...List.generate(sortedCategories.length, (i) {
                          final entry = sortedCategories[i];
                          final color = _palette[i % _palette.length];
                          final pct = pieTotal > 0 ? (entry.value / pieTotal) * 100 : 0.0;

                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    entry.key,
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    '${pct.toStringAsFixed(1)}%',
                                    style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  _fmt.format(entry.value),
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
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

  Widget _buildBarChart(List<Map<String, dynamic>> monthlyTrend) {
    double maxVal = 0;
    for (final m in monthlyTrend) {
      maxVal = math.max(maxVal, math.max(m['income'] as double, m['expense'] as double));
    }
    final topY = maxVal == 0 ? 100.0 : maxVal * 1.2;

    return BarChart(
      BarChartData(
        maxY: topY,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: topY / 4,
          getDrawingHorizontalLine: (_) => FlLine(color: Colors.grey.shade200, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 46,
              getTitlesWidget: (value, meta) {
                if (value == 0) return const SizedBox.shrink();
                return Text(
                  NumberFormat.compact().format(value),
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (value, meta) {
                final idx = value.toInt();
                if (idx < 0 || idx >= monthlyTrend.length) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    monthlyTrend[idx]['label'] as String,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade700),
                  ),
                );
              },
            ),
          ),
        ),
        barGroups: List.generate(monthlyTrend.length, (i) {
          final inc = monthlyTrend[i]['income'] as double;
          final exp = monthlyTrend[i]['expense'] as double;
          return BarChartGroupData(
            x: i,
            barsSpace: 4,
            barRods: [
              BarChartRodData(
                toY: inc,
                color: Colors.blue,
                width: 10,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
              ),
              BarChartRodData(
                toY: exp,
                color: Colors.redAccent,
                width: 10,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
              ),
            ],
          );
        }),
      ),
    );
  }

  Widget _summaryStat(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color),
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
      ],
    );
  }
}
