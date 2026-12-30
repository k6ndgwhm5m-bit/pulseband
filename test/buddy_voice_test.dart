// Talking with the buddy: what is heard is sent like typed text, the answer is
// read out, and then it listens again until told to stop or nothing is said.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:openstrap_edge/coach/coach_config.dart';
import 'package:openstrap_edge/data/db.dart';
import 'package:openstrap_edge/data/local_repository.dart';
import 'package:openstrap_edge/state/app_state.dart';
import 'package:openstrap_edge/ui2/screens/coach.dart';
import 'package:openstrap_edge/ui2/ui2.dart';
import 'package:openstrap_edge/voice/buddy_voice.dart';

class _Repo extends LocalRepository {}

class _Documents extends PathProviderPlatform {
  _Documents(this.root);
  final String root;
  @override
  Future<String?> getApplicationDocumentsPath() async => root;
}

const _codec = StandardMethodCodec();

Finder _press(String label) =>
    find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == label);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    LocalDb.dbName = 'buddy_voice_$pid.db';
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    BuddyVoice.debugSupported = true;
    calls = [];
    messenger.setMockMethodCallHandler(BuddyVoice.channel, (c) async {
      calls.add(c);
      return null;
    });
  });
  tearDown(() {
    BuddyVoice.debugSupported = null;
    messenger.setMockMethodCallHandler(BuddyVoice.channel, null);
  });

  int turn() => (calls.last.arguments as Map)['turn'] as int;
  Future<void> native(String method, Map<String, Object?> args) =>
      messenger.handlePlatformMessage(BuddyVoice.channel.name,
          _codec.encodeMethodCall(MethodCall(method, args)), (_) {});

  test('an answer is read as words, not as marks', () {
    expect(
        speakable('## Sleep\n\nYou slept **7 h** and *well*.\n- Go [out](http://x)\n'
            '| a | b |\n|---|---|\n```\ncode\n```\n5 * 3'),
        'Sleep. You slept 7 h and well. Go out. 5 * 3.');
    expect(speakable('| a |'), '');
  });

  test('a late word of a turn that was stopped is dropped', () async {
    final heard = <String>[];
    final v = BuddyVoice()..onHeard = heard.add;
    addTearDown(v.dispose);
    await v.listen('en');
    final old = turn();
    await native('partial', {'text': 'how did', 'turn': old});
    expect((v.state, v.heard), (VoiceState.listening, 'how did'));
    await v.stop();
    await native('heard', {'text': 'how did I', 'turn': old});
    expect(heard, isEmpty);
    await v.listen('en');
    await native('heard', {'text': ' hello ', 'turn': turn()});
    expect(heard, ['hello']);
    expect(v.state, VoiceState.idle);
  });

  test('a refusal ends the turn and says which', () async {
    final v = BuddyVoice();
    addTearDown(v.dispose);
    await v.listen('en');
    await native('problem', {'code': 'denied', 'turn': turn()});
    expect((v.state, v.problem), (VoiceState.idle, VoiceProblem.denied));
    await v.listen('en');
    expect(v.problem, isNull);
  });

  testWidgets('a spoken conversation', (t) async {
    final previous = PathProviderPlatform.instance;
    final root = Directory.systemTemp.createTempSync('buddy_voice');
    PathProviderPlatform.instance = _Documents(root.path);
    addTearDown(() {
      PathProviderPlatform.instance = previous;
      root.deleteSync(recursive: true);
    });
    t.view.physicalSize = const Size(440, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final asked = <String>[];
    final client = MockClient((r) async {
      asked.add(r.body);
      return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'You slept **well**.'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'});
    });

    Future<void> until(bool Function() done) async {
      final clock = Stopwatch()..start();
      while (!done() && clock.elapsed < const Duration(seconds: 10)) {
        await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 20));
      }
      expect(done(), isTrue, reason: '${calls.map((c) => c.method)}');
    }

    await http.runWithClient(() async {
      // Made on the real clock too: a save queues behind a future made here,
      // which on the test's clock would never complete inside runAsync.
      late final CoachConfig config;
      await t.runAsync(() async {
        await LocalDb.instance;
        config = CoachConfig();
        await config.save(
            api: CoachApi.chatCompletions,
            baseUrl: 'http://127.0.0.1:1234/v1',
            model: 'test-model');
      });
      expect(config.configured, isTrue);
      await t.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(
              create: (_) => AppState.forTesting()..repo = _Repo()),
          ChangeNotifierProvider.value(value: config),
        ],
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: const CoachScreen(talk: true),
        ),
      ));
      // Opened to talk: it listens without another tap.
      await until(() => calls.isNotEmpty);
      expect(calls.single.method, 'listen');
      await until(() => find.text('Listening…').evaluate().isNotEmpty);

      await native('heard', {'text': 'How did I sleep?', 'turn': turn()});
      await until(() => calls.last.method == 'speak');
      expect(asked.single, contains('How did I sleep?'));
      expect((calls.last.arguments as Map)['text'], 'You slept well.');
      expect(find.text('Speaking…'), findsOneWidget);

      // Then it listens again, until it is stopped.
      await native('spoken', {'turn': turn()});
      await until(() => calls.last.method == 'listen');
      await t.tap(_press('Stop'));
      await t.pump();
      expect(calls.last.method, 'stop');
      expect(_press('Talk'), findsOneWidget);

      // Typing turns the microphone into Send, and a typed question is not
      // answered aloud.
      await t.enterText(find.byType(TextField), 'And my steps?');
      await t.pump();
      expect(_press('Talk'), findsNothing);
      await t.tap(_press('Send'));
      await until(() => asked.length == 2 && _press('Talk').evaluate().isNotEmpty);
      expect(calls.last.method, 'stop');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      config.dispose();
      // Closing waits for reads the screen started on the test's clock, so the
      // clock has to keep moving; in a tear-down it would wait for ever.
      var closed = false;
      await t.runAsync(() async {
        unawaited(LocalDb.close().whenComplete(() => closed = true));
      });
      await until(() => closed);
    }, () => client);
  });
}
