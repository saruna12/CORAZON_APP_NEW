import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'; // ✅ Untuk kIsWeb
import 'package:firebase_core/firebase_core.dart';
import 'splash_screen.dart';
import 'pretest_repository.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ✅ FIX: Pisahkan config Firebase untuk Web dan Android
  if (kIsWeb) {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: 'AIzaSyAHBEjOlLQGwcaa6kiQP86pFe3bvuWAfvs',
        appId:
            '1:413923570150:web:XXXXXXXXXXXXXXXX', // ← Ganti dengan Web App ID kamu
        messagingSenderId: '413923570150',
        projectId: 'corazon-9a8c7',
        authDomain: 'corazon-9a8c7.firebaseapp.com',
        storageBucket: 'corazon-9a8c7.appspot.com',
      ),
    );
  } else {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: 'AIzaSyAHBEjOlLQGwcaa6kiQP86pFe3bvuWAfvs',
        appId: '1:413923570150:android:db1be88c3ca475e9d06627',
        messagingSenderId: '413923570150',
        projectId: 'corazon-9a8c7',
      ),
    );
  }

  // Aktifkan pendengar status ujian sejak aplikasi dibuka
  PretestRepository.listenStatusUjian();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // ❌ DIHAPUS: jalankanTesFirebase() sebelumnya dipanggil di dalam
  // build(), padahal build() bisa terpanggil berkali-kali (rotate layar,
  // rebuild widget, dsb). Setiap kali itu terjadi, kode lama menambah
  // 1 dokumen sampah baru ke collection 'users' -- collection yang sama
  // dipakai untuk menyimpan data role mahasiswa/aslab/dosen. Dokumen
  // sampah ini tidak punya field 'role', sehingga bisa mengacaukan query
  // di UserManagementPage dan perhitungan ringkasan di DosenBerandaPage.

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Corazon App',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primaryColor: const Color(0xFF801A24),
        appBarTheme: const AppBarTheme(
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        inputDecorationTheme: InputDecorationTheme(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFF6B1D2F), width: 1.5),
          ),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFFE0E0E0)),
          ),
        ),
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
            TargetPlatform.iOS: FadeUpwardsPageTransitionsBuilder(),
            TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
            TargetPlatform.macOS: FadeUpwardsPageTransitionsBuilder(),
            TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
          },
        ),
      ),
      home: const SplashScreen(),
    );
  }
}
