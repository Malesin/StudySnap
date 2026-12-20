import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import '../models/studysnap_models.dart';
import 'slide_document_parser.dart';
import 'studysnap_storage.dart';

/// Hasil generasi paket belajar oleh AI Multimodal atau Document Analyzer Lokal
class GeneratedStudyResult {
  final CourseStudySet studySet;
  final bool usedCloudGemini;
  final String modelUsedLabel;
  final String? fallbackReason;

  const GeneratedStudyResult({
    required this.studySet,
    required this.usedCloudGemini,
    required this.modelUsedLabel,
    this.fallbackReason,
  });
}

class _ConceptFact {
  final String sectionTitle;
  final String statement;
  final String? term;
  final String? explanation;

  const _ConceptFact({
    required this.sectionTitle,
    required this.statement,
    this.term,
    this.explanation,
  });
}

/// Layanan Gemini AI (2.5 Pro / 2.5 Flash) & Document-Grounded Quiz Synthesizer
class GeminiStudyService {
  static Future<List<String>> _getOrderedModels() async {
    final mode = await StudySnapStorage.getPreferredGeminiMode();
    if (mode == 'fast_flash') {
      return const [
        'gemini-3.5-flash-lite',
        'gemini-flash-latest',
        'gemini-2.5-flash-lite',
        'gemini-2.5-flash',
        'gemini-2.0-flash',
      ];
    }
    return const [
      'gemini-flash-latest',
      'gemini-3.5-flash-lite',
      'gemini-2.5-pro',
      'gemini-pro-latest',
      'gemini-2.5-flash',
      'gemini-2.5-flash-lite',
    ];
  }

  /// Batas jumlah foto galeri yang digabung menjadi satu paket belajar
  static const int maxPhotosPerStudySet = 10;

  /// Menggabungkan beberapa foto slide (urut) menjadi satu paket belajar:
  /// setiap foto = satu slide, sehingga `slideCount` sama dengan jumlah foto.
  static Future<GeneratedStudyResult> generateStudySetFromPhotos({
    required List<String> imagePaths,
    required List<String?> ocrTexts,
    String? preferredCourseName,
    String? slideTitleHint,
  }) {
    final combined = SlideDocumentParser.combinePhotoTexts(ocrTexts);
    // Foto tanpa teks tetap dihitung lewat slideCountOverride & dikirim sebagai gambar,
    // tetapi tidak dijadikan bagian kosong agar analyzer offline tidak membuat soal dari judul kosong.
    final readableSections =
        combined.sections.where((s) => s.points.isNotEmpty).toList();
    return generateStudySetFromSlide(
      imagePaths: imagePaths,
      slideText: readableSections.isEmpty ? null : combined.extractedText,
      documentSections: readableSections.isEmpty ? null : readableSections,
      preferredCourseName: preferredCourseName,
      slideTitleHint: slideTitleHint ?? combined.inferredTitle,
      slideCountOverride: imagePaths.length,
    );
  }

  /// Menganalisis foto slide, file PPTX/PDF/Word (.docx), atau teks menjadi kuis & flashcards akurat
  static Future<GeneratedStudyResult> generateStudySetFromSlide({
    String? imagePath,
    List<String>? imagePaths,
    Uint8List? pdfBytes,
    String? slideText,
    List<DocumentSection>? documentSections,
    String? preferredCourseName,
    String? slideTitleHint,
    int? slideCountOverride,
  }) async {
    final apiKey = await StudySnapStorage.getGeminiApiKey();
    String? lastError;

    // Semua foto yang dikirim (urut); foto pertama menjadi sampul paket belajar
    final allImagePaths = <String>[
      if (imagePath != null && imagePath.isNotEmpty) imagePath,
      ...?imagePaths?.where((path) => path.isNotEmpty),
    ];
    final coverImagePath =
        allImagePaths.isNotEmpty ? allImagePaths.first : null;

    // Bangun konteks terstruktur dari sections jika tersedia agar Gemini membaca seluruh bab/slide
    final structuredContent = _composeStructuredContext(
      slideText: slideText,
      sections: documentSections,
    );

    if (apiKey != null && apiKey.isNotEmpty) {
      final clippedContent = structuredContent.length > 36000
          ? '${structuredContent.substring(0, 36000)}\n...[terpotong karena batas konteks]'
          : structuredContent;

      final promptText = '''
Kamu adalah ahli pembuat soal evaluasi akademik & tutor mahasiswa pada aplikasi StudySnap.
Baca dan analisis secara mendalam seluruh materi kuliah di bawah ini (bisa berasal dari file PPTX, PDF, Word DOCX, foto slide kamera, atau catatan kuliah).

${preferredCourseName != null && preferredCourseName.isNotEmpty ? 'Mata Kuliah Referensi: "$preferredCourseName"' : ''}
${slideTitleHint != null && slideTitleHint.isNotEmpty ? 'Judul Dokumen/Slide: "$slideTitleHint"' : ''}
${allImagePaths.length > 1 ? 'Terlampir ${allImagePaths.length} foto slide berurutan (Foto 1 sampai Foto ${allImagePaths.length}). Perlakukan setiap foto sebagai satu slide dan gabungkan menjadi satu paket belajar.' : ''}

ISI MATERI LENGKAP:
${clippedContent.isNotEmpty ? clippedContent : '(Lihat langsung pada gambar/dokumen PDF yang dilampirkan.)'}

ATURAN KETAT PEMBUATAN SOAL & FLASHCARD:
1. STRICT GROUNDING: Setiap pertanyaan, jawaban benar, dan penjelasan WAJIB 100% bersumber dari fakta/konsep di dalam materi yang diberikan. Dilarang keras mengarang fakta di luar dokumen.
2. CAKUPAN MERATA LINTAS BAGIAN: Jika materi memiliki banyak slide atau sub-bab, sebar 5 soal agar mewakili awal, tengah, dan akhir dokumen (jangan menumpuk di Slide 1 saja).
3. VARIASI LEVEL KOGNITIF:
   - Soal 1 & 2: Konsep inti / definisi / fungsi komponen penting di materi.
   - Soal 3 & 4: Analisis sebab-akibat, perbandingan konsep, atau penerapan kasus nyata sesuai teori di materi.
   - Soal 5: Evaluasi prinsip kerja / pengecualian / kesimpulan penting.
4. KUALITAS PENGECOH (DISTRACTORS): Ketiga opsi yang salah harus logis, akademis, dan relevan dengan topik (bukan jawaban ngawur yang mudah ditebak). Acak posisi `correctIndex` (antara 0, 1, 2, atau 3) secara bervariasi!
5. SITASI JELAS: Di field `explanation`, sebutkan rujukan slide/bagian sumbernya (misalnya: "Sesuai Slide 3 (Normalisasi 2NF), ...").
6. FLASHCARDS: Buat 5 kartu hafalan (istilah/rumus/konsep kunci di sisi depan, penjelasan tepat + analogi di sisi belakang).

Keluarkan HANYA objek JSON valid dengan struktur persis ini:
{
  "courseName": "Nama Mata Kuliah Singkat (2-3 kata)",
  "slideTitle": "Judul Topik Utama (3-6 kata)",
  "keyPoints": ["Poin kunci 1", "Poin kunci 2", "Poin kunci 3", "Poin kunci 4"],
  "summaryCheatSheet": "Ringkasan padat terstruktur dengan bullet poin definisi, rumus, atau alur penting dari materi.",
  "quizzes": [
    {
      "topicTag": "Subtopik (2-3 kata)",
      "question": "Pertanyaan kuis yang jelas dan spesifik mengacu isi materi?",
      "options": ["Opsi A", "Opsi B", "Opsi C", "Opsi D"],
      "correctIndex": 1,
      "explanation": "Sesuai [Slide/Bagian X], penjelasan lengkap mengapa opsi tersebut benar."
    }
  ],
  "flashcards": [
    {
      "front": "Pertanyaan singkat atau istilah penting",
      "back": "Jawaban padat dan akurat sesuai dokumen",
      "analogy": "Analogi mudah dipahami"
    }
  ]
}
''';

      final parts = <Part>[TextPart(promptText)];

      for (final path in allImagePaths) {
        final file = File(path);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          final mime =
              path.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
          parts.add(DataPart(mime, bytes));
        }
      }

      if (pdfBytes != null && pdfBytes.isNotEmpty) {
        parts.add(DataPart('application/pdf', pdfBytes));
      }

      final models = await _getOrderedModels();
      for (final modelName in models) {
        try {
          final model = GenerativeModel(
            model: modelName,
            apiKey: apiKey,
            generationConfig: GenerationConfig(
              temperature: 0.25,
              responseMimeType: 'application/json',
            ),
          );
          final response = await model.generateContent([Content.multi(parts)]);
          final rawText = response.text;

          if (rawText != null && rawText.trim().isNotEmpty) {
            final parsed = _parseStudyPackageJson(
              rawResponse: rawText,
              imagePath: coverImagePath,
              preferredCourseName: preferredCourseName,
              slideTitleHint: slideTitleHint,
              slideCountOverride: slideCountOverride,
            );
            if (parsed != null) {
              return GeneratedStudyResult(
                studySet: parsed,
                usedCloudGemini: true,
                modelUsedLabel: modelName,
              );
            }
          }
        } catch (e) {
          lastError = e.toString();
          debugPrint('Model $modelName gagal: $e');
        }
      }
    }

    // Smart Document Synthesizer Lokal: menyusun soal & pengecoh dari isi dokumen asli!
    await Future.delayed(const Duration(milliseconds: 500));
    final fallbackSet = _buildDocumentAccurateFallbackStudySet(
      imagePath: coverImagePath,
      slideText: structuredContent,
      documentSections: documentSections,
      preferredCourseName: preferredCourseName,
      slideTitleHint: slideTitleHint,
      slideCountOverride: slideCountOverride,
    );
    return GeneratedStudyResult(
      studySet: fallbackSet,
      usedCloudGemini: false,
      modelUsedLabel: 'Smart Local Engine',
      fallbackReason: lastError,
    );
  }

  /// Fitur "Ask My Slide": Menjawab pertanyaan mahasiswa terikat konteks slide/dokumen aktif
  static Future<String> askMySlide({
    required String question,
    required CourseStudySet courseSet,
  }) async {
    final apiKey = await StudySnapStorage.getGeminiApiKey();

    if (apiKey != null && apiKey.isNotEmpty) {
      final prompt = '''
Kamu adalah "Ask My Slide", tutor AI pribadi yang ramah dan akademis di aplikasi StudySnap.
Jawab pertanyaan mahasiswa HANYA berdasarkan konteks materi berikut (jangan keluar topik atau berhalusinasi).
Gunakan bahasa Indonesia yang jelas, santai, terstruktur, dan mudah dipahami (maksimal 4 kalimat atau poin ringkas).

MATA KULIAH: ${courseSet.courseName}
JUDUL MATERI: ${courseSet.slideTitle}
POIN KUNCI:
${courseSet.keyPoints.map((p) => '- $p').join('\n')}
RINGKASAN MATERI:
${courseSet.summaryCheatSheet}

PERTANYAAN MAHASISWA:
"$question"
''';

      final parts = <Part>[TextPart(prompt)];
      if (courseSet.imagePath != null && courseSet.imagePath!.isNotEmpty) {
        final imgFile = File(courseSet.imagePath!);
        if (await imgFile.exists()) {
          final bytes = await imgFile.readAsBytes();
          final mime = courseSet.imagePath!.toLowerCase().endsWith('.png')
              ? 'image/png'
              : 'image/jpeg';
          parts.add(DataPart(mime, bytes));
        }
      }

      final models = await _getOrderedModels();
      for (final modelName in models) {
        try {
          final model = GenerativeModel(
            model: modelName,
            apiKey: apiKey,
            generationConfig: GenerationConfig(temperature: 0.3),
          );
          final response = await model.generateContent([Content.multi(parts)]);
          if (response.text != null && response.text!.trim().isNotEmpty) {
            return response.text!.trim();
          }
        } catch (e) {
          debugPrint('Ask My Slide ($modelName) error: $e');
        }
      }
    }

    await Future.delayed(const Duration(milliseconds: 400));
    return _buildLocalTutorAnswer(question: question, courseSet: courseSet);
  }

  static String _composeStructuredContext({
    String? slideText,
    List<DocumentSection>? sections,
  }) {
    if (sections != null && sections.isNotEmpty) {
      final buf = StringBuffer();
      for (int i = 0; i < sections.length; i++) {
        buf.writeln('=== Slide/Bagian ${i + 1}: ${sections[i].title} ===');
        for (final pt in sections[i].points) {
          buf.writeln('• $pt');
        }
        buf.writeln();
      }
      if (slideText != null && slideText.length > buf.length + 120) {
        buf.writeln('=== Teks Tambahan ===');
        buf.writeln(slideText);
      }
      return buf.toString().trim();
    }
    return (slideText ?? '').trim();
  }

  static CourseStudySet? _parseStudyPackageJson({
    required String rawResponse,
    String? imagePath,
    String? preferredCourseName,
    String? slideTitleHint,
    int? slideCountOverride,
  }) {
    try {
      var cleaned = rawResponse.trim();
      cleaned = cleaned.replaceAll('```json', '').replaceAll('```', '').trim();
      final startIdx = cleaned.indexOf('{');
      final endIdx = cleaned.lastIndexOf('}');
      if (startIdx >= 0 && endIdx > startIdx) {
        cleaned = cleaned.substring(startIdx, endIdx + 1);
      }

      final map = jsonDecode(cleaned) as Map<String, dynamic>;
      final now = DateTime.now();
      final id = 'study_${now.millisecondsSinceEpoch}';

      final courseName =
          (map['courseName']?.toString().trim().isNotEmpty ?? false)
              ? map['courseName'].toString().trim()
              : (preferredCourseName ?? 'Materi Kuliah');
      final slideTitle =
          (map['slideTitle']?.toString().trim().isNotEmpty ?? false)
              ? map['slideTitle'].toString().trim()
              : (slideTitleHint ?? 'Ringkasan Slide');

      final keyPoints = (map['keyPoints'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .where((e) => e.trim().isNotEmpty)
              .toList() ??
          ['Konsep utama diekstrak dari dokumen kuliah.'];

      final quizzesRaw = (map['quizzes'] as List<dynamic>?) ?? [];
      final quizzes = quizzesRaw
          .asMap()
          .entries
          .map((entry) => QuizQuestion.fromJson({
                ...Map<String, dynamic>.from(entry.value as Map),
                'id': '${id}_q${entry.key + 1}',
              }))
          .toList();

      if (quizzes.isEmpty) return null;

      final deckPrefix = courseName.split(' ').first.toUpperCase();
      final flashcardsRaw = (map['flashcards'] as List<dynamic>?) ?? [];
      final flashcards = flashcardsRaw
          .asMap()
          .entries
          .map((entry) => FlashcardItem.fromJson({
                ...Map<String, dynamic>.from(entry.value as Map),
                'id': '${id}_fc${entry.key + 1}',
                'deckLabel':
                    '$deckPrefix / KARTU ${(entry.key + 1).toString().padLeft(2, '0')}',
                'leitnerBox': entry.key == 0 ? 1 : (entry.key == 1 ? 2 : 3),
              }))
          .toList();

      return CourseStudySet(
        id: id,
        courseName: courseName,
        slideTitle: slideTitle,
        slideCount: slideCountOverride ?? 1,
        score: 0,
        iconKey: _guessIconKey(courseName),
        accentColorValue: _guessColorValue(courseName),
        imagePath: imagePath,
        keyPoints: keyPoints,
        summaryCheatSheet: map['summaryCheatSheet']?.toString() ??
            keyPoints.map((e) => '• $e').join('\n'),
        quizzes: quizzes,
        flashcards: flashcards,
        tutorMessages: [
          TutorMessage(
            id: '${id}_welcome',
            isUser: false,
            text:
                'Materi "$slideTitle" berhasil dianalisis! Tanyakan bagian mana pun yang ingin kamu pahami lebih dalam.',
            timestamp: now,
          ),
        ],
        lastStudiedAt: now,
      );
    } catch (e) {
      debugPrint('Gagal mem-parsing JSON Gemini: $e');
      return null;
    }
  }

  /// Penyusun Soal & Flashcard Offline Berbasis Isi Dokumen Asli (Zero Hallucination)
  static CourseStudySet _buildDocumentAccurateFallbackStudySet({
    String? imagePath,
    String? slideText,
    List<DocumentSection>? documentSections,
    String? preferredCourseName,
    String? slideTitleHint,
    int? slideCountOverride,
  }) {
    final now = DateTime.now();
    final id = 'study_${now.millisecondsSinceEpoch}';
    final text = (slideText ?? '').trim();
    final courseName =
        (preferredCourseName != null && preferredCourseName.trim().isNotEmpty)
            ? preferredCourseName.trim()
            : _inferCourseName(text, slideTitleHint);
    final slideTitle =
        (slideTitleHint != null && slideTitleHint.trim().isNotEmpty)
            ? slideTitleHint.trim()
            : _inferTitle(text);

    // Kumpulkan section terstruktur & pool fakta nyata dari isi dokumen
    final sections = _normalizeSections(
      documentSections: documentSections,
      rawText: text,
      defaultTitle: slideTitle,
    );
    final facts = _extractConceptFacts(sections, text, slideTitle);

    if (facts.length >= 2) {
      return _buildRichDocumentStudySet(
        id: id,
        now: now,
        courseName: courseName,
        slideTitle: slideTitle,
        slideCount: slideCountOverride ?? sections.length.clamp(1, 50),
        imagePath: imagePath,
        sections: sections,
        facts: facts,
      );
    }

    // Khusus contoh Paxos bawaan jika teks adalah preset Paxos
    final lower = '$courseName $slideTitle $text'.toLowerCase();
    if (lower.contains('paxos') || lower.contains('konsensus')) {
      return _buildPaxosPresetSet(
        id: id,
        now: now,
        imagePath: imagePath,
        slideCount: slideCountOverride ?? 4,
      );
    }

    // Fallback minimal untuk foto tanpa teks terbaca (misal gambar non-teks tanpa API key)
    final points = [
      'Materi visual "$slideTitle" berhasil ditangkap.',
      'Aktifkan Gemini AI Key di tab Profile untuk membaca diagram & rumus dari foto.',
      'Anda juga dapat menempel teks atau mengunggah file PPTX / PDF / Word DOCX.',
    ];
    return CourseStudySet(
      id: id,
      courseName: courseName,
      slideTitle: slideTitle,
      slideCount: slideCountOverride ?? 1,
      score: 70,
      iconKey: _guessIconKey(courseName),
      accentColorValue: _guessColorValue(courseName),
      imagePath: imagePath,
      keyPoints: points,
      summaryCheatSheet: points.map((p) => '• $p').join('\n'),
      quizzes: [
        QuizQuestion(
          id: '${id}_q1',
          topicTag: 'Konsep Materi',
          question:
              'Mengapa pendekatan Zero-OCR Direct Vision dipilih untuk membaca slide gambar seperti "$slideTitle"?',
          options: const [
            'Agar diagram, skema alur, dan teks slide dipahami langsung dalam satu kesatuan konteks.',
            'Karena gambar tidak bisa disimpan ke memori HP.',
            'Agar aplikasi mewajibkan koneksi kabel LAN.',
            'Supaya seluruh foto diubah menjadi suara musik.',
          ],
          correctIndex: 0,
          explanation:
              'Gemini Vision langsung mengekstrak teks, bagan, dan hubungan antarkonsep dari foto slide secara utuh.',
        ),
        QuizQuestion(
          id: '${id}_q2',
          topicTag: 'Active Recall',
          question:
              'Metode belajar apakah yang paling efektif setelah memahami slide "$slideTitle" dibanding sekadar membaca ulang?',
          options: const [
            'Membaca cepat judul slide tanpa evaluasi.',
            'Menguji diri dengan latihan soal kuis dan Spaced Repetition.',
            'Menghafal warna latar belakang presentasi.',
            'Menutup catatan hingga malam sebelum ujian.',
          ],
          correctIndex: 1,
          explanation:
              'Active Recall (kuis) dan Spaced Repetition (flashcards) terbukti memperkuat daya ingat jangka panjang.',
        ),
        QuizQuestion(
          id: '${id}_q3',
          topicTag: 'Analisis Slide',
          question:
              'Untuk mendapatkan kuis yang paling spesifik dari foto gambar atau diagram tanpa teks jelas, langkah apa yang disarankan di StudySnap?',
          options: const [
            'Menambahkan Google Gemini API Key di tab Profile atau mengunggah file PPTX/PDF/DOCX.',
            'Mengubah kecerahan layar menjadi 0%.',
            'Menghapus seluruh mata kuliah lain.',
            'Mematikan fitur penyimpanan lokal.',
          ],
          correctIndex: 0,
          explanation:
              'Dengan Gemini Vision API aktif (atau file PPTX/PDF/DOCX teks), sistem membaca isi materi hingga ke detail diagram dan rumus.',
        ),
      ],
      flashcards: [
        FlashcardItem(
          id: '${id}_fc1',
          deckLabel: 'STUDYSNAP / KARTU 01',
          front: 'Tip Akurasi Maksimal untuk "$slideTitle"',
          back: 'Unggah file PPTX/DOCX/PDF atau masukkan Gemini API Key di Profile agar foto diagram/rumus terbaca otomatis.',
          analogy: 'Semakin jelas teks sumber, semakin tajam soal kuis yang dirangkai.',
          leitnerBox: 2,
        ),
      ],
      tutorMessages: [
        TutorMessage(
          id: '${id}_msg0',
          isUser: false,
          text:
              'Foto "$slideTitle" tersimpan! Jika foto berisi diagram atau teks buram tanpa API Key, silakan tambah catatan ringkas atau pasang Gemini API Key di Profile.',
          timestamp: now,
        ),
      ],
      lastStudiedAt: now,
    );
  }

  static CourseStudySet _buildRichDocumentStudySet({
    required String id,
    required DateTime now,
    required String courseName,
    required String slideTitle,
    required int slideCount,
    required String? imagePath,
    required List<DocumentSection> sections,
    required List<_ConceptFact> facts,
  }) {
    // Pilih tepat 5 indeks fakta yang tersebar merata dari awal, tengah, hingga akhir dokumen
    final pickedIndices = <int>[];
    if (facts.length <= 5) {
      pickedIndices.addAll(List.generate(facts.length, (i) => i));
      while (pickedIndices.length < 5) {
        pickedIndices.add(pickedIndices.length % facts.length);
      }
    } else {
      for (int k = 0; k < 5; k++) {
        final idx = ((k * (facts.length - 1)) / 4).round();
        if (!pickedIndices.contains(idx)) {
          pickedIndices.add(idx);
        }
      }
      for (int idx = 0; idx < facts.length && pickedIndices.length < 5; idx++) {
        if (!pickedIndices.contains(idx)) pickedIndices.add(idx);
      }
    }

    final quizzes = <QuizQuestion>[];
    for (int qIdx = 0; qIdx < pickedIndices.length; qIdx++) {
      final target = facts[pickedIndices[qIdx]];
      final isDefinition = target.term != null && target.explanation != null;
      final isReuseRound = qIdx >= facts.length;

      // Kumpulkan pengecoh nyata dari fakta/istilah LAIN dalam dokumen yang sama!
      final otherFacts = facts
          .where((f) => f.statement != target.statement)
          .toList();

      late final String questionText;
      late final String correctOption;
      final distractors = <String>[];
      late final String explanationText;

      if (isReuseRound && qIdx == 3) {
        // Mode 4: Analisis Pengecualian (Bukan / Tidak Sesuai dengan Materi)
        questionText =
            'Dari pernyataan berikut mengenai "$slideTitle", manakah yang BUKAN atau bertentangan dengan isi materi?';
        correctOption = _clipOption(
            'Konsep ini mengabaikan prinsip ${_lowerFirst(target.statement)}');
        for (final f in facts) {
          final cand = _clipOption(f.statement);
          if (cand != correctOption && !distractors.contains(cand)) {
            distractors.add(cand);
          }
          if (distractors.length == 3) break;
        }
        explanationText =
            'Justru sebaliknya, pada bagian "${target.sectionTitle}" ditegaskan bahwa ${target.statement}';
      } else if (isReuseRound && qIdx == 4) {
        // Mode 5: Evaluasi Sintesis Konsep
        questionText =
            'Apa implikasi atau fokus penerapan terpenting dari materi "$slideTitle"?';
        correctOption = _clipOption(
            'Memastikan pemahaman menyeluruh terhadap ${_lowerFirst(target.statement)}');
        for (final other in otherFacts) {
          final cand = _clipOption(
              'Mengganti seluruh mekanisme dengan proses manual tanpa ${_lowerFirst(other.term ?? other.sectionTitle)}');
          if (cand != correctOption && !distractors.contains(cand)) {
            distractors.add(cand);
          }
          if (distractors.length == 3) break;
        }
        explanationText =
            'Kesimpulan dari "${target.sectionTitle}" menekankan pentingnya ${target.statement}';
      } else if (isDefinition && qIdx.isEven) {
        // Mode 1: Tanya Definisi / Fungsi Konsep
        questionText =
            'Berdasarkan materi "${target.sectionTitle}", apa pengertian atau peran tepat dari "${target.term}"?';
        correctOption = _clipOption(target.explanation!);
        for (final other in otherFacts) {
          final cand = _clipOption(other.explanation ?? other.statement);
          if (cand != correctOption && !distractors.contains(cand)) {
            distractors.add(cand);
          }
          if (distractors.length == 3) break;
        }
        explanationText =
            'Sesuai bagian "${target.sectionTitle}", ${target.term} adalah ${target.explanation}.';
      } else if (isDefinition && qIdx % 3 == 1) {
        // Mode 2: Reverse Recall (Dari penjelasan -> tebak istilah/judul konsep)
        questionText =
            'Manakah konsep atau istilah yang dijelaskan dengan ciri: "${_clipQuestionBody(target.explanation!)}"?';
        correctOption = _clipOption(target.term!);
        for (final other in otherFacts) {
          final cand = _clipOption(other.term ?? other.sectionTitle);
          if (cand != correctOption && !distractors.contains(cand)) {
            distractors.add(cand);
          }
          if (distractors.length == 3) break;
        }
        explanationText =
            'Merujuk pada "${target.sectionTitle}", penjelasan tersebut mendefinisikan konsep ${target.term}.';
      } else {
        // Mode 3: Fakta / Prinsip Lintas Slide
        questionText =
            'Pada pembahasan "${target.sectionTitle}", manakah pernyataan yang sesuai dan tercantum dalam materi?';
        correctOption = _clipOption(target.statement);
        for (final other in otherFacts) {
          final base = other.sectionTitle != target.sectionTitle
              ? 'Pada bagian ini ditegaskan bahwa ${_lowerFirst(other.statement)}'
              : 'Sistem menghindari pendekatan ${_lowerFirst(other.statement)}';
          final cand = _clipOption(base);
          if (cand != correctOption && !distractors.contains(cand)) {
            distractors.add(cand);
          }
          if (distractors.length == 3) break;
        }
        explanationText =
            'Tercantum langsung pada "${target.sectionTitle}": ${target.statement}';
      }

      // Lengkapi pengecoh bila dokumen sangat singkat (<= 2 kalimat)
      final fallbackPool = [
        'Proses hanya dijalankan secara manual tanpa aturan atau struktur konsep.',
        'Materi tersebut meniadakan validasi maupun integrasi antarkomponen.',
        'Konsep hanya berlaku untuk penyimpanan cetak fisik konvensional.',
      ];
      for (final f in fallbackPool) {
        if (distractors.length >= 3) break;
        if (!distractors.contains(f) && f != correctOption) {
          distractors.add(f);
        }
      }

      // Variasikan posisi jawaban benar (B, D, A, C, B) agar tidak selalu di A
      final correctSlot = (qIdx * 2 + 1) % 4;
      final options = List<String>.filled(4, '');
      int dIdx = 0;
      for (int slot = 0; slot < 4; slot++) {
        if (slot == correctSlot) {
          options[slot] = correctOption;
        } else {
          options[slot] = distractors[dIdx++];
        }
      }

      quizzes.add(QuizQuestion(
        id: '${id}_q${qIdx + 1}',
        topicTag: _shortenTag(target.sectionTitle),
        question: questionText,
        options: options,
        correctIndex: correctSlot,
        explanation: explanationText,
      ));
    }

    final keyPoints = facts
        .take(5)
        .map((f) => _clipOption(f.statement, maxLen: 120))
        .toList();

    final summaryLines = sections
        .take(6)
        .map((s) =>
            '• ${s.title}: ${s.points.isNotEmpty ? s.points.first : ""}')
        .join('\n');

    final deckPrefix = courseName.split(' ').first.toUpperCase();
    final flashcards = facts.take(5).toList().asMap().entries.map((entry) {
      final f = entry.value;
      final frontText = (f.term != null && f.term!.isNotEmpty)
          ? 'Apa yang dimaksud dengan ${f.term}?'
          : 'Jelaskan konsep kunci pada bagian "${f.sectionTitle}"?';
      final backText = f.explanation ?? f.statement;
      return FlashcardItem(
        id: '${id}_fc${entry.key + 1}',
        deckLabel:
            '$deckPrefix / KARTU ${(entry.key + 1).toString().padLeft(2, '0')}',
        front: frontText,
        back: backText,
        analogy: 'Sumber materi: ${f.sectionTitle}.',
        leitnerBox: entry.key == 0 ? 3 : (entry.key <= 2 ? 2 : 1),
      );
    }).toList();

    return CourseStudySet(
      id: id,
      courseName: courseName,
      slideTitle: slideTitle,
      slideCount: slideCount,
      score: 75,
      iconKey: _guessIconKey(courseName),
      accentColorValue: _guessColorValue(courseName),
      imagePath: imagePath,
      keyPoints: keyPoints,
      summaryCheatSheet:
          summaryLines.isNotEmpty ? summaryLines : keyPoints.map((e) => '• $e').join('\n'),
      quizzes: quizzes,
      flashcards: flashcards,
      tutorMessages: [
        TutorMessage(
          id: '${id}_msg0',
          isUser: false,
          text:
              'Dokumen "$slideTitle" ($slideCount bagian/slide) sudah dipetakan! Saya siap menjawab pertanyaan spesifik seputar isi materi ini.',
          timestamp: now,
        ),
      ],
      lastStudiedAt: now,
    );
  }

  static List<DocumentSection> _normalizeSections({
    List<DocumentSection>? documentSections,
    required String rawText,
    required String defaultTitle,
  }) {
    if (documentSections != null && documentSections.isNotEmpty) {
      return documentSections
          .where((s) => s.points.isNotEmpty)
          .toList();
    }

    final parsed = <DocumentSection>[];
    String currentHeading = defaultTitle;
    var currentPoints = <String>[];

    for (final line in rawText.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      final headerMatch = RegExp(r'^===\s*(.+?)\s*===$').firstMatch(trimmed);
      if (headerMatch != null) {
        if (currentPoints.isNotEmpty) {
          parsed.add(DocumentSection(
            title: currentHeading,
            points: List.of(currentPoints),
          ));
          currentPoints = [];
        }
        currentHeading =
            headerMatch.group(1)!.replaceFirst(RegExp(r'^(Slide|Bagian)\s+\d+:\s*'), '');
      } else {
        final cleaned =
            trimmed.replaceAll(RegExp(r'^[•\-\*\d\.]+\s*'), '').trim();
        if (cleaned.length > 10) {
          currentPoints.add(cleaned);
        }
      }
    }

    if (currentPoints.isNotEmpty) {
      parsed.add(DocumentSection(title: currentHeading, points: currentPoints));
    }
    return parsed;
  }

  static List<_ConceptFact> _extractConceptFacts(
    List<DocumentSection> sections,
    String rawText,
    String fallbackTitle,
  ) {
    final facts = <_ConceptFact>[];
    final seen = <String>{};

    final defPattern = RegExp(
      r'^([A-Za-z0-9\s\-\(\)\/]{3,42}?)\s+(?:adalah|merupakan|yaitu|berfungsi untuk|digunakan untuk|bertujuan untuk|berarti|means|is defined as|refers to)\s+(.{14,})$',
      caseSensitive: false,
    );
    final colonPattern = RegExp(r'^([^:]{3,38}):\s+(.{14,})$');

    void addLine(String sectionTitle, String rawLine) {
      final clean = rawLine.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (clean.length < 18 || seen.contains(clean.toLowerCase())) return;
      seen.add(clean.toLowerCase());

      final mDef = defPattern.firstMatch(clean);
      if (mDef != null) {
        facts.add(_ConceptFact(
          sectionTitle: sectionTitle,
          statement: clean,
          term: mDef.group(1)!.trim(),
          explanation: mDef.group(2)!.trim(),
        ));
        return;
      }

      final mColon = colonPattern.firstMatch(clean);
      if (mColon != null) {
        facts.add(_ConceptFact(
          sectionTitle: sectionTitle,
          statement: clean,
          term: mColon.group(1)!.trim(),
          explanation: mColon.group(2)!.trim(),
        ));
        return;
      }

      facts.add(_ConceptFact(
        sectionTitle: sectionTitle,
        statement: clean,
      ));
    }

    for (final sec in sections) {
      for (final pt in sec.points) {
        // Pecah jika satu paragraf panjang punya beberapa kalimat titik
        if (pt.length > 160) {
          for (final sub in pt.split(RegExp(r'\.\s+'))) {
            addLine(sec.title, sub);
          }
        } else {
          addLine(sec.title, pt);
        }
      }
    }

    if (facts.isEmpty && rawText.isNotEmpty) {
      for (final line in rawText.split(RegExp(r'[\n\.]+'))) {
        addLine(fallbackTitle, line);
      }
    }

    return facts;
  }

  static CourseStudySet _buildPaxosPresetSet({
    required String id,
    required DateTime now,
    required String? imagePath,
    required int slideCount,
  }) {
    return CourseStudySet(
      id: id,
      courseName: 'Sistem Terdistribusi',
      slideTitle: 'Paxos & Konsensus Terdistribusi',
      slideCount: slideCount,
      score: 70,
      iconKey: 'layers',
      accentColorValue: 0xFF7C3AED,
      imagePath: imagePath,
      keyPoints: const [
        'Proposer mengusulkan nilai proposal dan nomor ballot.',
        'Acceptor menyetujui proposal lewat kuorum mayoritas (N/2 + 1).',
        'Learner mencatat nilai final yang telah disepakati.',
        'Quorum mencegah dua nilai berbeda terpilih saat Split-Brain.',
      ],
      summaryCheatSheet:
          '• Entitas Paxos: Proposer, Acceptor, Learner.\n'
          '• Quorum: Mayoritas node aktif (N/2 + 1).\n'
          '• Fase 1: Prepare -> Promise; Fase 2: Accept -> Accepted.',
      lastStudiedAt: now,
      quizzes: const [
        QuizQuestion(
          id: 'gen_p1',
          topicTag: 'Konsep Paxos',
          question: 'Apa fungsi utama protokol konsensus Paxos?',
          options: [
            'Mempercepat transfer data antar-node.',
            'Mencapai kesepakatan nilai antar-node.',
            'Mengenkripsi komunikasi dalam cluster.',
            'Membagi beban kerja secara otomatis.',
          ],
          correctIndex: 1,
          explanation:
              'Sesuai slide dosen, Paxos menyepakati satu nilai lewat mayoritas (quorum), meski ada node yang gagal.',
        ),
        QuizQuestion(
          id: 'gen_p2',
          topicTag: 'Entitas Peran',
          question:
              'Komponen mana yang bertugas menginisiasi nomor proposal dalam Paxos?',
          options: ['Acceptor', 'Proposer', 'Learner', 'Broker'],
          correctIndex: 1,
          explanation:
              'Proposer mengajukan nilai dan nomor ballot ke himpunan Acceptor untuk diverifikasi.',
        ),
        QuizQuestion(
          id: 'gen_p3',
          topicTag: 'Mekanisme Quorum',
          question:
              'Kapan sebuah nilai dianggap sah disepakati dalam cluster Paxos?',
          options: [
            'Saat minimal 1 Acceptor membalas pesan.',
            'Saat mayoritas Acceptor (quorum) memberikan suara Accept.',
            'Saat seluruh jaringan dimatikan sementara.',
            'Saat waktu tunggu 5 menit tercapai.',
          ],
          correctIndex: 1,
          explanation:
              'Konsensus hanya tercapai ketika jumlah suara setuju melebihi setengah dari total Acceptor.',
        ),
        QuizQuestion(
          id: 'gen_p4',
          topicTag: 'Pencegahan Split-Brain',
          question:
              'Bagaimana arsitektur Paxos mencegah kondisi Split-Brain saat jaringan terpartisi?',
          options: [
            'Memakai quorum mayoritas yang selalu beririsan minimal 1 node.',
            'Menghapus node yang berada di sisi kiri partisi.',
            'Menggunakan kunci publik RSA untuk validasi.',
            'Menunggu administrator memilih secara manual.',
          ],
          correctIndex: 0,
          explanation:
              'Dua kelompok mayoritas tidak mungkin terbentuk secara bersamaan di partisi yang terputus.',
        ),
        QuizQuestion(
          id: 'gen_p5',
          topicTag: 'Fase Komunikasi',
          question:
              'Apa peran entitas Learner setelah fase Accept selesai dilakukan?',
          options: [
            'Membatalkan proposal yang masuk.',
            'Menerima dan mencatat keputusan konsensus final untuk klien.',
            'Menghitung biaya latensi router.',
            'Mengganti IP address Proposer.',
          ],
          correctIndex: 1,
          explanation:
              'Learner mempelajari nilai yang telah disepakati mayoritas Acceptor lalu meneruskannya ke sistem aplikasi.',
        ),
      ],
      flashcards: const [
        FlashcardItem(
          id: 'gen_fc1',
          deckLabel: 'PAXOS / KARTU 01',
          front: 'Bagaimana Paxos mencegah Split-Brain?',
          back: 'Mewajibkan quorum mayoritas (N/2 + 1) sehingga dua partisi tidak mungkin sepakat pada nilai berbeda.',
          analogy: 'Tidak mungkin ada 2 kubu pemenang dengan >50% suara di kelas yang sama.',
          leitnerBox: 3,
        ),
        FlashcardItem(
          id: 'gen_fc2',
          deckLabel: 'PAXOS / KARTU 02',
          front: 'Apa tugas Acceptor dalam algoritma Paxos?',
          back: 'Memilih dan menyetujui proposal dengan nomor ballot tertinggi serta membalas Promise.',
          leitnerBox: 2,
        ),
      ],
    );
  }

  static String _buildLocalTutorAnswer({
    required String question,
    required CourseStudySet courseSet,
  }) {
    final qLower = question.toLowerCase();

    for (final card in courseSet.flashcards) {
      final words =
          qLower.split(RegExp(r'\s+')).where((w) => w.length > 3).toList();
      final match = words.any((w) =>
          card.front.toLowerCase().contains(w) ||
          card.back.toLowerCase().contains(w));
      if (match) {
        final analogyNote = card.analogy.isNotEmpty
            ? '\n\nCatatan sumber: ${card.analogy}'
            : '';
        return 'Berdasarkan materi "${courseSet.slideTitle}":\n${card.back}$analogyNote';
      }
    }

    if (qLower.contains('analogi') || qLower.contains('contoh')) {
      final cardWithAnalogy = courseSet.flashcards.firstWhere(
        (c) => c.analogy.isNotEmpty,
        orElse: () => FlashcardItem(
          id: 'tmp',
          deckLabel: '',
          front: '',
          back: courseSet.keyPoints.isNotEmpty
              ? courseSet.keyPoints.first
              : courseSet.slideTitle,
        ),
      );
      if (cardWithAnalogy.analogy.isNotEmpty) {
        return 'Penjelasan dari materi "${courseSet.slideTitle}":\n${cardWithAnalogy.back}\n(${cardWithAnalogy.analogy})';
      }
    }

    final bulletSummary = courseSet.keyPoints.take(4).map((e) => '• $e').join('\n');
    return 'Merujuk pada materi "${courseSet.slideTitle}" (${courseSet.courseName}), berikut poin utamanya:\n$bulletSummary\n\nTip: Untuk diskusi AI mendalam lintas bab, pasang Gemini API Key di tab Profile.';
  }

  static String _clipOption(String text, {int maxLen = 115}) {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.length <= maxLen) return clean;
    return '${clean.substring(0, maxLen - 3)}...';
  }

  static String _clipQuestionBody(String text) {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.length <= 95) return clean;
    return '${clean.substring(0, 92)}...';
  }

  static String _lowerFirst(String s) {
    if (s.isEmpty) return s;
    return s[0].toLowerCase() + s.substring(1);
  }

  static String _shortenTag(String s) {
    final words = s.trim().split(RegExp(r'\s+'));
    return words.take(3).join(' ');
  }

  static String _inferCourseName(String text, String? hint) {
    final lower = '$text ${hint ?? ''}'.toLowerCase();
    if (lower.contains('paxos') ||
        lower.contains('konsensus') ||
        lower.contains('terdistribusi')) {
      return 'Sistem Terdistribusi';
    }
    if (lower.contains('flutter') ||
        lower.contains('mobile') ||
        lower.contains('android')) {
      return 'Mobile Computing';
    }
    if (lower.contains('tcp') ||
        lower.contains('osi') ||
        lower.contains('jaringan')) {
      return 'Jaringan Komputer';
    }
    if (lower.contains('database') ||
        lower.contains('normalisasi') ||
        lower.contains('sql')) {
      return 'Basis Data';
    }
    if (hint != null && hint.trim().isNotEmpty && !hint.contains('Foto')) {
      final words = hint.trim().split(RegExp(r'\s+'));
      return words.take(3).join(' ');
    }
    return 'Materi Kuliah';
  }

  static String _inferTitle(String text) {
    final lines = text
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty && !e.startsWith('==='))
        .toList();
    if (lines.isNotEmpty) {
      final first = lines.first.replaceFirst(RegExp(r'^[•\-\*]\s*'), '');
      return first.length > 44 ? '${first.substring(0, 44)}...' : first;
    }
    return 'Slide Catatan Kuliah';
  }

  static String _guessIconKey(String courseName) {
    final lower = courseName.toLowerCase();
    if (lower.contains('mobile') || lower.contains('flutter')) return 'phone';
    if (lower.contains('jaringan') || lower.contains('network')) return 'network';
    if (lower.contains('ai') ||
        lower.contains('kecerdasan') ||
        lower.contains('basis data') ||
        lower.contains('sql')) {
      return 'cpu';
    }
    return 'layers';
  }

  static int _guessColorValue(String courseName) {
    final lower = courseName.toLowerCase();
    if (lower.contains('mobile')) return 0xFF3B59F2;
    if (lower.contains('jaringan')) return 0xFF06B6D4;
    if (lower.contains('ai') || lower.contains('kecerdasan')) return 0xFF10B981;
    if (lower.contains('basis data') || lower.contains('sql')) return 0xFFF59E0B;
    return 0xFF7C3AED;
  }
}
