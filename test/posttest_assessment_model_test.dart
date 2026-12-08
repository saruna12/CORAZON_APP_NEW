import 'package:flutter_test/flutter_test.dart';

import 'package:corazon_clean/posttest_assessment_model.dart';

void main() {
  group('Posttest assessment validation', () {
    test('validates positive question counts against the actual bank', () {
      expect(isValidExamQuestionCount(1, 15), isTrue);
      expect(isValidExamQuestionCount(3, 15), isTrue);
      expect(isValidExamQuestionCount(5, 15), isTrue);
      expect(isValidExamQuestionCount(10, 15), isTrue);
      expect(isValidExamQuestionCount(15, 15), isTrue);
      expect(isValidExamQuestionCount(null, 15), isFalse);
      expect(isValidExamQuestionCount(0, 15), isFalse);
      expect(isValidExamQuestionCount(-1, 15), isFalse);
      expect(isValidExamQuestionCount(16, 15), isFalse);
      expect(isValidExamQuestionCount(1, 0), isFalse);
    });

    test('validates exam durations in minutes and seconds', () {
      expect(isValidExamDuration(0, 30), isTrue);
      expect(isValidExamDuration(3, 0), isTrue);
      expect(isValidExamDuration(2, 30), isTrue);
      expect(isValidExamDuration(10, 0), isTrue);
      expect(isValidExamDuration(0, 0), isFalse);
      expect(isValidExamDuration(-1, 30), isFalse);
      expect(isValidExamDuration(1, 60), isFalse);
      expect(isValidExamDuration(null, 30), isFalse);
    });

    test('accepts 0 and 100 as final scores', () {
      expect(isValidPosttestScore(0), isTrue);
      expect(isValidPosttestScore(100), isTrue);
    });

    test('rejects scores outside 0–100 and missing scores', () {
      expect(isValidPosttestScore(null), isFalse);
      expect(isValidPosttestScore(-1), isFalse);
      expect(isValidPosttestScore(101), isFalse);
    });

    test('requires an explicit reviewed state for every stable question ID',
        () {
      final answers = posttestAnswersFrom([
        {
          'soal_id': 'question-a',
          'pertanyaan': 'Pertanyaan A',
          'jawaban_mahasiswa': 'Jawaban A',
        },
        {
          'soal_id': 'question-b',
          'pertanyaan': 'Pertanyaan B',
          'jawaban_mahasiswa': 'Jawaban B',
        },
      ]);

      expect(canFinalizePosttestAnswers(answers), isFalse);
      expect(
        canFinalizePosttestAnswers([
          answers[0].copyWith(reviewed: true),
          answers[1].copyWith(reviewed: true, feedback: ''),
        ]),
        isTrue,
      );
    });

    test('does not count empty feedback or treat missing legacy IDs as stable',
        () {
      final answers = posttestAnswersFrom([
        {
          'soal_id': 'question-a',
          'pertanyaan': 'Pertanyaan A',
          'jawaban_mahasiswa': 'Jawaban A',
          'catatan_penilai': '   ',
          'sudah_diperiksa': true,
        },
        {
          'pertanyaan': 'Pertanyaan lama',
          'jawaban_mahasiswa': 'Jawaban lama',
          'catatan_penilai': 'Catatan',
          'sudah_diperiksa': true,
        },
      ]);

      expect(answers[1].hasStableId, isFalse);
      expect(canFinalizePosttestAnswers(answers), isFalse);
      expect(posttestFeedbackCount(answers), 1);
    });

    test('rejects duplicate stable question IDs', () {
      final answers = posttestAnswersFrom([
        {
          'soal_id': 'duplicate',
          'pertanyaan': 'Pertanyaan A',
          'jawaban_mahasiswa': 'Jawaban A',
          'sudah_diperiksa': true,
        },
        {
          'soal_id': 'duplicate',
          'pertanyaan': 'Pertanyaan B',
          'jawaban_mahasiswa': 'Jawaban B',
          'sudah_diperiksa': true,
        },
      ]);

      expect(canFinalizePosttestAnswers(answers), isFalse);
    });

    test('preserves malformed entries as unreviewable instead of dropping them',
        () {
      final answers = posttestAnswersFrom([
        {
          'soal_id': 'question-a',
          'pertanyaan': 'Pertanyaan A',
          'jawaban_mahasiswa': 'Jawaban A',
          'sudah_diperiksa': true,
        },
        'malformed answer',
      ]);

      expect(answers, hasLength(2));
      expect(canFinalizePosttestAnswers(answers), isFalse);
    });

    test('preserves stable question order and original answer content', () {
      final answers = posttestAnswersFrom([
        {
          'soal_id': 'randomized-2',
          'pertanyaan': 'Pertanyaan dari sesi',
          'jawaban_mahasiswa': 'Jawaban asli',
        },
      ]);

      final reviewed = answers.single
          .copyWith(feedback: 'Penjelasan', reviewed: true)
          .toReviewedMap();

      expect(reviewed['soal_id'], 'randomized-2');
      expect(reviewed['pertanyaan'], 'Pertanyaan dari sesi');
      expect(reviewed['jawaban_mahasiswa'], 'Jawaban asli');
      expect(reviewed['catatan_penilai'], 'Penjelasan');
      expect(reviewed['sudah_diperiksa'], isTrue);
    });
  });
}
