import 'package:camera/camera.dart';
import 'package:blink_shot/blink_shot.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('BlinkShotController', () {
    late BlinkShotController controller;

    setUp(() {
      controller = BlinkShotController(
        config: const BlinkShotConfig(
          openThreshold: 0.7,
          closedThreshold: 0.25,
          historyLength: 8,
          autoCapture: false,
        ),
      );
    });

    tearDown(() {
      controller.dispose();
    });

    test('initializes in correct state', () {
      expect(controller.state, equals(BlinkShotState.initializing));
      expect(controller.isReady, isFalse);
      expect(controller.error, isNull);
    });

    test('stores config correctly', () {
      expect(controller.config.openThreshold, equals(0.7));
      expect(controller.config.closedThreshold, equals(0.25));
      expect(controller.config.historyLength, equals(8));
      expect(controller.config.autoCapture, isFalse);
    });

    test('tracks blink detection with autoCapture disabled', () {
      final capturedImages = <void>[];
      controller = BlinkShotController(
        config: const BlinkShotConfig(autoCapture: false),
        onCapture: (_) => capturedImages.add(null),
      );

      controller.updateEyeProbabilities(0.1, 0.1);
      controller.updateEyeProbabilities(0.1, 0.1);
      controller.updateEyeProbabilities(0.1, 0.1);
      controller.updateEyeProbabilities(0.1, 0.1);
      controller.updateEyeProbabilities(0.9, 0.9);
      controller.updateEyeProbabilities(0.9, 0.9);
      controller.updateEyeProbabilities(0.9, 0.9);
      controller.updateEyeProbabilities(0.9, 0.9);

      expect(
        capturedImages.length,
        equals(0),
        reason: 'No auto-capture without camera',
      );
    });

    test('resets blink detector on demand', () {
      controller.resetBlinkDetector();
      controller.updateEyeProbabilities(0.5, 0.5);
      expect(controller.cameraController, isNull);
    });

    test('can be disposed without errors', () {
      final disposed = BlinkShotController(
        config: const BlinkShotConfig(autoCapture: false),
      );
      disposed.dispose();
      expect(disposed.state, equals(BlinkShotState.disposed));
    });
  });

  group('BlinkShotConfig', () {
    test('creates config with defaults', () {
      final config = const BlinkShotConfig();
      expect(config.openThreshold, equals(0.7));
      expect(config.closedThreshold, equals(0.25));
      expect(config.historyLength, equals(8));
      expect(config.autoCapture, isTrue);
      expect(config.cameraLensDirection, equals(CameraLensDirection.front));
      expect(config.showDefaultOverlay, isTrue);
      expect(config.showDefaultStatusText, isTrue);
    });

    test('creates config with custom values', () {
      final config = BlinkShotConfig(
        openThreshold: 0.8,
        closedThreshold: 0.2,
        historyLength: 10,
        autoCapture: true,
        cameraLensDirection: CameraLensDirection.back,
        showDefaultOverlay: false,
        showDefaultStatusText: false,
      );
      expect(config.openThreshold, equals(0.8));
      expect(config.closedThreshold, equals(0.2));
      expect(config.historyLength, equals(10));
      expect(config.autoCapture, isTrue);
      expect(config.cameraLensDirection, equals(CameraLensDirection.back));
      expect(config.showDefaultOverlay, isFalse);
      expect(config.showDefaultStatusText, isFalse);
    });
  });

  group('BlinkDetector', () {
    test('does not report blink before enough history', () {
      final detector = BlinkDetector(historyLength: 4);

      detector.add(0.1, 0.1);
      detector.add(0.1, 0.1);
      detector.add(0.8, 0.8);

      expect(detector.didBlink, isFalse);
    });

    test('detects a blink after closed then open', () {
      final detector = BlinkDetector(
        historyLength: 4,
        openThreshold: 0.7,
        closedThreshold: 0.25,
      );

      detector.add(0.1, 0.1);
      detector.add(0.1, 0.1);
      detector.add(0.1, 0.1);
      detector.add(0.1, 0.1);
      expect(detector.didBlink, isFalse);

      detector.add(0.9, 0.9);
      detector.add(0.9, 0.9);
      detector.add(0.9, 0.9);
      detector.add(0.9, 0.9);

      expect(detector.didBlink, isTrue);
    });

    test('does not repeat blink after reset until closed again', () {
      final detector = BlinkDetector(
        historyLength: 4,
        openThreshold: 0.7,
        closedThreshold: 0.25,
      );

      detector.add(0.1, 0.1);
      detector.add(0.1, 0.1);
      detector.add(0.1, 0.1);
      detector.add(0.1, 0.1);
      detector.add(0.9, 0.9);
      detector.add(0.9, 0.9);
      detector.add(0.9, 0.9);
      detector.add(0.9, 0.9);

      expect(detector.didBlink, isTrue);
      detector.reset();

      detector.add(0.9, 0.9);
      detector.add(0.9, 0.9);
      detector.add(0.9, 0.9);
      detector.add(0.9, 0.9);

      expect(detector.didBlink, isFalse);
    });
  });
}
