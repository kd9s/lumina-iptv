import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:intl/intl.dart';

String hashPin(String pin) {
  final bytes = utf8.encode('lumina-iptv-flutter-pin::${pin.trim()}');
  return sha256.convert(bytes).toString();
}

String formatDurationSeconds(int totalSeconds) {
  if (totalSeconds <= 0) return '00:00';
  final h = totalSeconds ~/ 3600;
  final m = (totalSeconds % 3600) ~/ 60;
  final s = totalSeconds % 60;
  if (h > 0) {
    return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

String formatDurationObj(Duration d) => formatDurationSeconds(d.inSeconds);

String formatClockMs(int timestampMs, String lang) {
  if (timestampMs <= 0) return '';
  final dt = DateTime.fromMillisecondsSinceEpoch(timestampMs);
  return DateFormat('HH:mm', lang == 'ar' ? 'ar' : 'en').format(dt);
}

String formatExpDate(String? raw, String lang) {
  if (raw == null || raw.trim().isEmpty) return '—';
  final numVal = int.tryParse(raw.trim());
  if (numVal == null || numVal <= 0) return raw;
  final dt = DateTime.fromMillisecondsSinceEpoch(
    numVal > 1000000000000 ? numVal : numVal * 1000,
  );
  return DateFormat('yMMMd', lang == 'ar' ? 'ar' : 'en').format(dt);
}

String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB'];
  double val = bytes.toDouble();
  int idx = 0;
  while (val >= 1024 && idx < units.length - 1) {
    val /= 1024;
    idx++;
  }
  return '${val.toStringAsFixed(1)} ${units[idx]}';
}
