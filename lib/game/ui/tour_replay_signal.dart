import 'package:flutter/foundation.dart';

/// Lets feature screens (Settings / Stickman Guide) ask the root app to
/// replay the first-run coach tour from the beginning. The root listens to
/// [requests], returns to the home route, and starts the tour in replay mode
/// without ever mutating first-run completion.
class TourReplaySignal {
  TourReplaySignal._();

  static final ValueNotifier<int> requests = ValueNotifier<int>(0);

  static void requestReplay() {
    requests.value += 1;
  }
}
