<div align="center">
  <img src="assets/images/studysnap_mascot.jpg" alt="StudySnap Mascot" width="120" style="border-radius: 24px;" />
  <br />
  <img src="assets/images/studysnap_wordmark.png" alt="StudySnap Logo" width="320" />
  <br />
  <p><strong>All-in-One Mobile AI Exam Preparation &amp; Intelligent Learning Companion</strong></p>

  <p>
    <img src="https://img.shields.io/badge/Flutter-3.x-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter" />
    <img src="https://img.shields.io/badge/Dart-3.x-0175C2?style=for-the-badge&logo=dart&logoColor=white" alt="Dart" />
    <img src="https://img.shields.io/badge/Google%20Gemini-AI%20Vision-8E75B2?style=for-the-badge&logo=googlegemini&logoColor=white" alt="Google Gemini AI" />
    <img src="https://img.shields.io/badge/ML%20Kit-On--Device%20OCR-4285F4?style=for-the-badge&logo=google&logoColor=white" alt="ML Kit" />
    <img src="https://img.shields.io/badge/Platform-Android-3DDC84?style=for-the-badge&logo=android&logoColor=white" alt="Android" />
  </p>
</div>

---

## 🎯 Tentang StudySnap

**StudySnap** adalah aplikasi mobile edukasi berbasis Flutter yang dirancang untuk mengubah kebiasaan belajar pasif (*passive reading*) menjadi latihan aktif (*active recall* & *spaced repetition*).

Cukup dengan **memotret slide kuliah**, **mengunggah file materi (`.pptx`, `.pdf`, `.docx`, `.txt`)**, atau **menempelkan catatan**, StudySnap mengekstrak konsep inti materi tersebut dan secara otomatis menyusun:
- **5 Soal Kuis Pilihan Ganda Interaktif** lengkap dengan pembahasan rujukan slide & **Peta Diagnostik Pemahaman**.
- **3D Interactive Flashcards** berbasis **Sistem Leitner (Box 1–5)** untuk pengulangan berkala jangka panjang.
- **"Ask My Slide" AI Tutor** berbasis chat & suara (*Speech-to-Text* + *Text-to-Speech*) yang menjawab pertanyaan mahasiswa sesuai konteks materi yang sedang dibuka.

---

## ✨ Fitur Utama

| Modul | Deskripsi Fitur |
| :--- | :--- |
| **🔐 Login & Sign Up (Supabase)** | Daftar/login email & password lewat **Supabase Auth** (`supabase_flutter`): akun tersimpan di `auth.users`, nama lengkap masuk tabel `profiles` (RLS + trigger), sesi login tersimpan otomatis, ada lupa password & logout. Panduan hubungkan project: [`docs/SUPABASE_SETUP.md`](docs/SUPABASE_SETUP.md). |
| **🏠 Home Dashboard** | Ringkasan persentase **Kesiapan Ujian**, countdown hari ujian, bel pengingat belajar, hero *Quick Scan*, dan kartu progres per mata kuliah. |
| **📸 Smart Camera & Document Hub** | Kamera belakang *live* dengan senter flash (`camera`), pemilih galeri (`image_picker`), **pengenal teks *on-device* (`ML Kit`)**, serta **Upload File (`PPTX`, `PDF`, `DOCX`, `TXT`)** langsung dari penyimpanan HP. |
| **📝 Quiz Arena & Peta Diagnostik** | 5 soal pilihan ganda dinamis dengan timer hitung mundur (`00:45`), progress bar 5 segmen, sorotan jawaban benar/salah, **Pembahasan Gemini AI + Audio TTS**, serta grafik **Peta Diagnostik Pemahaman** per subtopik. |
| **🃏 3D Flashcards (Sistem Leitner)** | Kartu hafalan animasi flip 3D dengan 5 tingkat penguasaan (**Box 1 – Box 5**), tombol *bookmark*, audio pembacaan kartu (`flutter_tts`), dan tombol penilaian ingatan (*Belum Paham*, *Sudah Ingat*, *Sangat Mahir*). |
| **🎙️ Ask My Slide (AI Voice & Chat Tutor)** | Asisten tanya-jawab kontekstual berbasis teks dan mikrofon (*Speech-to-Text*) untuk menanyakan konsep atau meminta analogi sederhana dari slide aktif. |
| **⚙️ Profile & Exam Utilities** | Pemilih prioritas model Gemini AI (`Cepat` vs `Akurasi Tinggi`), penyimpanan API Key lokal aman, **One-Page Exam Cheat Sheet** + Audio PodStudy, **Focus Pomodoro Timer (25:00)**, dan reset data demo presentasi. |

---

## 🧠 Arsitektur Sistem & Hybrid AI Pipeline

StudySnap menggunakan pendekatan **Hybrid AI (Cloud Multimodal + On-Device Smart Engine)** agar tetap akurat saat online dan tetap andal meskipun koneksi internet terbatas atau API Key belum dikonfigurasi:

```mermaid
flowchart LR
    Input["📷 Kamera Live / Galeri / Upload PPTX, PDF, DOCX, TXT"] --> Parser["📄 SlideDocumentParser<br/>(XML PPTX/DOCX, PDF FlateDecode, ML Kit OCR)"]
    Parser --> Decision{"API Key Gemini<br/>Tersedia?"}
    Decision -->|Ya - Online| Gemini["✨ Google Gemini API<br/>(gemini-3.5-flash-lite / gemini-flash-latest / 2.5 Pro)<br/>Strict JSON & Grounding"]
    Decision -->|Tidak / Offline| LocalAI["⚡ Smart Document Engine<br/>(Ekstraksi Definisi, Fakta & Pengecoh Kontekstual)"]
    Gemini --> Output["📦 Paket Belajar: 5 Kuis + 3D Flashcards + Cheat Sheet"]
    LocalAI --> Output
    Output --> Storage["💾 Offline-First Storage (SharedPreferences & File Dir)"]
```

---

## 📱 Pratinjau Antarmuka (Mockup)

<div align="center">
  <img src="docs/mockups/studysnap_mockup_camera.jpg" alt="StudySnap Camera Scan Mockup" width="270" />
  &nbsp;&nbsp;&nbsp;&nbsp;
  <img src="docs/mockups/studysnap_mockup_quiz.jpg" alt="StudySnap Quiz Arena Mockup" width="270" />
</div>

---

## 📂 Struktur Proyek

```text
lib/
├── main.dart                              # Entry point aplikasi & MainShellScreen (5-tab navigation)
├── theme/
│   └── app_theme.dart                     # Palet warna Academic-Tech, shadow, & ThemeData Material 3
├── models/
│   └── studysnap_models.dart              # Model CourseStudySet, QuizQuestion, FlashcardItem, TutorMessage, UserStudyProfile
├── services/
│   ├── gemini_study_service.dart          # Integrasi Google Gemini API (JSON mode) + Smart Document Engine lokal
│   ├── slide_document_parser.dart         # Parser .pptx, .docx (Word), .pdf (FlateDecode), .txt, & ML Kit OCR
│   ├── studysnap_storage.dart             # Persistensi offline-first (SharedPreferences & direktori dokumen)
│   └── audio_service.dart                 # Layanan Text-to-Speech (flutter_tts) bahasa Indonesia
├── screens/
│   ├── home_dashboard_screen.dart         # Dashboard kesiapan ujian & daftar mata kuliah
│   ├── smart_camera_screen.dart           # Kamera live, galeri, upload file PPTX/PDF/DOCX, & input teks
│   ├── quiz_arena_screen.dart             # Arena kuis interaktif, pembahasan AI, & peta diagnostik
│   ├── flashcards_tutor_screen.dart       # Flashcards 3D Sistem Leitner & dock Ask My Slide
│   └── profile_settings_screen.dart       # Profil mahasiswa, konfigurasi model/API Key, Cheat Sheet & Pomodoro
└── widgets/
    ├── ask_my_slide_sheet.dart            # Modal chat & voice tutor interaktif (speech_to_text + flutter_tts)
    └── course_hub_sheet.dart              # Hub ringkas per mata kuliah (Kuis, Flashcards, Tutor, Cheat Sheet)
```

```text
docs/
├── mockups/                               # Visual pratinjau UI aplikasi
└── proposal/
    ├── Laporan_Proposal_StudySnap_Mobile_Computing.docx
    └── Presentasi_Proposal_StudySnap_Mobile_Computing.pptx
```

---

## 🛠️ Teknologi & Dependencies

* **Framework:** Flutter & Dart SDK (`^3.14.0`)
* **Generative AI:** [`google_generative_ai`](https://pub.dev/packages/google_generative_ai)
* **On-Device OCR & Camera:** [`camera`](https://pub.dev/packages/camera), [`image_picker`](https://pub.dev/packages/image_picker), [`google_mlkit_text_recognition`](https://pub.dev/packages/google_mlkit_text_recognition)
* **Document Parsers:** [`file_picker`](https://pub.dev/packages/file_picker), [`archive`](https://pub.dev/packages/archive), [`xml`](https://pub.dev/packages/xml)
* **Voice & Audio:** [`speech_to_text`](https://pub.dev/packages/speech_to_text), [`flutter_tts`](https://pub.dev/packages/flutter_tts)
* **Local Persistence:** [`shared_preferences`](https://pub.dev/packages/shared_preferences), [`path_provider`](https://pub.dev/packages/path_provider), [`path`](https://pub.dev/packages/path)

---

## 🚀 Cara Menjalankan Proyek

### 1. Clone Repository
```bash
git clone https://github.com/Malesin/StudySnap.git
cd StudySnap
```

### 2. Install Dependencies
```bash
flutter pub get
```

### 3. Jalankan Aplikasi
```bash
flutter run
```

### 4. Konfigurasi Gemini API Key (Opsional untuk Mode Cloud Online)
> ⚠️ **Keamanan:** Jangan pernah menyimpan API Key secara *hardcoded* di dalam kode sumber atau mengunggahnya ke repositori publik.
1. Buat API Key gratis melalui [Google AI Studio](https://aistudio.google.com/).
2. Buka aplikasi StudySnap → masuk ke tab **Profile**.
3. Pilih menu konfigurasi Gemini AI → tempel API Key Anda → ketuk **Simpan**.

### 5. Build APK Rilis (Android)
```bash
flutter build apk --release
```
Output APK akan tersedia di `build/app/outputs/flutter-apk/app-release.apk`.

### 6. Pengujian Otomatis & Analisis Kode
```bash
flutter analyze
flutter test
```

---

## 👥 Tim Pengembang (Kelompok 12 — Mobile Computing)

| No | Nama Mahasiswa | Fokus Pengembangan |
| :---: | :--- | :--- |
| **1** | **Ryan Rahardjo** | Project Lead, Mobile Architecture & Smart Camera |
| **2** | **Athaur Rahman Saputra** | Gemini AI Pipeline, Prompt Engineering & Quiz Arena |
| **3** | **Vina Vidia Astuti** | 3D Flashcards (Sistem Leitner), Storage Lokal & UI/UX |
| **4** | **Faiz Rifat Praditama** | Ask My Slide AI Tutor, Pengujian & Dokumentasi |

---

<div align="center">
  <sub>Dikembangkan sebagai Proyek Akhir Mata Kuliah <strong>Mobile Computing</strong> • 2026</sub>
</div>
