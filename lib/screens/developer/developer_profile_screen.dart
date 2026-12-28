import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/services/user_service.dart';
import 'package:tg_nexus/widgets/status_badge.dart';

class DeveloperProfileScreen extends ConsumerStatefulWidget {
  const DeveloperProfileScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  @override
  ConsumerState<DeveloperProfileScreen> createState() =>
      _DeveloperProfileScreenState();
}

class _DeveloperProfileScreenState
    extends ConsumerState<DeveloperProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _designationCtrl;
  late final TextEditingController _bioCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.currentUser.name);
    _phoneCtrl = TextEditingController(text: widget.currentUser.phone);
    _designationCtrl =
        TextEditingController(text: widget.currentUser.designation);
    _bioCtrl = TextEditingController(text: widget.currentUser.bio);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _designationCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref.read(userServiceProvider).updateOwnProfile(
            uid: widget.currentUser.uid,
            name: _nameCtrl.text,
            phone: _phoneCtrl.text,
            designation: _designationCtrl.text,
            bio: _bioCtrl.text,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile updated in Firestore.'),
          backgroundColor: AppTheme.success,
        ),
      );
    } on UserServiceException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: AppTheme.danger),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update profile: $e'),
          backgroundColor: AppTheme.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final liveUser =
        ref.watch(currentUserProfileProvider).value ?? widget.currentUser;
    if (_phoneCtrl.text.isEmpty && liveUser.phone.isNotEmpty) {
      _phoneCtrl.text = liveUser.phone;
    }
    final myModules = (ref.watch(projectModulesStreamProvider).value ??
            const <ProjectModuleRecord>[])
        .where((m) => m.assignedDeveloperId == liveUser.uid)
        .toList();
    final ratedModules =
        myModules.where((m) => m.developerRating != null).toList();
    final avgRating = ratedModules.isEmpty
        ? null
        : ratedModules.fold<int>(0, (s, m) => s + m.developerRating!) /
            ratedModules.length;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTheme.pagePadding),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Identity & Read-only Account Summary
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                  border: Border.all(color: AppTheme.border),
                  boxShadow: AppTheme.cardShadow,
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor:
                          liveUser.role.color.withValues(alpha: 0.14),
                      child: Text(
                        liveUser.name.isNotEmpty
                            ? liveUser.name[0].toUpperCase()
                            : 'D',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: liveUser.role.color,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            liveUser.name,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${liveUser.email}'
                            '${liveUser.phone.isNotEmpty ? ' • ${liveUser.phone}' : ''}',
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              StatusBadge(
                                label: liveUser.role.label,
                                color: liveUser.role.color,
                              ),
                              StatusBadge(
                                label: liveUser.status.label,
                                color: liveUser.isActive
                                    ? AppTheme.success
                                    : AppTheme.danger,
                              ),
                              if (liveUser.managerName.isNotEmpty)
                                Chip(
                                  avatar: const Icon(
                                    Icons.supervisor_account_outlined,
                                    size: 16,
                                  ),
                                  label: Text(
                                    'PM: ${liveUser.managerName}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              if (liveUser.createdAt != null)
                                Text(
                                  'Member since ${AppFormatters.date(liveUser.createdAt!)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.textMuted,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                size: 20,
                                color: Color(0xFFF59E0B),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                avgRating != null
                                    ? '${avgRating.toStringAsFixed(1)} / 5'
                                    : 'Not rated',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFFB45309),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            ratedModules.isEmpty
                                ? '0 rated modules'
                                : '${ratedModules.length} rated module${ratedModules.length == 1 ? '' : 's'}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF92400E),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Editable Personal Fields
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                  border: Border.all(color: AppTheme.border),
                  boxShadow: AppTheme.cardShadow,
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Personal Profile Details',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Role, email, and account permissions are managed by Admin and cannot be modified here.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _nameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Full Name *',
                              ),
                              validator: (v) =>
                                  (v == null || v.trim().isEmpty)
                                      ? 'Required'
                                      : null,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: TextFormField(
                              controller: _phoneCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Contact Phone',
                                hintText: '+91 ...',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              initialValue: liveUser.email,
                              enabled: false,
                              decoration: const InputDecoration(
                                labelText: 'Email (Read-only)',
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: TextFormField(
                              initialValue: liveUser.role.label,
                              enabled: false,
                              decoration: const InputDecoration(
                                labelText: 'Assigned Role (Read-only)',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: ValueKey('pm_${liveUser.managerName}'),
                        initialValue: liveUser.managerName.isEmpty
                            ? 'Not assigned yet'
                            : liveUser.managerName,
                        enabled: false,
                        decoration: const InputDecoration(
                          labelText: 'Assigned Project Manager (Read-only)',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _designationCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Designation / Specialization',
                          hintText: 'e.g. Flutter & Backend Developer',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _bioCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Skills & Notes',
                          hintText: 'e.g. Flutter, Dart, Firebase, REST APIs',
                        ),
                      ),
                      const SizedBox(height: 18),
                      Align(
                        alignment: Alignment.centerRight,
                        child: ElevatedButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.save_outlined, size: 17),
                          label: Text(_saving ? 'Saving...' : 'Save Profile'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
