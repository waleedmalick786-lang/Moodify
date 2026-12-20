import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/text_styles.dart';
import '../../../core/widgets/moodify_background.dart';
import '../../../core/widgets/moodify_button.dart';
import '../models/emotion_result.dart';
import '../providers/emotion_provider.dart';

/// 05 Camera Screen — front-camera preview, capture, retry, and error handling.
class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  List<CameraDescription> _cameras = const [];
  CameraController? _controller;
  int _selectedCameraIndex = 0;
  bool _isInitializing = true;
  bool _flashEnabled = false;
  String? _cameraError;
  String? _capturedPath;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initCamera();
    });
  }

  Future<void> _initCamera() async {
    setState(() {
      _isInitializing = true;
      _cameraError = null;
    });

    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        setState(() {
          _cameraError = 'No camera detected on this device.';
          _isInitializing = false;
        });
        return;
      }

      final frontIdx = _cameras.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
      );
      _selectedCameraIndex = frontIdx >= 0 ? frontIdx : 0;
      await _startController(_cameras[_selectedCameraIndex]);
    } on CameraException catch (e) {
      setState(() {
        _cameraError = e.code == 'CameraAccessDenied'
            ? 'Camera permission was denied. Enable camera access in settings or choose your mood manually.'
            : (e.description ?? 'Unable to open camera.');
        _isInitializing = false;
      });
    } catch (e) {
      setState(() {
        _cameraError = 'Camera unavailable: $e';
        _isInitializing = false;
      });
    }
  }

  Future<void> _startController(CameraDescription description) async {
    final prev = _controller;
    final next = CameraController(
      description,
      ResolutionPreset.medium,
      enableAudio: false,
    );
    await prev?.dispose();
    await next.initialize();
    if (!mounted) {
      await next.dispose();
      return;
    }
    setState(() {
      _controller = next;
      _isInitializing = false;
    });
  }

  Future<void> _flipCamera() async {
    if (_cameras.length < 2) return;
    _selectedCameraIndex = (_selectedCameraIndex + 1) % _cameras.length;
    await _startController(_cameras[_selectedCameraIndex]);
  }

  Future<void> _toggleFlash() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    try {
      final next = !_flashEnabled;
      await ctrl.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      setState(() => _flashEnabled = next);
    } catch (_) {
      // Front cameras often lack flash; ignore gracefully.
    }
  }

  Future<void> _capturePhoto() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || ctrl.value.isTakingPicture) {
      return;
    }
    try {
      final file = await ctrl.takePicture();
      if (!mounted) return;
      setState(() => _capturedPath = file.path);
    } on CameraException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.description ?? 'Capture failed. Please retry.'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  void _retakePhoto() {
    final oldPath = _capturedPath;
    setState(() => _capturedPath = null);
    if (oldPath != null) {
      try {
        final f = File(oldPath);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
  }

  Future<void> _submitCapturedPhoto() async {
    final path = _capturedPath;
    if (path == null) return;
    final emotionProvider = context.read<EmotionProvider>();
    final ok = await emotionProvider.analyzeCapturedImage(path);
    if (!mounted) return;
    setState(() => _capturedPath = null);
    if (ok) {
      context.push('/emotion-result');
    } else if (emotionProvider.errorMessage != null) {
      _showModelOrDetectionDialog(emotionProvider.errorMessage!);
    }
  }

  void _showModelOrDetectionDialog(String message) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.backgroundSecondary,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Face Scan Notice', style: AppTextStyles.headingMedium),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text(
                    'Retake Photo',
                    style: TextStyle(color: AppColors.orangeLight),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(message, style: AppTextStyles.bodyMedium),
            const SizedBox(height: 16),
            Text('Or Pick Your Mood Manually:', style: AppTextStyles.labelBold),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: MoodCatalog.homeTiles.map((mood) {
                return ActionChip(
                  backgroundColor: AppColors.inputFill,
                  side: const BorderSide(color: AppColors.inputBorder),
                  avatar: Text(mood.emoji),
                  label: Text(mood.name, style: AppTextStyles.bodySmall),
                  onPressed: () {
                    Navigator.pop(ctx);
                    context.read<EmotionProvider>().selectManualMood(mood.name);
                    context.push('/emotion-result');
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final emotion = context.watch<EmotionProvider>();

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Live camera preview or error state
          if (_isInitializing)
            const MoodifyBackground(
              child: Center(
                child: CircularProgressIndicator(color: AppColors.orangeLight),
              ),
            )
          else if (_cameraError != null)
            MoodifyBackground(
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.videocam_off_rounded,
                        size: 64,
                        color: AppColors.secondaryText,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _cameraError!,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.bodyMedium,
                      ),
                      const SizedBox(height: 24),
                      MoodifyButton(
                        label: 'Retry Camera',
                        onPressed: _initCamera,
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () =>
                            _showModelOrDetectionDialog('Choose your current mood:'),
                        child: const Text(
                          'Select Mood Manually',
                          style: TextStyle(color: AppColors.orangeLight),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else if (_capturedPath != null)
            Image.file(File(_capturedPath!), fit: BoxFit.cover)
          else if (_controller != null && _controller!.value.isInitialized)
            FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: _controller!.value.previewSize?.height ?? 390,
                height: _controller!.value.previewSize?.width ?? 844,
                child: CameraPreview(_controller!),
              ),
            ),

          // Top & bottom gradient scrims
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 160,
            child: IgnorePointer(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x99000000), Colors.transparent],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            height: 240,
            child: IgnorePointer(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xD9000000)],
                  ),
                ),
              ),
            ),
          ),

          // Top controls
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 12,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _OverlayCircleButton(
                        icon: Icons.close_rounded,
                        onTap: () => context.pop(),
                      ),
                      _OverlayCircleButton(
                        icon: _flashEnabled
                            ? Icons.flash_on_rounded
                            : Icons.flash_off_rounded,
                        onTap: _toggleFlash,
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                // Face scan corner brackets + clear capture tips
                if (_cameraError == null && !_isInitializing) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x88000000),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Text(
                      'Center your face • Good lighting • Look straight',
                      style: AppTextStyles.bodySmall.copyWith(
                        color: Colors.white,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: 260,
                    height: 280,
                    child: CustomPaint(painter: _FaceScanFramePainter()),
                  ),
                ],
                const Spacer(),
                // Photo pill indicator
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryButtonGradient,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Text(
                    'Photo',
                    style: AppTextStyles.labelBold.copyWith(fontSize: 14),
                  ),
                ),
                const SizedBox(height: 24),
                // Bottom capture bar or Retake/Analyze preview controls
                if (_capturedPath != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: emotion.isAnalyzing ? null : _retakePhoto,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(54),
                              side: const BorderSide(color: Colors.white54),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                            ),
                            icon: const Icon(Icons.refresh_rounded,
                                color: Colors.white),
                            label: const Text('Retake',
                                style: TextStyle(color: Colors.white)),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: MoodifyButton(
                            label: 'Detect Mood',
                            isLoading: emotion.isAnalyzing,
                            onPressed: _submitCapturedPhoto,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(34, 0, 34, 28),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _OverlayCircleButton(
                          icon: Icons.mood_rounded,
                          size: 52,
                          borderRadius: 16,
                          onTap: () => _showModelOrDetectionDialog(
                            'Prefer to pick your mood directly?',
                          ),
                        ),
                        GestureDetector(
                          onTap: emotion.isAnalyzing ? null : _capturePhoto,
                          child: Container(
                            width: 82,
                            height: 82,
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 4),
                            ),
                            child: Container(
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white,
                              ),
                              child: emotion.isAnalyzing
                                  ? const Center(
                                      child: CircularProgressIndicator(
                                        color: AppColors.orangeLight,
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        ),
                        _OverlayCircleButton(
                          icon: Icons.cameraswitch_rounded,
                          size: 52,
                          onTap: _flipCamera,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OverlayCircleButton extends StatelessWidget {
  const _OverlayCircleButton({
    required this.icon,
    required this.onTap,
    this.size = 44,
    this.borderRadius,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final double? borderRadius;

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? size / 2;
    return Material(
      color: const Color(0x73000000),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(radius),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

class _FaceScanFramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 3.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const len = 36.0;
    const r = 14.0;

    canvas.drawPath(
      Path()
        ..moveTo(0, len)
        ..lineTo(0, r)
        ..quadraticBezierTo(0, 0, r, 0)
        ..lineTo(len, 0),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(size.width - len, 0)
        ..lineTo(size.width - r, 0)
        ..quadraticBezierTo(size.width, 0, size.width, r)
        ..lineTo(size.width, len),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height - len)
        ..lineTo(0, size.height - r)
        ..quadraticBezierTo(0, size.height, r, size.height)
        ..lineTo(len, size.height),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(size.width - len, size.height)
        ..lineTo(size.width - r, size.height)
        ..quadraticBezierTo(
          size.width,
          size.height,
          size.width,
          size.height - r,
        )
        ..lineTo(size.width, size.height - len),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
