import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/constants/roles.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/services/crm_service.dart';
import 'package:tg_nexus/services/notification_service.dart';

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

final sectionReadTimesProvider = StreamProvider<Map<String, DateTime>>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null || !profile.isActive) {
    return Stream.value(const <String, DateTime>{});
  }
  return ref.watch(notificationServiceProvider).watchSectionReadTimes(
        profile.uid,
      );
});

final appNotificationsProvider = Provider<AppNotificationsSummary>((ref) {
  final profile = ref.watch(currentUserProfileProvider).value;
  if (profile == null || !profile.isActive) {
    return AppNotificationsSummary.empty;
  }

  final readTimesAsync = ref.watch(sectionReadTimesProvider);
  if (readTimesAsync.isLoading && !readTimesAsync.hasValue) {
    return AppNotificationsSummary.empty;
  }
  final readTimes = readTimesAsync.value ?? const <String, DateTime>{};
  final meetings = ref.watch(meetingsStreamProvider).value ?? const [];
  final quotations = ref.watch(quotationsStreamProvider).value ?? const [];
  final invoices = ref.watch(invoicesStreamProvider).value ?? const [];
  final projects = ref.watch(projectsStreamProvider).value ?? const [];
  final mediaProjects = ref.watch(mediaProjectsStreamProvider).value ?? const [];
  final leads = ref.watch(crmLeadsStreamProvider).value ?? const [];
  final requirements = ref.watch(requirementsStreamProvider).value ?? const [];
  final modules = ref.watch(projectModulesStreamProvider).value ?? const [];
  final mediaModules = ref.watch(mediaModulesStreamProvider).value ?? const [];

  bool isUnread(String key, DateTime? eventTime) {
    if (eventTime == null) return false;
    final seen = readTimes[key];
    if (seen == null) return true;
    return eventTime.isAfter(seen);
  }

  final counts = <String, int>{};
  final items = <AppNotificationItem>[];

  void addItem(AppNotificationItem item) {
    items.add(item);
    if (item.isUnread) {
      counts[item.sectionKey] = (counts[item.sectionKey] ?? 0) + 1;
    }
  }

  // 1. Meetings
  if (profile.role == UserRole.admin ||
      profile.role == UserRole.bdm ||
      profile.role == UserRole.salesPerson ||
      profile.role == UserRole.projectManager ||
      profile.role == UserRole.developer ||
      profile.role == UserRole.mediaManager ||
      profile.role == UserRole.mediaTeamMember) {
    final meetingKey =
        profile.role == UserRole.admin ? 'meetings' : 'meeting';
    for (final m in meetings) {
      if (m.ownerId == profile.uid) continue;
      final eventAt = m.createdAt ?? m.dateTime;
      addItem(
        AppNotificationItem(
          id: 'meeting_${m.id}',
          sectionKey: meetingKey,
          title: 'New Meeting: ${m.title}',
          subtitle: m.ownerName.isNotEmpty
              ? 'Scheduled by ${m.ownerName}'
              : 'Scheduled meeting',
          timestamp: eventAt,
          isUnread: isUnread(meetingKey, eventAt),
          icon: Icons.video_call_rounded,
          color: const Color(0xFF2563EB),
        ),
      );
    }
  }

  // 2. Quotations
  if (profile.role == UserRole.admin) {
    for (final q in quotations) {
      if (q.status != QuotationStatus.pendingAdmin) continue;
      final eventAt = q.createdAt ?? q.issueDate;
      addItem(
        AppNotificationItem(
          id: 'quo_admin_${q.id}',
          sectionKey: 'quotations',
          title: 'Quotation Pending Approval: ${q.quotationNumber}',
          subtitle: 'Client: ${q.customerName} • By ${q.createdByName}',
          timestamp: eventAt,
          isUnread: isUnread('quotations', eventAt),
          icon: Icons.request_quote_rounded,
          color: const Color(0xFFD97706),
        ),
      );
    }
  } else if (profile.role == UserRole.bdm) {
    for (final q in quotations) {
      if (q.status != QuotationStatus.accepted &&
          q.status != QuotationStatus.rejected &&
          q.status != QuotationStatus.correctionNeeded) {
        continue;
      }
      final eventAt =
          q.correctionAt ?? q.createdAt ?? q.issueDate;
      final statusLabel = q.status == QuotationStatus.correctionNeeded
          ? 'Corrections Requested'
          : q.status.label;
      addItem(
        AppNotificationItem(
          id: 'quo_bdm_${q.id}_${q.status.key}',
          sectionKey: 'quotation',
          title: 'Quotation $statusLabel: ${q.quotationNumber}',
          subtitle: 'Client: ${q.customerName}',
          timestamp: eventAt,
          isUnread: isUnread('quotation', eventAt),
          icon: Icons.request_quote_rounded,
          color: q.status.color,
        ),
      );
    }
  }

  // Invoices created or updated by BDM (Admin notifications)
  if (profile.role == UserRole.admin) {
    for (final inv in invoices) {
      if (inv.createdBy == profile.uid) continue;
      final eventAt = inv.updatedAt ?? inv.createdAt ?? inv.issueDate;
      final isUpdated = inv.updatedAt != null &&
          inv.createdAt != null &&
          inv.updatedAt!.difference(inv.createdAt!).inSeconds > 5;
      addItem(
        AppNotificationItem(
          id: 'inv_admin_${inv.id}',
          sectionKey: 'invoices',
          title: isUpdated
              ? 'Invoice Updated: ${inv.invoiceNumber}'
              : 'New Invoice: ${inv.invoiceNumber}',
          subtitle:
              'Client: ${inv.customerName}${inv.createdByName.isNotEmpty ? ' • By ${inv.createdByName}' : ''}',
          timestamp: eventAt,
          isUnread: isUnread('invoices', eventAt),
          icon: Icons.receipt_outlined,
          color: const Color(0xFF4F46E5),
        ),
      );
    }
    for (final p in projects) {
      final pMods = modules.where((m) => m.projectId == p.id).toList();
      if (pMods.isNotEmpty) {
        for (final m in pMods) {
          final eventAt = m.updatedAt ?? m.approvedAt ?? m.createdAt;
          if (eventAt == null) continue;
          addItem(
            AppNotificationItem(
              id: 'mod_admin_${m.id}',
              sectionKey: 'projects',
              title: '${p.name}: ${m.title} (${m.status.label})',
              subtitle:
                  'Client: ${p.clientName}${m.assignedDeveloperName.isNotEmpty ? ' • ${m.assignedDeveloperName}' : ''}',
              timestamp: eventAt,
              isUnread: isUnread('projects', eventAt),
              icon: Icons.folder_copy_rounded,
              color: m.status.color,
            ),
          );
        }
      } else if (p.createdBy != profile.uid) {
        final eventAt = p.activityHistory.isNotEmpty
            ? p.activityHistory.last.timestamp
            : p.createdAt;
        if (eventAt == null) continue;
        addItem(
          AppNotificationItem(
            id: 'proj_admin_${p.id}',
            sectionKey: 'projects',
            title: 'Project (${p.status.label}): ${p.name}',
            subtitle: 'Client: ${p.clientName} • By ${p.createdByName}',
            timestamp: eventAt,
            isUnread: isUnread('projects', eventAt),
            icon: Icons.folder_copy_rounded,
            color: p.status.color,
          ),
        );
      }
    }
    for (final p in mediaProjects) {
      final pMods = mediaModules.where((m) => m.projectId == p.id).toList();
      if (pMods.isNotEmpty) {
        for (final m in pMods) {
          final eventAt = m.updatedAt ?? m.approvedAt ?? m.createdAt;
          if (eventAt == null) continue;
            addItem(
            AppNotificationItem(
              id: 'mmod_admin_${m.id}',
              sectionKey: 'mediaProjects',
              title: '${p.name}: ${m.title} (${m.status.label})',
              subtitle:
                  'Client: ${p.clientName}${m.assignedDeveloperName.isNotEmpty ? ' • ${m.assignedDeveloperName}' : ''}',
              timestamp: eventAt,
              isUnread: isUnread('mediaProjects', eventAt),
              icon: Icons.perm_media_rounded,
              color: m.status.color,
            ),
          );
        }
      } else if (p.createdBy != profile.uid) {
        final eventAt = p.activityHistory.isNotEmpty
            ? p.activityHistory.last.timestamp
            : p.createdAt;
        if (eventAt == null) continue;
        addItem(
          AppNotificationItem(
            id: 'mproj_admin_${p.id}',
            sectionKey: 'mediaProjects',
            title: 'Media Project (${p.status.label}): ${p.name}',
            subtitle: 'Client: ${p.clientName} • By ${p.createdByName}',
            timestamp: eventAt,
            isUnread: isUnread('mediaProjects', eventAt),
            icon: Icons.perm_media_rounded,
            color: p.status.color,
          ),
        );
      }
    }
  }

  // 3. CRM Leads
  if (profile.role == UserRole.salesPerson) {
    for (final l in leads) {
      if (l.assignedTo != profile.uid || l.createdBy == profile.uid) {
        continue;
      }
      final eventAt = l.updatedAt ?? l.createdAt;
      if (eventAt == null) continue;
      final leadTitle = l.name.isNotEmpty ? l.name : l.contactName;
      addItem(
        AppNotificationItem(
          id: 'crm_sp_${l.id}',
          sectionKey: 'crm',
          title: 'Lead Assigned: $leadTitle',
          subtitle: l.createdByName.isNotEmpty
              ? 'Assigned by ${l.createdByName}'
              : 'New lead assigned to you',
          timestamp: eventAt,
          isUnread: isUnread('crm', eventAt),
          icon: Icons.view_kanban_rounded,
          color: const Color(0xFF7C3AED),
        ),
      );
    }
  } else if (profile.role == UserRole.bdm) {
    for (final l in leads) {
      if (l.createdBy == profile.uid) continue;
      final eventAt = l.updatedAt ?? l.createdAt;
      if (eventAt == null) continue;
      final leadTitle = l.name.isNotEmpty ? l.name : l.contactName;
      addItem(
        AppNotificationItem(
          id: 'crm_bdm_${l.id}',
          sectionKey: 'crm',
          title: 'Lead ${l.stageName}: $leadTitle',
          subtitle: 'By ${l.createdByName}',
          timestamp: eventAt,
          isUnread: isUnread('crm', eventAt),
          icon: Icons.view_kanban_rounded,
          color: const Color(0xFF059669),
        ),
      );
    }
  } else if (profile.role == UserRole.admin) {
    for (final l in leads) {
      final eventAt = l.updatedAt ?? l.createdAt;
      if (eventAt == null) continue;
      final leadTitle = l.name.isNotEmpty ? l.name : l.contactName;
      final isBdmStage = CrmService.isBdmOnlyStageName(l.stageName) ||
          l.stageName.trim().toLowerCase() == 'won';
      if (isBdmStage) {
        addItem(
          AppNotificationItem(
            id: 'crm_admin_bdm_${l.id}',
            sectionKey: 'bdmCrm',
            title: 'BDM CRM (${l.stageName}): $leadTitle',
            subtitle: 'By ${l.createdByName}',
            timestamp: eventAt,
            isUnread: isUnread('bdmCrm', eventAt),
            icon: Icons.business_center_outlined,
            color: const Color(0xFF0D9488),
          ),
        );
      } else {
        addItem(
          AppNotificationItem(
            id: 'crm_admin_sp_${l.id}',
            sectionKey: 'salesPersonsCrm',
            title: 'Sales CRM (${l.stageName}): $leadTitle',
            subtitle: 'By ${l.createdByName}',
            timestamp: eventAt,
            isUnread: isUnread('salesPersonsCrm', eventAt),
            icon: Icons.view_kanban_outlined,
            color: const Color(0xFF3B82F6),
          ),
        );
      }
    }
  }

  // 4. Requirements & Projects
  if (profile.role == UserRole.bdm) {
    for (final p in projects) {
      final pMods = modules.where((m) => m.projectId == p.id).toList();
      if (pMods.isNotEmpty) {
        for (final m in pMods) {
          final eventAt = m.updatedAt ?? m.approvedAt ?? m.createdAt;
          if (eventAt == null) continue;
          addItem(
            AppNotificationItem(
              id: 'mod_bdm_${m.id}',
              sectionKey: 'projects',
              title: '${p.name}: ${m.title} (${m.status.label})',
              subtitle:
                  'Client: ${p.clientName}${m.assignedDeveloperName.isNotEmpty ? ' • ${m.assignedDeveloperName}' : ''}',
              timestamp: eventAt,
              isUnread: isUnread('projects', eventAt),
              icon: Icons.folder_copy_rounded,
              color: m.status.color,
            ),
          );
        }
      } else if (p.createdBy != profile.uid) {
        final eventAt = p.activityHistory.isNotEmpty
            ? p.activityHistory.last.timestamp
            : p.createdAt;
        if (eventAt == null) continue;
        addItem(
          AppNotificationItem(
            id: 'proj_bdm_${p.id}',
            sectionKey: 'projects',
            title: 'Project (${p.status.label}): ${p.name}',
            subtitle: 'Client: ${p.clientName} • By ${p.createdByName}',
            timestamp: eventAt,
            isUnread: isUnread('projects', eventAt),
            icon: Icons.folder_copy_rounded,
            color: p.status.color,
          ),
        );
      }
    }
    for (final p in mediaProjects) {
      final pMods = mediaModules.where((m) => m.projectId == p.id).toList();
      if (pMods.isNotEmpty) {
        for (final m in pMods) {
          final eventAt = m.updatedAt ?? m.approvedAt ?? m.createdAt;
          if (eventAt == null) continue;
          addItem(
            AppNotificationItem(
              id: 'mmod_bdm_${m.id}',
              sectionKey: 'media_projects',
              title: '${p.name}: ${m.title} (${m.status.label})',
              subtitle:
                  'Client: ${p.clientName}${m.assignedDeveloperName.isNotEmpty ? ' • ${m.assignedDeveloperName}' : ''}',
              timestamp: eventAt,
              isUnread: isUnread('media_projects', eventAt),
              icon: Icons.perm_media_rounded,
              color: m.status.color,
            ),
          );
        }
      } else if (p.createdBy != profile.uid) {
        final eventAt = p.activityHistory.isNotEmpty
            ? p.activityHistory.last.timestamp
            : p.createdAt;
        if (eventAt == null) continue;
        addItem(
          AppNotificationItem(
            id: 'mproj_bdm_${p.id}',
            sectionKey: 'media_projects',
            title: 'Media Project (${p.status.label}): ${p.name}',
            subtitle: 'Client: ${p.clientName} • By ${p.createdByName}',
            timestamp: eventAt,
            isUnread: isUnread('media_projects', eventAt),
            icon: Icons.perm_media_rounded,
            color: p.status.color,
          ),
        );
      }
    }
  } else if (profile.role == UserRole.projectManager) {
    for (final r in requirements) {
      if (r.targetDepartment == 'media') continue;
      final eventAt = r.updatedAt ?? r.createdAt;
      if (eventAt == null) continue;
      final isUpdated = r.updatedAt != null &&
          r.createdAt != null &&
          r.updatedAt!.difference(r.createdAt!).inSeconds > 5;
      addItem(
        AppNotificationItem(
          id: 'req_pm_${r.id}',
          sectionKey: 'requirements',
          title: isUpdated
              ? 'Requirement Updated: ${r.title}'
              : 'New Requirement: ${r.title}',
          subtitle: 'Client: ${r.clientName} • From ${r.createdByName}',
          timestamp: eventAt,
          isUnread: isUnread('requirements', eventAt),
          icon: Icons.description_rounded,
          color: const Color(0xFF2563EB),
        ),
      );
    }
    for (final m in modules) {
      if (m.status != ProjectModuleStatus.submitted &&
          m.status != ProjectModuleStatus.inProgress) {
        continue;
      }
      final eventAt = m.updatedAt ?? m.submittedAt ?? m.createdAt;
      if (eventAt == null) continue;
      final isSubmitted = m.status == ProjectModuleStatus.submitted;
      final devNote = m.submissionNotes.trim();
      addItem(
        AppNotificationItem(
          id: 'mod_pm_${m.id}_${m.status.key}_${m.progressPercent}',
          sectionKey: 'projects',
          title: isSubmitted
              ? 'Module Submitted: ${m.title}'
              : 'Module Progress (${m.progressPercent}%): ${m.title}',
          subtitle:
              '${m.projectName} • By ${m.assignedDeveloperName}${!isSubmitted && devNote.isNotEmpty ? ' • $devNote' : ''}',
          timestamp: eventAt,
          isUnread: isUnread('projects', eventAt),
          icon: isSubmitted ? Icons.task_alt_rounded : Icons.code_rounded,
          color: isSubmitted
              ? const Color(0xFFD97706)
              : const Color(0xFF4F46E5),
        ),
      );
    }
  } else if (profile.role == UserRole.developer) {
    for (final m in modules) {
      if (m.assignedDeveloperId != profile.uid) continue;
      final eventAt = m.updatedAt ?? m.createdAt;
      if (eventAt == null) continue;
      if (m.status == ProjectModuleStatus.assigned) {
        addItem(
          AppNotificationItem(
            id: 'mod_dev_assign_${m.id}',
            sectionKey: 'my_projects',
            title: 'Module Assigned: ${m.title}',
            subtitle: 'Project: ${m.projectName}',
            timestamp: eventAt,
            isUnread: isUnread('my_projects', eventAt),
            icon: Icons.code_rounded,
            color: const Color(0xFF7C3AED),
          ),
        );
      } else if (m.status == ProjectModuleStatus.correctionNeeded) {
        addItem(
          AppNotificationItem(
            id: 'mod_dev_corr_${m.id}',
            sectionKey: 'my_projects',
            title: 'Corrections Requested: ${m.title}',
            subtitle: '${m.projectName} • ${m.correctionNotes}',
            timestamp: m.correctionRequestedAt ?? eventAt,
            isUnread: isUnread('my_projects', m.correctionRequestedAt ?? eventAt),
            icon: Icons.rate_review_rounded,
            color: const Color(0xFFDC2626),
          ),
        );
      } else if (m.status == ProjectModuleStatus.approved) {
        addItem(
          AppNotificationItem(
            id: 'mod_dev_app_${m.id}',
            sectionKey: 'my_projects',
            title: m.developerRating != null
                ? 'Module Approved (★ ${m.developerRating}/5): ${m.title}'
                : 'Module Approved: ${m.title}',
            subtitle: 'Project: ${m.projectName}',
            timestamp: m.approvedAt ?? eventAt,
            isUnread: isUnread('my_projects', m.approvedAt ?? eventAt),
            icon: Icons.verified_rounded,
            color: const Color(0xFF059669),
          ),
        );
      }
    }
  } else if (profile.role == UserRole.mediaManager) {
    for (final r in requirements) {
      if (r.targetDepartment != 'media') continue;
      final eventAt = r.updatedAt ?? r.createdAt;
      if (eventAt == null) continue;
      final isUpdated = r.updatedAt != null &&
          r.createdAt != null &&
          r.updatedAt!.difference(r.createdAt!).inSeconds > 5;
      addItem(
        AppNotificationItem(
          id: 'req_mm_${r.id}',
          sectionKey: 'requirements',
          title: isUpdated
              ? 'Requirement Updated: ${r.title}'
              : 'New Media Requirement: ${r.title}',
          subtitle: 'Client: ${r.clientName} • From ${r.createdByName}',
          timestamp: eventAt,
          isUnread: isUnread('requirements', eventAt),
          icon: Icons.description_rounded,
          color: const Color(0xFF2563EB),
        ),
      );
    }
    for (final m in mediaModules) {
      if (m.status != ProjectModuleStatus.submitted &&
          m.status != ProjectModuleStatus.inProgress) {
        continue;
      }
      final eventAt = m.updatedAt ?? m.submittedAt ?? m.createdAt;
      if (eventAt == null) continue;
      final isSubmitted = m.status == ProjectModuleStatus.submitted;
      final memberNote = m.submissionNotes.trim();
      addItem(
        AppNotificationItem(
          id: 'mod_mm_${m.id}_${m.status.key}_${m.progressPercent}',
          sectionKey: 'projects',
          title: isSubmitted
              ? 'Module Submitted: ${m.title}'
              : 'Module Progress (${m.progressPercent}%): ${m.title}',
          subtitle:
              '${m.projectName} • By ${m.assignedDeveloperName}${!isSubmitted && memberNote.isNotEmpty ? ' • $memberNote' : ''}',
          timestamp: eventAt,
          isUnread: isUnread('projects', eventAt),
          icon: isSubmitted ? Icons.task_alt_rounded : Icons.perm_media_rounded,
          color: isSubmitted
              ? const Color(0xFFD97706)
              : const Color(0xFFDB2777),
        ),
      );
    }
  } else if (profile.role == UserRole.mediaTeamMember) {
    for (final m in mediaModules) {
      if (m.assignedDeveloperId != profile.uid) continue;
      final eventAt = m.updatedAt ?? m.createdAt;
      if (eventAt == null) continue;
      if (m.status == ProjectModuleStatus.assigned) {
        addItem(
          AppNotificationItem(
            id: 'mod_mm_assign_${m.id}',
            sectionKey: 'my_projects',
            title: 'Module Assigned: ${m.title}',
            subtitle: 'Project: ${m.projectName}',
            timestamp: eventAt,
            isUnread: isUnread('my_projects', eventAt),
            icon: Icons.perm_media_rounded,
            color: const Color(0xFFDB2777),
          ),
        );
      } else if (m.status == ProjectModuleStatus.correctionNeeded) {
        addItem(
          AppNotificationItem(
            id: 'mod_mm_corr_${m.id}',
            sectionKey: 'my_projects',
            title: 'Corrections Requested: ${m.title}',
            subtitle: '${m.projectName} • ${m.correctionNotes}',
            timestamp: m.correctionRequestedAt ?? eventAt,
            isUnread:
                isUnread('my_projects', m.correctionRequestedAt ?? eventAt),
            icon: Icons.rate_review_rounded,
            color: const Color(0xFFDC2626),
          ),
        );
      } else if (m.status == ProjectModuleStatus.approved) {
        addItem(
          AppNotificationItem(
            id: 'mod_mm_app_${m.id}',
            sectionKey: 'my_projects',
            title: m.developerRating != null
                ? 'Module Approved (★ ${m.developerRating}/5): ${m.title}'
                : 'Module Approved: ${m.title}',
            subtitle: 'Project: ${m.projectName}',
            timestamp: m.approvedAt ?? eventAt,
            isUnread: isUnread('my_projects', m.approvedAt ?? eventAt),
            icon: Icons.verified_rounded,
            color: const Color(0xFF059669),
          ),
        );
      }
    }
  }

  items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
  final totalUnread = counts.values.fold<int>(0, (a, b) => a + b);

  return AppNotificationsSummary(
    badgeCounts: counts,
    notifications: items.take(50).toList(),
    totalUnread: totalUnread,
  );
});
