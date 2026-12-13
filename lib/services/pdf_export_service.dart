import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/studysnap_models.dart';
import '../theme/app_theme.dart';

/// Statistik per topik untuk "Peta Diagnostik Pemahaman".
class QuizTopicStat {
  final String topic;
  final int correct;
  final int total;

  const QuizTopicStat({
    required this.topic,
    required this.correct,
    required this.total,
  });

  int get percent => total == 0 ? 0 : ((correct / total) * 100).round();
  bool get isMastered => percent >= 80;
}

/// Ekspor Cheat Sheet & Hasil Kuis ke PDF rapi untuk dibagikan atau dicetak.
class PdfExportService {
  PdfExportService._();

  static const _fontRegular = 'assets/fonts/Roboto-Regular.ttf';
  static const _fontBold = 'assets/fonts/Roboto-Bold.ttf';
  static const _fontItalic = 'assets/fonts/Roboto-Italic.ttf';

  static pw.ThemeData? _theme;

  static final PdfColor _primary = _pdfColor(StudySnapColors.primary.toARGB32());
  static final PdfColor _primaryTint =
      _pdfColor(StudySnapColors.primaryTint.toARGB32());
  static final PdfColor _textDark = _pdfColor(StudySnapColors.textDark.toARGB32());
  static final PdfColor _textBody = _pdfColor(StudySnapColors.textBody.toARGB32());
  static final PdfColor _textMuted =
      _pdfColor(StudySnapColors.textMuted.toARGB32());
  static final PdfColor _border = _pdfColor(StudySnapColors.border.toARGB32());
  static final PdfColor _bgLight = _pdfColor(StudySnapColors.bgLight.toARGB32());
  static final PdfColor _success =
      _pdfColor(StudySnapColors.successDark.toARGB32());
  static final PdfColor _successBar =
      _pdfColor(StudySnapColors.success.toARGB32());
  static final PdfColor _warning = _pdfColor(StudySnapColors.warning.toARGB32());
  static final PdfColor _danger = _pdfColor(StudySnapColors.danger.toARGB32());

  static PdfColor _pdfColor(int argb) => PdfColor.fromInt(argb);

  /// Font Roboto (sama dengan tema aplikasi) mendukung huruf Latin Indonesia
  /// beserta simbol umum seperti •, →, dan –.
  static Future<pw.ThemeData> _loadTheme() async {
    final cached = _theme;
    if (cached != null) return cached;
    final regular = pw.Font.ttf(await rootBundle.load(_fontRegular));
    final bold = pw.Font.ttf(await rootBundle.load(_fontBold));
    final italic = pw.Font.ttf(await rootBundle.load(_fontItalic));
    final theme = pw.ThemeData.withFont(
      base: regular,
      bold: bold,
      italic: italic,
      boldItalic: bold,
    );
    _theme = theme;
    return theme;
  }

  /// Hapus emoji & karakter di luar cakupan font agar tidak muncul kotak kosong.
  static String _clean(String text) {
    final buffer = StringBuffer();
    final normalized = text
        .replaceAll('→', '->')
        .replaceAll('←', '<-')
        .replaceAll('↔', '<->')
        .replaceAll('⇒', '=>');
    for (final rune in normalized.runes) {
      if (rune > 0xFFFF) continue; // emoji & simbol supplementary plane
      if (rune == 0xFE0F || rune == 0x200D) continue; // variation selector / ZWJ
      if (rune >= 0x2600 && rune <= 0x27BF && rune != 0x2713) continue;
      buffer.writeCharCode(rune);
    }
    return buffer.toString().trim();
  }

  static String _formatDate(DateTime date) =>
      DateFormat('dd/MM/yyyy HH:mm').format(date);

  static String _safeFileName(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    return cleaned.isEmpty ? 'StudySnap' : cleaned;
  }

  /// Hitung peta diagnostik per topik, sama seperti layar hasil Quiz Arena.
  static List<QuizTopicStat> topicDiagnostics(
    List<QuizQuestion> quizzes,
    Map<int, int> userAnswers,
  ) {
    final Map<String, List<bool>> grouped = {};
    for (int i = 0; i < quizzes.length; i++) {
      final isRight = userAnswers[i] == quizzes[i].correctIndex;
      grouped.putIfAbsent(quizzes[i].topicTag, () => []).add(isRight);
    }
    return grouped.entries
        .map((e) => QuizTopicStat(
              topic: e.key,
              correct: e.value.where((v) => v).length,
              total: e.value.length,
            ))
        .toList();
  }

  // ---------------------------------------------------------------------------
  // Cheat Sheet
  // ---------------------------------------------------------------------------

  /// Bangun PDF One-Page Exam Cheat Sheet untuk satu atau beberapa mata kuliah.
  static Future<Uint8List> buildCheatSheetPdf(
    List<CourseStudySet> courses, {
    DateTime? generatedAt,
  }) async {
    final theme = await _loadTheme();
    final now = generatedAt ?? DateTime.now();
    final doc = pw.Document(
      title: 'StudySnap Cheat Sheet',
      author: 'StudySnap',
      creator: 'StudySnap',
    );

    final body = <pw.Widget>[];
    if (courses.isEmpty) {
      body.add(pw.Text(
        'Belum ada materi yang tersimpan. Jepret slide kuliah terlebih dahulu.',
        style: pw.TextStyle(color: _textMuted, fontSize: 11),
      ));
    }
    for (int i = 0; i < courses.length; i++) {
      if (i > 0) body.add(pw.SizedBox(height: 18));
      body.addAll(_cheatSheetSection(courses[i]));
    }

    doc.addPage(pw.MultiPage(
      theme: theme,
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 32, 36, 32),
      header: (ctx) => _header(
        'One-Page Exam Cheat Sheet',
        courses.length == 1
            ? '${_clean(courses.first.courseName)} • ${_clean(courses.first.slideTitle)}'
            : 'Ringkasan padat rumus & definisi seluruh mata kuliah',
        ctx,
      ),
      footer: (ctx) => _footer(now, ctx),
      build: (_) => body,
    ));

    return doc.save();
  }

  static List<pw.Widget> _cheatSheetSection(CourseStudySet course) {
    final accent = _pdfColor(course.accentColorValue);
    final widgets = <pw.Widget>[
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.fromLTRB(10, 6, 10, 6),
        decoration: pw.BoxDecoration(
          color: _bgLight,
          border: pw.Border(left: pw.BorderSide(color: accent, width: 4)),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              _clean(course.courseName),
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
                color: accent,
              ),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              _clean(course.slideTitle),
              style: pw.TextStyle(
                fontSize: 11.5,
                fontWeight: pw.FontWeight.bold,
                color: _textDark,
              ),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              '${course.slideCount} slide • Skor kesiapan ${course.score}% '
              '(${course.statusLabel})',
              style: pw.TextStyle(fontSize: 9, color: _textMuted),
            ),
          ],
        ),
      ),
      pw.SizedBox(height: 10),
    ];

    final keyPoints =
        course.keyPoints.map(_clean).where((p) => p.isNotEmpty).toList();
    if (keyPoints.isNotEmpty) {
      widgets.add(_sectionLabel('Poin Kunci'));
      for (final point in keyPoints) {
        widgets.add(_bullet(point));
      }
      widgets.add(pw.SizedBox(height: 8));
    }

    final summaryLines = course.summaryCheatSheet
        .split('\n')
        .map((l) => _clean(l).replaceFirst(RegExp(r'^[•\-\*]\s*'), ''))
        .where((l) => l.isNotEmpty)
        .toList();
    if (summaryLines.isNotEmpty) {
      widgets.add(_sectionLabel('Ringkasan Cheat Sheet'));
      for (final line in summaryLines) {
        widgets.add(_bullet(line));
      }
    }
    return widgets;
  }

  // ---------------------------------------------------------------------------
  // Hasil Kuis
  // ---------------------------------------------------------------------------

  /// Bangun PDF hasil kuis: skor akhir, pembahasan tiap soal, dan peta diagnostik.
  static Future<Uint8List> buildQuizResultPdf({
    required CourseStudySet course,
    required Map<int, int> userAnswers,
    DateTime? generatedAt,
  }) async {
    final theme = await _loadTheme();
    final now = generatedAt ?? DateTime.now();
    final quizzes = course.quizzes;
    final correct = List.generate(quizzes.length, (i) => i)
        .where((i) => userAnswers[i] == quizzes[i].correctIndex)
        .length;
    final scorePercent =
        quizzes.isEmpty ? 0 : ((correct / quizzes.length) * 100).round();
    final stats = topicDiagnostics(quizzes, userAnswers);

    final doc = pw.Document(
      title: 'Hasil Kuis StudySnap - ${_clean(course.courseName)}',
      author: 'StudySnap',
      creator: 'StudySnap',
    );

    doc.addPage(pw.MultiPage(
      theme: theme,
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 32, 36, 32),
      header: (ctx) => _header(
        'Hasil Kuis Active Recall',
        '${_clean(course.courseName)} • ${_clean(course.slideTitle)}',
        ctx,
      ),
      footer: (ctx) => _footer(now, ctx),
      build: (_) => [
        _scoreSummary(scorePercent, correct, quizzes.length),
        pw.SizedBox(height: 16),
        _sectionLabel('Peta Diagnostik Pemahaman'),
        if (stats.isEmpty)
          pw.Text('Belum ada soal pada paket ini.',
              style: pw.TextStyle(fontSize: 10, color: _textMuted)),
        ...stats.map(_topicRow),
        pw.SizedBox(height: 14),
        _sectionLabel('Pembahasan Soal'),
        for (int i = 0; i < quizzes.length; i++)
          ..._questionBlock(i, quizzes[i], userAnswers[i]),
      ],
    ));

    return doc.save();
  }

  static pw.Widget _scoreSummary(int scorePercent, int correct, int total) {
    final verdict = scorePercent >= 80
        ? 'Mantap! Kamu Siap Ujian!'
        : 'Latihan Selesai, Terus Tingkatkan!';
    pw.Widget stat(String value, String label) => pw.Expanded(
          child: pw.Column(
            children: [
              pw.Text(value,
                  style: pw.TextStyle(
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  )),
              pw.SizedBox(height: 2),
              pw.Text(label,
                  style: const pw.TextStyle(
                      fontSize: 9.5, color: PdfColors.white)),
            ],
          ),
        );

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 14, horizontal: 10),
          decoration: pw.BoxDecoration(
            color: _primary,
            borderRadius: pw.BorderRadius.circular(12),
          ),
          child: pw.Row(
            children: [
              stat('$scorePercent', 'Skor Akhir'),
              stat('$correct / $total', 'Jawaban Benar'),
            ],
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Text(
          verdict,
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(
            fontSize: 12,
            fontWeight: pw.FontWeight.bold,
            color: _textDark,
          ),
        ),
      ],
    );
  }

  static pw.Widget _topicRow(QuizTopicStat stat) {
    final color = stat.isMastered ? _success : _warning;
    final barColor = stat.isMastered ? _successBar : _warning;
    const barWidth = 150.0;
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 7),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Expanded(
            child: pw.Text(_clean(stat.topic),
                style: pw.TextStyle(fontSize: 10.5, color: _textDark)),
          ),
          pw.SizedBox(width: 8),
          pw.Container(
            width: barWidth,
            height: 6,
            decoration: pw.BoxDecoration(
              color: _bgLight,
              border: pw.Border.all(color: _border, width: 0.5),
              borderRadius: pw.BorderRadius.circular(3),
            ),
            alignment: pw.Alignment.centerLeft,
            child: stat.percent == 0
                ? null
                : pw.Container(
                    width: barWidth * stat.percent / 100,
                    height: 6,
                    decoration: pw.BoxDecoration(
                      color: barColor,
                      borderRadius: pw.BorderRadius.circular(3),
                    ),
                  ),
          ),
          pw.SizedBox(width: 8),
          pw.SizedBox(
            width: 105,
            child: pw.Text(
              '${stat.percent}% ${stat.isMastered ? "(Kuat)" : "(Review lagi)"}'
              ' • ${stat.correct}/${stat.total}',
              textAlign: pw.TextAlign.right,
              style: pw.TextStyle(
                fontSize: 9.5,
                fontWeight: pw.FontWeight.bold,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static List<pw.Widget> _questionBlock(
      int index, QuizQuestion q, int? chosen) {
    final isRight = chosen == q.correctIndex;
    String optionText(int idx) => idx >= 0 && idx < q.options.length
        ? '${String.fromCharCode(65 + idx)}. ${_clean(q.options[idx])}'
        : '-';

    return [
      pw.Container(
        margin: const pw.EdgeInsets.only(top: 8),
        padding: const pw.EdgeInsets.fromLTRB(8, 5, 8, 5),
        decoration: pw.BoxDecoration(
          color: _primaryTint,
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('Soal ${index + 1}',
                style: pw.TextStyle(
                  fontSize: 10.5,
                  fontWeight: pw.FontWeight.bold,
                  color: _primary,
                )),
            pw.SizedBox(width: 8),
            pw.Expanded(
              child: pw.Text(_clean(q.topicTag),
                  style: pw.TextStyle(fontSize: 9, color: _textMuted)),
            ),
            pw.Text(
              chosen == null ? 'Tidak dijawab' : (isRight ? 'Benar' : 'Salah'),
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                color: isRight ? _success : _danger,
              ),
            ),
          ],
        ),
      ),
      pw.Padding(
        padding: const pw.EdgeInsets.fromLTRB(8, 5, 8, 0),
        child: pw.Text(_clean(q.question),
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
              color: _textDark,
            )),
      ),
      _answerLine(
        'Jawaban kamu',
        chosen == null ? 'Tidak dijawab' : optionText(chosen),
        isRight ? _success : _danger,
      ),
      if (!isRight)
        _answerLine('Jawaban benar', optionText(q.correctIndex), _success),
      if (q.explanation.trim().isNotEmpty)
        pw.Padding(
          padding: const pw.EdgeInsets.fromLTRB(8, 3, 8, 0),
          child: pw.RichText(
            text: pw.TextSpan(
              children: [
                pw.TextSpan(
                  text: 'Pembahasan: ',
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    color: _textBody,
                  ),
                ),
                pw.TextSpan(text: _clean(q.explanation)),
              ],
              style: pw.TextStyle(
                fontSize: 10,
                lineSpacing: 1.5,
                color: _textBody,
              ),
            ),
          ),
        ),
    ];
  }

  static pw.Widget _answerLine(String label, String value, PdfColor color) {
    return pw.Padding(
      padding: const pw.EdgeInsets.fromLTRB(8, 3, 8, 0),
      child: pw.RichText(
        text: pw.TextSpan(
          children: [
            pw.TextSpan(
              text: '$label: ',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
            pw.TextSpan(text: value),
          ],
          style: pw.TextStyle(fontSize: 10, color: color),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Komponen bersama
  // ---------------------------------------------------------------------------

  static pw.Widget _header(String title, String subtitle, pw.Context ctx) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 14),
      padding: const pw.EdgeInsets.only(bottom: 8),
      decoration: pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: _primary, width: 1.5)),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(title,
                    style: pw.TextStyle(
                      fontSize: ctx.pageNumber == 1 ? 18 : 12,
                      fontWeight: pw.FontWeight.bold,
                      color: _textDark,
                    )),
                pw.SizedBox(height: 2),
                pw.Text(subtitle,
                    style: pw.TextStyle(fontSize: 9.5, color: _textMuted)),
              ],
            ),
          ),
          pw.Text('StudySnap',
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
                color: _primary,
              )),
        ],
      ),
    );
  }

  static pw.Widget _footer(DateTime generatedAt, pw.Context ctx) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _border, width: 0.8)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text('Dibuat dengan StudySnap • ${_formatDate(generatedAt)}',
              style: pw.TextStyle(fontSize: 8.5, color: _textMuted)),
          pw.Text('Halaman ${ctx.pageNumber} dari ${ctx.pagesCount}',
              style: pw.TextStyle(fontSize: 8.5, color: _textMuted)),
        ],
      ),
    );
  }

  static pw.Widget _sectionLabel(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 6),
      child: pw.Text(text.toUpperCase(),
          style: pw.TextStyle(
            fontSize: 9.5,
            fontWeight: pw.FontWeight.bold,
            letterSpacing: 0.8,
            color: _primary,
          )),
    );
  }

  static pw.Widget _bullet(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(left: 4, bottom: 4),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Padding(
            padding: const pw.EdgeInsets.only(right: 6),
            child: pw.Text('•',
                style: pw.TextStyle(fontSize: 10.5, color: _primary)),
          ),
          pw.Expanded(
            child: pw.Text(text,
                style: pw.TextStyle(
                  fontSize: 10.5,
                  lineSpacing: 1.6,
                  color: _textBody,
                )),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Bagikan / simpan / cetak
  // ---------------------------------------------------------------------------

  /// Buka lembar bagikan sistem (di web: unduh file) untuk Cheat Sheet.
  static Future<void> shareCheatSheet(List<CourseStudySet> courses) async {
    final bytes = await buildCheatSheetPdf(courses);
    final name = courses.length == 1
        ? 'StudySnap_CheatSheet_${_safeFileName(courses.first.courseName)}.pdf'
        : 'StudySnap_CheatSheet_Semua_Mata_Kuliah.pdf';
    await Printing.sharePdf(bytes: bytes, filename: name);
  }

  /// Buka lembar bagikan sistem (di web: unduh file) untuk hasil kuis.
  static Future<void> shareQuizResult({
    required CourseStudySet course,
    required Map<int, int> userAnswers,
  }) async {
    final bytes =
        await buildQuizResultPdf(course: course, userAnswers: userAnswers);
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'StudySnap_HasilKuis_${_safeFileName(course.courseName)}.pdf',
    );
  }
}
