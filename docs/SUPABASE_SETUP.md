# Setup Supabase untuk Login, Sign Up & Sinkron Data Belajar StudySnap

Login dan sign up StudySnap sudah terhubung ke **Supabase Auth**:
akun yang daftar langsung tersimpan di Supabase, dan nama lengkapnya
masuk ke tabel `profiles`. Tinggal hubungkan aplikasi ke project
Supabase kelompokmu dengan langkah di bawah ini (sekali saja, ±5 menit).

## 1. Buat project Supabase

1. Buka [supabase.com](https://supabase.com), login, klik **New project**.
2. Beri nama misalnya `studysnap`, buat database password (simpan baik-baik),
   pilih region terdekat (mis. Singapore), lalu **Create new project**.
3. Tunggu sampai project selesai disiapkan.

> Kalau kelompokmu sudah punya project Supabase, pakai yang itu saja,
> lanjut ke langkah 2.

## 2. Buat tabel profiles dan study_data

1. Di dashboard project, buka **SQL Editor** > **New query**.
2. Salin seluruh isi file [`supabase/schema.sql`](../supabase/schema.sql),
   tempel ke editor, klik **Run**.
3. Pastikan tidak ada error. Tabel `profiles` dan `study_data` sekarang
   ada di **Table Editor**, lengkap dengan Row Level Security dan trigger
   yang otomatis membuat profil setiap ada akun baru.

> **Sudah pernah menjalankan schema.sql versi lama?** Jalankan lagi
> seluruh isi file yang sekarang di SQL Editor — aman diulang
> (`create table if not exists` + policy dibuat ulang), data lama tidak
> hilang. Ini langkah wajib supaya tabel `study_data` untuk sinkron
> data pembelajaran ikut terbuat.

## 3. Atur konfirmasi email (pilih salah satu)

Buka **Authentication** > **Sign In / Providers** > **Email**:

- **Untuk demo/tugas kelas (disarankan):** matikan **Confirm email**.
  Setelah daftar, pengguna langsung masuk ke Home tanpa membuka inbox.
- **Kalau Confirm email tetap aktif:** setelah daftar, pengguna harus
  klik tautan konfirmasi di emailnya dulu, baru bisa login. Aplikasi
  sudah menangani alur ini dan menampilkan pesan penjelasnya.

## 3b. Daftarkan deep link reset password

Supaya tautan "Lupa password?" dari email bisa membuka kembali
aplikasi, buka **Authentication** > **URL Configuration** >
**Redirect URLs** > **Add URL**, isi persis:

```
io.supabase.studysnap://reset-password/
```

lalu simpan. (Deep link-nya sudah terdaftar di AndroidManifest dan
Info.plist, jadi tidak perlu mengubah kode.)

## 4. Salin URL & key ke aplikasi

1. Buka **Project Settings** > **API Keys**.
2. Salin **Project URL** (contoh: `https://abcdefgh.supabase.co`) dan
   **Publishable key** (diawali `sb_publishable_...`; pada project lama
   namanya **anon public key**, diawali `eyJ...`).
3. Buka `lib/config/supabase_config.dart`, ganti dua nilai placeholder:

   ```dart
   static const String _urlPlaceholder =
       'https://abcdefgh.supabase.co'; // Project URL kamu
   static const String _keyPlaceholder =
       'sb_publishable_xxxxxxxxxxxx'; // Publishable key kamu
   ```

   Publishable/anon key memang aman ada di aplikasi mobile karena data
   dilindungi RLS. **Jangan pernah** memakai *secret key* /
   *service_role key* di aplikasi.

   Alternatif tanpa mengubah file:

   ```bash
   flutter run --dart-define=SUPABASE_URL=https://abcdefgh.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_xxxxxxxxxxxx
   ```

## 5. Jalankan & buktikan tersimpan

```bash
flutter pub get
flutter run
```

1. Di aplikasi: onboarding > **Daftar Sekarang!** > isi nama, email,
   password > **Daftar**. Kamu langsung masuk Home (kalau Confirm email
   mati) dan nama di Home/Profil berubah sesuai nama akunmu.
2. Cek di dashboard Supabase:
   - **Authentication > Users**: akun barumu muncul di sana.
   - **Table Editor > profiles**: ada baris berisi nama & emailmu.
3. Tutup aplikasi lalu buka lagi: kamu langsung masuk Home karena sesi
   login tersimpan. Untuk keluar, buka tab **Profile > Keluar**.
4. Login lagi dengan email & password yang sama dari tab **Login**.
   Password salah akan ditolak dengan pesan "Email atau password salah".

## File yang terkait

| File | Isi |
| :--- | :--- |
| `lib/config/supabase_config.dart` | Project URL & Publishable key |
| `lib/services/auth_service.dart` | Sign up, login, logout, reset password, sinkron profil |
| `lib/screens/auth_screen.dart` | Form Daftar & Login (validasi + pesan error Bahasa Indonesia) |
| `lib/main.dart` | Inisialisasi Supabase + cek sesi saat aplikasi dibuka |
| `supabase/schema.sql` | Tabel `profiles` + `study_data`, RLS, dan trigger akun baru |
| `lib/services/study_sync_service.dart` | Sinkron data pembelajaran (courses, flashcards, quiz, tryout) ke tabel `study_data` |


## 6. Sinkron data pembelajaran

Data belajar (mata kuliah, flashcards, quiz, riwayat tryout, profil
belajar) tersimpan lokal di perangkat (offline-first) dan disinkronkan
ke tabel `study_data` sebagai satu dokumen JSONB per pengguna:

- **Pull** otomatis setelah login dan saat Home dibuka: bila data di
  cloud lebih baru, data lokal diperbarui.
- **Push** otomatis ±2 detik setelah data berubah (buat/edit/hapus
  mata kuliah, jawab quiz/flashcard, selesai tryout, edit profil).
- **Konflik** antar perangkat: yang terakhir diubah yang menang
  (*last-write-wins* berdasarkan `updated_at`).
- **Offline**: aplikasi tetap jalan penuh dengan data lokal; sinkron
  menyusul pada perubahan/login berikutnya. Gemini API key tidak
  pernah ikut disinkronkan.

Cara membuktikan: login, buat/ubah satu mata kuliah, tunggu ±5 detik,
lalu cek dashboard **Table Editor > study_data**: ada satu baris
milik akunmu berisi JSON data belajarmu. Login dengan akun yang sama
di perangkat/emulator lain: data belajarmu ikut muncul.
