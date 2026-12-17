import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'ble_setup.dart';
import 'cloud.dart';
import 'config.dart';
import 'media.dart';
import 'orbs.dart';

void main() => runApp(const SoulSphereApp());

class SoulSphereApp extends StatelessWidget {
  const SoulSphereApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'SoulSphere',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFF0B35A), brightness: Brightness.dark),
          scaffoldBackgroundColor: const Color(0xFF0B1020),
          useMaterial3: true,
        ),
        home: const HomePage(),
      );
}

void toast(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

// ============ Danh sách quả cầu ============
class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Orb> orbs = [];
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final o = await OrbStore.load();
    if (mounted) setState(() => orbs = o);
  }

  Future<void> _add(String code) async {
    if (orbs.any((o) => o.code == code)) {
      if (mounted) toast(context, 'Quả cầu $code đã có trong danh sách');
      return;
    }
    final ctrl = TextEditingController(text: code);
    final label = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Quả cầu $code'),
        content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'Tên gợi nhớ')),
        actions: [TextButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: const Text('Lưu'))],
      ),
    );
    if (label == null) return;
    orbs.add(Orb(code, label.isEmpty ? code : label));
    await OrbStore.save(orbs);
    _load();
  }

  Future<void> _scan() async {
    final raw = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => const ScanPage()));
    if (raw == null) return;
    final code = parseOrbCode(raw);
    if (code == null) {
      if (mounted) toast(context, 'Mã QR không phải của SoulSphere');
      return;
    }
    await _add(code);
  }

  Future<void> _typeCode() async {
    final ctrl = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Nhập mã sản phẩm'),
        content: TextField(controller: ctrl, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(hintText: 'SPHERE-2026-01')),
        actions: [TextButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Thêm'))],
      ),
    );
    if (raw == null) return;
    final code = parseOrbCode(raw);
    if (code == null) {
      if (mounted) toast(context, 'Mã không hợp lệ (3-40 ký tự A-Z, 0-9, -, _)');
      return;
    }
    await _add(code);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('SoulSphere'), actions: [
          IconButton(icon: const Icon(Icons.keyboard), tooltip: 'Nhập mã', onPressed: _typeCode),
        ]),
        floatingActionButton: FloatingActionButton.extended(
            onPressed: _scan, icon: const Icon(Icons.qr_code_scanner), label: const Text('Quét QR')),
        body: orbs.isEmpty
            ? const Center(child: Padding(padding: EdgeInsets.all(32), child: Text('Chưa có quả cầu nào.\nBấm "Quét QR" và quét mã trên đế gỗ.', textAlign: TextAlign.center)))
            : ListView(
                children: [
                  for (final o in orbs)
                    Dismissible(
                      key: ValueKey(o.code),
                      direction: DismissDirection.endToStart,
                      background: Container(color: Colors.red.shade900, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 24), child: const Icon(Icons.delete)),
                      onDismissed: (_) async {
                        orbs.removeWhere((x) => x.code == o.code);
                        await OrbStore.save(orbs);
                        _load();
                      },
                      child: ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.blur_circular)),
                        title: Text(o.label),
                        subtitle: Text(o.code),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrbPage(orb: o))),
                      ),
                    ),
                ],
              ),
      );
}

// ============ Quét QR ============
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  bool _done = false;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Quét mã QR trên đế gỗ')),
        body: MobileScanner(onDetect: (capture) {
          if (_done) return;
          for (final b in capture.barcodes) {
            final v = b.rawValue;
            if (v != null && parseOrbCode(v) != null) {
              _done = true;
              Navigator.pop(context, v);
              return;
            }
          }
        }),
      );
}

// ============ Một quả cầu: xem, gửi ảnh/video, xoá ============
class OrbPage extends StatefulWidget {
  final Orb orb;
  const OrbPage({super.key, required this.orb});
  @override
  State<OrbPage> createState() => _OrbPageState();
}

class _OrbPageState extends State<OrbPage> {
  List<MediaItem> items = [];
  bool loading = true;
  String? busyMsg;
  double? progress;
  String get code => widget.orb.code;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final l = await Cloud.list(code);
      if (mounted) setState(() { items = l; loading = false; });
    } catch (e) {
      if (mounted) { setState(() => loading = false); toast(context, '$e'); }
    }
  }

  int get _nextOrder => items.isEmpty ? 0 : items.map((e) => e.order).reduce((a, b) => a > b ? a : b) + 1;

  Future<void> _guard(Future<void> Function() job) async {
    setState(() { busyMsg = 'Đang xử lý...'; progress = null; });
    try {
      await job();
      if (mounted) toast(context, 'Xong! Quả cầu sẽ nhận trong vòng khoảng 1 phút.');
    } catch (e) {
      if (mounted) toast(context, 'Lỗi: $e');
    } finally {
      if (mounted) setState(() { busyMsg = null; progress = null; });
      _reload();
    }
  }

  Future<void> _sendPhotos() async {
    final files = await ImagePicker().pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 88);
    if (files.isEmpty) return;
    await _guard(() async {
      final zoom = await Cloud.zoom(code);
      var order = _nextOrder;
      for (var i = 0; i < files.length; i++) {
        setState(() { busyMsg = 'Ảnh ${i + 1}/${files.length}'; progress = i / files.length; });
        final bytes = await files[i].readAsBytes();
        final orb = await photoToOrbJpeg(bytes, zoom);
        final lower = files[i].path.toLowerCase();
        await Cloud.upload(
          code: code, name: files[i].name, order: order++, original: bytes, orbJpg: orb,
          mime: lower.endsWith('.png') ? 'image/png' : 'image/jpeg',
        );
      }
    });
  }

  Future<void> _sendVideo() async {
    final x = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (x == null) return;
    await _guard(() async {
      final f = File(x.path);
      if (await f.length() > kMaxUploadBytes) throw Exception('Video lớn hơn 50 MB, hãy chọn video ngắn hơn');
      final zoom = await Cloud.zoom(code);
      final mjpeg = await videoToOrbMjpeg(x.path, zoom, onProgress: (p) {
        if (mounted) setState(() { busyMsg = 'Chuyển video cho quả cầu ${(p * 100).round()}%'; progress = p; });
      });
      setState(() { busyMsg = 'Đang tải video lên...'; progress = null; });
      await Cloud.upload(
        code: code, name: x.name, order: _nextOrder, original: await f.readAsBytes(),
        orbMjpeg: mjpeg, mime: x.mimeType ?? 'video/mp4',
      );
    });
  }

  Future<void> _delete(MediaItem m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Xoá tệp này?'),
        content: Text(m.name),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Huỷ')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Xoá')),
        ],
      ),
    );
    if (ok != true) return;
    await _guard(() => Cloud.delete(m));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.orb.label), actions: [
          IconButton(icon: const Icon(Icons.wifi), tooltip: 'Cài WiFi qua Bluetooth', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => WifiSetupPage(orb: widget.orb)))),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _reload),
        ]),
        body: Column(children: [
          if (busyMsg != null) ...[LinearProgressIndicator(value: progress), Padding(padding: const EdgeInsets.all(8), child: Text(busyMsg!))],
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                    ? const Center(child: Text('Chưa có ảnh hoặc video nào.'))
                    : GridView.builder(
                        padding: const EdgeInsets.all(12),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 10, crossAxisSpacing: 10),
                        itemCount: items.length,
                        itemBuilder: (_, i) {
                          final m = items[i];
                          return GestureDetector(
                            onLongPress: busyMsg == null ? () => _delete(m) : null,
                            child: ClipOval(
                              child: m.isVideo
                                  ? Container(color: Colors.black54, child: const Icon(Icons.play_circle_outline, size: 40))
                                  : Image.network(m.url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image)),
                            ),
                          );
                        },
                      ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(child: FilledButton.icon(onPressed: busyMsg == null ? _sendPhotos : null, icon: const Icon(Icons.photo_library), label: const Text('Gửi ảnh'))),
                const SizedBox(width: 12),
                Expanded(child: FilledButton.tonalIcon(onPressed: busyMsg == null ? _sendVideo : null, icon: const Icon(Icons.videocam), label: const Text('Gửi video'))),
              ]),
            ),
          ),
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Nhấn giữ một ảnh để xoá', style: TextStyle(fontSize: 12, color: Colors.white54))),
        ]),
      );
}

// ============ Cài WiFi cho quả cầu qua Bluetooth ============
class WifiSetupPage extends StatefulWidget {
  final Orb orb;
  const WifiSetupPage({super.key, required this.orb});
  @override
  State<WifiSetupPage> createState() => _WifiSetupPageState();
}

class _WifiSetupPageState extends State<WifiSetupPage> {
  final ssid = TextEditingController();
  final pass = TextEditingController();
  String status = 'Bật nguồn quả cầu (trong 5 phút đầu), nhập WiFi nhà rồi bấm Gửi.';
  bool busy = false;

  Future<void> _send() async {
    if (ssid.text.isEmpty) { setState(() => status = 'Hãy nhập tên WiFi'); return; }
    setState(() { busy = true; status = 'Đang tìm quả cầu qua Bluetooth...'; });
    try {
      final found = await scanOrbs();
      if (found.isEmpty) throw Exception('Không thấy quả cầu. Hãy tắt/bật nguồn quả cầu rồi thử lại, để điện thoại gần quả cầu.');
      ScanResult target = found.first;
      if (found.length > 1 && mounted) {
        final pick = await showDialog<ScanResult>(
          context: context,
          builder: (c) => SimpleDialog(
            title: const Text('Chọn quả cầu (xem mã trên màn hình)'),
            children: [for (final r in found) SimpleDialogOption(onPressed: () => Navigator.pop(c, r), child: Text(orbName(r)))],
          ),
        );
        if (pick == null) { setState(() { busy = false; status = 'Đã huỷ'; }); return; }
        target = pick;
      }
      setState(() => status = 'Đang gửi cho ${orbName(target)}...');
      await sendWifiConfig(target.device, ssid.text, pass.text, widget.orb.code);
      setState(() => status = 'Đã gửi! Quả cầu sẽ kết nối WiFi và tải ảnh trong khoảng 1 phút.');
    } catch (e) {
      setState(() => status = 'Lỗi: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('Cài WiFi - ${widget.orb.code}')),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(controller: ssid, decoration: const InputDecoration(labelText: 'Tên WiFi (2.4 GHz)')),
            TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'Mật khẩu WiFi')),
            const SizedBox(height: 16),
            FilledButton.icon(onPressed: busy ? null : _send, icon: const Icon(Icons.bluetooth), label: const Text('Gửi cho quả cầu')),
            const SizedBox(height: 16),
            Text(status),
          ]),
        ),
      );
}
