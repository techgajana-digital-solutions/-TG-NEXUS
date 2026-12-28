import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tg_nexus/core/constants/roles.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';

class MediaServiceException implements Exception {
  const MediaServiceException(this.message);
  final String message;

  @override
  String toString() => message;
}

class MediaService {
  MediaService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _projectsRef =>
      _firestore.collection('media_projects');

  CollectionReference<Map<String, dynamic>> get _modulesRef =>
      _firestore.collection('media_modules');

  // ---------- MEDIA PROJECTS ----------
  Stream<List<ProjectRecord>> watchProjects() {
    return _projectsRef
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map(ProjectRecord.fromFirestore).toList());
  }

  Stream<List<ProjectRecord>> watchProjectsForUser(AppUser user) {
    if (user.role == UserRole.mediaTeamMember) {
      return _projectsRef
          .where('assignedDeveloperIds', arrayContains: user.uid)
          .snapshots()
          .map((s) {
        final list = s.docs.map(ProjectRecord.fromFirestore).toList();
        list.sort(
          (a, b) => (b.createdAt ?? DateTime(2000))
              .compareTo(a.createdAt ?? DateTime(2000)),
        );
        return list;
      });
    }
    return watchProjects();
  }

  Future<void> _appendProjectActivity(
    String projectId,
    ModuleHistoryEntry entry,
  ) async {
    try {
      await _projectsRef.doc(projectId).update({
        'activityHistory': FieldValue.arrayUnion([entry.toMap()]),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  Future<void> _syncProjectMembers(String projectId) async {
    final snap =
        await _modulesRef.where('projectId', isEqualTo: projectId).get();
    final memberIds = <String>{};
    for (final doc in snap.docs) {
      final uid = ((doc.data()['assignedDeveloperId'] as String?) ?? '').trim();
      if (uid.isNotEmpty) memberIds.add(uid);
    }
    await _projectsRef.doc(projectId).update({
      'assignedDeveloperIds': memberIds.toList(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _syncProjectCompletionStatus(
    String projectId,
    AppUser actor,
  ) async {
    final projectDoc = await _projectsRef.doc(projectId).get();
    if (!projectDoc.exists) return;
    final projectData = projectDoc.data();
    if (projectData == null) return;

    final currentStatus = ProjectStatus.fromKey(projectData['status'] as String?);
    if (currentStatus == ProjectStatus.onHold) {
      return;
    }

    final modulesSnap =
        await _modulesRef.where('projectId', isEqualTo: projectId).get();
    if (modulesSnap.docs.isEmpty) return;

    final allApproved = modulesSnap.docs.every(
      (doc) => doc.data()['status'] == ProjectModuleStatus.approved.key,
    );

    if (allApproved && currentStatus != ProjectStatus.completed) {
      await _projectsRef.doc(projectId).update({
        'status': ProjectStatus.completed.key,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await _appendProjectActivity(
        projectId,
        ModuleHistoryEntry(
          action:
              'Project automatically marked Completed (all modules approved)',
          actorId: actor.uid,
          actorName: actor.name,
          actorRole: actor.role.label,
          note: '',
          timestamp: DateTime.now(),
        ),
      );
    } else if (!allApproved && currentStatus == ProjectStatus.completed) {
      await _projectsRef.doc(projectId).update({
        'status': ProjectStatus.inProgress.key,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  // ---------- MEDIA MODULES ----------
  Stream<List<ProjectModuleRecord>> watchModulesForUser(AppUser user) {
    if (user.role == UserRole.mediaTeamMember) {
      return _modulesRef
          .where('assignedDeveloperId', isEqualTo: user.uid)
          .snapshots()
          .map((s) {
        final list = s.docs.map(ProjectModuleRecord.fromFirestore).toList();
        list.sort((a, b) {
          final aApproved = a.status == ProjectModuleStatus.approved ? 1 : 0;
          final bApproved = b.status == ProjectModuleStatus.approved ? 1 : 0;
          if (aApproved != bApproved) return aApproved.compareTo(bApproved);
          final aTime = a.updatedAt ?? a.createdAt ?? DateTime(2000);
          final bTime = b.updatedAt ?? b.createdAt ?? DateTime(2000);
          return bTime.compareTo(aTime);
        });
        return list;
      });
    }
    return _modulesRef
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map(ProjectModuleRecord.fromFirestore).toList());
  }

  Future<void> saveModule({
    String? existingId,
    required ProjectRecord project,
    required String title,
    required String description,
    required String instructions,
    List<String> requirementPoints = const [],
    AppUser? member,
    DateTime? deadline,
    required AppUser actor,
  }) async {
    final cleanedPoints = requirementPoints
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (title.trim().isEmpty) {
      throw const MediaServiceException('Module title is required.');
    }

    final memberId = member?.uid ?? '';
    final memberName = member?.name ?? '';
    final memberEmail = member?.email ?? '';
    final entry = ModuleHistoryEntry(
      action: existingId != null
          ? (member != null
              ? 'Module updated (assigned to $memberName)'
              : 'Module updated')
          : (member != null
              ? 'Module created and assigned to $memberName'
              : 'Module created (unassigned)'),
      actorId: actor.uid,
      actorName: actor.name,
      actorRole: actor.role.label,
      note: title.trim(),
      timestamp: DateTime.now(),
    );

    final payload = <String, dynamic>{
      'projectId': project.id,
      'projectName': project.name,
      'clientName': project.clientName,
      'title': title.trim(),
      'description': description.trim(),
      'instructions': instructions.trim(),
      'requirementPoints': cleanedPoints,
      'assignedDeveloperId': memberId,
      'assignedDeveloperName': memberName,
      'assignedDeveloperEmail': memberEmail,
      'deadline': deadline != null ? Timestamp.fromDate(deadline) : null,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (existingId != null) {
      await _modulesRef.doc(existingId).update({
        ...payload,
        'history': FieldValue.arrayUnion([entry.toMap()]),
      });
    } else {
      await _modulesRef.add({
        ...payload,
        'status': ProjectModuleStatus.assigned.key,
        'progressPercent': 0,
        'submissionNotes': '',
        'correctionNotes': '',
        'approvalNotes': '',
        'createdBy': actor.uid,
        'createdByName': actor.name,
        'history': [entry.toMap()],
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    await _syncProjectMembers(project.id);
    await _appendProjectActivity(project.id, entry);
    await _syncProjectCompletionStatus(project.id, actor);
  }

  Future<void> deleteModule(ProjectModuleRecord module, AppUser actor) async {
    await _modulesRef.doc(module.id).delete();
    await _syncProjectMembers(module.projectId);
    await _appendProjectActivity(
      module.projectId,
      ModuleHistoryEntry(
        action: 'Module deleted: ${module.title}',
        actorId: actor.uid,
        actorName: actor.name,
        actorRole: actor.role.label,
        note: '',
        timestamp: DateTime.now(),
      ),
    );
    await _syncProjectCompletionStatus(module.projectId, actor);
  }

  Future<void> updateMemberModule({
    required ProjectModuleRecord module,
    required ProjectModuleStatus nextStatus,
    required int progressPercent,
    required String submissionNotes,
    required AppUser member,
  }) async {
    if (module.assignedDeveloperId != member.uid) {
      throw const MediaServiceException(
        'You can only update modules assigned to you.',
      );
    }
    if (module.status == ProjectModuleStatus.approved) {
      throw const MediaServiceException(
        'Approved modules cannot be modified.',
      );
    }
    if (nextStatus != ProjectModuleStatus.inProgress &&
        nextStatus != ProjectModuleStatus.submitted) {
      throw const MediaServiceException(
        'Invalid status transition for Media Team Member.',
      );
    }
    if (nextStatus == ProjectModuleStatus.submitted &&
        submissionNotes.trim().isEmpty) {
      throw const MediaServiceException(
        'Please add work/submission notes before submitting for review.',
      );
    }

    final actionLabel = nextStatus == ProjectModuleStatus.submitted
        ? 'Submitted for Media Manager review'
        : 'Updated progress ($progressPercent%)';

    final entry = ModuleHistoryEntry(
      action: actionLabel,
      actorId: member.uid,
      actorName: member.name,
      actorRole: member.role.label,
      note: submissionNotes.trim(),
      timestamp: DateTime.now(),
    );

    final updates = <String, dynamic>{
      'status': nextStatus.key,
      'progressPercent': progressPercent.clamp(0, 100),
      'submissionNotes': submissionNotes.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
      'history': FieldValue.arrayUnion([entry.toMap()]),
    };
    if (nextStatus == ProjectModuleStatus.submitted) {
      updates['submittedAt'] = FieldValue.serverTimestamp();
    }

    await _modulesRef.doc(module.id).update(updates);
    await _appendProjectActivity(
      module.projectId,
      ModuleHistoryEntry(
        action: '${module.title}: $actionLabel',
        actorId: member.uid,
        actorName: member.name,
        actorRole: member.role.label,
        note: submissionNotes.trim(),
        timestamp: DateTime.now(),
      ),
    );
  }

  Future<void> reviewModule({
    required ProjectModuleRecord module,
    required bool approve,
    required String feedbackNotes,
    int? rating,
    required AppUser mediaManager,
  }) async {
    if (!approve && feedbackNotes.trim().isEmpty) {
      throw const MediaServiceException(
        'Please enter correction instructions for the Media Team Member.',
      );
    }

    final clampedRating =
        (approve && rating != null) ? rating.clamp(1, 5) : null;
    final nextStatus = approve
        ? ProjectModuleStatus.approved
        : ProjectModuleStatus.correctionNeeded;
    final actionLabel = approve
        ? (clampedRating != null
            ? 'Approved module (Rated $clampedRating/5)'
            : 'Approved module')
        : 'Requested corrections';

    final entry = ModuleHistoryEntry(
      action: actionLabel,
      actorId: mediaManager.uid,
      actorName: mediaManager.name,
      actorRole: mediaManager.role.label,
      note: feedbackNotes.trim(),
      timestamp: DateTime.now(),
    );

    final updates = <String, dynamic>{
      'status': nextStatus.key,
      'updatedAt': FieldValue.serverTimestamp(),
      'history': FieldValue.arrayUnion([entry.toMap()]),
    };

    if (approve) {
      updates['progressPercent'] = 100;
      updates['approvedBy'] = mediaManager.uid;
      updates['approvedByName'] = mediaManager.name;
      updates['approvedAt'] = FieldValue.serverTimestamp();
      updates['approvalNotes'] = feedbackNotes.trim();
      if (clampedRating != null) {
        updates['developerRating'] = clampedRating;
      }
    } else {
      updates['correctionNotes'] = feedbackNotes.trim();
      updates['correctionRequestedBy'] = mediaManager.uid;
      updates['correctionRequestedByName'] = mediaManager.name;
      updates['correctionRequestedAt'] = FieldValue.serverTimestamp();
    }

    await _modulesRef.doc(module.id).update(updates);
    await _appendProjectActivity(
      module.projectId,
      ModuleHistoryEntry(
        action: '${module.title}: $actionLabel',
        actorId: mediaManager.uid,
        actorName: mediaManager.name,
        actorRole: mediaManager.role.label,
        note: feedbackNotes.trim(),
        timestamp: DateTime.now(),
      ),
    );
    await _syncProjectCompletionStatus(module.projectId, mediaManager);
  }

  Future<void> saveProject({
    String? existingId,
    required String name,
    required String clientName,
    required String clientEmail,
    required String clientPhone,
    required ProjectStatus status,
    required double budget,
    required String description,
    required AppUser actor,
    String? requirementId,
    String? requirementTitle,
    DateTime? startDate,
    DateTime? targetEndDate,
  }) async {
    if (name.trim().isEmpty || clientName.trim().isEmpty) {
      throw const MediaServiceException(
        'Project name and client name are required.',
      );
    }

    final payload = {
      'name': name.trim(),
      'clientName': clientName.trim(),
      'clientEmail': clientEmail.trim().toLowerCase(),
      'clientPhone': clientPhone.trim(),
      'status': status.key,
      'budget': budget,
      'description': description.trim(),
      'requirementId': requirementId,
      'requirementTitle': requirementTitle,
      'startDate': startDate != null ? Timestamp.fromDate(startDate) : null,
      'targetEndDate':
          targetEndDate != null ? Timestamp.fromDate(targetEndDate) : null,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (existingId != null) {
      await _projectsRef.doc(existingId).update({
        ...payload,
        'activityHistory': FieldValue.arrayUnion([
          ModuleHistoryEntry(
            action: 'Project updated (${status.label})',
            actorId: actor.uid,
            actorName: actor.name,
            actorRole: actor.role.label,
            note: name.trim(),
            timestamp: DateTime.now(),
          ).toMap(),
        ]),
      });
    } else {
      await _projectsRef.add({
        ...payload,
        'assignedDeveloperIds': const <String>[],
        'activityHistory': [
          ModuleHistoryEntry(
            action: 'Project created (${status.label})',
            actorId: actor.uid,
            actorName: actor.name,
            actorRole: actor.role.label,
            note: name.trim(),
            timestamp: DateTime.now(),
          ).toMap(),
        ],
        'createdBy': actor.uid,
        'createdByName': actor.name,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<void> deleteProject(String id) async {
    await _projectsRef.doc(id).delete();
  }
}

