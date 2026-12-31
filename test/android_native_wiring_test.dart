// Source checks for Android wiring no Dart test can observe at runtime.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openstrap_edge/pose/pose_check.dart';
import 'package:openstrap_edge/ui2/screens/pose_camera.dart';
import 'package:openstrap_edge/voice/buddy_voice.dart';
import 'package:openstrap_edge/widget/widget_service.dart';

void main() {
  test('the scheduled-notification receivers are declared', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    for (final name in [
      'ScheduledNotificationReceiver',
      'ScheduledNotificationBootReceiver',
    ]) {
      expect(
        manifest,
        contains('"com.dexterous.flutterlocalnotifications.$name"'),
        reason: 'without it Android drops every scheduled reminder',
      );
    }
  });

  test('save as truncates a file it overwrites', () {
    final src = File(
      'android/app/src/main/kotlin/wtf/openstrap/openstrap_edge/'
      'BackupFolderBridge.kt',
    ).readAsStringSync();
    final save = src.substring(
      src.indexOf('private fun handleSaveResult'),
      src.indexOf('fun handleActivityResult'),
    );
    expect(save, contains('openOutputStream(uri, "wt")'));
    expect(save, isNot(contains('openOutputStream(uri, "w")')));
  });

  group("the buddy's camera and voice", () {
    const folder = 'android/app/src/buddy/kotlin/pulseband/buddy';
    String kt(String name) => File('$folder/$name.kt').readAsStringSync();

    test('answer the names Dart uses', () {
      expect(kt('PoseCamera'), contains('VIEW = "$kPoseCameraView"'));
      for (final j in Joint.values) {
        expect(kt('PoseCamera'), contains('"${j.name}" to PoseLandmark.'));
      }
      expect(kt('VoiceBridge'), contains('"${BuddyVoice.channel.name}"'));
      for (final m in ['listen', 'speak', 'stop']) {
        expect(kt('VoiceBridge'), contains('"$m" ->'));
      }
      for (final p in VoiceProblem.values) {
        expect(kt('VoiceBridge'), contains('problem("${p.name}")'));
      }
    });

    test('are on the engine, with their permissions', () {
      final app = File(
        'android/app/src/main/kotlin/wtf/openstrap/openstrap_edge/'
        'EdgeApplication.kt',
      ).readAsStringSync();
      expect(app, contains('engine.plugins.add(BuddyPlugin())'));
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      for (final p in ['CAMERA', 'RECORD_AUDIO']) {
        expect(
          manifest,
          contains('<uses-permission android:name="android.permission.$p" />'),
        );
      }
      expect(manifest, contains('android.speech.RecognitionService'));
      expect(manifest, contains('android.intent.action.TTS_SERVICE'));
    });

    test('never send the sound to a server', () {
      final voice = kt('VoiceBridge');
      expect(voice, contains('createOnDeviceSpeechRecognizer'));
      expect(voice, isNot(contains('.createSpeechRecognizer(')));
      expect(voice, contains('!it.isNetworkConnectionRequired'));
    });
  });

  test('widgets are found by their class, not under the app id', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    final namespace =
        RegExp(r'namespace = "([^"]+)"').firstMatch(gradle)!.group(1);
    expect(WidgetService.androidWidgetClass('X'), '$namespace.X');
    expect(WidgetService.androidWidgetClass(null), isNull);
    expect(
      File('lib/widget/widget_service.dart').readAsStringSync(),
      isNot(contains(RegExp(r'\bandroidName:'))),
    );
  });
}
