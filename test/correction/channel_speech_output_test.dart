import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/correction/channel_speech_output.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(ChannelSpeechOutput.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  test('asks, says and stops over the channel', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add('${call.method} ${call.arguments}');
      return call.method == 'isAvailable' ? true : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    const voice = ChannelSpeechOutput();
    expect(await voice.isAvailable('tr'), isTrue);
    await voice.speak('a', languageTag: 'tr');
    await voice.stop();
    expect(calls, [
      'isAvailable {language: tr}',
      'speak {text: a, language: tr}',
      'stop null',
    ]);
  });

  test('without a native voice there is none, and stop is quiet', () async {
    const voice = ChannelSpeechOutput();
    expect(await voice.isAvailable('tr'), isFalse);
    await voice.stop();
  });
}
