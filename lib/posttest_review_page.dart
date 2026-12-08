import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'posttest_assessment_model.dart';
import 'posttest_assessment_repository.dart';

const Color _posttestMaroon = Color(0xFF6B1D2F);
const Color _posttestBackground = Color(0xFFF9F6F6);

class PosttestReviewPage extends StatefulWidget {
  final String studentId;

  const PosttestReviewPage({
    super.key,
    required this.studentId,
  });

  @override
  State<PosttestReviewPage> createState() => _PosttestReviewPageState();
}

class _PosttestReviewPageState extends State<PosttestReviewPage> {
  PosttestAssessmentSession? _session;
  List<PosttestAnswer> _answers = [];
  final Map<String, TextEditingController> _feedbackControllers = {};
  int _currentIndex = 0;
  bool _isLoading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadAssessment();
  }

  Future<void> _loadAssessment() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final session = await PosttestAssessmentRepository.loadPendingAssessment(
        widget.studentId,
      );
      if (!mounted) return;

      for (final controller in _feedbackControllers.values) {
        controller.dispose();
      }
      _feedbackControllers.clear();
      for (final answer in session.answers) {
        _feedbackControllers[answer.id] =
            TextEditingController(text: answer.feedback ?? '');
      }

      setState(() {
        _session = session;
        _answers = List.of(session.answers);
        _isLoading = false;
        _currentIndex = 0;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.toString();
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    for (final controller in _feedbackControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  bool get _allReviewed => canFinalizePosttestAnswers(_answers);

  void _updateFeedback(PosttestAnswer answer, String value) {
    final index = _answers.indexWhere((item) => item.id == answer.id);
    if (index < 0) return;
    setState(() {
      _answers[index] = _answers[index].copyWith(feedback: value);
    });
  }

  void _toggleReviewed(PosttestAnswer answer, bool reviewed) {
    final index = _answers.indexWhere((item) => item.id == answer.id);
    if (index < 0) return;
    setState(() {
      _answers[index] = _answers[index].copyWith(reviewed: reviewed);
    });
  }

  Future<void> _openFinalAssessment() async {
    final session = _session;
    if (session == null || !_allReviewed) return;

    FocusManager.instance.primaryFocus?.unfocus();
    final submitted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PosttestFinalAssessmentPage(
          session: session,
          answers: List.of(_answers),
        ),
      ),
    );

    if (submitted == true && mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _posttestBackground,
      appBar: AppBar(
        title: const Text(
          'Pemeriksaan Jawaban Posttest',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        backgroundColor: _posttestMaroon,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: _posttestMaroon),
            )
          : _loadError != null
              ? _buildLoadError()
              : _buildReview(),
    );
  }

  Widget _buildLoadError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: _posttestMaroon, size: 40),
            const SizedBox(height: 12),
            Text(_loadError!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _loadAssessment,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReview() {
    final session = _session!;
    final answer = _answers[_currentIndex];
    final reviewedCount = _answers.where((item) => item.reviewed).length;

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: _StudentSummaryCard(session: session),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Pemeriksaan $reviewedCount dari ${_answers.length}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      'Soal ${_currentIndex + 1} dari ${_answers.length}',
                      style: const TextStyle(
                        color: _posttestMaroon,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: reviewedCount / _answers.length,
                    minHeight: 6,
                    color: _posttestMaroon,
                    backgroundColor: const Color(0xFFE9E2E4),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Soal ${_currentIndex + 1}',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      _ReviewStatusPill(reviewed: answer.reviewed),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _ContentCard(
                    title: 'Pertanyaan',
                    icon: Icons.help_outline_rounded,
                    child: Text(
                      answer.question.isEmpty ? '-' : answer.question,
                      style: const TextStyle(height: 1.5),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _ContentCard(
                    title: 'Jawaban Mahasiswa',
                    icon: Icons.person_outline_rounded,
                    child: Text(
                      answer.studentAnswer.isEmpty
                          ? '(Tidak dijawab)'
                          : answer.studentAnswer,
                      style: const TextStyle(height: 1.5),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _ContentCard(
                    title: 'Tanggapan Penilai',
                    icon: Icons.rate_review_outlined,
                    child: TextField(
                      controller: _feedbackControllers[answer.id],
                      minLines: 4,
                      maxLines: null,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      textAlignVertical: TextAlignVertical.top,
                      onChanged: (value) => _updateFeedback(answer, value),
                      decoration: const InputDecoration(
                        hintText:
                            'Berikan koreksi, penjelasan, saran, atau apresiasi (opsional).',
                        border: OutlineInputBorder(),
                        alignLabelWithHint: true,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    value: answer.reviewed,
                    onChanged: (value) =>
                        _toggleReviewed(answer, value ?? false),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    activeColor: _posttestMaroon,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      'Tandai soal ini sudah diperiksa',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Tanggapan boleh dikosongkan; status pemeriksaan tetap harus ditandai.',
                    ),
                  ),
                ],
              ),
            ),
          ),
          _buildNavigation(),
        ],
      ),
    );
  }

  Widget _buildNavigation() {
    final isLast = _currentIndex == _answers.length - 1;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _currentIndex == 0
                    ? null
                    : () {
                        FocusManager.instance.primaryFocus?.unfocus();
                        setState(() => _currentIndex--);
                      },
                child: const Text('Sebelumnya'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: isLast
                  ? FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: _posttestMaroon,
                      ),
                      onPressed: _allReviewed ? _openFinalAssessment : null,
                      child: const Text('Penilaian Akhir'),
                    )
                  : FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: _posttestMaroon,
                      ),
                      onPressed: () {
                        FocusManager.instance.primaryFocus?.unfocus();
                        setState(() => _currentIndex++);
                      },
                      child: const Text('Selanjutnya'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class PosttestFinalAssessmentPage extends StatefulWidget {
  final PosttestAssessmentSession session;
  final List<PosttestAnswer> answers;

  const PosttestFinalAssessmentPage({
    super.key,
    required this.session,
    required this.answers,
  });

  @override
  State<PosttestFinalAssessmentPage> createState() =>
      _PosttestFinalAssessmentPageState();
}

class _PosttestFinalAssessmentPageState
    extends State<PosttestFinalAssessmentPage> {
  final TextEditingController _scoreController = TextEditingController();
  bool _isSubmitting = false;

  int? get _score => int.tryParse(_scoreController.text.trim());
  bool get _scoreIsValid => isValidPosttestScore(_score);

  @override
  void dispose() {
    _scoreController.dispose();
    super.dispose();
  }

  Future<void> _confirmAndSubmit() async {
    final score = _score;
    if (!_scoreIsValid || score == null || _isSubmitting) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Konfirmasi Penilaian'),
        content: Text(
          'Mahasiswa: ${widget.session.studentName}\n'
          'NIM: ${widget.session.studentNumber}\n'
          'Nilai akhir: $score\n\n'
          'Pastikan seluruh tanggapan dan nilai akhir sudah benar. '
          'Hasil penilaian yang telah dikirim bersifat final dan tidak dapat diubah kembali.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Periksa Kembali'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _posttestMaroon),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Ya, Kirim Nilai'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isSubmitting = true);
    try {
      await PosttestAssessmentRepository.finalizeAssessment(
        session: widget.session,
        answers: widget.answers,
        score: score,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengirim hasil penilaian: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final feedbackCount = posttestFeedbackCount(widget.answers);

    return Scaffold(
      backgroundColor: _posttestBackground,
      appBar: AppBar(
        title: const Text(
          'Penilaian Akhir',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        backgroundColor: _posttestMaroon,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _StudentSummaryCard(session: widget.session),
                    const SizedBox(height: 16),
                    _ContentCard(
                      title: 'Ringkasan pemeriksaan',
                      icon: Icons.fact_check_outlined,
                      child: Column(
                        children: [
                          _SummaryRow(
                            label: 'Jumlah pertanyaan',
                            value: '${widget.answers.length}',
                          ),
                          _SummaryRow(
                            label: 'Sudah diperiksa',
                            value:
                                '${widget.answers.where((answer) => answer.reviewed).length}',
                          ),
                          _SummaryRow(
                            label: 'Dengan tanggapan',
                            value: '$feedbackCount',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    _ContentCard(
                      title: 'Nilai akhir Posttest',
                      icon: Icons.grade_outlined,
                      child: TextField(
                        controller: _scoreController,
                        enabled: !_isSubmitting,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: false,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(3),
                        ],
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Masukkan nilai 0–100',
                          suffixText: '/ 100',
                          errorText: _scoreController.text.isEmpty ||
                                  _scoreIsValid
                              ? null
                              : 'Masukkan bilangan bulat dari 0 sampai 100.',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Nilai ditentukan secara manual berdasarkan keseluruhan kualitas jawaban. '
                      'Tidak ada skor per soal atau perhitungan otomatis.',
                      style: TextStyle(color: Colors.black54, height: 1.45),
                    ),
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _isSubmitting
                            ? null
                            : () => Navigator.of(context).pop(false),
                        child: const Text('Kembali Memeriksa'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _posttestMaroon,
                        ),
                        onPressed:
                            _scoreIsValid && !_isSubmitting ? _confirmAndSubmit : null,
                        icon: _isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.send_rounded),
                        label: Text(
                          _isSubmitting
                              ? 'Mengirim...'
                              : 'Kirim Hasil Penilaian',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StudentSummaryCard extends StatelessWidget {
  final PosttestAssessmentSession session;

  const _StudentSummaryCard({required this.session});

  @override
  Widget build(BuildContext context) {
    return _ContentCard(
      title: 'Identitas Mahasiswa',
      icon: Icons.person_outline_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            session.studentName,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 4),
          Text('NIM: ${session.studentNumber}'),
        ],
      ),
    );
  }
}

class _ContentCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;

  const _ContentCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: _posttestMaroon),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _ReviewStatusPill extends StatelessWidget {
  final bool reviewed;

  const _ReviewStatusPill({required this.reviewed});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: reviewed ? const Color(0xFFF1E8EC) : const Color(0xFFF0EEEE),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        reviewed ? 'Sudah diperiksa' : 'Belum diperiksa',
        style: TextStyle(
          color: reviewed ? _posttestMaroon : Colors.black54,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
