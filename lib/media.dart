import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:video_player/video_player.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

const int kOrbSize = 240; // LCD tròn GC9A01

// args: [Uint8List bytes, int zoomPercent, int quality]
Uint8List _squareJob(List<dynamic> a) {
  final decoded = img.decodeImage(a[0] as Uint8List);
  if (decoded == null) throw Exception('Không đọc được ảnh');
  final src = img.bakeOrientation(decoded);
  final zoom = max(1.0, (a[1] as int) / 100.0); // giống web: cạnh cắt = cạnh ngắn / zoom
  final side = (min(src.width, src.height) / zoom).round();
  final x = (src.width - side) ~/ 2, y = (src.height - side) ~/ 2;
  final cropped = img.copyCrop(src, x: x, y: y, width: side, height: side);
  final resized = img.copyResize(cropped, width: kOrbSize, height: kOrbSize, interpolation: img.Interpolation.average);
  return Uint8List.fromList(img.encodeJpg(resized, quality: a[2] as int));
}

/// Ảnh -> JPEG 240x240 (cắt vuông giữa, có zoom) cho ESP32.
Future<Uint8List> photoToOrbJpeg(Uint8List bytes, int zoom) => compute(_squareJob, [bytes, zoom, 88]);

/// Video -> MJPEG 240x240 (nhiều JPEG nối nhau, đúng định dạng .mjpeg mà firmware đọc).
/// Lấy tối đa [maxSeconds] giây đầu, [fps] khung/giây.
Future<Uint8List> videoToOrbMjpeg(String path, int zoom,
    {int fps = 15, int maxSeconds = 8, void Function(double)? onProgress}) async {
  final c = VideoPlayerController.file(File(path));
  await c.initialize();
  final durMs = c.value.duration.inMilliseconds;
  await c.dispose();
  final totalMs = min(durMs, maxSeconds * 1000);
  final frames = max(1, (totalMs * fps / 1000).floor());
  final out = BytesBuilder(copy: false);
  for (var i = 0; i < frames; i++) {
    final data = await VideoThumbnail.thumbnailData(
      video: path,
      imageFormat: ImageFormat.JPEG,
      timeMs: (i * 1000 / fps).round(),
      maxWidth: 480,
      quality: 85,
    );
    if (data == null) break;
    out.add(await compute(_squareJob, [data, zoom, 78]));
    onProgress?.call((i + 1) / frames);
  }
  final bytes = out.takeBytes();
  if (bytes.isEmpty) throw Exception('Không trích được khung hình từ video');
  return bytes;
}
