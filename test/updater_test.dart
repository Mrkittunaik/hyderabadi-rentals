import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:hyderabadi_rentals/store.dart';
import 'package:hyderabadi_rentals/updater.dart';

/// Sends [bytes] in small parts, cut off after [cut].
class Web extends http.BaseClient {
  Web(this.bytes, this.ranges, {this.cut});
  final List<int> bytes;
  final List<String?> ranges;
  final int? cut;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest q) async {
    final range = q.headers['Range'], from = range == null ? 0 : int.parse(RegExp(r'\d+').firstMatch(range)![0]!);
    ranges.add(range);
    final end = cut ?? bytes.length;
    Stream<List<int>> parts() async* {
      for (var i = from; i < end; i += 1000) {
        yield bytes.sublist(i, i + 1000 > end ? end : i + 1000);
      }
      if (cut != null) throw const SocketException('gone');
    }

    return http.StreamedResponse(parts(), range == null ? 200 : 206);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('rentals/update');
  final bytes = List.generate(25500, (i) => i % 251), r = Release('9.0.0', 99, '', bytes.length, 'abc');
  late Directory dir;
  late List<MethodCall> calls;
  late bool allowed, damaged;
  final ranges = <String?>[];
  File file(String n) => File('${dir.path}/$n');

  setUp(() {
    dir = Directory.systemTemp.createTempSync('update');
    calls = [];
    ranges.clear();
    allowed = true;
    damaged = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c);
      if (c.method == 'install' && damaged) throw PlatformException(code: 'damaged');
      return switch (c.method) { 'folder' => dir.path.replaceAll(r'\', '/'), 'allowed' => allowed, _ => null };
    });
  });
  tearDown(() => dir.deleteSync(recursive: true));
  Iterable<String> did() => calls.map((c) => c.method);

  test('downloads, clears old files and installs', () async {
    file('5.apk').writeAsStringSync('old');
    final u = Updater(client: () => Web(bytes, ranges))..watching = 1;
    await u.start(r);
    expect(file('5.apk').existsSync(), isFalse);
    expect(file('99.apk').readAsBytesSync(), bytes);
    expect(calls.last.arguments['sha256'], 'abc');
    expect(u.step, UpdateStep.installing);
  });

  test('carries on by itself after a break in the internet', () async {
    final u = Updater(client: () => Web(bytes, ranges, cut: ranges.isEmpty ? 12000 : null))
      ..watching = 1
      ..wait = Duration.zero;
    await u.start(r);
    expect(ranges, [null, 'bytes=12000-']);
    expect(file('99.apk').readAsBytesSync(), bytes);
    expect(did(), contains('install'));
  });

  test('gives up when nothing comes in, and a new try goes on from there', () async {
    var dead = true;
    final u = Updater(client: () => Web(bytes, ranges, cut: dead ? 12000 : null))
      ..watching = 1
      ..wait = Duration.zero;
    await u.start(r);
    expect(u.step, UpdateStep.failed);
    // One that brought something, then four that did not.
    expect(ranges.length, 5);
    expect(did(), isNot(contains('install')));
    dead = false;
    await u.start(r);
    expect(ranges.last, 'bytes=12000-');
    expect(file('99.apk').readAsBytesSync(), bytes);
  });

  test('asks for the phone setting once, then goes on by itself', () async {
    allowed = false;
    final u = Updater(client: () => Web(bytes, ranges))..watching = 1;
    await u.start(r);
    expect(u.step, UpdateStep.permission);
    await u.back();
    expect(u.step, UpdateStep.permission);
    allowed = true;
    await u.back();
    expect(did(), contains('install'));
    // Android's question was closed without an answer: Install can be tapped again.
    u.wait = Duration.zero;
    await u.back();
    expect(u.step, UpdateStep.ready);
  });

  test('a damaged file is thrown away; cancelling keeps the good one', () async {
    damaged = true;
    final u = Updater(client: () => Web(bytes, ranges))..watching = 1;
    await u.start(r);
    expect(u.step, UpdateStep.failed);
    expect(file('99.apk').existsSync(), isFalse);
    damaged = false;
    await u.start(r);
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage('rentals/update', const StandardMethodCodec().encodeMethodCall(const MethodCall('cancelled')), (_) {});
    expect(u.step, UpdateStep.ready);
    await u.start(r);
    expect(ranges.length, 2);
  });

  test('nothing is installed while the page is closed, and starting clears everything', () async {
    final u = Updater(client: () => Web(bytes, ranges));
    await u.start(r);
    expect(u.step, UpdateStep.ready);
    expect(did(), isNot(contains('install')));
    await Updater().clean();
    expect(dir.listSync(), isEmpty);
  });
}
