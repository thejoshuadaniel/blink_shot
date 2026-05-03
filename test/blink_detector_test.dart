import 'package:blink_shot/blink_shot.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BlinkDetector', () {
    test('does not report blink before enough history', () {
      final detector = BlinkDetector(historyLength: 4);

      detector.add(0.1, 0.1);
      detector.add(0.1, 0.1);
      detector.add(0.8, 0.8);

      expect(detector.didBlink, isFalse);
    });

    test('detects a blink after closed then open', () {
      final detector = BlinkDetector(historyLength: 4, openThreshold: 0.7, closedThreshold: 0.25);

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
      final detector = BlinkDetector(historyLength: 4, openThreshold: 0.7, closedThreshold: 0.25);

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
