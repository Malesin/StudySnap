import 'dart:async';
import 'package:flutter/material.dart';
import '../models/studysnap_models.dart';
import '../services/audio_service.dart';
import '../services/pdf_export_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ask_my_slide_sheet.dart';
import '../widgets/pdf_export_button.dart';

/// Tab 3: Quiz Arena (Active Recall) sesuai desain Figma StudySnap + Diagnostic Map
class QuizArenaScreen extends StatefulWidget {
  final List<CourseStudySet> courses;
  final String? selectedCourseId;
  final ValueChanged<String> onSelectCourse;
  final ValueChanged<CourseStudySet> onCourseUpdated;
  final VoidCallback onExitToHome;
  final VoidCallback onOpenFlashcardsForCourse;

  const QuizArenaScreen({
    super.key,
    required this.courses,
    required this.selectedCourseId,
    required this.onSelectCourse,
    required this.onCourseUpdated,
    required this.onExitToHome,
    required this.onOpenFlashcardsForCourse,
  });

  @override
  State<QuizArenaScreen> createState() => _QuizArenaScreenState();
}

class _QuizArenaScreenState extends State<QuizArenaScreen> {
  static const int _secondsPerQuestion = 45;

  int _currentIndex = 0;
  int? _selectedOption;
  bool _explanationExpanded = true;
  bool _quizCompleted = false;
  int _secondsLeft = _secondsPerQuestion;
  Timer? _timer;

  final Map<int, int> _userAnswers = {};

  CourseStudySet? get _activeCourse {
    if (widget.courses.isEmpty) return null;
    if (widget.selectedCourseId != null) {
      final found = widget.courses
          .where((c) => c.id == widget.selectedCourseId)
          .toList();
      if (found.isNotEmpty) return found.first;
    }
    return widget.courses.first;
  }

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant QuizArenaScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedCourseId != widget.selectedCourseId) {
      _resetQuizState();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    StudyAudioService.stop();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _quizCompleted || _selectedOption != null) return;
      if (_secondsLeft > 0) {
        setState(() => _secondsLeft--);
      }
    });
  }

  void _resetQuizState() {
    _timer?.cancel();
    setState(() {
      _currentIndex = 0;
      _selectedOption = null;
      _explanationExpanded = true;
      _quizCompleted = false;
      _secondsLeft = _secondsPerQuestion;
      _userAnswers.clear();
    });
    _startTimer();
  }

  void _selectAnswer(int optionIdx) {
    if (_selectedOption != null) return;
    setState(() {
      _selectedOption = optionIdx;
      _userAnswers[_currentIndex] = optionIdx;
      _explanationExpanded = true;
    });
  }

  void _nextQuestion(CourseStudySet course) {
    final total = course.quizzes.length;
    if (_currentIndex + 1 < total) {
      setState(() {
        _currentIndex++;
        _selectedOption = _userAnswers[_currentIndex];
        _secondsLeft = _secondsPerQuestion;
        _explanationExpanded = true;
      });
    } else {
      // Hitung skor akhir dan perbarui CourseStudySet di storage
      _timer?.cancel();
      int correct = 0;
      for (int i = 0; i < total; i++) {
        if (_userAnswers[i] == course.quizzes[i].correctIndex) {
          correct++;
        }
      }
      final newScore = total == 0 ? 0 : ((correct / total) * 100).round();
      final updated = course.copyWith(
        score: newScore,
        lastStudiedAt: DateTime.now(),
      );
      widget.onCourseUpdated(updated);
      setState(() {
        _quizCompleted = true;
      });
    }
  }

  String _formatTimer(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String _encouragementText(int index, int total) {
    if (index == 0) return 'Fokus & teliti!';
    if (index + 1 == total) return 'Soal terakhir!';
    if (index >= (total / 2).floor()) return 'Sedikit lagi!';
    return 'Kamu bisa!';
  }

  @override
  Widget build(BuildContext context) {
    final course = _activeCourse;
    if (course == null || course.quizzes.isEmpty) {
      return SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.quiz_outlined,
                    size: 54, color: StudySnapColors.primary),
                const SizedBox(height: 12),
                const Text(
                  'Belum ada soal kuis di mata kuliah ini',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                ElevatedButton(
                  onPressed: widget.onExitToHome,
                  child: const Text('Kembali ke Beranda'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_quizCompleted) {
      return _buildDiagnosticResult(course);
    }

    final quizzes = course.quizzes;
    final question = quizzes[_currentIndex];
    final hasAnswered = _selectedOption != null;
    final isLast = _currentIndex + 1 == quizzes.length;

    return SafeArea(
      child: Column(
        children: [
          // Top Bar: Close Button | Quiz Arena | Timer Pill
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                InkWell(
                  onTap: () {
                    if (_userAnswers.isNotEmpty) {
                      _resetQuizState();
                    }
                    widget.onExitToHome();
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: StudySnapColors.border),
                      boxShadow: StudySnapTheme.softCardShadow,
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: StudySnapColors.textDark,
                    ),
                  ),
                ),
                const Text(
                  'Quiz Arena',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: StudySnapColors.textDark,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: StudySnapColors.warningTint,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.access_time_rounded,
                        size: 16,
                        color: StudySnapColors.warning,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _formatTimer(_secondsLeft),
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: StudySnapColors.warning,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Scrollable Quiz Body
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Progress Header
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Soal ${_currentIndex + 1} dari ${quizzes.length}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: StudySnapColors.textBody,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _encouragementText(_currentIndex, quizzes.length),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: StudySnapColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Segmented Progress Bars
                  Row(
                    children: List.generate(quizzes.length, (i) {
                      final isDoneOrActive = i <= _currentIndex;
                      return Expanded(
                        child: Container(
                          height: 5,
                          margin: EdgeInsets.only(
                              right: i == quizzes.length - 1 ? 0 : 6),
                          decoration: BoxDecoration(
                            color: isDoneOrActive
                                ? StudySnapColors.primary
                                : StudySnapColors.border,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 14),

                  // Subject / Course Selector Chip
                  Row(
                    children: [
                      PopupMenuButton<String>(
                        onSelected: widget.onSelectCourse,
                        color: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        itemBuilder: (_) => widget.courses
                            .map((c) => PopupMenuItem(
                                  value: c.id,
                                  child: Row(
                                    children: [
                                      Icon(c.iconData,
                                          size: 16, color: c.accentColor),
                                      const SizedBox(width: 8),
                                      Text(
                                        c.courseName,
                                        style: TextStyle(
                                          fontWeight: c.id == course.id
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ))
                            .toList(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: StudySnapColors.primaryTint,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                course.courseName,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: StudySnapColors.primary,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 16,
                                color: StudySnapColors.primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Question Card ("ACTIVE RECALL")
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: StudySnapColors.border.withValues(alpha: 0.7),
                      ),
                      boxShadow: StudySnapTheme.softCardShadow,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'ACTIVE RECALL',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: StudySnapColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          question.question,
                          style: const TextStyle(
                            fontSize: 19,
                            height: 1.35,
                            fontWeight: FontWeight.w800,
                            color: StudySnapColors.textDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 4 Options A, B, C, D
                  ...List.generate(question.options.length, (optIdx) {
                    final letter = String.fromCharCode(65 + optIdx);
                    final isSelected = _selectedOption == optIdx;
                    final isCorrectOpt = optIdx == question.correctIndex;

                    Color cardBg = Colors.white;
                    Color borderColor = StudySnapColors.border;
                    Color badgeBg = const Color(0xFFF1F5F9);
                    Color badgeText = StudySnapColors.textDark;
                    Color optionText = StudySnapColors.textDark;
                    Widget? trailingIcon;

                    if (hasAnswered) {
                      if (isCorrectOpt) {
                        cardBg = const Color(0xFF10B981);
                        borderColor = const Color(0xFF10B981);
                        badgeBg = const Color(0xFFA7F3D0);
                        badgeText = const Color(0xFF065F46);
                        optionText = const Color(0xFF062E22);
                        trailingIcon = const Icon(
                          Icons.check_rounded,
                          color: Color(0xFF064E3B),
                          size: 20,
                        );
                      } else if (isSelected && !isCorrectOpt) {
                        cardBg = StudySnapColors.dangerTint;
                        borderColor = StudySnapColors.dangerBorder;
                        badgeBg = StudySnapColors.danger;
                        badgeText = Colors.white;
                        optionText = StudySnapColors.danger;
                        trailingIcon = const Icon(
                          Icons.close_rounded,
                          color: StudySnapColors.danger,
                          size: 20,
                        );
                      }
                    }

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Material(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(18),
                        child: InkWell(
                          onTap: () => _selectAnswer(optIdx),
                          borderRadius: BorderRadius.circular(18),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: borderColor,
                                width: isSelected || (hasAnswered && isCorrectOpt)
                                    ? 1.5
                                    : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: badgeBg,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text(
                                    letter,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: badgeText,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    question.options[optIdx],
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight:
                                          isSelected || (hasAnswered && isCorrectOpt)
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                      color: optionText,
                                    ),
                                  ),
                                ),
                                if (trailingIcon != null) ...[
                                  const SizedBox(width: 8),
                                  trailingIcon,
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),

                  // Expandable Gemini AI Explanation Box
                  if (hasAnswered) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(15),
                      decoration: BoxDecoration(
                        color: StudySnapColors.successTint,
                        borderRadius: BorderRadius.circular(18),
                        border:
                            Border.all(color: StudySnapColors.successBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InkWell(
                            onTap: () => setState(() =>
                                _explanationExpanded = !_explanationExpanded),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.check_rounded,
                                  size: 18,
                                  color: StudySnapColors.successDark,
                                ),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'Pembahasan Gemini AI:',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: StudySnapColors.successDark,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  constraints: const BoxConstraints(),
                                  padding: EdgeInsets.zero,
                                  tooltip: 'Bacakan pembahasan',
                                  onPressed: () => StudyAudioService.speak(
                                    question.explanation,
                                  ),
                                  icon: const Icon(
                                    Icons.volume_up_rounded,
                                    size: 18,
                                    color: StudySnapColors.successDark,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  _explanationExpanded
                                      ? Icons.keyboard_arrow_up_rounded
                                      : Icons.keyboard_arrow_down_rounded,
                                  color: StudySnapColors.successDark,
                                ),
                              ],
                            ),
                          ),
                          if (_explanationExpanded) ...[
                            const SizedBox(height: 8),
                            Text(
                              question.explanation,
                              style: const TextStyle(
                                fontSize: 13.5,
                                height: 1.45,
                                color: StudySnapColors.successDark,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Bottom Primary Button ("Lanjut ke Soal ...")
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: hasAnswered ? () => _nextQuestion(course) : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: StudySnapColors.primary,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor:
                      StudySnapColors.primary.withValues(alpha: 0.38),
                  disabledForegroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                      vertical: 16, horizontal: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        isLast
                            ? 'Lihat Hasil & Diagnostik'
                            : 'Lanjut ke Soal ${_currentIndex + 2}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward_rounded, size: 19),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Layar Hasil Akhir & Weakness Diagnostic Map (Capstone Improvement)
  Widget _buildDiagnosticResult(CourseStudySet course) {
    final quizzes = course.quizzes;
    int correct = 0;
    final Map<String, List<bool>> topicStats = {};

    for (int i = 0; i < quizzes.length; i++) {
      final isRight = _userAnswers[i] == quizzes[i].correctIndex;
      if (isRight) correct++;
      topicStats.putIfAbsent(quizzes[i].topicTag, () => []).add(isRight);
    }
    final scorePercent =
        quizzes.isEmpty ? 0 : ((correct / quizzes.length) * 100).round();

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.asset(
                'assets/images/studysnap_mascot.jpg',
                width: 96,
                height: 96,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.emoji_events_rounded,
                  size: 72,
                  color: StudySnapColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              scorePercent >= 80
                  ? 'Mantap! Kamu Siap Ujian!'
                  : 'Latihan Selesai, Terus Tingkatkan!',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: StudySnapColors.textDark,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${course.courseName} • ${course.slideTitle}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                color: StudySnapColors.textMuted,
              ),
            ),
            const SizedBox(height: 18),

            // Score Card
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
                  _ScoreStat(
                      value: '$scorePercent', label: 'Skor Akhir'),
                  Container(
                    width: 1,
                    height: 40,
                    color: Colors.white.withValues(alpha: 0.25),
                  ),
                  _ScoreStat(
                      value: '$correct / ${quizzes.length}',
                      label: 'Jawaban Benar'),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Weakness Diagnostic Breakdown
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
                  const Row(
                    children: [
                      Icon(Icons.analytics_outlined,
                          color: StudySnapColors.primary, size: 20),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Peta Diagnostik Pemahaman',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: StudySnapColors.textDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ...topicStats.entries.map((entry) {
                    final right = entry.value.where((v) => v).length;
                    final pct = ((right / entry.value.length) * 100).round();
                    final isMastered = pct >= 80;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  entry.key,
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
                                '$pct% ${isMastered ? "(Kuat)" : "(Review lagi)"}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isMastered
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
                              value: pct / 100.0,
                              minHeight: 7,
                              backgroundColor: StudySnapColors.bgLight,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                isMastered
                                    ? StudySnapColors.success
                                    : StudySnapColors.warning,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Next Study Actions
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: widget.onOpenFlashcardsForCourse,
                style: ElevatedButton.styleFrom(
                  backgroundColor: StudySnapColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                      vertical: 15, horizontal: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.style_rounded, size: 19),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Perkuat Memori di 3D Flashcards',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _resetQuizState,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          vertical: 13, horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.refresh_rounded, size: 17),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Ulangi Kuis',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (_) => AskMySlideSheet(
                          courseSet: course,
                          onCourseUpdated: widget.onCourseUpdated,
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          vertical: 13, horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.graphic_eq_rounded, size: 17),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Tanya Tutor AI',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: PdfExportButton(
                label: 'Ekspor Hasil ke PDF',
                onExport: () => PdfExportService.shareQuizResult(
                  course: course,
                  userAnswers: Map.of(_userAnswers),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScoreStat extends StatelessWidget {
  final String value;
  final String label;

  const _ScoreStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            color: Colors.white.withValues(alpha: 0.85),
          ),
        ),
      ],
    );
  }
}
