import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'posttest_assessment_model.dart';

class PosttestAssessmentRepository {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  static DocumentReference<Map<String, dynamic>> _userRef(String uid) =>
      _firestore.collection('users').doc(uid);

  static String _normalized(String? value) => value?.trim() ?? '';

  static Future<PosttestAssessmentSession> loadPendingAssessment(
    String studentId,
  ) async {
    final reviewerId = FirebaseAuth.instance.currentUser?.uid;
    if (reviewerId == null) {
      throw const PosttestAssessmentException(
        'Sesi login berakhir. Silakan masuk kembali.',
      );
    }

    final reviewerSnapshot = await _userRef(reviewerId).get();
    final studentSnapshot = await _userRef(studentId).get();
    final classSettingsSnapshot =
        await _firestore.collection('class_settings').doc('app').get();

    if (!reviewerSnapshot.exists || !studentSnapshot.exists) {
      throw const PosttestAssessmentException(
        'Data penilai atau mahasiswa tidak ditemukan.',
      );
    }

    final reviewer = reviewerSnapshot.data()!;
    final student = studentSnapshot.data()!;
    final reviewerRole = reviewer['role']?.toString() ?? '';
    if (reviewerRole != 'aslab' && reviewerRole != 'dosen') {
      throw const PosttestAssessmentException(
        'Penilaian hanya dapat dilakukan oleh asisten laboratorium atau dosen.',
      );
    }

    final reviewerClassCode = _normalized(reviewer['class_code']?.toString());
    final studentClassCode = _normalized(student['class_code']?.toString());
    final activeClassCode = _normalized(
      classSettingsSnapshot.data()?['active_code']?.toString(),
    );
    final activeClassId = _normalized(
      classSettingsSnapshot.data()?['class_id']?.toString() ?? 'app',
    );
    final reviewerClassId = reviewer['class_id']?.toString() ?? '';
    final studentClassId = student['class_id']?.toString() ?? '';

    if (student['role'] != 'mahasiswa' ||
        reviewerClassCode.isEmpty ||
        reviewerClassCode != studentClassCode ||
        reviewerClassCode != activeClassCode ||
        reviewerClassId.isEmpty ||
        reviewerClassId != studentClassId ||
        reviewerClassId != activeClassId ||
        reviewer['is_aktif'] == false ||
        student['is_aktif'] == false) {
      throw const PosttestAssessmentException(
        'Penilai tidak memiliki akses ke kelas atau mahasiswa ini.',
      );
    }

    if (student['status_posttest'] != 'MENUNGGU PENILAIAN' ||
        student['nilai_posttest'] is num ||
        student['hasil_penilaian_posttest'] is Map) {
      throw const PosttestAssessmentException(
        'Jawaban ini tidak menunggu penilaian atau sudah difinalisasi.',
      );
    }

    final answers = posttestAnswersFrom(student['jawaban_posttest']);
    if (answers.isEmpty) {
      throw const PosttestAssessmentException(
        'Tidak ada jawaban Posttest yang dapat diperiksa.',
      );
    }
    if (answers.any((answer) => !answer.hasStableId) ||
        answers.map((answer) => answer.id).toSet().length != answers.length) {
      throw const PosttestAssessmentException(
        'Jawaban lama tidak memiliki ID soal stabil. Hasil tetap dapat dibaca, '
        'tetapi tidak dapat dinilai ulang dengan aman.',
      );
    }

    return PosttestAssessmentSession(
      studentId: studentSnapshot.id,
      studentName: student['nama']?.toString() ?? '-',
      studentNumber:
          student['npm']?.toString() ?? student['nip']?.toString() ?? '-',
      classId: studentClassId,
      classCode: studentClassCode,
      reviewerId: reviewerId,
      reviewerName: reviewer['nama']?.toString() ?? '-',
      reviewerRole: reviewerRole,
      answers: answers,
    );
  }

  static Future<void> submitStudentAnswers({
    required String studentId,
    required List<Map<String, dynamic>> answers,
    required int durationSeconds,
    int? attemptDurationSeconds,
  }) async {
    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    if (currentUid == null || currentUid != studentId) {
      throw const PosttestAssessmentException(
        'Jawaban hanya dapat dikirim oleh mahasiswa yang sedang login.',
      );
    }
    if (answers.isEmpty) {
      throw const PosttestAssessmentException(
        'Jawaban Posttest tidak boleh kosong.',
      );
    }
    if (durationSeconds < 0) {
      throw const PosttestAssessmentException(
        'Durasi Posttest tidak valid.',
      );
    }

    final parsedAnswers = posttestAnswersFrom(answers);
    if (parsedAnswers.any((answer) =>
            !answer.hasStableId || answer.question.trim().isEmpty) ||
        parsedAnswers.map((answer) => answer.id).toSet().length !=
            parsedAnswers.length) {
      throw const PosttestAssessmentException(
        'Data jawaban Posttest tidak lengkap atau ID soal tidak valid.',
      );
    }

    final studentRef = _userRef(studentId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(studentRef);
      if (!snapshot.exists) {
        throw const PosttestAssessmentException(
          'Profil mahasiswa tidak ditemukan.',
        );
      }

      final student = snapshot.data()!;
      final existingAnswers = student['jawaban_posttest'];
      if (student['role'] != 'mahasiswa' ||
          student['status_posttest'] != 'BELUM DIAMBIL' ||
          existingAnswers is List && existingAnswers.isNotEmpty ||
          student['nilai_posttest'] is num ||
          student['hasil_penilaian_posttest'] is Map) {
        throw const PosttestAssessmentException(
          'Posttest sudah pernah dikumpulkan atau telah difinalisasi.',
        );
      }

      transaction.update(studentRef, {
        'jawaban_posttest': answers,
        'jumlah_soal_posttest': answers.length,
        if (attemptDurationSeconds != null)
          'durasi_ujian_posttest': attemptDurationSeconds,
        'jumlah_soal_ujian_posttest': answers.length,
        'id_soal_posttest': [
          for (final answer in answers)
            if (answer['soal_id']?.toString().trim().isNotEmpty == true)
              answer['soal_id'].toString().trim(),
        ],
        'status_posttest': 'MENUNGGU PENILAIAN',
        'nilai_posttest': null,
        'waktu_posttest': FieldValue.serverTimestamp(),
        'waktu_kirim_posttest': FieldValue.serverTimestamp(),
        'durasi_posttest': durationSeconds,
        'waktu_mulai_posttest': FieldValue.delete(),
      });
    });
  }

  static Future<void> finalizeAssessment({
    required PosttestAssessmentSession session,
    required List<PosttestAnswer> answers,
    required int score,
  }) async {
    if (!isValidPosttestScore(score)) {
      throw const PosttestAssessmentException(
        'Nilai akhir harus berada pada rentang 0–100.',
      );
    }
    if (!canFinalizePosttestAnswers(answers)) {
      throw const PosttestAssessmentException(
        'Tandai setiap soal sebagai sudah diperiksa sebelum mengirim nilai.',
      );
    }

    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    if (currentUid == null || currentUid != session.reviewerId) {
      throw const PosttestAssessmentException(
        'Sesi penilai berubah. Silakan buka kembali halaman pemantauan.',
      );
    }

    final studentRef = _userRef(session.studentId);
    final reviewerRef = _userRef(currentUid);
    final classSettingsRef = _firestore.collection('class_settings').doc('app');

    await _firestore.runTransaction((transaction) async {
      final reviewerSnapshot = await transaction.get(reviewerRef);
      final studentSnapshot = await transaction.get(studentRef);
      final classSettingsSnapshot = await transaction.get(classSettingsRef);

      if (!reviewerSnapshot.exists || !studentSnapshot.exists) {
        throw const PosttestAssessmentException(
          'Data penilai atau mahasiswa tidak ditemukan.',
        );
      }

      final reviewer = reviewerSnapshot.data()!;
      final student = studentSnapshot.data()!;
      final role = reviewer['role']?.toString() ?? '';
      final activeClassCode = _normalized(
        classSettingsSnapshot.data()?['active_code']?.toString(),
      );
      final activeClassId = _normalized(
        classSettingsSnapshot.data()?['class_id']?.toString() ?? 'app',
      );
      final reviewerClassCode = _normalized(reviewer['class_code']?.toString());
      final studentClassCode = _normalized(student['class_code']?.toString());
      final reviewerClassId = _normalized(reviewer['class_id']?.toString());
      final studentClassId = _normalized(student['class_id']?.toString());

      if ((role != 'aslab' && role != 'dosen') ||
          reviewerClassCode.isEmpty ||
          reviewerClassCode != studentClassCode ||
          reviewerClassCode != _normalized(session.classCode) ||
          activeClassCode != studentClassCode ||
          reviewerClassId != activeClassId ||
          reviewerClassId != session.classId ||
          studentClassId != session.classId ||
          student['role'] != 'mahasiswa' ||
          reviewer['is_aktif'] == false ||
          student['is_aktif'] == false) {
        throw const PosttestAssessmentException(
          'Otorisasi kelas berubah. Hasil penilaian tidak dikirim.',
        );
      }

      if (student['status_posttest'] != 'MENUNGGU PENILAIAN' ||
          student['nilai_posttest'] is num ||
          student['hasil_penilaian_posttest'] is Map) {
        throw const PosttestAssessmentException(
          'Penilaian telah dikirim oleh penilai lain atau sudah difinalisasi.',
        );
      }

      final savedAnswers = posttestAnswersFrom(student['jawaban_posttest']);
      final inputById = {for (final answer in answers) answer.id: answer};
      if (savedAnswers.isEmpty ||
          savedAnswers.any((answer) => !answer.hasStableId) ||
          savedAnswers.length != answers.length ||
          savedAnswers.any((answer) => !inputById.containsKey(answer.id))) {
        throw const PosttestAssessmentException(
          'Daftar soal berubah. Muat ulang jawaban sebelum mengirim penilaian.',
        );
      }

      final reviewedAnswers = <Map<String, dynamic>>[];
      for (final savedAnswer in savedAnswers) {
        final reviewedAnswer = inputById[savedAnswer.id]!;
        if (savedAnswer.question != reviewedAnswer.question ||
            savedAnswer.studentAnswer != reviewedAnswer.studentAnswer ||
            !reviewedAnswer.reviewed) {
          throw const PosttestAssessmentException(
            'Jawaban berubah atau ada soal yang belum diperiksa.',
          );
        }
        reviewedAnswers.add(reviewedAnswer.toReviewedMap());
      }

      final feedbackCount = posttestFeedbackCount(answers);
      final reviewedAt = FieldValue.serverTimestamp();
      transaction.update(studentRef, {
        'jawaban_posttest': reviewedAnswers,
        'nilai_posttest': score,
        'status_posttest': 'SELESAI',
        'waktu_penilaian_posttest': reviewedAt,
        'hasil_penilaian_posttest': {
          'final': true,
          'nilai_akhir': score,
          'penilai_uid': currentUid,
          'penilai_nama': reviewer['nama']?.toString() ?? '-',
          'penilai_role': role,
          'jumlah_pertanyaan': answers.length,
          'jumlah_diperiksa': answers.length,
          'jumlah_tanggapan': feedbackCount,
          'waktu_penilaian': reviewedAt,
        },
      });
    });
  }
}
