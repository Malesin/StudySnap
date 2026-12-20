import 'package:flutter_test/flutter_test.dart';
import 'package:memo/services/gemini_study_service.dart';
import 'package:memo/services/slide_document_parser.dart';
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

/// Teks OCR tiruan dari 3 foto slide kuliah (urut sesuai pilihan galeri)
const _photo1 = '''
Manajemen Memori
Paging adalah teknik membagi memori fisik menjadi blok berukuran tetap bernama frame.
Page Table merupakan struktur data yang memetakan halaman logis ke frame fisik.
''';

const _photo2 = '''
Virtual Memory
Demand Paging adalah metode memuat halaman ke memori hanya ketika dibutuhkan proses.
Page Fault terjadi ketika halaman yang diakses belum berada di memori utama.
''';

const _photo3 = '''
Algoritma Penggantian Halaman
LRU adalah algoritma yang mengganti halaman yang paling lama tidak digunakan.
FIFO merupakan algoritma yang mengganti halaman yang paling awal dimuat ke memori.
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PathProviderPlatform.instance = FakePathProviderPlatform();
  });

  group('Scan multi-foto galeri', () {
    test('combinePhotoTexts: setiap foto menjadi satu slide, urut', () {
      final combined =
          SlideDocumentParser.combinePhotoTexts([_photo1, _photo2, _photo3]);

      expect(combined.slideCount, 3);
      expect(combined.sections.length, 3);
      expect(
        combined.sections.map((s) => s.title).toList(),
        ['Manajemen Memori', 'Virtual Memory', 'Algoritma Penggantian Halaman'],
      );
      expect(combined.inferredTitle, 'Manajemen Memori');

      final text = combined.extractedText;
      expect(text, contains('=== Foto 1: Manajemen Memori ==='));
      expect(text, contains('=== Foto 3: Algoritma Penggantian Halaman ==='));
      expect(text.indexOf('Paging adalah'), lessThan(text.indexOf('Demand Paging')));
      expect(text.indexOf('Demand Paging'), lessThan(text.indexOf('LRU adalah')));
    });

    test('combinePhotoTexts: foto tanpa teks tetap dihitung sebagai slide', () {
      final combined =
          SlideDocumentParser.combinePhotoTexts([null, _photo2, '   ']);

      expect(combined.slideCount, 3);
      expect(combined.sections.length, 3);
      expect(combined.sections[0].title, 'Foto 1');
      expect(combined.sections[0].points, isEmpty);
      expect(combined.sections[2].points, isEmpty);
      expect(combined.inferredTitle, 'Virtual Memory');
    });

    test(
        'generateStudySetFromPhotos (offline, tanpa API key): 3 foto -> 1 set belajar dengan 3 slide',
        () async {
      final result = await GeminiStudyService.generateStudySetFromPhotos(
        imagePaths: const ['foto_1.jpg', 'foto_2.jpg', 'foto_3.jpg'],
        ocrTexts: const [_photo1, _photo2, _photo3],
      );

      expect(result.usedCloudGemini, isFalse);
      final set = result.studySet;
      expect(set.slideCount, 3);
      expect(set.slideTitle, 'Manajemen Memori');
      expect(set.imagePath, 'foto_1.jpg');
      expect(set.quizzes.length, 5);
      expect(set.flashcards, isNotEmpty);

      // Materi dari foto pertama dan terakhir sama-sama ikut masuk ke set belajar
      final allText = [
        set.summaryCheatSheet,
        ...set.keyPoints,
        ...set.quizzes
            .map((q) => '${q.question} ${q.options.join(' ')} ${q.explanation}'),
        ...set.flashcards.map((f) => '${f.front} ${f.back}'),
      ].join(' ');
      expect(allText, contains('Paging'));
      expect(allText, anyOf(contains('LRU'), contains('FIFO')));
    });

    test(
        'generateStudySetFromPhotos (offline): foto tanpa teks terbaca tetap menghasilkan set dengan jumlah slide = jumlah foto',
        () async {
      final result = await GeminiStudyService.generateStudySetFromPhotos(
        imagePaths: const ['a.jpg', 'b.jpg', 'c.jpg', 'd.jpg'],
        ocrTexts: const [null, null, null, null],
      );

      expect(result.usedCloudGemini, isFalse);
      expect(result.studySet.slideCount, 4);
      expect(result.studySet.imagePath, 'a.jpg');
      expect(result.studySet.quizzes, isNotEmpty);
    });

    test('alur 1 foto tetap sama: imagePath tunggal jadi sampul', () async {
      final result = await GeminiStudyService.generateStudySetFromSlide(
        imagePath: 'tunggal.jpg',
        slideText: _photo1,
      );

      expect(result.studySet.imagePath, 'tunggal.jpg');
      expect(result.studySet.quizzes.length, 5);
    });

    test('batas foto per set belajar adalah 10', () {
      expect(GeminiStudyService.maxPhotosPerStudySet, 10);
    });
  });
}
