import 'package:flutter/material.dart';
import '../models/studysnap_models.dart';
import '../services/studysnap_storage.dart';
import '../theme/app_theme.dart';
import '../widgets/course_hub_sheet.dart';
import 'tryout_screen.dart';

class HomeDashboardScreen extends StatefulWidget {
  final List<CourseStudySet> courses;
  final UserStudyProfile profile;
  final VoidCallback onNavigateToCamera;
  final ValueChanged<CourseStudySet> onOpenQuiz;
  final ValueChanged<CourseStudySet> onOpenFlashcards;
  final ValueChanged<CourseStudySet> onCourseUpdated;
  final ValueChanged<String> onDeleteCourse;

  const HomeDashboardScreen({
    super.key,
    required this.courses,
    required this.profile,
    required this.onNavigateToCamera,
    required this.onOpenQuiz,
    required this.onOpenFlashcards,
    required this.onCourseUpdated,
    required this.onDeleteCourse,
  });

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen> {
  bool _showAllCourses = false;

  void _showNotificationsSheet() {
    final totalDue = widget.courses.fold<int>(
      0,
      (sum, c) =>
          sum + c.flashcards.where((f) => f.leitnerBox <= 3).length,
    );

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: StudySnapColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Pengingat Belajar & Ujian',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: StudySnapColors.textDark,
              ),
            ),
            const SizedBox(height: 12),
            _NotifTile(
              icon: Icons.event_available_rounded,
              color: StudySnapColors.primary,
              title: widget.profile.examCountdownText(),
              subtitle: (widget.profile.daysUntilExam() ?? -1) < 0
                  ? 'Buka tab Profil untuk mengatur tanggal ujian berikutnya.'
                  : 'Fokus kerjakan kuis pada mata kuliah dengan skor di bawah 75.',
            ),
            const SizedBox(height: 10),
            _NotifTile(
              icon: Icons.style_rounded,
              color: StudySnapColors.success,
              title: '$totalDue kartu Flashcards menunggu hari ini',
              subtitle:
                  'Review singkat 15 menit membantu mempertahankan ingatan jangka panjang.',
            ),
            const SizedBox(height: 10),
            _NotifTile(
              icon: Icons.local_fire_department_rounded,
              color: StudySnapColors.warning,
              title: '${widget.profile.streakDays} Hari Belajar Berturut-turut',
              subtitle: 'Pertahankan konsistensimu dengan 1 sesi kuis harian!',
            ),
          ],
        ),
      ),
    );
  }

  void _openCourseHub(CourseStudySet course) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CourseHubSheet(
        course: course,
        onOpenQuiz: () => widget.onOpenQuiz(course),
        onOpenFlashcards: () => widget.onOpenFlashcards(course),
        onCourseUpdated: widget.onCourseUpdated,
        onDeleteCourse: widget.courses.length > 1
            ? () => widget.onDeleteCourse(course.id)
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final readiness =
        StudySnapStorage.calculateReadinessPercent(widget.courses);
    final displayedCourses = _showAllCourses
        ? widget.courses
        : widget.courses.take(3).toList();

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: Logo Mascot + StudySnap + Notification Bell
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: StudySnapColors.primarySoftBorder,
                      width: 1,
                    ),
                    boxShadow: StudySnapTheme.softCardShadow,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.asset(
                    'assets/images/studysnap_mascot.jpg',
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      color: StudySnapColors.primaryTint,
                      child: const Icon(Icons.bolt_rounded,
                          color: StudySnapColors.primary),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'StudySnap',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: StudySnapColors.textDark,
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: _showNotificationsSheet,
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
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Icon(
                          Icons.notifications_none_rounded,
                          color: StudySnapColors.textDark,
                          size: 22,
                        ),
                        Positioned(
                          top: 10,
                          right: 11,
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: StudySnapColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),

            // Greeting
            Text(
              'Halo, ${widget.profile.firstName} 👋',
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: StudySnapColors.textDark,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Siap selangkah lebih dekat ke nilai A?',
              style: TextStyle(
                fontSize: 14.5,
                color: StudySnapColors.textMuted,
              ),
            ),
            const SizedBox(height: 18),

            // Readiness Card ("Kesiapan ujianmu — 78% Ready")
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFFEEF2FD),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: StudySnapColors.primarySoftBorder.withValues(alpha: 0.6),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Kesiapan ujianmu',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: StudySnapColors.textBody,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$readiness% Ready',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: StudySnapColors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: readiness / 100.0,
                      minHeight: 8,
                      backgroundColor: const Color(0xFFD8E0FA),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        StudySnapColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: StudySnapColors.success,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'Naik ${widget.profile.weeklyDeltaPercent}% minggu ini',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: StudySnapColors.successDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          widget.profile.examCountdownText(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: const TextStyle(
                            fontSize: 12,
                            color: StudySnapColors.textMuted,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Hero Action Card: "Jepret Slide Kuliah"
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF3352F5), Color(0xFF5672FF)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: StudySnapTheme.heroShadow,
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Positioned(
                    right: -28,
                    top: -22,
                    child: Container(
                      width: 145,
                      height: 145,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Jepret Slide Kuliah',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Ubah slide jadi kuis & flashcards hanya dalam hitungan detik.',
                                    style: TextStyle(
                                      fontSize: 13,
                                      height: 1.4,
                                      color: Colors.white.withValues(alpha: 0.88),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Icon(
                              Icons.photo_camera_outlined,
                              size: 46,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: widget.onNavigateToCamera,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: StudySnapColors.primary,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: const Row(
                              children: [
                                Icon(Icons.photo_camera_outlined, size: 19),
                                SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Mulai scan slide',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Icon(Icons.arrow_forward_rounded, size: 19),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Simulasi Ujian (Tryout) lintas mata kuliah
            _TryoutEntryCard(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => TryoutScreen(courses: widget.courses),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Section Header: Mata Kuliah Terkini + Lihat semua
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Text(
                    'Mata Kuliah Terkini',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: StudySnapColors.textDark,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (widget.courses.length > 3 || _showAllCourses)
                  GestureDetector(
                    onTap: () =>
                        setState(() => _showAllCourses = !_showAllCourses),
                    child: Text(
                      _showAllCourses ? 'Tampilkan ringkas' : 'Lihat semua',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: StudySnapColors.primary,
                      ),
                    ),
                  )
                else
                  GestureDetector(
                    onTap: widget.onNavigateToCamera,
                    child: const Text(
                      'Lihat semua',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: StudySnapColors.primary,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),

            // Course Cards List
            ...displayedCourses.map((course) => _CourseCard(
                  course: course,
                  onTap: () => _openCourseHub(course),
                )),
          ],
        ),
      ),
    );
  }
}

class _TryoutEntryCard extends StatelessWidget {
  final VoidCallback onTap;

  const _TryoutEntryCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: StudySnapColors.primarySoftBorder),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: StudySnapColors.warningTint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.timer_outlined,
                  color: StudySnapColors.warning,
                  size: 23,
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Simulasi Ujian (Tryout)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: StudySnapColors.textDark,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Gabung beberapa materi jadi tryout UTS/UAS berwaktu.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: StudySnapColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.arrow_forward_rounded,
                color: StudySnapColors.primary,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CourseCard extends StatelessWidget {
  final CourseStudySet course;
  final VoidCallback onTap;

  const _CourseCard({required this.course, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final status = course.statusLabel;
    late final Color statusBg;
    late final Color statusText;

    if (status == 'Siap ujian') {
      statusBg = StudySnapColors.successTint;
      statusText = StudySnapColors.successDark;
    } else if (status == 'Perlu review') {
      statusBg = StudySnapColors.warningTint;
      statusText = StudySnapColors.warning;
    } else {
      statusBg = StudySnapColors.purpleTint;
      statusText = StudySnapColors.purple;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: StudySnapColors.border.withValues(alpha: 0.7)),
        boxShadow: StudySnapTheme.softCardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: course.accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    course.iconData,
                    color: course.accentColor,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        course.courseName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: StudySnapColors.textDark,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Text(
                            '${course.slideCount} slide',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: StudySnapColors.textMuted,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: statusBg,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                status,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: statusText,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${course.score}',
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        color: course.accentColor,
                      ),
                    ),
                    const Text(
                      'skor',
                      style: TextStyle(
                        fontSize: 11,
                        color: StudySnapColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NotifTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  const _NotifTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: StudySnapColors.bgLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: StudySnapColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: StudySnapColors.textDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: StudySnapColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
