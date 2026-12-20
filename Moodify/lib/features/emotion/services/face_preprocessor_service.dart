import 'dart:io';
import 'dart:math' as math;

import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;

import '../../../core/errors/app_exception.dart';

/// Validates that an image contains a single clearly visible, well-lit face,
/// fixes orientation, and crops squarely to 224x224 for ViT expression inference.
class FacePreprocessorService {
  Future<String> prepareFaceCrop(String rawImagePath) async {
    final detector = FaceDetector(
      options: FaceDetectorOptions(
        performanceMode: FaceDetectorMode.accurate,
        minFaceSize: 0.15,
      ),
    );

    final List<Face> faces;
    try {
      final inputImage = InputImage.fromFilePath(rawImagePath);
      faces = await detector.processImage(inputImage);
    } finally {
      await detector.close();
    }

    if (faces.isEmpty) {
      throw AppException(
        'No face detected. Keep your face clearly inside the frame in good lighting and try again.',
      );
    }

    if (faces.length > 1) {
      throw AppException(
        'Multiple faces detected. Keep only your face inside the frame for accurate mood detection.',
      );
    }

    final bytes = await File(rawImagePath).readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw AppException('Could not read captured image. Please retake photo.');
    }

    final upright = img.bakeOrientation(decoded);
    final box = faces.first.boundingBox;
    if (box.width < 48 || box.height < 48) {
      throw AppException(
        'Your face appears too small or far away. Move slightly closer to the camera and try again.',
      );
    }

    final padX = box.width * 0.22;
    final padY = box.height * 0.22;
    final left = math.max(0.0, box.left - padX);
    final top = math.max(0.0, box.top - padY);
    final right = math.min(upright.width.toDouble(), box.right + padX);
    final bottom = math.min(upright.height.toDouble(), box.bottom + padY);

    final cropW = (right - left).round();
    final cropH = (bottom - top).round();
    final maxSide = math.min(upright.width, upright.height);
    final side = math.max(cropW, cropH).clamp(48, maxSide);
    final centerX = ((left + right) / 2).round();
    final centerY = ((top + bottom) / 2).round();
    final sqX = (centerX - side ~/ 2).clamp(0, upright.width - side);
    final sqY = (centerY - side ~/ 2).clamp(0, upright.height - side);

    final cropped = img.copyCrop(
      upright,
      x: sqX,
      y: sqY,
      width: side,
      height: side,
    );

    // Check lighting level across sampled crop pixels.
    var sumLuma = 0.0;
    var count = 0;
    final stepX = math.max(1, cropped.width ~/ 32);
    final stepY = math.max(1, cropped.height ~/ 32);
    for (var py = 0; py < cropped.height; py += stepY) {
      for (var px = 0; px < cropped.width; px += stepX) {
        final pixel = cropped.getPixel(px, py);
        sumLuma += 0.299 * pixel.r + 0.587 * pixel.g + 0.114 * pixel.b;
        count++;
      }
    }
    final meanLuma = count > 0 ? sumLuma / count : 128.0;
    if (meanLuma < 36) {
      throw AppException(
        'Lighting is too dark for accurate emotion detection. Move toward a light source and try again.',
      );
    }
    if (meanLuma > 246) {
      throw AppException(
        'Face is overexposed by harsh light or glare. Adjust lighting and try again.',
      );
    }

    final resized = img.copyResize(
      cropped,
      width: 224,
      height: 224,
      interpolation: img.Interpolation.linear,
    );
    final outPath = '${rawImagePath}_face224.jpg';
    await File(outPath).writeAsBytes(img.encodeJpg(resized, quality: 92));
    return outPath;
  }
}
