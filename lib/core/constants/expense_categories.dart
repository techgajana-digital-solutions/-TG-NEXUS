import 'package:flutter/material.dart';

/// Initial expense categories for Admin My Expense module.
enum ExpenseCategory {
  software('Software', Icons.computer_rounded, Color(0xFF4F46E5)),
  food('Food', Icons.restaurant_rounded, Color(0xFF059669)),
  tea('Tea', Icons.local_cafe_rounded, Color(0xFFD97706));

  const ExpenseCategory(this.label, this.icon, this.color);

  final String label;
  final IconData icon;
  final Color color;

  static ExpenseCategory fromLabel(String? value) {
    return ExpenseCategory.values.firstWhere(
      (c) => c.label.toLowerCase() == value?.toLowerCase(),
      orElse: () => ExpenseCategory.software,
    );
  }
}
