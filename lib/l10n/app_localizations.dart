import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppLocaleController extends ChangeNotifier {
  static const String _prefKey = 'selected_app_language';
  String _languageCode = 'en';

  String get languageCode => _languageCode;
  Locale get locale => Locale(_languageCode);

  Future<void> loadSavedLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefKey);
    if (saved != null && ['en', 'vi', 'zh'].contains(saved)) {
      _languageCode = saved;
      notifyListeners();
    }
  }

  Future<void> setLanguage(String code) async {
    if (!['en', 'vi', 'zh'].contains(code) || _languageCode == code) return;
    _languageCode = code;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, code);
  }
}

class AppStrings {
  final String lang;
  const AppStrings(this.lang);

  static AppStrings of(BuildContext context) {
    final code = Localizations.localeOf(context).languageCode;
    return AppStrings(code);
  }

  String get appTitle => switch (lang) {
        'vi' => 'Quản Lý Chi Tiêu',
        'zh' => '记账管家',
        _ => 'Money Lover Clone',
      };

  // Bottom Navigation
  String get navHome => switch (lang) {
        'vi' => 'Tổng quan',
        'zh' => '首页',
        _ => 'Home',
      };
  String get navTransactions => switch (lang) {
        'vi' => 'Sổ giao dịch',
        'zh' => '明细',
        _ => 'Transactions',
      };
  String get navReports => switch (lang) {
        'vi' => 'Báo cáo',
        'zh' => '报表',
        _ => 'Reports',
      };
  String get navPlanning => switch (lang) {
        'vi' => 'Kế hoạch',
        'zh' => '规划',
        _ => 'Planning',
      };

  // Home Screen
  String get consolidatedNetWorth => switch (lang) {
        'vi' => 'Tổng tài sản ròng',
        'zh' => '合并净资产',
        _ => 'Consolidated Net Worth',
      };
  String allWalletsConvertedTo(String currency) => switch (lang) {
        'vi' => 'Tất cả ví quy đổi sang $currency',
        'zh' => '所有钱包已折算为 $currency',
        _ => 'All wallets converted to $currency',
      };
  String get myWallets => switch (lang) {
        'vi' => 'Ví của tôi',
        'zh' => '我的钱包',
        _ => 'My Wallets',
      };
  String get addWallet => switch (lang) {
        'vi' => '+ Thêm ví',
        'zh' => '+ 添加钱包',
        _ => '+ Add Wallet',
      };
  String get tapForOptions => switch (lang) {
        'vi' => 'Chạm để tùy chỉnh',
        'zh' => '点击查看选项',
        _ => 'Tap for options',
      };
  String get addCashTopUp => switch (lang) {
        'vi' => 'Nạp thêm tiền vào ví',
        'zh' => '增加余额 / 充值',
        _ => 'Add Cash / Top Up',
      };
  String get removeWallet => switch (lang) {
        'vi' => 'Xóa ví',
        'zh' => '删除钱包',
        _ => 'Remove Wallet',
      };
  String thisMonthOverview(String currency) => switch (lang) {
        'vi' => 'Tổng quan tháng này ($currency)',
        'zh' => '本月概览 ($currency)',
        _ => 'This Month Overview ($currency)',
      };
  String get income => switch (lang) {
        'vi' => 'Thu nhập',
        'zh' => '收入',
        _ => 'Income',
      };
  String get expense => switch (lang) {
        'vi' => 'Chi tiêu',
        'zh' => '支出',
        _ => 'Expense',
      };
  String get transfer => switch (lang) {
        'vi' => 'Chuyển khoản',
        'zh' => '转账',
        _ => 'Transfer',
      };
  String get debtLoan => switch (lang) {
        'vi' => 'Vay / Nợ',
        'zh' => '借贷',
        _ => 'Debt/Loan',
      };
  String get recentTransactions => switch (lang) {
        'vi' => 'Giao dịch gần đây',
        'zh' => '近期交易',
        _ => 'Recent Transactions',
      };
  String get noTransactionsYet => switch (lang) {
        'vi' => 'Chưa có giao dịch nào. Bấm + để thêm!',
        'zh' => '暂无交易记录，点击 + 添加！',
        _ => 'No transactions yet. Tap + to add one!',
      };
  String get tapToEdit => switch (lang) {
        'vi' => 'Chạm để sửa',
        'zh' => '点击编辑',
        _ => 'Tap to edit',
      };
  String get cancel => switch (lang) {
        'vi' => 'Hủy',
        'zh' => '取消',
        _ => 'Cancel',
      };
  String get save => switch (lang) {
        'vi' => 'Lưu',
        'zh' => '保存',
        _ => 'Save',
      };
  String get delete => switch (lang) {
        'vi' => 'Xóa',
        'zh' => '删除',
        _ => 'Delete',
      };
  String get newWallet => switch (lang) {
        'vi' => 'Tạo ví mới',
        'zh' => '新建钱包',
        _ => 'New Wallet',
      };
  String get walletName => switch (lang) {
        'vi' => 'Tên ví',
        'zh' => '钱包名称',
        _ => 'Wallet Name',
      };
  String get initialBalance => switch (lang) {
        'vi' => 'Số dư ban đầu',
        'zh' => '初始余额',
        _ => 'Initial Balance',
      };
  String get currency => switch (lang) {
        'vi' => 'Đơn vị tiền tệ',
        'zh' => '货币单位',
        _ => 'Currency',
      };
  String get language => switch (lang) {
        'vi' => 'Ngôn ngữ',
        'zh' => '语言',
        _ => 'Language',
      };

  // Add / Edit Transaction
  String get addTransaction => switch (lang) {
        'vi' => 'Thêm giao dịch',
        'zh' => '记一笔',
        _ => 'Add Transaction',
      };
  String get editTransaction => switch (lang) {
        'vi' => 'Sửa giao dịch',
        'zh' => '编辑交易',
        _ => 'Edit Transaction',
      };
  String get amount => switch (lang) {
        'vi' => 'Số tiền',
        'zh' => '金额',
        _ => 'Amount',
      };
  String get wallet => switch (lang) {
        'vi' => 'Ví',
        'zh' => '钱包',
        _ => 'Wallet',
      };
  String get fromWallet => switch (lang) {
        'vi' => 'Từ ví',
        'zh' => '转出钱包',
        _ => 'From Wallet',
      };
  String get toWallet => switch (lang) {
        'vi' => 'Đến ví',
        'zh' => '转入钱包',
        _ => 'To Wallet',
      };
  String get category => switch (lang) {
        'vi' => 'Danh mục',
        'zh' => '分类',
        _ => 'Category',
      };
  String get note => switch (lang) {
        'vi' => 'Ghi chú',
        'zh' => '备注',
        _ => 'Note',
      };

  // Transactions Screen
  String get transactionHistory => switch (lang) {
        'vi' => 'Lịch sử giao dịch',
        'zh' => '交易历史',
        _ => 'Transaction History',
      };

  // Reports Screen
  String get financialReports => switch (lang) {
        'vi' => 'Báo cáo tài chính',
        'zh' => '财务报表',
        _ => 'Financial Reports',
      };
  String get totalIncome => switch (lang) {
        'vi' => 'Tổng thu',
        'zh' => '总收入',
        _ => 'Total Income',
      };
  String get totalExpense => switch (lang) {
        'vi' => 'Tổng chi',
        'zh' => '总支出',
        _ => 'Total Expense',
      };
  String get netFlow => switch (lang) {
        'vi' => 'Chênh lệch',
        'zh' => '净结余',
        _ => 'Net Flow',
      };
  String get trendTitle => switch (lang) {
        'vi' => 'Thu & Chi (6 tháng gần nhất)',
        'zh' => '收支趋势（近6个月）',
        _ => 'Income vs. Expense (6-Month Trend)',
      };
  String get categoryBreakdown => switch (lang) {
        'vi' => 'Cơ cấu danh mục',
        'zh' => '分类占比',
        _ => 'Category Breakdown',
      };

  // Planning Screen
  String get planningLedgers => switch (lang) {
        'vi' => 'Ngân sách & Sổ nợ',
        'zh' => '预算与借贷',
        _ => 'Planning & Ledgers',
      };
  String get budgetsTab => switch (lang) {
        'vi' => 'Ngân sách',
        'zh' => '预算',
        _ => 'Budgets',
      };
  String get debtsLoansTab => switch (lang) {
        'vi' => 'Vay & Nợ',
        'zh' => '借贷账本',
        _ => 'Debts & Loans',
      };
}
