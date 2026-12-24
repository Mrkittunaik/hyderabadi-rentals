import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'api.dart';
import 'store.dart';

enum UpdateStep { idle, loading, ready, permission, installing, failed }

/// Saves the app file at [path], adding to the [have] bytes already there. Reports how much is in.
Future<void> pull(http.Client web, String path, int have, void Function(int got) report) async {
  final q = http.Request('GET', Uri.parse('$apiBase/download'));
  if (have > 0) q.headers['Range'] = 'bytes=$have-';
  final a = await web.send(q).timeout(const Duration(seconds: 30));
  if (a.statusCode != 200 && a.statusCode != 206) throw const HttpException('busy');
  final more = a.statusCode == 206, out = File(path).openWrite(mode: more ? FileMode.append : FileMode.write);
  var got = more ? have : 0, shown = got;
  try {
    await for (final part in a.stream.timeout(const Duration(seconds: 40))) {
      out.add(part);
      got += part.length;
      // Often enough to look smooth.
      if (got - shown > 300000) {
        shown = got;
        await out.flush();
        report(got);
      }
    }
  } finally {
    await out.close();
  }
}

/// [pull] on a thread of its own, so moving pictures and the download don't slow each other.
Future<void> _apart((SendPort, String, int) job) async {
  final (to, path, have) = job;
  final web = http.Client();
  try {
    await pull(web, path, have, to.send);
    to.send(true);
  } catch (_) {
    to.send(false);
  } finally {
    web.close();
  }
}

/// Downloads a new version inside the app and hands it to Android to install.
/// Update files live in the app's own cache, and only the one in use is kept.
class Updater extends ChangeNotifier {
  Updater({this.channel = const MethodChannel('rentals/update'), this._client}) {
    channel.setMethodCallHandler((c) async {
      switch (c.method) {
        case 'cancelled':
          _to(UpdateStep.ready);
        case 'failed':
          _fail('Android could not install it. ${c.arguments ?? ''}'.trim());
      }
    });
  }

  static final Updater one = Updater();

  /// Only Android lets an app update itself.
  static bool get works => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  final MethodChannel channel;

  /// Set in tests, which download on the same thread.
  final http.Client Function()? _client;
  UpdateStep step = UpdateStep.idle;
  int got = 0, size = 1;
  String? error;
  Release? _r;
  void Function()? _stop;

  /// Between two tries.
  @visibleForTesting
  Duration wait = const Duration(seconds: 3);

  /// Pages that show the update now. Android's question only comes up while one is open.
  int watching = 0;
  double get progress => (got / size).clamp(0, 1);

  void _to(UpdateStep s) {
    step = s;
    notifyListeners();
  }

  void _fail(String why) {
    error = why;
    _to(UpdateStep.failed);
  }

  Future<File> _file(Release r) async => File('${await channel.invokeMethod<String>('folder')}/${r.build}.apk');

  /// Deletes every update file except the one for [keep].
  Future<void> clean([Release? keep]) async {
    if (!works || step == UpdateStep.loading || step == UpdateStep.installing) return;
    try {
      final dir = Directory((await channel.invokeMethod<String>('folder'))!);
      await for (final f in dir.list()) {
        if (keep == null || f.uri.pathSegments.last != '${keep.build}.apk') await f.delete(recursive: true);
      }
    } catch (e) {
      debugPrint('Old update files stay for now: $e');
    }
  }

  /// Downloads, carrying on from where an earlier try stopped, then installs.
  Future<void> start(Release r) async {
    if (step == UpdateStep.loading || step == UpdateStep.installing) return;
    if (_r?.build == r.build && step == UpdateStep.ready) return install();
    _r = r;
    size = r.size;
    got = 0;
    error = null;
    _to(UpdateStep.loading);
    try {
      await _others(r);
      final f = await _file(r);
      var have = await f.exists() ? await f.length() : 0;
      if (have > r.size) have = 0;
      if (have < r.size) {
        // A lost signal is common on phones, so it goes on by itself a few times.
        for (var tries = 0;; tries++) {
          try {
            await _fetch(f.path, have);
            break;
          } catch (_) {
            final now = await f.exists() ? await f.length() : 0;
            if (now > have) tries = 0;
            if (tries >= 4 || step != UpdateStep.loading) rethrow;
            have = now;
            await Future<void>.delayed(wait);
            if (step != UpdateStep.loading) return;
          }
        }
        if (step != UpdateStep.loading) return;
        if (await f.length() < r.size) throw const HttpException('cut off');
      }
      got = r.size;
      _to(UpdateStep.ready);
      if (watching > 0) await install();
    } catch (_) {
      if (step == UpdateStep.loading) _fail('The download stopped. Check your internet; it carries on from where it was.');
    } finally {
      _stop = null;
    }
  }

  Future<void> _fetch(String path, int have) async {
    void report(int n) {
      got = n;
      notifyListeners();
    }

    if (_client != null) return pull(_client(), path, have, report);
    final port = ReceivePort(), over = Completer<bool>();
    port.listen((m) => m is int ? report(m) : over.isCompleted ? null : over.complete(m == true));
    final worker = await Isolate.spawn(_apart, (port.sendPort, path, have), onExit: port.sendPort);
    _stop = () {
      worker.kill(priority: Isolate.immediate);
      if (!over.isCompleted) over.complete(false);
    };
    final ok = await over.future;
    port.close();
    if (!ok && step == UpdateStep.loading) throw const HttpException('stopped');
  }

  Future<void> _others(Release r) async {
    final keep = step;
    step = UpdateStep.idle;
    await clean(r);
    step = keep;
  }

  void stop() {
    if (step != UpdateStep.loading) return;
    _to(UpdateStep.idle);
    _stop?.call();
  }

  Future<void> install() async {
    final r = _r;
    if (r == null) return;
    try {
      if (await channel.invokeMethod<bool>('allowed') != true) return _to(UpdateStep.permission);
      _to(UpdateStep.installing);
      await channel.invokeMethod<void>('install', {'path': (await _file(r)).path, 'sha256': r.sha256});
    } on PlatformException catch (e) {
      if (e.code == 'damaged') {
        await (await _file(r)).delete().catchError((_) => File(''));
        return _fail('The file was damaged on the way. Try again.');
      }
      _fail('Android could not install it. ${e.message ?? ''}'.trim());
    }
  }

  /// Opens the one phone setting that lets this app install its updates.
  Future<void> allow() => channel.invokeMethod<void>('allow');

  /// After coming back from that setting, or from Android's question.
  Future<void> back() async {
    if (step == UpdateStep.installing) {
      // A finished install restarts the app. Still here means the question was closed.
      await Future<void>.delayed(wait * 10);
      if (step == UpdateStep.installing) _to(UpdateStep.ready);
      return;
    }
    if (step == UpdateStep.permission && await channel.invokeMethod<bool>('allowed') == true) await install();
  }
}
