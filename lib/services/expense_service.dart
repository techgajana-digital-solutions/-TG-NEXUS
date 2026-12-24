import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tg_nexus/core/constants/expense_categories.dart';
import 'package:tg_nexus/models/expense_record.dart';

class ExpenseServiceException implements Exception {
  const ExpenseServiceException(this.message);
  final String message;

  @override
  String toString() => message;
}

class ExpenseService {
  ExpenseService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _expensesRef =>
      _firestore.collection('expenses');
  CollectionReference<Map<String, dynamic>> get _categoriesRef =>
      _firestore.collection('expense_categories');

  Stream<List<ExpenseRecord>> watchExpenses() {
    return _expensesRef
        .orderBy('date', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(ExpenseRecord.fromFirestore).toList());
  }

  Stream<List<String>> watchCategories() {
    return _categoriesRef.orderBy('name').snapshots().map((snap) {
      final defaults = [for (final c in ExpenseCategory.values) c.label];
      final seen = <String>{for (final d in defaults) d.toLowerCase()};
      final out = <String>[...defaults];
      for (final doc in snap.docs) {
        final name = ((doc.data()['name'] as String?) ?? '').trim();
        if (name.isNotEmpty && seen.add(name.toLowerCase())) {
          out.add(name);
        }
      }
      return out;
    });
  }

  Future<String> addCategory(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ExpenseServiceException('Category name is required.');
    }
    if (trimmed.length > 60) {
      throw const ExpenseServiceException(
        'Category name must be 60 characters or less.',
      );
    }
    for (final def in ExpenseCategory.values) {
      if (def.label.toLowerCase() == trimmed.toLowerCase()) {
        return def.label;
      }
    }
    final existing = await _categoriesRef.get();
    for (final doc in existing.docs) {
      final n = ((doc.data()['name'] as String?) ?? '').trim();
      if (n.toLowerCase() == trimmed.toLowerCase()) {
        return n;
      }
    }
    await _categoriesRef.add({
      'name': trimmed,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return trimmed;
  }

  Future<void> addExpense({
    required String title,
    required ExpenseCategory category,
    String? categoryLabel,
    required double amount,
    required DateTime date,
    required String createdByUid,
    required String createdByName,
    String? notes,
  }) async {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw const ExpenseServiceException('Expense title is required.');
    }
    if (amount <= 0) {
      throw const ExpenseServiceException('Amount must be greater than zero.');
    }
    final resolvedCategory =
        (categoryLabel != null && categoryLabel.trim().isNotEmpty)
            ? categoryLabel.trim()
            : category.label;

    await _expensesRef.add({
      'title': trimmedTitle,
      'category': resolvedCategory,
      'amount': amount,
      'date': Timestamp.fromDate(date),
      'notes': notes?.trim(),
      'createdBy': createdByUid,
      'createdByName': createdByName,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateExpense({
    required String id,
    required String title,
    required ExpenseCategory category,
    String? categoryLabel,
    required double amount,
    required DateTime date,
    String? notes,
  }) async {
    final trimmedTitle = title.trim();
    if (trimmedTitle.isEmpty) {
      throw const ExpenseServiceException('Expense title is required.');
    }
    if (amount <= 0) {
      throw const ExpenseServiceException('Amount must be greater than zero.');
    }
    final resolvedCategory =
        (categoryLabel != null && categoryLabel.trim().isNotEmpty)
            ? categoryLabel.trim()
            : category.label;

    await _expensesRef.doc(id).update({
      'title': trimmedTitle,
      'category': resolvedCategory,
      'amount': amount,
      'date': Timestamp.fromDate(date),
      'notes': notes?.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteExpense(String id) async {
    await _expensesRef.doc(id).delete();
  }

  /// Pure helper for computing category-wise totals from Firestore records.
  static Map<ExpenseCategory, double> calculateCategoryTotals(
    List<ExpenseRecord> expenses,
  ) {
    final totals = {
      for (final category in ExpenseCategory.values) category: 0.0,
    };
    for (final expense in expenses) {
      totals[expense.category] = (totals[expense.category] ?? 0) + expense.amount;
    }
    return totals;
  }

  static Map<String, double> calculateDynamicCategoryTotals(
    List<ExpenseRecord> expenses,
    List<String> categories,
  ) {
    final totals = <String, double>{
      for (final c in categories) c: 0.0,
    };
    for (final expense in expenses) {
      final key = expense.effectiveCategory;
      totals[key] = (totals[key] ?? 0.0) + expense.amount;
    }
    return totals;
  }

  /// Pure helper for computing overall expense total from Firestore records.
  static double calculateOverallTotal(List<ExpenseRecord> expenses) {
    return expenses.fold<double>(0.0, (total, item) => total + item.amount);
  }
}
