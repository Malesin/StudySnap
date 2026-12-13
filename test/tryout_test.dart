import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memo/models/studysnap_models.dart';
import 'package:memo/screens/tryout_screen.dart';
import 'package:memo/services/tryout_service.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakePathProviderPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  @override
  Future<String?> getApplicationDocumentsPath() async => '.';

  @override
  Future<String?> getTemporaryPath() async => '.';
}

CourseStudySet _set(String id, String course, int count,
    {String topic = 'Konsep Utama'}) {
  return CourseStudySet(
    id: id,
    courseName: course,
    slideTitle: 'Materi $id',
    slideCount: 10,
    score: 70,
    keyPoints: const [],
    summaryCheatSheet: '',
    flashcards: const [],
    lastStudiedAt: DateTime(2026, 12, 1),
    quizzes: List.generate(
      count,
      (i) => QuizQuestion(
        id: '$id-q$i',
        question: 'Pertanyaan $id nomor $i?',
        options: const ['Opsi satu', 'Opsi dua', 'Opsi tiga', 'Opsi empat'],
        correctIndex: 0,
        explanation: 'Pembahasan $id nomor $i.',
        topicTag: i.isEven ? topic : '$topic Lanjut',
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PathProviderPlatform.instance = FakePathProviderPlatform();
  });

  group('TryoutService pooling', () {
    test('pools from every selected set without duplicates', () {
      final sets = [_set('a', 'Jarkom', 5), _set('b', 'Sisdis', 5)];
      final pool = TryoutService.buildQuestionPool(sets,
          questionCount: 10, random: Random(1));
      expect(pool.length, 10);
      expect(pool.map((q) => q.quiz.id).toSet().length, 10);
      expect(pool.where((q) => q.courseName == 'Jarkom').length, 5);
    });

    test('caps at available questions and balances across courses', () {
      final sets = [
        _set('a', 'Jarkom', 8),
        _set('b', 'Sisdis', 2),
        _set('c', 'Mobile', 0),
      ];
      expect(TryoutService.availableQuestionCount(sets), 10);

      final all = TryoutService.buildQuestionPool(sets,
          questionCount: 99, random: Random(2));
      expect(all.length, 10);

      final four = TryoutService.buildQuestionPool(sets,
          questionCount: 4, random: Random(3));
      expect(four.length, 4);
      expect(four.where((q) => q.courseName == 'Sisdis').length, 2);
      expect(four.where((q) => q.courseName == 'Jarkom').length, 2);
    });

    test('returns empty pool when nothing is selected', () {
      expect(
          TryoutService.buildQuestionPool(const [], questionCount: 10),
          isEmpty);
    });
  });

  group('TryoutService scoring', () {
    test('grades answers and builds course/topic breakdowns', () {
      final sets = [_set('a', 'Jarkom', 2), _set('b', 'Sisdis', 2)];
      final pool = TryoutService.buildQuestionPool(sets,
          questionCount: 4, random: Random(4));

      // Benar untuk semua soal Jarkom, salah satu Sisdis, satu Sisdis kosong.
      final answers = <int, int>{};
      var sisdisSeen = 0;
      for (var i = 0; i < pool.length; i++) {
        if (pool[i].courseName == 'Jarkom') {
          answers[i] = 0;
        } else if (sisdisSeen++ == 0) {
          answers[i] = 2;
        }
      }

      final r = TryoutService.grade(pool, answers);
      expect(r.total, 4);
      expect(r.correct, 2);
      expect(r.answered, 3);
      expect(r.wrong, 1);
      expect(r.unanswered, 1);
      expect(r.scorePercent, 50);

      final byCourse = {for (final b in r.byCourse) b.label: b};
      expect(byCourse['Jarkom']!.percent, 100);
      expect(byCourse['Jarkom']!.isMastered, isTrue);
      expect(byCourse['Sisdis']!.correct, 0);
      // Diurutkan dari yang paling lemah.
      expect(r.byCourse.first.label, 'Sisdis');
      expect(r.byTopic.fold<int>(0, (s, b) => s + b.total), 4);
    });

    test('empty exam scores zero', () {
      final r = TryoutService.grade(const [], const {});
      expect(r.scorePercent, 0);
      expect(r.byCourse, isEmpty);
    });

    test('formats durations', () {
      expect(TryoutService.formatDuration(0), '00:00');
      expect(TryoutService.formatDuration(125), '02:05');
      expect(TryoutService.formatDuration(3725), '1:02:05');
    });

    test('history persists newest first and is capped', () async {
      for (var i = 0; i < TryoutService.maxHistory + 3; i++) {
        await TryoutService.saveAttempt(TryoutAttempt(
          examLabel: 'UTS',
          takenAt: DateTime(2026, 12, 1, 8, i),
          scorePercent: i,
          correct: i,
          total: 30,
          durationSeconds: 1800,
          usedSeconds: 900,
          courseNames: const ['Jarkom'],
        ));
      }
      final history = await TryoutService.loadHistory();
      expect(history.length, TryoutService.maxHistory);
      expect(history.first.scorePercent, TryoutService.maxHistory + 2);
    });
  });

  group('TryoutScreen widget', () {
    Future<void> pumpTryout(WidgetTester tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final courses = [
        _set('a', 'Jaringan Komputer', 3, topic: 'Routing'),
        _set('b', 'Sistem Terdistribusi', 3, topic: 'Konsensus'),
      ];
      await tester.pumpWidget(MaterialApp(home: TryoutScreen(courses: courses)));
      await tester.pumpAndSettle();
    }

    testWidgets('runs a short tryout end to end', (tester) async {
      await pumpTryout(tester);

      expect(find.text('Simulasi Ujian (Tryout)'), findsOneWidget);
      expect(find.text('6 soal tersedia'), findsOneWidget);

      // Hanya pakai materi Jaringan Komputer, 3 soal, mode UAS.
      await tester.tap(find.text('Sistem Terdistribusi'));
      await tester.pump();
      expect(find.text('3 soal tersedia'), findsOneWidget);
      await tester.tap(find.text('UAS'));
      await tester.pump();

      await tester.tap(find.textContaining('Mulai Tryout'));
      await tester.pump();

      expect(find.text('Tryout UAS'), findsOneWidget);
      expect(find.text('Soal 1 dari 3'), findsOneWidget);
      expect(find.text('05:00'), findsOneWidget);

      // Soal 1: jawab benar (A). Tidak ada pembahasan selama ujian.
      await tester.tap(find.text('A'));
      await tester.pump();
      expect(find.text('Terjawab 1/3'), findsOneWidget);
      expect(find.textContaining('Pembahasan'), findsNothing);

      // Soal 2: jawab salah (C) lalu tandai ragu-ragu.
      await tester.tap(find.text('Berikutnya'));
      await tester.pump();
      expect(find.text('Soal 2 dari 3'), findsOneWidget);
      await tester.tap(find.text('C'));
      await tester.pump();
      await tester.tap(find.text('Tandai ragu-ragu'));
      await tester.pump();
      expect(find.text('Batal ragu-ragu'), findsOneWidget);

      // Lompat lewat navigator ke soal 3 dan biarkan kosong.
      await tester.ensureVisible(find.byKey(const ValueKey('tryout-nav-2')));
      await tester.tap(find.byKey(const ValueKey('tryout-nav-2')));
      await tester.pump();
      expect(find.text('Soal 3 dari 3'), findsOneWidget);

      // Timer berjalan.
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('04:57'), findsOneWidget);

      await tester.tap(find.text('Kumpulkan'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 soal belum dijawab'), findsOneWidget);
      await tester.tap(find.text('Ya, kumpulkan'));
      await tester.pumpAndSettle();

      expect(find.text('Skor Akhir'), findsOneWidget);
      expect(find.text('33'), findsOneWidget);
      expect(find.text('1 / 3'), findsOneWidget);
      expect(find.text('Rekap per Mata Kuliah'), findsOneWidget);
      expect(find.text('Peta Diagnostik Pemahaman'), findsOneWidget);
      expect(find.text('Pembahasan Soal'), findsOneWidget);
      expect(find.text('Tidak dijawab'), findsOneWidget);
      expect(find.text('Salah'), findsWidgets);

      final history = await TryoutService.loadHistory();
      expect(history.length, 1);
      expect(history.first.examLabel, 'UAS');
      expect(history.first.scorePercent, 33);

      // Ulangi kembali ke layar pengaturan, riwayat tampil.
      await tester.ensureVisible(find.text('Ulangi Tryout'));
      await tester.tap(find.text('Ulangi Tryout'));
      await tester.pumpAndSettle();
      expect(find.text('Riwayat Tryout'), findsOneWidget);
    });

    testWidgets('auto-submits when the timer runs out', (tester) async {
      await pumpTryout(tester);

      await tester.tap(find.text('5 menit'));
      await tester.pump();
      await tester.tap(find.textContaining('Mulai Tryout'));
      await tester.pump();
      expect(find.text('Soal 1 dari 6'), findsOneWidget);

      await tester.tap(find.text('A'));
      await tester.pump();

      await tester.pump(const Duration(minutes: 5));
      await tester.pumpAndSettle();

      expect(find.text('Skor Akhir'), findsOneWidget);
      expect(find.text('Waktu habis — jawaban dikumpulkan otomatis.'),
          findsOneWidget);
      expect(find.text('1 / 6'), findsOneWidget);
    });
  });
}
