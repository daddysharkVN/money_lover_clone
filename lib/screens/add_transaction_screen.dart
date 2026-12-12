import 'package:flutter/material.dart';
import 'package:drift/drift.dart' as drift;
import 'package:intl/intl.dart';
import '../main.dart';
import '../database/app_database.dart';
import '../services/receipt_ocr_service.dart';
import '../services/currency_exchange_service.dart';

class AddTransactionScreen extends StatefulWidget {
  const AddTransactionScreen({super.key});

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  String _type = 'expense'; // 'expense', 'income', 'transfer', 'debt', 'loan'
  final _amountCtrl = TextEditingController();
  final _rateCtrl = TextEditingController(text: '1.0');
  final _noteCtrl = TextEditingController();
  final _personCtrl = TextEditingController();
  DateTime _selectedDate = DateTime.now();

  final CurrencyExchangeService _fxService = CurrencyExchangeService();
  bool _fetchingRate = false;

  List<Wallet> _wallets = [];
  List<Category> _categories = [];
  int? _selectedWalletId;
  int? _targetWalletId;
  int? _selectedCategoryId;
  String? _receiptPath;

  @override
  void initState() {
    super.initState();
    _amountCtrl.addListener(() => setState(() {}));
    _rateCtrl.addListener(() => setState(() {}));
    _loadRefs();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _rateCtrl.dispose();
    _noteCtrl.dispose();
    _personCtrl.dispose();
    super.dispose();
  }

  Wallet? get _sourceWallet {
    if (_selectedWalletId == null) return null;
    for (final w in _wallets) {
      if (w.id == _selectedWalletId) return w;
    }
    return null;
  }

  Wallet? get _destinationWallet {
    if (_targetWalletId == null) return null;
    for (final w in _wallets) {
      if (w.id == _targetWalletId) return w;
    }
    return null;
  }

  bool get _isCrossCurrencyTransfer {
    if (_type != 'transfer') return false;
    final src = _sourceWallet;
    final dst = _destinationWallet;
    if (src == null || dst == null) return false;
    return src.currencyCode != dst.currencyCode;
  }

  Future<void> _loadRefs() async {
    final w = await database.select(database.wallets).get();
    final c = await database.select(database.categories).get();
    setState(() {
      _wallets = w;
      _categories = c;
      if (w.isNotEmpty) _selectedWalletId = w.first.id;
      if (w.length > 1) _targetWalletId = w[1].id;
      _syncDefaultCategory();
    });
    await _updateTransferExchangeRate();
  }

  void _syncDefaultCategory() {
    final matching = _categories.where((c) {
      if (_type == 'debt' || _type == 'loan') return c.type == 'debt_loan';
      return c.type == _type;
    }).toList();
    _selectedCategoryId = matching.isNotEmpty ? matching.first.id : null;
  }

  Future<void> _updateTransferExchangeRate() async {
    if (!_isCrossCurrencyTransfer) {
      _rateCtrl.text = '1.0';
      return;
    }

    final src = _sourceWallet!;
    final dst = _destinationWallet!;

    setState(() => _fetchingRate = true);
    try {
      final rate = await _fxService.getExchangeRate(
        from: src.currencyCode,
        to: dst.currencyCode,
      );
      if (mounted) {
        setState(() {
          _rateCtrl.text = rate >= 100
              ? rate.toStringAsFixed(2)
              : rate.toStringAsFixed(6);
        });
      }
    } finally {
      if (mounted) setState(() => _fetchingRate = false);
    }
  }

  Future<void> _scanReceipt() async {
    final res = await ReceiptOcrService().scanReceipt();
    if (res.imagePath != null) {
      setState(() {
        _receiptPath = res.imagePath;
        if (res.detectedAmount != null) {
          _amountCtrl.text = res.detectedAmount!.toStringAsFixed(0);
        }
      });
    }
  }

  Future<void> _saveTransaction() async {
    final amount = double.tryParse(_amountCtrl.text.replaceAll(',', ''));
    if (amount == null || amount <= 0 || _selectedWalletId == null) return;

    if (_type == 'transfer' &&
        (_targetWalletId == null || _targetWalletId == _selectedWalletId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select two different wallets for transfer.')),
      );
      return;
    }

    final parsedRate = _isCrossCurrencyTransfer
        ? (double.tryParse(_rateCtrl.text.replaceAll(',', '')) ?? 1.0)
        : 1.0;

    if (parsedRate <= 0) return;

    await database.into(database.transactions).insert(
          TransactionsCompanion.insert(
            walletId: _selectedWalletId!,
            targetWalletId: drift.Value(_type == 'transfer' ? _targetWalletId : null),
            categoryId: drift.Value(_type == 'transfer' ? null : _selectedCategoryId),
            type: _type,
            amount: amount,
            exchangeRate: drift.Value(parsedRate),
            note: drift.Value(_noteCtrl.text.trim()),
            personName: drift.Value((_type == 'debt' || _type == 'loan') ? _personCtrl.text.trim() : null),
            receiptPath: drift.Value(_receiptPath),
            date: _selectedDate,
          ),
        );

    if (mounted) Navigator.pop(context, true);
  }

  String _formatPreview(double value, String currencyCode) {
    final noDecimals = currencyCode == 'VND' || currencyCode == 'JPY' || currencyCode == 'KRW';
    final fmt = NumberFormat(noDecimals ? '#,##0' : '#,##0.00', 'en_US');
    return '${fmt.format(value)} $currencyCode';
  }

  @override
  Widget build(BuildContext context) {
    final filteredCats = _categories.where((c) {
      if (_type == 'debt' || _type == 'loan') return c.type == 'debt_loan';
      return c.type == _type;
    }).toList();

    final rawAmount = double.tryParse(_amountCtrl.text.replaceAll(',', '')) ?? 0;
    final rawRate = double.tryParse(_rateCtrl.text.replaceAll(',', '')) ?? 1.0;
    final convertedPreview = rawAmount * rawRate;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Add Transaction'),
        actions: [
          IconButton(
            icon: const Icon(Icons.document_scanner_outlined),
            tooltip: 'Scan Receipt OCR',
            onPressed: _scanReceipt,
          ),
          TextButton(
            onPressed: _saveTransaction,
            child: const Text('SAVE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'expense', label: Text('Expense')),
              ButtonSegment(value: 'income', label: Text('Income')),
              ButtonSegment(value: 'transfer', label: Text('Transfer')),
              ButtonSegment(value: 'debt', label: Text('Debt/Loan')),
            ],
            selected: {_type == 'loan' ? 'debt' : _type},
            onSelectionChanged: (set) async {
              setState(() {
                _type = set.first;
                _syncDefaultCategory();
              });
              await _updateTransferExchangeRate();
            },
          ),
          const SizedBox(height: 16),

          // Amount Input
          TextField(
            controller: _amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF2DB84C)),
            decoration: InputDecoration(
              labelText: 'Amount (${_sourceWallet?.currencyCode ?? ''})',
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.attach_money),
            ),
          ),
          const SizedBox(height: 16),

          // Source Wallet Selector
          DropdownButtonFormField<int>(
            initialValue: _selectedWalletId,
            decoration: InputDecoration(
              labelText: _type == 'transfer' ? 'From Wallet' : 'Wallet',
              border: const OutlineInputBorder(),
            ),
            items: _wallets
                .map((w) => DropdownMenuItem(value: w.id, child: Text('${w.name} (${w.currencyCode})')))
                .toList(),
            onChanged: (val) async {
              setState(() => _selectedWalletId = val);
              await _updateTransferExchangeRate();
            },
          ),
          const SizedBox(height: 16),

          // Target Wallet & Live FX Conversion for Transfer
          if (_type == 'transfer') ...[
            DropdownButtonFormField<int>(
              initialValue: _targetWalletId,
              decoration: const InputDecoration(labelText: 'To Wallet', border: OutlineInputBorder()),
              items: _wallets
                  .map((w) => DropdownMenuItem(value: w.id, child: Text('${w.name} (${w.currencyCode})')))
                  .toList(),
              onChanged: (val) async {
                setState(() => _targetWalletId = val);
                await _updateTransferExchangeRate();
              },
            ),
            const SizedBox(height: 16),

            if (_isCrossCurrencyTransfer) ...[
              TextField(
                controller: _rateCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText:
                      'Exchange Rate (1 ${_sourceWallet!.currencyCode} → ${_destinationWallet!.currencyCode})',
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.currency_exchange),
                  suffixIcon: _fetchingRate
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : IconButton(
                          icon: const Icon(Icons.refresh),
                          tooltip: 'Refresh Live Rate',
                          onPressed: _updateTransferExchangeRate,
                        ),
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF2DB84C).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Destination receives:', style: TextStyle(fontWeight: FontWeight.w500)),
                    Text(
                      _formatPreview(convertedPreview, _destinationWallet!.currencyCode),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Color(0xFF2DB84C),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
          ],

          // Debt vs Loan Sub-toggle & Person Name
          if (_type == 'debt' || _type == 'loan') ...[
            Row(
              children: [
                ChoiceChip(
                  label: const Text('I Borrowed (Debt)'),
                  selected: _type == 'debt',
                  onSelected: (_) => setState(() => _type = 'debt'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('I Lent (Loan)'),
                  selected: _type == 'loan',
                  onSelected: (_) => setState(() => _type = 'loan'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _personCtrl,
              decoration: const InputDecoration(
                labelText: 'Person / Contact Name',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Category Picker
          if (_type != 'transfer') ...[
            DropdownButtonFormField<int>(
              initialValue: _selectedCategoryId,
              decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder()),
              items: filteredCats.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))).toList(),
              onChanged: (val) => setState(() => _selectedCategoryId = val),
            ),
            const SizedBox(height: 16),
          ],

          // Date Picker
          ListTile(
            shape: RoundedRectangleBorder(
              side: BorderSide(color: Colors.grey.shade400),
              borderRadius: BorderRadius.circular(4),
            ),
            leading: const Icon(Icons.calendar_today),
            title: Text(DateFormat('EEEE, dd MMM yyyy').format(_selectedDate)),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _selectedDate,
                firstDate: DateTime(2015),
                lastDate: DateTime(2035),
              );
              if (picked != null) setState(() => _selectedDate = picked);
            },
          ),
          const SizedBox(height: 16),

          // Note
          TextField(
            controller: _noteCtrl,
            decoration: const InputDecoration(
              labelText: 'Note',
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.notes),
            ),
          ),

          if (_receiptPath != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text('Receipt attached: $_receiptPath', style: const TextStyle(color: Colors.green)),
            ),
        ],
      ),
    );
  }
}
