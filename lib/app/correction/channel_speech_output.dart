import 'package:flutter/services.dart';

import 'speech_output.dart';

/// The voice of the phone (iOS `AVSpeechSynthesizer`, Android `TextToSpeech`
/// with voices that need no network). The text stays on the phone.
final class ChannelSpeechOutput implements SpeechOutput {
  const ChannelSpeechOutput({
    MethodChannel channel = const MethodChannel(channelName),
  }) : _channel = channel;

  static const channelName = 'com.yulalab.ostinato/speech';

  final MethodChannel _channel;

  @override
  Future<bool> isAvailable(String languageTag) async {
    try {
      return await _channel.invokeMethod<bool>('isAvailable', {
            'language': languageTag,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> speak(String text, {required String languageTag}) => _channel
      .invokeMethod<void>('speak', {'text': text, 'language': languageTag});

  @override
  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // Nothing speaks where there is no voice.
    }
  }
}
