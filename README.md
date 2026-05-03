# blink_shot

A Flutter package providing blink detection logic and a plug-and-play camera widget for Blink Shot photo flows.

## Features

- `BlinkDetector` — detects blink cycles based on eye-open probability history
- `BlinkShotView` — ready-to-use camera widget with blink detection
- `BlinkShotController` — manage camera state and blink detection with fine-grained control
- Automatic capture on blink detection
- Customizable thresholds and capture behavior
- Cross-platform support (Android/iOS)

## Getting started

```dart
import 'package:blink_shot/blink_shot.dart';

final detector = BlinkDetector();

detector.add(leftEyeProbability, rightEyeProbability);
if (detector.didBlink) {
  // Trigger photo capture
  detector.reset();
}
```

## Usage

### 1. Simple camera capture (standalone)

Embed the camera widget without state management:

```dart
BlinkShotView(
  onCapture: (image) {
    print('Captured: ${image.path}');
  },
)
```

### 2. Advanced usage with controller (recommended)

Use the controller for state management and automatic blink detection:

```dart
final controller = BlinkShotController(
  config: const BlinkShotConfig(autoCapture: false),
  onCapture: (file) => print('Photo: ${file.path}'),
);

await controller.initialize();

ListenableBuilder(
  listenable: controller,
  builder: (context, _) {
    return BlinkShotView(controller: controller);
  },
);

controller.dispose();
```

### 3. Automatic capture on blink

Enable auto-capture to trigger on blink detection:

```dart
final controller = BlinkShotController(
  config: const BlinkShotConfig(autoCapture: true),
);
```

### 4. Direct detector usage

For advanced integrations with custom face/eye detection:

```dart
final detector = BlinkDetector(
  historyLength: 8,
  openThreshold: 0.7,
  closedThreshold: 0.25,
);

void onFrame(double leftScore, double rightScore) {
  detector.add(leftScore, rightScore);
  if (detector.didBlink) {
    capturePhoto();
    detector.reset();
  }
}
```

## Configuration

`BlinkShotConfig` options:

- `openThreshold` (default 0.7) — eyes-open probability threshold
- `closedThreshold` (default 0.25) — eyes-closed probability threshold
- `historyLength` (default 8) — frames tracked for blink detection
- `autoCapture` (default false) — auto-capture on blink
- `cameraLensDirection` (default front) — camera lens to use

## State management

Controller states via `onStateChanged` callback:

- `initializing` — camera loading
- `ready` — ready to capture
- `capturing` — taking photo
- `error` — error occurred
- `disposed` — controller disposed

## Publishing

This package is ready for `flutter pub publish` once the repository fields have been updated and a valid example app is added.

## License

MIT License. See LICENSE for details.
