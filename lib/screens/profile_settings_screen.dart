import 'dart:async';
import 'package:flutter/material.dart';
import '../models/studysnap_models.dart';
import '../services/audio_service.dart';
import '../services/auth_service.dart';
import 'welcome_screen.dart';
import '../services/pdf_export_service.dart';
import '../services/studysnap_storage.dart';
import '../theme/app_theme.dart';
import '../widgets/pdf_export_button.dart';

/// Tab 5: Profil Mahasiswa, Pengaturan Gemini AI, Cheat Sheet & Pomodoro Timer
class ProfileSettingsScreen extends StatefulWidget {
  final UserStudyProfile profile;
  final List<CourseStudySet> courses;
  final ValueChanged<UserStudyProfile> onProfileUpdated;
  final VoidCallback onResetDemoData;

  const ProfileSettingsScreen({
    super.key,
    required this.profile,
    required this.courses,
    required this.onProfileUpdated,
    required this.onResetDemoData,
  });

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  String? _apiKey;
  String _geminiMode = 'deep_pro';

  @override
  void initState() {
    super.initState();
    _loadKey();
  }

  Future<void> _loadKey() async {
    final key = await StudySnapStorage.getGeminiApiKey();
    final mode = await StudySnapStorage.getPreferredGeminiMode();
    if (mounted) {
      setState(() {
        _apiKey = key;
        _geminiMode = mode;
      });
    }
  }

  Future<void> _handleLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text(
          'Keluar dari StudySnap?',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'Kamu akan logout dari akun Supabase di perangkat ini. '
          'Akun dan datamu tetap tersimpan, tinggal login lagi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: StudySnapColors.danger,
              foregroundColor: Colors.white,
            ),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await AuthService.signOut();
    } catch (_) {
      // Offline dsb.: sesi lokal tetap dibersihkan di bawah supaya
      // pengguna tidak terjebak di halaman Profil.
    }
    // Kembalikan data lokal ke data demo supaya akun berikutnya yang
    // login di perangkat ini tidak mewarisi data pengguna sebelumnya.
    await StudySnapStorage.resetToDemoData();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const WelcomeScreen()),
      (route) => false,
    );
  }

  void _showEditProfileDialog() {
    final nameCtrl = TextEditingController(text: widget.profile.fullName);
    final firstCtrl = TextEditingController(text: widget.profile.firstName);
    final examNameCtrl = TextEditingController(text: widget.profile.examName);
    DateTime? examDate = widget.profile.examDate;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Text(
            'Edit Profil & Target Ujian',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: firstCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Nama Panggilan'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama Lengkap'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: examNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Ujian (opsional)',
                    hintText: 'mis. UTS Mobile Computing',
                  ),
                ),
                const SizedBox(height: 12),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () async {
                    final today = UserStudyProfile.dateOnly(DateTime.now());
                    final current = examDate;
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: current != null && !current.isBefore(today)
                          ? current
                          : today,
                      firstDate: today,
                      lastDate:
                          DateTime(today.year + 2, today.month, today.day),
                      helpText: 'Pilih Tanggal Ujian',
                      cancelText: 'Batal',
                      confirmText: 'Pilih',
                    );
                    if (picked != null) {
                      setDialogState(() => examDate = picked);
                    }
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Tanggal Ujian',
                      suffixIcon: Icon(Icons.event_rounded),
                    ),
                    child: Text(
                      examDate == null
                          ? 'Belum diatur, ketuk untuk memilih'
                          : _formatTanggal(examDate!),
                      style: TextStyle(
                        fontSize: 14,
                        color: examDate == null
                            ? StudySnapColors.textMuted
                            : StudySnapColors.textDark,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () async {
                final updated = widget.profile.copyWith(
                  firstName: firstCtrl.text.trim().isEmpty
                      ? widget.profile.firstName
                      : firstCtrl.text.trim(),
                  fullName: nameCtrl.text.trim().isEmpty
                      ? widget.profile.fullName
                      : nameCtrl.text.trim(),
                  examName: examNameCtrl.text.trim(),
                  examDate: examDate,
                );
                widget.onProfileUpdated(updated);
                // Sinkronkan nama ke Supabase supaya tidak tertimpa
                // nama lama saat aplikasi dibuka lagi.
                await AuthService.updateFullName(updated.fullName);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: StudySnapColors.primary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  static const _namaBulan = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
  ];

  /// Format tanggal Indonesia singkat, mis. "17 Des 2026".
  static String _formatTanggal(DateTime d) =>
      '${d.day} ${_namaBulan[d.month - 1]} ${d.year}';

  void _showApiKeyDialog() {
    final ctrl = TextEditingController(text: _apiKey ?? '');
    String tempMode = _geminiMode;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Row(
            children: [
              Icon(Icons.auto_awesome, color: StudySnapColors.primary),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Konfigurasi Gemini AI',
                  style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Pilih Prioritas Model AI:',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: StudySnapColors.textDark,
                  ),
                ),
                const SizedBox(height: 8),
                _ModelChoiceCard(
                  title: 'Gemini 2.5 Pro (Rekomendasi)',
                  subtitle:
                      'Penalaran paling dalam untuk dokumen PPT/PDF/Word panjang & soal analisis.',
                  selected: tempMode == 'deep_pro',
                  onTap: () => setDialogState(() => tempMode = 'deep_pro'),
                ),
                const SizedBox(height: 8),
                _ModelChoiceCard(
                  title: 'Gemini 2.5 Flash (Cepat)',
                  subtitle:
                      'Inferensi instan untuk foto slide kamera harian & hemat kuota.',
                  selected: tempMode == 'fast_flash',
                  onTap: () => setDialogState(() => tempMode = 'fast_flash'),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Masukkan Google Gemini API Key pribadi (Google AI Studio). Tanpa API Key, aplikasi tetap bisa membuat kuis lokal dari isi file PPTX/PDF/DOCX.',
                  style: TextStyle(
                    fontSize: 12,
                    color: StudySnapColors.textMuted,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: ctrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    hintText: 'AIzaSy...',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            if (_apiKey != null)
              TextButton(
                onPressed: () async {
                  await StudySnapStorage.saveGeminiApiKey('');
                  await _loadKey();
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('Hapus Key',
                    style: TextStyle(color: StudySnapColors.danger)),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () async {
                await StudySnapStorage.savePreferredGeminiMode(tempMode);
                await StudySnapStorage.saveGeminiApiKey(ctrl.text);
                await _loadKey();
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Pengaturan model & API Key disimpan!'),
                      backgroundColor: StudySnapColors.success,
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: StudySnapColors.primary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  void _showAllCheatSheets() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.72,
        minChildSize: 0.5,
        maxChildSize: 0.92,
        expand: false,
        builder: (_, scrollCtrl) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: ListView(
            controller: scrollCtrl,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: StudySnapColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'One-Page Exam Cheat Sheet',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: StudySnapColors.textDark,
                      ),
                    ),
                  ),
                  PdfExportButton(
                    compact: true,
                    label: 'Ekspor semua Cheat Sheet ke PDF',
                    onExport: () =>
                        PdfExportService.shareCheatSheet(widget.courses),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Ringkasan padat rumus & definisi seluruh mata kuliah.',
                style: TextStyle(fontSize: 13, color: StudySnapColors.textMuted),
              ),
              const SizedBox(height: 16),
              ...widget.courses.map((c) => Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: StudySnapColors.bgLight,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: StudySnapColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              c.courseName,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: c.accentColor,
                              ),
                            ),
                            IconButton(
                              onPressed: () => StudyAudioService.speak(
                                '${c.courseName}. ${c.summaryCheatSheet}',
                              ),
                              icon: const Icon(Icons.headphones_rounded,
                                  size: 20, color: StudySnapColors.primary),
                              tooltip: 'Putar Audio PodStudy',
                            ),
                          ],
                        ),
                        Text(
                          c.slideTitle,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: StudySnapColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          c.summaryCheatSheet,
                          style: const TextStyle(
                            fontSize: 12.5,
                            height: 1.5,
                            color: StudySnapColors.textBody,
                          ),
                        ),
                      ],
                    ),
                  )),
            ],
          ),
        ),
      ),
    );
  }

  void _showPomodoroDialog() {
    showDialog(
      context: context,
      builder: (_) => const _PomodoroTimerDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final readiness =
        StudySnapStorage.calculateReadinessPercent(widget.courses);
    final totalFlashcards = widget.courses.fold<int>(
      0,
      (sum, c) => sum + c.flashcards.length,
    );
    final masteredCards = widget.courses.fold<int>(
      0,
      (sum, c) =>
          sum + c.flashcards.where((f) => f.leitnerBox >= 4).length,
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Profil & Pengaturan AI',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: StudySnapColors.textDark,
              ),
            ),
            const SizedBox(height: 16),

            // Student Identity Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: StudySnapColors.border),
                boxShadow: StudySnapTheme.softCardShadow,
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.asset(
                      'assets/images/studysnap_mascot.jpg',
                      width: 62,
                      height: 62,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        width: 62,
                        height: 62,
                        color: StudySnapColors.primaryTint,
                        child: const Icon(Icons.person_rounded,
                            color: StudySnapColors.primary),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.profile.fullName,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: StudySnapColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.profile.groupLabel,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: StudySnapColors.textMuted,
                          ),
                        ),
                        if (AuthService.currentUser?.email != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            AuthService.currentUser!.email!,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: StudySnapColors.textMuted,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: StudySnapColors.primaryTint,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '🔥 ${widget.profile.streakDays} Hari Streak  •  ${widget.profile.examShortLabel()}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: StudySnapColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _showEditProfileDialog,
                    icon: const Icon(Icons.edit_outlined,
                        color: StudySnapColors.primary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Quick Stats Row
            Row(
              children: [
                _MiniStatCard(
                  value: '$readiness%',
                  label: 'Kesiapan Ujian',
                  color: StudySnapColors.primary,
                ),
                const SizedBox(width: 10),
                _MiniStatCard(
                  value: '${widget.courses.length}',
                  label: 'Mata Kuliah',
                  color: StudySnapColors.teal,
                ),
                const SizedBox(width: 10),
                _MiniStatCard(
                  value: '$masteredCards/$totalFlashcards',
                  label: 'Kartu Mahir',
                  color: StudySnapColors.success,
                ),
              ],
            ),
            const SizedBox(height: 20),

            const Text(
              'Mesin Kecerdasan Buatan (AI)',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: StudySnapColors.textDark,
              ),
            ),
            const SizedBox(height: 10),

            _MenuCard(
              icon: Icons.auto_awesome,
              iconColor: StudySnapColors.primary,
              title: _geminiMode == 'deep_pro'
                  ? 'Gemini 2.5 Pro AI (Akurasi Tinggi)'
                  : 'Gemini 2.5 Flash AI (Cepat)',
              subtitle: _apiKey != null
                  ? 'Terhubung Online • Zero-OCR & Deep Document Aktif'
                  : 'Mode Smart Offline Document Engine (Tap atur API Key)',
              onTap: _showApiKeyDialog,
            ),
            const SizedBox(height: 20),

            const Text(
              'Utilitas Belajar Tambahan',
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: StudySnapColors.textDark,
              ),
            ),
            const SizedBox(height: 10),

            _MenuCard(
              icon: Icons.summarize_outlined,
              iconColor: StudySnapColors.warning,
              title: 'One-Page Exam Cheat Sheet',
              subtitle: 'Ringkasan padat rumus & definisi + Audio PodStudy',
              onTap: _showAllCheatSheets,
            ),
            const SizedBox(height: 10),
            _MenuCard(
              icon: Icons.timer_outlined,
              iconColor: StudySnapColors.success,
              title: 'Focus Pomodoro Timer (25:00)',
              subtitle: 'Mulai sesi fokus belajar bebas distraksi',
              onTap: _showPomodoroDialog,
            ),
            const SizedBox(height: 10),
            _MenuCard(
              icon: Icons.restart_alt_rounded,
              iconColor: StudySnapColors.purple,
              title: 'Reset Data Demo Presentasi',
              subtitle:
                  'Kembalikan mata kuliah awal (Paxos, Mobile Computing, Jarkom)',
              onTap: widget.onResetDemoData,
            ),
            const SizedBox(height: 10),
            _MenuCard(
              icon: Icons.logout_rounded,
              iconColor: StudySnapColors.danger,
              title: 'Keluar',
              subtitle: 'Logout dari akun Supabase di perangkat ini',
              onTap: _handleLogout,
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniStatCard extends StatelessWidget {
  final String value;
  final String label;
  final Color color;

  const _MiniStatCard({
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: StudySnapColors.border),
          boxShadow: StudySnapTheme.softCardShadow,
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                color: StudySnapColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _MenuCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: StudySnapColors.border),
        boxShadow: StudySnapTheme.softCardShadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(15),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: iconColor, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: StudySnapColors.textDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 12,
                          color: StudySnapColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded,
                    color: StudySnapColors.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PomodoroTimerDialog extends StatefulWidget {
  const _PomodoroTimerDialog();

  @override
  State<_PomodoroTimerDialog> createState() => _PomodoroTimerDialogState();
}

class _PomodoroTimerDialogState extends State<_PomodoroTimerDialog> {
  static const int _initialSeconds = 25 * 60;
  int _secondsLeft = _initialSeconds;
  bool _running = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _toggle() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
    } else {
      setState(() => _running = true);
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (_secondsLeft > 0) {
          setState(() => _secondsLeft--);
        } else {
          _timer?.cancel();
          setState(() => _running = false);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = (_secondsLeft ~/ 60).toString().padLeft(2, '0');
    final s = (_secondsLeft % 60).toString().padLeft(2, '0');
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: const Text(
        'Focus Pomodoro Timer',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            '25 menit fokus penuh memahami materi ujian.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: StudySnapColors.textMuted),
          ),
          const SizedBox(height: 18),
          Text(
            '$m:$s',
            style: const TextStyle(
              fontSize: 46,
              fontWeight: FontWeight.w800,
              color: StudySnapColors.primary,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: _toggle,
                icon: Icon(
                    _running ? Icons.pause_rounded : Icons.play_arrow_rounded),
                label: Text(_running ? 'Jeda' : 'Mulai'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: StudySnapColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: () {
                  _timer?.cancel();
                  setState(() {
                    _running = false;
                    _secondsLeft = _initialSeconds;
                  });
                },
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Reset'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ModelChoiceCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _ModelChoiceCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? StudySnapColors.primaryTint : StudySnapColors.bgLight,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? StudySnapColors.primary
                : StudySnapColors.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: selected
                  ? StudySnapColors.primary
                  : StudySnapColors.textMuted,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? StudySnapColors.primary
                          : StudySnapColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: StudySnapColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
