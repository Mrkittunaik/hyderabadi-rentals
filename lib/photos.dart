import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'art.dart';
import 'ui.dart';

final _bytes = <String, Uint8List>{};

final _folder = Directory('${Directory.systemTemp.path}/homes');

/// Keeps the 300 photos used last, so the folder does not grow for ever.
Future<void> tidyPhotos() async {
  try {
    if (!await _folder.exists()) return;
    final all = [await for (final f in _folder.list()) if (f is File) (f, (await f.stat()).modified)]..sort((a, b) => b.$2.compareTo(a.$2));
    for (final (f, _) in all.skip(300)) {
      await f.delete();
    }
  } catch (_) {}
}

/// A photo from the server. Once seen it is kept on the phone, so it shows at once the next time, also without internet.
class KeptPhoto extends ImageProvider<KeptPhoto> {
  const KeptPhoto(this.name);
  final String name;
  static final _http = http.Client();

  @override
  Future<KeptPhoto> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(KeptPhoto key, ImageDecoderCallback decode) => MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final f = File('${_folder.path}/$name');
    try {
      if (await f.exists()) return await decode(await ui.ImmutableBuffer.fromUint8List(await f.readAsBytes()));
    } catch (_) {
      // Damaged: fetch it again.
    }
    final r = await _http.get(Uri.parse('$apiBase/photos/$name')).timeout(const Duration(seconds: 40));
    if (r.statusCode != 200) {
      // Lets the next look try again.
      PaintingBinding.instance.imageCache.evict(this);
      throw HttpException('Photo $name: ${r.statusCode}');
    }
    _keep(f, r.bodyBytes);
    return decode(await ui.ImmutableBuffer.fromUint8List(r.bodyBytes));
  }

  /// Written under another name first, so a half-written file is never read.
  Future<void> _keep(File f, Uint8List b) async {
    try {
      await _folder.create(recursive: true);
      final part = await File('${f.path}.${identityHashCode(b)}').writeAsBytes(b);
      await part.rename(f.path);
    } catch (_) {}
  }

  @override
  bool operator ==(Object other) => other is KeptPhoto && other.name == name;
  @override
  int get hashCode => name.hashCode;
}

/// One photo of a home, filling its space: bundled by name, from the server, or just picked as `data:` base64.
class Shot extends StatelessWidget {
  const Shot(this.ref, {super.key, this.radius = 14, this.label});
  final String ref;
  final double radius;
  final String? label;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: ColoredBox(
          color: context.c.tile,
          child: ref.startsWith('art:') ? ShopArt(ref.substring(4), label: label) : LayoutBuilder(builder: (context, box) {
            final w = decodeWidth(context, box.maxWidth.isFinite ? box.maxWidth : 360);
            final up = ref.startsWith('data:');
            final ImageProvider img = up ? MemoryImage(_bytes[ref] ??= base64Decode(ref.substring(5))) : ref.contains('.') ? KeptPhoto(ref) : AssetImage('assets/photo/$ref.webp');
            return Image(
              image: ResizeImage(img, width: w),
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              semanticLabel: label,
              excludeFromSemantics: label == null,
              frameBuilder: (_, child, frame, now) => now ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: const Duration(milliseconds: 240), child: child),
              errorBuilder: (_, _, _) => Center(child: Icon(Icons.home_rounded, color: Palette.light.sub)),
            );
          }),
        ),
      );
}

/// A home's photos, changing by themselves. With [swipe], they can be turned by hand too.
class PhotoReel extends StatefulWidget {
  const PhotoReel(this.photos, {super.key, this.radius = 14, this.swipe = false, this.label, this.dotsUp = 0});
  final List<String> photos;
  final double radius, dotsUp;
  final bool swipe;
  final String? label;
  @override
  State<PhotoReel> createState() => _PhotoReelState();
}

class _PhotoReelState extends State<PhotoReel> {
  final _pages = PageController();
  Timer? _timer;
  int _i = 0;
  int get _n => widget.photos.length;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    if (_n < 2 || MediaQuery.disableAnimationsOf(context)) return;
    // Cards start at different moments, so a page of them does not flip all at once.
    final wait = Duration(milliseconds: 3200 + widget.photos.first.hashCode.abs() % 5 * 420);
    _timer = Timer.periodic(wait, (_) {
      if (_pages.hasClients && TickerMode.valuesOf(context).enabled) {
        _pages.animateToPage((_i + 1) % _n, duration: const Duration(milliseconds: 520), curve: Curves.easeInOutCubic);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(widget.radius),
          child: Stack(fit: StackFit.expand, children: [
            PageView.builder(
              controller: _pages,
              physics: widget.swipe ? null : const NeverScrollableScrollPhysics(),
              itemCount: _n,
              onPageChanged: (i) => setState(() => _i = i),
              itemBuilder: (_, i) => Shot(widget.photos[i], radius: 0, label: widget.label),
            ),
            if (_n > 1)
              Positioned(
                left: 0,
                right: 0,
                bottom: 9 + widget.dotsUp,
                child: IgnorePointer(
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (var i = 0; i < _n; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        width: i == _i ? 14 : 5,
                        height: 5,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(color: i == _i ? Colors.white : Colors.white70, borderRadius: BorderRadius.circular(3), boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 3)]),
                      ),
                  ]),
                ),
              ),
          ]),
        ),
      );
}
