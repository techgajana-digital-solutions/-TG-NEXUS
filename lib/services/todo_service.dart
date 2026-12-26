import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/todo_model.dart';

class TodoServiceException implements Exception {
  const TodoServiceException(this.message);
  final String message;

  @override
  String toString() => message;
}

class TodoService {
  TodoService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _ref =>
      _firestore.collection('todos');

  Stream<List<TodoRecord>> watchTodos(String ownerId) {
    return _ref
        .where('ownerId', isEqualTo: ownerId)
        .orderBy('dueDate')
        .snapshots()
        .map((s) => s.docs.map(TodoRecord.fromFirestore).toList());
  }

  Future<void> addTodo({
    required String title,
    required String description,
    required TodoPriority priority,
    required DateTime dueDate,
    required AppUser owner,
    String? projectId,
    String? projectName,
    String? moduleId,
    String? moduleName,
  }) async {
    if (title.trim().isEmpty) {
      throw const TodoServiceException('Task title is required.');
    }

    await _ref.add({
      'title': title.trim(),
      'description': description.trim(),
      'priority': priority.key,
      'dueDate': Timestamp.fromDate(dueDate),
      'status': TodoStatus.pending.key,
      'ownerId': owner.uid,
      'ownerName': owner.name,
      'projectId': projectId,
      'projectName': projectName?.trim(),
      'moduleId': moduleId,
      'moduleName': moduleName?.trim(),
      'completedAt': null,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateTodo({
    required String id,
    required String title,
    required String description,
    required TodoPriority priority,
    required DateTime dueDate,
    required TodoStatus status,
    String? projectId,
    String? projectName,
    String? moduleId,
    String? moduleName,
  }) async {
    if (title.trim().isEmpty) {
      throw const TodoServiceException('Task title is required.');
    }

    await _ref.doc(id).update({
      'title': title.trim(),
      'description': description.trim(),
      'priority': priority.key,
      'dueDate': Timestamp.fromDate(dueDate),
      'status': status.key,
      'projectId': projectId,
      'projectName': projectName?.trim(),
      'moduleId': moduleId,
      'moduleName': moduleName?.trim(),
      'completedAt': status == TodoStatus.completed
          ? FieldValue.serverTimestamp()
          : null,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> toggleStatus(TodoRecord todo) async {
    final next = todo.isCompleted ? TodoStatus.pending : TodoStatus.completed;
    await _ref.doc(todo.id).update({
      'status': next.key,
      'completedAt':
          next == TodoStatus.completed ? FieldValue.serverTimestamp() : null,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteTodo(String id) async {
    await _ref.doc(id).delete();
  }
}
