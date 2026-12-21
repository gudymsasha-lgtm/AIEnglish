// Draws the launcher icon: a white speech bubble with three dots on indigo.
// Run from the project folder: dart run tool/make_icon.dart
// Writes the legacy icons (mipmap-*/ic_launcher.png) and the adaptive-icon
// foreground (mipmap-*/ic_launcher_foreground.png); the adaptive background is
// the colour in res/values/ic_launcher_background.xml.
import 'dart:io';

import 'package:image/image.dart' as img;

final indigo = img.ColorRgba8(0x3F, 0x51, 0xB5, 0xFF);
final white = img.ColorRgba8(0xFF, 0xFF, 0xFF, 0xFF);
final clear = img.ColorRgba8(0xFF, 0xFF, 0xFF, 0); // white, so soft edges do not turn grey

/// The bubble drawn on a [size]×[size] canvas, scaled by [scale] around the centre.
void drawBubble(img.Image canvas, double scale) {
  final s = canvas.width;
  double p(double v) => s / 2 + (v - 0.5) * s * scale;
  img.fillRect(canvas,
      x1: p(0.18).round(), y1: p(0.24).round(), x2: p(0.82).round(), y2: p(0.70).round(),
      color: white, radius: s * scale * 0.12);
  img.fillPolygon(canvas, vertices: [
    img.Point(p(0.30), p(0.66)),
    img.Point(p(0.46), p(0.66)),
    img.Point(p(0.28), p(0.84)),
  ], color: white);
  for (final x in [0.36, 0.50, 0.64]) {
    img.fillCircle(canvas, x: p(x).round(), y: p(0.47).round(), radius: (s * scale * 0.055).round(), color: indigo);
  }
}

img.Image render(int size, {required bool background, required double scale, bool square = false}) {
  const ss = 4; // draw big, then shrink: smooth edges
  final big = img.Image(width: size * ss, height: size * ss, numChannels: 4);
  img.fill(big, color: clear);
  if (background && square) {
    img.fill(big, color: indigo);
  } else if (background) {
    img.fillCircle(big, x: big.width ~/ 2, y: big.height ~/ 2, radius: big.width ~/ 2, color: indigo);
  }
  drawBubble(big, scale);
  return img.copyResize(big, width: size, height: size, interpolation: img.Interpolation.average);
}

void main() {
  const res = 'android/app/src/main/res';
  const legacy = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
  for (final MapEntry(key: dpi, value: size) in legacy.entries) {
    File('$res/mipmap-$dpi/ic_launcher.png')
        .writeAsBytesSync(img.encodePng(render(size, background: true, scale: 1.0)));
    // Adaptive icons are 108dp with a 72dp safe zone: shrink the drawing to 2/3.
    final fg = (size * 108 / 48).round();
    File('$res/mipmap-$dpi/ic_launcher_foreground.png')
        .writeAsBytesSync(img.encodePng(render(fg, background: false, scale: 0.66)));
  }
  // Google Play wants a 512×512 square icon and rounds the corners itself.
  File('docs/play/icon-512.png')
    ..createSync(recursive: true)
    ..writeAsBytesSync(img.encodePng(render(512, background: true, scale: 0.9, square: true)));
  stdout.writeln('icons written');
}
