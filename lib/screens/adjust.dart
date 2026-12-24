import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:image/image.dart' as jpg;
import 'package:material_ui/material_ui.dart';

import '../ui.dart';

/// Photos are kept at this size: wide, 4 to 3, which suits the cards and the top of a page.
const photoW = 1200, photoH = 900;

/// One photo and how it sits in its frame.
class Framed {
  Framed(this.image);
  final ui.Image image;

  /// Quarter turns, size where 1 just fills the frame, and place as parts of the frame's width.
  int turns = 0;
  double zoom = 1, dx = 0, dy = 0;

  double get _w => (turns.isOdd ? image.height : image.width).toDouble();
  double get _h => (turns.isOdd ? image.width : image.height).toDouble();
  double _fill(Size f) => max(f.width / _w, f.height / _h);

  /// Size at which the whole photo can be seen.
  double get whole => min(photoW / _w, photoH / _h) / _fill(const Size(photoW * 1.0, photoH * 1.0));

  /// Too few points to look sharp.
  bool get small => min(_w / photoW, _h / photoH) < .6;

  /// Keeps the photo over the frame, or in its middle when it is smaller.
  void settle() {
    zoom = zoom.clamp(whole, 5.0);
    const f = Size(1, photoH / photoW);
    final k = _fill(f) * zoom, x = max(0.0, (_w * k - f.width) / 2), y = max(0.0, (_h * k - f.height) / 2);
    dx = dx.clamp(-x, x);
    dy = dy.clamp(-y, y);
  }

  void reset() {
    zoom = 1;
    dx = dy = 0;
  }

  void paint(Canvas canvas, Size f) {
    canvas.save();
    canvas.clipRect(Offset.zero & f);
    final p = Paint()..filterQuality = FilterQuality.high;
    void draw(double scale, Offset at, Paint paint) {
      canvas.save();
      canvas.translate(f.width / 2 + at.dx * f.width, f.height / 2 + at.dy * f.width);
      canvas.rotate(turns * pi / 2);
      canvas.scale(scale);
      canvas.drawImage(image, Offset(-image.width / 2, -image.height / 2), paint);
      canvas.restore();
    }

    // Behind a photo that does not reach the edges, a soft copy of it fills the frame.
    if (zoom < 1) {
      canvas.saveLayer(Offset.zero & f, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: f.width * .03, sigmaY: f.width * .03, tileMode: TileMode.clamp));
      draw(_fill(f) * 1.1, Offset.zero, p);
      canvas.restore();
      canvas.drawRect(Offset.zero & f, Paint()..color = const Color(0x66000000));
    }
    draw(_fill(f) * zoom, Offset(dx, dy), p);
    canvas.restore();
  }

  /// The finished photo as `data:` base64.
  Future<String> save() async {
    final r = ui.PictureRecorder();
    paint(Canvas(r), const Size(photoW * 1.0, photoH * 1.0));
    final pic = r.endRecording(), out = await pic.toImage(photoW, photoH);
    final raw = (await out.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer;
    pic.dispose();
    out.dispose();
    return 'data:${await compute(_jpeg, raw.asUint8List())}';
  }
}

String _jpeg(Uint8List rgba) => base64Encode(jpg.encodeJpg(jpg.Image.fromBytes(width: photoW, height: photoH, bytes: rgba.buffer, bytesOffset: rgba.offsetInBytes, numChannels: 4), quality: 82));

Future<ui.Image> decodePhoto(Uint8List bytes) async => (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;

/// Shows each new photo in its frame, already fitted. People can move, zoom and turn it,
/// then set them all at once. Gives the finished photos, or null.
class AdjustPage extends StatefulWidget {
  const AdjustPage(this.photos, {super.key});
  final List<ui.Image> photos;
  @override
  State<AdjustPage> createState() => _AdjustPageState();
}

class _AdjustPageState extends State<AdjustPage> {
  late final _all = [for (final i in widget.photos) Framed(i)];
  int _i = 0;
  bool _busy = false;
  double _from = 1;
  Framed get _f => _all[_i];

  void _change(VoidCallback f) => setState(() {
        f();
        _f.settle();
      });

  Future<void> _set() async {
    setState(() => _busy = true);
    try {
      final done = <String>[];
      for (final f in _all) {
        done.add(await f.save());
      }
      if (mounted) Navigator.pop(context, done);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      toast(context, 'Could not prepare that photo. Try another one.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, many = _all.length > 1, whole = _f.zoom < .999;
    return Pg(
      title: many ? 'Photo ${_i + 1} of ${_all.length}' : 'Adjust photo',
      bell: false,
      bottom: Btn(_busy ? 'Setting…' : many ? 'Set ${_all.length} photos' : 'Set photo', _busy ? null : _set, icon: Icons.check_rounded),
      children: [
        LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth, h = w * photoH / photoW;
          return Semantics(
            label: 'Photo preview. Drag to move, pinch to zoom.',
            child: RawGestureDetector(
              gestures: {
                _Grab: GestureRecognizerFactoryWithHandlers<_Grab>(
                  _Grab.new,
                  (g) => g
                    ..onStart = ((_) => _from = _f.zoom)
                    ..onUpdate = (d) => _change(() {
                          _f
                            ..zoom = _from * d.scale
                            ..dx += d.focalPointDelta.dx / w
                            ..dy += d.focalPointDelta.dy / w;
                        }),
                ),
              },
              child: ClipRRect(borderRadius: BorderRadius.circular(16), child: CustomPaint(size: Size(w, h), painter: _FramePainter(_f, lines: true))),
            ),
          );
        }),
        gap8,
        const Sub('Drag to move it. Pinch to zoom.', size: 12.5, align: TextAlign.center),
        gap12,
        Row(children: [
          Icon(Icons.photo_size_select_large_rounded, size: 19, color: c.sub),
          Expanded(
            child: SliderTheme(
              data: SliderThemeData(activeTrackColor: c.ink, inactiveTrackColor: c.line, thumbColor: c.ink, overlayColor: c.ink.withValues(alpha: .1), trackHeight: 4),
              child: Slider(value: _f.zoom.clamp(_f.whole, 3), min: _f.whole, max: 3, label: 'Zoom', onChanged: (v) => _change(() => _f.zoom = v)),
            ),
          ),
        ]),
        Row(spacing: 8, children: [
          Expanded(child: Btn(whole ? 'Fill' : 'Show all', () => _change(() {
            _f.reset();
            if (!whole) _f.zoom = _f.whole;
          }), ghost: true, icon: whole ? Icons.crop_rounded : Icons.fit_screen_rounded)),
          Expanded(child: Btn('Turn', () => _change(() {
            _f.turns = (_f.turns + 1) % 4;
            _f.reset();
          }), ghost: true, icon: Icons.rotate_right_rounded)),
        ]),
        gap16,
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: _f.small ? c.waitSoft : c.fill, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Icon(_f.small ? Icons.warning_amber_rounded : Icons.info_outline_rounded, size: 20, color: _f.small ? c.waitText : c.sub),
            gap8,
            Expanded(
              child: T(
                _f.small ? 'This photo is small (${_f.image.width} × ${_f.image.height}) and may look blurry. $photoW × $photoH or larger is best.' : 'Best size: $photoW × $photoH or larger, taken sideways. Yours is ${_f.image.width} × ${_f.image.height}.',
                size: 13,
                color: _f.small ? c.waitText : c.sub,
              ),
            ),
          ]),
        ),
        const Head('How it looks in the list'),
        Center(
          child: Container(
            width: 250,
            height: 92,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
            child: Row(children: [
              // The card shows the middle of the photo, a little narrower.
              SizedBox(width: 92, height: 92, child: ClipRect(child: OverflowBox(maxWidth: 92 * photoW / photoH, child: CustomPaint(size: const Size(92 * photoW / photoH, 92), painter: _FramePainter(_f))))),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [for (final f in const [.45, .9, .65]) FractionallySizedBox(widthFactor: f, child: Container(height: 9, decoration: BoxDecoration(color: c.line, borderRadius: BorderRadius.circular(5))))]),
                ),
              ),
            ]),
          ),
        ),
        if (many) ...[
          const Head('Your photos'),
          SizedBox(
            height: 66,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _all.length,
              separatorBuilder: (_, _) => gap8,
              itemBuilder: (_, i) => Semantics(
                button: true,
                selected: i == _i,
                label: 'Photo ${i + 1}',
                child: GestureDetector(
                  onTap: () => setState(() => _i = i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: i == _i ? c.ink : Colors.transparent, width: 2)),
                    child: ClipRRect(borderRadius: BorderRadius.circular(8), child: CustomPaint(size: const Size(75, 56), painter: _FramePainter(_all[i]))),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Takes every touch on the photo, so moving it up or down does not scroll the page.
class _Grab extends ScaleGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.f, {this.lines = false}) : _at = (f.turns, f.zoom, f.dx, f.dy);
  final Framed f;
  final bool lines;
  final (int, double, double, double) _at;

  @override
  void paint(Canvas canvas, Size size) {
    f.paint(canvas, size);
    if (!lines) return;
    final p = Paint()
      ..color = Colors.white38
      ..strokeWidth = 1;
    for (final k in const [1 / 3, 2 / 3]) {
      canvas.drawLine(Offset(size.width * k, 0), Offset(size.width * k, size.height), p);
      canvas.drawLine(Offset(0, size.height * k), Offset(size.width, size.height * k), p);
    }
  }

  @override
  bool shouldRepaint(_FramePainter o) => o.f != f || o._at != _at;
}
