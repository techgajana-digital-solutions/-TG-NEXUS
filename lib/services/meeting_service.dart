import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tg_nexus/core/constants/roles.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/meeting_model.dart';

class MeetingServiceException implements Exception {
  const MeetingServiceException(this.message);
  final String message;

  @override
  String toString() => message;
}

class MeetingService {
  MeetingService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _ref =>
      _firestore.collection('meetings');

  Stream<List<MeetingRecord>> watchMeetings(AppUser user) {
    final Stream<QuerySnapshot<Map<String, dynamic>>> stream;
    if (user.role == UserRole.admin) {
      stream = _ref.snapshots();
    } else if (user.role == UserRole.bdm ||
        user.role == UserRole.salesPerson) {
      stream = _ref
          .where(
            Filter.or(
              Filter('ownerId', isEqualTo: user.uid),
              Filter('ownerRole', isEqualTo: UserRole.salesPerson.key),
            ),
          )
          .snapshots();
    } else if (user.role == UserRole.projectManager) {
      stream = _ref
          .where(
            Filter.or(
              Filter('ownerId', isEqualTo: user.uid),
              Filter('ownerRole', isEqualTo: UserRole.projectManager.key),
              Filter('ownerRole', isEqualTo: UserRole.developer.key),
            ),
          )
          .snapshots();
    } else if (user.role == UserRole.developer) {
      stream = _ref
          .where(
            Filter.or(
              Filter('ownerId', isEqualTo: user.uid),
              Filter('ownerRole', isEqualTo: UserRole.projectManager.key),
            ),
          )
          .snapshots();
    } else if (user.role == UserRole.mediaManager) {
      stream = _ref
          .where(
            Filter.or(
              Filter('ownerId', isEqualTo: user.uid),
              Filter('ownerRole', isEqualTo: UserRole.mediaManager.key),
              Filter('ownerRole', isEqualTo: UserRole.mediaTeamMember.key),
            ),
          )
          .snapshots();
    } else if (user.role == UserRole.mediaTeamMember) {
      stream = _ref
          .where(
            Filter.or(
              Filter('ownerId', isEqualTo: user.uid),
              Filter('ownerRole', isEqualTo: UserRole.mediaManager.key),
            ),
          )
          .snapshots();
    } else {
      stream = _ref.where('ownerId', isEqualTo: user.uid).snapshots();
    }

    return stream.map((s) {
      final list = s.docs.map(MeetingRecord.fromFirestore).toList();
      list.sort((a, b) => a.dateTime.compareTo(b.dateTime));
      return list;
    });
  }

  Future<void> addMeeting({
    required String title,
    required String description,
    required DateTime dateTime,
    required int durationMinutes,
    required String location,
    required String participants,
    required MeetingStatus status,
    required AppUser owner,
    String? relatedLeadName,
    String? projectId,
    String? projectName,
  }) async {
    if (title.trim().isEmpty) {
      throw const MeetingServiceException('Meeting title is required.');
    }

    await _ref.add({
      'title': title.trim(),
      'description': description.trim(),
      'dateTime': Timestamp.fromDate(dateTime),
      'durationMinutes': durationMinutes,
      'location': location.trim(),
      'participants': participants.trim(),
      'status': status.key,
      'ownerId': owner.uid,
      'ownerName': owner.name,
      'ownerRole': owner.role.key,
      'relatedLeadName': relatedLeadName?.trim(),
      'projectId': projectId,
      'projectName': projectName?.trim(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateMeeting({
    required String id,
    required String title,
    required String description,
    required DateTime dateTime,
    required int durationMinutes,
    required String location,
    required String participants,
    required MeetingStatus status,
    String? relatedLeadName,
    String? projectId,
    String? projectName,
  }) async {
    if (title.trim().isEmpty) {
      throw const MeetingServiceException('Meeting title is required.');
    }

    await _ref.doc(id).update({
      'title': title.trim(),
      'description': description.trim(),
      'dateTime': Timestamp.fromDate(dateTime),
      'durationMinutes': durationMinutes,
      'location': location.trim(),
      'participants': participants.trim(),
      'status': status.key,
      'relatedLeadName': relatedLeadName?.trim(),
      'projectId': projectId,
      'projectName': projectName?.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteMeeting(String id) async {
    await _ref.doc(id).delete();
  }
}
