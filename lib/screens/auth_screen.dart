import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';

/// Halaman Daftar & Masuk StudySnap, terhubung ke Supabase Auth.
///
/// Dua halaman terpisah seperti aplikasi pada umumnya:
/// - [RegisterScreen]: bikin akun baru, tersimpan di Supabase
///   (Authentication > Users) dan nama lengkapnya masuk ke tabel
///   `profiles`.
/// - [LoginScreen]: hanya berhasil untuk akun yang sudah terdaftar,
///   lalu sesi tersimpan otomatis sehingga tidak perlu login ulang
///   tiap buka aplikasi.
///
/// Di bawah tiap halaman ada tautan pindah ke halaman satunya.

bool _isValidEmail(String value) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim());

String? _validateName(String? value) {
  if (value == null || value.trim().length < 3) {
    return 'Nama lengkap minimal 3 karakter';
  }
  return null;
}

String? _validateEmail(String? value) {
  if (value == null || !_isValidEmail(value)) {
    return 'Masukkan alamat email yang valid';
  }
  return null;
}

String? _validatePassword(String? value) {
  if (value == null || value.length < 6) {
    return 'Password minimal 6 karakter';
  }
  return null;
}

void _showMessage(BuildContext context, String message,
    {bool isError = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor:
          isError ? StudySnapColors.danger : StudySnapColors.primary,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 4),
    ),
  );
}

void _goHome(BuildContext context) {
  Navigator.pushNamedAndRemoveUntil(context, '/home', (route) => false);
}

/// Kerangka halaman auth: logo, judul, subjudul, banner peringatan
/// konfigurasi (kalau ada), lalu form-nya.
class _AuthScaffold extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;

  const _AuthScaffold({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: StudySnapColors.bgLight,
      appBar: AppBar(
        backgroundColor: StudySnapColors.bgLight,
        elevation: 0,
        iconTheme: const IconThemeData(
          color: StudySnapColors.primary,
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 15),
              Image.asset(
                'assets/images/studysnap_wordmark.png',
                height: 45,
              ),
              const SizedBox(height: 25),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                  color: StudySnapColors.primary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 14,
                  color: StudySnapColors.textMuted,
                ),
              ),
              if (!AuthService.isConfigured ||
                  AuthService.initError != null) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: StudySnapColors.warningTint,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: StudySnapColors.warning),
                  ),
                  child: Text(
                    AuthService.isConfigured
                        ? 'Koneksi ke Supabase gagal disiapkan. Periksa '
                            'Project URL & Publishable key, lalu buka '
                            'ulang aplikasinya.'
                        : 'Supabase belum dikonfigurasi. Isi Project URL '
                            'dan Publishable key di '
                            'lib/config/supabase_config.dart (panduan: '
                            'docs/SUPABASE_SETUP.md) supaya akun bisa '
                            'tersimpan.',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: StudySnapColors.textBody,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 28),
              child,
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tautan pindah halaman di bawah form, mis.
/// "Sudah punya akun? Masuk" / "Belum punya akun? Daftar".
class _SwitchPageLink extends StatelessWidget {
  final String question;
  final String action;
  final VoidCallback? onTap;

  const _SwitchPageLink({
    required this.question,
    required this.action,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          question,
          style: const TextStyle(color: StudySnapColors.textMuted),
        ),
        GestureDetector(
          onTap: onTap,
          child: Text(
            action,
            style: const TextStyle(
              color: StudySnapColors.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}

Widget _buildHint(String text) {
  return Padding(
    padding: const EdgeInsets.only(top: 6, left: 4),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        color: StudySnapColors.textMuted,
      ),
    ),
  );
}

Widget _buildLabel(String text) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: 14,
      ),
    ),
  );
}

Widget _buildTextField({
  required TextEditingController controller,
  required String hint,
  required IconData icon,
  required bool enabled,
  String? Function(String?)? validator,
  bool obscure = false,
  VoidCallback? onToggleObscure,
  TextInputType? keyboardType,
  TextInputAction? textInputAction,
  List<String>? autofillHints,
  void Function(String)? onFieldSubmitted,
}) {
  return TextFormField(
    controller: controller,
    validator: validator,
    obscureText: obscure,
    keyboardType: keyboardType,
    textInputAction: textInputAction,
    autofillHints: autofillHints,
    onFieldSubmitted: onFieldSubmitted,
    enabled: enabled,
    decoration: InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon),
      suffixIcon: onToggleObscure == null
          ? null
          : IconButton(
              onPressed: onToggleObscure,
              icon: Icon(
                obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: StudySnapColors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: StudySnapColors.danger),
      ),
    ),
  );
}

Widget _buildSubmitButton({
  required String text,
  required bool isLoading,
  required VoidCallback onPressed,
}) {
  return SizedBox(
    width: double.infinity,
    height: 52,
    child: ElevatedButton(
      onPressed: isLoading ? null : onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: StudySnapColors.primary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: isLoading
          ? const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Colors.white,
              ),
            )
          : Text(
              text,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
    ),
  );
}

/// Halaman Daftar: bikin akun baru.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    if (_isLoading) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isLoading = true);
    try {
      final result = await AuthService.signUp(
        fullName: _nameController.text,
        email: _emailController.text,
        password: _passwordController.text,
      );
      if (!mounted) return;

      if (result.hasSession) {
        // Konfirmasi email mati di dashboard: langsung masuk Home.
        _showMessage(
          context,
          result.profileSaved
              ? 'Akun berhasil dibuat dan tersimpan di Supabase. '
                  'Selamat belajar!'
              : 'Akun berhasil dibuat. Catatan: tabel profiles belum '
                  'ada, jalankan supabase/schema.sql di SQL Editor.',
        );
        _goHome(context);
      } else {
        // Konfirmasi email aktif: akun sudah tersimpan, tapi harus
        // klik tautan di email dulu sebelum bisa masuk.
        _showMessage(
          context,
          'Akun tersimpan di Supabase. Cek inbox email kamu dan klik '
          'tautan konfirmasi, lalu masuk di halaman Masuk.',
        );
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => LoginScreen(
              initialEmail: _emailController.text.trim(),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        _showMessage(context, AuthService.friendlyError(e), isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthScaffold(
      title: 'Buat Akun Baru',
      subtitle: 'Daftar dulu yuk, biar progres belajarmu tersimpan.',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLabel('Nama lengkap'),
            _buildTextField(
              controller: _nameController,
              hint: 'Masukkan nama lengkap',
              icon: Icons.person_outline,
              enabled: !_isLoading,
              validator: _validateName,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
            ),
            _buildHint('Minimal 3 karakter.'),
            const SizedBox(height: 18),
            _buildLabel('Email'),
            _buildTextField(
              controller: _emailController,
              hint: 'Masukkan email',
              icon: Icons.email_outlined,
              enabled: !_isLoading,
              validator: _validateEmail,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
            ),
            _buildHint('Pakai email aktif, contoh: nama@email.com. '
                'Satu email hanya untuk satu akun.'),
            const SizedBox(height: 18),
            _buildLabel('Password'),
            _buildTextField(
              controller: _passwordController,
              hint: 'Buat password (min. 6 karakter)',
              icon: Icons.lock_outline,
              enabled: !_isLoading,
              validator: _validatePassword,
              obscure: _obscurePassword,
              onToggleObscure: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
            ),
            _buildHint('Minimal 6 karakter. Kombinasi huruf dan '
                'angka lebih aman.'),
            const SizedBox(height: 18),
            _buildLabel('Konfirmasi password'),
            _buildTextField(
              controller: _confirmPasswordController,
              hint: 'Ulangi password',
              icon: Icons.lock_outline,
              enabled: !_isLoading,
              validator: (value) => value != _passwordController.text
                  ? 'Konfirmasi password tidak sama'
                  : null,
              obscure: _obscureConfirmPassword,
              onToggleObscure: () => setState(
                () => _obscureConfirmPassword = !_obscureConfirmPassword,
              ),
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _handleRegister(),
            ),
            _buildHint('Harus sama persis dengan password di atas.'),
            const SizedBox(height: 30),
            _buildSubmitButton(
              text: 'Daftar',
              isLoading: _isLoading,
              onPressed: _handleRegister,
            ),
            const SizedBox(height: 24),
            _SwitchPageLink(
              question: 'Sudah punya akun? ',
              action: 'Masuk',
              onTap: _isLoading
                  ? null
                  : () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const LoginScreen(),
                        ),
                      ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Halaman Masuk: login pakai akun yang sudah terdaftar.
class LoginScreen extends StatefulWidget {
  /// Email yang sudah terisi, mis. setelah selesai daftar.
  final String? initialEmail;

  const LoginScreen({super.key, this.initialEmail});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _emailController =
      TextEditingController(text: widget.initialEmail ?? '');
  final _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (_isLoading) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isLoading = true);
    try {
      final profileSaved = await AuthService.signIn(
        email: _emailController.text,
        password: _passwordController.text,
      );
      if (!mounted) return;
      _showMessage(
        context,
        profileSaved
            ? 'Berhasil masuk. Selamat belajar!'
            : 'Berhasil masuk. Catatan: tabel profiles belum ada, '
                'jalankan supabase/schema.sql di SQL Editor.',
      );
      _goHome(context);
    } catch (e) {
      if (mounted) {
        _showMessage(context, AuthService.friendlyError(e), isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleForgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !_isValidEmail(email)) {
      _showMessage(
        context,
        'Isi email kamu dulu, lalu tap "Lupa password?" lagi.',
        isError: true,
      );
      return;
    }
    setState(() => _isLoading = true);
    try {
      await AuthService.sendPasswordReset(email);
      if (mounted) {
        _showMessage(
          context,
          'Tautan reset password dikirim ke $email. Cek inbox kamu ya.',
        );
      }
    } catch (e) {
      if (mounted) {
        _showMessage(context, AuthService.friendlyError(e), isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthScaffold(
      title: 'Selamat Datang Lagi!',
      subtitle: 'Masuk pakai akun yang sudah kamu daftarkan.',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLabel('Email'),
            _buildTextField(
              controller: _emailController,
              hint: 'Masukkan email',
              icon: Icons.email_outlined,
              enabled: !_isLoading,
              validator: _validateEmail,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
            ),
            const SizedBox(height: 18),
            _buildLabel('Password'),
            _buildTextField(
              controller: _passwordController,
              hint: 'Masukkan password',
              icon: Icons.lock_outline,
              enabled: !_isLoading,
              validator: _validatePassword,
              obscure: _obscurePassword,
              onToggleObscure: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _handleLogin(),
              autofillHints: const [AutofillHints.password],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _isLoading ? null : _handleForgotPassword,
                child: const Text(
                  'Lupa password?',
                  style: TextStyle(
                    color: StudySnapColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            _buildSubmitButton(
              text: 'Masuk',
              isLoading: _isLoading,
              onPressed: _handleLogin,
            ),
            const SizedBox(height: 24),
            _SwitchPageLink(
              question: 'Belum punya akun? ',
              action: 'Daftar',
              onTap: _isLoading
                  ? null
                  : () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const RegisterScreen(),
                        ),
                      ),
            ),
          ],
        ),
      ),
    );
  }
}
