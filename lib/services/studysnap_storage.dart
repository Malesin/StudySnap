import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/studysnap_models.dart';

/// Layanan Penyimpanan Lokal StudySnap (Offline-First Persistence)
class StudySnapStorage {
  static const String _keyCourses = 'studysnap_courses_v1';
  static const String _keyProfile = 'studysnap_profile_v1';
  static const String _keyGeminiApiKey = 'gemini_api_key';
  static const String _keyGeminiModelMode = 'gemini_model_mode';

  /// Kunci-kunci data pembelajaran yang disinkronkan ke Supabase
  /// (lihat StudySyncService). Gemini API key sengaja TIDAK ikut.
  static const String keyCourses = _keyCourses;
  static const String keyProfile = _keyProfile;
  static const String keyTryoutHistory = 'studysnap_tryout_history_v1';
  static const String keyStudyUpdatedAt = 'studysnap_study_updated_at_v1';

  /// Dipanggil setiap data pembelajaran berubah lokal, supaya
  /// StudySyncService bisa menjadwalkan push ke Supabase.
  static void Function()? onStudyDataChanged;

  /// Tandai data pembelajaran berubah (dipakai TryoutService).
  static Future<void> markStudyDataChanged() async {
    final prefs = await SharedPreferences.getInstance();
    await _markStudyDataChanged(prefs);
  }

  static Future<void> _markStudyDataChanged(SharedPreferences prefs) async {
    await prefs.setString(
      keyStudyUpdatedAt,
      DateTime.now().toUtc().toIso8601String(),
    );
    onStudyDataChanged?.call();
  }

  /// Mengambil mode model Gemini yang dipilih ('deep_pro' atau 'fast_flash')
  static Future<String> getPreferredGeminiMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyGeminiModelMode) ?? 'deep_pro';
  }

  /// Menyimpan preferensi mode model Gemini
  static Future<void> savePreferredGeminiMode(String mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyGeminiModelMode, mode);
  }

  /// Mengambil Gemini API Key yang tersimpan lokal
  static Future<String?> getGeminiApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    final val = prefs.getString(_keyGeminiApiKey);
    if (val == null || val.trim().isEmpty) return null;
    return val.trim();
  }

  /// Menyimpan Gemini API Key secara lokal
  static Future<void> saveGeminiApiKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    if (key.trim().isEmpty) {
      await prefs.remove(_keyGeminiApiKey);
    } else {
      await prefs.setString(_keyGeminiApiKey, key.trim());
    }
  }

  /// Memuat seluruh paket belajar mata kuliah; otomatis seed data demo jika kosong
  static Future<List<CourseStudySet>> loadCourses() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyCourses);

    if (raw == null || raw.isEmpty) {
      final seeded = _createSeedCourses();
      await saveCourses(seeded);
      return seeded;
    }

    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final list = decoded
          .map((e) => CourseStudySet.fromJson(e as Map<String, dynamic>))
          .toList();
      if (list.isEmpty) {
        final seeded = _createSeedCourses();
        await saveCourses(seeded);
        return seeded;
      }
      return list;
    } catch (e) {
      debugPrint('Gagal membaca data StudySnap: $e');
      return _createSeedCourses();
    }
  }

  /// Menyimpan seluruh daftar paket belajar
  static Future<void> saveCourses(List<CourseStudySet> courses) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(courses.map((c) => c.toJson()).toList());
    await prefs.setString(_keyCourses, encoded);
    await _markStudyDataChanged(prefs);
  }

  /// Menambah atau memperbarui satu paket belajar
  static Future<List<CourseStudySet>> upsertCourse(
      CourseStudySet course) async {
    final list = await loadCourses();
    final idx = list.indexWhere((c) => c.id == course.id);
    if (idx >= 0) {
      list[idx] = course;
    } else {
      list.insert(0, course);
    }
    await saveCourses(list);
    return list;
  }

  /// Menghapus satu paket belajar berdasarkan ID
  static Future<List<CourseStudySet>> deleteCourse(String courseId) async {
    final list = await loadCourses();
    list.removeWhere((c) => c.id == courseId);
    await saveCourses(list);
    return list;
  }

  /// Memuat profil belajar mahasiswa
  static Future<UserStudyProfile> loadProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyProfile);
    if (raw == null || raw.isEmpty) {
      final def = UserStudyProfile.demo();
      await saveProfile(def);
      return def;
    }
    try {
      return UserStudyProfile.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const UserStudyProfile();
    }
  }

  /// Menyimpan profil belajar mahasiswa
  static Future<void> saveProfile(UserStudyProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyProfile, jsonEncode(profile.toJson()));
    await _markStudyDataChanged(prefs);
  }

  /// Menghitung persentase kesiapan ujian (rata-rata skor kuis + bonus penguasaan kartu Leitner)
  static int calculateReadinessPercent(List<CourseStudySet> courses) {
    if (courses.isEmpty) return 0;
    final avgScore =
        courses.map((c) => c.score).reduce((a, b) => a + b) / courses.length;

    int totalCards = 0;
    int masteredWeighted = 0;
    for (final c in courses) {
      for (final f in c.flashcards) {
        totalCards++;
        if (f.leitnerBox >= 3) {
          masteredWeighted++;
        }
      }
    }

    final masteryRatio =
        totalCards == 0 ? 0.0 : (masteredWeighted / totalCards);
    final readiness = (avgScore * 0.92) + (masteryRatio * 12.0);
    return readiness.round().clamp(0, 100);
  }

  /// Mereset data ke template awal yang sinkron dengan mockup presentasi
  static Future<void> resetToDemoData() async {
    final seeded = _createSeedCourses();
    await saveCourses(seeded);
    await saveProfile(UserStudyProfile.demo());
  }

  /// Menyalin foto kamera/galeri ke direktori dokumen permanen aplikasi
  static Future<String> copyImageToPermanentDir(String sourcePath) async {
    try {
      final sourceFile = File(sourcePath);
      if (!await sourceFile.exists()) return sourcePath;

      final appDir = await getApplicationDocumentsDirectory();
      final slidesDir = Directory(p.join(appDir.path, 'studysnap_slides'));
      if (!await slidesDir.exists()) {
        await slidesDir.create(recursive: true);
      }

      final ext = p.extension(sourcePath).isEmpty
          ? '.jpg'
          : p.extension(sourcePath);
      // Mikrodetik agar beberapa foto galeri yang disalin beruntun tidak saling menimpa
      final fileName = 'slide_${DateTime.now().microsecondsSinceEpoch}$ext';
      final destPath = p.join(slidesDir.path, fileName);

      await sourceFile.copy(destPath);
      return destPath;
    } catch (e) {
      debugPrint('Gagal menyalin gambar slide: $e');
      return sourcePath;
    }
  }

  static List<CourseStudySet> _createSeedCourses() {
    final now = DateTime.now();
    return [
      CourseStudySet(
        id: 'course_sysdist',
        courseName: 'Sistem Terdistribusi',
        slideTitle: 'Paxos & Konsensus Terdistribusi',
        slideCount: 6,
        score: 68,
        iconKey: 'layers',
        accentColorValue: 0xFF7C3AED,
        keyPoints: const [
          'Proposer mengusulkan nilai proposal dengan nomor ballot unik.',
          'Acceptor menyetujui proposal bila mendapat suara mayoritas (quorum).',
          'Learner mencatat dan menyebarkan nilai konsensus akhir.',
          'Mekanisme quorum mencegah terjadinya kondisi Split-Brain saat partisi jaringan.',
        ],
        summaryCheatSheet:
            '• Tujuan Paxos: Menyepakati tepat 1 nilai di antara node terdistribusi meski terjadi crash node.\n'
            '• 3 Peran Utama: Proposer (pengusul), Acceptor (pemberi suara quorum), Learner (pencatat hasil).\n'
            '• Anti Split-Brain: Quorum mayoritas (N/2 + 1) menjamin dua partisi berbeda tidak pernah memilih nilai berbeda secara bersamaan.\n'
            '• Fase 1 (Prepare/Promise) & Fase 2 (Accept/Accepted).',
        lastStudiedAt: now.subtract(const Duration(hours: 2)),
        quizzes: const [
          QuizQuestion(
            id: 'sd_q1',
            topicTag: 'Peran Node Paxos',
            question:
                'Dalam protokol Paxos, peran manakah yang bertugas mengusulkan nilai proposal dan nomor ballot awal?',
            options: [
              'Learner',
              'Proposer',
              'Coordinator Cache',
              'Shard Router',
            ],
            correctIndex: 1,
            explanation:
                'Sesuai diagram alur pada slide, Proposer bertindak sebagai penginisiasi yang mengirimkan nomor proposal/ballot ke Acceptor.',
          ),
          QuizQuestion(
            id: 'sd_q2',
            topicTag: 'Konsensus Quorum',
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
            id: 'sd_q3',
            topicTag: 'Toleransi Kesalahan',
            question:
                'Berapa jumlah minimum Acceptor yang harus merespons agar sebuah proposal sah diterima dalam cluster berisi 5 node?',
            options: [
              '1 node sudah cukup',
              '2 node secara berurutan',
              '3 node (mayoritas / quorum)',
              'Harus semua 5 node aktif',
            ],
            correctIndex: 2,
            explanation:
                'Syarat quorum Paxos adalah mayoritas mutlak (N/2 + 1). Untuk 5 node, mayoritasnya adalah 3 node.',
          ),
          QuizQuestion(
            id: 'sd_q4',
            topicTag: 'Partisi Jaringan',
            question:
                'Mengapa syarat mayoritas (quorum) pada Paxos mampu mencegah kondisi Split-Brain?',
            options: [
              'Karena dua sisi partisi tidak mungkin sama-sama memiliki quorum mayoritas.',
              'Karena semua pesan otomatis dienkripsi AES-256.',
              'Karena Learner menghapus seluruh log node lama.',
              'Karena Proposer memblokir jaringan lokal.',
            ],
            correctIndex: 0,
            explanation:
                'Setiap dua himpunan mayoritas pasti beririsan minimal di 1 Acceptor, sehingga keputusan yang bertentangan tidak dapat terbentuk.',
          ),
          QuizQuestion(
            id: 'sd_q5',
            topicTag: 'Fase Algoritma',
            question:
                'Tahap kedua dalam Basic Paxos setelah fase Prepare/Promise berhasil adalah?',
            options: [
              'Rollback & Retry',
              'Accept / Accepted',
              'Master Election Ping',
              'Cache Invalidation',
            ],
            correctIndex: 1,
            explanation:
                'Basic Paxos terdiri dari Fase 1 (Prepare -> Promise) dan Fase 2 (Accept -> Accepted) sebelum diteruskan ke Learner.',
          ),
        ],
        flashcards: const [
          FlashcardItem(
            id: 'fc_paxos_1',
            deckLabel: 'PAXOS / KARTU 01',
            front: 'Apa tiga entitas peran utama di dalam arsitektur Paxos?',
            back: 'Proposer (mengusulkan), Acceptor (menyetujui quorum), dan Learner (mencatat keputusan akhir).',
            analogy:
                'Seperti rapat kelas: Ketua mengusulkan ide (Proposer), mahasiswa voting (Acceptor), dan sekretaris mencatat hasil (Learner).',
            leitnerBox: 3,
          ),
          FlashcardItem(
            id: 'fc_paxos_2',
            deckLabel: 'PAXOS / KARTU 02',
            front:
                'Apa syarat minimum sebuah keputusan diterima oleh Acceptor?',
            back: 'Harus disetujui oleh Quorum Mayoritas (N/2 + 1 node aktif).',
            analogy:
                'Jika ada 5 juri, minimal 3 harus sepakat agar keputusan sah meski 2 juri sedang tidak hadir.',
            leitnerBox: 3,
          ),
          FlashcardItem(
            id: 'fc_paxos_3',
            deckLabel: 'PAXOS / KARTU 03',
            front: 'Bagaimana Paxos mencegah Split-Brain?',
            back: 'Dengan mewajibkan quorum mayoritas di mana setiap dua quorum pasti beririsan minimal di satu Acceptor bersama.',
            analogy:
                'Tidak mungkin ada dua kelompok dengan jumlah >50% suara dalam satu ruangan yang sama.',
            leitnerBox: 3,
            isBookmarked: true,
          ),
          FlashcardItem(
            id: 'fc_paxos_4',
            deckLabel: 'PAXOS / KARTU 04',
            front: 'Apa tujuan nomor Ballot / Proposal ID pada pesan Prepare?',
            back: 'Menjamin urutan prioritas global agar nilai proposal terbaru yang sah tidak tertimpa nilai lama.',
            analogy:
                'Seperti nomor antrean bernilai lebih tinggi yang membatalkan antrean usang sebelumnya.',
            leitnerBox: 2,
          ),
        ],
        tutorMessages: [
          TutorMessage(
            id: 'tm_sd_1',
            isUser: false,
            text:
                'Halo! Saya siap membantu memahami materi "Paxos & Konsensus Terdistribusi". Tanya saja konsep atau istilah di slide yang masih membingungkan ya!',
            timestamp: now.subtract(const Duration(minutes: 20)),
          ),
        ],
      ),
      CourseStudySet(
        id: 'course_mobile',
        courseName: 'Mobile Computing',
        slideTitle: 'Arsitektur Flutter & Sensor On-Device',
        slideCount: 8,
        score: 86,
        iconKey: 'phone',
        accentColorValue: 0xFF3B59F2,
        keyPoints: const [
          'Flutter merender UI 60/120 FPS langsung via engine Impeller/Skia tanpa bridge JS.',
          'Multimodal mobile menggabungkan Camera, Microphone STT, dan Audio TTS.',
          'Offline-first cache menjaga respons aplikasi tetap cepat walau sinyal lemah.',
          'JSON Schema prompting menjaga integritas parsing data AI ke model Dart.',
        ],
        summaryCheatSheet:
            '• Keunggulan Flutter: Single codebase iOS/Android, Stateful vs Stateless Widget, widget tree deklaratif.\n'
            '• Hardware Mobile: image_picker (Camera), speech_to_text (STT), flutter_tts (TTS).\n'
            '• Penyimpanan Lokal: SharedPreferences (key-value cepat) & SQLite/Hive (data terstruktur).\n'
            '• Integrasi Cloud AI: Kirim bytes gambar terkompresi via HTTPS, parse JSON output ke model lokal.',
        lastStudiedAt: now.subtract(const Duration(hours: 6)),
        quizzes: const [
          QuizQuestion(
            id: 'mc_q1',
            topicTag: 'Arsitektur Flutter',
            question:
                'Mengapa Flutter dapat menghasilkan performa animasi 60-120 FPS yang stabil di perangkat mobile?',
            options: [
              'Menggunakan WebView HTML untuk setiap tombol.',
              'Merender widget langsung ke canvas native engine (Skia/Impeller) tanpa bridge JS.',
              'Menghapus seluruh state aplikasi tiap detik.',
              'Hanya berjalan di mode server cloud.',
            ],
            correctIndex: 1,
            explanation:
                'Flutter mengompilasi kode Dart langsung ke kode mesin ARM dan menggambar piksel sendiri lewat Impeller/Skia.',
          ),
          QuizQuestion(
            id: 'mc_q2',
            topicTag: 'Zero-OCR Vision',
            question:
                'Keuntungan utama pendekatan Zero-OCR Direct Vision dibanding OCR tradisional lalu teks dikirim ke LLM adalah?',
            options: [
              'Tidak membutuhkan izin akses internet.',
              'Konteks visual seperti diagram panah dan rumus matematika ikut dipahami utuh.',
              'Ukuran gambar otomatis berubah menjadi 0 KB.',
              'Hanya bisa membaca huruf kapital.',
            ],
            correctIndex: 1,
            explanation:
                'Model Vision-Language membaca layout spasial, bagan, dan simbol secara bersamaan tanpa kehilangan struktur.',
          ),
          QuizQuestion(
            id: 'mc_q3',
            topicTag: 'Integrasi Sensor',
            question:
                'Kombinasi modul perangkat yang paling tepat untuk fitur Voice Tutor interaktif di mobile adalah?',
            options: [
              'GPS + Accelerometer',
              'Microphone (Speech-to-Text) + Speaker (Text-to-Speech)',
              'Bluetooth BLE + NFC Tag',
              'Gyroscope + Barometer',
            ],
            correctIndex: 1,
            explanation:
                'STT menangkap suara pertanyaan pengguna lewat mikrofon, sementara TTS membacakan jawaban AI.',
          ),
          QuizQuestion(
            id: 'mc_q4',
            topicTag: 'Data Persistence',
            question:
                'Apa fungsi utama mekanisme Offline-First Local Storage pada aplikasi edukasi mobile?',
            options: [
              'Menambah biaya kuota internet mahasiswa.',
              'Membuat materi kuis dan flashcards tetap bisa dipelajari tanpa koneksi internet.',
              'Menghapus foto slide setelah 5 detik.',
              'Mengubah bahasa pemrograman Dart menjadi Java.',
            ],
            correctIndex: 1,
            explanation:
                'Menyimpan hasil kuis dan flashcards secara lokal menjamin aplikasi tetap andal di kelas atau perjalanan.',
          ),
          QuizQuestion(
            id: 'mc_q5',
            topicTag: 'State Management',
            question:
                'Widget mana yang digunakan di Flutter ketika tampilan UI perlu berubah dinamis saat timer atau jawaban kuis diperbarui?',
            options: [
              'StatelessWidget',
              'StatefulWidget dengan setState / State Notifier',
              'ConstPlaceholder',
              'RawTextSpan',
            ],
            correctIndex: 1,
            explanation:
                'StatefulWidget menyimpan state yang berubah seiring interaksi pengguna atau pembaruan waktu.',
          ),
        ],
        flashcards: const [
          FlashcardItem(
            id: 'fc_mc_1',
            deckLabel: 'MOBILE / KARTU 01',
            front: 'Apa perbedaan StatelessWidget dan StatefulWidget di Flutter?',
            back: 'StatelessWidget bersifat imutabel setelah dibangun; StatefulWidget memiliki objek State yang bisa diperbarui dengan setState().',
            leitnerBox: 4,
          ),
          FlashcardItem(
            id: 'fc_mc_2',
            deckLabel: 'MOBILE / KARTU 02',
            front: 'Apa fungsi JSON Schema Prompting saat memanggil API AI?',
            back: 'Memaksa AI mengembalikan format JSON yang konsisten sehingga parser Dart aman dari error format.',
            leitnerBox: 3,
          ),
          FlashcardItem(
            id: 'fc_mc_3',
            deckLabel: 'MOBILE / KARTU 03',
            front: 'Mengapa gambar slide perlu dikompresi sebelum diunggah ke API AI?',
            back: 'Mengurangi ukuran payload jaringan agar latensi inferensi lebih cepat dan hemat kuota data pengguna.',
            leitnerBox: 1,
          ),
        ],
      ),
      CourseStudySet(
        id: 'course_jarkom',
        courseName: 'Jaringan Komputer',
        slideTitle: 'Model OSI 7 Layer & Protokol TCP/IP',
        slideCount: 12,
        score: 72,
        iconKey: 'network',
        accentColorValue: 0xFF06B6D4,
        keyPoints: const [
          'Layer Transport (Layer 4) menyediakan TCP (reliable) dan UDP (fast/connectionless).',
          'TCP menggunakan Three-Way Handshake (SYN, SYN-ACK, ACK) sebelum transmisi data.',
          'Network Layer (Layer 3) bertanggung jawab atas pengalamatan logis IP dan routing.',
          'DNS menerjemahkan nama domain ke alamat IP agar mudah diakses manusia.',
        ],
        summaryCheatSheet:
            '• OSI 7 Layer (Bawah ke Atas): Physical - Data Link - Network - Transport - Session - Presentation - Application.\n'
            '• TCP vs UDP: TCP menjamin paket urut & utuh (HTTP, SSH); UDP mengutamakan latensi rendah (Streaming, DNS, Game).\n'
            '• 3-Way Handshake: SYN -> SYN-ACK -> ACK.\n'
            '• Subnetting: /24 memiliki 254 host usable (2^8 - 2).',
        lastStudiedAt: now.subtract(const Duration(days: 1)),
        quizzes: const [
          QuizQuestion(
            id: 'jk_q1',
            topicTag: 'OSI Layer',
            question:
                'Pada model OSI 7 Layer, protokol routing dan pengalamatan IP berada pada layer ke berapa?',
            options: [
              'Layer 2 (Data Link)',
              'Layer 3 (Network)',
              'Layer 4 (Transport)',
              'Layer 7 (Application)',
            ],
            correctIndex: 1,
            explanation:
                'Network Layer (Layer 3) mengatur pengalamatan logis (IP Address) dan penentuan jalur paket (routing).',
          ),
          QuizQuestion(
            id: 'jk_q2',
            topicTag: 'TCP Handshake',
            question:
                'Urutan paket yang benar dalam proses TCP Three-Way Handshake adalah?',
            options: [
              'ACK → SYN → FIN',
              'SYN → SYN-ACK → ACK',
              'GET → POST → OK',
              'PING → PONG → ACK',
            ],
            correctIndex: 1,
            explanation:
                'Klien mengirim SYN, server membalas SYN-ACK, dan klien mengonfirmasi dengan ACK.',
          ),
          QuizQuestion(
            id: 'jk_q3',
            topicTag: 'Transport Layer',
            question:
                'Protokol manakah yang lebih cocok untuk panggilan video real-time karena overhead latensinya rendah?',
            options: ['TCP', 'UDP', 'FTP', 'SMTP'],
            correctIndex: 1,
            explanation:
                'UDP bersifat connectionless tanpa mekanisme retransmission lambat sehingga cocok untuk real-time media.',
          ),
          QuizQuestion(
            id: 'jk_q4',
            topicTag: 'Subnetting',
            question:
                'Berapa jumlah alamat host yang dapat digunakan (usable host) pada jaringan subnet /24?',
            options: ['126 host', '254 host', '256 host', '510 host'],
            correctIndex: 1,
            explanation:
                'Subnet /24 menyisakan 8 bit host (2^8 = 256), dikurangi 2 alamat (Network ID & Broadcast) menjadi 254 host.',
          ),
          QuizQuestion(
            id: 'jk_q5',
            topicTag: 'Application Layer',
            question:
                'Protokol apa yang bertugas menerjemahkan nama domain seperti canva.com menjadi alamat IP?',
            options: ['DHCP', 'DNS', 'ARP', 'ICMP'],
            correctIndex: 1,
            explanation:
                'Domain Name System (DNS) memetakan nama host yang mudah dibaca manusia ke alamat IP numerik.',
          ),
        ],
        flashcards: const [
          FlashcardItem(
            id: 'fc_jk_1',
            deckLabel: 'JARKOM / KARTU 01',
            front: 'Apa perbedaan utama antara TCP dan UDP?',
            back: 'TCP connection-oriented dan menjamin pengiriman paket terurut; UDP connectionless, lebih cepat tanpa jaminan pengiriman.',
            leitnerBox: 2,
          ),
          FlashcardItem(
            id: 'fc_jk_2',
            deckLabel: 'JARKOM / KARTU 02',
            front: 'Apa fungsi protokol ARP (Address Resolution Protocol)?',
            back: 'Memetakan alamat logis IP (Layer 3) ke alamat fisik MAC Address (Layer 2) dalam jaringan lokal.',
            leitnerBox: 5,
          ),
        ],
      ),
    ];
  }
}
