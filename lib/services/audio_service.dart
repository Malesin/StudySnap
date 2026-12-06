import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Layanan Audio Text-to-Speech (TTS) untuk membaca Flashcards & Pembahasan AI Tutor
class StudyAudioService {
  StudyAudioService._();

  static final FlutterTts _tts = FlutterTts();
  static bool _initialized = false;

  static Future<void> _ensureInit() async {
    if (_initialized) return;
    try {
      await _tts.setLanguage('id-ID');
      await _tts.setSpeechRate(0.5);
      await _tts.setPitch(1.0);
      _initialized = true;
    } catch (e) {
      debugPrint('TTS tidak tersedia di platform ini: $e');
    }
  }

  /// Membacakan teks dengan aman (tidak melempar error pada environment test/emulator tanpa TTS)
  static Future<bool> speak(String text) async {
    if (text.trim().isEmpty) return false;
    try {
      await _ensureInit();
      await _tts.stop();
      await _tts.speak(text);
      return true;
    } catch (e) {
      debugPrint('Gagal membacakan teks TTS: $e');
      return false;
    }
  }

  static Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
