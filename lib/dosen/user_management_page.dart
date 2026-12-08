import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import '../class_archive_repository.dart';
import 'class_archives_page.dart';

class UserManagementPage extends StatefulWidget {
  const UserManagementPage({super.key});

  @override
  State<UserManagementPage> createState() => _UserManagementPageState();
}

class _UserManagementPageState extends State<UserManagementPage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String? _currentUserId = FirebaseAuth.instance.currentUser?.uid;
  String _activeClassCode = '-';
  String _activeClassId = '';
  bool _isCheckingAccess = true;
  bool _isAuthorized = false;
  bool _isLoadingClassSettings = true;
  bool _isChangingClassCode = false;
  bool _isSavingAslab = false;
  Map<String, dynamic>? _pendingAslabProfile;
  String _searchQuery = '';
  String _roleFilter = 'semua';
  final Set<String> _savingRoleChanges = {};
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _guardAccess();
    _loadClassSettings();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadClassSettings() async {
    try {
      final snapshot =
          await _firestore.collection('class_settings').doc('app').get();
      final data = snapshot.data();
      final activeCode = data?['active_code']?.toString().trim() ?? '';
      final classId = data?['class_id']?.toString().trim() ?? 'app';
      final isActive = data?['active'] != false;
      if (mounted) {
        setState(() {
          _activeClassCode =
              snapshot.exists && isActive && activeCode.isNotEmpty
                  ? activeCode
                  : '-';
          _activeClassId =
              snapshot.exists && isActive && classId.isNotEmpty ? classId : '';
          _isLoadingClassSettings = false;
        });
      }
    } catch (error, stackTrace) {
      debugPrint('Gagal memuat pengaturan kelas: $error\n$stackTrace');
      if (mounted) {
        setState(() {
          _activeClassCode = '-';
          _activeClassId = '';
          _isLoadingClassSettings = false;
        });
      }
    }
  }

  Query<Map<String, dynamic>> _usersForClass(
    String classId,
    String classCode,
  ) {
    return _firestore
        .collection('users')
        .where('class_id', isEqualTo: classId)
        .where('class_code', isEqualTo: classCode);
  }

  QueryDocumentSnapshot<Map<String, dynamic>>? _profileWithUid(
    QuerySnapshot<Map<String, dynamic>> profiles,
    String uid,
  ) {
    for (final profile in profiles.docs) {
      if (profile.id == uid) return profile;
    }
    return null;
  }

  Future<void> _ubahKodeKelas() async {
    if (!_isAuthorized || _isChangingClassCode) return;
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ganti Kode Kelas?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_activeClassCode != '-')
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'Perubahan kode kelas akan mengarsipkan data kelas sebelumnya.',
                ),
              ),
            TextField(
              controller: controller,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(labelText: 'Kode Kelas Baru'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (code == null) return;
    if (!ClassArchiveRepository.isValidClassCode(code)) {
      _showMessage(
        'Kode kelas harus 3–32 karakter: huruf, angka, tanda hubung, atau garis bawah.',
      );
      return;
    }
    if (_activeClassCode != '-' &&
        ClassArchiveRepository.sameClassCode(code, _activeClassCode)) {
      _showMessage('Kode baru harus berbeda dari kode kelas aktif.');
      return;
    }

    final actorUid = FirebaseAuth.instance.currentUser?.uid;
    if (actorUid == null) {
      _showMessage('Sesi login berakhir. Silakan masuk kembali.');
      return;
    }

    setState(() => _isChangingClassCode = true);
    try {
      final result =
          await ClassArchiveRepository(_firestore).changeActiveClassCode(
        actorUid: actorUid,
        newClassCode: code,
        expectedClassId: _activeClassId,
        expectedClassCode: _activeClassCode == '-' ? '' : _activeClassCode,
      );
      if (!mounted) return;
      setState(() {
        _activeClassCode = result.newClassCode;
        _activeClassId = result.newClassId;
      });
      _showMessage(
        result.previousClassId == null
            ? 'Kode kelas berhasil disimpan.'
            : 'Kelas baru dimulai. Data kelas sebelumnya tersimpan di arsip.',
      );
    } on ClassArchiveException catch (error) {
      if (mounted) _showMessage(error.message);
      await _loadClassSettings();
    } on FirebaseException catch (error, stackTrace) {
      debugPrint('Gagal mengganti kode kelas: $error\n$stackTrace');
      if (mounted) {
        _showMessage(
          error.code == 'permission-denied'
              ? 'Perubahan kode kelas ditolak. Periksa izin akses.'
              : 'Perubahan kode kelas belum dapat dipastikan. Muat ulang halaman.',
        );
      }
      await _loadClassSettings();
    } finally {
      if (mounted) setState(() => _isChangingClassCode = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _tambahAslab() async {
    if (!_isAuthorized || _isSavingAslab) return;
    final data = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => const _TambahAslabDialog(),
    );
    if (data == null) return;

    setState(() => _isSavingAslab = true);
    FirebaseApp? secondaryApp;
    try {
      final classSettings =
          await _firestore.collection('class_settings').doc('app').get();
      final classSettingsData = classSettings.data();
      final activeClassCode =
          classSettingsData?['active_code']?.toString().trim() ?? '';
      final activeClassId =
          classSettingsData?['class_id']?.toString().trim() ?? 'app';
      if (!classSettings.exists ||
          classSettingsData?['active'] == false ||
          activeClassCode.isEmpty ||
          activeClassId.isEmpty) {
        throw StateError(
          'Kode kelas belum tersedia atau tidak aktif. Perbarui pengaturan kelas terlebih dahulu.',
        );
      }
      if (mounted &&
          (_activeClassCode != activeClassCode ||
              _activeClassId != activeClassId)) {
        setState(() {
          _activeClassCode = activeClassCode;
          _activeClassId = activeClassId;
        });
      }

      final email = data['email']!.trim().toLowerCase();
      final identity = data['npm']!.trim();
      final classUsers = await _usersForClass(
        activeClassId,
        activeClassCode,
      ).get();
      for (final document in classUsers.docs) {
        final profile = document.data();
        final existingEmail = profile['email']?.toString().trim().toLowerCase();
        final existingIdentity = [
          profile['npm'],
          profile['nip'],
          profile['mpm'],
        ].map((value) => value?.toString().trim()).whereType<String>();
        if (existingEmail == email) {
          throw StateError('Email sudah terdaftar pada kelas aktif.');
        }
        if (existingIdentity.contains(identity)) {
          throw StateError('NPM/NIP sudah terdaftar pada kelas aktif.');
        }
      }

      secondaryApp = await Firebase.initializeApp(
        name: 'aslab-${DateTime.now().microsecondsSinceEpoch}',
        options: Firebase.app().options,
      );
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      UserCredential credential;
      try {
        credential = await secondaryAuth.createUserWithEmailAndPassword(
          email: email,
          password: data['password']!,
        );
      } on FirebaseAuthException catch (error) {
        if (error.code != 'email-already-in-use') rethrow;
        credential = await secondaryAuth.signInWithEmailAndPassword(
          email: email,
          password: data['password']!,
        );

        final existingAuthUser = credential.user;
        if (existingAuthUser == null) {
          throw StateError('Akun Auth tidak dapat diverifikasi.');
        }
        final currentClassUsers = await _usersForClass(
          activeClassId,
          activeClassCode,
        ).get();
        final existingProfile =
            _profileWithUid(currentClassUsers, existingAuthUser.uid);
        if (existingProfile != null) {
          final existingData = existingProfile.data();
          if (existingData['role'] == 'aslab' &&
              existingData['email']?.toString().trim().toLowerCase() == email &&
              existingData['is_aktif'] == false) {
            if (!mounted) return;
            final shouldReactivate = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('Aktifkan kembali Aslab?'),
                    content: const Text(
                      'Riwayat akademik akun ini akan tetap dipertahankan.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: const Text('Batal'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: const Text('Aktifkan'),
                      ),
                    ],
                  ),
                ) ??
                false;
            if (!shouldReactivate) return;
          } else if (existingData['role'] == 'aslab' &&
              existingData['email']?.toString().trim().toLowerCase() == email) {
            if (mounted) {
              _showMessage('Akun asisten laboratorium sudah terdaftar.');
            }
            return;
          } else {
            throw StateError(
              'Email tersebut sudah terhubung ke profil pengguna lain.',
            );
          }
        } else {
          if (!mounted) return;
          final shouldRecover = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Akun sudah tersedia'),
                  content: const Text(
                    'Pulihkan akun tersebut sebagai asisten laboratorium?',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('Batal'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('Pulihkan'),
                    ),
                  ],
                ),
              ) ??
              false;
          if (!shouldRecover) return;
        }
      }

      final createdUser = credential.user;
      if (createdUser == null) {
        throw StateError('UID akun aslab tidak tersedia.');
      }
      final profile = <String, dynamic>{
        'uid': createdUser.uid,
        'nama': data['nama'],
        'npm': identity,
        'nip': identity,
        'email': email,
        'role': 'aslab',
        'class_id': activeClassId,
        'class_code': activeClassCode,
        'is_aktif': true,
        'status_pretest': 'BELUM DIAMBIL',
        'status_posttest': 'BELUM DIAMBIL',
        'status_postest': 'BELUM DIAMBIL',
        'waktu_daftar': DateTime.now().toString(),
        'periode_mulai': FieldValue.serverTimestamp(),
      };

      try {
        await _simpanDanVerifikasiProfilAslab(profile);
      } catch (error, stackTrace) {
        debugPrint('Akun Auth ${createdUser.uid} dibuat, tetapi profil '
            'Firestore belum tersimpan: $error\n$stackTrace');
        if (mounted) {
          setState(() => _pendingAslabProfile = profile);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Akun sudah dibuat, tetapi profil belum tersimpan. '
                'Gunakan tombol coba lagi.',
              ),
            ),
          );
        }
        return;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Registrasi berhasil.')),
        );
      }
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        final message = switch (error.code) {
          'email-already-in-use' =>
            'Email sudah terdaftar dan kredensialnya tidak dapat diverifikasi.',
          'weak-password' => 'Password terlalu lemah (minimal 6 karakter).',
          'invalid-email' => 'Format email tidak valid.',
          'wrong-password' ||
          'invalid-credential' =>
            'Email sudah terdaftar, tetapi password tidak cocok.',
          _ => 'Akun asisten laboratorium belum dapat dibuat. Coba lagi.',
        };
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (error, stackTrace) {
      debugPrint('Gagal menambahkan aslab: $error\n$stackTrace');
      if (mounted) {
        final message = error is ClassArchiveException
            ? error.message
            : 'Akun asisten laboratorium belum dapat disimpan. Coba lagi.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } finally {
      if (secondaryApp != null) {
        try {
          await secondaryApp.delete();
        } on FirebaseException catch (error) {
          debugPrint('Gagal menutup Firebase app sekunder: $error');
        }
      }
      if (mounted) setState(() => _isSavingAslab = false);
    }
  }

  Future<void> _simpanDanVerifikasiProfilAslab(
    Map<String, dynamic> profile,
  ) async {
    final uid = profile['uid'] as String;
    final newClassId = profile['class_id'] as String;
    final newClassCode = profile['class_code'] as String;
    final settingsRef = _firestore.collection('class_settings').doc('app');
    final actorUid = FirebaseAuth.instance.currentUser?.uid;
    if (actorUid == null) {
      throw const ClassArchiveException('Sesi dosen berakhir.');
    }

    final actorRef = _firestore.collection('users').doc(actorUid);
    final userRef = _firestore.collection('users').doc(uid);
    final pretestRekapRef = _firestore.collection('rekap_pretest').doc(uid);
    final posttestRekapRef = _firestore.collection('rekap_postest').doc(uid);
    try {
      final initialUserSnapshot = await userRef.get(
        const GetOptions(source: Source.server),
      );
      final initialProfile = initialUserSnapshot.data();
      if (initialProfile != null &&
          initialProfile['class_id']?.toString() != newClassId) {
        await ClassArchiveRepository(_firestore).archivePreviousPeriodHistory(
          uid: uid,
          classId: initialProfile['class_id']?.toString().trim() ?? '',
          profile: initialProfile,
        );
      }

      await _firestore.runTransaction<void>((transaction) async {
        final actorSnapshot = await transaction.get(actorRef);
        final settingsSnapshot = await transaction.get(settingsRef);
        final userSnapshot = await transaction.get(userRef);
        final pretestRekapSnapshot = await transaction.get(pretestRekapRef);
        final posttestRekapSnapshot = await transaction.get(posttestRekapRef);
        final actor = actorSnapshot.data();
        final settings = settingsSnapshot.data();
        final oldProfile = userSnapshot.data();
        if (actor?['role'] != 'dosen' ||
            actor?['is_aktif'] == false ||
            settings?['active'] == false ||
            settings?['class_id'] != newClassId ||
            settings?['active_code'] != newClassCode) {
          throw const ClassArchiveException(
            'Kelas aktif berubah. Muat ulang halaman lalu coba lagi.',
          );
        }

        if (oldProfile == null &&
            (pretestRekapSnapshot.exists || posttestRekapSnapshot.exists)) {
          throw const ClassArchiveException(
            'Rekap lama tidak dapat dikaitkan dengan arsip kelas. Profil tidak diubah.',
          );
        }

        if (oldProfile != null &&
            oldProfile['class_id'] == newClassId &&
            oldProfile['class_code'] == newClassCode) {
          if (oldProfile['role'] == 'aslab' &&
              oldProfile['is_aktif'] == false) {
            transaction.update(userRef, {
              'nama': profile['nama'],
              'npm': profile['npm'],
              'nip': profile['nip'],
              'email': profile['email'],
              'is_aktif': true,
              'deactivated_at': FieldValue.delete(),
              'deactivated_by': FieldValue.delete(),
            });
            return;
          }
          if (oldProfile['role'] == 'aslab' &&
              oldProfile['is_aktif'] != false &&
              _isSameAslabProfile(oldProfile, profile)) {
            return;
          }
          throw const ClassArchiveException(
            'Akun ini sudah tercatat pada kelas aktif. Ubah role melalui daftar pengguna.',
          );
        }

        if (oldProfile != null) {
          final oldClassId = oldProfile['class_id']?.toString() ?? '';
          final oldClassCode = oldProfile['class_code']?.toString() ?? '';
          final archiveRef =
              _firestore.collection('class_archives').doc(oldClassId);
          final memberRef = archiveRef.collection('members').doc(uid);
          final archiveSnapshot = await transaction.get(archiveRef);
          final memberSnapshot = await transaction.get(memberRef);
          if (oldClassId.isEmpty ||
              oldClassCode.isEmpty ||
              !archiveSnapshot.exists ||
              archiveSnapshot.data()?['class_code'] != oldClassCode) {
            throw const ClassArchiveException(
              'Riwayat kelas lama belum dapat diverifikasi. Profil tidak diubah.',
            );
          }
          if (!memberSnapshot.exists) {
            transaction.set(memberRef, {
              'class_id': oldClassId,
              'class_code': oldClassCode,
              'profile': oldProfile,
              if (pretestRekapSnapshot.exists)
                'rekap_pretest': pretestRekapSnapshot.data(),
              if (posttestRekapSnapshot.exists)
                'rekap_postest': posttestRekapSnapshot.data(),
              'archived_at': FieldValue.serverTimestamp(),
              'archive_reason': 'reactivated_aslab',
            });
          }
        }

        if (oldProfile == null) {
          transaction.set(userRef, profile);
        } else {
          transaction.update(userRef, {
            ...profile,
            ...ClassArchiveRepository.academicResetFields(),
          });
        }
        if (oldProfile != null && pretestRekapSnapshot.exists) {
          transaction.delete(pretestRekapRef);
        }
        if (oldProfile != null && posttestRekapSnapshot.exists) {
          transaction.delete(posttestRekapRef);
        }
      });
    } catch (error, stackTrace) {
      final serverSnapshot = await userRef.get(
        const GetOptions(source: Source.server),
      );
      final saved = serverSnapshot.data();
      if (serverSnapshot.exists &&
          saved?['role'] == profile['role'] &&
          saved?['is_aktif'] == true &&
          saved?['class_id'] == newClassId &&
          saved?['class_code'] == newClassCode &&
          saved?['email'] == profile['email'] &&
          saved?['nama'] == profile['nama']) {
        return;
      }
      debugPrint('Gagal menyimpan profil aslab: $error\n$stackTrace');
      rethrow;
    }
  }

  bool _isSameAslabProfile(
    Map<String, dynamic> saved,
    Map<String, dynamic> expected,
  ) {
    const requiredFields = [
      'uid',
      'nama',
      'npm',
      'nip',
      'email',
      'role',
      'class_id',
      'class_code',
      'is_aktif',
      'status_pretest',
      'status_posttest',
    ];
    return requiredFields.every((field) => saved[field] == expected[field]);
  }

  Future<void> _retryPendingAslabProfile() async {
    final profile = _pendingAslabProfile;
    if (profile == null || _isSavingAslab || !_isAuthorized) return;
    setState(() => _isSavingAslab = true);
    try {
      await _simpanDanVerifikasiProfilAslab(profile);
      if (mounted) {
        setState(() => _pendingAslabProfile = null);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profil aslab berhasil disimpan.')),
        );
      }
    } catch (error, stackTrace) {
      debugPrint('Gagal mengulangi penyimpanan profil aslab: '
          '$error\n$stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Profil belum dapat disimpan. Periksa koneksi dan izin akses, lalu coba lagi.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingAslab = false);
    }
  }

  Future<void> _guardAccess() async {
    final uid = _currentUserId;
    var authorized = false;
    try {
      if (uid != null) {
        final doc = await _firestore.collection('users').doc(uid).get();
        final data = doc.data();
        authorized = data?['role'] == 'dosen' && data?['is_aktif'] != false;
      }
    } catch (error, stackTrace) {
      debugPrint('Gagal memverifikasi akses Manajemen Pengguna: '
          '$error\n$stackTrace');
    }
    if (mounted) {
      setState(() {
        _isAuthorized = authorized;
        _isCheckingAccess = false;
      });
    }
  }

  Future<void> _confirmRoleChange(
    String userId,
    String currentRole,
    String targetRole,
  ) async {
    const allowedRoles = {'mahasiswa', 'aslab'};
    if (!_isAuthorized ||
        userId == _currentUserId ||
        !allowedRoles.contains(currentRole) ||
        !allowedRoles.contains(targetRole) ||
        currentRole == targetRole ||
        _savingRoleChanges.contains(userId)) {
      return;
    }

    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Konfirmasi perubahan role'),
            content: Text(
              'Ubah role pengguna dari ${_roleLabel(currentRole)} menjadi '
              '${_roleLabel(targetRole)}? Riwayat ujian, nilai, dan data '
              'akademik tetap dipertahankan.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Simpan perubahan'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;

    final actorUid = FirebaseAuth.instance.currentUser?.uid;
    if (actorUid == null || actorUid == userId) return;

    setState(() => _savingRoleChanges.add(userId));
    try {
      final actorRef = _firestore.collection('users').doc(actorUid);
      final settingsRef = _firestore.collection('class_settings').doc('app');
      final targetRef = _firestore.collection('users').doc(userId);
      await _firestore.runTransaction<void>((transaction) async {
        final actorSnapshot = await transaction.get(actorRef);
        final settingsSnapshot = await transaction.get(settingsRef);
        final targetSnapshot = await transaction.get(targetRef);
        final actor = actorSnapshot.data();
        final settings = settingsSnapshot.data();
        final target = targetSnapshot.data();
        final targetClassId = target?['class_id']?.toString();
        final targetClassCode = target?['class_code']?.toString();
        if (actor?['role'] != 'dosen' ||
            actor?['is_aktif'] == false ||
            settings?['active'] == false ||
            settings?['class_id']?.toString() != _activeClassId ||
            settings?['active_code']?.toString() != _activeClassCode ||
            target == null ||
            target['is_aktif'] == false ||
            target['role']?.toString().toLowerCase() != currentRole ||
            !allowedRoles.contains(target['role']?.toString().toLowerCase()) ||
            targetClassId != _activeClassId ||
            targetClassCode != _activeClassCode) {
          throw const ClassArchiveException(
            'Data pengguna berubah atau tidak lagi berada pada kelas aktif. Muat ulang halaman.',
          );
        }
        transaction.update(targetRef, {'role': targetRole});
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Role pengguna berhasil diperbarui.')),
        );
      }
    } on ClassArchiveException catch (error) {
      if (mounted) _showMessage(error.message);
    } on FirebaseException catch (error, stackTrace) {
      debugPrint('Gagal mengubah role pengguna: $error\n$stackTrace');
      if (mounted) {
        final message = error.code == 'permission-denied'
            ? 'Perubahan role ditolak. Periksa izin akses.'
            : 'Role pengguna belum dapat diperbarui. Coba lagi.';
        _showMessage(message);
      }
    } catch (error, stackTrace) {
      debugPrint('Gagal mengubah role pengguna: $error\n$stackTrace');
      if (mounted) _showMessage('Role pengguna belum dapat diperbarui.');
    } finally {
      if (mounted) {
        setState(() => _savingRoleChanges.remove(userId));
      }
    }
  }

  String _roleLabel(String role) => role == 'aslab' ? 'Aslab' : 'Mahasiswa';

  Future<void> _deactivateAslab(String userId) async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Nonaktifkan Aslab?'),
            content: const Text(
              'Akun tidak dapat mengakses kelas aktif. Riwayat akademik tetap disimpan.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Nonaktifkan'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;

    final actorUid = FirebaseAuth.instance.currentUser?.uid;
    if (actorUid == null) {
      _showMessage('Sesi login berakhir. Silakan masuk kembali.');
      return;
    }

    try {
      final userRef = _firestore.collection('users').doc(userId);
      final settingsRef = _firestore.collection('class_settings').doc('app');
      final actorRef = _firestore.collection('users').doc(actorUid);
      await _firestore.runTransaction<void>((transaction) async {
        final actorSnapshot = await transaction.get(actorRef);
        final settingsSnapshot = await transaction.get(settingsRef);
        final targetSnapshot = await transaction.get(userRef);
        final actor = actorSnapshot.data();
        final settings = settingsSnapshot.data();
        final target = targetSnapshot.data();
        if (actor?['role'] != 'dosen' ||
            actor?['is_aktif'] == false ||
            target == null ||
            target['role'] != 'aslab' ||
            target['class_id'] != settings?['class_id'] ||
            target['class_code'] != settings?['active_code']) {
          throw const ClassArchiveException(
            'Akun Aslab tidak lagi berada pada kelas aktif.',
          );
        }
        transaction.update(userRef, {
          'is_aktif': false,
          'deactivated_at': FieldValue.serverTimestamp(),
          'deactivated_by': actorUid,
        });
      });
      if (mounted) {
        _showMessage('Akun Aslab dinonaktifkan.');
      }
    } on ClassArchiveException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (error, stackTrace) {
      debugPrint('Gagal menonaktifkan Aslab: $error\n$stackTrace');
      if (mounted) {
        _showMessage('Akun Aslab belum dapat dinonaktifkan. Coba lagi.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isCheckingAccess) {
      return const Scaffold(
        backgroundColor: Color(0xFFF9F6F6),
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (!_isAuthorized) {
      return const Scaffold(
        backgroundColor: Color(0xFFF9F6F6),
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Halaman ini hanya dapat diakses oleh dosen.'),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF9F6F6),
      appBar: AppBar(
        title: const Text('Manajemen Pengguna'),
        backgroundColor: const Color(0xFF6B1D2F),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Ubah kode kelas',
            icon: const Icon(Icons.key_rounded),
            onPressed: _ubahKodeKelas,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isLoadingClassSettings ||
                _activeClassCode == '-' ||
                _isSavingAslab ||
                _pendingAslabProfile != null
            ? null
            : _tambahAslab,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Tambah Aslab'),
        backgroundColor: const Color(0xFF6B1D2F),
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _isLoadingClassSettings ||
                _activeClassCode == '-' ||
                _activeClassId.isEmpty
            ? const Stream<QuerySnapshot<Map<String, dynamic>>>.empty()
            : _usersForClass(_activeClassId, _activeClassCode).snapshots(),
        builder: (context, snapshot) {
          if (_isLoadingClassSettings) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_activeClassCode == '-' || _activeClassId.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Kode kelas aktif belum tersedia. Perbarui pengaturan kelas untuk memuat pengguna.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            debugPrint(
              'Gagal memuat pengguna kelas aktif: ${snapshot.error}',
            );
            return const Center(
              child: Text('Data pengguna belum dapat dimuat.'),
            );
          }
          final activeClassCode = _activeClassCode.trim();
          final docs = (snapshot.data?.docs ?? []).where((doc) {
            final data = doc.data();
            final classCode = data['class_code']?.toString().trim();
            final classId = data['class_id']?.toString().trim();
            final role = data['role']?.toString().toLowerCase();
            return activeClassCode != '-' &&
                classCode == activeClassCode &&
                classId == _activeClassId &&
                data['is_aktif'] != false &&
                (role == 'mahasiswa' || role == 'aslab');
          }).toList();
          docs.sort((first, second) {
            final firstData = first.data();
            final secondData = second.data();
            final firstName = firstData['nama']?.toString().toLowerCase() ?? '';
            final secondName =
                secondData['nama']?.toString().toLowerCase() ?? '';
            return firstName.compareTo(secondName);
          });
          final searchQuery = _searchQuery.trim().toLowerCase();
          final filteredDocs = docs.where((doc) {
            final data = doc.data();
            final role = data['role']?.toString().toLowerCase() ?? '';
            if (_roleFilter != 'semua' && role != _roleFilter) return false;
            if (searchQuery.isEmpty) return true;
            return [
              data['nama'],
              data['email'],
              data['npm'],
              data['nip'],
              data['mpm'],
            ].any(
              (value) =>
                  value?.toString().toLowerCase().contains(searchQuery) ??
                  false,
            );
          }).toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1E8EC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE6D4DB)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: const Color(0xFF6B1D2F),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.school_rounded,
                            color: Colors.white, size: 19),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        ' Kode Kelas ',
                        style: TextStyle(
                            color: Color(0xFF6B1D2F),
                            fontSize: 12,
                            fontWeight: FontWeight.w600),
                      ),
                      const Spacer(),
                      Text(
                        _activeClassCode,
                        style: const TextStyle(
                            color: Color(0xFF6B1D2F),
                            fontSize: 14,
                            fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                        tooltip: 'Arsip kelas',
                        icon: const Icon(
                          Icons.archive_outlined,
                          color: Color(0xFF6B1D2F),
                        ),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ClassArchivesPage(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _searchQuery = value),
                  decoration: InputDecoration(
                    hintText: 'Cari nama, email, atau NPM/NIP',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchQuery.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Hapus pencarian',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          ),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE6D4DB)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: Color(0xFFE6D4DB)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: Color(0xFF6B1D2F),
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 48,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      for (final filter in const [
                        ('semua', 'Semua'),
                        ('mahasiswa', 'Mahasiswa'),
                        ('aslab', 'Aslab'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(filter.$2),
                            selected: _roleFilter == filter.$1,
                            selectedColor: const Color(0xFFF1E8EC),
                            labelStyle: TextStyle(
                              color: _roleFilter == filter.$1
                                  ? const Color(0xFF6B1D2F)
                                  : Colors.grey.shade700,
                              fontWeight: FontWeight.w600,
                            ),
                            side: const BorderSide(color: Color(0xFFE6D4DB)),
                            onSelected: (_) =>
                                setState(() => _roleFilter = filter.$1),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (_pendingAslabProfile != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF4E5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFEED7B0)),
                    ),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Profil asisten laboratorium belum tersimpan.',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        TextButton(
                          onPressed:
                              _isSavingAslab ? null : _retryPendingAslabProfile,
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: filteredDocs.isEmpty
                    ? Center(
                        child: Text(
                          docs.isEmpty
                              ? 'Belum ada data pengguna.'
                              : 'Tidak ada pengguna yang cocok.',
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 10),
                        itemCount: filteredDocs.length,
                        itemBuilder: (context, index) {
                          final doc = filteredDocs[index];
                          final data = doc.data();
                          final String nama = data['nama']?.toString() ?? '-';
                          final String email = data['email']?.toString() ?? '-';
                          final String identity = data['npm']?.toString() ??
                              data['nip']?.toString() ??
                              data['mpm']?.toString() ??
                              '-';
                          final isAslab =
                              data['role']?.toString().toLowerCase() == 'aslab';
                          final role = isAslab ? 'aslab' : 'mahasiswa';

                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border:
                                  Border.all(color: const Color(0xFFEDE7EA)),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.03),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 22,
                                      backgroundColor: const Color(0xFFF1E8EC),
                                      child: Text(
                                        _initials(nama),
                                        style: const TextStyle(
                                            color: Color(0xFF6B1D2F),
                                            fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            nama,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            email,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontSize: 12,
                                                color: Colors.grey.shade600),
                                          ),
                                        ],
                                      ),
                                    ),
                                    PopupMenuButton<String>(
                                      tooltip: 'Ubah role pengguna',
                                      enabled:
                                          !_savingRoleChanges.contains(doc.id),
                                      onSelected: (targetRole) =>
                                          _confirmRoleChange(
                                        doc.id,
                                        role,
                                        targetRole,
                                      ),
                                      itemBuilder: (context) => const [
                                        PopupMenuItem(
                                          value: 'mahasiswa',
                                          child: Text('Mahasiswa'),
                                        ),
                                        PopupMenuItem(
                                          value: 'aslab',
                                          child: Text('Aslab'),
                                        ),
                                      ],
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isAslab
                                              ? const Color(0xFFE9F4EC)
                                              : const Color(0xFFF1E8EC),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              isAslab ? 'Aslab' : 'Mahasiswa',
                                              style: TextStyle(
                                                color: isAslab
                                                    ? const Color(0xFF287A3D)
                                                    : const Color(0xFF6B1D2F),
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(width: 2),
                                            const Icon(
                                              Icons.arrow_drop_down_rounded,
                                              size: 16,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (isAslab)
                                      PopupMenuButton<String>(
                                        padding: EdgeInsets.zero,
                                        onSelected: (value) {
                                          if (value == 'nonaktifkan') {
                                            _deactivateAslab(doc.id);
                                          } else if (value == 'self') {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                    'Akun sendiri tidak dapat dihapus.'),
                                              ),
                                            );
                                          }
                                        },
                                        itemBuilder: (context) {
                                          if (doc.id != _currentUserId) {
                                            return const [
                                              PopupMenuItem(
                                                value: 'nonaktifkan',
                                                child:
                                                    Text('Nonaktifkan aslab'),
                                              ),
                                            ];
                                          }
                                          return const [
                                            PopupMenuItem(
                                              value: 'self',
                                              child: Text(
                                                  'Tidak bisa hapus akun sendiri'),
                                            ),
                                          ];
                                        },
                                        icon: const Icon(Icons.more_vert,
                                            size: 21),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8F6F7),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(Icons.badge_outlined,
                                          size: 16,
                                          color: Colors.grey.shade600),
                                      const SizedBox(width: 8),
                                      Text(
                                        'NPM/NIP  $identity',
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey.shade700,
                                            fontWeight: FontWeight.w500),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  String _initials(String name) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) return words.first[0].toUpperCase();
    return '${words.first[0]}${words.last[0]}'.toUpperCase();
  }
}

class _TambahAslabDialog extends StatefulWidget {
  const _TambahAslabDialog();

  @override
  State<_TambahAslabDialog> createState() => _TambahAslabDialogState();
}

class _TambahAslabDialogState extends State<_TambahAslabDialog> {
  final _formKey = GlobalKey<FormState>();
  final _namaController = TextEditingController();
  final _npmController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _namaController.dispose();
    _npmController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah Aslab'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _field(_namaController, 'Nama lengkap'),
              _field(_npmController, 'NPM / NIP',
                  keyboardType: TextInputType.number),
              _field(_emailController, 'Email',
                  keyboardType: TextInputType.emailAddress),
              _field(_passwordController, 'Password', obscureText: true),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, {
              'nama': _namaController.text.trim(),
              'npm': _npmController.text.trim(),
              'email': _emailController.text.trim().toLowerCase(),
              'password': _passwordController.text,
            });
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
    bool obscureText = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        obscureText: obscureText,
        decoration: InputDecoration(labelText: label),
        validator: (value) {
          if (value == null || value.trim().isEmpty) return 'Wajib diisi';
          if (label == 'NPM / NIP' &&
              !RegExp(r'^[0-9]+$').hasMatch(value.trim())) {
            return 'Gunakan angka saja';
          }
          if (label == 'Email' &&
              !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim())) {
            return 'Masukkan email yang valid';
          }
          if (label == 'Password' && value.length < 6) {
            return 'Minimal 6 karakter';
          }
          return null;
        },
      ),
    );
  }
}
