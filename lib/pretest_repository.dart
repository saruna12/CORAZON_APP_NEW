import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'excel_question_import.dart';
import 'posttest_assessment_repository.dart';

class PretestRepositoryException implements Exception {
  final String message;
  const PretestRepositoryException(this.message);
  @override
  String toString() => message;
}

class PretestRepository {
  // 📡 Pemantau Status Live Pretest & Posttest
  static final ValueNotifier<bool> statusPretestLive =
      ValueNotifier<bool>(false);
  static final ValueNotifier<String> kunciPretestLive =
      ValueNotifier<String>("");

  static final ValueNotifier<bool> statusPosttestLive =
      ValueNotifier<bool>(false);
  static final ValueNotifier<String> kunciPosttestLive =
      ValueNotifier<String>("");

  static final ValueNotifier<int> jumlahSoalPretestLive = ValueNotifier<int>(5);
  static final ValueNotifier<int> jumlahSoalPosttestLive =
      ValueNotifier<int>(5);
  static const int durasiPretestDefaultDetik = 30;
  static const int durasiPosttestDefaultDetik = 10 * 60;
  static final ValueNotifier<int> durasiPretestLive =
      ValueNotifier<int>(durasiPretestDefaultDetik);
  static final ValueNotifier<int> durasiPosttestLive =
      ValueNotifier<int>(durasiPosttestDefaultDetik);

  // ValueNotifier kompatibilitas lama
  static final ValueNotifier<bool> statusUjianLive = statusPretestLive;

  // 1. Fungsi untuk Dosen: Mengubah Status ON/OFF Ujian & Token Pretest di Firestore
  static Future<bool> ubahStatusUjian(bool statusBaru,
      {String? kunciAkses}) async {
    try {
      final firestore = FirebaseFirestore.instance;
      final ref = firestore.collection('bank_soal').doc('kontrol_pretest');
      final available = statusBaru ? await hitungSoalValidPretest() : null;
      await firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(ref);
        final data = snapshot.data();
        final count = data?['jumlah_soal'] is num
            ? (data!['jumlah_soal'] as num).toInt()
            : 5;
        if (statusBaru && available != null) {
          if (count <= 0 || count > available) {
            throw PretestRepositoryException(
              'Konfigurasi tidak valid: tersedia $available soal, '
              'sedangkan Pretest dikonfigurasi $count soal.',
            );
          }
        }

        final update = <String, dynamic>{
          'is_aktif': statusBaru,
          'jumlah_soal': count,
          'durasi_detik': data?['durasi_detik'] is num
              ? (data!['durasi_detik'] as num).toInt()
              : durasiPretestDefaultDetik,
          'updated_at': FieldValue.serverTimestamp(),
        };
        if (kunciAkses != null) update['kunci_akses'] = kunciAkses.trim();
        transaction.set(ref, update, SetOptions(merge: true));
      });

      statusPretestLive.value = statusBaru;
      if (kunciAkses != null) kunciPretestLive.value = kunciAkses.trim();
      return true;
    } on PretestRepositoryException catch (e) {
      debugPrint(e.message);
      return false;
    } catch (e) {
      debugPrint("Gagal mengubah status akses ujian pretest: $e");
      return false;
    }
  }

  // 1b. Fungsi untuk Dosen: Mengubah Status ON/OFF Ujian & Token Posttest di Firestore
  static Future<bool> ubahStatusPosttest(bool statusBaru,
      {String? kunciAkses}) async {
    try {
      final firestore = FirebaseFirestore.instance;
      final ref = firestore.collection('bank_soal').doc('kontrol_posttest');
      final available = statusBaru ? await hitungSoalValidPosttest() : null;
      await firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(ref);
        final data = snapshot.data();
        final count = data?['jumlah_soal'] is num
            ? (data!['jumlah_soal'] as num).toInt()
            : 5;
        if (statusBaru && available != null) {
          if (count <= 0 || count > available) {
            throw PretestRepositoryException(
              'Konfigurasi tidak valid: tersedia $available soal, '
              'sedangkan Posttest dikonfigurasi $count soal.',
            );
          }
        }

        final update = <String, dynamic>{
          'is_aktif': statusBaru,
          'jumlah_soal': count,
          'durasi_detik': data?['durasi_detik'] is num
              ? (data!['durasi_detik'] as num).toInt()
              : durasiPosttestDefaultDetik,
          'updated_at': FieldValue.serverTimestamp(),
        };
        if (kunciAkses != null) update['kunci_akses'] = kunciAkses.trim();
        transaction.set(ref, update, SetOptions(merge: true));
      });

      statusPosttestLive.value = statusBaru;
      if (kunciAkses != null) kunciPosttestLive.value = kunciAkses.trim();
      return true;
    } on PretestRepositoryException catch (e) {
      debugPrint(e.message);
      return false;
    } catch (e) {
      debugPrint("Gagal mengubah status akses ujian posttest: $e");
      return false;
    }
  }

  // 2. Fungsi untuk Mahasiswa: Standby dengerin perubahan sakelar Dosen (Real-time)
  static void listenStatusUjian() {
    // Listen Pretest
    FirebaseFirestore.instance
        .collection('bank_soal')
        .doc('kontrol_pretest')
        .snapshots()
        .listen((snapshot) {
      if (snapshot.exists && snapshot.data() != null) {
        var data = snapshot.data() as Map<String, dynamic>;
        statusPretestLive.value = data['is_aktif'] ?? false;
        kunciPretestLive.value = data['kunci_akses'] ?? "";
        jumlahSoalPretestLive.value = data['jumlah_soal'] is num
            ? (data['jumlah_soal'] as num).toInt()
            : 5;
        durasiPretestLive.value = data['durasi_detik'] is num
            ? (data['durasi_detik'] as num).toInt()
            : durasiPretestDefaultDetik;
      }
    });

    // Listen Posttest
    FirebaseFirestore.instance
        .collection('bank_soal')
        .doc('kontrol_posttest')
        .snapshots()
        .listen((snapshot) {
      if (snapshot.exists && snapshot.data() != null) {
        var data = snapshot.data() as Map<String, dynamic>;
        statusPosttestLive.value = data['is_aktif'] ?? false;
        kunciPosttestLive.value = data['kunci_akses'] ?? "";
        jumlahSoalPosttestLive.value = data['jumlah_soal'] is num
            ? (data['jumlah_soal'] as num).toInt()
            : 5;
        durasiPosttestLive.value = data['durasi_detik'] is num
            ? (data['durasi_detik'] as num).toInt()
            : durasiPosttestDefaultDetik;
      }
    });
  }

  static Future<int> hitungSoalValidPretest() async {
    final snapshot = await FirebaseFirestore.instance
        .collection('bank_soal')
        .doc('paket_utama_pretest')
        .collection('daftar_soal')
        .get();
    return snapshot.docs.where((doc) {
      final data = doc.data();
      final pertanyaan = data['pertanyaan']?.toString().trim() ?? '';
      final opsi = data['opsi'];
      return pertanyaan.isNotEmpty &&
          opsi is List &&
          opsi.isNotEmpty &&
          (data['jawaban_benar'] is num);
    }).length;
  }

  static Future<int> hitungSoalValidPosttest() async {
    final snapshot = await FirebaseFirestore.instance
        .collection('bank_soal')
        .doc('paket_utama_posttest')
        .collection('daftar_soal')
        .where('tipe', isEqualTo: 'essay')
        .get();
    return snapshot.docs.where((doc) {
      final data = doc.data();
      return data['pertanyaan']?.toString().trim().isNotEmpty == true;
    }).length;
  }

  static Future<int> ambilJumlahSoal({required bool isPretest}) async {
    final controlDoc = isPretest ? 'kontrol_pretest' : 'kontrol_posttest';
    final snapshot = await FirebaseFirestore.instance
        .collection('bank_soal')
        .doc(controlDoc)
        .get();
    final value = snapshot.data()?['jumlah_soal'];
    return value is num ? value.toInt() : 5;
  }

  static Future<int> ambilDurasiDetik({required bool isPretest}) async {
    final controlDoc = isPretest ? 'kontrol_pretest' : 'kontrol_posttest';
    final snapshot = await FirebaseFirestore.instance
        .collection('bank_soal')
        .doc(controlDoc)
        .get();
    final value = snapshot.data()?['durasi_detik'];
    if (value is num && value.toInt() > 0) return value.toInt();
    return isPretest ? durasiPretestDefaultDetik : durasiPosttestDefaultDetik;
  }

  static Future<String?> simpanJumlahSoal({
    required bool isPretest,
    required int jumlah,
    int? durasiDetik,
  }) async {
    final firestore = FirebaseFirestore.instance;
    final controlDoc = isPretest ? 'kontrol_pretest' : 'kontrol_posttest';
    final available = isPretest
        ? await hitungSoalValidPretest()
        : await hitungSoalValidPosttest();
    if (jumlah <= 0) return 'Jumlah soal harus berupa bilangan bulat positif.';
    if (jumlah > available) {
      return 'Jumlah soal melebihi bank soal. Tersedia $available soal valid.';
    }
    final finalDuration =
        durasiDetik ?? await ambilDurasiDetik(isPretest: isPretest);
    if (finalDuration <= 0) {
      return 'Durasi pengerjaan harus lebih dari nol.';
    }

    final ref = firestore.collection('bank_soal').doc(controlDoc);
    try {
      await firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(ref);
        final isOpen = snapshot.data()?['is_aktif'] == true;
        if (isOpen) {
          throw const PretestRepositoryException(
            'Pengaturan terkunci karena sesi ujian sedang dibuka.',
          );
        }
        transaction.set(
            ref,
            {
              'jumlah_soal': jumlah,
              'durasi_detik': finalDuration,
              'updated_at': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true));
      });
      if (isPretest) {
        jumlahSoalPretestLive.value = jumlah;
        durasiPretestLive.value = finalDuration;
      } else {
        jumlahSoalPosttestLive.value = jumlah;
        durasiPosttestLive.value = finalDuration;
      }
      return null;
    } on PretestRepositoryException catch (e) {
      return e.message;
    } catch (_) {
      return 'Pengaturan gagal disimpan. Periksa koneksi dan izin Firebase.';
    }
  }

  // 3. ✅ FIX: Simpan nilai ke users/{uid} agar beranda bisa baca langsung
  static Future<bool> simpanHasilPretest({
    required String userId,
    required int nilai,
    required String status,
    int? durasiDetik, // ✅ TAMBAHAN: durasi pengerjaan pretest (opsional)
    int? jumlahSoal,
    List<String>? idSoal,
  }) async {
    try {
      await FirebaseFirestore.instance.collection('users').doc(userId).set({
        'nilai_pretest': nilai,
        'status_pretest': status,
        'waktu_pretest': FieldValue.serverTimestamp(),
        if (durasiDetik != null) 'durasi_pretest': durasiDetik,
        if (jumlahSoal != null) 'jumlah_soal_pretest': jumlahSoal,
        if (idSoal != null) 'id_soal_pretest': idSoal,
      }, SetOptions(merge: true));

      debugPrint("Nilai pretest mahasiswa $userId berhasil direkam!");
      return true;
    } catch (e) {
      debugPrint("Gagal menyimpan nilai pretest ke database: $e");
      return false;
    }
  }

  // 4. ✅ Simpan nilai posttest ke users/{uid} (menggunakan dua 't' secara standar)
  static Future<bool> simpanHasilPosttest({
    required String userId,
    required int nilai,
    required String status,
    int? durasiDetik, // ✅ TAMBAHAN: durasi pengerjaan posttest (opsional)
  }) async {
    try {
      await FirebaseFirestore.instance.collection('users').doc(userId).set({
        'nilai_posttest': nilai,
        'status_posttest': status,
        'waktu_posttest': FieldValue.serverTimestamp(),
        if (durasiDetik != null) 'durasi_posttest': durasiDetik,
      }, SetOptions(merge: true));

      debugPrint("Nilai posttest mahasiswa $userId berhasil direkam!");
      return true;
    } catch (e) {
      debugPrint("Gagal menyimpan nilai posttest ke database: $e");
      return false;
    }
  }

  static Future<bool> simpanJawabanEssayPosttest({
    required String userId,
    required List<Map<String, dynamic>> jawaban,
    required int durasiDetik,
    int? durasiUjianDetik,
  }) async {
    try {
      await PosttestAssessmentRepository.submitStudentAnswers(
        studentId: userId,
        answers: jawaban,
        durationSeconds: durasiDetik,
        attemptDurationSeconds: durasiUjianDetik,
      );

      debugPrint('Jawaban essay posttest mahasiswa $userId berhasil direkam!');
      return true;
    } catch (e) {
      debugPrint('Gagal menyimpan jawaban essay posttest ($userId): $e');
      return false;
    }
  }

  // 5. Fungsi Import Excel Massal ke Firebase
  static Future<void> importMassalBankSoal(List<List<dynamic>> rows) async {
    final questions = ExcelQuestionImportService.parsePretestRows(rows);
    final importedCount = await ExcelQuestionImportService.saveQuestions(
      firestore: FirebaseFirestore.instance,
      packageId: 'paket_utama_pretest',
      questions: questions,
    );
    debugPrint('$importedCount soal Pretest berhasil diimpor.');
  }

  // 6. Durasi tetap untuk satu sesi pretest.
  static Future<int> hitungDurasiPretestDetik() async {
    return ambilDurasiDetik(isPretest: true);
  }

  static Future<int> hitungDurasiPosttestDetik() async {
    return ambilDurasiDetik(isPretest: false);
  }
}
