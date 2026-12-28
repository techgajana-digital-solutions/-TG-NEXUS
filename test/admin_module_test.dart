import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tg_nexus/core/constants/expense_categories.dart';
import 'package:tg_nexus/core/constants/roles.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/models/crm_models.dart';
import 'package:tg_nexus/models/expense_record.dart';
import 'package:tg_nexus/models/todo_model.dart';
import 'package:tg_nexus/screens/auth/role_dashboard_screen.dart';
import 'package:tg_nexus/screens/auth/unauthorized_screen.dart';
import 'package:tg_nexus/screens/bdm/bdm_shell.dart';
import 'package:tg_nexus/screens/sales_person/sales_person_shell.dart';
import 'package:tg_nexus/services/expense_service.dart';
import 'package:tg_nexus/widgets/admin_shell.dart';

void main() {
  group('RBAC & Roles (7 roles)', () {
    test('defines all 7 required roles', () {
      expect(UserRole.values.length, 7);
      expect(
        UserRole.values.map((r) => r.label).toList(),
        [
          'Admin',
          'Sales Person',
          'BDM',
          'Project Manager',
          'Developer',
          'Media Manager',
          'Media Team Member',
        ],
      );
    });

    test('only Admin role has admin privileges', () {
      for (final role in UserRole.values) {
        expect(role.isAdmin, role == UserRole.admin);
      }
    });
  });

  group('Expense calculations', () {
    test('defines initial categories Software, Food, Tea', () {
      expect(
        ExpenseCategory.values.map((c) => c.label).toList(),
        ['Software', 'Food', 'Tea'],
      );
    });

    test('computes category-wise and overall totals accurately', () {
      final records = [
        ExpenseRecord(
          id: '1',
          title: 'JetBrains License',
          category: ExpenseCategory.software,
          amount: 1500.50,
          date: DateTime(2026, 12, 1),
          createdBy: 'admin-1',
        ),
        ExpenseRecord(
          id: '2',
          title: 'Team Lunch',
          category: ExpenseCategory.food,
          amount: 850.00,
          date: DateTime(2026, 12, 2),
          createdBy: 'admin-1',
        ),
        ExpenseRecord(
          id: '3',
          title: 'Evening Tea',
          category: ExpenseCategory.tea,
          amount: 120.25,
          date: DateTime(2026, 12, 2),
          createdBy: 'admin-1',
        ),
        ExpenseRecord(
          id: '4',
          title: 'Figma Seat',
          category: ExpenseCategory.software,
          amount: 499.50,
          date: DateTime(2026, 12, 3),
          createdBy: 'admin-1',
        ),
      ];

      final byCategory = ExpenseService.calculateCategoryTotals(records);
      final overall = ExpenseService.calculateOverallTotal(records);

      expect(byCategory[ExpenseCategory.software], closeTo(2000.00, 0.001));
      expect(byCategory[ExpenseCategory.food], closeTo(850.00, 0.001));
      expect(byCategory[ExpenseCategory.tea], closeTo(120.25, 0.001));
      expect(overall, closeTo(2970.25, 0.001));
    });
  });

  group('Admin UI & Navigation', () {
    testWidgets('AdminShell displays 11 sidebar items', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      const adminUser = AppUser(
        uid: 'admin-uid',
        name: 'System Admin',
        email: 'admin@tgnexus.com',
        role: UserRole.admin,
        status: UserStatus.active,
        passwordSetupStatus: 'completed',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: AdminShell(
            currentSection: AdminSection.dashboard,
            onSelectSection: (_) {},
            currentUser: adminUser,
            onSignOut: () {},
            child: const SizedBox.shrink(),
          ),
        ),
      );

      expect(AdminSection.values.length, 12);
      expect(find.text('Dashboard'), findsNWidgets(2));
      expect(find.text('Users'), findsOneWidget);
      expect(find.text('My Expense'), findsOneWidget);
      expect(find.text('Sales Persons CRM'), findsOneWidget);
      expect(find.text('BDM CRM'), findsOneWidget);
      expect(find.text('Quotations'), findsOneWidget);
      expect(find.text('Invoices'), findsOneWidget);
      expect(find.text('PM Project List'), findsOneWidget);
      expect(find.text('Media Project List'), findsOneWidget);
      expect(find.text('Developer List'), findsOneWidget);
      expect(find.text('To Do List'), findsOneWidget);
      expect(find.text('Meeting'), findsOneWidget);
    });

    testWidgets('UnauthorizedScreen blocks non-admin and offers Sign Out',
        (tester) async {
      var signedOut = false;
      const salesUser = AppUser(
        uid: 'sales-1',
        name: 'Sales User',
        email: 'sales@tgnexus.com',
        role: UserRole.salesPerson,
        status: UserStatus.active,
        passwordSetupStatus: 'completed',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: UnauthorizedScreen(
            user: salesUser,
            reason: 'Access restricted to Admin role only.',
            onSignOut: () => signedOut = true,
          ),
        ),
      );

      expect(find.text('Access Restricted'), findsOneWidget);
      await tester.tap(find.text('Sign Out'));
      expect(signedOut, isTrue);
    });

    testWidgets('RoleDashboardScreen shows role name for non-admin users',
        (tester) async {
      var signedOut = false;
      const bdmUser = AppUser(
        uid: 'bdm-1',
        name: 'Vishnu',
        email: 'seranseran553@gmail.com',
        role: UserRole.bdm,
        status: UserStatus.active,
        passwordSetupStatus: 'completed',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: RoleDashboardScreen(
            user: bdmUser,
            onSignOut: () => signedOut = true,
          ),
        ),
      );

      expect(find.text('TG NEXUS — BDM Dashboard'), findsOneWidget);
      expect(find.text('Role: BDM'), findsOneWidget);
      await tester.tap(find.text('Sign Out'));
      expect(signedOut, isTrue);
    });
  });

  group('Sales Person & BDM Modules', () {
    test('BillingTotals calculates subtotal, discount, and total', () {
      const items = [
        BillingLineItem(description: 'Web App', quantity: 2, rate: 15000),
        BillingLineItem(description: 'Hosting', quantity: 1, rate: 5000),
      ];
      final totals = BillingTotals.compute(items, 2500);
      expect(totals.subtotal, 35000);
      expect(totals.discount, 2500);
      expect(totals.total, 32500);
    });

    test('TodoRecord.isOverdue detects overdue pending tasks', () {
      final yesterday = DateTime.now().subtract(const Duration(days: 2));
      final overdueTask = TodoRecord(
        id: 't1',
        title: 'Call client',
        description: '',
        priority: TodoPriority.high,
        dueDate: yesterday,
        status: TodoStatus.pending,
        ownerId: 'u1',
        ownerName: 'User',
      );
      expect(overdueTask.isOverdue, isTrue);
    });

    testWidgets('SalesPersonShell displays exact 4 sidebar items',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      const sp = AppUser(
        uid: 'sp-1',
        name: 'Barath',
        email: 'barath@tgnexus.com',
        role: UserRole.salesPerson,
        status: UserStatus.active,
        passwordSetupStatus: 'completed',
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light,
            home: SalesPersonShell(currentUser: sp, onSignOut: () {}),
          ),
        ),
      );

      expect(find.text('Dashboard'), findsNWidgets(2));
      expect(find.text('CRM'), findsOneWidget);
      expect(find.text('Meeting'), findsOneWidget);
      expect(find.text('To Do List'), findsOneWidget);
    });

    testWidgets('BdmShell displays exact 11 sidebar items', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      const bdm = AppUser(
        uid: 'bdm-1',
        name: 'Vishnu',
        email: 'vishnu@tgnexus.com',
        role: UserRole.bdm,
        status: UserStatus.active,
        passwordSetupStatus: 'completed',
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light,
            home: BdmShell(currentUser: bdm, onSignOut: () {}),
          ),
        ),
      );

      expect(find.text('Dashboard'), findsNWidgets(2));
      expect(find.text('CRM'), findsOneWidget);
      expect(find.text('Invoice'), findsOneWidget);
      expect(find.text('Quotation'), findsOneWidget);
      expect(find.text('PM Project List'), findsOneWidget);
      expect(find.text('Media Project List'), findsOneWidget);
      expect(find.text('PM Requirement'), findsOneWidget);
      expect(find.text('Media Requirement'), findsOneWidget);
      expect(find.text('Meeting'), findsOneWidget);
      expect(find.text('To Do List'), findsOneWidget);
      expect(find.text('Contact'), findsOneWidget);
    });

    test('CrmLead stores advanceAmount and balanceAmount separately', () {
      const lead = CrmLead(
        id: 'l1',
        name: 'Enterprise Deal',
        contactName: 'Ravi',
        company: 'Acme',
        email: 'ravi@acme.com',
        phone: '9876543210',
        stageId: 's6',
        stageName: 'Completed',
        leadStatus: CrmLeadStatus.converted,
        rating: CrmLeadRating.hot,
        priority: 3,
        expectedRevenue: 50000,
        probability: 100,
        leadSource: 'Website',
        assignedTo: 'sp1',
        assignedToName: 'Barath',
        createdBy: 'sp1',
        createdByName: 'Barath',
        description: '',
        notes: '',
        isLost: false,
        isAdvanced: true,
        advanceAmount: 20000,
        isCompleted: true,
        balanceAmount: 30000,
      );

      expect(lead.isAdvanced, isTrue);
      expect(lead.advanceAmount, 20000);
      expect(lead.isCompleted, isTrue);
      expect(lead.balanceAmount, 30000);
    });
  });
}
