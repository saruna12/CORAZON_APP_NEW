import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart'; // ✅ BARU: Import library untuk buka link
import '../modul_access.dart';
import '../modul_search.dart';

class ModulPage extends StatefulWidget {
  const ModulPage({super.key});

  @override
  State<ModulPage> createState() => _ModulPageState();
}

class _ModulPageState extends State<ModulPage> {
  final Color maroonPrimary = const Color(0xFF6B1D2F);
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  final TextEditingController _judulController = TextEditingController();
  final TextEditingController _linkController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  int _retryCount = 0;
  Object? _lastLoggedModulError;
  bool _bolehMengelola = false;
  String? _rolePengguna;

  @override
  void initState() {
    super.initState();
    _loadHakKelolaModul();
  }

  @override
  void dispose() {
    _judulController.dispose();
    _linkController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadHakKelolaModul() async {
    final user = await FirebaseAuth.instance.authStateChanges().first;
    if (user == null) return;

    try {
      final profile = await _firestore.collection('users').doc(user.uid).get();
      final data = profile.data();
      final role = data?['role']?.toString();
      final bolehMengelola = profile.exists &&
          canManageModul(
            role,
            isActive: data?['is_aktif'] != false,
          );
      if (mounted && FirebaseAuth.instance.currentUser?.uid == user.uid) {
        setState(() {
          _rolePengguna = role;
          _bolehMengelola = bolehMengelola;
        });
      }
    } catch (error, stackTrace) {
      debugPrint(
        'Gagal memeriksa role modul untuk UID ${user.uid}: '
        '$error\n$stackTrace',
      );
    }
  }

  String? _normalisasiLinkMateri(String rawLink) {
    final trimmed = rawLink.trim();
    if (trimmed.isEmpty) return null;

    final embeddedUrl =
        RegExp(r'https?://[^\s]+', caseSensitive: false).firstMatch(trimmed);
    if (embeddedUrl == null && RegExp(r'\s').hasMatch(trimmed)) return null;
    final candidate = (embeddedUrl?.group(0) ?? trimmed)
        .replaceFirst(RegExp(r'[,.;)\]}]+$'), '');
    final withScheme =
        RegExp(r'^https?://', caseSensitive: false).hasMatch(candidate)
            ? candidate
            : 'https://$candidate';
    final uri = Uri.tryParse(withScheme);
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.host.contains(' ') ||
        !['http', 'https'].contains(uri.scheme.toLowerCase())) {
      return null;
    }
    return uri.toString();
  }

  String? _resolveLinkMateri(Map<String, dynamic> data) {
    for (final field in ['link_materi', 'link', 'deskripsi']) {
      final value = data[field]?.toString().trim();
      if (value == null || value.isEmpty) continue;
      final link = _normalisasiLinkMateri(value);
      if (link != null) return link;
    }
    return null;
  }

  DateTime? _waktuPembuatanModul(Map<String, dynamic> data) {
    final value = data['created_at'];
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  Future<void> _bukaLinkMateri(String linkMateri) async {
    final messenger = ScaffoldMessenger.of(context);
    final normalizedLink = _normalisasiLinkMateri(linkMateri);
    if (normalizedLink == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Tautan materi tidak valid.')),
      );
      return;
    }

    try {
      final launched = await launchUrl(
        Uri.parse(normalizedLink),
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Tautan materi tidak dapat dibuka.')),
        );
      }
    } catch (error, stackTrace) {
      debugPrint('Gagal membuka tautan materi: $error\n$stackTrace');
      messenger.showSnackBar(
        const SnackBar(content: Text('Tautan materi tidak dapat dibuka.')),
      );
    }
  }

  Future<void> _showModulForm({
    String? docId,
    String? currentJudul,
    Map<String, dynamic>? currentData,
  }) async {
    if (docId != null) {
      _judulController.text = currentJudul ?? "";
      _linkController.text =
          currentData == null ? '' : _resolveLinkMateri(currentData) ?? '';
    } else {
      _judulController.clear();
      _linkController.clear();
    }

    final formKey = GlobalKey<FormState>();
    var isSaving = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(docId == null ? 'Tambah Modul Baru' : 'Edit Modul'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _judulController,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Judul Modul',
                      hintText: 'Contoh: Anatomi Jantung',
                      isDense: true,
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Judul modul wajib diisi.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _linkController,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'Link Materi',
                      hintText: 'https://...',
                      isDense: true,
                    ),
                    validator: (value) =>
                        value == null || _normalisasiLinkMateri(value) == null
                            ? 'Masukkan tautan http atau https yang valid.'
                            : null,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Pastikan tautan dapat diakses.',
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: maroonPrimary,
                foregroundColor: Colors.white,
              ),
              onPressed: isSaving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      final link =
                          _normalisasiLinkMateri(_linkController.text)!;
                      setDialogState(() => isSaving = true);
                      final messenger = ScaffoldMessenger.of(context);

                      try {
                        if (docId == null) {
                          await _firestore
                              .collection('modul_pembelajaran')
                              .add({
                            'judul': _judulController.text.trim(),
                            'link_materi': link,
                            'deskripsi': link,
                            'created_at': FieldValue.serverTimestamp(),
                          });
                        } else {
                          await _firestore
                              .collection('modul_pembelajaran')
                              .doc(docId)
                              .update({
                            'judul': _judulController.text.trim(),
                            'link_materi': link,
                          });
                        }

                        if (!dialogContext.mounted) return;
                        Navigator.pop(dialogContext);
                        if (mounted) {
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                docId == null
                                    ? 'Modul berhasil ditambahkan.'
                                    : 'Modul berhasil diperbarui.',
                              ),
                            ),
                          );
                        }
                      } on FirebaseException catch (error, stackTrace) {
                        debugPrint(
                          'Gagal menyimpan modul untuk UID '
                          '${FirebaseAuth.instance.currentUser?.uid} '
                          'dengan role $_rolePengguna (${error.code}): '
                          '${error.message}\n$stackTrace',
                        );
                        if (dialogContext.mounted) {
                          setDialogState(() => isSaving = false);
                        }
                        if (mounted) {
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                error.code == 'permission-denied'
                                    ? 'Firebase menolak penyimpanan modul. Periksa role dosen/aslab dan Firestore Rules yang aktif.'
                                    : 'Modul gagal disimpan. Periksa koneksi lalu coba kembali.',
                              ),
                            ),
                          );
                        }
                      } catch (error, stackTrace) {
                        debugPrint(
                            'Gagal menyimpan modul: $error\n$stackTrace');
                        if (dialogContext.mounted) {
                          setDialogState(() => isSaving = false);
                        }
                        if (mounted) {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Modul gagal disimpan. Periksa kembali data lalu coba lagi.',
                              ),
                            ),
                          );
                        }
                      }
                    },
              child: isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Simpan Modul'),
            ),
          ],
        ),
      ),
    );
  }

  void _deleteModul(String docId) async {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Hapus Modul"),
        content: const Text("Apakah kamu yakin ingin menghapus modul ini?"),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text("Batal")),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              final navigator = Navigator.of(dialogContext);
              final scaffoldMessenger = ScaffoldMessenger.of(context);

              try {
                await _firestore
                    .collection('modul_pembelajaran')
                    .doc(docId)
                    .delete();

                navigator.pop();
                scaffoldMessenger.showSnackBar(
                  const SnackBar(content: Text("Modul berhasil dihapus!")),
                );
              } on FirebaseException catch (error, stackTrace) {
                debugPrint(
                  'Gagal menghapus modul untuk UID '
                  '${FirebaseAuth.instance.currentUser?.uid} '
                  'dengan role $_rolePengguna (${error.code}): '
                  '${error.message}\n$stackTrace',
                );
                scaffoldMessenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      error.code == 'permission-denied'
                          ? 'Firebase menolak penghapusan modul. Periksa role dosen/aslab dan Firestore Rules yang aktif.'
                          : 'Modul gagal dihapus. Silakan coba kembali.',
                    ),
                  ),
                );
              } catch (error, stackTrace) {
                debugPrint('Gagal menghapus modul: $error\n$stackTrace');
                scaffoldMessenger.showSnackBar(
                  const SnackBar(
                    content: Text('Modul gagal dihapus. Silakan coba kembali.'),
                  ),
                );
              }
            },
            child: const Text("Hapus", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9F6F6),
      appBar: AppBar(
        title: const Text("Modul Pembelajaran",
            style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16)),
        backgroundColor: maroonPrimary,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
      ),
      floatingActionButton: _bolehMengelola
          ? FloatingActionButton(
              backgroundColor: maroonPrimary,
              onPressed: () => _showModulForm(),
              child: const Icon(Icons.add, color: Colors.white),
            )
          : null,
      body: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, authSnapshot) {
          if (authSnapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (authSnapshot.hasError) {
            debugPrint(
                'Gagal memeriksa sesi login modul: ${authSnapshot.error}');
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Modul belum dapat dimuat. Silakan coba kembali.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          if (authSnapshot.data == null) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Sesi login tidak tersedia. Silakan masuk kembali.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onChanged: (value) {
                    setState(() => _searchQuery = value.trim().toLowerCase());
                  },
                  decoration: InputDecoration(
                    hintText: 'Cari modul atau materi...',
                    prefixIcon:
                        Icon(Icons.search_rounded, color: maroonPrimary),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Hapus pencarian',
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                            icon: const Icon(Icons.close_rounded),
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
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  key: ValueKey(_retryCount),
                  stream:
                      _firestore.collection('modul_pembelajaran').snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      if (!identical(_lastLoggedModulError, snapshot.error)) {
                        _lastLoggedModulError = snapshot.error;
                        debugPrint('Gagal memuat koleksi modul_pembelajaran: '
                            '${snapshot.error}');
                      }
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'Modul belum dapat dimuat. Silakan coba kembali.',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _retryCount++;
                                    _lastLoggedModulError = null;
                                  });
                                },
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('Coba lagi'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    final documents = [...?snapshot.data?.docs];
                    documents.sort((first, second) {
                      final firstDate = _waktuPembuatanModul(first.data());
                      final secondDate = _waktuPembuatanModul(second.data());
                      if (firstDate == null) return secondDate == null ? 0 : 1;
                      if (secondDate == null) return -1;
                      return secondDate.compareTo(firstDate);
                    });
                    if (documents.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24.0),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.menu_book,
                                  size: 80, color: Colors.grey),
                              const SizedBox(height: 16),
                              const Text(
                                'Modul Belum Tersedia',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _bolehMengelola
                                    ? 'Silakan klik tombol + untuk menambahkan modul materi.'
                                    : 'Pengelola laboratorium belum mengunggah materi. Harap tunggu atau hubungi tim akademis.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.grey,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    final filteredDocuments = documents
                        .where((document) => matchesModulSearchQuery(
                              document.data(),
                              _searchQuery,
                            ))
                        .toList();
                    if (filteredDocuments.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.search_off_rounded,
                                  size: 48, color: Colors.grey.shade500),
                              const SizedBox(height: 12),
                              const Text(
                                'Modul tidak ditemukan',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Tidak ada modul atau materi yang cocok dengan "${_searchController.text.trim()}".',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.black54),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: filteredDocuments.length,
                      itemBuilder: (context, index) {
                        final doc = filteredDocuments[index];
                        final data = doc.data();
                        final judul =
                            data['judul']?.toString() ?? 'Tanpa Judul';
                        final linkMateri = _resolveLinkMateri(data);

                        return Card(
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(
                                color: Colors.grey.shade200, width: 1),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            leading: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: maroonPrimary.withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.menu_book_rounded,
                                color: maroonPrimary,
                                size: 24,
                              ),
                            ),
                            title: Text(
                              judul,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Text(
                              linkMateri == null
                                  ? 'Link materi belum tersedia.'
                                  : 'Materi pembelajaran',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.black54,
                              ),
                            ),
                            trailing: _bolehMengelola
                                ? Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(
                                          Icons.edit_rounded,
                                          color: Colors.blue,
                                          size: 20,
                                        ),
                                        onPressed: () => _showModulForm(
                                          docId: doc.id,
                                          currentJudul: data['judul'],
                                          currentData: data,
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.delete_rounded,
                                          color: Colors.red,
                                          size: 20,
                                        ),
                                        onPressed: () => _deleteModul(doc.id),
                                      ),
                                    ],
                                  )
                                : TextButton.icon(
                                    onPressed: linkMateri == null
                                        ? null
                                        : () => _bukaLinkMateri(linkMateri),
                                    icon: const Icon(
                                      Icons.open_in_new_rounded,
                                      size: 16,
                                    ),
                                    label: const Text('Buka Materi'),
                                  ),
                            onTap: () {
                              if (linkMateri != null) {
                                _bukaLinkMateri(linkMateri);
                              }
                            },
                          ),
                        );
                      },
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
}
