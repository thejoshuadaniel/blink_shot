import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_commons/google_mlkit_commons.dart';
import 'package:logging/logging.dart';

import 'blink_detector.dart';
import 'face_blink_processor.dart';

/// Configuration for Blink Shot behavior.
class BlinkShotConfig {
  /// Eye-open probability threshold for "open" state.
  final double openThreshold;

  /// Eye-open probability threshold for "closed" state.
  final double closedThreshold;

  /// History length for blink detection.
  final int historyLength;

  /// Whether to auto-capture on blink detection.
  final bool autoCapture;

  /// Camera lens direction to prefer.
  final CameraLensDirection cameraLensDirection;

  /// Whether to show the default overlay (face alignment border).
  final bool showDefaultOverlay;

  /// Whether to show the default status text above the preview.
  final bool showDefaultStatusText;

  const BlinkShotConfig({
    this.openThreshold = 0.7,
    this.closedThreshold = 0.25,
    this.historyLength = 8,
    this.autoCapture = true,
    this.cameraLensDirection = CameraLensDirection.front,
    this.showDefaultOverlay = true,
    this.showDefaultStatusText = true,
  });
}

/// State of the Blink Shot controller.
enum BlinkShotState {
  /// Controller is initializing.
  initializing,

  /// Controller is ready.
  ready,

  /// Camera is capturing a frame.
  capturing,

  /// Capture and detection are temporarily paused.
  paused,

  /// An error occurred.
  error,

  /// Controller is disposed.
  disposed,
}

/// Callback when a photo is captured.
typedef OnCapture = void Function(XFile file);

/// Callback when an error occurs.
typedef OnError = void Function(Object error);

/// Callback when state changes.
typedef OnStateChanged = void Function(BlinkShotState state);

/// Controller for managing Blink Shot capture flow.
///
/// Manages camera lifecycle, blink detection, and auto-capture logic.
class BlinkShotController extends ChangeNotifier {
  final BlinkShotConfig config;
  final OnCapture? onCapture;
  final OnError? onError;
  final OnStateChanged? onStateChanged;

  final Logger _logger = Logger('blink_shot.BlinkShotController');

  CameraController? _cameraController;
  late BlinkDetector _blinkDetector;
  late FaceBlinkProcessor _faceBlinkProcessor;
  bool _isProcessing = false;
  Future<void>? _initializationFuture;
  bool _isFaceAligned = false;

  BlinkShotState _state = BlinkShotState.initializing;
  Object? _errorObject;
  bool _isDisposed = false;

  BlinkShotController({
    required this.config,
    this.onCapture,
    this.onError,
    this.onStateChanged,
  }) {
    _blinkDetector = BlinkDetector(
      historyLength: config.historyLength,
      openThreshold: config.openThreshold,
      closedThreshold: config.closedThreshold,
    );
    _faceBlinkProcessor = FaceBlinkProcessor(
      blinkDetector: _blinkDetector,
      enableAlignment: true,
    );
  }

  /// Current state of the controller.
  BlinkShotState get state => _state;

  /// The underlying camera controller, if initialized.
  CameraController? get cameraController => _cameraController;

  /// Whether the controller is ready to capture.
  bool get isReady =>
      _state == BlinkShotState.ready &&
      _cameraController?.value.isInitialized == true;

  /// Error message, if any.
  Object? get error => _errorObject;

  /// Whether the detected face is aligned properly.
  bool get isFaceAligned => _isFaceAligned;

  /// Whether the controller is currently paused.
  bool get isPaused => _state == BlinkShotState.paused;

  /// Initialize the camera and prepare for capture.
  Future<void> initialize() {
    if (_isDisposed) {
      final error = StateError('Controller is disposed');
      _setError(error);
      return Future.error(error);
    }

    if (_initializationFuture != null) {
      return _initializationFuture!;
    }

    if (_cameraController?.value.isInitialized == true) {
      return Future.value();
    }

    _initializationFuture = _initializeCamera();
    return _initializationFuture!;
  }

  Future<void> _initializeCamera() async {
    try {
      _setState(BlinkShotState.initializing);
      _logger.fine('[BlinkShotController] Starting initialization...');

      final cameras = await availableCameras();
      _logger.fine('[BlinkShotController] Found ${cameras.length} cameras');

      if (cameras.isEmpty) {
        throw StateError('No cameras available on this device');
      }

      final camera = cameras.firstWhere(
        (c) => c.lensDirection == config.cameraLensDirection,
        orElse: () => cameras.first,
      );

      _logger.fine(
        '[BlinkShotController] Selected camera: ${camera.name}, direction: ${camera.lensDirection}',
      );

      _cameraController = CameraController(
        camera,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );

      _logger.fine(
        '[BlinkShotController] Camera settings: resolution=medium, format=${Platform.isAndroid ? 'nv21' : 'bgra8888'}',
      );

      _logger.fine(
        '[BlinkShotController] CameraController created, initializing...',
      );

      await _cameraController!.initialize().timeout(
        const Duration(seconds: 20),
        onTimeout: () => throw TimeoutException(
          'Camera initialization timeout after 20 seconds',
        ),
      );

      _logger.fine('[BlinkShotController] Camera initialized successfully');

      // Start processing image stream
      _logger.fine('[BlinkShotController] Starting image stream...');
      _cameraController!.startImageStream(_processImageFrame);

      _logger.fine('[BlinkShotController] Image stream started');

      _setState(BlinkShotState.ready);
      notifyListeners();
      _logger.fine('[BlinkShotController] Initialization complete - READY');
    } catch (e) {
      _logger.severe('[BlinkShotController] Initialization error: $e');
      _initializationFuture = null;
      _setError(e);
      rethrow;
    }
  }

  /// Process each camera frame for face and blink detection.
  void _processImageFrame(CameraImage image) {
    if (_isProcessing ||
        _state != BlinkShotState.ready ||
        _cameraController == null) {
      return;
    }

    _isProcessing = true;
    _processImageFrameAsync(image);
  }

  Future<void> _processImageFrameAsync(CameraImage image) async {
    try {
      final inputImage = _inputImageFromCameraImage(image);
      if (inputImage == null) {
        _logger.warning(
          '[BlinkShotController] InputImage conversion returned null',
        );
        return;
      }

      final result = await _faceBlinkProcessor.processFrame(inputImage);

      if (result.faceDetected) {
        _logger.fine(
          '[BlinkShotController] Face detected - Blink: ${result.blinkDetected}, Aligned: ${result.alignmentResult?.isAligned}',
        );
        _isFaceAligned = result.alignmentResult?.isAligned ?? false;
      } else {
        _isFaceAligned = false;
      }

      if (result.blinkDetected && !_isDisposed && config.autoCapture) {
        _logger.fine(
          '[BlinkShotController] Blink detected! Triggering auto-capture...',
        );
        await _triggerCapture();
      }

      if (!_isDisposed) {
        notifyListeners();
      }
    } catch (e) {
      _logger.severe('[BlinkShotController] Frame processing error: $e');
      if (!_isDisposed) {
        _setError(e);
      }
    } finally {
      _isProcessing = false;
    }
  }

  /// Convert CameraImage to InputImage for ML Kit.
  InputImage? _inputImageFromCameraImage(CameraImage image) {
    if (_cameraController == null) return null;

    final sensorOrientation = _cameraController!.description.sensorOrientation;

    InputImageRotation? rotation;
    if (Platform.isIOS) {
      rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
    } else if (Platform.isAndroid) {
      final orientations = {
        DeviceOrientation.portraitUp: 0,
        DeviceOrientation.portraitDown: 180,
        DeviceOrientation.landscapeLeft: 90,
        DeviceOrientation.landscapeRight: 270,
      };

      var rotationCompensation =
          orientations[_cameraController!.value.deviceOrientation];
      if (rotationCompensation == null) return null;

      if (_cameraController!.description.lensDirection ==
          CameraLensDirection.front) {
        rotationCompensation = (sensorOrientation + rotationCompensation) % 360;
      } else {
        rotationCompensation =
            (sensorOrientation - rotationCompensation + 360) % 360;
      }
      rotation = InputImageRotationValue.fromRawValue(rotationCompensation);
    }

    if (rotation == null) {
      _logger.warning(
        '[BlinkShotController] Rotation is null - cannot process frame',
      );
      return null;
    }

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) {
      _logger.warning(
        '[BlinkShotController] Format is null - got raw: ${image.format.raw}',
      );
      return null;
    }

    if (Platform.isAndroid && format != InputImageFormat.nv21) {
      _logger.warning(
        '[BlinkShotController] [Android] Expected nv21 but got: ${format.name}',
      );
      return null;
    }

    if (Platform.isIOS && format != InputImageFormat.bgra8888) {
      _logger.warning(
        '[BlinkShotController] [iOS] Expected bgra8888 but got: ${format.name}',
      );
      return null;
    }

    if (image.planes.length != 1) {
      _logger.warning(
        '[BlinkShotController] Expected 1 plane but got ${image.planes.length}',
      );
      return null;
    }
    final plane = image.planes.first;

    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  /// Process eye-open probabilities for blink detection.
  ///
  /// Call this from your face/eye detection pipeline to feed data
  /// into the blink detector. If autoCapture is enabled, this may
  /// trigger a capture automatically.
  void updateEyeProbabilities(double? leftEye, double? rightEye) {
    if (_state == BlinkShotState.disposed || !isReady) return;

    _blinkDetector.add(leftEye, rightEye);

    if (config.autoCapture && _blinkDetector.didBlink) {
      _triggerCapture();
    }

    notifyListeners();
  }

  /// Manually trigger a photo capture.
  Future<void> capture() async {
    if (!isReady) {
      _setError(StateError('Camera not ready'));
      return;
    }

    await _triggerCapture();
  }

  /// Pause camera preview and detection.
  Future<void> pause() async {
    if (_isDisposed) {
      final error = StateError('Controller is disposed');
      _setError(error);
      return Future.error(error);
    }

    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return;
    }

    try {
      if (_cameraController!.value.isStreamingImages) {
        await _cameraController!.stopImageStream();
      }

      await _cameraController!.pausePreview();
      _isFaceAligned = false;
      _setState(BlinkShotState.paused);
      notifyListeners();
    } catch (e) {
      _setError(e);
      rethrow;
    }
  }

  /// Resume camera preview and detection after a pause.
  Future<void> resume() async {
    if (_isDisposed) {
      final error = StateError('Controller is disposed');
      _setError(error);
      return Future.error(error);
    }

    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      await initialize();
      return;
    }

    if (_state != BlinkShotState.paused) {
      return;
    }

    try {
      await _cameraController!.resumePreview();
      if (!_cameraController!.value.isStreamingImages) {
        _cameraController!.startImageStream(_processImageFrame);
      }
      _setState(BlinkShotState.ready);
      notifyListeners();
    } catch (e) {
      _setError(e);
      rethrow;
    }
  }

  Future<void> _triggerCapture() async {
    if (_state == BlinkShotState.capturing) {
      _logger.fine('[BlinkShotController] Already capturing, skipping...');
      return;
    }

    try {
      _setState(BlinkShotState.capturing);
      _logger.fine('[BlinkShotController] Capturing photo...');

      final file = await _cameraController!.takePicture();
      _logger.fine('[BlinkShotController] Photo captured: ${file.path}');

      _blinkDetector.reset();
      onCapture?.call(file);
      _setState(BlinkShotState.ready);

      _logger.fine('[BlinkShotController] Capture complete');
    } catch (e) {
      _logger.severe('[BlinkShotController] Capture error: $e');
      _setError(e);
    } finally {
      notifyListeners();
    }
  }

  /// Reset the blink detector state.
  void resetBlinkDetector() {
    _blinkDetector.reset();
  }

  void _setState(BlinkShotState newState) {
    if (_state != newState) {
      _logger.fine('[BlinkShotController] State changed: $_state → $newState');
      _state = newState;
      onStateChanged?.call(_state);
    }
  }

  void _setError(Object error) {
    _logger.severe('[BlinkShotController] ERROR: $error');
    _errorObject = error;
    _setState(BlinkShotState.error);
    onError?.call(error);
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _logger.fine('[BlinkShotController] Dispose called');
    try {
      if (_cameraController?.value.isStreamingImages ?? false) {
        _cameraController?.stopImageStream();
      }
      _faceBlinkProcessor.dispose();
      _cameraController?.dispose();
    } catch (e) {
      _logger.warning('[BlinkShotController] Error during dispose: $e');
    }
    _initializationFuture = null;
    _isDisposed = true;
    _setState(BlinkShotState.disposed);
    super.dispose();
  }
}
