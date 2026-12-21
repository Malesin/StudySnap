import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memo/main.dart';
import 'package:memo/screens/auth_screen.dart';
import 'package:memo/services/gemini_study_service.dart';
import 'package:memo/services/slide_document_parser.dart';
import 'package:memo/services/studysnap_storage.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PathProviderPlatform.instance = FakePathProviderPlatform();
  });

  test('1. Storage seeding & readiness score calculation', () async {
    final courses = await StudySnapStorage.loadCourses();
    expect(courses.length, 3);
    expect(courses.any((c) => c.courseName == 'Sistem Terdistribusi'), isTrue);
    expect(courses.any((c) => c.courseName == 'Mobile Computing'), isTrue);
    expect(courses.any((c) => c.courseName == 'Jaringan Komputer'), isTrue);

    final readiness = StudySnapStorage.calculateReadinessPercent(courses);
    expect(readiness, inInclusiveRange(60, 95));

    final profile = await StudySnapStorage.loadProfile();
    expect(profile.firstName, 'Ryan');
  });

  test('2. Offline fallback AI generation creates 5 quizzes & flashcards',
      () async {
    final result = await GeminiStudyService.generateStudySetFromSlide(
      slideText:
          'Konsensus Paxos menggunakan Proposer, Acceptor, dan Learner untuk mencegah Split-Brain.',
      preferredCourseName: 'Sistem Terdistribusi',
      slideTitleHint: 'Paxos Consensus',
    );

    expect(result.usedCloudGemini, isFalse);
    expect(result.studySet.quizzes.length, 5);
    expect(result.studySet.flashcards.isNotEmpty, isTrue);
    expect(result.studySet.summaryCheatSheet.isNotEmpty, isTrue);
  });

  testWidgets('3. StudySnap UI navigation & interactive flow test (Mobile Viewport)',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      await tester.pumpWidget(
        const MaterialApp(home: MainShellScreen()),
      );
      await Future.delayed(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 100));
    });

    // Verifikasi Home Dashboard (Mockup #4)
    expect(find.text('StudySnap'), findsOneWidget);
    expect(find.text('Halo, Ryan 👋'), findsOneWidget);
    expect(find.text('Jepret Slide Kuliah'), findsOneWidget);
    expect(find.text('Mata Kuliah Terkini'), findsOneWidget);
    expect(find.text('Mobile Computing'), findsOneWidget);

    // Navigasi ke Camera Scan (Mockup #5)
    await tester.tap(find.text('Camera Scan'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Smart Camera'), findsOneWidget);
    expect(find.text('PPT/PDF/Word'), findsOneWidget);
    expect(find.text('Generate 5 Kuis Sekarang'), findsOneWidget);

    // Kembali ke Home lewat tombol X lalu buka tab Quiz Arena (Mockup #2)
    await tester.tap(find.byIcon(Icons.close_rounded).first);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Jepret Slide Kuliah'), findsOneWidget);

    await tester.tap(find.text('Quiz Arena'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Soal 1 dari 5'), findsOneWidget);
    expect(find.text('ACTIVE RECALL'), findsOneWidget);

    // Pilih jawaban B untuk membuka Pembahasan Gemini AI
    await tester.tap(find.text('B'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Pembahasan Gemini AI:'), findsOneWidget);

    // Buka tab Flashcards (Mockup #1)
    await tester.tap(find.text('Flashcards'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Review kecil, ingatan panjang.'), findsOneWidget);
    expect(find.text('Sistem Leitner (Box 3/5)'), findsOneWidget);
    expect(find.text('Bagaimana Paxos mencegah Split-Brain?'), findsOneWidget);
    expect(find.text('Ask My Slide'), findsOneWidget);

    // Tap kartu untuk flip 3D dan cek sisi belakang muncul
    await tester.tap(find.text('Bagaimana Paxos mencegah Split-Brain?'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('JAWABAN & KONSEP'), findsOneWidget);

    // Buka tab Profile
    await tester.tap(find.text('Profile'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Profil & Pengaturan AI'), findsOneWidget);
    expect(find.text('One-Page Exam Cheat Sheet'), findsOneWidget);
  });

  testWidgets('4. Compact viewport (800x600) has zero layout overflow across tabs',
      (WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(
        const MaterialApp(home: MainShellScreen()),
      );
      await Future.delayed(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 100));
    });

    await tester.tap(find.text('Camera Scan'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Smart Camera'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close_rounded).first);
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.text('Flashcards'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Sistem Leitner (Box 3/5)'), findsOneWidget);
  });

  testWidgets('5. End-to-end slide capture -> Quiz Arena -> Diagnostic Map',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      await tester.pumpWidget(
        const MaterialApp(home: MainShellScreen()),
      );
      await Future.delayed(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 100));
    });

    // Buka Camera Scan lewat CTA Home ("Mulai scan slide")
    await tester.tap(find.text('Mulai scan slide'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Generate 5 Kuis Sekarang'), findsOneWidget);

    // Tekan tombol Generate 5 Kuis Sekarang
    await tester.runAsync(() async {
      await tester.tap(find.text('Generate 5 Kuis Sekarang'));
      await tester.pump(const Duration(milliseconds: 50));
      await Future.delayed(const Duration(milliseconds: 800));
      await tester.pump(const Duration(milliseconds: 100));
    });

    // Harus otomatis masuk ke Quiz Arena Soal 1 dari 5
    expect(find.text('Soal 1 dari 5'), findsOneWidget);

    // Jawab 5 soal berurutan
    for (int q = 1; q <= 5; q++) {
      await tester.tap(find.text('B'));
      await tester.pump(const Duration(milliseconds: 100));
      if (q < 5) {
        await tester.ensureVisible(find.text('Lanjut ke Soal ${q + 1}'));
        await tester.tap(find.text('Lanjut ke Soal ${q + 1}'));
        await tester.pump(const Duration(milliseconds: 100));
      } else {
        await tester.ensureVisible(find.text('Lihat Hasil & Diagnostik'));
        await tester.tap(find.text('Lihat Hasil & Diagnostik'));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    // Verifikasi layar hasil & peta diagnostik muncul
    expect(find.text('Peta Diagnostik Pemahaman'), findsOneWidget);
    expect(find.text('Skor Akhir'), findsOneWidget);
  });

  test('6. PPTX file parser extracts slides, count, and bullet points',
      () async {
    final archive = Archive();
    const slide1Xml = '''
<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
  <p:cSld><p:spTree><p:sp><p:txBody>
    <a:p><a:r><a:t>Arsitektur Microservices</a:t></a:r></a:p>
    <a:p><a:r><a:t>Komunikasi antar layanan lewat REST API dan gRPC</a:t></a:r></a:p>
  </p:txBody></p:sp></p:spTree></p:cSld>
</p:sld>''';
    const slide2Xml = '''
<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
  <p:cSld><p:spTree><p:sp><p:txBody>
    <a:p><a:r><a:t>Database per Service menjamin isolasi data mandiri</a:t></a:r></a:p>
  </p:txBody></p:sp></p:spTree></p:cSld>
</p:sld>''';

    archive.addFile(ArchiveFile(
      'ppt/slides/slide1.xml',
      utf8.encode(slide1Xml).length,
      utf8.encode(slide1Xml),
    ));
    archive.addFile(ArchiveFile(
      'ppt/slides/slide2.xml',
      utf8.encode(slide2Xml).length,
      utf8.encode(slide2Xml),
    ));

    final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final parsed = await SlideDocumentParser.parsePickedFile(
      fileName: 'Pertemuan_5_Microservices.pptx',
      bytes: zipBytes,
    );

    expect(parsed.extension, 'pptx');
    expect(parsed.slideCount, 2);
    expect(parsed.inferredTitle, 'Arsitektur Microservices');
    expect(parsed.extractedText, contains('Database per Service'));
  });

  test('7. Word (.docx) & PDF compressed stream parsers extract accurate quiz material',
      () async {
    // 7A. Buat dokumen Word (.docx) minimal berisi heading & definisi konsep
    final docxArchive = Archive();
    const documentXml = '''
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    <w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>Normalisasi Basis Data</w:t></w:r></w:p>
    <w:p><w:r><w:t>First Normal Form (1NF) adalah aturan yang memastikan setiap kolom bernilai atomik tanpa atribut berulang.</w:t></w:r></w:p>
    <w:p><w:pPr><w:pStyle w:val="Heading2"/></w:pPr><w:r><w:t>Second Normal Form (2NF)</w:t></w:r></w:p>
    <w:p><w:r><w:t>Partial Dependency adalah ketergantungan atribut bukan kunci hanya pada sebagian primary key komposit.</w:t></w:r></w:p>
    <w:p><w:r><w:t>Third Normal Form (3NF) berfungsi untuk menghilangkan ketergantungan transitif antar kolom non-kunci.</w:t></w:r></w:p>
    <w:p><w:r><w:t>Denormalisasi digunakan untuk mempercepat query baca pada data warehouse berskala besar.</w:t></w:r></w:p>
    <w:p><w:r><w:t>Foreign Key merupakan kolom rujukan yang menjaga integritas referensial antar dua tabel relasional.</w:t></w:r></w:p>
  </w:body>
</w:document>''';
    docxArchive.addFile(ArchiveFile(
      'word/document.xml',
      utf8.encode(documentXml).length,
      utf8.encode(documentXml),
    ));
    final docxBytes = Uint8List.fromList(ZipEncoder().encode(docxArchive));
    final parsedDocx = await SlideDocumentParser.parsePickedFile(
      fileName: 'Materi_Basis_Data.docx',
      bytes: docxBytes,
    );

    expect(parsedDocx.extension, 'docx');
    expect(parsedDocx.inferredTitle, 'Normalisasi Basis Data');
    expect(parsedDocx.sections.length, 2);

    // Uji generasi kuis berbasis isi DOCX asli (harus tanpa distractor filler aneh)
    final quizResult = await GeminiStudyService.generateStudySetFromSlide(
      slideText: parsedDocx.extractedText,
      documentSections: parsedDocx.sections,
      slideTitleHint: parsedDocx.inferredTitle,
      slideCountOverride: parsedDocx.slideCount,
    );
    expect(quizResult.studySet.quizzes.length, 5);
    final allText = quizResult.studySet.quizzes
        .map((q) => '${q.question} ${q.options.join(" ")} ${q.explanation}')
        .join(' ');
    expect(allText, isNot(contains('printer lokal')));
    expect(allText, contains('1NF'));
    expect(allText, contains('3NF'));

    // 7B. Buat PDF minimal dengan FlateDecode zlib stream
    const pdfStreamContent =
        'BT /F1 12 Tf 72 720 Td (Sistem Operasi Manajemen Memori) Tj ET\n'
        'BT /F1 12 Tf 72 700 Td (Paging adalah teknik membagi memori fisik menjadi blok berukuran tetap bernama frame.) Tj ET';
    final compressed = zlib.encode(utf8.encode(pdfStreamContent));
    final pdfRaw = BytesBuilder()
      ..add(latin1.encode('%PDF-1.4\n1 0 obj << /Type /Page >> endobj\n2 0 obj << /Filter /FlateDecode >>\nstream\n'))
      ..add(compressed)
      ..add(latin1.encode('\nendstream\nendobj\n%%EOF'));

    final parsedPdf = await SlideDocumentParser.parsePickedFile(
      fileName: 'Manajemen_Memori.pdf',
      bytes: pdfRaw.toBytes(),
    );
    expect(parsedPdf.extension, 'pdf');
    expect(parsedPdf.extractedText, contains('Paging adalah teknik membagi memori'));
  });

  testWidgets('8. Auth screen memvalidasi form daftar sebelum ke Supabase',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: RegisterScreen()),
    );
    await tester.pump();

    // Halaman Daftar tampil (terpisah dari halaman Masuk).
    expect(find.text('Daftar'), findsWidgets);
    expect(find.text('Sudah punya akun? '), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);

    // Submit form kosong -> pesan validasi muncul, tidak masuk Home.
    await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Daftar'));
    await tester.pump();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Daftar'));
    await tester.pump();
    expect(find.text('Nama lengkap minimal 3 karakter'), findsOneWidget);
    expect(find.text('Masukkan alamat email yang valid'), findsOneWidget);
    expect(find.text('Password minimal 6 karakter'), findsOneWidget);
  });
}
