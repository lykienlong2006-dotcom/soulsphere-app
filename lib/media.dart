import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:ffmpeg_kit_flutter_new_min/ffmpeg_kit.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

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

/// Video -> MJPEG 240x240 (nhiều JPEG nối nhau, đúng định dạng .mjpeg mà firmware đọc), bằng FFmpeg.
/// Lấy tối đa [maxSeconds] giây đầu, [fps] khung/giây, cắt vuông giữa theo zoom.
Future<Uint8List> videoToOrbMjpeg(String path, int zoom, {int fps = 15, int maxSeconds = 8}) async {
  final out = '${Directory.systemTemp.path}/orb_${DateTime.now().millisecondsSinceEpoch}.mjpeg';
  final z = (zoom <= 100 ? 1.0 : zoom / 100.0).toStringAsFixed(2);
  final side = "trunc(min(iw,ih)/$z/2)*2";
  final vf = "fps=$fps,crop='$side':'$side',scale=$kOrbSize:$kOrbSize:flags=area,format=yuvj420p";
  final cmd = '-y -i "$path" -t $maxSeconds -an -vf "$vf" -q:v 6 -f mjpeg "$out"';
  final session = await FFmpegKit.execute(cmd);
  final file = File(out);
  try {
    if (!await file.exists() || await file.length() < 100) {
      final log = (await session.getOutput()) ?? '';
      throw Exception('FFmpeg không đổi được video. ${log.length > 300 ? log.substring(log.length - 300) : log}');
    }
    return await file.readAsBytes();
  } finally {
    if (await file.exists()) await file.delete();
  }
}
