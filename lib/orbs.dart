import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class Orb {
  final String code;
  String label;
  Orb(this.code, this.label);
  Map<String, dynamic> toJson() => {'code': code, 'label': label};
  factory Orb.fromJson(Map<String, dynamic> j) => Orb(j['code'] as String, (j['label'] as String?) ?? j['code'] as String);
}

class OrbStore {
  static const _key = 'orbs';
  static Future<List<Orb>> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null) return [];
    return (jsonDecode(raw) as List).map((e) => Orb.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<void> save(List<Orb> orbs) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(orbs.map((o) => o.toJson()).toList()));
  }
}

/// Giống normalizeCode() trên web: chữ hoa, chỉ giữ A-Z 0-9 _ -
String normalizeCode(String raw) => raw.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9_-]'), '');

/// Nhận link QR (https://.../?code=SPHERE-2026-01, ?id=, ?product=, #/CODE) hoặc chính mã sản phẩm.
String? parseOrbCode(String raw) {
  final text = raw.trim();
  String? candidate;
  final uri = Uri.tryParse(text);
  if (uri != null && uri.hasScheme) {
    candidate = uri.queryParameters['code'] ?? uri.queryParameters['id'] ?? uri.queryParameters['product'];
    if (candidate == null && uri.fragment.startsWith('/')) candidate = uri.fragment.substring(1);
  } else {
    candidate = text;
  }
  if (candidate == null) return null;
  final code = normalizeCode(candidate);
  return RegExp(r'^[A-Z0-9_-]{3,40}$').hasMatch(code) ? code : null;
}
