import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'kuis_posttest_page.dart';
import 'pretest_repository.dart'; // ✅ Import repository
import 'posttest_results_page.dart';

class GerbangPosttestPage extends StatefulWidget {
  const GerbangPosttestPage({super.key});

  @override
  State<GerbangPosttestPage> createState() => _GerbangPosttestPageState();
}

class _GerbangPosttestPageState extends State<GerbangPosttestPage> {
  final Color maroonPrimary = const Color(0xFF6B1D2F);

  @override
  void initState() {
    super.initState();
    PretestRepository.listenStatusUjian();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9F6F6),
      appBar: AppBar(
        title: const Text(
          'Posttest Pembelajaran',
          style: TextStyle(
              color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
        ),
        backgroundColor: maroonPrimary,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
      ),
      body: _buildPosttestState(),
    );
  }

  Widget _buildPosttestState() {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) {
      return _buildScreenBelumLogin();
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Center(
            child: CircularProgressIndicator(color: maroonPrimary),
          );
        }
        if (snapshot.hasError) {
          return _buildStatusMessage(
            icon: Icons.error_outline_rounded,
            title: 'Status Posttest belum dapat dimuat',
            message: 'Gagal memuat data: ${snapshot.error}',
          );
        }
        if (!snapshot.hasData || !snapshot.data!.exists) {
          return _buildStatusMessage(
            icon: Icons.person_off_outlined,
            title: 'Profil mahasiswa tidak ditemukan',
            message: 'Silakan masuk kembali atau hubungi dosen.',
          );
        }

        final data = snapshot.data!.data()!;
        if (data['role'] != 'mahasiswa') {
          return _buildStatusMessage(
            icon: Icons.lock_outline_rounded,
            title: 'Akses Posttest mahasiswa',
            message: 'Halaman ini hanya tersedia untuk akun mahasiswa.',
          );
        }

        final status = data['status_posttest']?.toString() ?? 'BELUM DIAMBIL';
        final score = data['nilai_posttest'];
        if (status == 'SELESAI' && score is num) {
          return _buildScreenSelesai(context, score);
        }

        final rawAnswers = data['jawaban_posttest'];
        final hasSubmittedAnswers = rawAnswers is List && rawAnswers.isNotEmpty;
        if (status == 'MENUNGGU PENILAIAN' || hasSubmittedAnswers) {
          return _buildScreenMenunggu();
        }

        return ValueListenableBuilder<bool>(
          valueListenable: PretestRepository.statusPosttestLive,
          builder: (context, isOpen, child) =>
              isOpen ? _buildScreenSiapMulai(context) : _buildScreenTerkunci(),
        );
      },
    );
  }

  Widget _buildScreenBelumLogin() {
    return _buildStatusMessage(
      icon: Icons.account_circle_outlined,
      title: 'Sesi login berakhir',
      message: 'Silakan masuk kembali untuk melanjutkan Posttest.',
    );
  }

  Widget _buildScreenMenunggu() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.hourglass_top_rounded,
                    size: 48, color: maroonPrimary),
                const SizedBox(height: 16),
                const Text(
                  'Menunggu Penilaian',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Jawaban Posttest berhasil dikumpulkan dan sedang menunggu pemeriksaan oleh asisten laboratorium atau dosen.',
                  textAlign: TextAlign.center,
                  style: TextStyle(height: 1.45, color: Colors.black54),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScreenSelesai(BuildContext context, num score) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.task_alt_rounded, size: 48, color: maroonPrimary),
                const SizedBox(height: 14),
                const Text(
                  'Posttest Selesai',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Nilai Akhir',
                  style: TextStyle(color: Colors.black54),
                ),
                const SizedBox(height: 4),
                Text(
                  score.toString(),
                  style: TextStyle(
                    color: maroonPrimary,
                    fontSize: 42,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Jawaban Anda telah diperiksa oleh penilai.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black54),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: maroonPrimary,
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const PosttestResultsPage(),
                      ),
                    ),
                    icon: const Icon(Icons.assignment_outlined),
                    label: const Text('Lihat Hasil Penilaian'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusMessage({
    required IconData icon,
    required String title,
    required String message,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: maroonPrimary),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
            ),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  Widget _buildScreenTerkunci() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_clock_rounded,
                size: 80, color: maroonPrimary.withValues(alpha: 0.4)),
            const SizedBox(height: 24),
            const Text(
              'Akses Posttest Belum Dibuka',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF333333)),
            ),
            const SizedBox(height: 8),
            const Text(
              'Mohon tunggu! Dosen atau laboran belum mengaktifkan sesi posttest. Harap standby di ruangan Lab.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScreenSiapMulai(BuildContext context) {
    final String userId = FirebaseAuth.instance.currentUser?.uid ?? "";

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.assignment_turned_in_rounded,
                    color: Colors.blue.shade700, size: 40),
              ),
              const SizedBox(height: 16),
              const Text(
                'Sesi Posttest Telah Dibuka!',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 12),
              ValueListenableBuilder<int>(
                valueListenable: PretestRepository.durasiPosttestLive,
                builder: (context, durasi, child) => _buildInfoRow(
                  Icons.timer_rounded,
                  'Durasi Pengerjaan',
                  _formatDurasi(durasi),
                ),
              ),
              const SizedBox(height: 8),
              const SizedBox(height: 24),
              if (userId.isEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.warning_rounded, color: Colors.red.shade700),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Kamu belum login. Silakan login terlebih dahulu.',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        userId.isEmpty ? Colors.grey : maroonPrimary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    elevation: 0,
                  ),
                  onPressed: userId.isEmpty
                      ? null
                      : () {
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  KuisPosttestPage(userId: userId),
                            ),
                          );
                        },
                  child: const Text(
                    'MULAI POSTTEST SEKARANG',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        letterSpacing: 0.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDurasi(int detik) {
    final menit = detik ~/ 60;
    final sisa = detik % 60;
    if (menit == 0) return '$sisa Detik';
    if (sisa == 0) return '$menit Menit';
    return '$menit Menit $sisa Detik';
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 18, color: Colors.grey),
        const SizedBox(width: 12),
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 13)),
        const Spacer(),
        Text(value,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
      ],
    );
  }
}
