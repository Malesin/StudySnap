import 'dart:async';

import 'package:flutter/material.dart';

import '../models/studysnap_models.dart';
import '../services/studysnap_storage.dart';
import '../services/tryout_service.dart';
import '../theme/app_theme.dart';

enum _TryoutPhase { setup, exam, result }

/// Jenis ujian yang bisa disimulasikan.
class TryoutMode {
  final String code;
  final String title;
  final IconData icon;

  const TryoutMode(this.code, this.title, this.icon);

  static const List<TryoutMode> all = [
    TryoutMode('UTS', 'Ujian Tengah Semester', Icons.event_note_rounded),
    TryoutMode('UAS', 'Ujian Akhir Semester', Icons.school_rounded),
    TryoutMode('Latihan', 'Latihan Bebas', Icons.fitness_center_rounded),
  ];
}

/// Simulasi Ujian (Tryout): gabungan soal beberapa mata kuliah dengan satu
/// timer global, navigasi soal, dan pembahasan setelah dikumpulkan.
class TryoutScreen extends StatefulWidget {
  /// Paket belajar yang bisa dipilih. Jika null, dimuat dari penyimpanan lokal.
  final List<CourseStudySet>? courses;

  const TryoutScreen({super.key, this.courses});

  @override
  State<TryoutScreen> createState() => _TryoutScreenState();
}

class _TryoutScreenState extends State<TryoutScreen> {
  static const List<int> _durationOptions = [5, 10, 15, 30, 45, 60, 90, 120];

  _TryoutPhase _phase = _TryoutPhase.setup;
  List<CourseStudySet> _courses = [];
  bool _loading = true;
  List<TryoutAttempt> _history = [];

  // Pengaturan
  final Set<String> _selectedIds = {};
  TryoutMode _mode = TryoutMode.all.first;
  int _questionCount = 10;
  int _durationMinutes = 15;
  bool _durationTouched = false;

  // Sesi ujian
  List<TryoutQuestion> _questions = [];
  final Map<int, int> _answers = {};
  final Set<int> _flagged = {};
  int _current = 0;
  int _remainingSeconds = 0;
  int _totalSeconds = 0;
  Timer? _timer;
  bool _timeUp = false;
  TryoutResult? _result;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final courses = widget.courses ?? await StudySnapStorage.loadCourses();
    List<TryoutAttempt> history = [];
    try {
      history = await TryoutService.loadHistory();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _courses = courses;
      _history = history;
      _selectedIds
        ..clear()
        ..addAll(courses.where((c) => c.quizzes.isNotEmpty).map((c) => c.id));
      _loading = false;
      _normalizeCounts();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  List<CourseStudySet> get _selectedSets =>
      _courses.where((c) => _selectedIds.contains(c.id)).toList();

  int get _available => TryoutService.availableQuestionCount(_selectedSets);

  List<int> get _countOptions {
    final available = _available;
    final opts = [5, 10, 20, 30, 50].where((n) => n < available).toList();
    if (available > 0) opts.add(available);
    return opts;
  }

  void _normalizeCounts() {
    final available = _available;
    if (available == 0) {
      _questionCount = 0;
    } else if (_questionCount <= 0 || _questionCount > available) {
      _questionCount = available < 10 ? available : 10;
    }
    if (!_durationTouched) {
      // Saran: ±1,5 menit per soal, dibulatkan ke opsi terdekat ke atas.
      final suggested = (_questionCount * 1.5).ceil();
      _durationMinutes = _durationOptions.firstWhere(
        (d) => d >= suggested,
        orElse: () => _durationOptions.last,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Alur ujian
  // ---------------------------------------------------------------------------

  void _startExam() {
    final pool = TryoutService.buildQuestionPool(
      _selectedSets,
      questionCount: _questionCount,
    );
    if (pool.isEmpty) return;
    _timer?.cancel();
    setState(() {
      _questions = pool;
      _answers.clear();
      _flagged.clear();
      _current = 0;
      _totalSeconds = _durationMinutes * 60;
      _remainingSeconds = _totalSeconds;
      _timeUp = false;
      _result = null;
      _phase = _TryoutPhase.exam;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (!mounted || _phase != _TryoutPhase.exam) return;
    if (_remainingSeconds <= 1) {
      setState(() => _remainingSeconds = 0);
      _timeUp = true;
      _submit();
      return;
    }
    setState(() => _remainingSeconds--);
  }

  void _submit() {
    _timer?.cancel();
    _timer = null;
    final result = TryoutService.grade(_questions, _answers);
    final used = _totalSeconds - _remainingSeconds;
    setState(() {
      _result = result;
      _phase = _TryoutPhase.result;
    });

    final attempt = TryoutAttempt(
      examLabel: _mode.code,
      takenAt: DateTime.now(),
      scorePercent: result.scorePercent,
      correct: result.correct,
      total: result.total,
      durationSeconds: _totalSeconds,
      usedSeconds: used,
      courseNames: result.byCourse.map((b) => b.label).toList(),
    );
    TryoutService.saveAttempt(attempt).then((list) {
      if (mounted) setState(() => _history = list);
    }).catchError((_) {});

    if (_timeUp) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('Waktu habis! Jawabanmu dikumpulkan otomatis.'),
        ),
      );
    }
  }

  Future<void> _confirmSubmit() async {
    final unanswered = _questions.length - _answers.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kumpulkan jawaban?'),
        content: Text(
          unanswered > 0
              ? 'Masih ada $unanswered soal belum dijawab. Soal kosong dihitung salah.'
              : 'Semua soal sudah dijawab. Jawaban tidak bisa diubah setelah dikumpulkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Periksa lagi'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Ya, kumpulkan'),
          ),
        ],
      ),
    );
    if (ok == true && mounted && _phase == _TryoutPhase.exam) _submit();
  }

  Future<bool> _confirmExit() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari Tryout?'),
        content: const Text(
            'Progres ujian ini akan hilang dan tidak dinilai.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Lanjutkan ujian'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(
                foregroundColor: StudySnapColors.danger),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    return leave == true;
  }

  void _backToSetup() {
    setState(() {
      _phase = _TryoutPhase.setup;
      _questions = [];
      _answers.clear();
      _flagged.clear();
      _result = null;
    });
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final inExam = _phase == _TryoutPhase.exam;
    return PopScope(
      canPop: !inExam,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await _confirmExit();
        if (!leave || !mounted) return;
        _timer?.cancel();
        if (context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: StudySnapColors.bgLight,
        appBar: AppBar(
          titleSpacing: 0,
          title: Text(
            inExam ? 'Tryout ${_mode.code}' : 'Simulasi Ujian (Tryout)',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: StudySnapColors.textDark,
            ),
          ),
          actions: [
            if (inExam)
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: _TimerPill(seconds: _remainingSeconds),
              ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : switch (_phase) {
                _TryoutPhase.setup => _buildSetup(),
                _TryoutPhase.exam => _buildExam(),
                _TryoutPhase.result => _buildResult(),
              },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Setup
  // ---------------------------------------------------------------------------

  Widget _buildSetup() {
    final available = _available;
    return SafeArea(
      top: false,
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Gabungkan beberapa materi jadi satu ujian dengan waktu berjalan, '
                    'seperti UTS/UAS sungguhan. Pembahasan muncul setelah dikumpulkan.',
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.45,
                      color: StudySnapColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const _SectionTitle('Jenis Ujian'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: TryoutMode.all
                        .map((m) => ChoiceChip(
                              avatar: Icon(m.icon, size: 17),
                              label: Text(m.code),
                              selected: _mode.code == m.code,
                              onSelected: (_) => setState(() => _mode = m),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _mode.title,
                    style: const TextStyle(
                        fontSize: 12, color: StudySnapColors.textMuted),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Expanded(child: _SectionTitle('Pilih Materi')),
                      Text(
                        '$available soal tersedia',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: StudySnapColors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_courses.isEmpty)
                    const Text(
                      'Belum ada materi. Jepret slide kuliah dulu untuk membuat kuis.',
                      style: TextStyle(color: StudySnapColors.textMuted),
                    ),
                  ..._courses.map(_buildCourseTile),
                  const SizedBox(height: 14),
                  const _SectionTitle('Jumlah Soal'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _countOptions
                        .map((n) => ChoiceChip(
                              label: Text(n == available && n > 0
                                  ? 'Semua ($n)'
                                  : '$n soal'),
                              selected: _questionCount == n,
                              onSelected: (_) => setState(() {
                                _questionCount = n;
                                _normalizeCounts();
                              }),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 20),
                  const _SectionTitle('Durasi Total'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _durationOptions
                        .map((d) => ChoiceChip(
                              label: Text('$d menit'),
                              selected: _durationMinutes == d,
                              onSelected: (_) => setState(() {
                                _durationMinutes = d;
                                _durationTouched = true;
                              }),
                            ))
                        .toList(),
                  ),
                  if (_history.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const _SectionTitle('Riwayat Tryout'),
                    const SizedBox(height: 10),
                    ..._history.take(3).map(_buildHistoryTile),
                  ],
                ],
              ),
            ),
          ),
          _BottomBar(
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _questionCount > 0 ? _startExam : null,
                icon: const Icon(Icons.timer_outlined, size: 19),
                label: Text(
                  _questionCount > 0
                      ? 'Mulai Tryout • $_questionCount soal • $_durationMinutes menit'
                      : 'Pilih minimal satu materi',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                style: _primaryButtonStyle(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCourseTile(CourseStudySet course) {
    final enabled = course.quizzes.isNotEmpty;
    final selected = _selectedIds.contains(course.id);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: selected
              ? StudySnapColors.primarySoftBorder
              : StudySnapColors.border,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: !enabled
              ? null
              : () => setState(() {
                    if (selected) {
                      _selectedIds.remove(course.id);
                    } else {
                      _selectedIds.add(course.id);
                    }
                    _normalizeCounts();
                  }),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: course.accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(course.iconData,
                      color: course.accentColor, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        course.courseName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: StudySnapColors.textDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${course.slideTitle} • ${course.quizzes.length} soal',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: StudySnapColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Checkbox(
                  value: selected,
                  onChanged: !enabled
                      ? null
                      : (_) => setState(() {
                            if (selected) {
                              _selectedIds.remove(course.id);
                            } else {
                              _selectedIds.add(course.id);
                            }
                            _normalizeCounts();
                          }),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHistoryTile(TryoutAttempt a) {
    final d = a.takenAt;
    String two(int v) => v.toString().padLeft(2, '0');
    final date = '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: StudySnapColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tryout ${a.examLabel} • ${a.correct}/${a.total} benar',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: StudySnapColors.textDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$date • ${a.courseNames.join(", ")}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 11.5, color: StudySnapColors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${a.scorePercent}',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: a.scorePercent >= 80
                  ? StudySnapColors.successDark
                  : StudySnapColors.warning,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Exam
  // ---------------------------------------------------------------------------

  Widget _buildExam() {
    final q = _questions[_current];
    final picked = _answers[_current];
    final isLast = _current == _questions.length - 1;
    final flagged = _flagged.contains(_current);

    return SafeArea(
      top: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Soal ${_current + 1} dari ${_questions.length}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: StudySnapColors.textDark,
                        ),
                      ),
                    ),
                    Text(
                      'Terjawab ${_answers.length}/${_questions.length}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: StudySnapColors.textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: _totalSeconds == 0
                        ? 0
                        : _remainingSeconds / _totalSeconds,
                    minHeight: 6,
                    backgroundColor: StudySnapColors.border,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      _remainingSeconds <= 60
                          ? StudySnapColors.danger
                          : StudySnapColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: StudySnapColors.border),
                      boxShadow: StudySnapTheme.softCardShadow,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _Tag(q.courseName, StudySnapColors.primary),
                            _Tag(q.quiz.topicTag, StudySnapColors.purple),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          q.quiz.question,
                          style: const TextStyle(
                            fontSize: 16.5,
                            height: 1.4,
                            fontWeight: FontWeight.w700,
                            color: StudySnapColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 14),
                        ...List.generate(q.quiz.options.length, (i) {
                          return _OptionTile(
                            letter: String.fromCharCode(65 + i),
                            text: q.quiz.options[i],
                            selected: picked == i,
                            onTap: () => setState(() {
                              if (picked == i) {
                                _answers.remove(_current);
                              } else {
                                _answers[_current] = i;
                              }
                            }),
                          );
                        }),
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => setState(() {
                              if (flagged) {
                                _flagged.remove(_current);
                              } else {
                                _flagged.add(_current);
                              }
                            }),
                            icon: Icon(
                              flagged
                                  ? Icons.flag_rounded
                                  : Icons.outlined_flag_rounded,
                              size: 18,
                            ),
                            label: Text(
                                flagged ? 'Batal ragu-ragu' : 'Tandai ragu-ragu'),
                            style: TextButton.styleFrom(
                              foregroundColor: StudySnapColors.warning,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _buildNavigator(),
                ],
              ),
            ),
          ),
          _BottomBar(
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _current == 0
                        ? null
                        : () => setState(() => _current--),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text('Sebelumnya'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: isLast
                        ? _confirmSubmit
                        : () => setState(() => _current++),
                    style: _primaryButtonStyle(),
                    child: Text(isLast ? 'Kumpulkan' : 'Berikutnya'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavigator() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: StudySnapColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: _SectionTitle('Navigasi Soal')),
              TextButton(
                onPressed: _confirmSubmit,
                child: const Text('Kumpulkan sekarang'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: List.generate(_questions.length, (i) {
              final answered = _answers.containsKey(i);
              final flagged = _flagged.contains(i);
              final isCurrent = i == _current;
              final Color bg = flagged
                  ? StudySnapColors.warningTint
                  : answered
                      ? StudySnapColors.primary
                      : Colors.white;
              final Color fg = flagged
                  ? StudySnapColors.warning
                  : answered
                      ? Colors.white
                      : StudySnapColors.textBody;
              return InkWell(
                key: ValueKey('tryout-nav-$i'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _current = i),
                child: Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isCurrent
                          ? StudySnapColors.textDark
                          : flagged
                              ? StudySnapColors.warning
                              : StudySnapColors.border,
                      width: isCurrent ? 2 : 1,
                    ),
                  ),
                  child: Text(
                    '${i + 1}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 12),
          const Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _Legend(color: StudySnapColors.primary, label: 'Terjawab'),
              _Legend(color: StudySnapColors.warning, label: 'Ragu-ragu'),
              _Legend(color: StudySnapColors.border, label: 'Belum dijawab'),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Result
  // ---------------------------------------------------------------------------

  Widget _buildResult() {
    final r = _result!;
    final used = _totalSeconds - _remainingSeconds;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Text(
                r.scorePercent >= 80
                    ? 'Mantap! Kamu Siap ${_mode.code}!'
                    : r.scorePercent >= 60
                        ? 'Lumayan, Tinggal Poles Sedikit!'
                        : 'Tryout Selesai, Ayo Review Lagi!',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: StudySnapColors.textDark,
                ),
              ),
            ),
            if (_timeUp) ...[
              const SizedBox(height: 6),
              const Center(
                child: Text(
                  'Waktu habis — jawaban dikumpulkan otomatis.',
                  style: TextStyle(
                      fontSize: 12.5, color: StudySnapColors.danger),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF3352F5), Color(0xFF5672FF)],
                ),
                borderRadius: BorderRadius.circular(22),
                boxShadow: StudySnapTheme.heroShadow,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _ScoreStat(value: '${r.scorePercent}', label: 'Skor Akhir'),
                  const _ScoreDivider(),
                  _ScoreStat(
                      value: '${r.correct} / ${r.total}',
                      label: 'Jawaban Benar'),
                  const _ScoreDivider(),
                  _ScoreStat(
                      value: TryoutService.formatDuration(used),
                      label: 'Waktu Terpakai'),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _MiniStat(
                    label: 'Benar',
                    value: r.correct,
                    color: StudySnapColors.successDark),
                const SizedBox(width: 8),
                _MiniStat(
                    label: 'Salah',
                    value: r.wrong,
                    color: StudySnapColors.danger),
                const SizedBox(width: 8),
                _MiniStat(
                    label: 'Kosong',
                    value: r.unanswered,
                    color: StudySnapColors.textMuted),
              ],
            ),
            const SizedBox(height: 18),
            _BreakdownCard(
              icon: Icons.menu_book_rounded,
              title: 'Rekap per Mata Kuliah',
              items: r.byCourse,
            ),
            const SizedBox(height: 14),
            _BreakdownCard(
              icon: Icons.analytics_outlined,
              title: 'Peta Diagnostik Pemahaman',
              items: r.byTopic,
            ),
            const SizedBox(height: 20),
            const _SectionTitle('Pembahasan Soal'),
            const SizedBox(height: 10),
            ...List.generate(_questions.length, _buildReviewTile),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _backToSetup,
                icon: const Icon(Icons.replay_rounded, size: 19),
                label: const Text('Ulangi Tryout'),
                style: _primaryButtonStyle(),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).maybePop(),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text('Kembali ke Beranda'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReviewTile(int i) {
    final q = _questions[i];
    final picked = _answers[i];
    final correctIdx = q.quiz.correctIndex;
    final isRight = picked == correctIdx;
    final Color statusColor = picked == null
        ? StudySnapColors.textMuted
        : isRight
            ? StudySnapColors.successDark
            : StudySnapColors.danger;
    final statusText = picked == null
        ? 'Tidak dijawab'
        : isRight
            ? 'Benar'
            : 'Salah';
    String opt(int idx) =>
        '${String.fromCharCode(65 + idx)}. ${q.quiz.options[idx]}';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: statusColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'No. ${i + 1} • ${q.courseName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: StudySnapColors.textMuted,
                  ),
                ),
              ),
              Text(
                statusText,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: statusColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            q.quiz.question,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: StudySnapColors.textDark,
            ),
          ),
          const SizedBox(height: 8),
          if (picked != null && !isRight)
            _ReviewLine(
              label: 'Jawabanmu',
              text: opt(picked),
              color: StudySnapColors.danger,
            ),
          _ReviewLine(
            label: 'Kunci',
            text: opt(correctIdx),
            color: StudySnapColors.successDark,
          ),
          const SizedBox(height: 6),
          Text(
            q.quiz.explanation,
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.45,
              color: StudySnapColors.textBody,
            ),
          ),
        ],
      ),
    );
  }

  ButtonStyle _primaryButtonStyle() => ElevatedButton.styleFrom(
        backgroundColor: StudySnapColors.primary,
        foregroundColor: Colors.white,
        disabledBackgroundColor: StudySnapColors.border,
        padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      );
}

// -----------------------------------------------------------------------------
// Widget kecil
// -----------------------------------------------------------------------------

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: const TextStyle(
          fontSize: 15.5,
          fontWeight: FontWeight.w800,
          color: StudySnapColors.textDark,
        ),
      );
}

class _BottomBar extends StatelessWidget {
  final Widget child;
  const _BottomBar({required this.child});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: StudySnapColors.border)),
        ),
        child: child,
      );
}

class _TimerPill extends StatelessWidget {
  final int seconds;
  const _TimerPill({required this.seconds});

  @override
  Widget build(BuildContext context) {
    final critical = seconds <= 60;
    final color = critical ? StudySnapColors.danger : StudySnapColors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: critical ? StudySnapColors.dangerTint : StudySnapColors.primaryTint,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.timer_outlined, size: 17, color: color),
          const SizedBox(width: 5),
          Text(
            TryoutService.formatDuration(seconds),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  const _Tag(this.text, this.color);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      );
}

class _OptionTile extends StatelessWidget {
  final String letter;
  final String text;
  final bool selected;
  final VoidCallback onTap;

  const _OptionTile({
    required this.letter,
    required this.text,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: selected ? StudySnapColors.primaryTint : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected
                    ? StudySnapColors.primary
                    : StudySnapColors.border,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? StudySnapColors.primary
                        : StudySnapColors.bgLight,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    letter,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: selected ? Colors.white : StudySnapColors.textBody,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.35,
                      color: StudySnapColors.textDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;
  const _Legend({required this.color, required this.label});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 5),
          Text(label,
              style: const TextStyle(
                  fontSize: 11.5, color: StudySnapColors.textMuted)),
        ],
      );
}

class _ScoreStat extends StatelessWidget {
  final String value;
  final String label;
  const _ScoreStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) => Flexible(
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
      );
}

class _ScoreDivider extends StatelessWidget {
  const _ScoreDivider();

  @override
  Widget build(BuildContext context) => Container(
        width: 1,
        height: 40,
        margin: const EdgeInsets.symmetric(horizontal: 6),
        color: Colors.white.withValues(alpha: 0.25),
      );
}

class _MiniStat extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  const _MiniStat(
      {required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: StudySnapColors.border),
          ),
          child: Column(
            children: [
              Text(
                '$value',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              Text(label,
                  style: const TextStyle(
                      fontSize: 11.5, color: StudySnapColors.textMuted)),
            ],
          ),
        ),
      );
}

class _BreakdownCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final List<TryoutBreakdown> items;

  const _BreakdownCard({
    required this.icon,
    required this.title,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: StudySnapColors.border),
        boxShadow: StudySnapTheme.softCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: StudySnapColors.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: StudySnapColors.textDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...items.map((b) {
            final color = b.isMastered
                ? StudySnapColors.success
                : StudySnapColors.warning;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          b.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: StudySnapColors.textDark,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${b.correct}/${b.total} • ${b.percent}% '
                        '${b.isMastered ? "(Kuat)" : "(Review lagi)"}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: b.isMastered
                              ? StudySnapColors.successDark
                              : StudySnapColors.warning,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: b.percent / 100.0,
                      minHeight: 7,
                      backgroundColor: StudySnapColors.bgLight,
                      valueColor: AlwaysStoppedAnimation<Color>(color),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _ReviewLine extends StatelessWidget {
  final String label;
  final String text;
  final Color color;

  const _ReviewLine({
    required this.label,
    required this.text,
    required this.color,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$label: ',
                style: TextStyle(fontWeight: FontWeight.w800, color: color),
              ),
              TextSpan(
                text: text,
                style: const TextStyle(color: StudySnapColors.textBody),
              ),
            ],
          ),
          style: const TextStyle(fontSize: 13, height: 1.4),
        ),
      );
}
