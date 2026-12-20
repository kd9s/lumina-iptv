import '../models/epg_models.dart';
import '../models/media_models.dart';

class XmltvParseArgs {
  final String xmlText;
  final String profileId;

  const XmltvParseArgs({required this.xmlText, required this.profileId});
}

EpgData parseXmltvIsolate(XmltvParseArgs args) =>
    EpgParser.parseXmltv(args.xmlText, args.profileId);

class EpgParser {
  EpgParser._();

  static final RegExp _progRegex = RegExp(
    r'<programme\s+([^>]+)>([\s\S]*?)</programme>',
    caseSensitive: false,
  );
  static final RegExp _startAttr = RegExp(r'start="([^"]+)"', caseSensitive: false);
  static final RegExp _stopAttr = RegExp(r'stop="([^"]+)"', caseSensitive: false);
  static final RegExp _channelAttr = RegExp(r'channel="([^"]+)"', caseSensitive: false);
  static final RegExp _titleTag = RegExp(r'<title[^>]*>([\s\S]*?)</title>', caseSensitive: false);
  static final RegExp _descTag = RegExp(r'<desc[^>]*>([\s\S]*?)</desc>', caseSensitive: false);
  static final RegExp _catTag = RegExp(r'<category[^>]*>([\s\S]*?)</category>', caseSensitive: false);
  static final RegExp _tsRegex = RegExp(
    r'^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})(?:\s*([+-])(\d{2})(\d{2}))?',
  );

  static String decodeXmlEntities(String input) {
    return input
        .replaceAllMapped(RegExp(r'<!\[CDATA\[([\s\S]*?)\]\]>'), (m) => m.group(1)!)
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAllMapped(
          RegExp(r'&#(\d+);'),
          (m) => String.fromCharCode(int.parse(m.group(1)!)),
        )
        .replaceAllMapped(
          RegExp(r'&#x([0-9a-fA-F]+);'),
          (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
        )
        .trim();
  }

  static int parseXmltvTimestamp(String raw) {
    final m = _tsRegex.firstMatch(raw.trim());
    if (m == null) return 0;

    final utc = DateTime.utc(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
      int.parse(m.group(4)!),
      int.parse(m.group(5)!),
      int.parse(m.group(6)!),
    ).millisecondsSinceEpoch;

    final sign = m.group(7);
    if (sign == null) return utc;

    final tzH = int.parse(m.group(8)!);
    final tzM = int.parse(m.group(9)!);
    final offsetMs = (tzH * 60 + tzM) * 60000;
    return sign == '+' ? utc - offsetMs : utc + offsetMs;
  }

  static String normalizeKey(String key) => key.trim().toLowerCase();

  static EpgData parseXmltv(String xmlText, String profileId) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final minTime = now - 6 * 3600 * 1000;
    final maxTime = now + 48 * 3600 * 1000;
    final byChannel = <String, List<EpgProgram>>{};

    int counter = 0;
    for (final match in _progRegex.allMatches(xmlText)) {
      final attrs = match.group(1)!;
      final body = match.group(2)!;

      final startRaw = _startAttr.firstMatch(attrs)?.group(1);
      final stopRaw = _stopAttr.firstMatch(attrs)?.group(1);
      final channelRaw = _channelAttr.firstMatch(attrs)?.group(1);
      if (startRaw == null || stopRaw == null || channelRaw == null) continue;

      final startMs = parseXmltvTimestamp(startRaw);
      final stopMs = parseXmltvTimestamp(stopRaw);
      if (startMs == 0 || stopMs == 0 || stopMs < minTime || startMs > maxTime) {
        continue;
      }

      final titleRaw = _titleTag.firstMatch(body)?.group(1);
      if (titleRaw == null) continue;
      final title = decodeXmlEntities(titleRaw);
      if (title.isEmpty) continue;

      final descRaw = _descTag.firstMatch(body)?.group(1);
      final catRaw = _catTag.firstMatch(body)?.group(1);
      final key = normalizeKey(decodeXmlEntities(channelRaw));

      counter += 1;
      byChannel.putIfAbsent(key, () => []).add(
            EpgProgram(
              id: 'epg-$counter',
              channelId: key,
              title: title,
              description: descRaw != null ? decodeXmlEntities(descRaw) : null,
              category: catRaw != null ? decodeXmlEntities(catRaw) : null,
              startMs: startMs,
              stopMs: stopMs,
            ),
          );
    }

    for (final list in byChannel.values) {
      list.sort((a, b) => a.startMs.compareTo(b.startMs));
    }

    return EpgData(
      profileId: profileId,
      fetchedAt: now,
      programsByChannel: byChannel,
    );
  }

  static List<EpgProgram> getProgramsForChannel(
    EpgData? epg, {
    String? epgChannelId,
    String? tvgId,
    String? tvgName,
    String? name,
  }) {
    if (epg == null || epg.isEmpty) return const [];
    final candidates = [epgChannelId, tvgId, tvgName, name];
    for (final raw in candidates) {
      if (raw == null || raw.trim().isEmpty) continue;
      final found = epg.programsByChannel[normalizeKey(raw)];
      if (found != null && found.isNotEmpty) return found;
    }
    return const [];
  }

  static NowNextInfo getChannelNowNext(
    EpgData? epg,
    LiveChannel channel, {
    int? nowMs,
  }) {
    return getNowNextByIds(
      epg,
      epgChannelId: channel.epgChannelId,
      tvgId: channel.tvgId,
      tvgName: channel.tvgName,
      name: channel.name,
      nowMs: nowMs,
    );
  }

  static NowNextInfo getNowNextByIds(
    EpgData? epg, {
    String? epgChannelId,
    String? tvgId,
    String? tvgName,
    String? name,
    int? nowMs,
  }) {
    final programs = getProgramsForChannel(
      epg,
      epgChannelId: epgChannelId,
      tvgId: tvgId,
      tvgName: tvgName,
      name: name,
    );
    if (programs.isEmpty) return NowNextInfo.empty;

    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    EpgProgram? current;
    EpgProgram? next;

    for (int i = 0; i < programs.length; i++) {
      final p = programs[i];
      if (p.startMs <= now && p.stopMs > now) {
        current = p;
        next = (i + 1 < programs.length) ? programs[i + 1] : null;
        break;
      }
      if (p.startMs > now) {
        next = p;
        break;
      }
    }

    if (current == null) {
      return NowNextInfo(next: next);
    }

    final total = (current.stopMs - current.startMs).clamp(1, 1 << 31);
    final elapsed = (now - current.startMs).clamp(0, total);
    final progress = ((elapsed / total) * 100).round();
    final remMin = ((current.stopMs - now) / 60000).ceil().clamp(1, 9999);

    return NowNextInfo(
      current: current,
      next: next,
      progressPercent: progress,
      remainingMinutes: remMin,
    );
  }
}
