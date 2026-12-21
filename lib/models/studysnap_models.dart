import 'package:flutter/material.dart';

/// Pertanyaan Kuis Pilihan Ganda (Active Recall)
class QuizQuestion {
  final String id;
  final String question;
  final List<String> options;
  final int correctIndex;
  final String explanation;
  final String topicTag;

  const QuizQuestion({
    required this.id,
    required this.question,
    required this.options,
    required this.correctIndex,
    required this.explanation,
    this.topicTag = 'Konsep Utama',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'question': question,
        'options': options,
        'correctIndex': correctIndex,
        'explanation': explanation,
        'topicTag': topicTag,
      };

  factory QuizQuestion.fromJson(Map<String, dynamic> json) {
    final rawOptions = (json['options'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        ['Opsi A', 'Opsi B', 'Opsi C', 'Opsi D'];
    final safeOptions = List<String>.from(rawOptions);
    while (safeOptions.length < 4) {
      safeOptions.add('Pilihan tambahan ${safeOptions.length + 1}');
    }
    final parsedCorrect = (json['correctIndex'] as num?)?.toInt() ?? 0;

    return QuizQuestion(
      id: json['id']?.toString() ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      question: json['question']?.toString() ?? 'Pertanyaan materi kuliah',
      options: safeOptions.take(4).toList(),
      correctIndex: parsedCorrect.clamp(0, 3),
      explanation: json['explanation']?.toString() ??
          'Pembahasan diambil langsung dari poin kunci pada slide materi.',
      topicTag: json['topicTag']?.toString() ?? 'Konsep Utama',
    );
  }
}

/// Kartu Hafalan 3D dengan Sistem Leitner Spaced Repetition (Box 1 - Box 5)
class FlashcardItem {
  final String id;
  final String deckLabel;
  final String front;
  final String back;
  final String analogy;
  final int leitnerBox;
  final bool isBookmarked;

  const FlashcardItem({
    required this.id,
    required this.deckLabel,
    required this.front,
    required this.back,
    this.analogy = '',
    this.leitnerBox = 1,
    this.isBookmarked = false,
  });

  FlashcardItem copyWith({
    String? id,
    String? deckLabel,
    String? front,
    String? back,
    String? analogy,
    int? leitnerBox,
    bool? isBookmarked,
  }) {
    return FlashcardItem(
      id: id ?? this.id,
      deckLabel: deckLabel ?? this.deckLabel,
      front: front ?? this.front,
      back: back ?? this.back,
      analogy: analogy ?? this.analogy,
      leitnerBox: (leitnerBox ?? this.leitnerBox).clamp(1, 5),
      isBookmarked: isBookmarked ?? this.isBookmarked,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'deckLabel': deckLabel,
        'front': front,
        'back': back,
        'analogy': analogy,
        'leitnerBox': leitnerBox,
        'isBookmarked': isBookmarked,
      };

  factory FlashcardItem.fromJson(Map<String, dynamic> json) {
    return FlashcardItem(
      id: json['id']?.toString() ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      deckLabel: json['deckLabel']?.toString() ?? 'KARTU',
      front: json['front']?.toString() ?? '',
      back: json['back']?.toString() ?? '',
      analogy: json['analogy']?.toString() ?? '',
      leitnerBox: ((json['leitnerBox'] as num?)?.toInt() ?? 1).clamp(1, 5),
      isBookmarked: json['isBookmarked'] as bool? ?? false,
    );
  }
}

/// Pesan Chat / Tanya Jawab dengan AI Tutor ("Ask My Slide")
class TutorMessage {
  final String id;
  final bool isUser;
  final String text;
  final DateTime timestamp;

  const TutorMessage({
    required this.id,
    required this.isUser,
    required this.text,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'isUser': isUser,
        'text': text,
        'timestamp': timestamp.toIso8601String(),
      };

  factory TutorMessage.fromJson(Map<String, dynamic> json) {
    return TutorMessage(
      id: json['id']?.toString() ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      isUser: json['isUser'] as bool? ?? false,
      text: json['text']?.toString() ?? '',
      timestamp: json['timestamp'] != null
          ? DateTime.tryParse(json['timestamp'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

/// Paket Belajar Per Mata Kuliah / Slide yang Tersimpan Secara Lokal
class CourseStudySet {
  final String id;
  final String courseName;
  final String slideTitle;
  final int slideCount;
  final int score;
  final String iconKey;
  final int accentColorValue;
  final String? imagePath;
  final List<String> keyPoints;
  final String summaryCheatSheet;
  final List<QuizQuestion> quizzes;
  final List<FlashcardItem> flashcards;
  final List<TutorMessage> tutorMessages;
  final DateTime lastStudiedAt;

  const CourseStudySet({
    required this.id,
    required this.courseName,
    required this.slideTitle,
    required this.slideCount,
    required this.score,
    this.iconKey = 'layers',
    this.accentColorValue = 0xFF3B59F2,
    this.imagePath,
    required this.keyPoints,
    required this.summaryCheatSheet,
    required this.quizzes,
    required this.flashcards,
    this.tutorMessages = const [],
    required this.lastStudiedAt,
  });

  String get statusLabel {
    if (score >= 80) return 'Siap ujian';
    if (score >= 70) return 'Perlu review';
    return 'Baru dipelajari';
  }

  Color get accentColor => Color(accentColorValue);

  IconData get iconData {
    switch (iconKey) {
      case 'phone':
        return Icons.smartphone_rounded;
      case 'network':
        return Icons.hub_outlined;
      case 'cpu':
        return Icons.memory_rounded;
      case 'book':
        return Icons.menu_book_rounded;
      case 'layers':
      default:
        return Icons.layers_outlined;
    }
  }

  CourseStudySet copyWith({
    String? id,
    String? courseName,
    String? slideTitle,
    int? slideCount,
    int? score,
    String? iconKey,
    int? accentColorValue,
    String? imagePath,
    List<String>? keyPoints,
    String? summaryCheatSheet,
    List<QuizQuestion>? quizzes,
    List<FlashcardItem>? flashcards,
    List<TutorMessage>? tutorMessages,
    DateTime? lastStudiedAt,
  }) {
    return CourseStudySet(
      id: id ?? this.id,
      courseName: courseName ?? this.courseName,
      slideTitle: slideTitle ?? this.slideTitle,
      slideCount: slideCount ?? this.slideCount,
      score: (score ?? this.score).clamp(0, 100),
      iconKey: iconKey ?? this.iconKey,
      accentColorValue: accentColorValue ?? this.accentColorValue,
      imagePath: imagePath ?? this.imagePath,
      keyPoints: keyPoints ?? this.keyPoints,
      summaryCheatSheet: summaryCheatSheet ?? this.summaryCheatSheet,
      quizzes: quizzes ?? this.quizzes,
      flashcards: flashcards ?? this.flashcards,
      tutorMessages: tutorMessages ?? this.tutorMessages,
      lastStudiedAt: lastStudiedAt ?? this.lastStudiedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'courseName': courseName,
        'slideTitle': slideTitle,
        'slideCount': slideCount,
        'score': score,
        'iconKey': iconKey,
        'accentColorValue': accentColorValue,
        'imagePath': imagePath,
        'keyPoints': keyPoints,
        'summaryCheatSheet': summaryCheatSheet,
        'quizzes': quizzes.map((q) => q.toJson()).toList(),
        'flashcards': flashcards.map((f) => f.toJson()).toList(),
        'tutorMessages': tutorMessages.map((m) => m.toJson()).toList(),
        'lastStudiedAt': lastStudiedAt.toIso8601String(),
      };

  factory CourseStudySet.fromJson(Map<String, dynamic> json) {
    return CourseStudySet(
      id: json['id']?.toString() ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      courseName: json['courseName']?.toString() ?? 'Mata Kuliah',
      slideTitle: json['slideTitle']?.toString() ?? 'Materi Kuliah',
      slideCount: (json['slideCount'] as num?)?.toInt() ?? 1,
      score: ((json['score'] as num?)?.toInt() ?? 0).clamp(0, 100),
      iconKey: json['iconKey']?.toString() ?? 'layers',
      accentColorValue:
          (json['accentColorValue'] as num?)?.toInt() ?? 0xFF3B59F2,
      imagePath: json['imagePath']?.toString(),
      keyPoints: (json['keyPoints'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      summaryCheatSheet: json['summaryCheatSheet']?.toString() ?? '',
      quizzes: (json['quizzes'] as List<dynamic>?)
              ?.map((e) => QuizQuestion.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      flashcards: (json['flashcards'] as List<dynamic>?)
              ?.map((e) => FlashcardItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      tutorMessages: (json['tutorMessages'] as List<dynamic>?)
              ?.map((e) => TutorMessage.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      lastStudiedAt: json['lastStudiedAt'] != null
          ? DateTime.tryParse(json['lastStudiedAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

/// Profil Mahasiswa dan Pengaturan Target Ujian
class UserStudyProfile {
  final String firstName;
  final String fullName;
  final String groupLabel;

  /// Tanggal ujian (hanya tanggal, tanpa jam). Null = belum diatur.
  final DateTime? examDate;

  /// Nama ujian opsional, mis. "UTS Mobile Computing".
  final String examName;
  final int weeklyDeltaPercent;
  final int streakDays;
  final bool autoTtsEnabled;

  const UserStudyProfile({
    this.firstName = 'Ryan',
    this.fullName = 'Ryan Rahardjo',
    this.groupLabel = 'Kelompok 12 • Mobile Computing',
    this.examDate,
    this.examName = '',
    this.weeklyDeltaPercent = 12,
    this.streakDays = 5,
    this.autoTtsEnabled = false,
  });

  /// Profil demo awal: ujian 3 hari dari hari ini.
  factory UserStudyProfile.demo({DateTime? now}) {
    final today = dateOnly(now ?? DateTime.now());
    return UserStudyProfile(
      examDate: DateTime(today.year, today.month, today.day + 3),
    );
  }

  /// Membuang komponen jam dari sebuah tanggal.
  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Selisih hari kalender dari [now] (default: hari ini) ke [examDate].
  /// Negatif = ujian sudah lewat, null = tanggal ujian belum diatur.
  int? daysUntilExam([DateTime? now]) {
    final exam = examDate;
    if (exam == null) return null;
    final n = now ?? DateTime.now();
    // Pakai UTC agar perpindahan DST tidak menggeser hitungan hari.
    final from = DateTime.utc(n.year, n.month, n.day);
    final to = DateTime.utc(exam.year, exam.month, exam.day);
    return to.difference(from).inDays;
  }

  /// Sebutan ujian: nama ujian bila diisi, selain itu "Ujian".
  String get examLabel => examName.trim().isEmpty ? 'Ujian' : examName.trim();

  /// Teks hitung mundur, mis. "UTS Mobile Computing dalam 3 hari".
  String examCountdownText([DateTime? now]) {
    final days = daysUntilExam(now);
    if (days == null) return 'Tanggal ujian belum diatur';
    if (days < 0) return '$examLabel sudah lewat, atur tanggal baru';
    if (days == 0) return 'Hari ini ujian!';
    if (days == 1) return '$examLabel besok!';
    return '$examLabel dalam $days hari';
  }

  /// Label singkat untuk chip profil, mis. "Ujian H-3".
  String examShortLabel([DateTime? now]) {
    final days = daysUntilExam(now);
    if (days == null) return 'Atur Tanggal Ujian';
    if (days < 0) return 'Ujian Lewat';
    if (days == 0) return 'Hari H Ujian';
    return 'Ujian H-$days';
  }

  UserStudyProfile copyWith({
    String? firstName,
    String? fullName,
    String? groupLabel,
    DateTime? examDate,
    String? examName,
    int? weeklyDeltaPercent,
    int? streakDays,
    bool? autoTtsEnabled,
  }) {
    final nextExam = examDate ?? this.examDate;
    return UserStudyProfile(
      firstName: firstName ?? this.firstName,
      fullName: fullName ?? this.fullName,
      groupLabel: groupLabel ?? this.groupLabel,
      examDate: nextExam == null ? null : dateOnly(nextExam),
      examName: examName ?? this.examName,
      weeklyDeltaPercent: weeklyDeltaPercent ?? this.weeklyDeltaPercent,
      streakDays: streakDays ?? this.streakDays,
      autoTtsEnabled: autoTtsEnabled ?? this.autoTtsEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'firstName': firstName,
        'fullName': fullName,
        'groupLabel': groupLabel,
        if (examDate != null) 'examDate': _isoDate(examDate!),
        'examName': examName,
        'weeklyDeltaPercent': weeklyDeltaPercent,
        'streakDays': streakDays,
        'autoTtsEnabled': autoTtsEnabled,
      };

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// [now] hanya untuk pengujian (migrasi `examDaysLeft` lama).
  factory UserStudyProfile.fromJson(Map<String, dynamic> json,
      {DateTime? now}) {
    DateTime? examDate;
    final rawDate = json['examDate'];
    if (rawDate != null) {
      final parsed = DateTime.tryParse(rawDate.toString());
      if (parsed != null) examDate = dateOnly(parsed);
    }
    // Migrasi profil lama yang hanya menyimpan jumlah hari (examDaysLeft):
    // jadikan tanggal = hari ini + jumlah hari tersebut.
    final legacyDays = json['examDaysLeft'];
    if (examDate == null && legacyDays is num) {
      final today = dateOnly(now ?? DateTime.now());
      examDate = DateTime(
          today.year, today.month, today.day + legacyDays.toInt().clamp(0, 365));
    }
    return UserStudyProfile(
      firstName: json['firstName']?.toString() ?? 'Ryan',
      fullName: json['fullName']?.toString() ?? 'Ryan Rahardjo',
      groupLabel:
          json['groupLabel']?.toString() ?? 'Kelompok 12 • Mobile Computing',
      examDate: examDate,
      examName: json['examName']?.toString() ?? '',
      weeklyDeltaPercent: (json['weeklyDeltaPercent'] as num?)?.toInt() ?? 12,
      streakDays: (json['streakDays'] as num?)?.toInt() ?? 5,
      autoTtsEnabled: json['autoTtsEnabled'] as bool? ?? false,
    );
  }
}
