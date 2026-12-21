import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memo/widgets/pomodoro_timer_dialog.dart';

void main() {
  Future<void> pumpDialog(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: PomodoroTimerDialog())),
    );
  }

  testWidgets('Pomodoro: fokus 25 menit -> istirahat 5 menit -> fokus lagi',
      (tester) async {
    await pumpDialog(tester);

    expect(find.text('Fokus'), findsOneWidget);
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Sesi fokus selesai: 0'), findsOneWidget);

    await tester.tap(find.text('Mulai'));
    await tester.pump();
    expect(find.text('Jeda'), findsOneWidget);

    await tester.pump(const Duration(minutes: 24, seconds: 59));
    expect(find.text('00:01'), findsOneWidget);
    expect(find.text('Fokus'), findsOneWidget);

    // Fokus habis -> otomatis masuk fase istirahat.
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Istirahat'), findsOneWidget);
    expect(find.text('05:00'), findsOneWidget);
    expect(find.text('Sesi fokus selesai: 1'), findsOneWidget);
    expect(
      find.text('Sesi fokus selesai! Waktunya istirahat 5 menit.'),
      findsOneWidget,
    );

    await tester.pump(const Duration(minutes: 2));
    expect(find.text('03:00'), findsOneWidget);

    // Istirahat habis -> kembali ke fokus, timer tetap berjalan.
    await tester.pump(const Duration(minutes: 3));
    expect(find.text('Fokus'), findsOneWidget);
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Sesi fokus selesai: 1'), findsOneWidget);
    expect(find.text('Istirahat selesai. Ayo fokus lagi 25 menit!'),
        findsOneWidget);
    expect(find.text('Jeda'), findsOneWidget);

    await tester.pump(const Duration(seconds: 10));
    expect(find.text('24:50'), findsOneWidget);
  });

  testWidgets('Pomodoro: jeda menghentikan waktu, reset kembali ke awal',
      (tester) async {
    await pumpDialog(tester);

    await tester.tap(find.text('Mulai'));
    await tester.pump(const Duration(minutes: 25, seconds: 30));
    expect(find.text('Istirahat'), findsOneWidget);
    expect(find.text('04:30'), findsOneWidget);

    await tester.tap(find.text('Jeda'));
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('04:30'), findsOneWidget);
    expect(find.text('Mulai'), findsOneWidget);

    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(find.text('Fokus'), findsOneWidget);
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('Sesi fokus selesai: 0'), findsOneWidget);
  });
}
