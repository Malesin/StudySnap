import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/studysnap_models.dart';
import 'studysnap_storage.dart';

/// Satu soal di dalam paket Tryout, lengkap dengan asal mata kuliahnya.
class TryoutQuestion {
  final QuizQuestion quiz;
  final String courseId;
  final String courseName;

  const TryoutQuestion({
    required this.quiz,
    required this.courseId,
    required this.courseName,
  });
}

/// Rekap benar/total untuk satu kelompok (mata kuliah atau topik).
class TryoutBreakdown {
  final String label;
  final int correct;
  final int total;

  const TryoutBreakdown({
    required this.label,
    required this.correct,
    required this.total,
  });

  int get percent => total == 0 ? 0 : ((correct / total) * 100).round();
  bool get isMastered => percent >= 80;
}

/// Hasil penilaian satu sesi Tryout.
class TryoutResult {
  final int correct;
  final int answered;
  final int total;
  final List<TryoutBreakdown> byCourse;
  final List<TryoutBreakdown> byTopic;

  const TryoutResult({
    required this.correct,
    required this.answered,
    required this.total,
    required this.byCourse,
    required this.byTopic,
  });

  int get scorePercent => total == 0 ? 0 : ((correct / total) * 100).round();
  int get unanswered => total - answered;
  int get wrong => answered - correct;
}

/// Riwayat percobaan Tryout yang disimpan lokal.
class TryoutAttempt {
  final String examLabel;
  final DateTime takenAt;
  final int scorePercent;
  final int correct;
  final int total;
  final int durationSeconds;
  final int usedSeconds;
  final List<String> courseNames;

  const TryoutAttempt({
    required this.examLabel,
    required this.takenAt,
    required this.scorePercent,
    required this.correct,
    required this.total,
    required this.durationSeconds,
    required this.usedSeconds,
    required this.courseNames,
  });

  Map<String, dynamic> toJson() => {
        'examLabel': examLabel,
        'takenAt': takenAt.toIso8601String(),
        'scorePercent': scorePercent,
        'correct': correct,
        'total': total,
        'durationSeconds': durationSeconds,
        'usedSeconds': usedSeconds,
        'courseNames': courseNames,
      };

  factory TryoutAttempt.fromJson(Map<String, dynamic> json) {
    return TryoutAttempt(
      examLabel: json['examLabel']?.toString() ?? 'Tryout',
      takenAt: DateTime.tryParse(json['takenAt']?.toString() ?? '') ??
          DateTime.now(),
      scorePercent: (json['scorePercent'] as num?)?.toInt() ?? 0,
      correct: (json['correct'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
      usedSeconds: (json['usedSeconds'] as num?)?.toInt() ?? 0,
      courseNames: (json['courseNames'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}

/// Logika Simulasi Ujian (Tryout): gabung soal lintas mata kuliah, acak, nilai.
class TryoutService {
  static const String _keyHistory = 'studysnap_tryout_history_v1';
  static const int maxHistory = 20;

  /// Jumlah soal yang tersedia dari paket-paket belajar terpilih.
  static int availableQuestionCount(List<CourseStudySet> sets) =>
      sets.fold<int>(0, (sum, s) => sum + s.quizzes.length);

  /// Menggabungkan soal dari beberapa paket belajar lalu mengacaknya.
  ///
  /// Soal diambil bergiliran (round-robin) dari tiap paket yang sudah diacak,
  /// sehingga saat [questionCount] lebih kecil dari total soal, setiap mata
  /// kuliah tetap terwakili secara seimbang. Hasil akhirnya diacak lagi.
  static List<TryoutQuestion> buildQuestionPool(
    List<CourseStudySet> sets, {
    required int questionCount,
    Random? random,
  }) {
    final rng = random ?? Random();
    final queues = <List<TryoutQuestion>>[];
    for (final set in sets) {
      final items = set.quizzes
          .map((q) => TryoutQuestion(
                quiz: q,
                courseId: set.id,
                courseName: set.courseName,
              ))
          .toList()
        ..shuffle(rng);
      if (items.isNotEmpty) queues.add(items);
    }

    final total = availableQuestionCount(sets);
    final target = questionCount.clamp(0, total);
    final picked = <TryoutQuestion>[];
    var round = 0;
    while (picked.length < target) {
      for (final queue in queues) {
        if (picked.length >= target) break;
        if (round < queue.length) picked.add(queue[round]);
      }
      round++;
    }
    picked.shuffle(rng);
    return picked;
  }

  /// Menilai jawaban. [answers] memetakan indeks soal ke indeks opsi terpilih;
  /// soal tanpa entri dihitung tidak dijawab (salah).
  static TryoutResult grade(
    List<TryoutQuestion> questions,
    Map<int, int> answers,
  ) {
    var correct = 0;
    var answered = 0;
    final courseStats = <String, List<bool>>{};
    final topicStats = <String, List<bool>>{};

    for (var i = 0; i < questions.length; i++) {
      final q = questions[i];
      final picked = answers[i];
      if (picked != null) answered++;
      final isRight = picked != null && picked == q.quiz.correctIndex;
      if (isRight) correct++;
      courseStats.putIfAbsent(q.courseName, () => []).add(isRight);
      topicStats.putIfAbsent(q.quiz.topicTag, () => []).add(isRight);
    }

    List<TryoutBreakdown> toBreakdown(Map<String, List<bool>> stats) => stats
        .entries
        .map((e) => TryoutBreakdown(
              label: e.key,
              correct: e.value.where((v) => v).length,
              total: e.value.length,
            ))
        .toList()
      ..sort((a, b) => a.percent.compareTo(b.percent));

    return TryoutResult(
      correct: correct,
      answered: answered,
      total: questions.length,
      byCourse: toBreakdown(courseStats),
      byTopic: toBreakdown(topicStats),
    );
  }

  /// Format sisa waktu menjadi mm:ss (atau h:mm:ss untuk ujian panjang).
  static String formatDuration(int seconds) {
    final s = seconds < 0 ? 0 : seconds;
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final sec = s % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
  }

  /// Memuat riwayat Tryout (terbaru di awal).
  static Future<List<TryoutAttempt>> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyHistory);
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((e) => TryoutAttempt.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Menyimpan satu percobaan Tryout ke riwayat lokal.
  static Future<List<TryoutAttempt>> saveAttempt(TryoutAttempt attempt) async {
    final list = await loadHistory();
    list.insert(0, attempt);
    if (list.length > maxHistory) list.removeRange(maxHistory, list.length);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyHistory,
      jsonEncode(list.map((a) => a.toJson()).toList()),
    );
    await StudySnapStorage.markStudyDataChanged();
    return list;
  }
}
