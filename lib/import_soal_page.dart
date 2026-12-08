import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'excel_question_import.dart';

class ImportSoalPage extends StatefulWidget {
  const ImportSoalPage({super.key});

  @override
  State<ImportSoalPage> createState() => _ImportSoalPageState();
}

class _ImportSoalPageState extends State<ImportSoalPage> {
  final Color maroonPrimary = const Color(0xFF6B1D2F);

  PlatformFile? _fileTerpilih;
  bool _isUploading = false;
  String _statusPesan = "";

  Future<void> _pilihFileExcel() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
        withData: true,
      );

      if (result != null && mounted) {
        setState(() {
          _fileTerpilih = result.files.first;
          _statusPesan = "File siap diimport!";
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _statusPesan = "❌ Gagal memilih file Excel.";
        });
      }
    }
  }

  Future<void> _prosesImportExcel() async {
    if (_fileTerpilih == null || _isUploading) return;

    setState(() {
      _isUploading = true;
      _statusPesan = "Sedang membaca file Excel...";
    });

    try {
      final bytes =
          await ExcelQuestionImportService.readSelectedFile(_fileTerpilih!);
      final importedCount = await ExcelQuestionImportService.importWorkbook(
        firestore: FirebaseFirestore.instance,
        bytes: bytes,
        isPosttest: false,
      );
      if (!mounted) return;
      setState(() {
        _fileTerpilih = null;
        _statusPesan =
            "🔥 BERHASIL! $importedCount soal Pretest tersimpan ke Bank Soal.";
      });
    } catch (error, stackTrace) {
      debugPrint('Gagal mengimpor soal Pretest: $error\n$stackTrace');
      if (mounted) {
        setState(() {
          _statusPesan =
              "❌ ${ExcelQuestionImportService.messageForError(error)}";
        });
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _unduhTemplate() async {
    try {
      final saved = await ExcelQuestionImportService.downloadTemplate(
        isPosttest: false,
      );
      if (mounted && saved) {
        setState(() => _statusPesan = 'TEMPLATE BERHASIL disimpan.');
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _statusPesan =
              '❌ Template gagal disimpan. Pilih lokasi penyimpanan yang tersedia lalu coba lagi.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9F6F6),
      appBar: AppBar(
        title: const Text("Import Massal Bank Soal",
            style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16)),
        backgroundColor: maroonPrimary,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Center(
          child: Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: Colors.grey.shade200),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.description_rounded,
                      size: 70, color: maroonPrimary),
                  const SizedBox(height: 16),
                  const Text(
                    "Format Template Excel",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "Pastikan file .xlsx memiliki urutan kolom berikut:\nKolom 1: No | Kolom 2: Pertanyaan | Kolom 3: Opsi A | Kolom 4: Opsi B | Kolom 5: Opsi C | Kolom 6: Opsi D | Kolom 7: Kunci Jawaban (A/B/C/D atau 0–3)",
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 24),
                  TextButton.icon(
                    onPressed: _isUploading ? null : _unduhTemplate,
                    icon: Icon(Icons.download_rounded, color: maroonPrimary),
                    label: Text(
                      'Unduh Template Pretest',
                      style: TextStyle(color: maroonPrimary),
                    ),
                  ),

                  // Tombol Pilih File
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: maroonPrimary),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 12),
                    ),
                    icon: Icon(Icons.file_upload_rounded, color: maroonPrimary),
                    label: Text("Pilih File Excel (.xlsx)",
                        style: TextStyle(
                            color: maroonPrimary, fontWeight: FontWeight.bold)),
                    onPressed: _isUploading ? null : _pilihFileExcel,
                  ),

                  if (_fileTerpilih != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      "📄 File Terpilih: ${_fileTerpilih!.name}",
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, color: Colors.teal),
                    ),
                    const SizedBox(height: 16),

                    // Tombol Eksekusi
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: maroonPrimary),
                        onPressed: _isUploading ? null : _prosesImportExcel,
                        child: _isUploading
                            ? const CircularProgressIndicator(
                                color: Colors.white)
                            : const Text("Mulai Import ke Firebase!",
                                style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold)),
                      ),
                    )
                  ],

                  if (_statusPesan.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text(
                      _statusPesan,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: _statusPesan.contains("❌")
                              ? Colors.red
                              : _statusPesan.contains("🔥")
                                  ? Colors.green
                                  : Colors.grey.shade800),
                    ),
                  ]
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
