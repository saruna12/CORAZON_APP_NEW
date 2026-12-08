import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../sign_in.dart';
import '../pretest_repository.dart'; // Jalur ke repository
import '../active_class_access.dart';
import 'modul_page.dart';
import 'bank_soal_page.dart';
import 'hasil_pretest_page.dart';
import 'user_management_page.dart';
import 'mahasiswa_belum_ujian_page.dart';
import 'dashboard_profile_header.dart';

class DosenBerandaPage extends StatefulWidget {
  const DosenBerandaPage({super.key});

  @override
  State<DosenBerandaPage> createState() => _DosenBerandaPageState();
}

class _DosenBerandaPageState extends State<DosenBerandaPage> {
  final Color maroonPrimary = const Color(0xFF6B1D2F);

  bool _checkingAuthorization = true;
  bool _isAuthorized = false;
  bool _sessionExpired = false;
  Map<String, dynamic>? _profile;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
      _profileSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
      _settingsSubscription;
  String _dosenNama = 'Pengguna';
  String _dosenNIP = 'NIP/NIM Tidak Terbaca';
  // ✅ Simpan role aktual (aslab / dosen) supaya UI bisa menyesuaikan,
  // terutama untuk menyembunyikan menu yang khusus dosen.
  String _role = 'aslab';

  final Stream<DocumentSnapshot<Map<String, dynamic>>> _classSettingsStream =
      FirebaseFirestore.instance
          .collection('class_settings')
          .doc('app')
          .snapshots();

  @override
  void initState() {
    super.initState();
    _checkAuthorization();
    PretestRepository.listenStatusUjian();
  }

  Future<void> _checkAuthorization() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        _redirectToSignIn();
        return;
      }

      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final settingsSnapshot = await FirebaseFirestore.instance
          .collection('class_settings')
          .doc('app')
          .get();
      final profile = snapshot.data();
      final settings = settingsSnapshot.data();
      final role = profile?['role']?.toString() ?? '';
      if (profile == null ||
          !hasActiveDashboardAccess(profile, settings) ||
          (role != 'aslab' && role != 'dosen')) {
        await _expireSession();
        return;
      }
      _profile = profile;

      // Ambil nama dan nomor identitas pengguna (aslab atau dosen).
      _dosenNama = profile['nama']?.toString() ?? 'Pengguna';
      _dosenNIP = _readIdentityNumber(profile);
      _listenSession(user.uid);

      if (mounted) {
        setState(() {
          _role = role; // simpan role aktual untuk gating menu di UI
          _isAuthorized = true;
          _checkingAuthorization = false;
        });
      }
    } catch (e, stackTrace) {
      debugPrint('Gagal memverifikasi akses pengelola: $e\n$stackTrace');
      if (mounted) {
        setState(() {
          _checkingAuthorization = false;
          _isAuthorized = false;
        });
      }
      await FirebaseAuth.instance.signOut();
      _redirectToSignIn();
    }
  }

  void _listenSession(String uid) {
    _profileSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .snapshots()
        .listen((snapshot) {
      final profile = snapshot.data();
      final role = profile?['role']?.toString() ?? '';
      final settings = _profile;
      if (profile == null ||
          (role != 'aslab' && role != 'dosen') ||
          profile['is_aktif'] == false ||
          role == 'aslab' &&
              (profile['class_id'] != settings?['class_id'] ||
                  profile['class_code'] != settings?['class_code'])) {
        _expireSession();
        return;
      }
      _profile = profile;
      if (mounted) {
        setState(() {
          _role = role;
          _dosenNama = profile['nama']?.toString() ?? 'Pengguna';
          _dosenNIP = _readIdentityNumber(profile);
        });
      }
    }, onError: (error) {
      debugPrint('Gagal memantau akun pengelola: $error');
    });

    _settingsSubscription = FirebaseFirestore.instance
        .collection('class_settings')
        .doc('app')
        .snapshots()
        .listen((snapshot) {
      final profile = _profile;
      if (profile == null ||
          !hasActiveDashboardAccess(profile, snapshot.data())) {
        _expireSession();
      }
    }, onError: (error) {
      debugPrint('Gagal memantau kelas aktif: $error');
    });
  }

  Future<void> _expireSession() async {
    if (_sessionExpired) return;
    _sessionExpired = true;
    await FirebaseAuth.instance.signOut();
    _redirectToSignIn();
  }

  String _readIdentityNumber(Map<String, dynamic> data) {
    const identityFields = ['mpm', 'MPM', 'nip', 'NIP', 'npm', 'NPM'];
    for (final field in identityFields) {
      final value = data[field]?.toString().trim();
      if (value != null && value.isNotEmpty) return value;
    }
    return 'NIP/NIM Tidak Terbaca';
  }

  void _redirectToSignIn() {
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SignInPage()),
      (route) => false,
    );
  }

  @override
  void dispose() {
    _profileSubscription?.cancel();
    _settingsSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingAuthorization) {
      return const Scaffold(
        backgroundColor: Color(0xFFF9F6F6),
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (!_isAuthorized) {
      return const Scaffold(
        backgroundColor: Color(0xFFF9F6F6),
        body: Center(
            child: Text('Akses tidak diizinkan. Mengarahkan ke login...')),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF9F6F6),
      body: SafeArea(
        child: Column(
          children: [
            // 1. HEADER UTAMA + LOG OUT
            DashboardProfileHeader(
              name: _dosenNama,
              identity: _dosenNIP,
              categoryLabel: 'Pengelola Laboratorium',
              categoryIcon: Icons.verified_user_rounded,
              onLogout: () async {
                await FirebaseAuth.instance.signOut();
                if (!mounted) return;
                _redirectToSignIn();
              },
            ),

            // AREA KONTEN UTAMA
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. RINGKASAN CEPAT
                    const Text(
                      'RINGKASAN',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey,
                          letterSpacing: 1.0),
                    ),
                    const SizedBox(height: 12),
                    _buildRingkasanCepat(),

                    const SizedBox(height: 24),

                    // 2. KONTROL AKSES SESI UJIAN (Pretest + Posttest digabung)
                    const Text(
                      'KONTROL AKSES SESI UJIAN',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey,
                          letterSpacing: 1.0),
                    ),
                    const SizedBox(height: 12),
                    _buildKontrolSesiGabungan(),

                    const SizedBox(height: 24),

                    // 3. KONTEN PEMBELAJARAN (kelola modul & bank soal)
                    const Text(
                      'KONTEN PEMBELAJARAN',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey,
                          letterSpacing: 1.0),
                    ),
                    const SizedBox(height: 16),

                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isCompact = constraints.maxWidth < 360;
                        return GridView.count(
                          crossAxisCount: isCompact ? 1 : 2,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: isCompact ? 2.4 : 1.25,
                          children: [
                            _buildGridMenu(
                              context: context,
                              title: 'Kelola Modul\nPembelajaran',
                              subtitle: 'Upload materi PDF',
                              icon: Icons.menu_book_rounded,
                              iconColor: const Color(0xFF4A90E2),
                              targetPage: const ModulPage(),
                            ),
                            _buildGridMenu(
                              context: context,
                              title: 'Bank Soal\nTerpadu',
                              subtitle: 'Kelola pre/post test',
                              icon: Icons.quiz_rounded,
                              iconColor: const Color(0xFFF5A623),
                              targetPage: const BankSoalPage(),
                            ),
                          ],
                        );
                      },
                    ),

                    const SizedBox(height: 16),

                    // 4. PEMANTAUAN (dinaikkan, paling sering dicek dosen)
                    const Text(
                      'PEMANTAUAN',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey,
                          letterSpacing: 1.0),
                    ),
                    const SizedBox(height: 12),
                    _buildFullWidthMenu(
                      context: context,
                      title: 'Pantau Perkembangan & Hasil Ujian',
                      subtitle: 'Rekap skor & status pengerjaan mahasiswa',
                      icon: Icons.analytics_rounded,
                      iconColor: const Color(0xFF2ECC71),
                      targetPage: const HasilPretestPage(isDosen: true),
                    ),

                    const SizedBox(height: 16),

                    // 5. MANAJEMEN PENGGUNA — HANYA untuk dosen.
                    // Aslab TIDAK diberi menu ini sama sekali (bukan cuma
                    // disembunyikan secara visual, tapi tidak dirender).
                    if (_role == 'dosen') ...[
                      const Text(
                        'ADMINISTRASI',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                            letterSpacing: 1.0),
                      ),
                      const SizedBox(height: 12),
                      _buildFullWidthMenu(
                        context: context,
                        title: 'Manajemen Pengguna',
                        subtitle: 'Ubah role / hapus user',
                        icon: Icons.supervised_user_circle_rounded,
                        iconColor:
                            const Color(0xFF801A24), // maroon, warna khas app
                        targetPage: const UserManagementPage(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Ringkasan cepat: statistik mahasiswa dan jumlah akun berdasarkan role.
  Widget _buildRingkasanCepat() {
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
            int total = 0;
            int selesaiPretest = 0;
            int selesaiPosttest = 0;

            if (snapshot.hasData) {
              for (final doc in snapshot.data!.docs) {
                final data = doc.data();
                final role = data['role']?.toString().toLowerCase();
                // Hanya akun mahasiswa aktif yang masuk seluruh statistik.
                if (role != 'mahasiswa' || data['is_aktif'] == false) continue;
                final classCode = data['class_code']?.toString().trim();
                final classId = data['class_id']?.toString().trim();
                if (activeClassCode.isEmpty ||
                    activeClassId.isEmpty ||
                    classCode != activeClassCode ||
                    classId != activeClassId) {
                  continue;
                }

                total++;

                final statusPre = data['status_pretest'] ?? 'BELUM DIAMBIL';
                final statusPost = data['status_posttest'] ?? 'BELUM DIAMBIL';
                if (statusPre == 'SELESAI') selesaiPretest++;
                if (statusPost == 'SELESAI') selesaiPosttest++;
              }
            }

            final bool isLoading = classSettingsSnapshot.connectionState ==
                    ConnectionState.waiting ||
                activeClassCode.isEmpty ||
                snapshot.connectionState == ConnectionState.waiting;

            return Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _buildStatCard(
                        value: isLoading ? '-' : '$total',
                        label: 'mahasiswa',
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildStatCard(
                        value: isLoading ? '-' : '$selesaiPretest/$total',
                        label: 'pretest',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => MahasiswaBelumUjianPage(
                              jenisUjian: 'Pretest',
                              statusField: 'status_pretest',
                              classId: activeClassId,
                              classCode: activeClassCode,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildStatCard(
                        value: isLoading ? '-' : '$selesaiPosttest/$total',
                        label: 'posttest',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => MahasiswaBelumUjianPage(
                              jenisUjian: 'Posttest',
                              statusField: 'status_posttest',
                              classId: activeClassId,
                              classCode: activeClassCode,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildStatCard({
    required String value,
    required String label,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }

  // Card pretest dan posttest dipisahkan agar informasi dan kontrol tetap
  // mudah dibaca pada layar smartphone yang sempit.
  Widget _buildKontrolSesiGabungan() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: PretestRepository.statusPretestLive,
          builder: (context, isPreOpen, child) {
            return ValueListenableBuilder<int>(
              valueListenable: PretestRepository.jumlahSoalPretestLive,
              builder: (context, jumlah, child) => ValueListenableBuilder<int>(
                valueListenable: PretestRepository.durasiPretestLive,
                builder: (context, durasi, child) => _buildBarisSesi(
                  label: 'Pretest',
                  subjudul: 'Evaluasi Awal',
                  isOpen: isPreOpen,
                  jumlahSoal: jumlah,
                  durasiDetik: durasi,
                  onChanged: (val) => _ubahStatusSesi(
                    isPretest: true,
                    statusBaru: val,
                  ),
                  onAturSoal: () =>
                      _tampilkanDialogPengaturanSoal(isPretest: true),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        ValueListenableBuilder<bool>(
          valueListenable: PretestRepository.statusPosttestLive,
          builder: (context, isPostOpen, child) {
            return ValueListenableBuilder<int>(
              valueListenable: PretestRepository.jumlahSoalPosttestLive,
              builder: (context, jumlah, child) => ValueListenableBuilder<int>(
                valueListenable: PretestRepository.durasiPosttestLive,
                builder: (context, durasi, child) => _buildBarisSesi(
                  label: 'Posttest',
                  subjudul: 'Evaluasi Akhir',
                  isOpen: isPostOpen,
                  jumlahSoal: jumlah,
                  durasiDetik: durasi,
                  onChanged: (val) => _ubahStatusSesi(
                    isPretest: false,
                    statusBaru: val,
                  ),
                  onAturSoal: () =>
                      _tampilkanDialogPengaturanSoal(isPretest: false),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  String _formatDurasi(int detik) {
    final menit = detik ~/ 60;
    final sisa = detik % 60;
    if (menit == 0) return '$sisa Detik';
    if (sisa == 0) return '$menit Menit';
    return '$menit Menit $sisa Detik';
  }

  Widget _buildInfoPengaturanMini(
    IconData icon,
    String label,
    String value,
  ) {
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F6F6),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFEDE4E6)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: maroonPrimary),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.grey.shade600,
                    fontSize: 11,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF6B1D2F),
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBarisSesi({
    required String label,
    required String subjudul,
    required bool isOpen,
    required int jumlahSoal,
    required int durasiDetik,
    required ValueChanged<bool> onChanged,
    required VoidCallback onAturSoal,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: Color(0xFFF9F6F6),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.assignment_outlined,
                  size: 18,
                  color: maroonPrimary,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      subjudul,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: isOpen,
                activeThumbColor: maroonPrimary,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: onChanged,
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              Expanded(
                child: _buildInfoPengaturanMini(
                  Icons.description_outlined,
                  'Jumlah Soal',
                  '$jumlahSoal Soal',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildInfoPengaturanMini(
                  Icons.timer_outlined,
                  'Durasi',
                  _formatDurasi(durasiDetik),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Divider(color: Colors.grey.shade200, height: 1),
          const SizedBox(height: 7),
          Row(
            children: [
              Icon(
                isOpen ? Icons.lock_open_rounded : Icons.lock_rounded,
                size: 15,
                color: isOpen ? Colors.green : Colors.orange,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  isOpen ? 'Sesi Dibuka' : 'Sesi Ditutup',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isOpen ? Colors.green : Colors.orange,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: isOpen ? null : onAturSoal,
                icon: Icon(
                  isOpen ? Icons.lock_rounded : Icons.settings_rounded,
                  size: 16,
                ),
                label: Text(isOpen ? 'Terkunci' : 'Atur Ujian'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: isOpen ? Colors.grey : maroonPrimary,
                  side: BorderSide(
                    color: isOpen ? Colors.grey.shade300 : maroonPrimary,
                  ),
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                  minimumSize: const Size(0, 34),
                  textStyle: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _ubahStatusSesi({
    required bool isPretest,
    required bool statusBaru,
  }) async {
    if (statusBaru) {
      final jumlah = await PretestRepository.ambilJumlahSoal(
        isPretest: isPretest,
      );
      final durasi = await PretestRepository.ambilDurasiDetik(
        isPretest: isPretest,
      );
      final available = isPretest
          ? await PretestRepository.hitungSoalValidPretest()
          : await PretestRepository.hitungSoalValidPosttest();
      if (!mounted) return;
      final jenis = isPretest ? 'Pretest' : 'Posttest';
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text('Buka Sesi $jenis'),
          content: Text(
            'Sesi $jenis akan dibuka dengan $jumlah soal '
            'dan durasi ${_formatDurasi(durasi)} '
            '(tersedia $available soal valid).',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: maroonPrimary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Buka Sesi'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    final success = isPretest
        ? await PretestRepository.ubahStatusUjian(statusBaru)
        : await PretestRepository.ubahStatusPosttest(statusBaru);
    if (!success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${isPretest ? 'Pretest' : 'Posttest'} gagal diubah. '
            'Periksa konfigurasi, bank soal, dan izin Firestore.',
          ),
        ),
      );
    }
  }

  Future<void> _tampilkanDialogPengaturanSoal({
    required bool isPretest,
  }) async {
    final jenis = isPretest ? 'Pretest' : 'Posttest';
    final available = isPretest
        ? await PretestRepository.hitungSoalValidPretest()
        : await PretestRepository.hitungSoalValidPosttest();
    final current = await PretestRepository.ambilJumlahSoal(
      isPretest: isPretest,
    );
    final currentDuration = await PretestRepository.ambilDurasiDetik(
      isPretest: isPretest,
    );
    if (!mounted) return;

    final initial = available > 0
        ? (current < 1 ? 1 : (current > available ? available : current))
        : 1;
    final controller = TextEditingController(text: '$initial');
    final menitController =
        TextEditingController(text: '${currentDuration ~/ 60}');
    final detikController =
        TextEditingController(text: '${currentDuration % 60}');

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          String? error;
          void setAmount(int next) {
            if (next < 1) next = 1;
            if (available > 0 && next > available) next = available;
            setDialogState(() {
              controller.text = '$next';
            });
          }

          return AlertDialog(
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            title: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(
                    color: Color(0xFFF9F6F6),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.settings_rounded,
                    size: 17,
                    color: maroonPrimary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Pengaturan $jenis',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Jumlah pertanyaan tersedia: $available',
                    style: TextStyle(
                      color: Colors.grey.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Jumlah Soal yang Diujikan',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      IconButton(
                        onPressed: () {
                          final value = int.tryParse(controller.text) ?? 1;
                          setAmount(value - 1);
                        },
                        icon: const Icon(Icons.remove_rounded),
                      ),
                      Expanded(
                        child: TextField(
                          controller: controller,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          decoration: const InputDecoration(
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setDialogState(() => error = null),
                        ),
                      ),
                      IconButton(
                        onPressed: () {
                          final value = int.tryParse(controller.text) ?? 0;
                          setAmount(value + 1);
                        },
                        icon: const Icon(Icons.add_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Durasi Pengerjaan Ujian',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: menitController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Menit',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setDialogState(() => error = null),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: detikController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Detik',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setDialogState(() => error = null),
                        ),
                      ),
                    ],
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      error!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Batal'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final text = controller.text.trim();
                  final value = int.tryParse(text);
                  if (value == null || value <= 0) {
                    setDialogState(
                      () => error =
                          'Masukkan bilangan bulat positif tanpa desimal.',
                    );
                    return;
                  }
                  if (value > available) {
                    setDialogState(
                      () => error =
                          'Jumlah soal melebihi $available soal valid yang tersedia.',
                    );
                    return;
                  }
                  final menitText = menitController.text.trim();
                  final detikText = detikController.text.trim();
                  final menit = int.tryParse(menitText);
                  final detik = int.tryParse(detikText);
                  if (menit == null ||
                      detik == null ||
                      menit < 0 ||
                      detik < 0 ||
                      detik > 59) {
                    setDialogState(
                      () => error =
                          'Durasi tidak valid. Gunakan menit bulat dan detik 0–59.',
                    );
                    return;
                  }
                  final durasiDetik = menit * 60 + detik;
                  if (durasiDetik <= 0) {
                    setDialogState(
                      () => error = 'Total durasi harus lebih dari nol detik.',
                    );
                    return;
                  }
                  final saveError = await PretestRepository.simpanJumlahSoal(
                    isPretest: isPretest,
                    jumlah: value,
                    durasiDetik: durasiDetik,
                  );
                  if (saveError != null) {
                    setDialogState(() => error = saveError);
                    return;
                  }
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: maroonPrimary,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Simpan Pengaturan'),
              ),
            ],
          );
        },
      ),
    );
    controller.dispose();
    menitController.dispose();
    detikController.dispose();
  }

  Widget _buildGridMenu({
    required BuildContext context,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required Widget targetPage,
  }) {
    return InkWell(
      onTap: () {
        Navigator.push(
            context, MaterialPageRoute(builder: (context) => targetPage));
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.grey.shade200, width: 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: iconColor, size: 24),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 13, height: 1.2),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(color: Colors.grey, fontSize: 10),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFullWidthMenu({
    required BuildContext context,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required Widget targetPage,
    bool muted = false,
  }) {
    return InkWell(
      onTap: () {
        Navigator.push(
            context, MaterialPageRoute(builder: (context) => targetPage));
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: muted ? Colors.transparent : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: muted ? Colors.grey.shade200 : Colors.grey.shade100,
              width: 1),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: muted
                    ? Colors.grey.shade100
                    : iconColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: iconColor, size: 26),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: muted ? Colors.grey.shade600 : Colors.black87),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Colors.grey, fontSize: 11),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded,
                color: Colors.grey, size: 14),
          ],
        ),
      ),
    );
  }
}
