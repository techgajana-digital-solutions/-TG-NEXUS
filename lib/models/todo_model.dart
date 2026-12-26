import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

enum TodoPriority {
  high('high', 'High', Color(0xFFDC2626)),
  medium('medium', 'Medium', Color(0xFFD97706)),
  low('low', 'Low', Color(0xFF0284C7));

  const TodoPriority(this.key, this.label, this.color);
  final String key;
  final String label;
  final Color color;

  static TodoPriority fromKey(String? value) {
    return TodoPriority.values.firstWhere(
      (p) => p.key == value,
      orElse: () => TodoPriority.medium,
    );
  }
}

enum TodoStatus {
  pending('pending', 'Pending', Color(0xFFD97706)),
  completed('completed', 'Completed', Color(0xFF059669));

  const TodoStatus(this.key, this.label, this.color);
  final String key;
  final String label;
  final Color color;

  static TodoStatus fromKey(String? value) {
    return TodoStatus.values.firstWhere(
      (s) => s.key == value,
      orElse: () => TodoStatus.pending,
    );
  }
}

class TodoRecord {
  const TodoRecord({
    required this.id,
    required this.title,
    required this.description,
    required this.priority,
    required this.dueDate,
    required this.status,
    required this.ownerId,
    required this.ownerName,
    this.projectId,
    this.projectName,
    this.moduleId,
    this.moduleName,
    this.completedAt,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String description;
  final TodoPriority priority;
  final DateTime dueDate;
  final TodoStatus status;
  final String ownerId;
  final String ownerName;
  final String? projectId;
  final String? projectName;
  final String? moduleId;
  final String? moduleName;
  final DateTime? completedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isCompleted => status == TodoStatus.completed;

  bool get isOverdue {
    if (isCompleted) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    return due.isBefore(today);
  }

  factory TodoRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? <String, dynamic>{};
    return TodoRecord(
      id: doc.id,
      title: (d['title'] as String?) ?? '',
      description: (d['description'] as String?) ?? '',
      priority: TodoPriority.fromKey(d['priority'] as String?),
      dueDate: (d['dueDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      status: TodoStatus.fromKey(d['status'] as String?),
      ownerId: (d['ownerId'] as String?) ?? '',
      ownerName: (d['ownerName'] as String?) ?? '',
      projectId: d['projectId'] as String?,
      projectName: d['projectName'] as String?,
      moduleId: d['moduleId'] as String?,
      moduleName: d['moduleName'] as String?,
      completedAt: (d['completedAt'] as Timestamp?)?.toDate(),
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
    );
  }
}
