
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class AuthScreen extends StatelessWidget {
  final int initialTab;

  const AuthScreen({
    super.key,
    this.initialTab = 0,
  });

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: initialTab,
      child: Scaffold(
        backgroundColor: StudySnapColors.bgLight,
        appBar: AppBar(
          backgroundColor: StudySnapColors.bgLight,
          elevation: 0,
          iconTheme: const IconThemeData(
            color: StudySnapColors.primary,
          ),
        ),
        body: SafeArea(
          child: Padding(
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

                const Text(
                  'Welcome to StudySnap!',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                    color: StudySnapColors.primary,
                  ),
                ),

                const SizedBox(height: 8),

                const Text(
                  'Mulai perjalanan belajarmu bersama StudySnap.',
                  style: TextStyle(
                    fontSize: 14,
                    color: StudySnapColors.textMuted,
                  ),
                ),

                const SizedBox(height: 28),

                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TabBar(
                    labelColor: Colors.white,
                    unselectedLabelColor: StudySnapColors.textMuted,
                    indicatorSize: TabBarIndicatorSize.tab,
                    indicator: BoxDecoration(
                      color: StudySnapColors.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    tabs: const [
                      Tab(text: 'Daftar'),
                      Tab(text: 'Login'),
                    ],
                  ),
                ),

                const SizedBox(height: 25),

                Expanded(
                  child: TabBarView(
                    children: [
                      _buildRegisterForm(context),
                      _buildLoginForm(context),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRegisterForm(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildLabel('Nama lengkap'),
          _buildTextField(
            hint: 'Masukkan nama lengkap',
            icon: Icons.person_outline,
          ),

          const SizedBox(height: 18),

          _buildLabel('Email'),
          _buildTextField(
            hint: 'Masukkan email',
            icon: Icons.email_outlined,
          ),

          const SizedBox(height: 18),

          _buildLabel('Password'),
          _buildTextField(
            hint: 'Buat password',
            icon: Icons.lock_outline,
            obscure: true,
          ),

          const SizedBox(height: 30),

          _buildSubmitButton('Daftar', context),
        ],
      ),
    );
  }

  Widget _buildLoginForm(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildLabel('Email'),
          _buildTextField(
            hint: 'Masukkan email',
            icon: Icons.email_outlined,
          ),

          const SizedBox(height: 18),

          _buildLabel('Password'),
          _buildTextField(
            hint: 'Masukkan password',
            icon: Icons.lock_outline,
            obscure: true,
          ),

          const SizedBox(height: 30),

          _buildSubmitButton('Masuk', context),
        ],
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
    required String hint,
    required IconData icon,
    bool obscure = false,
  }) {
    return TextField(
      obscureText: obscure,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _buildSubmitButton(String text, BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: () {
          Navigator.pushNamedAndRemoveUntil(
            context,
            '/home',
            (route) => false,
          );
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: StudySnapColors.primary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
