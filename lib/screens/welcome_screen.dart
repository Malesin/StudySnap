import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'auth_screen.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  void _nextPage() {
    if (_currentPage < 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    }
  }

  void _openAuth({bool isRegister = true}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            isRegister ? const RegisterScreen() : const LoginScreen(),
      ),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFD7EDFB),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (index) {
                  setState(() => _currentPage = index);
                },
                children: [
                  _buildFirstSlide(),
                  _buildSecondSlide(),
                ],
              ),
            ),

            // Indikator slide
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                2,
                (index) => AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: _currentPage == index ? 24 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _currentPage == index
                        ? StudySnapColors.primary
                        : StudySnapColors.primary.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 25),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _currentPage == 0
                      ? _nextPage
                      : () => _openAuth(isRegister: true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: StudySnapColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    _currentPage == 0
                        ? 'Selanjutnya'
                        : 'Daftar Sekarang!',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 16),

            if (_currentPage == 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'Sudah punya akun? ',
                    style: TextStyle(
                      color: StudySnapColors.textMuted,
                    ),
                  ),
                  GestureDetector(
                    onTap: () => _openAuth(isRegister: false),
                    child: const Text(
                      'Masuk',
                      style: TextStyle(
                        color: StudySnapColors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              )
            else
              const SizedBox(height: 19),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildFirstSlide() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset(
            'assets/images/PinguinStudysnap.png',
            height: 260,
            fit: BoxFit.contain,
          ),

          const SizedBox(height: 30),

          Image.asset(
            'assets/images/studysnap_wordmark.png',
            height: 55,
            fit: BoxFit.contain,
          ),

          const SizedBox(height: 15),

          const Text(
            'Your Study Companion',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w600,
              color: StudySnapColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecondSlide() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset(
            'assets/images/PinguinStudysnap.png',
            height: 230,
            fit: BoxFit.contain,
          ),

          const SizedBox(height: 35),

          const Text(
            'Siap untuk belajar lebih cerdas?',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.bold,
              color: StudySnapColors.primary,
            ),
          ),

          const SizedBox(height: 16),

          const Text(
            'StudySnap hadir untuk membantumu memahami '
            'materi kuliah, berlatih soal, dan mempersiapkan '
            'ujian dengan lebih mudah dalam satu aplikasi.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15,
              height: 1.6,
              color: StudySnapColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
