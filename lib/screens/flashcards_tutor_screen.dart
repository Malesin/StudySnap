import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/studysnap_models.dart';
import '../services/audio_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ask_my_slide_sheet.dart';
import '../widgets/swipeable_flashcard.dart';

class _CardRef {
  final CourseStudySet course;
  final FlashcardItem card;

  const _CardRef({required this.course, required this.card});
}

/// Tab 4: 3D Flashcards (Sistem Leitner) & "Ask My Slide" Dock sesuai Figma
class FlashcardsTutorScreen extends StatefulWidget {
  final List<CourseStudySet> courses;
  final String? selectedCourseId;
  final ValueChanged<CourseStudySet> onCourseUpdated;
  final VoidCallback onBackToHome;

  const FlashcardsTutorScreen({
    super.key,
    required this.courses,
    required this.selectedCourseId,
    required this.onCourseUpdated,
    required this.onBackToHome,
  });

  @override
  State<FlashcardsTutorScreen> createState() => _FlashcardsTutorScreenState();
}

class _FlashcardsTutorScreenState extends State<FlashcardsTutorScreen>
    with SingleTickerProviderStateMixin {
  int _selectedBox = 3; // Default Box 3/5 persis seperti mockup Figma
  bool _showAllBoxes = false;
  int _cardIndex = 0;
  bool _isFlipped = false;

  late final AnimationController _flipController;

  @override
  void initState() {
    super.initState();
    _flipController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void didUpdateWidget(covariant FlashcardsTutorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedCourseId != widget.selectedCourseId) {
      setState(() {
        _cardIndex = 0;
        _isFlipped = false;
        _flipController.value = 0;
      });
    }
  }

  @override
  void dispose() {
    _flipController.dispose();
    StudyAudioService.stop();
    super.dispose();
  }

  CourseStudySet get _fallbackCourse => widget.courses.first;

  List<_CardRef> _collectAllRefs() {
    final refs = <_CardRef>[];
    final targetCourses = widget.selectedCourseId != null
        ? widget.courses.where((c) => c.id == widget.selectedCourseId)
        : widget.courses;

    final listToUse =
        targetCourses.isNotEmpty ? targetCourses : widget.courses;
    for (final c in listToUse) {
      for (final f in c.flashcards) {
        refs.add(_CardRef(course: c, card: f));
      }
    }
    return refs;
  }

  List<_CardRef> _filteredRefs(List<_CardRef> allRefs) {
    if (_showAllBoxes) return allRefs;
    final boxRefs =
        allRefs.where((r) => r.card.leitnerBox == _selectedBox).toList();
    return boxRefs;
  }

  void _toggleFlip() {
    setState(() {
      _isFlipped = !_isFlipped;
      if (_isFlipped) {
        _flipController.forward();
      } else {
        _flipController.reverse();
      }
    });
  }

  void _toggleBookmark(_CardRef ref) {
    final updatedCards = ref.course.flashcards.map((f) {
      if (f.id == ref.card.id) {
        return f.copyWith(isBookmarked: !f.isBookmarked);
      }
      return f;
    }).toList();
    widget.onCourseUpdated(ref.course.copyWith(flashcards: updatedCards));
  }

  void _rateCard(_CardRef ref, {required int nextBox, required String feedback}) {
    final updatedCards = ref.course.flashcards.map((f) {
      if (f.id == ref.card.id) {
        return f.copyWith(leitnerBox: nextBox);
      }
      return f;
    }).toList();

    widget.onCourseUpdated(ref.course.copyWith(
      flashcards: updatedCards,
      lastStudiedAt: DateTime.now(),
    ));

    setState(() {
      _isFlipped = false;
      _flipController.value = 0;
      _cardIndex++;
    });

    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 88),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          content: Text(feedback),
          duration: const Duration(milliseconds: 1400),
          backgroundColor: nextBox <= 1
              ? StudySnapColors.danger
              : (nextBox >= 5
                  ? StudySnapColors.primary
                  : StudySnapColors.success),
        ),
      );
  }

  /// "Belum Paham" / geser kiri: kembali ke Box 1 agar lebih sering diulang.
  void _markForgotten(_CardRef ref) => _rateCard(
        ref,
        nextBox: 1,
        feedback: 'Kartu dipindahkan ke Box 1 untuk review lebih sering.',
      );

  /// "Sudah Ingat" / geser kanan: naik satu box Leitner.
  void _markRemembered(_CardRef ref) {
    final nextBox = (ref.card.leitnerBox + 1).clamp(1, 5);
    _rateCard(
      ref,
      nextBox: nextBox,
      feedback: 'Bagus! Kartu naik ke Box $nextBox.',
    );
  }

  void _openAskMySlide(_CardRef? activeRef, {bool autoStartMic = false}) {
    if (widget.courses.isEmpty) return;
    final course = activeRef?.course ?? _fallbackCourse;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AskMySlideSheet(
        courseSet: course,
        autoStartMic: autoStartMic,
        onCourseUpdated: widget.onCourseUpdated,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.courses.isEmpty) {
      return const SafeArea(
        child: Center(child: Text('Belum ada kartu flashcards.')),
      );
    }

    final allRefs = _collectAllRefs();
    final filtered = _filteredRefs(allRefs);
    final activeIndex =
        filtered.isEmpty ? 0 : (_cardIndex % filtered.length);
    final activeRef = filtered.isNotEmpty
        ? filtered[activeIndex]
        : (allRefs.isNotEmpty ? allRefs.first : null);
    final dueTotal = allRefs.where((r) => r.card.leitnerBox <= 4).length;

    // Pastikan Kartu 03 (Paxos) tampil lebih dulu saat pertama dibuka di Box 3
    final orderedIdx = filtered.indexWhere((r) => r.card.id == 'fc_paxos_3');
    final displayRef = (_cardIndex == 0 && orderedIdx >= 0 && !_showAllBoxes)
        ? filtered[orderedIdx]
        : (filtered.isNotEmpty ? filtered[activeIndex] : null);

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxHeight < 680;
          final flashcardWidget = displayRef == null
              ? Container(
                  width: double.infinity,
                  height: isCompact ? 290 : null,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: StudySnapColors.border),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.inbox_outlined,
                          size: 46, color: StudySnapColors.primary),
                      const SizedBox(height: 10),
                      Text(
                        'Belum ada kartu di Box $_selectedBox',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: StudySnapColors.textDark,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Pilih box lain atau tampilkan semua kartu belajar Anda.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: StudySnapColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 14),
                      ElevatedButton(
                        onPressed: () =>
                            setState(() => _showAllBoxes = true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: StudySnapColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text('Tampilkan Semua Kartu'),
                      ),
                    ],
                  ),
                )
              : SizedBox(
                  height: isCompact ? 300 : null,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Tilted Shadow Deck Card Underneath
                      Positioned.fill(
                        top: 10,
                        bottom: 2,
                        left: 6,
                        right: 6,
                        child: Transform.rotate(
                          angle: -0.028,
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFDCE4FD),
                              borderRadius: BorderRadius.circular(26),
                            ),
                          ),
                        ),
                      ),

                      // 3D Animated Card: ketuk = flip,
                      // geser kanan = Hafal, geser kiri = Lupa
                      SwipeableFlashcard(
                        key: ValueKey('swipe_${displayRef.card.id}'),
                        onTap: _toggleFlip,
                        onSwipeRight: () => _markRemembered(displayRef),
                        onSwipeLeft: () => _markForgotten(displayRef),
                          child: AnimatedBuilder(
                          animation: _flipController,
                          builder: (context, _) {
                            final angle = _flipController.value * math.pi;
                            final isFront = angle < (math.pi / 2);

                            return Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.identity()
                                ..setEntry(3, 2, 0.0012)
                                ..rotateY(angle),
                              child: isFront
                                  ? _FlashcardFront(
                                      card: displayRef.card,
                                      onToggleBookmark: () =>
                                          _toggleBookmark(displayRef),
                                    )
                                  : Transform(
                                      alignment: Alignment.center,
                                      transform: Matrix4.identity()
                                        ..rotateY(math.pi),
                                      child: _FlashcardBack(
                                        card: displayRef.card,
                                      ),
                                    ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );

          final children = <Widget>[
            // Top Bar: Back | Title & Subtitle | Audio Speaker Button
            Row(
              children: [
                _SquareHeaderBtn(
                  icon: Icons.chevron_left_rounded,
                  iconColor: StudySnapColors.textDark,
                  onTap: widget.onBackToHome,
                ),
                const Expanded(
                  child: Column(
                    children: [
                      Text(
                        'Flashcards',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: StudySnapColors.textDark,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Review kecil, ingatan panjang.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: StudySnapColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                _SquareHeaderBtn(
                  icon: Icons.volume_up_outlined,
                  iconColor: StudySnapColors.primary,
                  onTap: () {
                    if (displayRef != null) {
                      final text = _isFlipped
                          ? 'Jawaban: ${displayRef.card.back}'
                          : 'Pertanyaan: ${displayRef.card.front}';
                      StudyAudioService.speak(text);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Membacakan kartu lewat audio TTS...'),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Section Title: Sistem Leitner (Box X/5)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    _showAllBoxes
                        ? 'Sistem Leitner (Semua Box)'
                        : 'Sistem Leitner (Box $_selectedBox/5)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: StudySnapColors.textDark,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => setState(() {
                    _showAllBoxes = !_showAllBoxes;
                    _cardIndex = 0;
                    _isFlipped = false;
                    _flipController.value = 0;
                  }),
                  child: Text(
                    _showAllBoxes ? 'Filter per Box' : 'Lihat Semua',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: StudySnapColors.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 5 Box Pills: Box 1 .. Box 5
            Row(
              children: List.generate(5, (i) {
                final boxNum = i + 1;
                final isSelected = !_showAllBoxes && _selectedBox == boxNum;
                final hasCards =
                    allRefs.any((r) => r.card.leitnerBox == boxNum);

                Color bg = Colors.white;
                Color txt = StudySnapColors.textMuted;
                Color borderCol = StudySnapColors.border;

                if (isSelected) {
                  bg = StudySnapColors.primary;
                  txt = Colors.white;
                  borderCol = StudySnapColors.primary;
                } else if (hasCards && boxNum <= 3) {
                  bg = StudySnapColors.primaryTint;
                  txt = StudySnapColors.primary;
                  borderCol = StudySnapColors.primarySoftBorder;
                }

                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: i == 4 ? 0 : 7),
                    child: InkWell(
                      onTap: () => setState(() {
                        _showAllBoxes = false;
                        _selectedBox = boxNum;
                        _cardIndex = 0;
                        _isFlipped = false;
                        _flipController.value = 0;
                      }),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            vertical: 10, horizontal: 4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: borderCol),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Box $boxNum',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: txt,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 12),

            // Card count & daily target
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    '$dueTotal kartu menunggu hari ini',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: StudySnapColors.textMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Target: 15 menit',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: StudySnapColors.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // 3D Stacked Flip Flashcard Area
            if (isCompact) flashcardWidget else Expanded(child: flashcardWidget),

            const SizedBox(height: 14),
            const Center(
              child: Text(
                'Geser kanan = Hafal, kiri = Lupa, atau pilih:',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: StudySnapColors.textBody,
                ),
              ),
            ),
            const SizedBox(height: 10),

            // 3 Rating Buttons: Belum Paham | Sudah Ingat | Sangat Mahir
            Row(
              children: [
                Expanded(
                  child: _MemoryRatingButton(
                    icon: Icons.close_rounded,
                    label: 'Belum Paham',
                    bgColor: const Color(0xFFFDECEC),
                    fgColor: const Color(0xFFD9383A),
                    onTap: displayRef == null
                        ? null
                        : () => _markForgotten(displayRef),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MemoryRatingButton(
                    icon: Icons.check_rounded,
                    label: 'Sudah Ingat',
                    bgColor: const Color(0xFFE9FBF1),
                    fgColor: const Color(0xFF0E9F6E),
                    onTap: displayRef == null
                        ? null
                        : () => _markRemembered(displayRef),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MemoryRatingButton(
                    icon: Icons.star_border_rounded,
                    label: 'Sangat Mahir',
                    bgColor: const Color(0xFFFEF7E1),
                    fgColor: const Color(0xFFB47009),
                    onTap: displayRef == null
                        ? null
                        : () => _rateCard(
                              displayRef,
                              nextBox: 5,
                              feedback:
                                  'Luar biasa! Kartu masuk ke Box 5 (Sangat Mahir).',
                            ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Dark Navy "Ask My Slide" Bottom Voice/Chat Dock
            InkWell(
              onTap: () => _openAskMySlide(activeRef),
              borderRadius: BorderRadius.circular(22),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: StudySnapColors.darkBg,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: StudySnapTheme.softCardShadow,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.graphic_eq_rounded,
                      color: StudySnapColors.cyanGlow,
                      size: 26,
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ask My Slide',
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Tahan mic untuk bertanya ke AI',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _openAskMySlide(
                        activeRef,
                        autoStartMic: true,
                      ),
                      onLongPress: () => _openAskMySlide(
                        activeRef,
                        autoStartMic: true,
                      ),
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: const BoxDecoration(
                          color: StudySnapColors.teal,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.mic_none_rounded,
                          color: StudySnapColors.darkBg,
                          size: 24,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ];

          if (isCompact) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: children,
              ),
            );
          }

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          );
        },
      ),
    );
  }
}

class _FlashcardFront extends StatelessWidget {
  final FlashcardItem card;
  final VoidCallback onToggleBookmark;

  const _FlashcardFront({
    required this.card,
    required this.onToggleBookmark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: StudySnapColors.border.withValues(alpha: 0.7)),
        boxShadow: StudySnapTheme.softCardShadow,
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                card.deckLabel,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: StudySnapColors.primary,
                ),
              ),
              InkWell(
                onTap: onToggleBookmark,
                borderRadius: BorderRadius.circular(8),
                child: Icon(
                  card.isBookmarked
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  color: card.isBookmarked
                      ? StudySnapColors.primary
                      : StudySnapColors.textMuted,
                  size: 21,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: StudySnapColors.primaryTint,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.style_outlined,
                        color: StudySnapColors.primary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      card.front,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        height: 1.35,
                        fontWeight: FontWeight.w800,
                        color: StudySnapColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Ketuk kartu untuk melihat jawaban',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: StudySnapColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Icon(
                      Icons.sync_rounded,
                      color: StudySnapColors.primary,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FlashcardBack extends StatelessWidget {
  final FlashcardItem card;

  const _FlashcardBack({required this.card});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xFFFDFEFF),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: StudySnapColors.primarySoftBorder,
          width: 1.5,
        ),
        boxShadow: StudySnapTheme.softCardShadow,
      ),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: StudySnapColors.successTint,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'JAWABAN & KONSEP',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: StudySnapColors.successDark,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                card.back,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16.5,
                  height: 1.45,
                  fontWeight: FontWeight.w700,
                  color: StudySnapColors.textDark,
                ),
              ),
              if (card.analogy.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: StudySnapColors.primaryTint,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '💡 Analogi: ${card.analogy}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: StudySnapColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              const Text(
                'Ketuk lagi untuk kembali ke pertanyaan',
                style: TextStyle(
                  fontSize: 11.5,
                  color: StudySnapColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemoryRatingButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color bgColor;
  final Color fgColor;
  final VoidCallback? onTap;

  const _MemoryRatingButton({
    required this.icon,
    required this.label,
    required this.bgColor,
    required this.fgColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          child: Column(
            children: [
              Icon(icon, color: fgColor, size: 18),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: fgColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SquareHeaderBtn extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;

  const _SquareHeaderBtn({
    required this.icon,
    required this.iconColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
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
        child: Icon(icon, color: iconColor, size: 22),
      ),
    );
  }
}
