import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import 'blink_shot_controller.dart';

/// A camera preview widget with blink detection and auto-capture.
///
/// This widget provides a ready-made camera experience with advanced features
/// like face alignment detection and automatic photo capture on blink.
///
/// Use with a controller for state management and blink detection:
/// ```dart
/// final controller = BlinkShotController(
///   config: BlinkShotConfig(autoCapture: true),
///   onCapture: (file) { /* handle capture */ },
/// );
/// BlinkShotView(controller: controller)
/// ```
class BlinkShotView extends StatefulWidget {
  /// Controller for managing state and blink detection.
  final BlinkShotController controller;

  /// The label shown on the capture button.
  final String captureButtonLabel;

  /// The instruction text shown above the preview.
  final String instructionText;

  const BlinkShotView({
    super.key,
    required this.controller,
    this.captureButtonLabel = 'Capture',
    this.instructionText = 'Align your face in the frame and tap capture.',
  });

  @override
  State<BlinkShotView> createState() => _BlinkShotViewState();
}

class _BlinkShotViewState extends State<BlinkShotView> {
  Future<void>? _initializeFuture;

  @override
  void initState() {
    super.initState();
    _initializeFuture = widget.controller.initialize();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  CameraController? _getActiveController() {
    return widget.controller.cameraController;
  }

  String _getStatusText() {
    switch (widget.controller.state) {
      case BlinkShotState.initializing:
        return 'Initializing camera...';
      case BlinkShotState.ready:
        return widget.instructionText;
      case BlinkShotState.capturing:
        return 'Capturing...';
      case BlinkShotState.paused:
        return 'Paused';
      case BlinkShotState.error:
        return 'Error: ${widget.controller.error}';
      case BlinkShotState.disposed:
        return 'Camera is disposed';
    }
  }

  bool _isReady() {
    return widget.controller.isReady;
  }

  Widget _buildOverlay() {
    final isAligned = widget.controller.isFaceAligned;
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
        if (widget.controller.state == BlinkShotState.error) {
          return Center(
            child: Text(
              'Camera error: ${widget.controller.error}',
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
              if (widget.controller.config.showDefaultOverlay) _buildOverlay(),
              if (widget.controller.config.showDefaultStatusText)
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
                    if (widget.controller.state == BlinkShotState.capturing)
                      const CircularProgressIndicator(color: Colors.white),
                    const SizedBox(height: 12),
                    if (!widget.controller.config.autoCapture)
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _isReady() ? () => widget.controller.capture() : null,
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
