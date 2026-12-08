import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'class_period_history.dart';
import 'class_reactivation_policy.dart';

class ClassArchiveException implements Exception {
  const ClassArchiveException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ClassRolloverResult {
  const ClassRolloverResult({
    required this.previousClassId,
    required this.previousClassCode,
    required this.newClassId,
    required this.newClassCode,
  });

  final String? previousClassId;
  final String? previousClassCode;
  final String newClassId;
  final String newClassCode;
}

class ClassArchiveRepository {
  ClassArchiveRepository(this._firestore);

  final FirebaseFirestore _firestore;

  static const List<String> academicProgressFields = [
    'nilai_pretest',
    'status_pretest',
    'waktu_pretest',
    'durasi_pretest',
    'jawaban_pretest',
    'waktu_mulai_pretest',
    'jumlah_soal_pretest',
    'id_soal_pretest',
    'durasi_ujian_pretest',
    'jumlah_soal_ujian_pretest',
    'id_soal_ujian_pretest',
    'nilai_posttest',
    'status_posttest',
    'waktu_posttest',
    'waktu_kirim_posttest',
    'waktu_penilaian_posttest',
    'durasi_posttest',
    'jawaban_posttest',
    'hasil_penilaian_posttest',
    'waktu_mulai_posttest',
    'jumlah_soal_posttest',
    'id_soal_posttest',
    'durasi_ujian_posttest',
    'jumlah_soal_ujian_posttest',
    'id_soal_ujian_posttest',
    'nilai_postest',
    'status_postest',
  ];

  static bool isValidClassCode(String value) =>
      RegExp(r'^[A-Za-z0-9_-]{3,32}$').hasMatch(value.trim());

  static bool sameClassCode(String first, String second) =>
      first.trim().toLowerCase() == second.trim().toLowerCase();

  static Map<String, dynamic> academicResetFields() => {
        for (final field in academicProgressFields) field: FieldValue.delete(),
        'status_pretest': 'BELUM DIAMBIL',
        'status_posttest': 'BELUM DIAMBIL',
        'status_postest': 'BELUM DIAMBIL',
      };

  Future<ClassRolloverResult> changeActiveClassCode({
    required String actorUid,
    required String newClassCode,
    required String expectedClassId,
    required String expectedClassCode,
  }) async {
    final normalizedCode = newClassCode.trim();
    if (!isValidClassCode(normalizedCode)) {
      throw const ClassArchiveException(
        'Kode kelas harus 3–32 karakter dan hanya boleh berisi huruf, angka, tanda hubung, atau garis bawah.',
      );
    }

    final settingsRef = _firestore.collection('class_settings').doc('app');
    final actorRef = _firestore.collection('users').doc(actorUid);
    final pretestControlRef =
        _firestore.collection('bank_soal').doc('kontrol_pretest');
    final posttestControlRef =
        _firestore.collection('bank_soal').doc('kontrol_posttest');
    final newClassId = _firestore.collection('class_archives').doc().id;

    try {
      return await _firestore.runTransaction<ClassRolloverResult>(
        (transaction) async {
          final actorSnapshot = await transaction.get(actorRef);
          final settingsSnapshot = await transaction.get(settingsRef);
          await transaction.get(pretestControlRef);
          await transaction.get(posttestControlRef);
          final settings = settingsSnapshot.data() ?? <String, dynamic>{};
          final oldClassCode = settings['active_code']?.toString().trim() ?? '';
          final oldClassId =
              settings['class_id']?.toString().trim().isNotEmpty == true
                  ? settings['class_id'].toString().trim()
                  : 'app';
          final hasPreviousClass = oldClassCode.isNotEmpty;
          final archiveRef =
              _firestore.collection('class_archives').doc(oldClassId);
          final archiveSnapshot =
              hasPreviousClass ? await transaction.get(archiveRef) : null;

          final actor = actorSnapshot.data();
          if (actor?['role'] != 'dosen' || actor?['is_aktif'] == false) {
            throw const ClassArchiveException(
              'Hanya dosen aktif yang dapat mengganti kode kelas.',
            );
          }
          if (!settingsSnapshot.exists &&
              (expectedClassCode.isNotEmpty || expectedClassId.isNotEmpty)) {
            throw const ClassArchiveException(
              'Pengaturan kelas berubah. Muat ulang halaman lalu coba lagi.',
            );
          }
          if (settingsSnapshot.exists &&
              (oldClassId !=
                      (expectedClassId.isEmpty ? 'app' : expectedClassId) ||
                  !sameClassCode(oldClassCode, expectedClassCode))) {
            throw const ClassArchiveException(
              'Pengaturan kelas berubah. Muat ulang halaman lalu coba lagi.',
            );
          }
          if (hasPreviousClass && sameClassCode(oldClassCode, normalizedCode)) {
            throw const ClassArchiveException(
              'Kode baru harus berbeda dari kode kelas aktif.',
            );
          }
          if (hasPreviousClass && archiveSnapshot!.exists) {
            throw const ClassArchiveException(
              'Arsip kelas ini sudah tersedia. Muat ulang halaman sebelum melanjutkan.',
            );
          }

          final nextClassId = newClassId;
          if (hasPreviousClass) {
            transaction.set(archiveRef, {
              'class_id': oldClassId,
              'class_code': oldClassCode,
              'next_class_id': nextClassId,
              'next_class_code': normalizedCode,
              'archived_at': FieldValue.serverTimestamp(),
              'archived_by': actorUid,
            });
          }

          transaction.set(
            settingsRef,
            {
              'class_id': nextClassId,
              'active_code': normalizedCode,
              'active': true,
              'period_started_at': FieldValue.serverTimestamp(),
              'updated_at': FieldValue.serverTimestamp(),
              'updated_by': actorUid,
            },
            SetOptions(merge: true),
          );
          transaction.set(
            pretestControlRef,
            {
              'is_aktif': false,
              'updated_at': FieldValue.serverTimestamp(),
              'updated_by': actorUid,
            },
            SetOptions(merge: true),
          );
          transaction.set(
            posttestControlRef,
            {
              'is_aktif': false,
              'updated_at': FieldValue.serverTimestamp(),
              'updated_by': actorUid,
            },
            SetOptions(merge: true),
          );

          return ClassRolloverResult(
            previousClassId: hasPreviousClass ? oldClassId : null,
            previousClassCode: hasPreviousClass ? oldClassCode : null,
            newClassId: nextClassId,
            newClassCode: normalizedCode,
          );
        },
      );
    } catch (error, stackTrace) {
      try {
        final confirmedSettings = await settingsRef.get(
          const GetOptions(source: Source.server),
        );
        final confirmedPretest = await pretestControlRef.get(
          const GetOptions(source: Source.server),
        );
        final confirmedPosttest = await posttestControlRef.get(
          const GetOptions(source: Source.server),
        );
        final settings = confirmedSettings.data();
        final rolloverCommitted = settings?['class_id'] == newClassId &&
            sameClassCode(
              settings?['active_code']?.toString() ?? '',
              normalizedCode,
            ) &&
            confirmedPretest.data()?['is_aktif'] == false &&
            confirmedPosttest.data()?['is_aktif'] == false;

        if (rolloverCommitted) {
          final previousId = expectedClassId.isEmpty ? 'app' : expectedClassId;
          final archive = await _firestore
              .collection('class_archives')
              .doc(previousId)
              .get(const GetOptions(source: Source.server));
          if (expectedClassCode.isEmpty ||
              (archive.data()?['next_class_id'] == newClassId &&
                  sameClassCode(
                    archive.data()?['next_class_code']?.toString() ?? '',
                    normalizedCode,
                  ))) {
            return ClassRolloverResult(
              previousClassId: expectedClassCode.isEmpty ? null : previousId,
              previousClassCode:
                  expectedClassCode.isEmpty ? null : expectedClassCode,
              newClassId: newClassId,
              newClassCode: normalizedCode,
            );
          }
        }
      } catch (verificationError, verificationStackTrace) {
        debugPrint(
          'Tidak dapat memverifikasi hasil pergantian kelas: '
          '$verificationError\n$verificationStackTrace',
        );
      }

      debugPrint(
        'Pergantian kelas gagal: $error\n$stackTrace',
      );
      if (error is ClassArchiveException) rethrow;
      throw const ClassArchiveException(
        'Kode kelas belum dapat dipastikan tersimpan. Periksa koneksi, muat ulang halaman, lalu coba lagi.',
      );
    }
  }

  Future<void> createStudentProfile({
    required String uid,
    required String name,
    required String identity,
    required String email,
    required String requestedClassCode,
  }) async {
    final settingsRef = _firestore.collection('class_settings').doc('app');
    final userRef = _firestore.collection('users').doc(uid);

    final normalizedEmail = email.trim().toLowerCase();
    final registrationTimestamp = DateTime.now().toIso8601String();
    try {
      await _firestore.runTransaction<void>((transaction) async {
        final settingsSnapshot = await transaction.get(settingsRef);
        final userSnapshot = await transaction.get(userRef);
        final settings = settingsSnapshot.data();
        final activeCode = settings?['active_code']?.toString().trim() ?? '';
        final classId = settings?['class_id']?.toString().trim() ?? '';
        if (!settingsSnapshot.exists ||
            settings?['active'] == false ||
            activeCode.isEmpty ||
            classId.isEmpty ||
            !sameClassCode(activeCode, requestedClassCode)) {
          throw const ClassArchiveException(
            'Kode kelas berubah atau tidak aktif. Periksa kembali lalu coba lagi.',
          );
        }
        if (userSnapshot.exists) {
          throw const ClassArchiveException(
            'Profil akun sudah tersedia. Silakan masuk atau pulihkan akun lama.',
          );
        }

        transaction.set(userRef, {
          'uid': uid,
          'nama': name.trim(),
          'npm': identity.trim(),
          'nip': identity.trim(),
          'email': normalizedEmail,
          'role': 'mahasiswa',
          'class_id': classId,
          'class_code': activeCode,
          'is_aktif': true,
          'status_pretest': 'BELUM DIAMBIL',
          'status_posttest': 'BELUM DIAMBIL',
          'status_postest': 'BELUM DIAMBIL',
          'waktu_daftar': registrationTimestamp,
          'periode_mulai': FieldValue.serverTimestamp(),
        });
      });
    } catch (error, stackTrace) {
      try {
        final settingsSnapshot = await settingsRef.get(
          const GetOptions(source: Source.server),
        );
        final savedSnapshot = await userRef.get(
          const GetOptions(source: Source.server),
        );
        final settings = settingsSnapshot.data();
        final saved = savedSnapshot.data();
        if (savedSnapshot.exists &&
            settings?['active'] != false &&
            saved?['role'] == 'mahasiswa' &&
            saved?['nama'] == name.trim() &&
            saved?['npm'] == identity.trim() &&
            saved?['email'] == normalizedEmail &&
            saved?['waktu_daftar'] == registrationTimestamp &&
            saved?['class_id'] == settings?['class_id'] &&
            saved?['class_code'] == settings?['active_code'] &&
            sameClassCode(
              settings?['active_code']?.toString() ?? '',
              requestedClassCode,
            )) {
          return;
        }
      } catch (verificationError, verificationStackTrace) {
        debugPrint(
          'Tidak dapat memverifikasi pendaftaran mahasiswa: '
          '$verificationError\n$verificationStackTrace',
        );
      }

      debugPrint('Pendaftaran mahasiswa gagal: $error\n$stackTrace');
      if (error is ClassArchiveException) rethrow;
      throw const ClassArchiveException(
        'Pendaftaran belum dapat dipastikan tersimpan. Periksa koneksi lalu coba lagi.',
      );
    }
  }

  Future<void> archivePreviousPeriodHistory({
    required String uid,
    required String classId,
    required Map<String, dynamic> profile,
  }) async {
    final classCode = profile['class_code']?.toString().trim() ?? '';
    if (classId.isEmpty ||
        classCode.isEmpty ||
        profile['class_id']?.toString().trim() != classId) {
      throw const ClassArchiveException(
        'Identitas kelas lama tidak dapat diverifikasi. Data tidak diubah.',
      );
    }

    final periodStart = classPeriodStartedAt(profile);
    final userRef = _firestore.collection('users').doc(uid);
    final archiveMemberRef = _firestore
        .collection('class_archives')
        .doc(classId)
        .collection('members')
        .doc(uid);
    const historyCollections = ['riwayat_pretest', 'riwayat_posttest'];

    for (final collectionName in historyCollections) {
      final history = await userRef
          .collection(collectionName)
          .get(const GetOptions(source: Source.server));
      final documents = history.docs
          .where(
            (document) => isHistoryInPeriod(
              document.data(),
              startsAt: periodStart,
              includeUndated: true,
            ),
          )
          .toList();

      // Stay below Firestore Security Rules' per-batch document access limit.
      const historyBatchSize = 15;
      for (var offset = 0;
          offset < documents.length;
          offset += historyBatchSize) {
        final batch = _firestore.batch();
        final end = offset + historyBatchSize < documents.length
            ? offset + historyBatchSize
            : documents.length;
        for (final document in documents.sublist(offset, end)) {
          batch.set(
            archiveMemberRef.collection(collectionName).doc(document.id),
            document.data(),
          );
        }
        await batch.commit();
      }
    }
  }

  Future<void> reactivateStudent({
    required String uid,
    required String name,
    required String identity,
    required String email,
    required String requestedClassCode,
  }) async {
    final settingsRef = _firestore.collection('class_settings').doc('app');
    final userRef = _firestore.collection('users').doc(uid);
    final pretestRekapRef = _firestore.collection('rekap_pretest').doc(uid);
    final posttestRekapRef = _firestore.collection('rekap_postest').doc(uid);
    final normalizedEmail = email.trim().toLowerCase();
    final registrationTimestamp = DateTime.now().toIso8601String();
    var sameClassDowngrade = false;

    try {
      final initialSettingsSnapshot = await settingsRef.get(
        const GetOptions(source: Source.server),
      );
      final initialSettings = initialSettingsSnapshot.data();
      final initialClassId =
          initialSettings?['class_id']?.toString().trim() ?? '';
      final initialClassCode =
          initialSettings?['active_code']?.toString().trim() ?? '';
      if (!initialSettingsSnapshot.exists ||
          initialSettings?['active'] == false ||
          initialClassId.isEmpty ||
          initialClassCode.isEmpty ||
          !sameClassCode(initialClassCode, requestedClassCode)) {
        throw const ClassArchiveException(
          'Kode kelas berubah atau tidak aktif. Periksa kembali lalu coba lagi.',
        );
      }

      final initialUserSnapshot = await userRef.get(
        const GetOptions(source: Source.server),
      );
      final initialProfile = initialUserSnapshot.data();
      final initialOldClassId =
          initialProfile?['class_id']?.toString().trim() ?? '';
      final initialRole = initialProfile?['role']?.toString().toLowerCase();
      if (initialProfile != null &&
          initialOldClassId != initialClassId &&
          initialRole != 'dosen' &&
          initialRole != null) {
        await archivePreviousPeriodHistory(
          uid: uid,
          classId: initialOldClassId,
          profile: initialProfile,
        );
      }

      await _firestore.runTransaction<void>((transaction) async {
        final settingsSnapshot = await transaction.get(settingsRef);
        final userSnapshot = await transaction.get(userRef);
        final pretestRekapSnapshot = await transaction.get(pretestRekapRef);
        final posttestRekapSnapshot = await transaction.get(posttestRekapRef);
        final settings = settingsSnapshot.data();
        final newClassId = settings?['class_id']?.toString().trim() ?? '';
        final newClassCode = settings?['active_code']?.toString().trim() ?? '';
        final oldProfile = userSnapshot.data();

        if (!settingsSnapshot.exists ||
            settings?['active'] == false ||
            newClassId.isEmpty ||
            newClassCode.isEmpty ||
            !sameClassCode(newClassCode, requestedClassCode)) {
          throw const ClassArchiveException(
            'Kode kelas berubah atau tidak aktif. Periksa kembali lalu coba lagi.',
          );
        }
        if (oldProfile == null) {
          if (pretestRekapSnapshot.exists || posttestRekapSnapshot.exists) {
            throw const ClassArchiveException(
              'Rekap lama tidak dapat dikaitkan dengan arsip kelas. Hubungi dosen sebelum bergabung.',
            );
          }
          transaction.set(userRef, {
            'uid': uid,
            'nama': name.trim(),
            'npm': identity.trim(),
            'nip': identity.trim(),
            'email': normalizedEmail,
            'role': 'mahasiswa',
            'class_id': newClassId,
            'class_code': newClassCode,
            'is_aktif': true,
            'waktu_daftar': registrationTimestamp,
            'periode_mulai': FieldValue.serverTimestamp(),
            'status_pretest': 'BELUM DIAMBIL',
            'status_posttest': 'BELUM DIAMBIL',
            'status_postest': 'BELUM DIAMBIL',
          });
          return;
        }

        final plan = planStudentReactivation(
          existingProfile: oldProfile,
          newClassId: newClassId,
          newClassCode: newClassCode,
        );
        if (plan == StudentReactivationPlan.alreadyActive) {
          throw const ClassArchiveException(
            'Akun sudah terdaftar pada kelas aktif. Silakan masuk.',
          );
        }
        if (plan == StudentReactivationPlan.downgradeAslabToStudent) {
          sameClassDowngrade = true;
          transaction.update(userRef, {'role': 'mahasiswa'});
          return;
        }
        if (plan != StudentReactivationPlan.startNewClassPeriod) {
          throw const ClassArchiveException(
            'Keanggotaan kelas belum cocok atau akun tidak aktif. Hubungi dosen untuk bantuan.',
          );
        }

        final oldClassId = oldProfile['class_id']?.toString().trim() ?? '';
        final oldClassCode = oldProfile['class_code']?.toString().trim() ?? '';
        final memberRef = _firestore
            .collection('class_archives')
            .doc(oldClassId)
            .collection('members')
            .doc(uid);
        transaction.set(memberRef, {
          'class_id': oldClassId,
          'class_code': oldClassCode,
          'profile': oldProfile,
          if (pretestRekapSnapshot.exists)
            'rekap_pretest': pretestRekapSnapshot.data(),
          if (posttestRekapSnapshot.exists)
            'rekap_postest': posttestRekapSnapshot.data(),
          'archived_at': FieldValue.serverTimestamp(),
          'archive_reason': 'reactivated',
        });

        transaction.update(userRef, {
          'uid': uid,
          'nama': name.trim(),
          'npm': identity.trim(),
          'nip': identity.trim(),
          'email': normalizedEmail,
          'role': 'mahasiswa',
          'class_id': newClassId,
          'class_code': newClassCode,
          'is_aktif': true,
          'waktu_daftar': registrationTimestamp,
          'periode_mulai': FieldValue.serverTimestamp(),
          ...academicResetFields(),
        });
        if (pretestRekapSnapshot.exists) {
          transaction.delete(pretestRekapRef);
        }
        if (posttestRekapSnapshot.exists) {
          transaction.delete(posttestRekapRef);
        }
      });
    } catch (error, stackTrace) {
      try {
        final settingsSnapshot = await settingsRef.get(
          const GetOptions(source: Source.server),
        );
        final savedSnapshot = await userRef.get(
          const GetOptions(source: Source.server),
        );
        final settings = settingsSnapshot.data();
        final saved = savedSnapshot.data();
        final createdOrRejoined = savedSnapshot.exists &&
            settings?['active'] != false &&
            saved?['role'] == 'mahasiswa' &&
            saved?['is_aktif'] == true &&
            saved?['waktu_daftar'] == registrationTimestamp &&
            saved?['nama'] == name.trim() &&
            saved?['npm'] == identity.trim() &&
            saved?['email'] == normalizedEmail &&
            saved?['class_id'] == settings?['class_id'] &&
            saved?['class_code'] == settings?['active_code'] &&
            sameClassCode(
              settings?['active_code']?.toString() ?? '',
              requestedClassCode,
            );
        final downgradedInSameClass = sameClassDowngrade &&
            savedSnapshot.exists &&
            settings?['active'] != false &&
            saved?['role'] == 'mahasiswa' &&
            saved?['is_aktif'] == true &&
            saved?['class_id'] == settings?['class_id'] &&
            saved?['class_code'] == settings?['active_code'];
        if (createdOrRejoined || downgradedInSameClass) return;
      } catch (verificationError, verificationStackTrace) {
        debugPrint(
          'Tidak dapat memverifikasi pemulihan akun mahasiswa: '
          '$verificationError\n$verificationStackTrace',
        );
      }

      debugPrint('Pemulihan akun mahasiswa gagal: $error\n$stackTrace');
      if (error is ClassArchiveException) rethrow;
      throw const ClassArchiveException(
        'Pemulihan akun belum dapat dipastikan tersimpan. Periksa koneksi lalu coba lagi.',
      );
    }
  }
}
