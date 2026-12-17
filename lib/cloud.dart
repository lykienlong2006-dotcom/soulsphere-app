import 'dart:math';
import 'dart:typed_data';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'config.dart';

class MediaItem {
  final String id, name, mime, url, storagePath, code;
  final int order;
  MediaItem(this.id, this.name, this.mime, this.url, this.storagePath, this.order, this.code);
  bool get isVideo => mime.startsWith('video/');
  factory MediaItem.fromRow(Map<String, dynamic> r) => MediaItem(
        r['id'] as String, r['name'] as String, r['mime_type'] as String, r['public_url'] as String,
        r['storage_path'] as String, (r['sort_order'] as num).toInt(), r['product_code'] as String);
}

/// Dùng đúng bảng sphere_media / sphere_settings và bucket sphere-media của web.
class Cloud {
  static Map<String, String> _h([Map<String, String>? extra]) =>
      {'apikey': kAnonKey, 'Authorization': 'Bearer $kAnonKey', ...?extra};
  static Uri _u(String p) => Uri.parse('$kSupabaseUrl$p');

  static Future<List<MediaItem>> list(String code) async {
    final r = await http.get(
        _u('/rest/v1/sphere_media?product_code=eq.${Uri.encodeComponent(code)}&order=sort_order.asc,created_at.asc'),
        headers: _h());
    if (r.statusCode != 200) throw Exception('Không đọc được danh sách (${r.statusCode})');
    return (jsonDecode(utf8.decode(r.bodyBytes)) as List).map((e) => MediaItem.fromRow(e as Map<String, dynamic>)).toList();
  }

  static Future<int> zoom(String code) async {
    try {
      final r = await http.get(_u('/rest/v1/sphere_settings?product_code=eq.${Uri.encodeComponent(code)}&select=zoom&limit=1'), headers: _h());
      if (r.statusCode == 200) {
        final rows = jsonDecode(r.body) as List;
        if (rows.isNotEmpty) return (rows.first['zoom'] as num).toInt();
      }
    } catch (_) {}
    return 100;
  }

  static Future<void> _put(String path, Uint8List data, String mime) async {
    final r = await http
        .post(_u('/storage/v1/object/$kBucket/$path'), headers: _h({'Content-Type': mime, 'x-upsert': 'true'}), body: data)
        .timeout(const Duration(minutes: 5));
    if (r.statusCode != 200) throw Exception('Tải tệp lên thất bại (${r.statusCode}): ${r.body}');
  }

  static String _rand5() {
    const c = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final r = Random();
    return List.generate(5, (_) => c[r.nextInt(c.length)]).join();
  }

  /// Giống CloudSync.uploadMedia của web, thêm bản nhỏ cho quả cầu tại CODE/orb/ID.(jpg|mjpeg).
  /// Bản cho quả cầu được tải TRƯỚC khi tạo dòng trong bảng, để ESP32 thấy dòng là có sẵn tệp.
  static Future<void> upload({
    required String code,
    required String name,
    required String mime,
    required Uint8List original,
    Uint8List? orbJpg,
    Uint8List? orbMjpeg,
    required int order,
  }) async {
    final safe = name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final id = '$code-${DateTime.now().millisecondsSinceEpoch}-${_rand5()}';
    final path = '$code/$id-$safe';
    await _put(path, original, mime);
    if (orbJpg != null) await _put('$code/orb/$id.jpg', orbJpg, 'image/jpeg');
    if (orbMjpeg != null) await _put('$code/orb/$id.mjpeg', orbMjpeg, 'application/octet-stream');
    final row = {
      'id': id, 'product_code': code, 'name': name, 'mime_type': mime, 'size_bytes': original.length,
      'public_url': '$kSupabaseUrl/storage/v1/object/public/$kBucket/$path', 'storage_path': path, 'sort_order': order,
    };
    final r = await http.post(_u('/rest/v1/sphere_media'),
        headers: _h({'Content-Type': 'application/json', 'Prefer': 'return=minimal'}), body: jsonEncode(row));
    if (r.statusCode >= 300) throw Exception('Lưu thông tin lên Cloud thất bại (${r.statusCode})');
  }

  static Future<void> delete(MediaItem m) async {
    for (final p in [m.storagePath, '${m.code}/orb/${m.id}.jpg', '${m.code}/orb/${m.id}.mjpeg']) {
      try {
        await http.delete(_u('/storage/v1/object/$kBucket/$p'), headers: _h());
      } catch (_) {}
    }
    await http.delete(_u('/rest/v1/sphere_media?id=eq.${Uri.encodeComponent(m.id)}'), headers: _h());
  }
}
