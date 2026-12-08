import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'posttest_assessment_model.dart';

const Color _resultsMaroon = Color(0xFF6B1D2F);
const Color _resultsBackground = Color(0xFFF9F6F6);

class PosttestResultsPage extends StatelessWidget {
  const PosttestResultsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) {
      return const _ResultsMessage(
        title: 'Sesi login berakhir',
        message: 'Silakan masuk kembali untuk melihat hasil Posttest.',
      );
    }

    return Scaffold(
      backgroundColor: _resultsBackground,
      appBar: AppBar(
        title: const Text(
          'Hasil Penilaian Posttest',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        backgroundColor: _resultsMaroon,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: _resultsMaroon),
            );
          }
          if (snapshot.hasError) {
            return _ResultsMessage(
              title: 'Hasil belum dapat dimuat',
              message: 'Gagal memuat hasil penilaian: ${snapshot.error}',
            );
          }
          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const _ResultsMessage(
              title: 'Data mahasiswa tidak ditemukan',
              message: 'Silakan hubungi pengelola laboratorium.',
            );
          }

          final data = snapshot.data!.data()!;
          if (data['role'] != 'mahasiswa') {
            return const _ResultsMessage(
              title: 'Akses ditolak',
              message: 'Halaman ini hanya tersedia untuk akun mahasiswa.',
            );
          }

          final score = data['nilai_posttest'];
          if (data['status_posttest'] != 'SELESAI' || score is! num) {
            return const _ResultsMessage(
              title: 'Penilaian belum selesai',
              message:
                  'Hasil akan tersedia setelah penilai mengirim nilai akhir.',
            );
          }

          return _buildResult(context, data, score);
        },
      ),
    );
  }

  Widget _buildResult(
    BuildContext context,
    Map<String, dynamic> data,
    num score,
  ) {
    final answers = posttestAnswersFrom(data['jawaban_posttest']);
    final metadata = data['hasil_penilaian_posttest'] is Map
        ? Map<String, dynamic>.from(data['hasil_penilaian_posttest'] as Map)
        : <String, dynamic>{};
    final assessedAt = posttestAssessmentTime(data);
    final reviewerName = metadata['penilai_nama']?.toString();
    final identity = data['npm']?.toString() ?? data['nip']?.toString() ?? '-';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Posttest Selesai',
                  style: TextStyle(
                    color: _resultsMaroon,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  score.toString(),
                  style: const TextStyle(
                    color: _resultsMaroon,
                    fontSize: 44,
                    fontWeight: FontWeight.w800,
                    height: 1,
                  ),
                ),
                const Text('Nilai akhir dari 100'),
                const SizedBox(height: 16),
                Text(
                  data['nama']?.toString() ?? '-',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text('NIM: $identity'),
                if (assessedAt != null) ...[
                  const SizedBox(height: 8),
                  Text('Waktu penilaian: ${_formatDateTime(assessedAt)}'),
                ],
                if (reviewerName != null && reviewerName.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('Penilai: $reviewerName'),
                ],
                const SizedBox(height: 12),
                const Text(
                  'Jawaban Anda telah diperiksa.',
                  style: TextStyle(color: Colors.black54),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Rincian Jawaban',
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (answers.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Rincian pertanyaan dan jawaban tidak tersimpan pada data penilaian lama.',
              ),
            ),
          )
        else
          for (var index = 0; index < answers.length; index++)
            _AnswerResultCard(
              number: index + 1,
              answer: answers[index],
            ),
      ],
    );
  }

  static String _formatDateTime(DateTime value) {
    String twoDigits(int number) => number.toString().padLeft(2, '0');
    return '${twoDigits(value.day)}/${twoDigits(value.month)}/${value.year} '
        '${twoDigits(value.hour)}:${twoDigits(value.minute)}';
  }
}

class _AnswerResultCard extends StatelessWidget {
  final int number;
  final PosttestAnswer answer;

  const _AnswerResultCard({
    required this.number,
    required this.answer,
  });

  @override
  Widget build(BuildContext context) {
    final feedback = answer.feedback?.trim();

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Soal $number',
              style: const TextStyle(
                color: _resultsMaroon,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            const _SectionLabel(
              icon: Icons.help_outline_rounded,
              label: 'Pertanyaan',
            ),
            const SizedBox(height: 4),
            Text(answer.question.isEmpty ? '-' : answer.question),
            const SizedBox(height: 14),
            const _SectionLabel(
              icon: Icons.person_outline_rounded,
              label: 'Jawaban Anda',
            ),
            const SizedBox(height: 4),
            Text(
              answer.studentAnswer.isEmpty
                  ? '(Tidak dijawab)'
                  : answer.studentAnswer,
            ),
            const SizedBox(height: 14),
            const _SectionLabel(
              icon: Icons.rate_review_outlined,
              label: 'Tanggapan Penilai',
            ),
            const SizedBox(height: 4),
            Text(
              feedback == null || feedback.isEmpty
                  ? 'Tidak ada tanggapan '
                  : feedback,
              style: TextStyle(
                color: feedback == null || feedback.isEmpty
                    ? Colors.black54
                    : Colors.black87,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final IconData icon;
  final String label;

  const _SectionLabel({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: _resultsMaroon, size: 18),
        const SizedBox(width: 7),
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    );
  }
}

class _ResultsMessage extends StatelessWidget {
  final String title;
  final String message;

  const _ResultsMessage({
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _resultsBackground,
      appBar: AppBar(
        title: const Text(
          'Hasil Penilaian Posttest',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        backgroundColor: _resultsMaroon,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.info_outline, color: _resultsMaroon, size: 40),
              const SizedBox(height: 12),
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w700),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(message, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
