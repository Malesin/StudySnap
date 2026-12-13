import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/studysnap_models.dart';
import '../services/audio_service.dart';
import '../services/pdf_export_service.dart';
import '../theme/app_theme.dart';
import 'ask_my_slide_sheet.dart';
import 'pdf_export_button.dart';

/// Modal Ringkasan Paket Belajar per Mata Kuliah (Hub Kuis, Flashcard, Cheat Sheet & Tutor)
class CourseHubSheet extends StatelessWidget {
  final CourseStudySet course;
  final VoidCallback onOpenQuiz;
  final VoidCallback onOpenFlashcards;
  final ValueChanged<CourseStudySet> onCourseUpdated;
  final VoidCallback? onDeleteCourse;

  const CourseHubSheet({
    super.key,
    required this.course,
    required this.onOpenQuiz,
    required this.onOpenFlashcards,
    required this.onCourseUpdated,
    this.onDeleteCourse,
  });

  void _showCheatSheetDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: StudySnapColors.primaryTint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.description_outlined,
                  color: StudySnapColors.primary, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Cheat Sheet: ${course.courseName}',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                course.slideTitle,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: StudySnapColors.primary,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: StudySnapColors.bgLight,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: StudySnapColors.border),
                ),
                child: Text(
                  course.summaryCheatSheet.isNotEmpty
                      ? course.summaryCheatSheet
                      : course.keyPoints.map((e) => '• $e').join('\n'),
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.55,
                    color: StudySnapColors.textDark,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              StudyAudioService.speak(
                'Ringkasan ${course.courseName}, topik ${course.slideTitle}. ${course.summaryCheatSheet}',
              );
            },
            icon: const Icon(Icons.headphones_rounded, size: 18),
            label: const Text('PodStudy Audio'),
          ),
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(
                text: '${course.slideTitle}\n\n${course.summaryCheatSheet}',
              ));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Ringkasan Cheat Sheet disalin ke clipboard!'),
                  backgroundColor: StudySnapColors.success,
                ),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Salin'),
          ),
          PdfExportButton(
            compact: true,
            label: 'Ekspor Cheat Sheet ke PDF',
            onExport: () => PdfExportService.shareCheatSheet([course]),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: StudySnapColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: course.accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(course.iconData,
                      color: course.accentColor, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        course.courseName,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: StudySnapColors.textDark,
                        ),
                      ),
                      Text(
                        course.slideTitle,
                        style: const TextStyle(
                          fontSize: 13,
                          color: StudySnapColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onDeleteCourse != null)
                  IconButton(
                    tooltip: 'Hapus materi',
                    onPressed: () {
                      Navigator.pop(context);
                      onDeleteCourse!();
                    },
                    icon: const Icon(Icons.delete_outline_rounded,
                        color: StudySnapColors.danger),
                  ),
              ],
            ),
            if (course.imagePath != null &&
                File(course.imagePath!).existsSync()) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.file(
                  File(course.imagePath!),
                  height: 130,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              'Poin Kunci Diekstrak AI:',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: StudySnapColors.textDark,
              ),
            ),
            const SizedBox(height: 8),
            ...course.keyPoints.take(4).map(
                  (pt) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 5),
                          child: Icon(Icons.circle,
                              size: 6, color: StudySnapColors.primary),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            pt,
                            style: const TextStyle(
                              fontSize: 12.5,
                              height: 1.4,
                              color: StudySnapColors.textBody,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            const SizedBox(height: 16),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.25,
              children: [
                _ActionTile(
                  icon: Icons.quiz_rounded,
                  color: StudySnapColors.primary,
                  title: 'Quiz Arena',
                  subtitle: '${course.quizzes.length} Soal Aktif',
                  onTap: () {
                    Navigator.pop(context);
                    onOpenQuiz();
                  },
                ),
                _ActionTile(
                  icon: Icons.style_rounded,
                  color: StudySnapColors.success,
                  title: '3D Flashcards',
                  subtitle: '${course.flashcards.length} Kartu Leitner',
                  onTap: () {
                    Navigator.pop(context);
                    onOpenFlashcards();
                  },
                ),
                _ActionTile(
                  icon: Icons.graphic_eq_rounded,
                  color: StudySnapColors.teal,
                  title: 'Ask My Slide',
                  subtitle: 'Tanya AI Tutor',
                  onTap: () {
                    Navigator.pop(context);
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => AskMySlideSheet(
                        courseSet: course,
                        onCourseUpdated: onCourseUpdated,
                      ),
                    );
                  },
                ),
                _ActionTile(
                  icon: Icons.summarize_rounded,
                  color: StudySnapColors.warning,
                  title: 'Cheat Sheet',
                  subtitle: 'Ringkasan 1 Hal.',
                  onTap: () => _showCheatSheetDialog(context),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ActionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: StudySnapColors.textDark,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: StudySnapColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
