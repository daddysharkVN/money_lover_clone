import 'dart:convert';
import 'dart:io';
import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../database/app_database.dart';

class ExportService {
  final AppDatabase db;
  ExportService(this.db);

  Future<void> exportToCsv(BuildContext context) async {
    final txns = await db.select(db.transactions).get();
    final wallets = await db.select(db.wallets).get();
    final cats = await db.select(db.categories).get();

    final walletMap = {for (final w in wallets) w.id: '${w.name} (${w.currencyCode})'};
    final catMap = {for (final c in cats) c.id: c.name};

    final buffer = StringBuffer();
    // UTF-8 BOM for Vietnamese characters in Excel
    buffer.write('\uFEFF');
    buffer.writeln('Date,Type,Category,Wallet,Amount,Person,Settled,Note');

    for (final t in txns) {
      final dateStr = DateFormat('yyyy-MM-dd').format(t.date);
      final catName = _escapeCsv(catMap[t.categoryId] ?? (t.type == 'transfer' ? 'Transfer' : 'Other'));
      final walletName = _escapeCsv(walletMap[t.walletId] ?? 'Unknown');
      final person = _escapeCsv(t.personName ?? '');
      final note = _escapeCsv(t.note ?? '');
      buffer.writeln('$dateStr,${t.type},$catName,$walletName,${t.amount},$person,${t.isSettled},$note');
    }

    final dir = await getApplicationDocumentsDirectory();
    final fileName = 'MoneyLover_Report_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.csv';
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(utf8.encode(buffer.toString()));

    if (context.mounted) {
      await _shareOrNotify(context, file);
    }
  }

  Future<void> exportToExcel(BuildContext context) async {
    final txns = await db.select(db.transactions).get();
    final wallets = await db.select(db.wallets).get();
    final cats = await db.select(db.categories).get();

    final walletMap = {for (final w in wallets) w.id: '${w.name} (${w.currencyCode})'};
    final catMap = {for (final c in cats) c.id: c.name};

    final excel = Excel.createExcel();
    final Sheet txSheet = excel['Transactions'];
    excel.delete('Sheet1');

    txSheet.appendRow([
      TextCellValue('Date'),
      TextCellValue('Type'),
      TextCellValue('Category'),
      TextCellValue('Wallet'),
      TextCellValue('Amount'),
      TextCellValue('Person'),
      TextCellValue('Settled'),
      TextCellValue('Note'),
    ]);

    final Map<String, double> expenseSummary = {};

    for (final t in txns) {
      final catName = catMap[t.categoryId] ?? (t.type == 'transfer' ? 'Transfer' : 'Other');
      txSheet.appendRow([
        TextCellValue(DateFormat('yyyy-MM-dd').format(t.date)),
        TextCellValue(t.type),
        TextCellValue(catName),
        TextCellValue(walletMap[t.walletId] ?? 'Unknown'),
        DoubleCellValue(t.amount),
        TextCellValue(t.personName ?? ''),
        TextCellValue(t.isSettled ? 'Yes' : 'No'),
        TextCellValue(t.note ?? ''),
      ]);

      if (t.type == 'expense') {
        expenseSummary[catName] = (expenseSummary[catName] ?? 0) + t.amount;
      }
    }

    final Sheet summarySheet = excel['Expense Summary'];
    summarySheet.appendRow([TextCellValue('Category'), TextCellValue('Total Expense')]);
    expenseSummary.forEach((cat, total) {
      summarySheet.appendRow([TextCellValue(cat), DoubleCellValue(total)]);
    });

    final bytes = excel.save();
    if (bytes == null) return;

    final dir = await getApplicationDocumentsDirectory();
    final fileName = 'MoneyLover_Report_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.xlsx';
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes);

    if (context.mounted) {
      await _shareOrNotify(context, file);
    }
  }

  String _escapeCsv(String input) {
    if (input.contains(',') || input.contains('"') || input.contains('\n')) {
      return '"${input.replaceAll('"', '""')}"';
    }
    return input;
  }

  Future<void> _shareOrNotify(BuildContext context, File file) async {
    if (Platform.isIOS || Platform.isAndroid) {
      await Share.shareXFiles([XFile(file.path)], text: 'Money Lover Financial Report');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved report to: ${file.path}')),
      );
    }
  }
}
