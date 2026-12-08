import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'beranda.dart';
import 'dosen/dosen_beranda_page.dart';
import 'package:corazon_clean/register_page.dart';
import 'active_class_access.dart';

class SignInPage extends StatefulWidget {
  const SignInPage({super.key});

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final TextEditingController _emailOrUsernameController =
      TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _emailOrUsernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _prosesLogin() async {
    String inputUser = _emailOrUsernameController.text.trim();
    String password = _passwordController.text;

    if (inputUser.isEmpty || password.isEmpty) {
      _showSnackbar('Masukkan email/username dan password!');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final UserCredential userCredential;
      if (inputUser.contains('@')) {
        userCredential = await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: inputUser,
          password: password,
        );
      } else {
        final result = await FirebaseFunctions.instanceFor(
          region: 'asia-southeast2',
        ).httpsCallable('signInWithIdentity').call<Map<String, dynamic>>({
          'identifier': inputUser,
          'password': password,
        });
        final customToken = result.data['customToken'];
        if (customToken is! String || customToken.isEmpty) {
          throw StateError(
              'Server tidak mengembalikan token login yang valid.');
        }
        userCredential =
            await FirebaseAuth.instance.signInWithCustomToken(customToken);
      }

      String? uid = userCredential.user?.uid;

      if (uid != null) {
        // Ambil data pengguna dari Cloud Firestore berdasarkan UID
        DocumentSnapshot userDoc =
            await FirebaseFirestore.instance.collection('users').doc(uid).get();

        if (!userDoc.exists || userDoc.data() == null) {
          final settings = await FirebaseFirestore.instance
              .collection('class_settings')
              .doc('app')
              .get();
          if (settings.exists &&
              settings.data()?['active'] != false &&
              (settings.data()?['active_code']?.toString().trim() ?? '')
                  .isNotEmpty) {
            await _redirectToRejoin(
              email: userCredential.user?.email ??
                  (inputUser.contains('@') ? inputUser : ''),
            );
          } else {
            await FirebaseAuth.instance.signOut();
            _showSnackbar('Kelas belum dibuka untuk pendaftaran.');
          }
          return;
        }

        final data = userDoc.data() as Map<String, dynamic>;
        final role = data['role']?.toString() ?? '';
        final namaMhs = data['nama']?.toString() ?? 'Pengguna';
        final settingsSnapshot = await FirebaseFirestore.instance
            .collection('class_settings')
            .doc('app')
            .get();
        final settings = settingsSnapshot.data();
        if (role != 'dosen' && !isActiveClassMember(data, settings)) {
          final settingsClassId =
              settings?['class_id']?.toString().trim() ?? '';
          final profileClassId = data['class_id']?.toString().trim() ?? '';
          final hasOpenClass = settingsSnapshot.exists &&
              settings?['active'] != false &&
              (settings?['active_code']?.toString().trim() ?? '').isNotEmpty;
          if (hasOpenClass &&
              (role == 'mahasiswa' || role == 'aslab') &&
              settingsClassId.isNotEmpty &&
              profileClassId != settingsClassId) {
            await _redirectToRejoin(
              email:
                  data['email']?.toString() ?? userCredential.user?.email ?? '',
              name: data['nama']?.toString() ?? '',
              identity:
                  data['npm']?.toString() ?? data['nip']?.toString() ?? '',
            );
          } else {
            await FirebaseAuth.instance.signOut();
            _showSnackbar(
              settings?['active'] == false
                  ? 'Kelas belum dibuka.'
                  : 'Data keanggotaan kelas belum cocok. Hubungi dosen.',
            );
          }
          return;
        }
        if (role == 'dosen' &&
            (data['is_aktif'] == false ||
                settings == null ||
                settings['active'] == false)) {
          await FirebaseAuth.instance.signOut();
          _showSnackbar('Akun tidak aktif.');
          return;
        }
        if (mounted) {
          if (role == 'mahasiswa') {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                  builder: (context) => BerandaPage(namaMahasiswa: namaMhs)),
            );
          } else if (role == 'dosen' || role == 'aslab') {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (context) => const DosenBerandaPage()),
            );
          } else {
            await FirebaseAuth.instance.signOut();
            _showSnackbar('Role akun belum dapat diverifikasi. Hubungi dosen.');
            return;
          }
          _showSnackbar('Login berhasil.');
        }
      }
    } on FirebaseAuthException catch (e) {
      String pesanError = 'Login gagal. Periksa kembali email & password Anda.';
      if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        pesanError = 'Password salah.';
      }
      _showSnackbar(pesanError);
    } on FirebaseFunctionsException catch (e) {
      final message = e.code == 'unauthenticated'
          ? 'Email atau NIM/NIP atau password salah.'
          : 'Login belum berhasil. Periksa koneksi lalu coba lagi.';
      _showSnackbar(message);
    } catch (e, stackTrace) {
      debugPrint('Login gagal: $e\n$stackTrace');
      _showSnackbar('Login belum berhasil. Periksa koneksi lalu coba lagi.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSnackbar(String pesan) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(pesan)));
  }

  Future<void> _redirectToRejoin({
    required String email,
    String name = '',
    String identity = '',
  }) async {
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RegisterPage(
          initialName: name,
          initialIdentity: identity,
          initialEmail: email,
          rejoinMessage:
              'Masukkan kode kelas aktif untuk bergabung kembali dengan akun yang sama.',
        ),
      ),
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
                constraints: const BoxConstraints(maxWidth: 440),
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
                              width: 76,
                              height: 76,
                              fit: BoxFit.contain,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'CORAZON APP',
                              style: TextStyle(
                                color: maroonColor,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Belajar anatomi kardiovaskular',
                              style: TextStyle(
                                color: Colors.black54,
                                fontSize: 13,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 28),
                      const Text(
                        'Email Pengguna',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: Colors.black87),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _emailOrUsernameController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: const Color(0xFFE0E0E0),
                          hintText: 'Masukkan email Pengguna',
                          hintStyle: const TextStyle(
                              color: Colors.black38, fontSize: 13),
                          prefixIcon: const Icon(Icons.alternate_email_rounded,
                              color: Colors.black45),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                                color: maroonColor, width: 1.5),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Password',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: Colors.black87),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _passwordController,
                        obscureText: true,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _isLoading ? null : _prosesLogin(),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: const Color(0xFFE0E0E0),
                          hintText: 'Masukkan password Anda',
                          hintStyle: const TextStyle(
                              color: Colors.black38, fontSize: 13),
                          prefixIcon: const Icon(Icons.lock_outline_rounded,
                              color: Colors.black45),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                                color: maroonColor, width: 1.5),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text("Don't have an account? ",
                              style: TextStyle(
                                  fontSize: 12, color: Colors.black87)),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: maroonColor,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              minimumSize: const Size(48, 44),
                            ),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (context) => const RegisterPage()),
                              );
                            },
                            child: const Text(
                              "create account",
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: maroonColor),
                            ),
                          ),
                        ],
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
                          onPressed: _isLoading ? null : _prosesLogin,
                          child: _isLoading
                              ? const CircularProgressIndicator(
                                  color: Colors.white)
                              : const Text('SIGN IN',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16)),
                        ),
                      ),
                      const SizedBox(height: 10),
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
}
