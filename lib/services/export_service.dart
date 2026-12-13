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

  Future<void> exportCsv(BuildContext context) async {
    final txns = await db.select(db.transactions).get();
    final wallets = await db.select(db.wallets).get();
    final cats = await db.select(db.categories).get();

    final walletMap = {for (final w in wallets) w.id: w};
    final catMap = {for (final c in cats) c.id: c.name};

    final sb = StringBuffer();
    sb.writeln('Date,Type,Category,Wallet,Amount,Currency,Person,Note,Settled');

    for (final t in txns) {
      final w = walletMap[t.walletId];
      final dateStr = DateFormat('yyyy-MM-dd').format(t.date);
      final catName = (catMap[t.categoryId] ?? '').replaceAll('"', '""');
      final walletName = (w?.name ?? '').replaceAll('"', '""');
      final person = (t.personName ?? '').replaceAll('"', '""');
      final note = (t.note ?? '').replaceAll('"', '""');
      sb.writeln(
        '$dateStr,${t.type},"$catName","$walletName",${t.amount},${w?.currencyCode ?? ''},"$person","$note",${t.isSettled}',
      );
    }

    final dir = await getApplicationDocumentsDirectory();
    final filePath = p.join(dir.path, 'moneylover_report_${DateTime.now().millisecondsSinceEpoch}.csv');
    final file = File(filePath);
    // UTF-8 BOM for proper Vietnamese/Chinese rendering in Excel
    final bytes = [0xEF, 0xBB, 0xBF, ...utf8.encode(sb.toString())];
    await file.writeAsBytes(bytes, flush: true);

    if (!context.mounted) return;
    await _shareOrNotify(context, filePath);
  }

  Future<void> exportExcel(BuildContext context) async {
    final txns = await db.select(db.transactions).get();
    final wallets = await db.select(db.wallets).get();
    final cats = await db.select(db.categories).get();

    final walletMap = {for (final w in wallets) w.id: w};
    final catMap = {for (final c in cats) c.id: c.name};

    final excel = Excel.createExcel();
    final sheet = excel['Transactions'];
    excel.setDefaultSheet('Transactions');

    sheet.appendRow([
      TextCellValue('Date'),
      TextCellValue('Type'),
      TextCellValue('Category'),
      TextCellValue('Wallet'),
      TextCellValue('Amount'),
      TextCellValue('Currency'),
      TextCellValue('Person'),
      TextCellValue('Note'),
      TextCellValue('Settled'),
    ]);

    for (final t in txns) {
      final w = walletMap[t.walletId];
      sheet.appendRow([
        TextCellValue(DateFormat('yyyy-MM-dd').format(t.date)),
        TextCellValue(t.type),
        TextCellValue(catMap[t.categoryId] ?? ''),
        TextCellValue(w?.name ?? ''),
        DoubleCellValue(t.amount),
        TextCellValue(w?.currencyCode ?? ''),
        TextCellValue(t.personName ?? ''),
        TextCellValue(t.note ?? ''),
        TextCellValue(t.isSettled ? 'Yes' : 'No'),
      ]);
    }

    final fileBytes = excel.encode();
    if (fileBytes == null) return;

    final dir = await getApplicationDocumentsDirectory();
    final filePath = p.join(dir.path, 'moneylover_report_${DateTime.now().millisecondsSinceEpoch}.xlsx');
    final file = File(filePath);
    await file.writeAsBytes(fileBytes, flush: true);

    if (!context.mounted) return;
    await _shareOrNotify(context, filePath);
  }

  Future<void> _shareOrNotify(BuildContext context, String filePath) async {
    if (Platform.isIOS || Platform.isAndroid) {
      await Share.shareXFiles([XFile(filePath)], text: 'Money Lover Financial Report');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved report to: $filePath')),
      );
    }
  }
}
