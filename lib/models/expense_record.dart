import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:tg_nexus/core/constants/expense_categories.dart';

class ExpenseRecord {
  const ExpenseRecord({
    required this.id,
    required this.title,
    required this.category,
    this.categoryName,
    required this.amount,
    required this.date,
    required this.createdBy,
    this.createdByName,
    this.notes,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String title;
  final ExpenseCategory category;
  final String? categoryName;
  final double amount;
  final DateTime date;
  final String createdBy;
  final String? createdByName;
  final String? notes;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get effectiveCategory {
    final custom = categoryName?.trim();
    if (custom != null && custom.isNotEmpty) return custom;
    return category.label;
  }

  Color get effectiveColor {
    final lower = effectiveCategory.toLowerCase();
    for (final c in ExpenseCategory.values) {
      if (c.label.toLowerCase() == lower) return c.color;
    }
    return const Color(0xFF6366F1);
  }

  factory ExpenseRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? <String, dynamic>{};
    final rawAmount = data['amount'];
    final rawCat = (data['category'] as String?)?.trim();
    return ExpenseRecord(
      id: doc.id,
      title: (data['title'] as String?) ?? '',
      category: ExpenseCategory.fromLabel(rawCat),
      categoryName: rawCat,
      amount: rawAmount is num ? rawAmount.toDouble() : 0.0,
      date: (data['date'] as Timestamp?)?.toDate() ?? DateTime.now(),
      createdBy: (data['createdBy'] as String?) ?? '',
      createdByName: data['createdByName'] as String?,
      notes: data['notes'] as String?,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
    );
  }
}
