import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../posttest_review_page.dart';
import '../posttest_results_page.dart';

const Color _posttestMaroon = Color(0xFF6B1D2F);

class HasilPretestPage extends StatefulWidget {
  final bool isDosen;
  const HasilPretestPage({super.key, this.isDosen = false});

  @override
  State<HasilPretestPage> createState() => _HasilPretestPageState();
}

class _HasilPretestPageState extends State<HasilPretestPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  final Color maroonPrimary = const Color(0xFF6B1D2F);
  final Stream<DocumentSnapshot> _classSettingsStream = FirebaseFirestore
      .instance
      .collection('class_settings')
      .doc('app')
      .snapshots();
  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _bukaPemeriksaanPosttest(String studentId) async {
    final submitted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PosttestReviewPage(studentId: studentId),
      ),
    );
    if (submitted == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Hasil Penilaian Berhasil Dikirim')),
      );
    }
  }

  void _bukaHasilPosttest() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const PosttestResultsPage(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9F6F6),
      appBar: AppBar(
        title: Text(
          widget.isDosen ? 'Pantau Perkembangan Mahasiswa' : 'Grafik Skor Kamu',
          style: const TextStyle(
              color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
        ),
        backgroundColor: maroonPrimary,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
      ),
      body: widget.isDosen
          ? _buildTampilanDosen(context)
          : _buildTampilanMahasiswa(context),
    );
  }

  // ============================================================
  // 👥 TAMPILAN DOSEN: TABEL REKAP SEMUA MAHASISWA (REAL-TIME)
  // ============================================================
  Widget _buildTampilanDosen(BuildContext context) {
    return StreamBuilder<DocumentSnapshot>(
      stream: _classSettingsStream,
      builder: (context, classSettingsSnapshot) {
        final activeClassCode = classSettingsSnapshot.data?.data() is Map
            ? ((classSettingsSnapshot.data!.data()
                        as Map<String, dynamic>)['active_code']
                    ?.toString()
                    .trim() ??
                '')
            : '';
        final activeClassId = classSettingsSnapshot.data?.data() is Map
            ? ((classSettingsSnapshot.data!.data()
                        as Map<String, dynamic>)['class_id']
                    ?.toString()
                    .trim() ??
                'app')
            : '';

        final usersStream = activeClassCode.isEmpty || activeClassId.isEmpty
            ? const Stream<QuerySnapshot<Map<String, dynamic>>>.empty()
            : FirebaseFirestore.instance
                .collection('users')
                .where('role', isEqualTo: 'mahasiswa')
                .where('class_id', isEqualTo: activeClassId)
                .where('class_code', isEqualTo: activeClassCode)
                .snapshots();

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: usersStream,
          builder: (context, snapshot) {
            // Loading
            if (classSettingsSnapshot.connectionState ==
                    ConnectionState.waiting ||
                snapshot.connectionState == ConnectionState.waiting) {
              return Center(
                child: CircularProgressIndicator(color: maroonPrimary),
              );
            }

            // Error
            if (snapshot.hasError) {
              debugPrint('Gagal memuat hasil Pretest: ${snapshot.error}');
              return const Center(
                child: Text('Hasil Pretest belum dapat dimuat.'),
              );
            }

            final docs = (snapshot.data?.docs ?? []).where((doc) {
              final data = doc.data();
              final classCode = data['class_code']?.toString().trim();
              final classId = data['class_id']?.toString().trim();
              return activeClassCode.isNotEmpty &&
                  activeClassId.isNotEmpty &&
                  classCode == activeClassCode &&
                  classId == activeClassId &&
                  data['is_aktif'] != false;
            }).toList();
            final query = _searchQuery.trim().toLowerCase();
            final filteredDocs = docs.where((doc) {
              if (query.isEmpty) return true;
              final data = doc.data();
              final searchableText = [
                data['nama'],
                data['npm'],
                data['email'],
              ]
                  .where((value) => value != null)
                  .map((value) => value.toString())
                  .join(' ')
                  .toLowerCase();
              return searchableText.contains(query);
            }).toList();

            if (docs.isEmpty) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.people_outline,
                        size: 60, color: Colors.grey.shade400),
                    const SizedBox(height: 16),
                    const Text('Belum ada data mahasiswa di kelas aktif.',
                        style: TextStyle(color: Colors.grey, fontSize: 14)),
                  ],
                ),
              );
            }

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (value) => setState(() => _searchQuery = value),
                    decoration: InputDecoration(
                      hintText: 'Cari nama, NPM, atau email mahasiswa',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _searchQuery.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Hapus pencarian',
                              icon: const Icon(Icons.clear_rounded),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            ),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade200),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade200),
                      ),
                    ),
                  ),
                ),
                if (filteredDocs.isEmpty)
                  const Expanded(
                    child: Center(
                      child: Text(
                          'Tidak ada mahasiswa yang cocok dengan pencarian.'),
                    ),
                  )
                else
                  Expanded(child: _buildResponsiveStudentList(filteredDocs)),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildResponsiveStudentList(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> students,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 680) {
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            itemCount: students.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) =>
                _buildStudentCard(students[index], index),
          );
        }

        return Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: maroonPrimary,
              child: const Row(
                children: [
                  SizedBox(
                    width: 36,
                    child: Text('No',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12)),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text('Nama, NIM & Email',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12)),
                  ),
                  SizedBox(
                    width: 72,
                    child: Text('Pretest',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12)),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text('Posttest',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12)),
                  ),
                  SizedBox(
                    width: 82,
                    child: Text('Status',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: students.length,
                itemBuilder: (context, index) =>
                    _buildDesktopStudentRow(students[index], index),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDesktopStudentRow(
    QueryDocumentSnapshot<Map<String, dynamic>> student,
    int index,
  ) {
    final data = student.data();
    final pretestScore = data['nilai_pretest'];
    final pretestComplete =
        data['status_pretest'] == 'SELESAI' && pretestScore is num;
    final posttestScore = data['nilai_posttest'];
    final posttestComplete =
        data['status_posttest'] == 'SELESAI' && posttestScore is num;
    final complete = pretestComplete && posttestComplete;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: index.isEven ? Colors.white : const Color(0xFFFAF7F7),
        border: Border(bottom: BorderSide(color: Colors.grey.shade100)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: Text(
              '${index + 1}',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ),
          Expanded(
            flex: 3,
            child: _StudentIdentity(data: data),
          ),
          SizedBox(
            width: 72,
            child: _ScoreLabel(
              label: pretestComplete ? pretestScore.toString() : '—',
              color: pretestComplete ? Colors.blue.shade700 : Colors.grey,
            ),
          ),
          Expanded(
            flex: 2,
            child: _buildPosttestCell(student.id, data, compact: true),
          ),
          SizedBox(
            width: 82,
            child: _OverallStatus(complete: complete),
          ),
        ],
      ),
    );
  }

  Widget _buildStudentCard(
    QueryDocumentSnapshot<Map<String, dynamic>> student,
    int index,
  ) {
    final data = student.data();
    final pretestScore = data['nilai_pretest'];
    final pretestComplete =
        data['status_pretest'] == 'SELESAI' && pretestScore is num;
    final posttestScore = data['nilai_posttest'];
    final posttestComplete =
        data['status_posttest'] == 'SELESAI' && posttestScore is num;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _StudentIdentity(data: data)),
                const SizedBox(width: 8),
                _OverallStatus(complete: pretestComplete && posttestComplete),
              ],
            ),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(
                  child: _ScoreLabel(
                    label: pretestComplete ? pretestScore.toString() : '—',
                    color: pretestComplete ? Colors.blue.shade700 : Colors.grey,
                    title: 'Pretest',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    children: [
                      const Text(
                        'Posttest',
                        style: TextStyle(
                          color: Colors.black54,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _buildPosttestCell(student.id, data, compact: true),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPosttestCell(
    String studentId,
    Map<String, dynamic> data, {
    required bool compact,
  }) {
    final status = data['status_posttest']?.toString() ?? 'BELUM DIAMBIL';
    final score = data['nilai_posttest'];
    if (status == 'SELESAI' && score is num) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ScoreLabel(
            label: score.toString(),
            color: Colors.green.shade700,
            title: compact ? null : 'Nilai Posttest',
          ),
          const SizedBox(height: 3),
          const Text(
            'SELESAI',
            style: TextStyle(
              color: _posttestMaroon,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      );
    }

    final rawAnswers = data['jawaban_posttest'];
    final hasAnswers = rawAnswers is List && rawAnswers.isNotEmpty;
    if (!hasAnswers) {
      return const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '—',
            style: TextStyle(
              color: Colors.black54,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: 3),
          Text(
            'PROSES',
            style: TextStyle(
              color: Colors.black54,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );
    }

    if (status != 'MENUNGGU PENILAIAN' || score is num) {
      return const Text(
        'PERIKSA DATA',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: _posttestMaroon,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'MENUNGGU PENILAIAN',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _posttestMaroon,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: compact ? double.infinity : null,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: _posttestMaroon,
              foregroundColor: Colors.white,
              minimumSize: const Size(44, 42),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () => _bukaPemeriksaanPosttest(studentId),
            icon: const Icon(Icons.assignment_outlined, size: 17),
            label: const Text(
              'Nilai Jawaban',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // 🎓 TAMPILAN MAHASISWA: GRAFIK PERSONAL (REAL-TIME)
  // ============================================================
  Widget _buildTampilanMahasiswa(BuildContext context) {
    final String userId = FirebaseAuth.instance.currentUser?.uid ?? "";

    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .snapshots(),
      builder: (context, snapshot) {
        num nilaiPretest = 0;
        num nilaiPosttest = 0;
        String statusPre = 'BELUM DIAMBIL';
        String statusPost = 'BELUM DIAMBIL';
        Map<String, dynamic>? userData;

        if (snapshot.hasData && snapshot.data!.exists) {
          userData = snapshot.data!.data() as Map<String, dynamic>;
          nilaiPretest = (userData['nilai_pretest'] as num?) ?? 0;
          nilaiPosttest = (userData['nilai_posttest'] as num?) ?? 0;
          statusPre = userData['status_pretest'] ?? 'BELUM DIAMBIL';
          statusPost = userData['status_posttest'] ?? 'BELUM DIAMBIL';
        }

        final pretestFinal =
            statusPre == 'SELESAI' && userData?['nilai_pretest'] is num;
        final posttestFinal =
            statusPost == 'SELESAI' && userData?['nilai_posttest'] is num;
        bool sudahKeduanya = pretestFinal && posttestFinal;
        num selisih = nilaiPosttest - nilaiPretest;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Grafik Perkembangan Belajar',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),

              // Grafik Bar
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Column(
                      children: [
                        Text('${pretestFinal ? nilaiPretest : '-'}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.blue)),
                        const SizedBox(height: 8),
                        Container(
                          width: 45,
                          height: !pretestFinal
                              ? 10
                              : (nilaiPretest * 2).toDouble(),
                          decoration: BoxDecoration(
                            color: !pretestFinal
                                ? Colors.grey.shade300
                                : Colors.blue.shade400,
                            borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(8)),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text('Pre-Test',
                            style: TextStyle(
                                fontWeight: FontWeight.w500, fontSize: 12)),
                        Text(statusPre,
                            style: TextStyle(
                                fontSize: 10,
                                color:
                                    pretestFinal ? Colors.green : Colors.grey)),
                      ],
                    ),
                    Column(
                      children: [
                        Text('${posttestFinal ? nilaiPosttest : '-'}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.green)),
                        const SizedBox(height: 8),
                        Container(
                          width: 45,
                          height: !posttestFinal
                              ? 10
                              : (nilaiPosttest * 2).toDouble(),
                          decoration: BoxDecoration(
                            color: !posttestFinal
                                ? Colors.grey.shade300
                                : Colors.green.shade400,
                            borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(8)),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text('Post-Test',
                            style: TextStyle(
                                fontWeight: FontWeight.w500, fontSize: 12)),
                        Text(statusPost,
                            style: TextStyle(
                                fontSize: 10,
                                color: posttestFinal
                                    ? Colors.green
                                    : Colors.grey)),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              if (posttestFinal)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: maroonPrimary,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.assignment_outlined),
                    label: const Text('Lihat Hasil Penilaian'),
                    onPressed: _bukaHasilPosttest,
                  ),
                ),

              const SizedBox(height: 24),

              // Info perkembangan
              if (sudahKeduanya)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: selisih >= 0
                        ? Colors.green.shade50
                        : Colors.red.shade50,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        selisih >= 0
                            ? Icons.trending_up_rounded
                            : Icons.trending_down_rounded,
                        color: selisih >= 0 ? Colors.green : Colors.red,
                        size: 28,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          selisih >= 0
                              ? 'Nilai kamu meningkat sebesar $selisih poin setelah posttest!'
                              : 'Nilai kamu turun ${selisih.abs()} poin. Tetap semangat belajar!',
                          style: TextStyle(
                              color: selisih >= 0
                                  ? Colors.green.shade900
                                  : Colors.red.shade900,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              height: 1.4),
                        ),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline_rounded,
                          color: Colors.amber.shade800, size: 28),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          statusPre == 'BELUM DIAMBIL'
                              ? 'Kamu belum mengambil pretest maupun posttest.'
                              : 'Kamu sudah mengambil pretest. Segera kerjakan posttest!',
                          style: TextStyle(
                              color: Colors.amber.shade900,
                              fontSize: 13,
                              fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _StudentIdentity extends StatelessWidget {
  final Map<String, dynamic> data;

  const _StudentIdentity({required this.data});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          data['nama']?.toString() ?? '-',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        const SizedBox(height: 3),
        Text(
          'NIM: ${data['npm']?.toString() ?? '-'}',
          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
        ),
        Text(
          data['email']?.toString() ?? '-',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10, color: Colors.grey.shade500),
        ),
      ],
    );
  }
}

class _ScoreLabel extends StatelessWidget {
  final String label;
  final Color color;
  final String? title;

  const _ScoreLabel({
    required this.label,
    required this.color,
    this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title != null) ...[
          Text(
            title!,
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 5),
        ],
        Container(
          constraints: const BoxConstraints(minWidth: 42, minHeight: 34),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _OverallStatus extends StatelessWidget {
  final bool complete;

  const _OverallStatus({required this.complete});

  @override
  Widget build(BuildContext context) {
    final color = complete ? Colors.green : Colors.orange;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        complete ? 'SELESAI' : 'PROSES',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
