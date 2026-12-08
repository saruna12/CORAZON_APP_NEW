import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'active_class_access.dart';
import 'sign_in.dart';
import 'dosen/modul_page.dart';
import 'gerbang_ujian_page.dart';
import 'gerbang_posttest_page.dart';
import 'dosen/dashboard_profile_header.dart';

class BerandaPage extends StatefulWidget {
  final String namaMahasiswa;
  final String npmMahasiswa;

  const BerandaPage({
    super.key,
    required this.namaMahasiswa,
    this.npmMahasiswa = "210810100xx",
  });

  @override
  State<BerandaPage> createState() => _BerandaPageState();
}

class _BerandaPageState extends State<BerandaPage> {
  final Color maroonPrimary = const Color(0xFF6B1D2F);
  final Color maroonLight = const Color(0xFFF3EBE9);
  final Color textDark = const Color(0xFF2C2C2C);

  String namaTampil = "";
  String npmTampil = "";
  bool isLoading = true;
  bool _checkingAuthorization = true;
  bool _isAuthorized = false;
  bool _sessionExpired = false;
  String _classId = '';
  String _classCode = '';
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
      _profileSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
      _classSettingsSubscription;

  @override
  void initState() {
    super.initState();
    namaTampil = widget.namaMahasiswa;
    npmTampil = widget.npmMahasiswa;
    _checkAuthorization();
  }

  @override
  void dispose() {
    _profileSubscription?.cancel();
    _classSettingsSubscription?.cancel();
    super.dispose();
  }

  Future<void> _checkAuthorization() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _redirectToSignIn();
      return;
    }

    try {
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
      if (profile == null ||
          !isActiveClassMember(
            profile,
            settings,
            allowedRoles: const {'mahasiswa'},
          )) {
        await _expireSession();
        return;
      }
      _classId = profile['class_id']?.toString().trim() ?? '';
      _classCode = profile['class_code']?.toString().trim() ?? '';

      _listenDataMahasiswaDanNilai();
      _listenActiveClass();
      if (mounted) {
        setState(() {
          _isAuthorized = true;
          _checkingAuthorization = false;
        });
      }
    } catch (e, stackTrace) {
      debugPrint('Gagal memverifikasi akses mahasiswa: $e\n$stackTrace');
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

  Future<void> _expireSession() async {
    if (_sessionExpired) return;
    _sessionExpired = true;
    await FirebaseAuth.instance.signOut();
    _redirectToSignIn();
  }

  void _redirectToSignIn() {
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SignInPage()),
      (route) => false,
    );
  }

  void _listenDataMahasiswaDanNilai() {
    User? currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser != null) {
      _profileSubscription = FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .snapshots()
          .listen((userDoc) {
        final data = userDoc.data();
        if (data == null ||
            data['role'] != 'mahasiswa' ||
            data['is_aktif'] == false ||
            data['class_id']?.toString().trim() != _classId ||
            data['class_code']?.toString().trim() != _classCode) {
          _expireSession();
          return;
        }
        if (mounted) {
          setState(() {
            namaTampil = data['nama'] ?? widget.namaMahasiswa;
            npmTampil = data['npm'] ?? widget.npmMahasiswa;
            isLoading = false;
          });
        }
      }, onError: (e) {
        debugPrint("Gagal mendengarkan data Firestore: $e");
        if (mounted) setState(() => isLoading = false);
      });
    } else {
      if (mounted) setState(() => isLoading = false);
    }
  }

  void _listenActiveClass() {
    _classSettingsSubscription = FirebaseFirestore.instance
        .collection('class_settings')
        .doc('app')
        .snapshots()
        .listen((settingsSnapshot) {
      final settings = settingsSnapshot.data();
      if (settings == null ||
          settings['active'] == false ||
          settings['class_id']?.toString().trim() != _classId ||
          settings['active_code']?.toString().trim() != _classCode) {
        _expireSession();
      }
    }, onError: (error) {
      debugPrint('Gagal memantau kelas aktif: $error');
    });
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
            DashboardProfileHeader(
              name: isLoading ? 'Memuat nama...' : namaTampil,
              identity: 'NPM: $npmTampil',
              categoryLabel: 'Mahasiswa',
              categoryIcon: Icons.school_rounded,
              onLogout: () async {
                final navigator = Navigator.of(context);
                await FirebaseAuth.instance.signOut();
                navigator.pushReplacement(
                  MaterialPageRoute(builder: (context) => const SignInPage()),
                );
              },
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 920),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [maroonPrimary, const Color(0xFF902A3F)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.auto_stories,
                                  color: Colors.white70, size: 20),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '“Siap mengeksplorasi visualisasi anatomi kardiovaskular hari ini?”',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final visualisasiCard = _buildCustomCard(
                              title: 'VISUALISASI JANTUNG',
                              rightWidget: Icon(Icons.threed_rotation,
                                  color: maroonPrimary, size: 24),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const SizedBox(height: 8),
                                  Text(
                                    'Eksplorasi Jantung AR',
                                    style: TextStyle(
                                        color: Colors.grey[700], fontSize: 11),
                                  ),
                                  const SizedBox(height: 16),
                                  _buildOutlineButton('Mulai AR', () {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: const Text(
                                            'Membuka Kamera Scan AR Anatomi Jantung...'),
                                        backgroundColor: maroonPrimary,
                                      ),
                                    );
                                  }),
                                ],
                              ),
                            );
                            final modulCard = _buildCustomCard(
                              title: 'MODUL PEMBELAJARAN',
                              rightWidget: Icon(Icons.menu_book_outlined,
                                  color: maroonPrimary, size: 24),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Icon(Icons.book,
                                          color: maroonPrimary, size: 22),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Anatomi Jantung',
                                              style: TextStyle(
                                                color: maroonPrimary,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            Text(
                                              'Modul Utama',
                                              style: TextStyle(
                                                  color: Colors.grey[700],
                                                  fontSize: 10),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  _buildOutlineButton('Mulai Modul', () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                          builder: (_) => const ModulPage()),
                                    );
                                  }),
                                ],
                              ),
                            );

                            if (constraints.maxWidth < 280) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  visualisasiCard,
                                  const SizedBox(height: 12),
                                  modulCard,
                                ],
                              );
                            }

                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: visualisasiCard),
                                const SizedBox(width: 12),
                                Expanded(child: modulCard),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 16),

                        // 🚨 MODIFIKASI DISINI - KELOMPOK CARD PRETEST 🚨
                        _buildCustomCard(
                          title: 'PRETEST',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: maroonPrimary,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(
                                        Icons.assignment_turned_in_outlined,
                                        color: Colors.white,
                                        size: 30),
                                  ),
                                  const SizedBox(width: 12),
                                  const Expanded(
                                    child: Text(
                                      "Pengukuran Kompetensi awal",
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              // ✅ FIX: Tombol selalu aktif (onPressed tidak dilempar null) agar bisa pindah ke GerbangUjianPage yang dinamis
                              _buildElevatedButton(
                                'Ambil Pretest',
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const GerbangUjianPage(
                                          isPretest: true),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        _buildCustomCard(
                          title: 'POSTTEST',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: Colors.grey.shade300),
                                    ),
                                    child: Icon(Icons.emoji_events_outlined,
                                        color: maroonPrimary, size: 30),
                                  ),
                                  const SizedBox(width: 12),
                                  const Expanded(
                                    child: Text(
                                      'Pengukuran Kompetensi Akhir',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              _buildElevatedButton(
                                'Ambil Postest',
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const GerbangPosttestPage(),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomCard({
    required String title,
    TextAlign titleAlign = TextAlign.start,
    Widget? rightWidget,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: maroonLight,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  textAlign: titleAlign,
                  style: TextStyle(
                    color: textDark,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              if (rightWidget != null) rightWidget,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _buildOutlineButton(String text, VoidCallback onPressed) {
    return SizedBox(
      width: double.infinity,
      height: 40,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: maroonPrimary, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          padding: EdgeInsets.zero,
        ),
        child: Text(
          text,
          style: TextStyle(
              color: maroonPrimary, fontWeight: FontWeight.bold, fontSize: 13),
        ),
      ),
    );
  }

  Widget _buildElevatedButton(String text, {VoidCallback? onPressed}) {
    return SizedBox(
      width: double.infinity,
      height: 42,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: maroonPrimary,
          disabledBackgroundColor: maroonPrimary.withValues(alpha: 0.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          elevation: 0,
        ),
        child: Text(
          text,
          style:
              const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
