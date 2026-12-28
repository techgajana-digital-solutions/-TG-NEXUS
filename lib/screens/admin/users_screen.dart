import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/constants/roles.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/services/user_service.dart';
import 'package:tg_nexus/widgets/confirm_dialog.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/full_width_table.dart';
import 'package:tg_nexus/widgets/status_badge.dart';
import 'package:tg_nexus/widgets/table_pagination_bar.dart';

class UsersScreen extends ConsumerStatefulWidget {
  const UsersScreen({super.key, required this.currentAdmin});

  final AppUser currentAdmin;

  @override
  ConsumerState<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends ConsumerState<UsersScreen> {
  static const int _rowsPerPage = 10;

  final _searchController = TextEditingController();
  String _searchQuery = '';
  UserRole? _roleFilter;
  UserStatus? _statusFilter;
  int _currentPage = 0;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppTheme.danger : AppTheme.success,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _openCreateUserDialog() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _CreateUserDialog(
        currentAdminUid: widget.currentAdmin.uid,
        onCreated: (createdUser) {
          _showSnackBar(
            'User "${createdUser.name}" created. Password setup email sent to ${createdUser.email}.',
          );
        },
        onError: (msg) => _showSnackBar(msg, isError: true),
      ),
    );
  }

  Future<void> _openEditUserDialog(AppUser user) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _EditUserDialog(
        user: user,
        currentAdminUid: widget.currentAdmin.uid,
        onUpdated: () => _showSnackBar('User "${user.name}" updated.'),
        onError: (msg) => _showSnackBar(msg, isError: true),
      ),
    );
  }

  Future<void> _openUserDetailsDialog(AppUser user) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            CircleAvatar(
              backgroundColor: user.role.color.withValues(alpha: 0.12),
              child: Text(
                user.name.isNotEmpty ? user.name[0].toUpperCase() : 'U',
                style: TextStyle(
                  color: user.role.color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                user.name,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _DetailRow(label: 'Email', value: user.email),
              _DetailRow(label: 'Role', value: user.role.label),
              _DetailRow(label: 'Status', value: user.status.label),
              _DetailRow(
                label: 'Password Setup',
                value: user.passwordSetupStatus == 'completed'
                    ? 'Completed'
                    : 'Pending Setup Email',
              ),
              _DetailRow(label: 'User UID', value: user.uid),
              if (user.createdAt != null)
                _DetailRow(
                  label: 'Created At',
                  value: AppFormatters.dateTime(user.createdAt!),
                ),
              if (user.updatedAt != null)
                _DetailRow(
                  label: 'Last Updated',
                  value: AppFormatters.dateTime(user.updatedAt!),
                ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteUser(AppUser user) async {
    if (user.uid == widget.currentAdmin.uid) return;
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete User',
      message:
          'Permanently delete ${user.name} (${user.email})? They will immediately lose access to TG NEXUS.',
      confirmLabel: 'Delete User',
      isDestructive: true,
    );
    if (!confirmed) return;

    try {
      await ref.read(userServiceProvider).deleteUser(
            targetUser: user,
            currentAdminUid: widget.currentAdmin.uid,
          );
      _showSnackBar('User "${user.name}" deleted from Firestore.');
    } on UserServiceException catch (e) {
      _showSnackBar(e.message, isError: true);
    } catch (e) {
      _showSnackBar('Failed to delete user: $e', isError: true);
    }
  }

  Future<void> _toggleStatus(AppUser user) async {
    final targetStatus =
        user.isActive ? UserStatus.inactive : UserStatus.active;
    final actionVerb = user.isActive ? 'Deactivate' : 'Activate';

    final confirmed = await showConfirmDialog(
      context: context,
      title: '$actionVerb User',
      message:
          'Are you sure you want to ${actionVerb.toLowerCase()} ${user.name} (${user.email})?',
      confirmLabel: actionVerb,
      isDestructive: user.isActive,
    );
    if (!confirmed) return;

    try {
      await ref.read(userServiceProvider).toggleUserStatus(
            uid: user.uid,
            newStatus: targetStatus,
            updatedByUid: widget.currentAdmin.uid,
          );
      _showSnackBar('${user.name} is now ${targetStatus.label}.');
    } on UserServiceException catch (e) {
      _showSnackBar(e.message, isError: true);
    } catch (e) {
      _showSnackBar('Failed to update status: $e', isError: true);
    }
  }

  Future<void> _resendSetupEmail(AppUser user) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Resend Password Setup Email',
      message:
          'Send a password setup email to ${user.name} (${user.email})? '
          'Their password setup status will change to Pending until they complete setup and sign in.',
      confirmLabel: 'Send Email',
    );
    if (!confirmed) return;

    try {
      await ref.read(userServiceProvider).resendPasswordSetupEmail(
            uid: user.uid,
            email: user.email,
            updatedByUid: widget.currentAdmin.uid,
          );
      _showSnackBar(
        'Password setup email sent to ${user.email}. Status set to Pending.',
      );
    } on UserServiceException catch (e) {
      _showSnackBar(e.message, isError: true);
    } catch (e) {
      _showSnackBar('Failed to send email: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final usersAsync = ref.watch(usersStreamProvider);

    return Padding(
      padding: const EdgeInsets.all(AppTheme.pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildToolbar(usersAsync.value?.length ?? 0),
          const SizedBox(height: 16),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                border: Border.all(color: AppTheme.border),
                boxShadow: AppTheme.cardShadow,
              ),
              child: usersAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Failed to load users',
                  message: '$err',
                ),
                data: (users) {
                  final filtered = users.where((u) {
                    final q = _searchQuery.trim().toLowerCase();
                    final matchesSearch = q.isEmpty ||
                        u.name.toLowerCase().contains(q) ||
                        u.email.toLowerCase().contains(q);
                    final matchesRole =
                        _roleFilter == null || u.role == _roleFilter;
                    final matchesStatus =
                        _statusFilter == null || u.status == _statusFilter;
                    return matchesSearch && matchesRole && matchesStatus;
                  }).toList();

                  if (users.isEmpty) {
                    return EmptyState(
                      icon: Icons.group_add_rounded,
                      title: 'No users yet',
                      message:
                          'Create your first TG NEXUS user across any of the 7 roles.',
                      action: ElevatedButton.icon(
                        onPressed: _openCreateUserDialog,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Create User'),
                      ),
                    );
                  }

                  if (filtered.isEmpty) {
                    return const EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'No matching users',
                      message:
                          'Try clearing your search query or adjusting role/status filters.',
                    );
                  }

                  final totalPages =
                      (filtered.length / _rowsPerPage).ceil().clamp(1, 9999);
                  final safePage = _currentPage.clamp(0, totalPages - 1);
                  final pageItems = filtered
                      .skip(safePage * _rowsPerPage)
                      .take(_rowsPerPage)
                      .toList();

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: FullWidthTableContainer(
                          minWidth: 940,
                          child: DataTable(
                                headingRowColor: WidgetStateProperty.all(
                                  AppTheme.surfaceSubtle,
                                ),
                                columns: const [
                                  DataColumn(label: Text('USER')),
                                  DataColumn(label: Text('EMAIL')),
                                  DataColumn(label: Text('ROLE')),
                                  DataColumn(label: Text('STATUS')),
                                  DataColumn(label: Text('PASSWORD SETUP')),
                                  DataColumn(label: Text('CREATED')),
                                  DataColumn(label: Text('ACTIONS')),
                                ],
                                rows: [
                                  for (final user in pageItems)
                                    DataRow(
                                      cells: [
                                        DataCell(
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              CircleAvatar(
                                                radius: 15,
                                                backgroundColor: user.role.color
                                                    .withValues(alpha: 0.14),
                                                child: Text(
                                                  user.name.isNotEmpty
                                                      ? user.name[0]
                                                          .toUpperCase()
                                                      : 'U',
                                                  style: TextStyle(
                                                    color: user.role.color,
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Text(
                                                user.name,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        DataCell(Text(user.email)),
                                        DataCell(
                                          StatusBadge(
                                            label: user.role.label,
                                            color: user.role.color,
                                          ),
                                        ),
                                        DataCell(
                                          StatusBadge(
                                            label: user.status.label,
                                            color: user.isActive
                                                ? AppTheme.success
                                                : AppTheme.danger,
                                          ),
                                        ),
                                        DataCell(
                                          StatusBadge(
                                            label: user.passwordSetupStatus ==
                                                    'completed'
                                                ? 'Completed'
                                                : 'Pending',
                                            color: user.passwordSetupStatus ==
                                                    'completed'
                                                ? AppTheme.success
                                                : AppTheme.warning,
                                          ),
                                        ),
                                        DataCell(
                                          Text(
                                            user.createdAt != null
                                                ? AppFormatters.date(
                                                    user.createdAt!,
                                                  )
                                                : '—',
                                          ),
                                        ),
                                        DataCell(
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              IconButton(
                                                tooltip: 'View Details',
                                                onPressed: () =>
                                                    _openUserDetailsDialog(
                                                  user,
                                                ),
                                                icon: const Icon(
                                                  Icons.visibility_outlined,
                                                  size: 19,
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Edit User',
                                                onPressed: () =>
                                                    _openEditUserDialog(user),
                                                icon: const Icon(
                                                  Icons.edit_outlined,
                                                  size: 19,
                                                ),
                                              ),
                                              IconButton(
                                                tooltip:
                                                    'Resend Password Setup Email',
                                                onPressed: () =>
                                                    _resendSetupEmail(user),
                                                icon: const Icon(
                                                  Icons.mark_email_read_outlined,
                                                  size: 19,
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: user.isActive
                                                    ? 'Deactivate User'
                                                    : 'Activate User',
                                                onPressed: user.uid ==
                                                        widget.currentAdmin.uid
                                                    ? null
                                                    : () => _toggleStatus(user),
                                                icon: Icon(
                                                  user.isActive
                                                      ? Icons.block_rounded
                                                      : Icons
                                                          .check_circle_outline,
                                                  size: 19,
                                                  color: user.uid ==
                                                          widget
                                                              .currentAdmin.uid
                                                      ? AppTheme.textMuted
                                                      : (user.isActive
                                                          ? AppTheme.danger
                                                          : AppTheme.success),
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Delete User',
                                                onPressed: user.uid ==
                                                        widget.currentAdmin.uid
                                                    ? null
                                                    : () => _deleteUser(user),
                                                icon: Icon(
                                                  Icons.delete_outline_rounded,
                                                  size: 19,
                                                  color: user.uid ==
                                                          widget
                                                              .currentAdmin.uid
                                                      ? AppTheme.textMuted
                                                      : AppTheme.danger,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                          ),
                      ),
                      TablePaginationBar(
                        totalItems: filtered.length,
                        currentPage: safePage,
                        rowsPerPage: _rowsPerPage,
                        onPageChanged: (p) => setState(() => _currentPage = p),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolbar(int totalUsers) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 280,
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() {
                _searchQuery = v;
                _currentPage = 0;
              }),
              decoration: InputDecoration(
                hintText: 'Search by name or email...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _searchQuery = '';
                            _currentPage = 0;
                          });
                        },
                        icon: const Icon(Icons.clear_rounded, size: 18),
                      )
                    : null,
              ),
            ),
          ),
          SizedBox(
            width: 220,
            child: DropdownButtonFormField<UserRole?>(
              isExpanded: true,
              initialValue: _roleFilter,
              decoration: const InputDecoration(labelText: 'Filter by Role'),
              items: [
                const DropdownMenuItem<UserRole?>(
                  value: null,
                  child: Text('All Roles', overflow: TextOverflow.ellipsis),
                ),
                for (final role in UserRole.values)
                  DropdownMenuItem<UserRole?>(
                    value: role,
                    child: Text(role.label, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (val) => setState(() {
                _roleFilter = val;
                _currentPage = 0;
              }),
            ),
          ),
          SizedBox(
            width: 185,
            child: DropdownButtonFormField<UserStatus?>(
              isExpanded: true,
              initialValue: _statusFilter,
              decoration: const InputDecoration(labelText: 'Filter by Status'),
              items: [
                const DropdownMenuItem<UserStatus?>(
                  value: null,
                  child: Text('All Statuses', overflow: TextOverflow.ellipsis),
                ),
                for (final status in UserStatus.values)
                  DropdownMenuItem<UserStatus?>(
                    value: status,
                    child: Text(status.label, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (val) => setState(() {
                _statusFilter = val;
                _currentPage = 0;
              }),
            ),
          ),
          StatusBadge(
            label: '$totalUsers Users',
            color: AppTheme.primary,
          ),
          ElevatedButton.icon(
            onPressed: _openCreateUserDialog,
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
            label: const Text('Create User'),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CreateUserDialog extends ConsumerStatefulWidget {
  const _CreateUserDialog({
    required this.currentAdminUid,
    required this.onCreated,
    required this.onError,
  });

  final String currentAdminUid;
  final ValueChanged<AppUser> onCreated;
  final ValueChanged<String> onError;

  @override
  ConsumerState<_CreateUserDialog> createState() => _CreateUserDialogState();
}

class _CreateUserDialogState extends ConsumerState<_CreateUserDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  UserRole _selectedRole = UserRole.salesPerson;
  String? _selectedManagerId;
  bool _submitting = false;
  String? _inlineError;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _inlineError = null;
    });

    final pms =
        ref.read(projectManagersProvider).value ?? const <AppUser>[];
    final mms =
        ref.read(mediaManagersProvider).value ?? const <AppUser>[];
    final AppUser? selectedManager;
    if (_selectedRole == UserRole.developer && _selectedManagerId != null) {
      selectedManager = pms
          .where((m) => m.uid == _selectedManagerId)
          .cast<AppUser?>()
          .firstOrNull;
    } else if (_selectedRole == UserRole.mediaTeamMember &&
        _selectedManagerId != null) {
      selectedManager = mms
          .where((m) => m.uid == _selectedManagerId)
          .cast<AppUser?>()
          .firstOrNull;
    } else {
      selectedManager = null;
    }

    try {
      final user = await ref.read(userServiceProvider).createUser(
            name: _nameController.text,
            email: _emailController.text,
            phone: _phoneController.text,
            managerId: selectedManager?.uid ?? '',
            managerName: selectedManager?.name ?? '',
            role: _selectedRole,
            createdByUid: widget.currentAdminUid,
          );
      if (mounted) {
        Navigator.of(context).pop();
        widget.onCreated(user);
      }
    } on UserServiceException catch (e) {
      if (mounted) setState(() => _inlineError = e.message);
    } catch (e) {
      if (mounted) setState(() => _inlineError = 'Error creating user: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create New User'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.primaryLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'A secure password setup email will be sent automatically so the user can create their own password.',
                  style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                ),
              ),
              const SizedBox(height: 14),
              if (_inlineError != null) ...[
                Text(
                  _inlineError!,
                  style: const TextStyle(color: AppTheme.danger, fontSize: 13),
                ),
                const SizedBox(height: 10),
              ],
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Full Name'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Name is required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email Address'),
                validator: (v) {
                  final val = v?.trim() ?? '';
                  if (val.isEmpty || !val.contains('@')) {
                    return 'Valid email is required';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone Number',
                  hintText: 'e.g. 9876543210',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<UserRole>(
                isExpanded: true,
                initialValue: _selectedRole,
                decoration: const InputDecoration(labelText: 'Assign Role'),
                items: [
                  for (final role in UserRole.values)
                    DropdownMenuItem(
                      value: role,
                      child: Text(role.label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (role) {
                  if (role != null) {
                    setState(() {
                      _selectedRole = role;
                      if (role != UserRole.developer &&
                          role != UserRole.mediaTeamMember) {
                        _selectedManagerId = null;
                      }
                    });
                  }
                },
              ),
              if (_selectedRole == UserRole.developer ||
                  _selectedRole == UserRole.mediaTeamMember) ...[
                const SizedBox(height: 12),
                Consumer(
                  builder: (context, ref, _) {
                    final isDev = _selectedRole == UserRole.developer;
                    final managers = (isDev
                            ? ref.watch(projectManagersProvider).value
                            : ref.watch(mediaManagersProvider).value) ??
                        const <AppUser>[];
                    return DropdownButtonFormField<String?>(
                      isExpanded: true,
                      initialValue:
                          managers.any((m) => m.uid == _selectedManagerId)
                              ? _selectedManagerId
                              : null,
                      decoration: InputDecoration(
                        labelText: isDev
                            ? 'Assign Project Manager'
                            : 'Assign Media Manager',
                      ),
                      items: [
                        DropdownMenuItem<String?>(
                          value: null,
                          child: Text(
                            isDev
                                ? 'Select Project Manager'
                                : 'Select Media Manager',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        for (final pm in managers)
                          DropdownMenuItem<String?>(
                            value: pm.uid,
                            child: Text(
                              '${pm.name} (${pm.email})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _selectedManagerId = v),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Create & Send Setup Email'),
        ),
      ],
    );
  }
}

class _EditUserDialog extends ConsumerStatefulWidget {
  const _EditUserDialog({
    required this.user,
    required this.currentAdminUid,
    required this.onUpdated,
    required this.onError,
  });

  final AppUser user;
  final String currentAdminUid;
  final VoidCallback onUpdated;
  final ValueChanged<String> onError;

  @override
  ConsumerState<_EditUserDialog> createState() => _EditUserDialogState();
}

class _EditUserDialogState extends ConsumerState<_EditUserDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late UserRole _selectedRole;
  String? _selectedManagerId;
  bool _submitting = false;
  String? _inlineError;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.user.email);
    _nameController = TextEditingController(text: widget.user.name);
    _phoneController = TextEditingController(text: widget.user.phone);
    _selectedRole = widget.user.role;
    _selectedManagerId =
        widget.user.managerId.isNotEmpty ? widget.user.managerId : null;
  }

  @override
  void dispose() {
    _emailController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _inlineError = null;
    });

    final pms =
        ref.read(projectManagersProvider).value ?? const <AppUser>[];
    final mms =
        ref.read(mediaManagersProvider).value ?? const <AppUser>[];
    final AppUser? selectedManager;
    if (_selectedRole == UserRole.developer && _selectedManagerId != null) {
      selectedManager = pms
          .where((m) => m.uid == _selectedManagerId)
          .cast<AppUser?>()
          .firstOrNull;
    } else if (_selectedRole == UserRole.mediaTeamMember &&
        _selectedManagerId != null) {
      selectedManager = mms
          .where((m) => m.uid == _selectedManagerId)
          .cast<AppUser?>()
          .firstOrNull;
    } else {
      selectedManager = null;
    }

    try {
      await ref.read(userServiceProvider).updateUser(
            uid: widget.user.uid,
            email: _emailController.text,
            name: _nameController.text,
            phone: _phoneController.text,
            managerId: selectedManager?.uid ?? '',
            managerName: selectedManager?.name ?? '',
            role: _selectedRole,
            updatedByUid: widget.currentAdminUid,
          );
      if (mounted) {
        Navigator.of(context).pop();
        widget.onUpdated();
      }
    } on UserServiceException catch (e) {
      if (mounted) setState(() => _inlineError = e.message);
    } catch (e) {
      if (mounted) setState(() => _inlineError = 'Error updating user: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit User'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_inlineError != null) ...[
                Text(
                  _inlineError!,
                  style: const TextStyle(color: AppTheme.danger, fontSize: 13),
                ),
                const SizedBox(height: 10),
              ],
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email Address',
                ),
                validator: (v) {
                  final raw = (v ?? '').trim();
                  if (raw.isEmpty) return 'Email is required';
                  if (!raw.contains('@') || !raw.contains('.')) {
                    return 'Enter a valid email address';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Full Name'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Name is required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone Number',
                  hintText: 'e.g. 9876543210',
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<UserRole>(
                isExpanded: true,
                initialValue: _selectedRole,
                decoration: const InputDecoration(labelText: 'Role'),
                items: [
                  for (final role in UserRole.values)
                    DropdownMenuItem(
                      value: role,
                      child: Text(role.label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (role) {
                  if (role != null) {
                    setState(() {
                      _selectedRole = role;
                      if (role != UserRole.developer &&
                          role != UserRole.mediaTeamMember) {
                        _selectedManagerId = null;
                      }
                    });
                  }
                },
              ),
              if (_selectedRole == UserRole.developer ||
                  _selectedRole == UserRole.mediaTeamMember) ...[
                const SizedBox(height: 12),
                Consumer(
                  builder: (context, ref, _) {
                    final isDev = _selectedRole == UserRole.developer;
                    final managers = (isDev
                            ? ref.watch(projectManagersProvider).value
                            : ref.watch(mediaManagersProvider).value) ??
                        const <AppUser>[];
                    return DropdownButtonFormField<String?>(
                      isExpanded: true,
                      initialValue:
                          managers.any((m) => m.uid == _selectedManagerId)
                              ? _selectedManagerId
                              : null,
                      decoration: InputDecoration(
                        labelText: isDev
                            ? 'Assign Project Manager'
                            : 'Assign Media Manager',
                      ),
                      items: [
                        DropdownMenuItem<String?>(
                          value: null,
                          child: Text(
                            isDev
                                ? 'Select Project Manager'
                                : 'Select Media Manager',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        for (final pm in managers)
                          DropdownMenuItem<String?>(
                            value: pm.uid,
                            child: Text(
                              '${pm.name} (${pm.email})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _selectedManagerId = v),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Save Changes'),
        ),
      ],
    );
  }
}
