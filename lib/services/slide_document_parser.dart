import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

/// Representasi terstruktur 1 slide (PPTX), 1 bab/heading (DOCX), atau 1 bagian (PDF/TXT)
class DocumentSection {
  final String title;
  final List<String> points;

  const DocumentSection({
    required this.title,
    required this.points,
  });
}

/// Hasil parsing materi dari file dokumen (.pptx, .pdf, .docx, .txt) atau foto kamera
class ParsedSlideDocument {
  final String fileName;
  final String extension;
  final String inferredTitle;
  final int slideCount;
  final String extractedText;
  final List<String> previewPoints;
  final List<DocumentSection> sections;
  final Uint8List? pdfBytes;

  const ParsedSlideDocument({
    required this.fileName,
    required this.extension,
    required this.inferredTitle,
    required this.slideCount,
    required this.extractedText,
    required this.previewPoints,
    this.sections = const [],
    this.pdfBytes,
  });

  bool get isPdf => extension.toLowerCase() == 'pdf';
}

/// Ekstraktor isi dokumen PPTX, DOCX (Word), PDF (termasuk FlateDecode), TXT, serta OCR foto
class SlideDocumentParser {
  SlideDocumentParser._();

  /// Membaca file yang dipilih user (.pptx, .ppt, .pdf, .docx, .doc, .txt, .md)
  static Future<ParsedSlideDocument> parsePickedFile({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final ext = p.extension(fileName).replaceFirst('.', '').toLowerCase();
    final baseName = p
        .basenameWithoutExtension(fileName)
        .replaceAll(RegExp(r'[_]+'), ' ')
        .trim();

    if (ext == 'pptx') {
      return _parsePptx(fileName: fileName, baseName: baseName, bytes: bytes);
    }

    if (ext == 'docx') {
      return _parseDocx(fileName: fileName, baseName: baseName, bytes: bytes);
    }

    if (ext == 'pdf') {
      return _parsePdf(fileName: fileName, baseName: baseName, bytes: bytes);
    }

    if (ext == 'txt' || ext == 'md' || ext == 'csv') {
      final content = utf8.decode(bytes, allowMalformed: true).trim();
      return _parsePlainText(
        fileName: fileName,
        ext: ext,
        baseName: baseName,
        content: content,
      );
    }

    // Legacy binary .ppt / .doc fallback
    final asciiText = _extractAsciiSequences(bytes);
    final lines = _cleanReadableLines(asciiText);
    final sections = _groupLinesIntoSections(lines, fallbackTitle: baseName);
    return ParsedSlideDocument(
      fileName: fileName,
      extension: ext,
      inferredTitle: lines.isNotEmpty ? _shortenTitle(lines.first) : baseName,
      slideCount: sections.isEmpty ? 1 : sections.length,
      extractedText: lines.isNotEmpty
          ? lines.join('\n')
          : 'File presentasi $fileName. Konversi ke .pptx, .docx, atau .pdf direkomendasikan untuk ekstraksi penuh.',
      previewPoints: lines.isNotEmpty
          ? lines.take(4).toList()
          : ['File $fileName dimuat (format biner lama).'],
      sections: sections,
    );
  }

  /// Mengurai isi teks + speaker notes per slide dari arsip XML file .pptx
  static ParsedSlideDocument _parsePptx({
    required String fileName,
    required String baseName,
    required Uint8List bytes,
  }) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final slideEntries = archive.files
          .where((f) =>
              f.isFile &&
              RegExp(r'^ppt/slides/slide(\d+)\.xml$').hasMatch(f.name))
          .toList();

      slideEntries.sort((a, b) {
        final numA = int.tryParse(
                RegExp(r'slide(\d+)\.xml').firstMatch(a.name)?.group(1) ?? '0') ??
            0;
        final numB = int.tryParse(
                RegExp(r'slide(\d+)\.xml').firstMatch(b.name)?.group(1) ?? '0') ??
            0;
        return numA.compareTo(numB);
      });

      final buffer = StringBuffer();
      final previewPoints = <String>[];
      final sections = <DocumentSection>[];
      String? firstTitle;

      for (int i = 0; i < slideEntries.length; i++) {
        final slideNumMatch =
            RegExp(r'slide(\d+)\.xml').firstMatch(slideEntries[i].name);
        final slideNumber = slideNumMatch?.group(1) ?? '${i + 1}';

        final contentBytes = slideEntries[i].content as List<int>;
        final xmlString = utf8.decode(contentBytes, allowMalformed: true);
        final doc = XmlDocument.parse(xmlString);

        // Kelompokkan teks per paragraf <a:p> agar kalimat tidak terpotong di tengah run
        final paragraphTexts = <String>[];
        final paragraphs = doc.descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local == 'p');

        for (final pNode in paragraphs) {
          final runs = pNode.descendants
              .whereType<XmlElement>()
              .where((e) => e.name.local == 't')
              .map((e) => e.innerText)
              .join('')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
          if (runs.isNotEmpty && !_isNoiseLine(runs)) {
            paragraphTexts.add(runs);
          }
        }

        // Cek apakah ada speaker notes (ppt/notesSlides/notesSlideN.xml)
        final noteName = 'ppt/notesSlides/notesSlide$slideNumber.xml';
        final noteMatches =
            archive.files.where((f) => f.isFile && f.name == noteName);
        if (noteMatches.isNotEmpty) {
          try {
            final noteXml = utf8.decode(
                noteMatches.first.content as List<int>,
                allowMalformed: true);
            final noteDoc = XmlDocument.parse(noteXml);
            final noteText = noteDoc.descendants
                .whereType<XmlElement>()
                .where((e) => e.name.local == 't')
                .map((e) => e.innerText)
                .join(' ')
                .replaceAll(RegExp(r'\s+'), ' ')
                .trim();
            if (noteText.length > 15 && !_isNoiseLine(noteText)) {
              paragraphTexts.add('Catatan: $noteText');
            }
          } catch (_) {}
        }

        if (paragraphTexts.isEmpty) continue;

        final slideHeading = _shortenTitle(paragraphTexts.first);
        firstTitle ??= slideHeading;

        final slidePoints = paragraphTexts.length > 1
            ? paragraphTexts.skip(1).toList()
            : [paragraphTexts.first];

        sections.add(DocumentSection(title: slideHeading, points: slidePoints));

        buffer.writeln('=== Slide ${i + 1}: $slideHeading ===');
        for (final line in slidePoints) {
          buffer.writeln('• $line');
          if (previewPoints.length < 4 && line.length > 8) {
            previewPoints.add(line);
          }
        }
        buffer.writeln();
      }

      final extracted = buffer.toString().trim();
      return ParsedSlideDocument(
        fileName: fileName,
        extension: 'pptx',
        inferredTitle: firstTitle ?? baseName,
        slideCount: slideEntries.isEmpty ? 1 : slideEntries.length,
        extractedText: extracted.isNotEmpty
            ? extracted
            : 'Dokumen PowerPoint "$baseName" (${slideEntries.length} slide).',
        previewPoints: previewPoints.isNotEmpty
            ? previewPoints
            : ['${slideEntries.length} slide PowerPoint siap dipelajari'],
        sections: sections,
      );
    } catch (e) {
      debugPrint('Gagal membaca PPTX XML: $e');
      return ParsedSlideDocument(
        fileName: fileName,
        extension: 'pptx',
        inferredTitle: baseName,
        slideCount: 1,
        extractedText: 'Dokumen slide $fileName',
        previewPoints: const ['Dokumen PPTX dipilih, siap dianalisis.'],
      );
    }
  }

  /// Mengurai paragraf dan heading dokumen Word (.docx)
  static ParsedSlideDocument _parseDocx({
    required String fileName,
    required String baseName,
    required Uint8List bytes,
  }) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final docEntry = archive.files
          .where((f) => f.isFile && f.name == 'word/document.xml')
          .toList();

      if (docEntry.isEmpty) {
        return ParsedSlideDocument(
          fileName: fileName,
          extension: 'docx',
          inferredTitle: baseName,
          slideCount: 1,
          extractedText: 'Dokumen Word $fileName',
          previewPoints: const ['File DOCX tidak memiliki word/document.xml'],
        );
      }

      final xmlString = utf8.decode(
          docEntry.first.content as List<int>,
          allowMalformed: true);
      final doc = XmlDocument.parse(xmlString);

      final sections = <DocumentSection>[];
      String currentHeading = baseName;
      var currentPoints = <String>[];
      final allLines = <String>[];
      final buffer = StringBuffer();
      String? firstTitle;

      final paragraphs = doc.descendants
          .whereType<XmlElement>()
          .where((e) => e.name.local == 'p');

      for (final pNode in paragraphs) {
        final text = pNode.descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local == 't')
            .map((e) => e.innerText)
            .join('')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();

        if (text.isEmpty || _isNoiseLine(text)) continue;

        final styleNode = pNode.descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local == 'pStyle')
            .firstOrNull;
        final styleVal = styleNode?.attributes
                .where((a) => a.name.local == 'val')
                .firstOrNull
                ?.value
                .toLowerCase() ??
            '';

        final isHeading = styleVal.contains('heading') ||
            styleVal.contains('title') ||
            styleVal.contains('judul');

        if (isHeading && text.length <= 80) {
          firstTitle ??= _shortenTitle(text);
          if (currentPoints.isNotEmpty) {
            sections.add(DocumentSection(
              title: currentHeading,
              points: List.of(currentPoints),
            ));
            currentPoints = [];
          }
          currentHeading = _shortenTitle(text);
          buffer.writeln('\n=== $currentHeading ===');
        } else {
          currentPoints.add(text);
          allLines.add(text);
          buffer.writeln('• $text');
        }
      }

      if (currentPoints.isNotEmpty) {
        sections.add(DocumentSection(
          title: currentHeading,
          points: currentPoints,
        ));
      }

      if (sections.isEmpty && allLines.isNotEmpty) {
        sections.addAll(_groupLinesIntoSections(allLines, fallbackTitle: baseName));
      }

      final extracted = buffer.toString().trim();
      return ParsedSlideDocument(
        fileName: fileName,
        extension: 'docx',
        inferredTitle: firstTitle ??
            (allLines.isNotEmpty ? _shortenTitle(allLines.first) : baseName),
        slideCount: sections.isEmpty ? 1 : sections.length,
        extractedText: extracted.isNotEmpty ? extracted : allLines.join('\n'),
        previewPoints: allLines.where((l) => l.length > 10).take(4).toList(),
        sections: sections,
      );
    } catch (e) {
      debugPrint('Gagal membaca DOCX XML: $e');
      return ParsedSlideDocument(
        fileName: fileName,
        extension: 'docx',
        inferredTitle: baseName,
        slideCount: 1,
        extractedText: 'Dokumen Word $fileName',
        previewPoints: const ['Dokumen Word siap dianalisis.'],
      );
    }
  }

  /// Mengekstrak teks dari PDF (termasuk stream FlateDecode / zlib + metadata halaman)
  static ParsedSlideDocument _parsePdf({
    required String fileName,
    required String baseName,
    required Uint8List bytes,
  }) {
    final rawLatin = latin1.decode(bytes, allowInvalid: true);
    final pageMatches =
        RegExp(r'/Type\s*/Page[^s]').allMatches(rawLatin).length;

    final extractedSegments = <String>[];
    final streamRegex = RegExp(r'stream[\r\n]+([\s\S]*?)[\r\n]*endstream');

    for (final match in streamRegex.allMatches(rawLatin)) {
      final segment = match.group(1);
      if (segment == null || segment.isEmpty) continue;

      String decodedStream;
      try {
        final rawSegmentBytes = latin1.encode(segment);
        final inflated = zlib.decode(rawSegmentBytes);
        decodedStream = utf8.decode(inflated, allowMalformed: true);
      } catch (_) {
        // Bukan zlib stream (bisa uncompressed text stream atau gambar JPEG)
        decodedStream = segment;
      }

      if (!decodedStream.contains('Tj') && !decodedStream.contains('TJ')) {
        continue;
      }

      final pageLines = _extractPdfTextOperators(decodedStream);
      if (pageLines.isNotEmpty) {
        extractedSegments.addAll(pageLines);
      }
    }

    // Jika tidak ada text operator (misal PDF hasil scan gambar), fallback ASCII
    final cleanLines = extractedSegments.isNotEmpty
        ? _cleanReadableLines(extractedSegments.join('\n'))
        : _cleanReadableLines(_extractAsciiSequences(bytes))
            .where((l) =>
                !l.contains('obj') &&
                !l.contains('endstream') &&
                !l.contains('FlateDecode'))
            .toList();

    final sections = _groupLinesIntoSections(cleanLines, fallbackTitle: baseName);
    final buffer = StringBuffer();
    for (int i = 0; i < sections.length; i++) {
      buffer.writeln('=== Bagian ${i + 1}: ${sections[i].title} ===');
      for (final pt in sections[i].points) {
        buffer.writeln('• $pt');
      }
      buffer.writeln();
    }

    final finalText = buffer.toString().trim();

    return ParsedSlideDocument(
      fileName: fileName,
      extension: 'pdf',
      inferredTitle: cleanLines.isNotEmpty
          ? _shortenTitle(cleanLines.first)
          : baseName,
      slideCount: pageMatches > 0 ? pageMatches : sections.length.clamp(1, 50),
      extractedText: finalText.isNotEmpty
          ? finalText
          : 'Dokumen PDF "$baseName" (PDF visual/scan — disarankan aktifkan Gemini AI di Profile agar gambar/diagram dibaca penuh).',
      previewPoints: cleanLines.isNotEmpty
          ? cleanLines.where((l) => l.length > 8).take(4).toList()
          : [
              'File PDF "$fileName" siap diproses Gemini Multimodal',
              'Estimasi ${pageMatches > 0 ? pageMatches : 1} halaman',
            ],
      sections: sections,
      pdfBytes: bytes,
    );
  }

  /// Mengekstrak string literal PDF dari operator `(...) Tj` dan `[...] TJ`
  static List<String> _extractPdfTextOperators(String streamText) {
    final results = <String>[];
    final currentLine = StringBuffer();

    // Tangkap blok (...) di dalam BT ... ET
    final parenRegex = RegExp(r'\(([^()\\]*(?:\\.[^()\\]*)*)\)');
    final lines = streamText.split('\n');

    for (final rawLine in lines) {
      if (!rawLine.contains('Tj') &&
          !rawLine.contains('TJ') &&
          !rawLine.contains("'")) {
        continue;
      }

      final lineBuf = StringBuffer();
      for (final m in parenRegex.allMatches(rawLine)) {
        var token = m.group(1) ?? '';
        token = token
            .replaceAll(r'\(', '(')
            .replaceAll(r'\)', ')')
            .replaceAll(r'\\', '\\')
            .replaceAll(r'\n', ' ')
            .replaceAll(r'\r', ' ')
            .replaceAll(r'\t', ' ');
        lineBuf.write(token);
      }

      final piece = lineBuf.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
      if (piece.isEmpty) continue;

      currentLine.write(piece);
      if (piece.length > 18 || piece.endsWith('.') || piece.endsWith(':')) {
        results.add(currentLine.toString().trim());
        currentLine.clear();
      } else {
        currentLine.write(' ');
      }
    }

    if (currentLine.isNotEmpty) {
      results.add(currentLine.toString().trim());
    }

    return results;
  }

  static ParsedSlideDocument _parsePlainText({
    required String fileName,
    required String ext,
    required String baseName,
    required String content,
  }) {
    final lines = _cleanReadableLines(content);
    final sections = _groupLinesIntoSections(lines, fallbackTitle: baseName);
    return ParsedSlideDocument(
      fileName: fileName,
      extension: ext,
      inferredTitle: lines.isNotEmpty ? _shortenTitle(lines.first) : baseName,
      slideCount: sections.isEmpty ? 1 : sections.length,
      extractedText: content,
      previewPoints: lines.take(4).toList(),
      sections: sections,
    );
  }

  /// Menjalankan pengenalan teks on-device (ML Kit) pada foto slide agar tetap terbaca saat offline
  static Future<String?> recognizeTextFromImage(String imagePath) async {
    if (kIsWeb || Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      return null;
    }
    TextRecognizer? recognizer;
    try {
      final inputImage = InputImage.fromFilePath(imagePath);
      recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      final recognized = await recognizer.processImage(inputImage);
      final cleaned = recognized.text.trim();
      return cleaned.isEmpty ? null : cleaned;
    } catch (e) {
      debugPrint('ML Kit OCR dilewati: $e');
      return null;
    } finally {
      try {
        await recognizer?.close();
      } catch (_) {}
    }
  }

  /// Menggabungkan teks OCR dari beberapa foto (urut sesuai pilihan) menjadi
  /// satu dokumen: setiap foto diperlakukan sebagai satu slide/bagian.
  /// Foto yang teksnya tidak terbaca tetap dihitung sebagai slide (tanpa poin).
  static ParsedSlideDocument combinePhotoTexts(List<String?> photoTexts) {
    final photoCount = photoTexts.length;
    final sections = <DocumentSection>[];
    final previewPoints = <String>[];
    final buffer = StringBuffer();
    String? firstTitle;

    for (int i = 0; i < photoCount; i++) {
      final lines = _cleanReadableLines(photoTexts[i] ?? '');
      final number = i + 1;

      if (lines.isEmpty) {
        sections.add(DocumentSection(title: 'Foto $number', points: const []));
        buffer.writeln('=== Foto $number ===');
        buffer.writeln('(Teks tidak terbaca — lihat gambar Foto $number)');
        buffer.writeln();
        continue;
      }

      final title = _shortenTitle(lines.first);
      firstTitle ??= title;
      final points = lines.length > 1 ? lines.skip(1).toList() : [lines.first];
      sections.add(DocumentSection(title: title, points: points));

      buffer.writeln('=== Foto $number: $title ===');
      for (final pt in points) {
        buffer.writeln('• $pt');
        if (previewPoints.length < 4 && pt.length > 8) {
          previewPoints.add(pt);
        }
      }
      buffer.writeln();
    }

    return ParsedSlideDocument(
      fileName: '$photoCount foto slide',
      extension: 'foto',
      inferredTitle: firstTitle ?? 'Kumpulan $photoCount Foto Slide',
      slideCount: photoCount < 1 ? 1 : photoCount,
      extractedText: buffer.toString().trim(),
      previewPoints: previewPoints.isNotEmpty
          ? previewPoints
          : ['$photoCount foto slide siap dianalisis'],
      sections: sections,
    );
  }

  static List<DocumentSection> _groupLinesIntoSections(
    List<String> lines, {
    required String fallbackTitle,
  }) {
    if (lines.isEmpty) return [];
    final sections = <DocumentSection>[];
    const chunkSize = 5;
    for (int i = 0; i < lines.length; i += chunkSize) {
      final chunk = lines.skip(i).take(chunkSize).toList();
      if (chunk.isEmpty) continue;
      final title = chunk.first.length <= 50
          ? chunk.first
          : '$fallbackTitle (${sections.length + 1})';
      final pts = chunk.length > 1 ? chunk.skip(1).toList() : chunk;
      sections.add(DocumentSection(title: _shortenTitle(title), points: pts));
    }
    return sections;
  }

  static String _extractAsciiSequences(Uint8List bytes) {
    final matches =
        RegExp(r'[A-Za-z0-9\s,\.\-\:\;\(\)\/\+\=]{6,}')
            .allMatches(latin1.decode(bytes, allowInvalid: true));
    return matches.map((m) => m.group(0) ?? '').join('\n');
  }

  static List<String> _cleanReadableLines(String raw) {
    return raw
        .split(RegExp(r'[\r\n]+'))
        .map((l) => l.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((l) => l.length >= 6 && !_isNoiseLine(l))
        .toSet()
        .toList();
  }

  static bool _isNoiseLine(String line) {
    final lower = line.toLowerCase().trim();
    if (RegExp(r'^\d{1,4}$').hasMatch(lower)) return true;
    if (lower.startsWith('http://') || lower.startsWith('https://')) return true;
    if (lower.contains('schemas.openxmlformats')) return true;
    if (lower == 'terima kasih' ||
        lower == 'thank you' ||
        lower == 'daftar isi' ||
        lower == 'outline') {
      return true;
    }
    if (!RegExp(r'[A-Za-z]{3,}').hasMatch(line)) return true;
    return false;
  }

  static String _shortenTitle(String text) {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.length <= 48) return clean;
    return '${clean.substring(0, 48)}...';
  }
}
