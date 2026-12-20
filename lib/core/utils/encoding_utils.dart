import 'dart:convert';
import 'dart:typed_data';

/// Invisible Unicode BiDi marks (RLM/LRM/ALM/isolates), zero-width chars, and BOM
/// commonly injected by WhatsApp, Telegram, or iOS Notes when copying URLs in Arabic.
final RegExp _invisibleBidiRegex = RegExp(
  r'[\u061C\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF]',
);

/// Removes invisible directional/zero-width characters and trims whitespace.
String sanitizeInputText(String raw) =>
    raw.replaceAll(_invisibleBidiRegex, '').trim();

/// Removes invisible directional/zero-width characters and stray whitespace from URLs.
String sanitizeUrlInput(String raw) =>
    raw.replaceAll(_invisibleBidiRegex, '').replaceAll(RegExp(r'\s+'), '').trim();

/// Official Unicode Consortium Windows-1256 (Arabic ANSI) codepoint table for bytes 0x80..0xFF.
const List<int> _windows1256Table = <int>[
  0x20AC, 0x067E, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, // 80-87
  0x02C6, 0x2030, 0x0679, 0x2039, 0x0152, 0x0686, 0x0698, 0x0688, // 88-8F
  0x06AF, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, // 90-97
  0x06A9, 0x2122, 0x0691, 0x203A, 0x0153, 0x200C, 0x200D, 0x06BA, // 98-9F
  0x00A0, 0x060C, 0x00A2, 0x00A3, 0x00A4, 0x00A5, 0x00A6, 0x00A7, // A0-A7
  0x00A8, 0x00A9, 0x06BE, 0x00AB, 0x00AC, 0x00AD, 0x00AE, 0x00AF, // A8-AF
  0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7, // B0-B7
  0x00B8, 0x00B9, 0x061B, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x061F, // B8-BF
  0x06C1, 0x0621, 0x0622, 0x0623, 0x0624, 0x0625, 0x0626, 0x0627, // C0-C7
  0x0628, 0x0629, 0x062A, 0x062B, 0x062C, 0x062D, 0x062E, 0x062F, // C8-CF
  0x0630, 0x0631, 0x0632, 0x0633, 0x0634, 0x0635, 0x0636, 0x00D7, // D0-D7
  0x0637, 0x0638, 0x0639, 0x063A, 0x0640, 0x0641, 0x0642, 0x0643, // D8-DF
  0x00E0, 0x0644, 0x00E2, 0x0645, 0x0646, 0x0647, 0x0648, 0x00E7, // E0-E7
  0x00E8, 0x00E9, 0x00EA, 0x00EB, 0x0649, 0x064A, 0x00EE, 0x00EF, // E8-EF
  0x064B, 0x064C, 0x064D, 0x064E, 0x00F4, 0x064F, 0x0650, 0x00F7, // F0-F7
  0x0651, 0x00F9, 0x0652, 0x00FB, 0x00FC, 0x200E, 0x200F, 0x06D2, // F8-FF
];

class DecodedTextResult {
  final String text;
  final String detectedEncoding;

  const DecodedTextResult({
    required this.text,
    required this.detectedEncoding,
  });
}

String decodeWindows1256(Uint8List bytes) {
  final buffer = StringBuffer();
  for (int i = 0; i < bytes.length; i++) {
    final b = bytes[i];
    if (b < 0x80) {
      buffer.writeCharCode(b);
    } else {
      buffer.writeCharCode(_windows1256Table[b - 0x80]);
    }
  }
  return buffer.toString();
}

/// Decodes raw subtitle or M3U bytes supporting UTF-8 and Arabic Windows-1256.
DecodedTextResult decodeTextBytes(Uint8List bytes, {String encoding = 'auto'}) {
  // Strip UTF-8 BOM if present
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    return DecodedTextResult(
      text: utf8.decode(bytes.sublist(3), allowMalformed: true),
      detectedEncoding: 'utf-8',
    );
  }

  if (encoding == 'windows-1256') {
    return DecodedTextResult(
      text: decodeWindows1256(bytes),
      detectedEncoding: 'windows-1256',
    );
  }

  if (encoding == 'utf-8') {
    return DecodedTextResult(
      text: utf8.decode(bytes, allowMalformed: true),
      detectedEncoding: 'utf-8',
    );
  }

  // Auto mode: strict UTF-8 validation first; fall back to Arabic Windows-1256 on invalid sequences
  try {
    final decoded = utf8.decode(bytes, allowMalformed: false);
    return DecodedTextResult(text: decoded, detectedEncoding: 'utf-8');
  } on FormatException {
    return DecodedTextResult(
      text: decodeWindows1256(bytes),
      detectedEncoding: 'windows-1256',
    );
  }
}

final RegExp _arabicRegex = RegExp(r'[\u0600-\u06FF]');
final RegExp _srtTimeRegex = RegExp(
  r'^(\d{1,2}:\d{2}:\d{2})[,.](\d{3})\s*-->\s*(\d{1,2}:\d{2}:\d{2})[,.](\d{3})(.*)$',
);

/// Normalizes SRT/VTT subtitle text to clean WebVTT with Unicode RLE embedding
/// for Arabic lines so punctuation renders cleanly in libmpv & Flutter overlays.
String normalizeToWebVtt(String rawText) {
  final normalized = rawText.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
  final lines = normalized.split('\n');
  final isAlreadyVtt =
      lines.isNotEmpty && lines.first.trim().toUpperCase().startsWith('WEBVTT');

  final out = <String>[if (!isAlreadyVtt) ...['WEBVTT', '']];

  for (int i = 0; i < lines.length; i++) {
    final line = lines[i];
    final trimmed = line.trim();

    // Skip numeric cue indices in SRT
    if (!isAlreadyVtt &&
        RegExp(r'^\d+$').hasMatch(trimmed) &&
        i + 1 < lines.length &&
        _srtTimeRegex.hasMatch(lines[i + 1].trim())) {
      continue;
    }

    final match = _srtTimeRegex.firstMatch(trimmed);
    if (match != null) {
      final start = match.group(1)!.length == 7 ? '0${match.group(1)}' : match.group(1)!;
      final end = match.group(3)!.length == 7 ? '0${match.group(3)}' : match.group(3)!;
      out.add('$start.${match.group(2)} --> $end.${match.group(4)}${match.group(5) ?? ''}');
      continue;
    }

    if (_arabicRegex.hasMatch(line) &&
        !trimmed.startsWith('WEBVTT') &&
        !trimmed.startsWith('NOTE')) {
      out.add('\u202B$line\u202C');
    } else {
      out.add(line);
    }
  }

  return out.join('\n');
}
