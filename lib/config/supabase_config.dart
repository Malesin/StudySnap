/// Konfigurasi koneksi StudySnap ke Supabase.
///
/// Cara mengisi (lihat docs/SUPABASE_SETUP.md untuk panduan lengkap):
/// 1. Buka dashboard Supabase > project StudySnap.
/// 2. Project Settings > API Keys: salin Project URL dan
///    Publishable key (atau anon key pada project lama).
/// 3. Tempel keduanya menggantikan nilai GANTI_... di bawah ini.
///
/// Publishable/anon key memang aman dipakai di aplikasi mobile karena
/// data dilindungi Row Level Security (RLS). JANGAN pernah memakai
/// secret key / service_role key di aplikasi.
///
/// Alternatif tanpa mengubah file ini, jalankan dengan:
/// flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co
///             --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_xxxx
class SupabaseConfig {
  SupabaseConfig._();

  static const String _urlFromEnv = String.fromEnvironment('SUPABASE_URL');
  static const String _keyFromEnv =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  // Project URL & Publishable key project StudySnap di Supabase
  // (sudah terpasang 21 Des 2026; publishable key aman di aplikasi
  // karena data dilindungi RLS).
  static const String _urlPlaceholder =
      'https://cfosnkahushnkolaclil.supabase.co';
  static const String _keyPlaceholder =
      'sb_publishable_vx-WvX4agj34GC98c8qahw_mqubp54w';

  static String get url =>
      (_urlFromEnv.isNotEmpty ? _urlFromEnv : _urlPlaceholder).trim();

  static String get publishableKey =>
      (_keyFromEnv.isNotEmpty ? _keyFromEnv : _keyPlaceholder).trim();

  /// Deep link tujuan tautan reset password dari email Supabase.
  /// Daftarkan alamat yang sama di dashboard Supabase >
  /// Authentication > URL Configuration > Redirect URLs.
  static const String passwordResetRedirect =
      'io.supabase.studysnap://reset-password/';

  /// True kalau URL & key sudah diisi nilai asli (bukan placeholder).
  static bool get isConfigured =>
      url.startsWith('https://') &&
      !url.contains('GANTI') &&
      publishableKey.isNotEmpty &&
      !publishableKey.contains('GANTI') &&
      // Secret/service_role key tidak boleh dipakai di aplikasi.
      !publishableKey.startsWith('sb_secret_');
}
