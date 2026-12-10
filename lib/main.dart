import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'models/studysnap_models.dart';
import 'screens/flashcards_tutor_screen.dart';
import 'screens/home_dashboard_screen.dart';
import 'screens/profile_settings_screen.dart';
import 'screens/quiz_arena_screen.dart';
import 'screens/smart_camera_screen.dart';
import 'services/studysnap_storage.dart';
import 'theme/app_theme.dart';
import 'screens/welcome_screen.dart';
import 'screens/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  runApp(const StudySnapApp());
}

/// Root Aplikasi StudySnap — All-in-One Mobile AI Exam Preparation & Study Companion
class StudySnapApp extends StatelessWidget {
  const StudySnapApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'StudySnap',
      debugShowCheckedModeBanner: false,
      theme: StudySnapTheme.lightTheme(),

      routes: {
        '/home': (context) => const MainShellScreen(),
      },

      home: SplashScreen(
        nextScreen: const WelcomeScreen(),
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
    final loadedCourses = await StudySnapStorage.loadCourses();
    final loadedProfile = await StudySnapStorage.loadProfile();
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
