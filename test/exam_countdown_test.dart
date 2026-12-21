import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:memo/models/studysnap_models.dart';
import 'package:memo/services/studysnap_storage.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakePathProviderPlatform extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  @override
  Future<String?> getApplicationDocumentsPath() async => '.';

  @override
  Future<String?> getTemporaryPath() async => '.';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PathProviderPlatform.instance = FakePathProviderPlatform();
  });

  // "Sekarang" tetap untuk semua tes: 14 Des 2026 pukul 21.30.
  final now = DateTime(2026, 12, 14, 21, 30);

  group('Exam Countdown: hitung sisa hari', () {
    test('tanggal ujian di masa depan', () {
      final p = UserStudyProfile(examDate: DateTime(2026, 12, 17));
      expect(p.daysUntilExam(now), 3);
      expect(p.examCountdownText(now), 'Ujian dalam 3 hari');
      expect(p.examShortLabel(now), 'Ujian H-3');
    });

    test('memakai nama ujian bila diisi, dan "besok" untuk H-1', () {
      final p = UserStudyProfile(
        examDate: DateTime(2026, 12, 15),
        examName: 'UTS Mobile Computing',
      );
      expect(p.daysUntilExam(now), 1);
      expect(p.examCountdownText(now), 'UTS Mobile Computing besok!');
    });

    test('ujian hari ini (jam diabaikan)', () {
      final p = UserStudyProfile(examDate: DateTime(2026, 12, 14, 8));
      expect(p.daysUntilExam(now), 0);
      expect(p.examCountdownText(now), 'Hari ini ujian!');
      expect(p.examShortLabel(now), 'Hari H Ujian');
    });

    test('ujian sudah lewat meminta tanggal baru', () {
      final p = UserStudyProfile(examDate: DateTime(2026, 12, 10));
      expect(p.daysUntilExam(now), -4);
      expect(p.examCountdownText(now), 'Ujian sudah lewat, atur tanggal baru');
      expect(p.examShortLabel(now), 'Ujian Lewat');
    });

    test('lintas tahun dan bulan', () {
      final p = UserStudyProfile(examDate: DateTime(2027, 1, 5));
      expect(p.daysUntilExam(now), 22);
    });

    test('tanggal belum diatur', () {
      const p = UserStudyProfile();
      expect(p.daysUntilExam(now), isNull);
      expect(p.examCountdownText(now), 'Tanggal ujian belum diatur');
    });
  });

  group('Exam Countdown: penyimpanan & migrasi', () {
    test('profil lama dengan examDaysLeft jadi hari ini + N hari', () {
      final p = UserStudyProfile.fromJson(
        {'firstName': 'Ryan', 'examDaysLeft': 5},
        now: now,
      );
      expect(p.examDate, DateTime(2026, 12, 19));
      expect(p.daysUntilExam(now), 5);
      expect(p.toJson().containsKey('examDaysLeft'), isFalse);
    });

    test('examDate diutamakan daripada examDaysLeft lama', () {
      final p = UserStudyProfile.fromJson(
        {'examDate': '2026-12-20', 'examDaysLeft': 5},
        now: now,
      );
      expect(p.examDate, DateTime(2026, 12, 20));
    });

    test('toJson/fromJson menyimpan tanggal & nama ujian', () {
      final p = UserStudyProfile(
        examDate: DateTime(2027, 1, 12),
        examName: 'UAS Jaringan Komputer',
      );
      final json = p.toJson();
      expect(json['examDate'], '2027-01-12');
      final back = UserStudyProfile.fromJson(
          jsonDecode(jsonEncode(json)) as Map<String, dynamic>);
      expect(back.examDate, DateTime(2027, 1, 12));
      expect(back.examName, 'UAS Jaringan Komputer');
    });

    test('profil lama tersimpan dimigrasikan saat loadProfile', () async {
      SharedPreferences.setMockInitialValues({
        'studysnap_profile_v1': jsonEncode({'examDaysLeft': 7}),
      });
      final p = await StudySnapStorage.loadProfile();
      expect(p.daysUntilExam(), 7);
    });

    test('profil awal (seed) berisi ujian 3 hari lagi', () async {
      final p = await StudySnapStorage.loadProfile();
      expect(p.firstName, 'Ryan');
      expect(p.daysUntilExam(), 3);
    });
  });
}
