import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/constants/roles.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/models/crm_models.dart';
import 'package:tg_nexus/models/expense_record.dart';
import 'package:tg_nexus/models/meeting_model.dart';
import 'package:tg_nexus/models/todo_model.dart';
import 'package:tg_nexus/services/auth_service.dart';
import 'package:tg_nexus/services/bdm_service.dart';
import 'package:tg_nexus/services/crm_service.dart';
import 'package:tg_nexus/services/expense_service.dart';
import 'package:tg_nexus/services/media_service.dart';
import 'package:tg_nexus/services/meeting_service.dart';
import 'package:tg_nexus/services/todo_service.dart';
import 'package:tg_nexus/services/user_service.dart';

class AuthErrorNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setError(String? message) => state = message;
}

final authErrorProvider = NotifierProvider<AuthErrorNotifier, String?>(
  AuthErrorNotifier.new,
);

final authServiceProvider = Provider<AuthService>((ref) => AuthService());
final userServiceProvider = Provider<UserService>((ref) => UserService());
final expenseServiceProvider =
    Provider<ExpenseService>((ref) => ExpenseService());
final crmServiceProvider = Provider<CrmService>((ref) => CrmService());
final mediaServiceProvider = Provider<MediaService>((ref) => MediaService());
final meetingServiceProvider =
    Provider<MeetingService>((ref) => MeetingService());
final todoServiceProvider = Provider<TodoService>((ref) => TodoService());
final bdmServiceProvider = Provider<BdmService>((ref) => BdmService());

final authStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(authServiceProvider).authStateChanges();
});

final currentUserProfileProvider = StreamProvider<AppUser?>((ref) {
  final authUser = ref.watch(authStateProvider).value;
  if (authUser == null) return Stream.value(null);
  return ref.watch(authServiceProvider).watchUserProfile(authUser.uid);
});

final usersStreamProvider = StreamProvider<List<AppUser>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null || !profile.isAdmin || !profile.isActive) {
    return Stream.value(const []);
  }
  return ref.watch(userServiceProvider).watchUsers();
});

final expensesStreamProvider = StreamProvider<List<ExpenseRecord>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null || !profile.isAdmin || !profile.isActive) {
    return Stream.value(const []);
  }
  return ref.watch(expenseServiceProvider).watchExpenses();
});

final expenseCategoriesStreamProvider = StreamProvider<List<String>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null || !profile.isAdmin || !profile.isActive) {
    return Stream.value(const ['Software', 'Food', 'Tea']);
  }
  return ref.watch(expenseServiceProvider).watchCategories();
});

// Sales Person list for BDM CRM filtering and assignment
final salesPersonsProvider = StreamProvider<List<AppUser>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null ||
      !profile.isActive ||
      (profile.role != UserRole.bdm && profile.role != UserRole.admin)) {
    return Stream.value(const []);
  }
  return FirebaseFirestore.instance
      .collection('users')
      .where('role', isEqualTo: UserRole.salesPerson.key)
      .snapshots()
      .map((s) => s.docs.map(AppUser.fromFirestore).toList());
});

// Shared CRM Streams
final crmStagesStreamProvider = StreamProvider<List<CrmStage>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null ||
      !profile.isActive ||
      (profile.role != UserRole.admin &&
          profile.role != UserRole.bdm &&
          profile.role != UserRole.salesPerson)) {
    return Stream.value(const []);
  }
  return ref.watch(crmServiceProvider).watchStages(profile);
});

final crmLeadsStreamProvider = StreamProvider<List<CrmLead>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null ||
      !profile.isActive ||
      (profile.role != UserRole.admin &&
          profile.role != UserRole.bdm &&
          profile.role != UserRole.salesPerson)) {
    return Stream.value(const []);
  }
  return ref.watch(crmServiceProvider).watchLeadsForUser(profile);
});

final crmChatterStreamProvider =
    StreamProvider.family<List<CrmChatterItem>, String>((ref, leadId) {
  return ref.watch(crmServiceProvider).watchChatter(leadId);
});

// Shared Meetings & To Do Streams
final meetingsStreamProvider = StreamProvider<List<MeetingRecord>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null || !profile.isActive) return Stream.value(const []);
  return ref.watch(meetingServiceProvider).watchMeetings(profile);
});

final todosStreamProvider = StreamProvider<List<TodoRecord>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null || !profile.isActive) return Stream.value(const []);
  return ref.watch(todoServiceProvider).watchTodos(profile.uid);
});

// BDM Streams
final invoicesStreamProvider = StreamProvider<List<InvoiceRecord>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null ||
      !profile.isActive ||
      (profile.role != UserRole.bdm && profile.role != UserRole.admin)) {
    return Stream.value(const []);
  }
  return ref.watch(bdmServiceProvider).watchInvoices();
});

final invoiceUnitsStreamProvider = StreamProvider<List<String>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null ||
      !profile.isActive ||
      (profile.role != UserRole.bdm && profile.role != UserRole.admin)) {
    return Stream.value(BdmService.defaultInvoiceUnits);
  }
  return ref.watch(bdmServiceProvider).watchInvoiceUnits();
});

final quotationsStreamProvider = StreamProvider<List<QuotationRecord>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null ||
      !profile.isActive ||
      (profile.role != UserRole.bdm && profile.role != UserRole.admin)) {
    return Stream.value(const []);
  }
  return ref.watch(bdmServiceProvider).watchQuotations();
});

final projectsStreamProvider = StreamProvider<List<ProjectRecord>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null ||
      !profile.isActive ||
      (profile.role != UserRole.bdm &&
          profile.role != UserRole.admin &&
          profile.role != UserRole.projectManager &&
          profile.role != UserRole.developer)) {
    return Stream.value(const []);
  }
  return ref.watch(bdmServiceProvider).watchProjectsForUser(profile);
});

final projectModulesStreamProvider =
    StreamProvider<List<ProjectModuleRecord>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null ||
      !profile.isActive ||
      (profile.role != UserRole.bdm &&
          profile.role != UserRole.admin &&
          profile.role != UserRole.projectManager &&
          profile.role != UserRole.developer)) {
    return Stream.value(const []);
  }
  return ref.watch(bdmServiceProvider).watchModulesForUser(profile);
});

final developersProvider = StreamProvider<List<AppUser>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null ||
      !profile.isActive ||
      (profile.role != UserRole.projectManager &&
          profile.role != UserRole.admin)) {
    return Stream.value(const []);
  }
  return FirebaseFirestore.instance
      .collection('users')
      .where('role', isEqualTo: UserRole.developer.key)
      .snapshots()
      .map(
        (s) => s.docs
            .map(AppUser.fromFirestore)
            .where((u) => u.isActive)
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name)),
      );
});

final projectManagersProvider = StreamProvider<List<AppUser>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null || !profile.isActive || !profile.isAdmin) {
    return Stream.value(const []);
  }
  return FirebaseFirestore.instance
      .collection('users')
      .where('role', isEqualTo: UserRole.projectManager.key)
      .snapshots()
      .map(
        (s) => s.docs
            .map(AppUser.fromFirestore)
            .where((u) => u.isActive)
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name)),
      );
});

final requirementsStreamProvider =
    StreamProvider<List<RequirementRecord>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null ||
      !profile.isActive ||
      (profile.role != UserRole.bdm &&
          profile.role != UserRole.admin &&
          profile.role != UserRole.projectManager &&
          profile.role != UserRole.mediaManager)) {
    return Stream.value(const []);
  }
  return ref.watch(bdmServiceProvider).watchRequirements();
});

final mediaProjectsStreamProvider = StreamProvider<List<ProjectRecord>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null ||
      !profile.isActive ||
      (profile.role != UserRole.bdm &&
          profile.role != UserRole.admin &&
          profile.role != UserRole.mediaManager &&
          profile.role != UserRole.mediaTeamMember)) {
    return Stream.value(const []);
  }
  return ref.watch(mediaServiceProvider).watchProjectsForUser(profile);
});

final mediaModulesStreamProvider =
    StreamProvider<List<ProjectModuleRecord>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null ||
      !profile.isActive ||
      (profile.role != UserRole.bdm &&
          profile.role != UserRole.admin &&
          profile.role != UserRole.mediaManager &&
          profile.role != UserRole.mediaTeamMember)) {
    return Stream.value(const []);
  }
  return ref.watch(mediaServiceProvider).watchModulesForUser(profile);
});

final mediaTeamMembersProvider = StreamProvider<List<AppUser>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null ||
      !profile.isActive ||
      (profile.role != UserRole.mediaManager &&
          profile.role != UserRole.admin)) {
    return Stream.value(const []);
  }
  return FirebaseFirestore.instance
      .collection('users')
      .where('role', isEqualTo: UserRole.mediaTeamMember.key)
      .snapshots()
      .map(
        (s) => s.docs
            .map(AppUser.fromFirestore)
            .where((u) => u.isActive)
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name)),
      );
});

final mediaManagersProvider = StreamProvider<List<AppUser>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null || !profile.isActive || !profile.isAdmin) {
    return Stream.value(const []);
  }
  return FirebaseFirestore.instance
      .collection('users')
      .where('role', isEqualTo: UserRole.mediaManager.key)
      .snapshots()
      .map(
        (s) => s.docs
            .map(AppUser.fromFirestore)
            .where((u) => u.isActive)
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name)),
      );
});

final contactsStreamProvider = StreamProvider<List<ContactRecord>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null ||
      !profile.isActive ||
      (profile.role != UserRole.bdm && profile.role != UserRole.admin)) {
    return Stream.value(const []);
  }
  return ref.watch(bdmServiceProvider).watchContacts();
});
