import 'dart:convert';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

// Phải trùng với ORB_SVC_UUID / ORB_CHR_UUID trong ble_provision.h
final Guid kOrbService = Guid('7d1a0001-5a3c-4f6e-9a21-0b0d0c0e0f01');
final Guid kOrbConfigChar = Guid('7d1a0002-5a3c-4f6e-9a21-0b0d0c0e0f01');

/// Quét các quả cầu đang ở chế độ cài đặt (5 phút đầu sau khi cấp nguồn).
Future<List<ScanResult>> scanOrbs({Duration timeout = const Duration(seconds: 6)}) async {
  if (!await FlutterBluePlus.isSupported) throw Exception('Thiết bị này không hỗ trợ Bluetooth');
  await FlutterBluePlus.startScan(withServices: [kOrbService], timeout: timeout);
  await FlutterBluePlus.isScanning.where((s) => s == false).first;
  return FlutterBluePlus.lastScanResults;
}

String orbName(ScanResult r) => r.advertisementData.advName.isNotEmpty ? r.advertisementData.advName : r.device.remoteId.str;

/// Gửi WiFi + mã sản phẩm cho quả cầu.
Future<void> sendWifiConfig(BluetoothDevice d, String ssid, String pass, String code) async {
  await d.connect(timeout: const Duration(seconds: 15));
  try {
    try {
      await d.requestMtu(247);
    } catch (_) {} // iOS tự thương lượng MTU
    final services = await d.discoverServices();
    final svc = services.firstWhere((s) => s.uuid == kOrbService, orElse: () => throw Exception('Không thấy dịch vụ cài đặt'));
    final ch = svc.characteristics.firstWhere((c) => c.uuid == kOrbConfigChar, orElse: () => throw Exception('Không thấy kênh cài đặt'));
    await ch.write(utf8.encode('ORB1\n$ssid\n$pass\n$code'), allowLongWrite: true);
  } finally {
    await d.disconnect();
  }
}
