import 'package:cloud_firestore/cloud_firestore.dart';

class PosttestAnswer {
  final String id;
  final bool hasStableId;
  final String question;
  final String studentAnswer;
  final String? feedback;
  final bool reviewed;
  final Map<String, dynamic> originalData;

  const PosttestAnswer({
    required this.id,
    required this.hasStableId,
    required this.question,
    required this.studentAnswer,
    required this.feedback,
    required this.reviewed,
    required this.originalData,
  });

  factory PosttestAnswer.fromMap(Map<String, dynamic> data, int index) {
    final id = data['soal_id']?.toString().trim() ?? '';
    final feedback = data['catatan_penilai']?.toString();

    return PosttestAnswer(
      id: id.isEmpty ? 'legacy-$index' : id,
      hasStableId: id.isNotEmpty,
      question: data['pertanyaan']?.toString() ?? '',
      studentAnswer: data['jawaban_mahasiswa']?.toString() ?? '',
      feedback: feedback == null || feedback.trim().isEmpty ? null : feedback,
      reviewed: data['sudah_diperiksa'] == true,
      originalData: Map<String, dynamic>.unmodifiable(data),
    );
  }

  PosttestAnswer copyWith({
    String? feedback,
    bool? reviewed,
  }) {
    return PosttestAnswer(
      id: id,
      hasStableId: hasStableId,
      question: question,
      studentAnswer: studentAnswer,
      feedback: feedback ?? this.feedback,
      reviewed: reviewed ?? this.reviewed,
      originalData: originalData,
    );
  }

  Map<String, dynamic> toReviewedMap() => {
        ...originalData,
        'soal_id': id,
        'pertanyaan': question,
        'jawaban_mahasiswa': studentAnswer,
        'catatan_penilai':
            feedback?.trim().isEmpty ?? true ? null : feedback!.trim(),
        'sudah_diperiksa': reviewed,
      };
}

class PosttestAssessmentSession {
  final String studentId;
  final String studentName;
  final String studentNumber;
  final String classId;
  final String classCode;
  final String reviewerId;
  final String reviewerName;
  final String reviewerRole;
  final List<PosttestAnswer> answers;

  const PosttestAssessmentSession({
    required this.studentId,
    required this.studentName,
    required this.studentNumber,
    required this.classId,
    required this.classCode,
    required this.reviewerId,
    required this.reviewerName,
    required this.reviewerRole,
    required this.answers,
  });
}

class PosttestAssessmentException implements Exception {
  final String message;

  const PosttestAssessmentException(this.message);

  @override
  String toString() => message;
}

List<PosttestAnswer> posttestAnswersFrom(dynamic rawAnswers) {
  if (rawAnswers is! List) return const [];

  return [
    for (var index = 0; index < rawAnswers.length; index++)
      PosttestAnswer.fromMap(
        rawAnswers[index] is Map
            ? Map<String, dynamic>.from(rawAnswers[index] as Map)
            : const <String, dynamic>{},
        index,
      ),
  ];
}

bool isValidPosttestScore(int? score) =>
    score != null && score >= 0 && score <= 100;

bool isValidExamQuestionCount(int? count, int availableCount) =>
    count != null &&
    count > 0 &&
    availableCount >= 0 &&
    count <= availableCount;

bool isValidExamDuration(int? minute, int? second) =>
    minute != null &&
    second != null &&
    minute >= 0 &&
    second >= 0 &&
    second <= 59 &&
    (minute * 60 + second) > 0;

bool canFinalizePosttestAnswers(List<PosttestAnswer> answers) {
  if (answers.isEmpty || answers.any((answer) => !answer.hasStableId)) {
    return false;
  }

  final ids = answers.map((answer) => answer.id).toSet();
  return ids.length == answers.length &&
      answers.every((answer) => answer.reviewed);
}

int posttestFeedbackCount(List<PosttestAnswer> answers) => answers
    .where((answer) => answer.feedback?.trim().isNotEmpty ?? false)
    .length;

DateTime? posttestAssessmentTime(Map<String, dynamic> data) {
  final timestamp = data['waktu_penilaian_posttest'];
  if (timestamp is Timestamp) return timestamp.toDate();
  if (timestamp is DateTime) return timestamp;
  return null;
}
