import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tg_nexus/core/constants/roles.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/models/meeting_model.dart';
import 'package:tg_nexus/models/todo_model.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/screens/developer/developer_shell.dart';
import 'package:tg_nexus/screens/media_manager/media_manager_shell.dart';
import 'package:tg_nexus/screens/media_member/media_member_shell.dart';
import 'package:tg_nexus/screens/project_manager/pm_shell.dart';

void main() {
  const pmUser = AppUser(
    uid: 'pm-1',
    name: 'Project Manager',
    email: 'pm@tgnexus.com',
    role: UserRole.projectManager,
    status: UserStatus.active,
    passwordSetupStatus: 'completed',
  );

  const devUser = AppUser(
    uid: 'dev-1',
    name: 'Lead Developer',
    email: 'dev@tgnexus.com',
    role: UserRole.developer,
    status: UserStatus.active,
    passwordSetupStatus: 'completed',
    phone: '9876543210',
    designation: 'Flutter Engineer',
    bio: 'Dart, Flutter, Firebase',
  );

  group('Project Manager & Developer Shells', () {
    testWidgets('PmShell displays exact 6 sidebar items', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            projectsStreamProvider.overrideWith((ref) => Stream.value(const [])),
            requirementsStreamProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            projectModulesStreamProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: PmShell(
              currentUser: pmUser,
              onSignOut: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dashboard'), findsWidgets);
      expect(find.text('Project List'), findsOneWidget);
      expect(find.text('Requirement'), findsOneWidget);
      expect(find.text('Our Team'), findsOneWidget);
      expect(find.text('Meeting'), findsOneWidget);
      expect(find.text('To Do List'), findsOneWidget);
    });

    testWidgets('DeveloperShell displays exact 5 sidebar items', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            projectsStreamProvider.overrideWith((ref) => Stream.value(const [])),
            projectModulesStreamProvider.overrideWith(
              (ref) => Stream.value(const []),
            ),
            meetingsStreamProvider.overrideWith((ref) => Stream.value(const [])),
            todosStreamProvider.overrideWith((ref) => Stream.value(const [])),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: DeveloperShell(
              currentUser: devUser,
              onSignOut: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dashboard'), findsWidgets);
      expect(find.text('My Projects'), findsOneWidget);
      expect(find.text('My Profile'), findsOneWidget);
      expect(find.text('Meeting'), findsOneWidget);
      expect(find.text('To Do List'), findsOneWidget);
    });

    testWidgets('MediaManagerShell displays exact 6 sidebar items',
        (tester) async {
      const mmUser = AppUser(
        uid: 'mm-1',
        name: 'Media Manager',
        email: 'mm@tgnexus.com',
        role: UserRole.mediaManager,
        status: UserStatus.active,
        passwordSetupStatus: 'completed',
      );
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mediaProjectsStreamProvider
                .overrideWith((ref) => Stream.value(const [])),
            requirementsStreamProvider
                .overrideWith((ref) => Stream.value(const [])),
            mediaModulesStreamProvider
                .overrideWith((ref) => Stream.value(const [])),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: MediaManagerShell(
              currentUser: mmUser,
              onSignOut: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dashboard'), findsWidgets);
      expect(find.text('Project List'), findsOneWidget);
      expect(find.text('Requirement'), findsOneWidget);
      expect(find.text('Our Team'), findsOneWidget);
      expect(find.text('Meeting'), findsOneWidget);
      expect(find.text('To Do List'), findsOneWidget);
    });

    testWidgets('MediaMemberShell displays exact 5 sidebar items',
        (tester) async {
      const memberUser = AppUser(
        uid: 'member-1',
        name: 'Media Member',
        email: 'member@tgnexus.com',
        role: UserRole.mediaTeamMember,
        status: UserStatus.active,
        passwordSetupStatus: 'completed',
      );
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mediaProjectsStreamProvider
                .overrideWith((ref) => Stream.value(const [])),
            mediaModulesStreamProvider
                .overrideWith((ref) => Stream.value(const [])),
            meetingsStreamProvider.overrideWith((ref) => Stream.value(const [])),
            todosStreamProvider.overrideWith((ref) => Stream.value(const [])),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: MediaMemberShell(
              currentUser: memberUser,
              onSignOut: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dashboard'), findsWidgets);
      expect(find.text('My Projects'), findsOneWidget);
      expect(find.text('My Profile'), findsOneWidget);
      expect(find.text('Meeting'), findsOneWidget);
      expect(find.text('To Do List'), findsOneWidget);
    });
  });

  group('Project Manager & Developer Models', () {
    test('ProjectModuleStatus maps all workflow keys accurately', () {
      expect(
        ProjectModuleStatus.fromKey('assigned'),
        ProjectModuleStatus.assigned,
      );
      expect(
        ProjectModuleStatus.fromKey('in_progress'),
        ProjectModuleStatus.inProgress,
      );
      expect(
        ProjectModuleStatus.fromKey('submitted'),
        ProjectModuleStatus.submitted,
      );
      expect(
        ProjectModuleStatus.fromKey('correction_needed'),
        ProjectModuleStatus.correctionNeeded,
      );
      expect(
        ProjectModuleStatus.fromKey('approved'),
        ProjectModuleStatus.approved,
      );
    });

    test('ModuleHistoryEntry roundtrips via toMap/fromMap', () {
      final now = DateTime(2026, 12, 26, 15, 30);
      final entry = ModuleHistoryEntry(
        action: 'Requested corrections',
        actorId: 'pm-1',
        actorName: 'Project Manager',
        actorRole: 'Project Manager',
        note: 'Fix validation on login form',
        timestamp: now,
      );

      final parsed = ModuleHistoryEntry.fromMap(entry.toMap());
      expect(parsed.action, 'Requested corrections');
      expect(parsed.actorId, 'pm-1');
      expect(parsed.actorName, 'Project Manager');
      expect(parsed.note, 'Fix validation on login form');
      expect(parsed.timestamp, now);
    });

    test('RequirementRecord distinguishes draft SRS vs submitted SRS', () {
      const draftReq = RequirementRecord(
        id: 'req-1',
        title: 'CRM Portal',
        clientName: 'Auronex',
        clientEmail: 'a@b.com',
        clientPhone: '9000000000',
        companyName: 'Auronex',
        description: 'Build CRM',
        scope: 'Web + Mobile',
        status: RequirementStatus.inReview,
        createdBy: 'bdm-1',
        createdByName: 'BDM User',
        srsDraftSummary: 'Draft summary',
        srsDraftContent: 'Draft details',
      );
      expect(draftReq.hasDraftSrs, isTrue);
      expect(draftReq.hasSrs, isFalse);

      const submittedReq = RequirementRecord(
        id: 'req-2',
        title: 'ERP Portal',
        clientName: 'Seran',
        clientEmail: 's@b.com',
        clientPhone: '9000000001',
        companyName: 'Seran',
        description: 'Build ERP',
        scope: 'Desktop',
        status: RequirementStatus.srsSubmitted,
        createdBy: 'bdm-1',
        createdByName: 'BDM User',
        srsSummary: 'Final SRS',
        srsContent: 'Full spec',
      );
      expect(submittedReq.hasSrs, isTrue);
    });

    test('MeetingRecord and TodoRecord support project/module references', () {
      final m = MeetingRecord(
        id: 'm-1',
        title: 'Sprint Sync',
        description: 'Review API module',
        dateTime: DateTime(2026, 12, 27, 10, 0),
        durationMinutes: 30,
        location: 'Google Meet',
        participants: 'PM, Dev',
        status: MeetingStatus.scheduled,
        ownerId: 'pm-1',
        ownerName: 'PM',
        projectId: 'proj-1',
        projectName: 'TG Portal',
      );
      expect(m.projectId, 'proj-1');
      expect(m.projectName, 'TG Portal');

      final t = TodoRecord(
        id: 't-1',
        title: 'Implement Auth API',
        description: 'JWT + Firestore',
        priority: TodoPriority.high,
        dueDate: DateTime(2026, 12, 28),
        status: TodoStatus.pending,
        ownerId: 'dev-1',
        ownerName: 'Dev',
        projectId: 'proj-1',
        projectName: 'TG Portal',
        moduleId: 'mod-1',
        moduleName: 'Auth Module',
      );
      expect(t.projectId, 'proj-1');
      expect(t.moduleId, 'mod-1');
      expect(t.moduleName, 'Auth Module');
    });
  });
}
