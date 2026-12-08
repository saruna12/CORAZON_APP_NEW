import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'class_archive_repository.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({
    super.key,
    this.initialName = '',
    this.initialIdentity = '',
    this.initialEmail = '',
    this.rejoinMessage,
  });

  final String initialName;
  final String initialIdentity;
  final String initialEmail;
  final String? rejoinMessage;

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _npmController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _classCodeController = TextEditingController();
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _nameController.text = widget.initialName;
    _npmController.text = widget.initialIdentity;
    _emailController.text = widget.initialEmail;
    if (widget.rejoinMessage != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showSnackbar(widget.rejoinMessage!);
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _npmController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _classCodeController.dispose();
    super.dispose();
  }

  // Fungsi proses registrasi ke Firebase
  Future<void> _prosesRegistrasi() async {
    String name = _nameController.text.trim();
    String npm = _npmController.text.trim();
    String email = _emailController.text.trim().toLowerCase();
    String password = _passwordController.text;
    String classCode = _classCodeController.text.trim();

    if (name.isEmpty ||
        npm.isEmpty ||
        email.isEmpty ||
        password.isEmpty ||
        classCode.isEmpty) {
      _showSnackbar('Semua kolom wajib diisi!');
      return;
    }

    if (!RegExp(r'^[0-9]+$').hasMatch(npm)) {
      _showSnackbar('NIM/NIP harus berupa angka!');
      return;
    }

    setState(() => _isLoading = true);
    String? createdUid;

    try {
      final classSnapshot = await FirebaseFirestore.instance
          .collection('class_settings')
          .doc('app')
          .get();
      final classData = classSnapshot.data();
      final activeCode = classData?['active_code']?.toString().trim();
      final isActive = classData?['active'] != false;
      if (!classSnapshot.exists ||
          !isActive ||
          activeCode == null ||
          activeCode.isEmpty ||
          activeCode.toLowerCase() != classCode.toLowerCase()) {
        _showSnackbar('Kode kelas tidak valid atau sudah tidak aktif.');
        return;
      }

      final userCredential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(email: email, password: password);

      final uid = userCredential.user?.uid;
      if (uid == null) {
        throw const ClassArchiveException(
          'Akun berhasil dibuat, tetapi UID tidak tersedia. Coba masuk kembali.',
        );
      }
      createdUid = uid;
      await ClassArchiveRepository(FirebaseFirestore.instance)
          .createStudentProfile(
        uid: uid,
        name: name,
        identity: npm,
        email: email,
        requestedClassCode: classCode,
      );

      if (mounted) _showSuccessDialog();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        await _reactivateExistingAccount(
          name: name,
          npm: npm,
          email: email,
          password: password,
          classCode: classCode,
        );
        return;
      }

      String pesanError = 'Terjadi kesalahan.';
      if (e.code == 'weak-password') {
        pesanError = 'Password terlalu lemah (minimal 6 karakter).';
      } else if (e.code == 'invalid-email') {
        pesanError = 'Format email salah.';
      }
      _showSnackbar(pesanError);
    } on FirebaseException catch (e) {
      if (createdUid != null) await FirebaseAuth.instance.signOut();
      if (e.code == 'permission-denied') {
        _showSnackbar(
          createdUid == null
              ? 'Registrasi gagal. Periksa akses kelas atau coba lagi.'
              : 'Akun tetap tersimpan. Data profil belum tersimpan; coba daftar kembali dengan email dan password yang sama.',
        );
      } else {
        _showSnackbar(
          createdUid == null
              ? 'Registrasi gagal. Periksa koneksi lalu coba lagi.'
              : 'Akun tetap tersimpan. Data profil belum tersimpan; coba daftar kembali dengan email dan password yang sama.',
        );
      }
    } catch (e) {
      if (createdUid != null) await FirebaseAuth.instance.signOut();
      _showSnackbar(
        createdUid != null
            ? 'Akun tetap tersimpan. ${e is ClassArchiveException ? e.message : 'Data profil belum tersimpan; coba daftar kembali dengan email dan password yang sama.'}'
            : e is ClassArchiveException
                ? e.message
                : 'Registrasi gagal. Periksa data dan coba lagi.',
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _reactivateExistingAccount({
    required String name,
    required String npm,
    required String email,
    required String password,
    required String classCode,
  }) async {
    UserCredential? credential;
    try {
      credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = credential.user?.uid;
      if (uid == null) {
        throw const ClassArchiveException(
          'Akun lama tidak dapat dipulihkan. Hubungi dosen.',
        );
      }
      await ClassArchiveRepository(FirebaseFirestore.instance)
          .reactivateStudent(
        uid: uid,
        name: name,
        identity: npm,
        email: email,
        requestedClassCode: classCode,
      );
      if (mounted) _showSuccessDialog();
    } on FirebaseAuthException catch (error) {
      await FirebaseAuth.instance.signOut();
      _showSnackbar(
        error.code == 'wrong-password' || error.code == 'invalid-credential'
            ? 'Email sudah terdaftar. Periksa kembali password.'
            : 'Akun lama tidak dapat dipulihkan. Hubungi dosen.',
      );
    } catch (error, stackTrace) {
      debugPrint('Gagal mengaktifkan kembali akun lama: $error\n$stackTrace');
      await FirebaseAuth.instance.signOut();
      _showSnackbar(
        error is ClassArchiveException
            ? error.message
            : 'Akun lama tidak dapat dipulihkan. Hubungi dosen.',
      );
    }
  }

  void _showSnackbar(String pesan) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(pesan)));
  }

  void _showSuccessDialog() {
    const maroonColor = Color(0xFF801A24);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Registrasi berhasil.'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context); // Tutup dialog
                Navigator.pop(context); // Kembali ke halaman Login
              },
              child: const Text('OK',
                  style: TextStyle(
                      color: maroonColor, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    const maroonColor = Color(0xFF801A24);

    return Scaffold(
      backgroundColor: maroonColor,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: constraints.maxWidth < 380 ? 16 : 24,
                vertical: 24,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Column(
                          children: [
                            Image.asset(
                              'assets/images/logo.png',
                              width: 64,
                              height: 64,
                              fit: BoxFit.contain,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'CREATE ACCOUNT',
                              style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: maroonColor),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text('Nama Lengkap',
                          style: TextStyle(fontWeight: FontWeight.w500)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _nameController,
                        textInputAction: TextInputAction.next,
                        decoration: _authInputDecoration(),
                      ),
                      const SizedBox(height: 16),
                      const Text('NIM / NIP',
                          style: TextStyle(fontWeight: FontWeight.w500)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _npmController,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.next,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        decoration: _authInputDecoration(
                          hintText: 'Harus berupa angka',
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text('Email',
                          style: TextStyle(fontWeight: FontWeight.w500)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        decoration: _authInputDecoration(),
                      ),
                      const SizedBox(height: 16),
                      const Text('Password',
                          style: TextStyle(fontWeight: FontWeight.w500)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _passwordController,
                        obscureText: true,
                        textInputAction: TextInputAction.next,
                        decoration: _authInputDecoration(),
                      ),
                      const SizedBox(height: 16),
                      const Text('Kode Kelas',
                          style: TextStyle(fontWeight: FontWeight.w500)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _classCodeController,
                        textCapitalization: TextCapitalization.characters,
                        textInputAction: TextInputAction.done,
                        decoration: _authInputDecoration(),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: maroonColor,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _isLoading ? null : _prosesRegistrasi,
                          child: _isLoading
                              ? const CircularProgressIndicator(
                                  color: Colors.white)
                              : const Text('REGISTER',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16)),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: TextButton(
                          onPressed: () => Navigator.pop(context),
                          style: TextButton.styleFrom(
                            foregroundColor: maroonColor,
                            minimumSize: const Size(48, 44),
                          ),
                          child: const Text(
                            "Already have an account? Sign In",
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: maroonColor),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _authInputDecoration({String? hintText}) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    );
    return InputDecoration(
      filled: true,
      fillColor: const Color(0xFFE0E0E0),
      hintText: hintText,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFF801A24), width: 1.5),
      ),
    );
  }
}
