import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/constants/roles.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/firebase_options.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/screens/admin/dashboard_screen.dart';
import 'package:tg_nexus/screens/admin/developer_list_screen.dart';
import 'package:tg_nexus/screens/admin/my_expense_screen.dart';
import 'package:tg_nexus/screens/admin/users_screen.dart';
import 'package:tg_nexus/screens/bdm/invoices_screen.dart';
import 'package:tg_nexus/screens/bdm/projects_screen.dart';
import 'package:tg_nexus/screens/bdm/quotations_screen.dart';
import 'package:tg_nexus/screens/shared/crm_screen.dart';
import 'package:tg_nexus/screens/shared/meetings_screen.dart';
import 'package:tg_nexus/screens/shared/todos_screen.dart';
import 'package:tg_nexus/screens/auth/login_screen.dart';
import 'package:tg_nexus/screens/auth/role_dashboard_screen.dart';
import 'package:tg_nexus/screens/bdm/bdm_shell.dart';
import 'package:tg_nexus/screens/developer/developer_shell.dart';
import 'package:tg_nexus/screens/media_manager/media_manager_shell.dart';
import 'package:tg_nexus/screens/media_member/media_member_shell.dart';
import 'package:tg_nexus/screens/project_manager/pm_shell.dart';
import 'package:tg_nexus/screens/sales_person/sales_person_shell.dart';
import 'package:tg_nexus/widgets/admin_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final isConfigured = DefaultFirebaseOptions.isConfigured;
  if (isConfigured) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }

  runApp(
    ProviderScope(
      child: TgNexusApp(firebaseConfigured: isConfigured),
    ),
  );
}

class TgNexusApp extends StatelessWidget {
  const TgNexusApp({super.key, required this.firebaseConfigured});

  final bool firebaseConfigured;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TG NEXUS — Admin',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: firebaseConfigured
          ? const _AuthGate()
          : const _FirebaseSetupRequiredScreen(),
    );
  }
}

class _AuthGate extends ConsumerStatefulWidget {
  const _AuthGate();

  @override
  ConsumerState<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends ConsumerState<_AuthGate> {
  AdminSection _currentSection = AdminSection.dashboard;
  String? _selectedDeveloperId;

  Future<void> _handleSignOut() async {
    if (mounted) {
      setState(() {
        _currentSection = AdminSection.dashboard;
        _selectedDeveloperId = null;
      });
    }
    await ref.read(authServiceProvider).signOut();
  }

  @override
  void reassemble() {
    super.reassemble();
    ref.invalidate(currentUserProfileProvider);
    ref.invalidate(usersStreamProvider);
    ref.invalidate(expensesStreamProvider);
    ref.invalidate(crmStagesStreamProvider);
    ref.invalidate(crmLeadsStreamProvider);
    ref.invalidate(meetingsStreamProvider);
    ref.invalidate(todosStreamProvider);
    ref.invalidate(invoicesStreamProvider);
    ref.invalidate(quotationsStreamProvider);
    ref.invalidate(projectsStreamProvider);
    ref.invalidate(requirementsStreamProvider);
    ref.invalidate(contactsStreamProvider);
  }

  @override
  Widget build(BuildContext context) {
    final authAsync = ref.watch(authStateProvider);

    return authAsync.when(
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        body: Center(child: Text('Authentication error: $err')),
      ),
      data: (firebaseUser) {
        if (firebaseUser == null) {
          return const LoginScreen();
        }

        final profileAsync = ref.watch(currentUserProfileProvider);
        return profileAsync.when(
          loading: () => const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          ),
          error: (err, _) {
            Future.microtask(() {
              ref
                  .read(authErrorProvider.notifier)
                  .setError('Unable to verify your account: $err');
              ref.read(authServiceProvider).signOut();
            });
            return const LoginScreen();
          },
          data: (profile) {
            if (profile == null) {
              Future.microtask(() => ref.read(authServiceProvider).signOut());
              return const LoginScreen();
            }
            if (!profile.isActive) {
              Future.microtask(() {
                ref.read(authErrorProvider.notifier).setError(
                      'Your account is deactivated. Please contact an Admin.',
                    );
                ref.read(authServiceProvider).signOut();
              });
              return const LoginScreen();
            }
            if (profile.role == UserRole.salesPerson) {
              return SalesPersonShell(
                currentUser: profile,
                onSignOut: _handleSignOut,
              );
            }

            if (profile.role == UserRole.bdm) {
              return BdmShell(
                currentUser: profile,
                onSignOut: _handleSignOut,
              );
            }

            if (profile.role == UserRole.projectManager) {
              return PmShell(
                currentUser: profile,
                onSignOut: _handleSignOut,
              );
            }

            if (profile.role == UserRole.developer) {
              return DeveloperShell(
                currentUser: profile,
                onSignOut: _handleSignOut,
              );
            }

            if (profile.role == UserRole.mediaManager) {
              return MediaManagerShell(
                currentUser: profile,
                onSignOut: _handleSignOut,
              );
            }

            if (profile.role == UserRole.mediaTeamMember) {
              return MediaMemberShell(
                currentUser: profile,
                onSignOut: _handleSignOut,
              );
            }

            if (!profile.isAdmin) {
              return RoleDashboardScreen(
                user: profile,
                onSignOut: _handleSignOut,
              );
            }

            return AdminShell(
              currentSection: _currentSection,
              onSelectSection: (section) =>
                  setState(() => _currentSection = section),
              currentUser: profile,
              onSignOut: _handleSignOut,
              child: switch (_currentSection) {
                AdminSection.dashboard => const DashboardScreen(),
                AdminSection.users => UsersScreen(currentAdmin: profile),
                AdminSection.myExpense => MyExpenseScreen(currentAdmin: profile),
                AdminSection.salesPersonsCrm => CrmScreen(
                    key: const ValueKey('admin_sales_persons_crm'),
                    currentUser: profile,
                    accessMode: CrmAccessMode.adminSalesPersonsReadOnly,
                  ),
                AdminSection.bdmCrm => CrmScreen(
                    key: const ValueKey('admin_bdm_crm'),
                    currentUser: profile,
                    accessMode: CrmAccessMode.adminBdmReadOnly,
                  ),
                AdminSection.quotations =>
                  QuotationsScreen(currentUser: profile),
                AdminSection.invoices =>
                  InvoicesScreen(currentUser: profile),
                AdminSection.projects => ProjectsScreen(
                    currentUser: profile,
                    onExploreDeveloper: (devId) => setState(() {
                      _selectedDeveloperId = devId;
                      _currentSection = AdminSection.developers;
                    }),
                  ),
                AdminSection.mediaProjects => ProjectsScreen(
                    currentUser: profile,
                    isMedia: true,
                  ),
                AdminSection.developers => AdminDeveloperListScreen(
                    initialDeveloperId: _selectedDeveloperId,
                  ),
                AdminSection.toDoList =>
                  TodosScreen(currentUser: profile),
                AdminSection.meetings =>
                  MeetingsScreen(currentUser: profile),
              },
            );
          },
        );
      },
    );
  }
}

class _FirebaseSetupRequiredScreen extends StatelessWidget {
  const _FirebaseSetupRequiredScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.settings_suggest_rounded,
                        color: AppTheme.primary,
                        size: 28,
                      ),
                      SizedBox(width: 12),
                      Text(
                        'TG NEXUS Firebase Setup Required',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Connect your dedicated TG NEXUS Firebase project before signing in:',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.background,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: const SelectableText(
                      '1. firebase projects:create tg-nexus-prod\n'
                      '2. flutterfire configure --project=tg-nexus-prod --platforms=windows\n'
                      '3. firebase deploy --only firestore:rules,firestore:indexes,storage --project=tg-nexus-prod',
                      style: TextStyle(fontFamily: 'monospace', fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
