class BlinkDetector {
  final int historyLength;
  final double openThreshold;
  final double closedThreshold;

  final List<double> _leftHistory = [];
  final List<double> _rightHistory = [];

  bool _seenClosed = false;

  BlinkDetector({
    this.historyLength = 8,
    this.openThreshold = 0.7,
    this.closedThreshold = 0.25,
  });

  /// Add a new pair of eye open probabilities (0.0..1.0).
  void add(double? leftEye, double? rightEye) {
    if (leftEye != null) {
      _leftHistory.add(leftEye);
      if (_leftHistory.length > historyLength) {
        _leftHistory.removeAt(0);
      }
    }
    if (rightEye != null) {
      _rightHistory.add(rightEye);
      if (_rightHistory.length > historyLength) {
        _rightHistory.removeAt(0);
      }
    }

    if (_leftHistory.length >= historyLength && _rightHistory.length >= historyLength) {
      final avgL = _leftHistory.reduce((a, b) => a + b) / _leftHistory.length;
      final avgR = _rightHistory.reduce((a, b) => a + b) / _rightHistory.length;
      if (avgL < closedThreshold && avgR < closedThreshold) {
        _seenClosed = true;
      }
    }
  }

  /// Returns true when a closed->open pattern occurred recently.
  bool get didBlink {
    if (_leftHistory.length < historyLength || _rightHistory.length < historyLength) {
      return false;
    }

    final avgL = _leftHistory.reduce((a, b) => a + b) / _leftHistory.length;
    final avgR = _rightHistory.reduce((a, b) => a + b) / _rightHistory.length;

    final mostlyClosed = avgL < closedThreshold && avgR < closedThreshold;
    final mostlyOpen = avgL > openThreshold && avgR > openThreshold;

    if (mostlyClosed) {
      _seenClosed = true;
      return false;
    }

    if (_seenClosed && mostlyOpen) {
      _seenClosed = false;
      return true;
    }

    return false;
  }

  /// Reset internal history (call after you capture to avoid immediate repeat).
  void reset() {
    _leftHistory.clear();
    _rightHistory.clear();
    _seenClosed = false;
  }
}
