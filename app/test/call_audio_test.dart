import 'package:flutter_test/flutter_test.dart';
import 'package:naaksu/calls/call_audio.dart';

class FakeAudio implements CallAudioBackend {
  Set<AudioRoute> devices = {AudioRoute.earpiece, AudioRoute.speaker};
  final picked = <AudioRoute>[];
  @override
  bool get supported => true;
  @override
  Future<void> Function()? onChange;
  @override
  Future<Set<AudioRoute>> available() async => devices;
  @override
  Future<void> select(AudioRoute r, {required bool speakerFirst}) async => picked.add(r);
  Future<void> plug(Set<AudioRoute> d) async {
    devices = d;
    await onChange!();
  }
}

void main() {
  late FakeAudio io;
  late CallAudio audio;
  setUp(() {
    io = FakeAudio();
    audio = CallAudio(backend: io);
  });

  test('voice calls use the earpiece, video calls the speaker', () async {
    await audio.start(video: false);
    expect(audio.route.value, AudioRoute.earpiece);
    await audio.setVideo(true);
    expect(audio.route.value, AudioRoute.speaker);
    await audio.setVideo(false);
    expect(audio.route.value, AudioRoute.earpiece);
  });

  test('a Bluetooth headset takes over when connected, and gives back when it goes', () async {
    await audio.start(video: false);
    await audio.toggleSpeaker();
    expect(audio.route.value, AudioRoute.speaker);
    await io.plug({AudioRoute.earpiece, AudioRoute.speaker, AudioRoute.bluetooth});
    expect(audio.route.value, AudioRoute.bluetooth, reason: 'connecting a headset moves the call to it');
    await audio.choose(AudioRoute.speaker);
    await io.plug({AudioRoute.earpiece, AudioRoute.speaker, AudioRoute.bluetooth});
    expect(audio.route.value, AudioRoute.speaker, reason: 'the user chose the speaker while it stayed connected');
    await io.plug({AudioRoute.earpiece, AudioRoute.speaker});
    expect(audio.route.value, AudioRoute.speaker);
    await audio.choose(AudioRoute.earpiece);
    await io.plug({AudioRoute.earpiece, AudioRoute.speaker, AudioRoute.wired});
    expect(audio.route.value, AudioRoute.wired);
    await io.plug({AudioRoute.earpiece, AudioRoute.speaker});
    expect(audio.route.value, AudioRoute.earpiece, reason: 'unplugged: back to the earpiece of a voice call');
  });

  test('a headset already connected is used from the start; nothing after stop', () async {
    io.devices = {AudioRoute.earpiece, AudioRoute.speaker, AudioRoute.bluetooth};
    await audio.start(video: true);
    expect(audio.route.value, AudioRoute.bluetooth);
    await audio.choose(AudioRoute.wired); // not there
    expect(audio.route.value, AudioRoute.bluetooth);
    await audio.stop();
    expect(audio.route.value, isNull);
    expect(io.onChange, isNull);
  });
}
