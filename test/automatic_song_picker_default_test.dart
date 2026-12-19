import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:musify/services/data_manager.dart';
import 'package:musify/services/settings_manager.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('bytesmusic_song_picker');
    Hive.init(dir.path);
    await Hive.openBox('settings');
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  // This must stay the first test: the notifier reads its initial value the
  // first time it is accessed, which is what happens on app start.
  test('is on for a fresh install with no saved preference', () {
    expect(playNextSongAutomatically.value, isTrue);
  });

  test('is on after reloading settings when nothing is saved', () {
    playNextSongAutomatically.value = false;

    reloadSettingsFromStorage();

    expect(playNextSongAutomatically.value, isTrue);
  });

  test('keeps a choice of "off" that the user saved', () async {
    await addOrUpdateData<bool>('settings', 'playNextSongAutomatically', false);

    reloadSettingsFromStorage();

    expect(playNextSongAutomatically.value, isFalse);
  });

  test('keeps a choice of "on" that the user saved', () async {
    await addOrUpdateData<bool>('settings', 'playNextSongAutomatically', true);
    playNextSongAutomatically.value = false;

    reloadSettingsFromStorage();

    expect(playNextSongAutomatically.value, isTrue);
  });
}
