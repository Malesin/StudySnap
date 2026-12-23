import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';
import 'studysnap_storage.dart';

/// Sinkron data pembelajaran StudySnap ke tabel `study_data` Supabase.
///
/// Offline-first: data lokal (SharedPreferences) tetap sumber utama,
/// aplikasi tidak pernah menunggu jaringan untuk membaca/menulis.
/// - Pull: setelah login / saat Home dibuka, ambil dokumen cloud.
/// - Push: setiap data belajar berubah lokal, kirim snapshot terbaru
///   dengan debounce 2 detik.
/// - Konflik: last-write-wins berdasarkan `updated_at`.
/// - Offline/gagal: data lokal utuh, push dicoba lagi pada perubahan
///   berikutnya atau login berikutnya. Gemini API key tidak disinkronkan.
class StudySyncService {
  StudySyncService._();

  static Timer? _pushTimer;
  static bool _pushing = false;
  static bool _pushQueued = false;

  /// Daftarkan hook perubahan data lokal. Panggil sekali dari main().
  static void initialize() {
    StudySnapStorage.onStudyDataChanged = schedulePush;
  }

  static void schedulePush() {
    _pushTimer?.cancel();
    _pushTimer = Timer(const Duration(seconds: 2), () {
      unawaited(push());
    });
  }

  /// Ambil data cloud dan terapkan bila lebih baru dari lokal.
  /// Bila lokal lebih baru (atau cloud masih kosong), push lokal.
  /// Mengembalikan true bila data lokal berubah karena pull.
  static Future<bool> pull() async {
    final client = AuthService.clientOrNull;
    final user = AuthService.currentUser;
    if (client == null || user == null) return false;
    try {
      final row = await client
          .from('study_data')
          .select('data, updated_at')
          .eq('user_id', user.id)
          .maybeSingle()
          .timeout(const Duration(seconds: 8));
      final prefs = await SharedPreferences.getInstance();
      final localUpdated = DateTime.tryParse(
        prefs.getString(StudySnapStorage.keyStudyUpdatedAt) ?? '',
      );

      if (row == null) {
        // Belum ada data cloud: unggah data lokal apa adanya.
        await push();
        return false;
      }

      final remoteUpdated =
          DateTime.tryParse(row['updated_at']?.toString() ?? '');
      final remoteIsNewer = remoteUpdated != null &&
          (localUpdated == null || remoteUpdated.isAfter(localUpdated));
      if (!remoteIsNewer) {
        if (localUpdated != null &&
            remoteUpdated != null &&
            localUpdated.isAfter(remoteUpdated)) {
          await push();
        }
        return false;
      }

      final data = row['data'];
      if (data is! Map) return false;
      await _applySnapshot(prefs, Map<String, dynamic>.from(data));
      await prefs.setString(
        StudySnapStorage.keyStudyUpdatedAt,
        remoteUpdated.toUtc().toIso8601String(),
      );
      return true;
    } catch (e) {
      // Offline / tabel study_data belum dibuat: lanjut pakai data lokal.
      debugPrint('Sinkron data belajar (pull) dilewati: $e');
      return false;
    }
  }

  /// Kirim snapshot data pembelajaran lokal ke Supabase.
  static Future<void> push() async {
    final client = AuthService.clientOrNull;
    final user = AuthService.currentUser;
    if (client == null || user == null) return;
    if (_pushing) {
      _pushQueued = true;
      return;
    }
    _pushing = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final updatedAt = prefs.getString(StudySnapStorage.keyStudyUpdatedAt) ??
          DateTime.now().toUtc().toIso8601String();
      await client.from('study_data').upsert(
        {
          'user_id': user.id,
          'data': _snapshot(prefs),
          'updated_at': updatedAt,
        },
        onConflict: 'user_id',
      ).timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint('Sinkron data belajar (push) gagal, data lokal aman: $e');
    } finally {
      _pushing = false;
      if (_pushQueued) {
        _pushQueued = false;
        schedulePush();
      }
    }
  }

  static Map<String, dynamic> _snapshot(SharedPreferences prefs) {
    dynamic decode(String key) {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return null;
      try {
        return jsonDecode(raw);
      } catch (_) {
        return null;
      }
    }

    return {
      'version': 1,
      'courses': decode(StudySnapStorage.keyCourses),
      'profile': decode(StudySnapStorage.keyProfile),
      'tryoutHistory': decode(StudySnapStorage.keyTryoutHistory),
    };
  }

  static Future<void> _applySnapshot(
    SharedPreferences prefs,
    Map<String, dynamic> data,
  ) async {
    Future<void> write(String key, dynamic value) async {
      if (value == null) return;
      await prefs.setString(key, jsonEncode(value));
    }

    await write(StudySnapStorage.keyCourses, data['courses']);
    await write(StudySnapStorage.keyProfile, data['profile']);
    await write(StudySnapStorage.keyTryoutHistory, data['tryoutHistory']);
  }
}
