import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../class_period_history.dart';

const Color _archiveMaroon = Color(0xFF6B1D2F);
const Color _archiveBackground = Color(0xFFF9F6F6);

class ClassArchivesPage extends StatefulWidget {
  const ClassArchivesPage({super.key});

  @override
  State<ClassArchivesPage> createState() => _ClassArchivesPageState();
}

class _ClassArchivesPageState extends State<ClassArchivesPage> {
  bool _isCheckingAccess = true;
  bool _isDosen = false;

  @override
  void initState() {
    super.initState();
    _checkAccess();
  }

  Future<void> _checkAccess() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    var isDosen = false;
    if (uid != null) {
      try {
        final snapshot =
            await FirebaseFirestore.instance.collection('users').doc(uid).get();
        final profile = snapshot.data();
        isDosen = profile?['role'] == 'dosen' && profile?['is_aktif'] != false;
      } catch (error, stackTrace) {
        debugPrint('Gagal memeriksa akses arsip kelas: $error\n$stackTrace');
      }
    }

    if (!mounted) return;
    setState(() {
      _isCheckingAccess = false;
      _isDosen = isDosen;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _archiveBackground,
      appBar: AppBar(
        title: const Text('Arsip Kelas'),
        backgroundColor: _archiveMaroon,
        foregroundColor: Colors.white,
      ),
      body: _isCheckingAccess
          ? const Center(
              child: CircularProgressIndicator(color: _archiveMaroon),
            )
          : !_isDosen
              ? const Center(
                  child: Text('Arsip kelas hanya dapat diakses oleh dosen.'),
                )
              : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('class_archives')
                      .orderBy('archived_at', descending: true)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(
                        child: CircularProgressIndicator(
                          color: _archiveMaroon,
                        ),
                      );
                    }
                    if (snapshot.hasError) {
                      debugPrint(
                        'Gagal memuat arsip kelas: ${snapshot.error}',
                      );
                      return const Center(
                        child: Text('Arsip kelas belum dapat dimuat.'),
                      );
                    }

                    final archives = snapshot.data?.docs ?? [];
                    if (archives.isEmpty) {
                      return const Center(
                        child: Text('Belum ada arsip kelas.'),
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: archives.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final archive = archives[index];
                        final data = archive.data();
                        final code = data['class_code']?.toString() ?? '-';
                        final archivedAt = _readDate(data['archived_at']);
                        return Card(
                          child: ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xFFF1E8EC),
                              child: Icon(
                                Icons.archive_outlined,
                                color: _archiveMaroon,
                              ),
                            ),
                            title: Text(
                              'Kode Kelas $code',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              'Diarsipkan ${_formatDate(archivedAt)}',
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ClassArchiveDetailPage(
                                  archiveId: archive.id,
                                  classCode: code,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
    );
  }
}

class ClassArchiveDetailPage extends StatefulWidget {
  const ClassArchiveDetailPage({
    super.key,
    required this.archiveId,
    required this.classCode,
  });

  final String archiveId;
  final String classCode;

  @override
  State<ClassArchiveDetailPage> createState() => _ClassArchiveDetailPageState();
}

class _ClassArchiveDetailPageState extends State<ClassArchiveDetailPage> {
  late Future<List<_ArchivedMember>> _membersFuture;

  @override
  void initState() {
    super.initState();
    _membersFuture = _loadMembers();
  }

  Future<List<_ArchivedMember>> _loadMembers() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      throw StateError('Akses arsip kelas ditolak.');
    }
    final reviewer =
        await FirebaseFirestore.instance.collection('users').doc(uid).get();
    if (reviewer.data()?['role'] != 'dosen' ||
        reviewer.data()?['is_aktif'] == false) {
      throw StateError('Akses arsip kelas ditolak.');
    }

    final archiveRef = FirebaseFirestore.instance
        .collection('class_archives')
        .doc(widget.archiveId);
    final archive = await archiveRef.get();
    if (!archive.exists || archive.data()?['class_code'] != widget.classCode) {
      throw StateError('Arsip kelas tidak ditemukan.');
    }
    final archiveEndAt = _readDate(archive.data()?['archived_at']);

    final results = await Future.wait([
      FirebaseFirestore.instance
          .collection('users')
          .where('class_id', isEqualTo: widget.archiveId)
          .where('class_code', isEqualTo: widget.classCode)
          .get(),
      FirebaseFirestore.instance
          .collection('archived_users')
          .where('class_id', isEqualTo: widget.archiveId)
          .where('class_code', isEqualTo: widget.classCode)
          .get(),
      archiveRef.collection('members').get(),
    ]);

    final membersByUid = <String, _ArchivedMember>{};
    for (var sourceIndex = 0; sourceIndex < results.length; sourceIndex++) {
      final snapshot = results[sourceIndex];
      for (final document in snapshot.docs) {
        final raw = document.data();
        final profile = raw['profile'] is Map
            ? Map<String, dynamic>.from(raw['profile'] as Map)
            : raw;
        if (raw['rekap_pretest'] is Map) {
          profile['_rekap_pretest'] =
              Map<String, dynamic>.from(raw['rekap_pretest'] as Map);
        }
        if (raw['rekap_postest'] is Map) {
          profile['_rekap_postest'] =
              Map<String, dynamic>.from(raw['rekap_postest'] as Map);
        }
        final role = profile['role']?.toString().toLowerCase();
        if (role != 'mahasiswa' && role != 'aslab') continue;
        membersByUid[document.id] = _ArchivedMember(
          uid: document.id,
          archiveId: widget.archiveId,
          profile: profile,
          hasMemberSnapshot: sourceIndex == 2,
          archiveEndAt: _readDate(raw['archived_at']) ?? archiveEndAt,
        );
      }
    }

    final members = membersByUid.values.toList()
      ..sort((first, second) {
        final firstName = first.profile['nama']?.toString().toLowerCase() ?? '';
        final secondName =
            second.profile['nama']?.toString().toLowerCase() ?? '';
        return firstName.compareTo(secondName);
      });
    return members;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _archiveBackground,
      appBar: AppBar(
        title: Text('Arsip Kelas ${widget.classCode}'),
        backgroundColor: _archiveMaroon,
        foregroundColor: Colors.white,
      ),
      body: FutureBuilder<List<_ArchivedMember>>(
        future: _membersFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: _archiveMaroon),
            );
          }
          if (snapshot.hasError) {
            debugPrint('Gagal memuat anggota arsip: ${snapshot.error}');
            return const Center(
              child: Text('Data arsip kelas belum dapat dimuat.'),
            );
          }
          final members = snapshot.data ?? [];
          if (members.isEmpty) {
            return const Center(
              child: Text('Belum ada data mahasiswa atau aslab di arsip ini.'),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: members.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) => _ArchivedMemberTile(
              member: members[index],
            ),
          );
        },
      ),
    );
  }
}

class _ArchivedMember {
  const _ArchivedMember({
    required this.uid,
    required this.archiveId,
    required this.profile,
    required this.hasMemberSnapshot,
    required this.archiveEndAt,
  });

  final String uid;
  final String archiveId;
  final Map<String, dynamic> profile;
  final bool hasMemberSnapshot;
  final DateTime? archiveEndAt;
}

class _ArchivedMemberTile extends StatefulWidget {
  const _ArchivedMemberTile({required this.member});

  final _ArchivedMember member;

  @override
  State<_ArchivedMemberTile> createState() => _ArchivedMemberTileState();
}

class _ArchivedMemberTileState extends State<_ArchivedMemberTile> {
  bool _expanded = false;
  bool _loadingHistory = false;
  String? _historyError;
  List<Map<String, dynamic>> _history = const [];

  Future<void> _loadHistory() async {
    if (_loadingHistory || _history.isNotEmpty) return;
    setState(() {
      _loadingHistory = true;
      _historyError = null;
    });
    try {
      final firestore = FirebaseFirestore.instance;
      final userRef = firestore.collection('users').doc(widget.member.uid);
      final archiveMemberRef = firestore
          .collection('class_archives')
          .doc(widget.member.archiveId)
          .collection('members')
          .doc(widget.member.uid);
      Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> loadHistory(
        String collectionName,
      ) async {
        final archiveCollection = archiveMemberRef.collection(collectionName);
        final archived = widget.member.hasMemberSnapshot
            ? await archiveCollection.get()
            : null;
        if (archived != null && archived.docs.isNotEmpty) {
          return archived.docs;
        }
        final live = await userRef.collection(collectionName).get();
        return live.docs
            .where(
              (document) => isHistoryInPeriod(
                document.data(),
                startsAt: classPeriodStartedAt(widget.member.profile),
                endsAt: widget.member.archiveEndAt,
                includeUndated: true,
              ),
            )
            .toList();
      }

      final results = await Future.wait([
        loadHistory('riwayat_pretest'),
        loadHistory('riwayat_posttest'),
      ]);
      final history = <Map<String, dynamic>>[];
      for (var index = 0; index < results.length; index++) {
        for (final document in results[index]) {
          history.add({
            ...document.data(),
            'jenis': index == 0 ? 'Pretest' : 'Posttest',
          });
        }
      }
      history.sort((first, second) {
        final firstDate = _readDate(first['tanggal']);
        final secondDate = _readDate(second['tanggal']);
        if (firstDate == null || secondDate == null) return 0;
        return firstDate.compareTo(secondDate);
      });
      if (mounted) setState(() => _history = history);
    } catch (error, stackTrace) {
      debugPrint('Gagal memuat riwayat anggota arsip: $error\n$stackTrace');
      if (mounted) {
        setState(() => _historyError = 'Riwayat belum dapat dimuat.');
      }
    } finally {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.member.profile;
    final name = profile['nama']?.toString() ?? '-';
    final role = profile['role']?.toString().toLowerCase() == 'aslab'
        ? 'Aslab'
        : 'Mahasiswa';
    final identity =
        profile['npm']?.toString() ?? profile['nip']?.toString() ?? '-';

    return Card(
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0xFFF1E8EC),
          child: Text(
            _initials(name),
            style: const TextStyle(
              color: _archiveMaroon,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('$role · NPM/NIP $identity'),
        onExpansionChanged: (expanded) {
          setState(() => _expanded = expanded);
          if (expanded) _loadHistory();
        },
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _scoreRow('Pretest', profile['nilai_pretest'],
                    profile['status_pretest']),
                _scoreRow('Posttest', profile['nilai_posttest'],
                    profile['status_posttest']),
                _recapRow('Pretest', profile['_rekap_pretest']),
                _recapRow('Posttest', profile['_rekap_postest']),
                if (profile['jawaban_posttest'] is List)
                  for (final answer
                      in profile['jawaban_posttest'] as List<dynamic>)
                    if (answer is Map)
                      _PosttestAnswerTile(
                        answer: Map<String, dynamic>.from(answer),
                      ),
                if (_loadingHistory)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: _archiveMaroon,
                      ),
                    ),
                  )
                else if (_history.isNotEmpty) ...[
                  const Divider(),
                  const Text(
                    'Riwayat percobaan',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  for (final item in _history)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(item['jenis']?.toString() ?? 'Ujian'),
                      subtitle: Text(
                        'Nilai ${item['nilai'] ?? '-'} · '
                        '${item['status'] ?? '-'}',
                      ),
                    ),
                ] else if (_expanded && _historyError != null)
                  Text(
                    _historyError!,
                    style: const TextStyle(color: Colors.black54),
                  )
                else if (_expanded)
                  const Text(
                    'Tidak ada riwayat percobaan tambahan.',
                    style: TextStyle(color: Colors.black54),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _scoreRow(String label, dynamic score, dynamic status) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(
            score is num ? score.toString() : '-',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 10),
          Text(status?.toString() ?? 'BELUM DIAMBIL'),
        ],
      ),
    );
  }

  Widget _recapRow(String label, dynamic value) {
    if (value is! Map) return const SizedBox.shrink();
    final recap = Map<String, dynamic>.from(value);
    final completedAt = _readDate(recap['waktu_selesai']);
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text('$label selesai'),
      subtitle: Text(_formatDate(completedAt)),
    );
  }

  String _initials(String value) {
    final parts =
        value.trim().split(RegExp(r'\s+')).where((part) => part.isNotEmpty);
    final names = parts.toList();
    if (names.isEmpty) return '?';
    if (names.length == 1) return names.first[0].toUpperCase();
    return '${names.first[0]}${names.last[0]}'.toUpperCase();
  }
}

class _PosttestAnswerTile extends StatelessWidget {
  const _PosttestAnswerTile({required this.answer});

  final Map<String, dynamic> answer;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(answer['pertanyaan']?.toString() ?? 'Pertanyaan'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Jawaban: ${answer['jawaban_mahasiswa']?.toString() ?? '-'}'),
          if (answer['catatan_penilai']?.toString().trim().isNotEmpty == true)
            Text('Tanggapan: ${answer['catatan_penilai']}'),
        ],
      ),
    );
  }
}

DateTime? _readDate(dynamic value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return null;
}

String _formatDate(DateTime? value) {
  if (value == null) return '-';
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${twoDigits(value.day)}/${twoDigits(value.month)}/${value.year}';
}
