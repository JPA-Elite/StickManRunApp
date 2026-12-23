import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_app/game/audio/audio_controller.dart';
import 'package:flutter_app/game/settings/game_settings.dart';
import 'package:flutter_app/game/settings/settings_controller.dart';

import 'fake_audio_players.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final audio = AudioController(
      playerFactory: FakeAudioPlayer.new,
      sfxEngine: FakeSfxEngine(),
    );
    AudioController.testInstance = audio;
    await audio.initialize();
    await SettingsController.instance.load();
  });

  tearDown(() {
    AudioController.testInstance = null;
  });

  test('fresh GameSettings defaults to GESTURES', () {
    expect(const GameSettings().controlScheme, ControlScheme.gestures);
  });

  test('fresh install load defaults to GESTURES', () async {
    SharedPreferences.setMockInitialValues({});
    await SettingsController.instance.load();
    expect(
      SettingsController.instance.settings.controlScheme,
      ControlScheme.gestures,
    );
  });

  test('stored BUTTONS choice is preserved on load', () async {
    SharedPreferences.setMockInitialValues({'game_control_scheme': 'buttons'});
    await SettingsController.instance.load();
    expect(
      SettingsController.instance.settings.controlScheme,
      ControlScheme.buttons,
    );
  });

  test('stored GESTURES choice is preserved on load', () async {
    SharedPreferences.setMockInitialValues({'game_control_scheme': 'gestures'});
    await SettingsController.instance.load();
    expect(
      SettingsController.instance.settings.controlScheme,
      ControlScheme.gestures,
    );
  });

  test('unknown stored scheme falls back to GESTURES', () async {
    SharedPreferences.setMockInitialValues({'game_control_scheme': 'bogus'});
    await SettingsController.instance.load();
    expect(
      SettingsController.instance.settings.controlScheme,
      ControlScheme.gestures,
    );
  });

  test('selecting BUTTONS persists the choice across a reload', () async {
    SharedPreferences.setMockInitialValues({});
    await SettingsController.instance.load();
    expect(
      SettingsController.instance.settings.controlScheme,
      ControlScheme.gestures,
    );

    SettingsController.instance.setControlScheme(ControlScheme.buttons);
    // Let the queued SharedPreferences write finish.
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('game_control_scheme'), 'buttons');

    await SettingsController.instance.load();
    expect(
      SettingsController.instance.settings.controlScheme,
      ControlScheme.buttons,
    );
  });
}
