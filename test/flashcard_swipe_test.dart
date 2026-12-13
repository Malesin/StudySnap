import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memo/models/studysnap_models.dart';
import 'package:memo/screens/flashcards_tutor_screen.dart';
import 'package:memo/services/studysnap_storage.dart';
import 'package:memo/widgets/swipeable_flashcard.dart';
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

/// Host sederhana yang menyimpan daftar mata kuliah seperti di main.dart,
/// sehingga perubahan Box Leitner dari layar Flashcards bisa diperiksa.
class _FlashcardsHost extends StatefulWidget {
  final List<CourseStudySet> initialCourses;

  const _FlashcardsHost({super.key, required this.initialCourses});

  @override
  State<_FlashcardsHost> createState() => _FlashcardsHostState();
}

class _FlashcardsHostState extends State<_FlashcardsHost> {
  late List<CourseStudySet> courses = widget.initialCourses;

  int boxOf(String cardId) => courses
      .expand((c) => c.flashcards)
      .firstWhere((f) => f.id == cardId)
      .leitnerBox;

  Map<String, int> get boxes => {
        for (final f in courses.expand((c) => c.flashcards)) f.id: f.leitnerBox,
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FlashcardsTutorScreen(
        courses: courses,
        selectedCourseId: null,
        onCourseUpdated: (updated) => setState(() {
          courses = [
            for (final c in courses) c.id == updated.id ? updated : c,
          ];
        }),
        onBackToHome: () {},
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PathProviderPlatform.instance = FakePathProviderPlatform();
  });

  testWidgets('Geser kartu: kanan = naik 1 Box, kiri = kembali ke Box 1',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final courses = (await tester.runAsync(StudySnapStorage.loadCourses))!;
    final hostKey = GlobalKey<_FlashcardsHostState>();

    // Frame pertama memulai animasi, kedua menuntaskannya, ketiga
    // menggambar SnackBar yang muncul setelah kartu terlempar.
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
    }

    await tester.pumpWidget(MaterialApp(
      home: _FlashcardsHost(key: hostKey, initialCourses: courses),
    ));
    await tester.pump();

    // Box 3 terbuka pertama kali dengan kartu Paxos (fc_paxos_3) di depan.
    expect(find.text('Sistem Leitner (Box 3/5)'), findsOneWidget);
    expect(find.text('Bagaimana Paxos mencegah Split-Brain?'), findsOneWidget);
    expect(hostKey.currentState!.boxOf('fc_paxos_3'), 3);

    // Geser sedikit lalu lepas: kartu kembali ke tengah, Box tidak berubah.
    final before = Map.of(hostKey.currentState!.boxes);
    await tester.drag(find.byType(SwipeableFlashcard), const Offset(40, 0));
    await settle();
    expect(hostKey.currentState!.boxes, before);
    expect(find.text('Bagaimana Paxos mencegah Split-Brain?'), findsOneWidget);

    // Saat diseret ke kanan, label "HAFAL" muncul.
    final gesture = await tester
        .startGesture(tester.getCenter(find.byType(SwipeableFlashcard)));
    await gesture.moveBy(const Offset(20, 0));
    await gesture.moveBy(const Offset(80, 0));
    await tester.pump();
    expect(find.text('HAFAL'), findsOneWidget);
    expect(find.text('LUPA'), findsNothing);
    await gesture.moveBy(const Offset(-100, 0));
    await gesture.up();
    await settle();
    expect(hostKey.currentState!.boxes, before);

    // Geser kanan (Hafal): fc_paxos_3 naik dari Box 3 ke Box 4.
    await tester.drag(find.byType(SwipeableFlashcard), const Offset(300, 0));
    await settle();
    expect(hostKey.currentState!.boxOf('fc_paxos_3'), 4);
    expect(find.text('Bagus! Kartu naik ke Box 4.'), findsOneWidget);

    // Kartu berikutnya di Box 3 tampil; geser kiri (Lupa) -> kembali ke Box 1.
    final box3Before = hostKey.currentState!.boxes.entries
        .where((e) => e.value == 3)
        .map((e) => e.key)
        .toSet();
    await tester.drag(find.byType(SwipeableFlashcard), const Offset(-300, 0));
    await settle();

    final after = hostKey.currentState!.boxes;
    final demoted = box3Before.where((id) => after[id] == 1).toList();
    expect(demoted, hasLength(1));
    expect(after.entries.where((e) => e.value == 3),
        hasLength(box3Before.length - 1));
    expect(after['fc_paxos_3'], 4);
    // SnackBar lama keluar dulu (animasi) sebelum SnackBar baru tampil.
    await tester.pumpAndSettle();
    expect(
      find.text('Kartu dipindahkan ke Box 1 untuk review lebih sering.'),
      findsOneWidget,
    );

    // Ketuk kartu tetap membalik ke sisi jawaban.
    await tester.tap(find.byType(SwipeableFlashcard));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('JAWABAN & KONSEP'), findsOneWidget);

    // Biarkan SnackBar selesai agar tidak ada timer tertunda.
    await tester.pump(const Duration(seconds: 3));
  });
}
