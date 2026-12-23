import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';

/// Hasil sign up: membedakan akun yang langsung bisa masuk dengan akun
/// yang masih menunggu konfirmasi email.
class SignUpResult {
  /// True kalau Supabase mengembalikan sesi aktif, artinya pengguna
  /// langsung login dan bisa masuk ke Home.
  final bool hasSession;

  /// True kalau baris profil juga berhasil ditulis ke tabel `profiles`.
  /// False biasanya karena SQL di supabase/schema.sql belum dijalankan;
  /// akunnya sendiri tetap tersimpan di Authentication > Users.
  final bool profileSaved;

  const SignUpResult({required this.hasSession, required this.profileSaved});
}

/// Layanan autentikasi StudySnap berbasis Supabase Auth.
///
/// - Sign up menyimpan akun ke `auth.users` (terlihat di dashboard
///   Supabase > Authentication > Users) dan nama lengkap ke tabel
///   `public.profiles` lewat trigger + upsert dari aplikasi.
/// - Sesi login disimpan otomatis oleh supabase_flutter, jadi pengguna
///   yang sudah login langsung masuk Home saat aplikasi dibuka lagi.
class AuthService {
  AuthService._();

  static bool _initialized = false;
  static String? _initError;

  static bool get isConfigured => SupabaseConfig.isConfigured;
  static bool get isInitialized => _initialized;
  static String? get initError => _initError;

  /// Inisialisasi Supabase sekali di awal aplikasi (dari main()).
  /// Kalau konfigurasi belum diisi, fungsi ini tidak melempar error
  /// supaya aplikasi tetap bisa dibuka; halaman auth akan menampilkan
  /// peringatan bahwa Supabase belum dikonfigurasi.
  static Future<void> initialize() async {
    if (_initialized || !isConfigured) return;
    try {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.publishableKey,
      ).timeout(const Duration(seconds: 10));
      _initialized = true;
    } catch (e) {
      _initError = e.toString();
    }
  }

  static SupabaseClient get _client => Supabase.instance.client;

  /// Client Supabase untuk service lain (mis. sinkron data belajar).
  /// Null kalau Supabase belum terinisialisasi.
  static SupabaseClient? get clientOrNull =>
      _initialized ? _client : null;

  static User? get currentUser =>
      _initialized ? _client.auth.currentUser : null;

  static bool get isSignedIn =>
      _initialized && _client.auth.currentSession != null;

  /// Daftar akun baru. Nama lengkap dikirim sebagai user metadata
  /// (`full_name`) sehingga trigger database bisa membuat baris
  /// `profiles` walaupun email belum dikonfirmasi.
  static Future<SignUpResult> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    _ensureReady();
    final response = await _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'full_name': fullName.trim()},
    );

    // Kalau Confirm email aktif, Supabase tidak melempar error untuk
    // email yang sudah terdaftar (anti-enumeration): user dikembalikan
    // dengan identities kosong dan tanpa sesi. Deteksi supaya pengguna
    // tidak disuruh menunggu email konfirmasi yang tidak akan datang.
    final identities = response.user?.identities;
    if (identities != null && identities.isEmpty) {
      throw AuthException('User already registered');
    }

    final hasSession = response.session != null;
    var profileSaved = false;
    if (hasSession) {
      profileSaved = await _upsertProfile(fullName: fullName.trim());
    }
    return SignUpResult(hasSession: hasSession, profileSaved: profileSaved);
  }

  /// Login dengan email & password yang sudah terdaftar di Supabase.
  /// Mengembalikan false kalau profil belum bisa ditulis ke tabel
  /// `profiles` (mis. schema.sql belum dijalankan) — login tetap sukses.
  static Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    _ensureReady();
    await _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    return _upsertProfile();
  }

  static Future<void> signOut() async {
    if (!_initialized) return;
    await _client.auth.signOut();
  }

  /// Kirim email reset password ke alamat yang terdaftar. Tautan di
  /// email membuka kembali aplikasi lewat deep link
  /// [SupabaseConfig.passwordResetRedirect], lalu aplikasi menampilkan
  /// form password baru (lihat main.dart).
  static Future<void> sendPasswordReset(String email) async {
    _ensureReady();
    await _client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: SupabaseConfig.passwordResetRedirect,
    );
  }

  /// Perubahan status login (termasuk event passwordRecovery saat
  /// tautan reset password dibuka).
  static Stream<AuthState> get authStateChanges =>
      _initialized ? _client.auth.onAuthStateChange : const Stream.empty();

  /// Simpan password baru setelah tautan reset password dibuka.
  static Future<void> updatePassword(String newPassword) async {
    _ensureReady();
    await _client.auth.updateUser(
      UserAttributes(password: newPassword),
    );
  }

  /// Perbarui nama lengkap di akun Supabase + tabel profiles, supaya
  /// edit nama di halaman Profil tidak tertimpa saat login berikutnya.
  static Future<void> updateFullName(String fullName) async {
    if (!_initialized || currentUser == null) return;
    try {
      await _client.auth.updateUser(
        UserAttributes(data: {'full_name': fullName.trim()}),
      );
    } catch (_) {
      // Offline dsb.: nama lokal tetap tersimpan, sinkron menyusul.
    }
    await _upsertProfile(fullName: fullName.trim());
  }

  /// Nama lengkap pengguna yang sedang login, diambil dari tabel
  /// `profiles`, atau dari metadata akun kalau tabelnya belum ada.
  static Future<String?> fetchFullName() async {
    final user = currentUser;
    if (user == null) return null;
    try {
      final row = await _client
          .from('profiles')
          .select('full_name')
          .eq('id', user.id)
          .maybeSingle();
      final name = row?['full_name'];
      if (name is String && name.trim().isNotEmpty) return name.trim();
    } catch (_) {
      // Tabel profiles belum dibuat; pakai metadata akun di bawah.
    }
    final metaName = user.userMetadata?['full_name'];
    if (metaName is String && metaName.trim().isNotEmpty) {
      return metaName.trim();
    }
    return null;
  }

  /// Tulis/perbarui baris profil pengguna yang sedang login.
  /// Best-effort: kegagalan (mis. tabel belum dibuat) tidak menggagalkan
  /// login/sign up, cukup dilaporkan lewat nilai false.
  static Future<bool> _upsertProfile({String? fullName}) async {
    final user = currentUser;
    if (user == null) return false;
    final metaName = user.userMetadata?['full_name'];
    final name =
        (fullName ?? (metaName is String ? metaName : '')).trim();
    try {
      await _client.from('profiles').upsert(
        {
          'id': user.id,
          'email': user.email,
          if (name.isNotEmpty) 'full_name': name,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'id',
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  static void _ensureReady() {
    if (!isConfigured) {
      throw AuthException(
        'Supabase belum dikonfigurasi. Isi Project URL dan Publishable '
        'key di lib/config/supabase_config.dart.',
      );
    }
    if (!_initialized) {
      throw AuthException(
        'Koneksi ke Supabase gagal disiapkan. '
        '${_initError ?? 'Coba tutup dan buka lagi aplikasinya.'}',
      );
    }
  }

  /// Terjemahkan error Supabase menjadi pesan Bahasa Indonesia yang
  /// enak dibaca pengguna.
  static String friendlyError(Object error) {
    if (error is AuthException) {
      final message = error.message.toLowerCase();
      if (message.contains('invalid login credentials')) {
        return 'Email atau password salah. Coba periksa lagi ya.';
      }
      if (message.contains('email not confirmed')) {
        return 'Email belum dikonfirmasi. Buka inbox email kamu, '
            'klik tautan konfirmasi dari Supabase, lalu login lagi.';
      }
      if (message.contains('already registered') ||
          message.contains('already exists')) {
        return 'Email ini sudah terdaftar. Silakan langsung login.';
      }
      if (message.contains('password') &&
          (message.contains('at least') || message.contains('weak'))) {
        return 'Password terlalu pendek/lemah. Gunakan minimal 6 karakter.';
      }
      if (message.contains('invalid email') ||
          message.contains('unable to validate email')) {
        return 'Format email tidak valid. Periksa lagi alamat emailnya.';
      }
      if (message.contains('rate limit') ||
          message.contains('too many requests')) {
        return 'Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi.';
      }
      if (message.contains('network') ||
          message.contains('socket') ||
          message.contains('timeout') ||
          message.contains('connection') ||
          message.contains('failed host lookup')) {
        return 'Tidak ada koneksi internet. Periksa jaringanmu lalu coba lagi.';
      }
      return error.message;
    }
    final text = error.toString().toLowerCase();
    if (text.contains('socket') ||
        text.contains('failed host lookup') ||
        text.contains('timeout') ||
        text.contains('connection') ||
        text.contains('network')) {
      return 'Tidak ada koneksi internet. Periksa jaringanmu lalu coba lagi.';
    }
    return 'Terjadi kesalahan. Coba lagi sebentar ya.';
  }
}
