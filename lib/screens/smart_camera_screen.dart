import 'dart:io';
import 'package:camera/camera.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/studysnap_models.dart';
import '../services/gemini_study_service.dart';
import '../services/slide_document_parser.dart';
import '../services/studysnap_storage.dart';
import '../theme/app_theme.dart';

class _SampleSlidePreset {
  final String header;
  final String title;
  final String courseName;
  final List<String> points;

  const _SampleSlidePreset({
    required this.header,
    required this.title,
    required this.courseName,
    required this.points,
  });
}

const List<_SampleSlidePreset> _samplePresets = [
  _SampleSlidePreset(
    header: 'SISTEM TERDISTRIBUSI / 08',
    title: 'Paxos Consensus',
    courseName: 'Sistem Terdistribusi',
    points: [
      '01  Proposal disetujui oleh mayoritas (quorum)',
      '02  Hanya satu nilai yang diputuskan',
      '03  Proposer → Acceptors → Learners',
      '04  Toleransi kegagalan crash node & Anti Split-Brain',
    ],
  ),
  _SampleSlidePreset(
    header: 'MOBILE COMPUTING / 05',
    title: 'Flutter Vision Architecture',
    courseName: 'Mobile Computing',
    points: [
      '01  Zero-OCR mengirim gambar langsung ke Gemini Flash',
      '02  Enforced JSON Schema menjaga parsing Dart tetap aman',
      '03  Speech-to-Text & TTS terintegrasi langsung on-device',
      '04  Offline-First Cache memakai SharedPreferences / SQLite',
    ],
  ),
  _SampleSlidePreset(
    header: 'JARINGAN KOMPUTER / 04',
    title: 'TCP Three-Way Handshake',
    courseName: 'Jaringan Komputer',
    points: [
      '01  SYN: Klien menginisiasi permintaan koneksi baru',
      '02  SYN-ACK: Server mengonfirmasi sinkronisasi balik',
      '03  ACK: Klien mengirim tanda terima siap transfer',
      '04  Menjamin pengiriman data reliable tanpa paket hilang',
    ],
  ),
];

/// Tab 2: Smart Camera (Live Camera + Upload File PPTX/PDF + Zero-OCR Mode)
class SmartCameraScreen extends StatefulWidget {
  final bool isActive;
  final VoidCallback onClose;
  final ValueChanged<CourseStudySet> onStudySetGenerated;

  const SmartCameraScreen({
    super.key,
    required this.isActive,
    required this.onClose,
    required this.onStudySetGenerated,
  });

  @override
  State<SmartCameraScreen> createState() => _SmartCameraScreenState();
}

class _SmartCameraScreenState extends State<SmartCameraScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final ImagePicker _picker = ImagePicker();
  late final AnimationController _scanController;

  CameraController? _cameraController;
  bool _isCameraInitializing = false;
  bool _cameraReady = false;
  String? _cameraStatusNote;

  bool _flashOn = false;
  bool _isGenerating = false;
  bool _isParsingInput = false;

  int _presetIndex = 0;
  bool _usingSampleMode = false;
  String? _capturedImagePath;
  String? _ocrExtractedText;
  ParsedSlideDocument? _uploadedDoc;
  String? _customSlideTitle;
  String? _customSlideText;
  String? _customCourseName;

  /// Foto-foto dari galeri (urut sesuai pilihan) beserta teks OCR masing-masing.
  /// Foto pertama juga disimpan di [_capturedImagePath] sebagai sampul.
  final List<String> _galleryPhotoPaths = [];
  final List<String?> _galleryOcrTexts = [];

  bool get _hasGalleryPhotos =>
      _galleryPhotoPaths.isNotEmpty &&
      _capturedImagePath == _galleryPhotoPaths.first;

  bool get _isMultiPhoto => _hasGalleryPhotos && _galleryPhotoPaths.length > 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scanController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);

    if (widget.isActive) {
      _initLiveCamera();
    }
  }

  @override
  void didUpdateWidget(covariant SmartCameraScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _initLiveCamera();
    } else if (!widget.isActive && oldWidget.isActive) {
      _disposeCamera();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.isActive) return;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _disposeCamera();
    } else if (state == AppLifecycleState.resumed) {
      _initLiveCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scanController.dispose();
    _disposeCamera();
    super.dispose();
  }

  bool get _isMobileHardwarePlatform {
    if (kIsWeb) return false;
    final isTestEnv = Platform.environment.containsKey('FLUTTER_TEST');
    if (isTestEnv) return false;
    return Platform.isAndroid || Platform.isIOS;
  }

  Future<void> _initLiveCamera() async {
    if (!_isMobileHardwarePlatform) {
      if (mounted) {
        setState(() {
          _usingSampleMode = true;
          _cameraReady = false;
        });
      }
      return;
    }
    if (_cameraReady || _isCameraInitializing) return;
    if (_capturedImagePath != null || _uploadedDoc != null) return;

    setState(() {
      _isCameraInitializing = true;
      _cameraStatusNote = null;
    });

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) {
          setState(() {
            _isCameraInitializing = false;
            _cameraReady = false;
            _usingSampleMode = true;
            _cameraStatusNote =
                'Kamera tidak ditemukan. Gunakan Upload File PPT/PDF, Galeri, atau Contoh Slide.';
          });
        }
        return;
      }

      final backCam = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final ctrl = CameraController(
        backCam,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );

      await ctrl.initialize();
      if (!mounted || !widget.isActive) {
        await ctrl.dispose();
        return;
      }

      setState(() {
        _cameraController = ctrl;
        _cameraReady = true;
        _isCameraInitializing = false;
        _usingSampleMode = false;
      });
    } catch (e) {
      debugPrint('Gagal memulai kamera langsung: $e');
      if (mounted) {
        setState(() {
          _isCameraInitializing = false;
          _cameraReady = false;
          _usingSampleMode = true;
          _cameraStatusNote =
              'Izin kamera belum aktif atau sedang sibuk. Ketuk tombol Kamera untuk membuka kamera sistem / Upload File PPT.';
        });
      }
    }
  }

  Future<void> _disposeCamera() async {
    final ctrl = _cameraController;
    _cameraController = null;
    _cameraReady = false;
    if (ctrl != null) {
      try {
        await ctrl.dispose();
      } catch (_) {}
    }
  }

  _SampleSlidePreset get _currentPreset => _samplePresets[_presetIndex];

  bool get _hasCapturedOrUploaded =>
      _capturedImagePath != null ||
      _uploadedDoc != null ||
      _customSlideText != null ||
      _usingSampleMode;

  String get _displayTitle {
    if (_customSlideTitle != null && _customSlideTitle!.isNotEmpty) {
      return _customSlideTitle!;
    }
    if (_uploadedDoc != null) {
      return _uploadedDoc!.inferredTitle;
    }
    if (_isMultiPhoto) {
      return SlideDocumentParser.combinePhotoTexts(_galleryOcrTexts)
          .inferredTitle;
    }
    if (_capturedImagePath != null) {
      if (_ocrExtractedText != null && _ocrExtractedText!.isNotEmpty) {
        final firstLine = _ocrExtractedText!
            .split('\n')
            .map((e) => e.trim())
            .firstWhere((e) => e.length > 3, orElse: () => 'Foto Slide Kuliah');
        return firstLine.length > 42
            ? '${firstLine.substring(0, 42)}...'
            : firstLine;
      }
      return 'Foto Slide Siap Dianalisis';
    }
    if (!_cameraReady) {
      return _presetIndex == 0
          ? 'Paxos & Konsensus Terdistribusi'
          : _currentPreset.title;
    }
    return 'Arahkan Kamera ke Slide Kuliah';
  }

  String get _displayCourse {
    if (_customCourseName != null && _customCourseName!.isNotEmpty) {
      return _customCourseName!;
    }
    if (_capturedImagePath != null || _uploadedDoc != null) {
      return '';
    }
    return _currentPreset.courseName;
  }

  Future<void> _toggleFlash() async {
    final nextState = !_flashOn;
    setState(() => _flashOn = nextState);
    if (_cameraController != null && _cameraReady) {
      try {
        await _cameraController!.setFlashMode(
          nextState ? FlashMode.torch : FlashMode.off,
        );
      } catch (_) {}
    }
  }

  /// Tombol Shutter Utama: Ambil foto langsung dari viewfinder live, atau fallback ke kamera sistem
  Future<void> _onShutterPressed() async {
    if (_isParsingInput || _isGenerating) return;

    if (_cameraController != null && _cameraReady) {
      try {
        setState(() => _isParsingInput = true);
        final XFile snapped = await _cameraController!.takePicture();
        await _processPickedImagePath(snapped.path);
        return;
      } catch (e) {
        debugPrint('Take picture fallback ke ImagePicker: $e');
        if (mounted) setState(() => _isParsingInput = false);
      }
    }

    await _pickImageFromSystem(ImageSource.camera);
  }

  Future<void> _pickImageFromSystem(ImageSource source) async {
    try {
      final XFile? file = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (file == null) return;
      if (mounted) setState(() => _isParsingInput = true);
      await _processPickedImagePath(file.path);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isParsingInput = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
              'Kamera tidak dapat diakses. Gunakan Galeri atau Upload File PPT/PDF!'),
          backgroundColor: StudySnapColors.primary,
        ),
      );
    }
  }

  /// Galeri: pilih beberapa foto sekaligus (maks. 10) untuk digabung jadi satu set belajar.
  /// [append] = tambah ke foto galeri yang sudah dipilih.
  Future<void> _pickPhotosFromGallery({bool append = false}) async {
    if (_isParsingInput || _isGenerating) return;

    const maxPhotos = GeminiStudyService.maxPhotosPerStudySet;
    final alreadyPicked =
        append && _hasGalleryPhotos ? _galleryPhotoPaths.length : 0;
    final remaining = maxPhotos - alreadyPicked;
    if (remaining <= 0) {
      _showPhotoLimitMessage();
      return;
    }

    try {
      final files = await _picker.pickMultiImage(
        imageQuality: 85,
        maxWidth: 1600,
        limit: remaining >= 2 ? remaining : null,
      );
      if (files.isEmpty) return;

      final overLimit = files.length > remaining;
      final chosen = overLimit ? files.take(remaining).toList() : files;

      if (mounted) setState(() => _isParsingInput = true);

      final savedPaths = <String>[];
      final ocrTexts = <String?>[];
      for (final file in chosen) {
        final savedPath =
            await StudySnapStorage.copyImageToPermanentDir(file.path);
        savedPaths.add(savedPath);
        ocrTexts.add(
            await SlideDocumentParser.recognizeTextFromImage(savedPath));
      }

      await _disposeCamera();

      if (!mounted) return;
      setState(() {
        if (alreadyPicked == 0) {
          _galleryPhotoPaths.clear();
          _galleryOcrTexts.clear();
          _customSlideTitle = null;
          _customCourseName = null;
        }
        _galleryPhotoPaths.addAll(savedPaths);
        _galleryOcrTexts.addAll(ocrTexts);
        _syncGalleryCover();
        _uploadedDoc = null;
        _customSlideText = null;
        _usingSampleMode = false;
        _isParsingInput = false;
      });

      if (overLimit) _showPhotoLimitMessage();
    } catch (e) {
      debugPrint('Gagal memilih foto galeri: $e');
      if (!mounted) return;
      setState(() => _isParsingInput = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
              'Galeri tidak dapat diakses. Coba lagi atau gunakan Upload File PPT/PDF!'),
          backgroundColor: StudySnapColors.primary,
        ),
      );
    }
  }

  void _showPhotoLimitMessage() {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
              'Maksimal ${GeminiStudyService.maxPhotosPerStudySet} foto per set belajar ya! Foto selebihnya tidak ikut dipilih.'),
          backgroundColor: StudySnapColors.warning,
        ),
      );
  }

  /// Foto galeri pertama menjadi sampul & sumber teks untuk alur 1 foto
  void _syncGalleryCover() {
    if (_galleryPhotoPaths.isEmpty) {
      _capturedImagePath = null;
      _ocrExtractedText = null;
    } else {
      _capturedImagePath = _galleryPhotoPaths.first;
      _ocrExtractedText = _galleryOcrTexts.first;
    }
  }

  void _clearGalleryPhotos() {
    _galleryPhotoPaths.clear();
    _galleryOcrTexts.clear();
  }

  void _removeGalleryPhoto(int index) {
    if (_isParsingInput || _isGenerating) return;
    if (index < 0 || index >= _galleryPhotoPaths.length) return;
    if (_galleryPhotoPaths.length == 1) {
      _resetToLiveCamera();
      return;
    }
    setState(() {
      _galleryPhotoPaths.removeAt(index);
      _galleryOcrTexts.removeAt(index);
      _syncGalleryCover();
    });
  }

  Future<void> _processPickedImagePath(String rawPath) async {
    final savedPath = await StudySnapStorage.copyImageToPermanentDir(rawPath);
    final ocrText = await SlideDocumentParser.recognizeTextFromImage(savedPath);

    await _disposeCamera();

    if (!mounted) return;
    setState(() {
      _clearGalleryPhotos();
      _capturedImagePath = savedPath;
      _ocrExtractedText = ocrText;
      _uploadedDoc = null;
      _customSlideTitle = null;
      _customSlideText = null;
      _customCourseName = null;
      _usingSampleMode = false;
      _isParsingInput = false;
    });
  }

  /// Fitur Upload File PPTX / PPT / PDF / Word DOCX / TXT langsung dari penyimpanan HP
  Future<void> _pickSlideDocumentFile() async {
    if (_isParsingInput || _isGenerating) return;

    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: 'Pilih File Materi (PPTX / PDF / Word DOCX / TXT)',
        type: FileType.custom,
        allowedExtensions: ['pptx', 'ppt', 'pdf', 'docx', 'doc', 'txt', 'md'],
      );
      if (picked == null) return;

      setState(() => _isParsingInput = true);
      final bytes = await picked.readAsBytes();
      final parsed = await SlideDocumentParser.parsePickedFile(
        fileName: picked.name,
        bytes: bytes,
      );

      await _disposeCamera();

      if (!mounted) return;
      setState(() {
        _clearGalleryPhotos();
        _uploadedDoc = parsed;
        _capturedImagePath = null;
        _ocrExtractedText = null;
        _customSlideTitle = null;
        _customSlideText = null;
        _customCourseName = null;
        _usingSampleMode = false;
        _isParsingInput = false;
      });
    } catch (e) {
      debugPrint('Error pick document: $e');
      if (mounted) {
        setState(() => _isParsingInput = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Gagal membaca file dokumen: $e'),
            backgroundColor: StudySnapColors.danger,
          ),
        );
      }
    }
  }

  void _resetToLiveCamera() {
    setState(() {
      _clearGalleryPhotos();
      _capturedImagePath = null;
      _ocrExtractedText = null;
      _uploadedDoc = null;
      _customSlideTitle = null;
      _customSlideText = null;
      _customCourseName = null;
      _usingSampleMode = false;
    });
    _initLiveCamera();
  }

  void _cyclePresetOrPaste() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) {
        final titleCtrl =
            TextEditingController(text: _customSlideTitle ?? '');
        final courseCtrl =
            TextEditingController(text: _customCourseName ?? '');
        final textCtrl = TextEditingController(
          text: _customSlideText ??
              _uploadedDoc?.extractedText ??
              (_isMultiPhoto
                  ? SlideDocumentParser.combinePhotoTexts(_galleryOcrTexts)
                      .extractedText
                  : null) ??
              _ocrExtractedText ??
              '',
        );
        final inset = MediaQuery.of(ctx).viewInsets.bottom;

        return Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 24 + inset),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Input Teks Slide / Contoh Materi',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: StudySnapColors.textDark,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Pilih contoh cepat untuk demo atau ubah teks/judul materi Anda.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: StudySnapColors.textMuted,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(_samplePresets.length, (i) {
                    final preset = _samplePresets[i];
                    final selected = _usingSampleMode &&
                        _presetIndex == i &&
                        _capturedImagePath == null &&
                        _uploadedDoc == null &&
                        _customSlideText == null;
                    return ChoiceChip(
                      label: Text(preset.title),
                      selected: selected,
                      selectedColor: StudySnapColors.primaryTint,
                      onSelected: (_) {
                        _disposeCamera();
                        setState(() {
                          _clearGalleryPhotos();
                          _presetIndex = i;
                          _usingSampleMode = true;
                          _capturedImagePath = null;
                          _ocrExtractedText = null;
                          _uploadedDoc = null;
                          _customSlideTitle = null;
                          _customSlideText = null;
                          _customCourseName = null;
                        });
                        Navigator.pop(ctx);
                      },
                    );
                  }),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: courseCtrl,
                  decoration: InputDecoration(
                    labelText: 'Nama Mata Kuliah (opsional)',
                    hintText: 'Contoh: Kecerdasan Buatan',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    labelText: 'Judul Topik Slide (opsional)',
                    hintText: 'Contoh: Algoritma A* Search',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: textCtrl,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: 'Isi Teks Slide / Catatan Kuliah',
                    hintText:
                        'Tempel poin materi kuliah di sini agar AI memprosesnya...',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      _disposeCamera();
                      setState(() {
                        _customCourseName = courseCtrl.text.trim().isEmpty
                            ? null
                            : courseCtrl.text.trim();
                        _customSlideTitle = titleCtrl.text.trim().isEmpty
                            ? null
                            : titleCtrl.text.trim();
                        _customSlideText = textCtrl.text.trim().isEmpty
                            ? null
                            : textCtrl.text.trim();
                        if (_customSlideText != null) {
                          _clearGalleryPhotos();
                          _uploadedDoc = null;
                          _capturedImagePath = null;
                          _usingSampleMode = false;
                        }
                      });
                      Navigator.pop(ctx);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: StudySnapColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Gunakan Materi Ini',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _generateQuizNow() async {
    if (_isGenerating || _isParsingInput) return;

    // Jika live camera menyala dan belum ada foto/file diambil, jepret dulu otomatis!
    if (_cameraController != null &&
        _cameraReady &&
        _capturedImagePath == null &&
        _uploadedDoc == null &&
        _customSlideText == null) {
      await _onShutterPressed();
      if (_capturedImagePath == null) return;
    }

    setState(() => _isGenerating = true);

    String? effectiveText;
    if (_customSlideText != null && _customSlideText!.isNotEmpty) {
      effectiveText = _customSlideText;
    } else if (_uploadedDoc != null) {
      effectiveText = _uploadedDoc!.extractedText;
    } else if (_capturedImagePath != null) {
      effectiveText = _ocrExtractedText;
    } else {
      effectiveText =
          '${_currentPreset.title}\n${_currentPreset.points.join('\n')}';
    }

    final result = _isMultiPhoto && _customSlideText == null
        // Beberapa foto galeri: setiap foto = 1 slide, digabung jadi satu set belajar
        ? await GeminiStudyService.generateStudySetFromPhotos(
            imagePaths: List.of(_galleryPhotoPaths),
            ocrTexts: List.of(_galleryOcrTexts),
            preferredCourseName:
                _displayCourse.isNotEmpty ? _displayCourse : null,
            slideTitleHint: _displayTitle,
          )
        : await GeminiStudyService.generateStudySetFromSlide(
            imagePath: _capturedImagePath,
            pdfBytes: _uploadedDoc?.pdfBytes,
            slideText: effectiveText,
            documentSections: _uploadedDoc?.sections,
            preferredCourseName:
                _displayCourse.isNotEmpty ? _displayCourse : null,
            slideTitleHint: _displayTitle,
            slideCountOverride: _uploadedDoc?.slideCount,
          );

    if (!mounted) return;
    setState(() => _isGenerating = false);

    final messenger = ScaffoldMessenger.of(context)..clearSnackBars();
    if (result.fallbackReason != null) {
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 88),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          duration: const Duration(milliseconds: 2200),
          content: const Text(
              '⚡ Offline Analyzer dipakai (API Gemini gagal — cek key/internet).'),
          backgroundColor: StudySnapColors.warning,
        ),
      );
    }

    widget.onStudySetGenerated(result.studySet);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: StudySnapColors.darkBg,
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isCompact = constraints.maxHeight < 680;
            final viewfinder = Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                width: double.infinity,
                height: isCompact ? 280 : null,
                decoration: BoxDecoration(
                  color: const Color(0xFF131D31),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    // 1. Live Camera / Captured Photo / Uploaded PPTX / Sample Slide
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 44, 14, 58),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: _buildViewfinderInterior(),
                        ),
                      ),
                    ),

                    // 2. Glowing Cyan Corner Brackets
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 40, 10, 54),
                        child: CustomPaint(
                          painter: _ScanBracketsPainter(
                            color: StudySnapColors.cyanGlow,
                          ),
                        ),
                      ),
                    ),

                    // 3. Animated Horizontal Scan Laser Line
                    AnimatedBuilder(
                      animation: _scanController,
                      builder: (context, _) {
                        return Positioned(
                          top: 58 + (_scanController.value * 140),
                          left: 14,
                          right: 14,
                          child: Container(
                            height: 2.5,
                            decoration: BoxDecoration(
                              color: StudySnapColors.cyanGlow,
                              boxShadow: [
                                BoxShadow(
                                  color: StudySnapColors.cyanGlow
                                      .withValues(alpha: 0.75),
                                  blurRadius: 10,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),

                    // 4. Top LIVE / DOCUMENT Badge + Reset Button
                    Positioned(
                      top: 10,
                      left: 14,
                      right: 14,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const SizedBox(width: 56),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.circle,
                                  size: 7,
                                  color: _cameraReady
                                      ? StudySnapColors.success
                                      : StudySnapColors.cyanGlow,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _uploadedDoc != null
                                      ? '${_uploadedDoc!.extension.toUpperCase()} FILE'
                                      : (_isMultiPhoto
                                          ? '${_galleryPhotoPaths.length} FOTO'
                                          : _capturedImagePath != null
                                          ? 'CAPTURED'
                                          : (_cameraReady ? 'LIVE' : 'DEMO')),
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.6,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_capturedImagePath != null ||
                              _uploadedDoc != null ||
                              _customSlideText != null)
                            InkWell(
                              onTap: _resetToLiveCamera,
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: const Text(
                                  'Reset',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: StudySnapColors.cyanGlow,
                                  ),
                                ),
                              ),
                            )
                          else
                            const SizedBox(width: 56),
                        ],
                      ),
                    ),

                    // 5. Glassmorphic AI Detection Pill inside bottom of viewfinder
                    Positioned(
                      bottom: 10,
                      left: 16,
                      right: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: StudySnapColors.darkTealSurface
                              .withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: StudySnapColors.cyanGlow
                                .withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.auto_awesome,
                              color: StudySnapColors.cyanGlow,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                _isParsingInput
                                    ? 'Memproses slide / dokumen...'
                                    : (_uploadedDoc != null
                                        ? '${_uploadedDoc!.slideCount} Slide Berhasil Diekstrak'
                                        : (_isMultiPhoto
                                            ? '${_galleryPhotoPaths.length} Foto • Digabung Jadi 1 Set Belajar'
                                            : _capturedImagePath != null
                                            ? 'Foto Slide Siap • Zero-OCR Aktif'
                                            : (_cameraReady
                                                ? 'Arahkan ke slide & ketuk tombol Jepret'
                                                : 'Slide Terdeteksi • 4 Poin Kunci Ditemukan'))),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );

            final contentChildren = [
              // Top Controls Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _DarkCircleBtn(
                      icon: Icons.close_rounded,
                      onTap: widget.onClose,
                    ),
                    const Text(
                      'Smart Camera',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    _DarkCircleBtn(
                      icon: _flashOn
                          ? Icons.flash_on_rounded
                          : Icons.bolt_rounded,
                      iconColor: _flashOn
                          ? const Color(0xFFFACC15)
                          : Colors.white,
                      onTap: _toggleFlash,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 6),
              const Text(
                'Kamera langsung, Galeri foto, atau File PPT/PDF/Word.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFFCBD5E1),
                ),
              ),
              const SizedBox(height: 10),

              if (isCompact) viewfinder else Expanded(child: viewfinder),

              // 4 Labeled Controls Row: Galeri | Jepret Shutter | File PPT/PDF | Teks
              Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: _LabeledCameraAction(
                        icon: Icons.photo_library_outlined,
                        label: 'Galeri',
                        onTap: _pickPhotosFromGallery,
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: _onShutterPressed,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 62,
                              height: 62,
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: StudySnapColors.primaryLight,
                                  width: 3,
                                ),
                              ),
                              child: Container(
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                ),
                                child: _isParsingInput
                                    ? const Padding(
                                        padding: EdgeInsets.all(14),
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.photo_camera_outlined,
                                        color: StudySnapColors.primary,
                                        size: 25,
                                      ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Jepret',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: _LabeledCameraAction(
                        icon: Icons.upload_file_rounded,
                        label: 'PPT/PDF/Word',
                        highlight: true,
                        onTap: _pickSlideDocumentFile,
                      ),
                    ),
                    Expanded(
                      child: _LabeledCameraAction(
                        icon: Icons.edit_note_rounded,
                        label: 'Teks/Contoh',
                        onTap: _cyclePresetOrPaste,
                      ),
                    ),
                  ],
                ),
              ),

              // Bottom White Sheet: Detection Result + Generate Button
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(22, 10, 22, 16),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: StudySnapColors.border,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(
                          _hasCapturedOrUploaded
                              ? Icons.check_rounded
                              : Icons.photo_camera_rounded,
                          size: 16,
                          color: _hasCapturedOrUploaded
                              ? StudySnapColors.successDark
                              : StudySnapColors.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _hasCapturedOrUploaded
                              ? 'SLIDE BERHASIL DIKENALI'
                              : 'SIAP MEMINDAI SLIDE',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: _hasCapturedOrUploaded
                                ? StudySnapColors.successDark
                                : StudySnapColors.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: StudySnapColors.textDark,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _cyclePresetOrPaste,
                          child: const Text(
                            'Edit',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_hasGalleryPhotos) _buildGalleryPhotoStrip(),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isGenerating ? null : _generateQuizNow,
                        icon: _isGenerating
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.bolt_rounded, size: 20),
                        label: Text(
                          _isGenerating
                              ? 'AI Sedang Menganalisis Materi...'
                              : 'Generate 5 Kuis Sekarang',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: StudySnapColors.primary,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor:
                              StudySnapColors.primary.withValues(alpha: 0.7),
                          disabledForegroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ];

            if (isCompact) {
              return SingleChildScrollView(
                child: Column(children: contentChildren),
              );
            }
            return Column(children: contentChildren);
          },
        ),
      ),
    );
  }

  /// Strip thumbnail foto galeri + jumlah + tombol hapus/tambah sebelum generate
  Widget _buildGalleryPhotoStrip() {
    const maxPhotos = GeminiStudyService.maxPhotosPerStudySet;
    final count = _galleryPhotoPaths.length;
    final canAddMore = count < maxPhotos;

    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            count > 1
                ? '$count dari $maxPhotos foto dipilih • jadi $count slide'
                : '1 foto dipilih • tambah hingga $maxPhotos foto',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: StudySnapColors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: count + (canAddMore ? 1 : 0),
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                if (i == count) {
                  return _AddGalleryPhotoTile(
                    onTap: () => _pickPhotosFromGallery(append: true),
                  );
                }
                return _GalleryPhotoThumb(
                  path: _galleryPhotoPaths[i],
                  number: i + 1,
                  onRemove: () => _removeGalleryPhoto(i),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildViewfinderInterior() {
    if (_capturedImagePath != null &&
        File(_capturedImagePath!).existsSync()) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Image.file(
            File(_capturedImagePath!),
            fit: BoxFit.cover,
          ),
          if (_ocrExtractedText != null && _ocrExtractedText!.isNotEmpty)
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _ocrExtractedText!.replaceAll('\n', ' '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Colors.white),
                ),
              ),
            ),
        ],
      );
    }

    if (_uploadedDoc != null) {
      return _UploadedDocumentPreviewCard(doc: _uploadedDoc!);
    }

    if (_isCameraInitializing) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: StudySnapColors.cyanGlow),
            SizedBox(height: 10),
            Text(
              'Menghubungkan Kamera HP...',
              style: TextStyle(fontSize: 12.5, color: Colors.white70),
            ),
          ],
        ),
      );
    }

    if (_cameraReady && _cameraController != null) {
      return FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: _cameraController!.value.previewSize?.height ?? 720,
          height: _cameraController!.value.previewSize?.width ?? 1280,
          child: CameraPreview(_cameraController!),
        ),
      );
    }

    // Fallback: preview contoh slide + catatan akses kamera
    return Stack(
      fit: StackFit.expand,
      children: [
        _SlidePreviewCard(
          preset: _currentPreset,
          customTitle: _customSlideTitle,
          customText: _customSlideText,
        ),
        if (_cameraStatusNote != null)
          Positioned(
            top: 8,
            left: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: StudySnapColors.darkBg.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _cameraStatusNote!,
                style: const TextStyle(fontSize: 10.5, color: Colors.white),
              ),
            ),
          ),
      ],
    );
  }
}

class _GalleryPhotoThumb extends StatelessWidget {
  final String path;
  final int number;
  final VoidCallback onRemove;

  const _GalleryPhotoThumb({
    required this.path,
    required this.number,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      height: 64,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(
                File(path),
                fit: BoxFit.cover,
                cacheWidth: 160,
                errorBuilder: (_, _, _) => Container(
                  color: StudySnapColors.primaryTint,
                  child: const Icon(
                    Icons.image_outlined,
                    color: StudySnapColors.primary,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 4,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: StudySnapColors.primary,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$number',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: Semantics(
              button: true,
              label: 'Hapus foto $number',
              child: InkWell(
                onTap: onRemove,
                customBorder: const CircleBorder(),
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 13,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddGalleryPhotoTile extends StatelessWidget {
  final VoidCallback onTap;

  const _AddGalleryPhotoTile({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          color: StudySnapColors.primaryTint,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: StudySnapColors.primarySoftBorder),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.add_photo_alternate_outlined,
              size: 20,
              color: StudySnapColors.primary,
            ),
            SizedBox(height: 2),
            Text(
              'Tambah',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: StudySnapColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UploadedDocumentPreviewCard extends StatelessWidget {
  final ParsedSlideDocument doc;

  const _UploadedDocumentPreviewCard({required this.doc});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          left: BorderSide(color: StudySnapColors.teal, width: 6),
        ),
      ),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: StudySnapColors.primaryTint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${doc.extension.toUpperCase()} • ${doc.slideCount} SLIDE',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: StudySnapColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      doc.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: StudySnapColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                doc.inferredTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: StudySnapColors.textDark,
                ),
              ),
              const SizedBox(height: 10),
              ...doc.previewPoints.take(4).map(
                    (pt) => Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 5),
                            child: Icon(Icons.circle,
                                size: 5, color: StudySnapColors.primary),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              pt,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: StudySnapColors.textBody,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SlidePreviewCard extends StatelessWidget {
  final _SampleSlidePreset preset;
  final String? customTitle;
  final String? customText;

  const _SlidePreviewCard({
    required this.preset,
    this.customTitle,
    this.customText,
  });

  @override
  Widget build(BuildContext context) {
    final points = customText != null
        ? customText!
            .split('\n')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .take(4)
            .toList()
        : preset.points;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          left: BorderSide(color: StudySnapColors.primary, width: 6),
        ),
      ),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                preset.header,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: StudySnapColors.primary,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                customTitle ?? preset.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: StudySnapColors.textDark,
                ),
              ),
              const SizedBox(height: 10),
              if (preset.title == 'Paxos Consensus' && customText == null) ...[
                Row(
                  children: [
                    _MiniFlowNode(label: 'Proposer', filled: false),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4),
                      child: Icon(Icons.arrow_forward_rounded,
                          size: 13, color: StudySnapColors.textMuted),
                    ),
                    _MiniFlowNode(label: 'Acceptors', filled: true),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4),
                      child: Icon(Icons.arrow_forward_rounded,
                          size: 13, color: StudySnapColors.textMuted),
                    ),
                    _MiniFlowNode(label: 'Learners', filled: false),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              ...points.take(3).map(
                    (p) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        p,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: StudySnapColors.textBody,
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniFlowNode extends StatelessWidget {
  final String label;
  final bool filled;

  const _MiniFlowNode({required this.label, required this.filled});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled ? StudySnapColors.primary : StudySnapColors.bgLight,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: filled ? Colors.white : StudySnapColors.textDark,
          ),
        ),
      ),
    );
  }
}

class _ScanBracketsPainter extends CustomPainter {
  final Color color;

  const _ScanBracketsPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const len = 26.0;
    const r = 10.0;

    final tl = Path()
      ..moveTo(0, len)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..lineTo(len, 0);
    canvas.drawPath(tl, paint);

    final tr = Path()
      ..moveTo(size.width - len, 0)
      ..lineTo(size.width - r, 0)
      ..quadraticBezierTo(size.width, 0, size.width, r)
      ..lineTo(size.width, len);
    canvas.drawPath(tr, paint);

    final bl = Path()
      ..moveTo(0, size.height - len)
      ..lineTo(0, size.height - r)
      ..quadraticBezierTo(0, size.height, r, size.height)
      ..lineTo(len, size.height);
    canvas.drawPath(bl, paint);

    final br = Path()
      ..moveTo(size.width - len, size.height)
      ..lineTo(size.width - r, size.height)
      ..quadraticBezierTo(
          size.width, size.height, size.width, size.height - r)
      ..lineTo(size.width, size.height - len);
    canvas.drawPath(br, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _DarkCircleBtn extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;

  const _DarkCircleBtn({
    required this.icon,
    this.iconColor = Colors.white,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: StudySnapColors.darkSurface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Icon(icon, color: iconColor, size: 20),
      ),
    );
  }
}

class _LabeledCameraAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool highlight;
  final VoidCallback onTap;

  const _LabeledCameraAction({
    required this.icon,
    required this.label,
    this.highlight = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: highlight
                  ? StudySnapColors.darkTealSurface
                  : StudySnapColors.darkSurface,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: highlight
                    ? StudySnapColors.cyanGlow.withValues(alpha: 0.5)
                    : Colors.white.withValues(alpha: 0.1),
              ),
            ),
            child: Icon(
              icon,
              color: highlight ? StudySnapColors.cyanGlow : Colors.white,
              size: 21,
            ),
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: highlight ? StudySnapColors.cyanGlow : Colors.white70,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
