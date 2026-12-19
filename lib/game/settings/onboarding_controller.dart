import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tracks first-run onboarding state:
///  * whether the very first coach tour still needs to run when the app opens,
///  * which optional first-visit feature hints have been dismissed.
///
/// The tour is shown at the very first app open on a fresh install (and after
/// a tour version bump) until the player finishes or skips it. Existing game
/// data never suppresses the tour; only a persisted completion marker does.
class OnboardingController extends ChangeNotifier {
  OnboardingController._();

  static final OnboardingController instance = OnboardingController._();

  /// Bump this to re-show the tutorial to everyone after a future update.
  static const int tourVersion = 2;

  static const String _keyTourVersion = 'onboarding_tour_version_v1';
  static const String _keyHintPrefix = 'onboarding_hint_';
  static const String _keyHintSuffix = '_v1';

  bool _loaded = false;
  int _completedTourVersion = 0;
  final Set<String> _seenHints = <String>{};

  /// True once [load] has finished.
  bool get loaded => _loaded;

  /// True on a fresh install until the tutorial is finished or skipped.
  bool get needsTour => _loaded && _completedTourVersion < tourVersion;

  /// Loads persisted onboarding state (idempotent).
  Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();

    _completedTourVersion = prefs.getInt(_keyTourVersion) ?? 0;

    _seenHints.clear();
    for (final key in prefs.getKeys()) {
      if (key.startsWith(_keyHintPrefix) && key.endsWith(_keyHintSuffix)) {
        final id = key.substring(
          _keyHintPrefix.length,
          key.length - _keyHintSuffix.length,
        );
        if (prefs.getBool(key) ?? false) {
          _seenHints.add(id);
        }
      }
    }

    _loaded = true;
    notifyListeners();
  }

  /// Marks the first-launch tutorial as done (finished or skipped) and persists
  /// it so it never auto-shows again.
  Future<void> completeTour() async {
    if (_completedTourVersion >= tourVersion) return;
    _completedTourVersion = tourVersion;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyTourVersion, tourVersion);
  }

  /// Whether the optional first-visit hint [id] has already been dismissed.
  bool hintSeen(String id) => _seenHints.contains(id);

  /// Persists that the optional first-visit hint [id] has been dismissed.
  Future<void> markHintSeen(String id) async {
    if (_seenHints.contains(id)) return;
    _seenHints.add(id);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_keyHintPrefix$id$_keyHintSuffix', true);
  }

  /// Resets all in-memory state so a fresh [load] reproduces a clean install.
  /// Test-only; not used by production code.
  @visibleForTesting
  void debugResetForTests() {
    _loaded = false;
    _completedTourVersion = 0;
    _seenHints.clear();
  }
}
