import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:memo/services/pdf_export_service.dart';
import 'package:memo/services/studysnap_storage.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show FakePathProviderPlatform;

bool _looksLikePdf(List<int> bytes) =>
    bytes.length > 1000 && latin1.decode(bytes.sublist(0, 5)) == '%PDF-';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PathProviderPlatform.instance = FakePathProviderPlatform();
  });

  test('Cheat Sheet PDF dibangun dari semua mata kuliah demo', () async {
    final courses = await StudySnapStorage.loadCourses();
    expect(courses, isNotEmpty);

    final allBytes = await PdfExportService.buildCheatSheetPdf(courses);
    expect(_looksLikePdf(allBytes), isTrue);

    final singleBytes =
        await PdfExportService.buildCheatSheetPdf([courses.first]);
    expect(_looksLikePdf(singleBytes), isTrue);

    final emptyBytes = await PdfExportService.buildCheatSheetPdf([]);
    expect(_looksLikePdf(emptyBytes), isTrue);
  });

  test('PDF hasil kuis memuat skor, pembahasan & peta diagnostik', () async {
    final courses = await StudySnapStorage.loadCourses();
    for (final course in courses) {
      expect(course.quizzes, isNotEmpty);
      // Jawab soal genap dengan benar, soal ganjil salah, soal terakhir kosong.
      final answers = <int, int>{};
      for (int i = 0; i < course.quizzes.length - 1; i++) {
        final q = course.quizzes[i];
        answers[i] = i.isEven ? q.correctIndex : (q.correctIndex + 1) % 4;
      }

      final bytes = await PdfExportService.buildQuizResultPdf(
        course: course,
        userAnswers: answers,
      );
      expect(_looksLikePdf(bytes), isTrue);

      final stats =
          PdfExportService.topicDiagnostics(course.quizzes, answers);
      expect(stats.fold<int>(0, (sum, s) => sum + s.total),
          course.quizzes.length);
    }
  });
}
