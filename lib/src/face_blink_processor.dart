import 'dart:io';

import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:logging/logging.dart';

import 'blink_detector.dart';

/// Processes InputImage frames to detect faces and track blink events.
///
/// This processor combines ML Kit face detection with blink detection logic
/// to provide a complete pipeline from camera frames to blink events.
class FaceBlinkProcessor {
  final Logger _logger = Logger('blink_shot.FaceBlinkProcessor');
  final FaceDetector _faceDetector;
  final BlinkDetector _blinkDetector;
  final bool _enableAlignment;
  bool _isBusy = false;

  FaceBlinkProcessor({
    required BlinkDetector blinkDetector,
    bool enableAlignment = true,
  }) : _blinkDetector = blinkDetector,
       _enableAlignment = enableAlignment,
       _faceDetector = FaceDetector(
         options: FaceDetectorOptions(
           enableClassification: true,
           enableTracking: true,
           performanceMode: FaceDetectorMode.fast,
         ),
       );

  /// Process an InputImage frame to detect blinks and optional face alignment.
  ///
  /// Returns a [FaceBlinkResult] with blink detection and optional alignment info.
  Future<FaceBlinkResult> processFrame(InputImage inputImage) async {
    if (_isBusy) {
      return FaceBlinkResult(blinkDetected: false);
    }

    _isBusy = true;

    try {
      final faces = await _faceDetector.processImage(inputImage);

      if (faces.isEmpty) {
        _logger.fine('[FaceBlinkProcessor] No faces detected');
        return FaceBlinkResult(blinkDetected: false, faceDetected: false);
      }

      _logger.fine('[FaceBlinkProcessor] Detected ${faces.length} face(s)');

      final face = faces.first;
      _logger.fine(
        '[FaceBlinkProcessor] Eye probabilities - Left: ${face.leftEyeOpenProbability}, Right: ${face.rightEyeOpenProbability}',
      );

      _blinkDetector.add(
        face.leftEyeOpenProbability,
        face.rightEyeOpenProbability,
      );

      final blinkDetected = _blinkDetector.didBlink;
      _logger.fine('[FaceBlinkProcessor] Blink detected: $blinkDetected');

      if (!_enableAlignment) {
        return FaceBlinkResult(
          blinkDetected: blinkDetected,
          faceDetected: true,
          face: face,
        );
      }

      final meta = inputImage.metadata;
      if (meta == null) {
        _logger.fine('[FaceBlinkProcessor] InputImage metadata is null');
        return FaceBlinkResult(
          blinkDetected: blinkDetected,
          faceDetected: true,
          face: face,
        );
      }

      final alignmentResult = _checkAlignment(face, meta);
      _logger.fine(
        '[FaceBlinkProcessor] Face alignment - Centered: ${alignmentResult.isCentered}, Close: ${alignmentResult.isClose}, Angles OK: ${alignmentResult.isAligned}',
      );

      return FaceBlinkResult(
        blinkDetected: blinkDetected && alignmentResult.isAligned,
        faceDetected: true,
        face: face,
        alignmentResult: alignmentResult,
      );
    } catch (e) {
      _logger.severe('[FaceBlinkProcessor] Error processing frame: $e');
      return FaceBlinkResult(
        blinkDetected: false,
        error: true,
        errorMessage: e.toString(),
      );
    } finally {
      _isBusy = false;
    }
  }

  /// Check if face is properly aligned for capture.
  FaceAlignmentResult _checkAlignment(Face face, InputImageMetadata meta) {
    final frameW = meta.size.width;
    double centerX = face.boundingBox.center.dx;
    final faceWidth = face.boundingBox.width;

    if (Platform.isAndroid) {
      centerX = frameW - centerX;
      centerX -= frameW * 0.05; // Adjust for front camera mirroring
    }

    final isCentered = (centerX - frameW / 2).abs() < frameW * 0.20;
    final isClose = faceWidth > frameW * 0.18;
    final headY = face.headEulerAngleY?.abs() ?? 99;
    final headX = face.headEulerAngleX?.abs() ?? 99;
    final anglesOk = headY < 12 && headX < 12;

    return FaceAlignmentResult(
      isAligned: isCentered && isClose && anglesOk,
      isCentered: isCentered,
      isClose: isClose,
      headYaw: face.headEulerAngleY ?? 0,
      headPitch: face.headEulerAngleX ?? 0,
    );
  }

  /// Reset the blink detector.
  void reset() {
    _blinkDetector.reset();
  }

  /// Dispose resources.
  void dispose() {
    _faceDetector.close();
  }
}

/// Result of a single frame processing.
class FaceBlinkResult {
  final bool blinkDetected;
  final bool faceDetected;
  final Face? face;
  final FaceAlignmentResult? alignmentResult;
  final bool error;
  final String? errorMessage;

  FaceBlinkResult({
    required this.blinkDetected,
    this.faceDetected = true,
    this.face,
    this.alignmentResult,
    this.error = false,
    this.errorMessage,
  });
}

/// Result of face alignment checks.
class FaceAlignmentResult {
  final bool isAligned;
  final bool isCentered;
  final bool isClose;
  final double headYaw;
  final double headPitch;

  FaceAlignmentResult({
    required this.isAligned,
    required this.isCentered,
    required this.isClose,
    required this.headYaw,
    required this.headPitch,
  });
}
