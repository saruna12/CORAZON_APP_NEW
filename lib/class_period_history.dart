import 'package:cloud_firestore/cloud_firestore.dart';

DateTime? classPeriodStartedAt(Map<String, dynamic> profile) {
  final value = profile['periode_mulai'];
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  return null;
}

DateTime? historyRecordedAt(Map<String, dynamic> record) {
  final value = record['tanggal'];
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  return null;
}

bool isHistoryInPeriod(
  Map<String, dynamic> record, {
  DateTime? startsAt,
  DateTime? endsAt,
  bool includeUndated = false,
}) {
  final recordedAt = historyRecordedAt(record);
  if (startsAt != null &&
      (recordedAt == null && !includeUndated ||
          recordedAt != null && recordedAt.isBefore(startsAt))) {
    return false;
  }
  if (endsAt != null && recordedAt != null && !recordedAt.isBefore(endsAt)) {
    return false;
  }
  return true;
}
