import 'package:cloud_firestore/cloud_firestore.dart';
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

  Stream<List<MeetingRecord>> watchMeetings(String ownerId) {
    return _ref
        .where('ownerId', isEqualTo: ownerId)
        .orderBy('dateTime')
        .snapshots()
        .map((s) => s.docs.map(MeetingRecord.fromFirestore).toList());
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
      'relatedLeadName': relatedLeadName?.trim(),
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
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteMeeting(String id) async {
    await _ref.doc(id).delete();
  }
}
