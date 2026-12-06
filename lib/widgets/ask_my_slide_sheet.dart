import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../models/studysnap_models.dart';
import '../services/audio_service.dart';
import '../services/gemini_study_service.dart';
import '../services/studysnap_storage.dart';
import '../theme/app_theme.dart';

/// Bottom Sheet Interaktif "Ask My Slide" — Tanya Jawab AI Tutor berbasis Teks & Suara
class AskMySlideSheet extends StatefulWidget {
  final CourseStudySet courseSet;
  final String? initialVoicePrompt;
  final bool autoStartMic;
  final ValueChanged<CourseStudySet> onCourseUpdated;

  const AskMySlideSheet({
    super.key,
    required this.courseSet,
    this.initialVoicePrompt,
    this.autoStartMic = false,
    required this.onCourseUpdated,
  });

  @override
  State<AskMySlideSheet> createState() => _AskMySlideSheetState();
}

class _AskMySlideSheetState extends State<AskMySlideSheet> {
  late CourseStudySet _course;
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final SpeechToText _speech = SpeechToText();

  bool _isSending = false;
  bool _isListening = false;

  @override
  void initState() {
    super.initState();
    _course = widget.courseSet;
    if (widget.initialVoicePrompt != null &&
        widget.initialVoicePrompt!.trim().isNotEmpty) {
      _inputController.text = widget.initialVoicePrompt!.trim();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _sendQuestion(widget.initialVoicePrompt!.trim());
      });
    } else if (widget.autoStartMic) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _toggleVoice();
      });
    }
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    try {
      _speech.stop();
    } catch (_) {}
    StudyAudioService.stop();
    super.dispose();
  }

  Future<void> _toggleVoice() async {
    if (_isListening) {
      try {
        await _speech.stop();
      } catch (_) {}
      if (mounted) setState(() => _isListening = false);
      return;
    }

    try {
      final available = await _speech.initialize(
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            if (mounted) setState(() => _isListening = false);
          }
        },
        onError: (_) {
          if (mounted) setState(() => _isListening = false);
        },
      );

      if (!available) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  'Mikrofon tidak terdeteksi — silakan ketik pertanyaan langsung.'),
            ),
          );
        }
        return;
      }

      setState(() => _isListening = true);
      await _speech.listen(
        localeId: 'id_ID',
        onResult: (result) {
          if (!mounted) return;
          setState(() {
            _inputController.text = result.recognizedWords;
          });
          if (result.finalResult && result.recognizedWords.trim().isNotEmpty) {
            setState(() => _isListening = false);
            _sendQuestion(result.recognizedWords.trim());
          }
        },
      );
    } catch (_) {
      if (mounted) {
        setState(() => _isListening = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Fitur suara tidak aktif di perangkat ini, gunakan input teks.'),
          ),
        );
      }
    }
  }

  Future<void> _sendQuestion(String rawText) async {
    final q = rawText.trim();
    if (q.isEmpty || _isSending) return;

    _inputController.clear();
    final userMsg = TutorMessage(
      id: 'u_${DateTime.now().millisecondsSinceEpoch}',
      isUser: true,
      text: q,
      timestamp: DateTime.now(),
    );

    final updatedMessages = [..._course.tutorMessages, userMsg];
    setState(() {
      _course = _course.copyWith(tutorMessages: updatedMessages);
      _isSending = true;
    });
    _scrollToBottom();

    final answer = await GeminiStudyService.askMySlide(
      question: q,
      courseSet: _course,
    );

    final aiMsg = TutorMessage(
      id: 'ai_${DateTime.now().millisecondsSinceEpoch}',
      isUser: false,
      text: answer,
      timestamp: DateTime.now(),
    );

    final finalCourse = _course.copyWith(
      tutorMessages: [..._course.tutorMessages, aiMsg],
      lastStudiedAt: DateTime.now(),
    );
    await StudySnapStorage.upsertCourse(finalCourse);
    widget.onCourseUpdated(finalCourse);

    if (mounted) {
      setState(() {
        _course = finalCourse;
        _isSending = false;
      });
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      height: MediaQuery.of(context).size.height * 0.82,
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: StudySnapColors.bgLight,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: StudySnapColors.border,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    'assets/images/studysnap_mascot.jpg',
                    width: 42,
                    height: 42,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      width: 42,
                      height: 42,
                      color: StudySnapColors.primaryTint,
                      child: const Icon(Icons.auto_awesome,
                          color: StudySnapColors.primary),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Ask My Slide • AI Tutor',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: StudySnapColors.textDark,
                        ),
                      ),
                      Text(
                        _course.slideTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: StudySnapColors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded,
                      color: StudySnapColors.textMuted),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: StudySnapColors.border),
          // Quick prompts
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                _QuickChip(
                  label: 'Jelaskan pakai analogi sederhana',
                  onTap: () =>
                      _sendQuestion('Jelaskan materi ini pakai analogi sederhana'),
                ),
                const SizedBox(width: 8),
                _QuickChip(
                  label: 'Apa poin paling sering keluar ujian?',
                  onTap: () =>
                      _sendQuestion('Apa poin paling penting di slide ini?'),
                ),
                const SizedBox(width: 8),
                _QuickChip(
                  label: 'Ringkas dalam 3 poin inti',
                  onTap: () =>
                      _sendQuestion('Ringkas materi slide ini secara singkat'),
                ),
              ],
            ),
          ),
          // Messages list
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              itemCount: _course.tutorMessages.length + (_isSending ? 1 : 0),
              itemBuilder: (context, index) {
                if (_isSending && index == _course.tutorMessages.length) {
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(top: 6, right: 60),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: StudySnapColors.border),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 10),
                          Text(
                            'AI sedang membaca konteks slide...',
                            style: TextStyle(
                                fontSize: 13, color: StudySnapColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final msg = _course.tutorMessages[index];
                return Align(
                  alignment:
                      msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: EdgeInsets.only(
                      top: 8,
                      left: msg.isUser ? 48 : 0,
                      right: msg.isUser ? 0 : 40,
                    ),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color:
                          msg.isUser ? StudySnapColors.primary : Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: msg.isUser
                          ? null
                          : Border.all(color: StudySnapColors.border),
                      boxShadow: msg.isUser
                          ? null
                          : StudySnapTheme.softCardShadow,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          msg.text,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.45,
                            color: msg.isUser
                                ? Colors.white
                                : StudySnapColors.textDark,
                          ),
                        ),
                        if (!msg.isUser) ...[
                          const SizedBox(height: 8),
                          InkWell(
                            onTap: () => StudyAudioService.speak(msg.text),
                            borderRadius: BorderRadius.circular(8),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.volume_up_rounded,
                                    size: 16, color: StudySnapColors.primary),
                                SizedBox(width: 4),
                                Text(
                                  'Dengarkan Audio',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: StudySnapColors.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          // Input Dock
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 18),
            decoration: const BoxDecoration(
              color: StudySnapColors.darkBg,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: Row(
              children: [
                GestureDetector(
                  onTap: _toggleVoice,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: _isListening
                          ? StudySnapColors.danger
                          : StudySnapColors.teal,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _isListening ? Icons.stop_rounded : Icons.mic_rounded,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _inputController,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: _isListening
                          ? 'Mendengarkan suaramu...'
                          : 'Tanya bagian slide yang bingung...',
                      hintStyle: const TextStyle(
                          color: Color(0xFF94A3B8), fontSize: 13),
                      filled: true,
                      fillColor: StudySnapColors.darkSurface,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onSubmitted: _sendQuestion,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => _sendQuestion(_inputController.text),
                  style: IconButton.styleFrom(
                    backgroundColor: StudySnapColors.primary,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.send_rounded, size: 20),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _QuickChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: StudySnapColors.primarySoftBorder),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: StudySnapColors.primary,
          ),
        ),
      ),
    );
  }
}
