import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthChangeEvent, AuthState;
import 'package:flutter/services.dart';
import 'models/studysnap_models.dart';
import 'screens/flashcards_tutor_screen.dart';
import 'screens/home_dashboard_screen.dart';
import 'screens/profile_settings_screen.dart';
import 'screens/quiz_arena_screen.dart';
import 'screens/smart_camera_screen.dart';
import 'services/auth_service.dart';
import 'services/study_sync_service.dart';
import 'services/studysnap_storage.dart';
import 'theme/app_theme.dart';
import 'screens/welcome_screen.dart';
import 'screens/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Hubungkan ke Supabase (login/sign up) dan pulihkan sesi tersimpan,
  // supaya pengguna yang sudah login langsung masuk Home.
  await AuthService.initialize();
  StudySyncService.initialize();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  runApp(const StudySnapApp());
}

/// Root Aplikasi StudySnap — All-in-One Mobile AI Exam Preparation & Study Companion
class StudySnapApp extends StatefulWidget {
  const StudySnapApp({super.key});

  @override
  State<StudySnapApp> createState() => _StudySnapAppState();
}

class _StudySnapAppState extends State<StudySnapApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    // Tautan reset password dari email membuka aplikasi lewat deep
    // link; Supabase mengirim event passwordRecovery, lalu kita
    // tampilkan form password baru.
    _authSubscription = AuthService.authStateChanges.listen((state) {
      if (state.event == AuthChangeEvent.signedIn) {
        StudySyncService.pull();
      }
      if (state.event == AuthChangeEvent.passwordRecovery) {
        _showNewPasswordDialog();
      }
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  void _showNewPasswordDialog() {
    final context = _navigatorKey.currentContext;
    if (context == null) return;
    final passwordController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text(
          'Buat Password Baru',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: passwordController,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Password baru (min. 6 karakter)',
            ),
            validator: (value) => (value == null || value.length < 6)
                ? 'Password minimal 6 karakter'
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!(formKey.currentState?.validate() ?? false)) return;
              try {
                await AuthService.updatePassword(passwordController.text);
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                _navigatorKey.currentState?.pushNamedAndRemoveUntil(
                  '/home',
                  (route) => false,
                );
              } catch (e) {
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(
                    content: Text(AuthService.friendlyError(e)),
                    backgroundColor: StudySnapColors.danger,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: StudySnapColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Simpan Password'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'StudySnap',
      debugShowCheckedModeBanner: false,
      theme: StudySnapTheme.lightTheme(),

      routes: {
        '/home': (context) => const MainShellScreen(),
      },

      home: SplashScreen(
        // Sudah login (sesi Supabase tersimpan) -> langsung Home.
        // Belum login -> onboarding, lalu Daftar/Login.
        nextScreen: AuthService.isSignedIn
            ? const MainShellScreen()
            : const WelcomeScreen(),
      ),
    );
  }
}

/// Navigasi Utama 5 Tab sesuai Figma Mockup:
/// 0: Home | 1: Camera Scan | 2: Quiz Arena | 3: Flashcards | 4: Profile
class MainShellScreen extends StatefulWidget {
  const MainShellScreen({super.key});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  int _currentTab = 0;
  bool _isLoading = true;
  List<CourseStudySet> _courses = [];
  UserStudyProfile _profile = const UserStudyProfile();
  String? _activeCourseId;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    // Tarik data pembelajaran dari Supabase dulu (bila login dan
    // data cloud lebih baru), baru baca data lokal.
    if (AuthService.isSignedIn) {
      await StudySyncService.pull();
    }
    final loadedCourses = await StudySnapStorage.loadCourses();
    var loadedProfile = await StudySnapStorage.loadProfile();

    // Samakan nama di aplikasi dengan akun Supabase yang sedang login
    // (dari tabel profiles / metadata akun), bukan nama demo lokal.
    if (AuthService.isSignedIn) {
      final fullName = await AuthService.fetchFullName();
      if (fullName != null && fullName.isNotEmpty) {
        loadedProfile = loadedProfile.copyWith(
          fullName: fullName,
          firstName: fullName.split(' ').first,
        );
        await StudySnapStorage.saveProfile(loadedProfile);
      }
    }
    if (!mounted) return;
    setState(() {
      _courses = loadedCourses;
      _profile = loadedProfile;
      _activeCourseId =
          loadedCourses.isNotEmpty ? loadedCourses.first.id : null;
      _isLoading = false;
    });
  }

  Future<void> _handleCourseUpdated(CourseStudySet updated) async {
    final nextList = await StudySnapStorage.upsertCourse(updated);
    if (!mounted) return;
    setState(() {
      _courses = nextList;
      _activeCourseId = updated.id;
    });
  }

  Future<void> _handleDeleteCourse(String id) async {
    final nextList = await StudySnapStorage.deleteCourse(id);
    if (!mounted) return;
    setState(() {
      _courses = nextList;
      if (_activeCourseId == id) {
        _activeCourseId = nextList.isNotEmpty ? nextList.first.id : null;
      }
    });
  }

  Future<void> _handleProfileUpdated(UserStudyProfile nextProfile) async {
    await StudySnapStorage.saveProfile(nextProfile);
    if (!mounted) return;
    setState(() => _profile = nextProfile);
  }

  Future<void> _handleResetDemo() async {
    await StudySnapStorage.resetToDemoData();
    await _loadInitialData();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Data demo presentasi berhasil dimuat ulang!'),
          backgroundColor: StudySnapColors.primary,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: StudySnapColors.bgLight,
        body: Center(
          child: CircularProgressIndicator(color: StudySnapColors.primary),
        ),
      );
    }

    final isDarkCameraTab = _currentTab == 1;

    return Scaffold(
      backgroundColor:
          isDarkCameraTab ? StudySnapColors.darkBg : StudySnapColors.bgLight,
      body: IndexedStack(
        index: _currentTab,
        children: [
          HomeDashboardScreen(
            courses: _courses,
            profile: _profile,
            onNavigateToCamera: () => setState(() => _currentTab = 1),
            onOpenQuiz: (course) {
              setState(() {
                _activeCourseId = course.id;
                _currentTab = 2;
              });
            },
            onOpenFlashcards: (course) {
              setState(() {
                _activeCourseId = course.id;
                _currentTab = 3;
              });
            },
            onCourseUpdated: _handleCourseUpdated,
            onDeleteCourse: _handleDeleteCourse,
          ),
          SmartCameraScreen(
            isActive: _currentTab == 1,
            onClose: () => setState(() => _currentTab = 0),
            onStudySetGenerated: (newSet) async {
              await _handleCourseUpdated(newSet);
              if (mounted) {
                setState(() {
                  _activeCourseId = newSet.id;
                  _currentTab = 2; // Langsung masuk Quiz Arena
                });
              }
            },
          ),
          QuizArenaScreen(
            courses: _courses,
            selectedCourseId: _activeCourseId,
            onSelectCourse: (id) => setState(() => _activeCourseId = id),
            onCourseUpdated: _handleCourseUpdated,
            onExitToHome: () => setState(() => _currentTab = 0),
            onOpenFlashcardsForCourse: () => setState(() => _currentTab = 3),
          ),
          FlashcardsTutorScreen(
            courses: _courses,
            selectedCourseId: _activeCourseId,
            onCourseUpdated: _handleCourseUpdated,
            onBackToHome: () => setState(() => _currentTab = 0),
          ),
          ProfileSettingsScreen(
            profile: _profile,
            courses: _courses,
            onProfileUpdated: _handleProfileUpdated,
            onResetDemoData: _handleResetDemo,
          ),
        ],
      ),
      bottomNavigationBar: isDarkCameraTab
          ? null
          : Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(color: StudySnapColors.border, width: 0.9),
                ),
              ),
              child: SafeArea(
                top: false,
                child: SizedBox(
                  height: 66,
                  child: Row(
                    children: [
                      _NavItem(
                        icon: Icons.home_outlined,
                        activeIcon: Icons.home_rounded,
                        label: 'Home',
                        selected: _currentTab == 0,
                        onTap: () => setState(() => _currentTab = 0),
                      ),
                      _NavItem(
                        icon: Icons.photo_camera_outlined,
                        activeIcon: Icons.photo_camera_rounded,
                        label: 'Camera Scan',
                        selected: _currentTab == 1,
                        onTap: () => setState(() => _currentTab = 1),
                      ),
                      _NavItem(
                        icon: Icons.star_outline_rounded,
                        activeIcon: Icons.star_rounded,
                        label: 'Quiz Arena',
                        selected: _currentTab == 2,
                        onTap: () => setState(() => _currentTab = 2),
                      ),
                      _NavItem(
                        icon: Icons.style_outlined,
                        activeIcon: Icons.style_rounded,
                        label: 'Flashcards',
                        selected: _currentTab == 3,
                        onTap: () => setState(() => _currentTab = 3),
                      ),
                      _NavItem(
                        icon: Icons.person_outline_rounded,
                        activeIcon: Icons.person_rounded,
                        label: 'Profile',
                        selected: _currentTab == 4,
                        onTap: () => setState(() => _currentTab = 4),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color =
        selected ? StudySnapColors.primary : StudySnapColors.textMuted;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: selected ? 34 : 0,
              height: 3,
              margin: const EdgeInsets.only(bottom: 5),
              decoration: BoxDecoration(
                color: selected ? StudySnapColors.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            Icon(
              selected ? activeIcon : icon,
              size: 22,
              color: color,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
