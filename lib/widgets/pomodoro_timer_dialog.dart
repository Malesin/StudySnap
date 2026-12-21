import 'dart:async';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Fase yang sedang berjalan pada timer Pomodoro.
enum PomodoroPhase { focus, rest }

/// Dialog Pomodoro: 25 menit fokus, lalu 5 menit istirahat, berulang.
class PomodoroTimerDialog extends StatefulWidget {
  static const Duration focusDuration = Duration(minutes: 25);
  static const Duration breakDuration = Duration(minutes: 5);

  const PomodoroTimerDialog({super.key});

  @override
  State<PomodoroTimerDialog> createState() => _PomodoroTimerDialogState();
}

class _PomodoroTimerDialogState extends State<PomodoroTimerDialog> {
  PomodoroPhase _phase = PomodoroPhase.focus;
  int _secondsLeft = PomodoroTimerDialog.focusDuration.inSeconds;
  int _completedRounds = 0;
  bool _running = false;
  String? _notice;
  Timer? _timer;

  bool get _isFocus => _phase == PomodoroPhase.focus;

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
        setState(() {
          _secondsLeft--;
          if (_secondsLeft <= 0) _switchPhase();
        });
      });
    }
  }

  /// Dipanggil di dalam setState saat hitung mundur fase saat ini habis.
  void _switchPhase() {
    if (_isFocus) {
      _completedRounds++;
      _phase = PomodoroPhase.rest;
      _secondsLeft = PomodoroTimerDialog.breakDuration.inSeconds;
      _notice = 'Sesi fokus selesai! Waktunya istirahat 5 menit.';
    } else {
      _phase = PomodoroPhase.focus;
      _secondsLeft = PomodoroTimerDialog.focusDuration.inSeconds;
      _notice = 'Istirahat selesai. Ayo fokus lagi 25 menit!';
    }
  }

  void _reset() {
    _timer?.cancel();
    setState(() {
      _running = false;
      _phase = PomodoroPhase.focus;
      _secondsLeft = PomodoroTimerDialog.focusDuration.inSeconds;
      _completedRounds = 0;
      _notice = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = (_secondsLeft ~/ 60).toString().padLeft(2, '0');
    final s = (_secondsLeft % 60).toString().padLeft(2, '0');
    final phaseColor =
        _isFocus ? StudySnapColors.primary : StudySnapColors.success;
    final phaseTint =
        _isFocus ? StudySnapColors.primaryTint : StudySnapColors.successTint;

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
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: phaseTint,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _isFocus
                      ? Icons.menu_book_rounded
                      : Icons.free_breakfast_rounded,
                  size: 16,
                  color: phaseColor,
                ),
                const SizedBox(width: 6),
                Text(
                  _isFocus ? 'Fokus' : 'Istirahat',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: phaseColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _isFocus
                ? '25 menit fokus penuh memahami materi ujian.'
                : '5 menit istirahat. Regangkan badan & minum air.',
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 12.5, color: StudySnapColors.textMuted),
          ),
          const SizedBox(height: 14),
          Text(
            '$m:$s',
            style: TextStyle(
              fontSize: 46,
              fontWeight: FontWeight.w800,
              color: phaseColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Sesi fokus selesai: $_completedRounds',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: StudySnapColors.textBody,
            ),
          ),
          if (_notice != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: phaseTint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _notice!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: phaseColor,
                ),
              ),
            ),
          ],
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
                  backgroundColor: phaseColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: _reset,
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
