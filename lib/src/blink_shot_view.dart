import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import 'blink_shot_controller.dart';

/// A plug-and-play camera preview with optional blink detection.
///
/// This widget can be embedded into any Flutter widget tree and provides a
/// ready-made camera experience similar to scanner widgets.
///
/// Use standalone (without a controller) for basic capture:
/// ```dart
/// BlinkShotView(
///   onCapture: (image) { /* handle image */ }
/// )
/// ```
///
/// Use with a controller for automatic blink detection and state management:
/// ```dart
/// final controller = BlinkShotController(
///   config: BlinkShotConfig(autoCapture: true),
/// );
/// BlinkShotView(controller: controller)
/// ```
class BlinkShotView extends StatefulWidget {
  /// Optional controller for managing state and blink detection.
  final BlinkShotController? controller;

  /// Called when a photo is successfully captured (standalone mode only).
  final ValueChanged<XFile>? onCapture;

  /// Called when camera initialization fails (standalone mode only).
  final ValueChanged<Object>? onError;

  /// Called when the camera has been initialized (standalone mode only).
  final VoidCallback? onInitialized;

  /// The lens direction used by the camera preview.
  final CameraLensDirection initialCameraLensDirection;

  /// The label shown on the capture button.
  final String captureButtonLabel;

  /// The instruction text shown above the preview.
  final String instructionText;

  const BlinkShotView({
    super.key,
    this.controller,
    this.onCapture,
    this.onError,
    this.onInitialized,
    this.initialCameraLensDirection = CameraLensDirection.front,
    this.captureButtonLabel = 'Capture',
    this.instructionText = 'Align your face in the frame and tap capture.',
  });

  @override
  State<BlinkShotView> createState() => _BlinkShotViewState();
}

class _BlinkShotViewState extends State<BlinkShotView> {
  CameraController? _localController;
  Future<void>? _initializeFuture;
  bool _isCapturing = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _initializeFuture = _initializeCamera();
    } else {
      _initializeFuture = widget.controller!.initialize();
      widget.controller!.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    if (widget.controller != null) {
      widget.controller!.removeListener(_onControllerChanged);
    } else {
      _localController?.dispose();
    }
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _initializeCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw StateError('No cameras available');
      }
      final camera = cameras.firstWhere(
        (camera) => camera.lensDirection == widget.initialCameraLensDirection,
        orElse: () => cameras.first,
      );
      _localController = CameraController(
        camera,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await _localController!.initialize();
      widget.onInitialized?.call();
    } catch (exception) {
      _errorMessage = exception.toString();
      widget.onError?.call(exception);
    }
  }

  Future<void> _capturePhoto() async {
    final controller = widget.controller?.cameraController ?? _localController;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }

    setState(() {
      _isCapturing = true;
    });

    try {
      final image = await controller.takePicture();
      if (widget.controller != null) {
        widget.controller!.capture();
      } else {
        widget.onCapture?.call(image);
      }
    } catch (exception) {
      widget.onError?.call(exception);
    } finally {
      if (mounted) {
        setState(() {
          _isCapturing = false;
        });
      }
    }
  }

  CameraController? _getActiveController() {
    return widget.controller?.cameraController ?? _localController;
  }

  String _getStatusText() {
    if (widget.controller != null) {
      switch (widget.controller!.state) {
        case BlinkShotState.initializing:
          return 'Initializing camera...';
        case BlinkShotState.ready:
          return widget.instructionText;
        case BlinkShotState.capturing:
          return 'Capturing...';
        case BlinkShotState.paused:
          return 'Paused';
        case BlinkShotState.error:
          return 'Error: ${widget.controller!.error}';
        case BlinkShotState.disposed:
          return 'Camera is disposed';
      }
    }
    return widget.instructionText;
  }

  bool _isReady() {
    if (widget.controller != null) {
      return widget.controller!.isReady;
    }
    return _localController != null && _localController!.value.isInitialized;
  }

  Widget _buildOverlay() {
    final isAligned = widget.controller?.isFaceAligned ?? false;
    final borderColor = isAligned
        ? Colors.green.withValues(alpha: 0.9)
        : Colors.white.withValues(alpha: 0.8);

    return Align(
      alignment: Alignment.center,
      child: Container(
        width: 240,
        height: 320,
        decoration: BoxDecoration(
          border: Border.all(color: borderColor, width: 2),
          borderRadius: BorderRadius.circular(18),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _initializeFuture,
      builder: (context, snapshot) {
        if (_errorMessage != null && widget.controller == null) {
          return Center(
            child: Text(
              'Camera error: $_errorMessage',
              style: const TextStyle(color: Colors.red),
              textAlign: TextAlign.center,
            ),
          );
        }

        if (widget.controller != null &&
            widget.controller!.state == BlinkShotState.error) {
          return Center(
            child: Text(
              'Camera error: ${widget.controller!.error}',
              style: const TextStyle(color: Colors.red),
              textAlign: TextAlign.center,
            ),
          );
        }

        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }

        final activeController = _getActiveController();
        if (activeController == null || !activeController.value.isInitialized) {
          return const Center(child: Text('No available camera'));
        }

        return AspectRatio(
          aspectRatio: activeController.value.previewSize?.aspectRatio ?? 1.0,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CameraPreview(activeController),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.25),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.25),
                    ],
                  ),
                ),
              ),
              if (widget.controller?.config.showDefaultOverlay ?? false)
                _buildOverlay(),
              if (widget.controller?.config.showDefaultStatusText ?? true)
                Positioned(
                  top: 16,
                  left: 16,
                  right: 16,
                  child: Text(
                    _getStatusText(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              Positioned(
                bottom: 16,
                left: 16,
                right: 16,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isCapturing ||
                        (widget.controller?.state == BlinkShotState.capturing))
                      const CircularProgressIndicator(color: Colors.white),
                    const SizedBox(height: 12),
                    if (widget.controller == null ||
                        !widget.controller!.config.autoCapture)
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _isReady() && !_isCapturing
                              ? _capturePhoto
                              : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: Text(widget.captureButtonLabel),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
