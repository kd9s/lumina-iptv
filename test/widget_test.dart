import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_iptv/core/utils/crypto_utils.dart';
import 'package:lumina_iptv/core/utils/encoding_utils.dart';
import 'package:lumina_iptv/data/services/epg_parser.dart';
import 'package:lumina_iptv/data/services/m3u_parser.dart';

void main() {
  test('Decodes Arabic Windows-1256 bytes automatically and converts SRT to WebVTT RTL', () {
    // "مرحبا بكم" encoded in Windows-1256 (Arabic ANSI)
    final win1256Bytes = Uint8List.fromList([
      0xE3, 0xD1, 0xCD, 0xC8, 0xC7, 0x20, 0xC8, 0xDF, 0xE3,
    ]);

    final autoDecoded = decodeTextBytes(win1256Bytes, encoding: 'auto');
    expect(autoDecoded.detectedEncoding, 'windows-1256');
    expect(autoDecoded.text, 'مرحبا بكم');

    const srt = '1\n00:00:01,000 --> 00:00:04,500\nأهلاً وسهلاً في لومينا IPTV!\n';
    final vtt = normalizeToWebVtt(srt);
    expect(vtt.startsWith('WEBVTT'), isTrue);
    expect(vtt.contains('00:00:01.000 --> 00:00:04.500'), isTrue);
    expect(vtt.contains('\u202Bأهلاً وسهلاً في لومينا IPTV!\u202C'), isTrue);
  });

  test('Parses 25,000-channel M3U playlist quickly with categories, movies, series & EPG URL', () {
    final buf = StringBuffer('#EXTM3U url-tvg="http://epg.example.com/guide.xml"\n');
    for (int i = 1; i <= 25000; i++) {
      buf.writeln(
        '#EXTINF:-1 tvg-id="ch$i" group-title="Cat ${i % 120}",قناة عربية $i',
      );
      buf.writeln('http://iptv.example.com/live/user/pass/$i.m3u8');
    }
    buf.writeln('#EXTINF:-1 group-title="Movies",Inception (2010)');
    buf.writeln('http://iptv.example.com/movie/user/pass/99.mkv');
    buf.writeln('#EXTINF:-1 group-title="Series",Breaking Bad S01E01 - Pilot');
    buf.writeln('http://iptv.example.com/series/user/pass/101.mp4');

    final sw = Stopwatch()..start();
    final catalog = M3uParser.parse(buf.toString(), 'prof-1');
    sw.stop();

    expect(catalog.detectedEpgUrl, 'http://epg.example.com/guide.xml');
    expect(catalog.liveChannels.length, 25000);
    expect(catalog.liveCategories.length, 120);
    expect(
      catalog.liveChannels.first.fallbackUrl,
      'http://iptv.example.com/live/user/pass/1.ts',
    );
    expect(catalog.movies.length, 1);
    expect(catalog.movies.first.year, '2010');
    expect(catalog.series.length, 1);
    expect(catalog.series.first.seasons?.first.episodes.length, 1);
    expect(sw.elapsedMilliseconds, lessThan(4000));
  });

  test('Parses XMLTV EPG and computes current/next Arabic programs with progress', () {
    String fmt(DateTime d) {
      final u = d.toUtc();
      return '${u.year}'
          '${u.month.toString().padLeft(2, '0')}'
          '${u.day.toString().padLeft(2, '0')}'
          '${u.hour.toString().padLeft(2, '0')}'
          '${u.minute.toString().padLeft(2, '0')}'
          '${u.second.toString().padLeft(2, '0')} +0000';
    }

    final now = DateTime.now();
    final s1 = now.subtract(const Duration(minutes: 15));
    final e1 = now.add(const Duration(minutes: 45));
    final e2 = now.add(const Duration(minutes: 105));

    final xml = '''
<tv>
  <programme start="${fmt(s1)}" stop="${fmt(e1)}" channel="aljaz.ar">
    <title lang="ar">نشرة الأخبار الرئيسية</title>
    <desc lang="ar">تغطية مباشرة</desc>
  </programme>
  <programme start="${fmt(e1)}" stop="${fmt(e2)}" channel="aljaz.ar">
    <title lang="ar">ما وراء الخبر</title>
  </programme>
</tv>''';

    final epg = EpgParser.parseXmltv(xml, 'prof-1');
    final nowNext = EpgParser.getNowNextByIds(epg, tvgId: 'aljaz.ar');

    expect(nowNext.current?.title, 'نشرة الأخبار الرئيسية');
    expect(nowNext.next?.title, 'ما وراء الخبر');
    expect(nowNext.progressPercent, inInclusiveRange(20, 30));
  });

  test('Hashes parental PIN consistently with SHA-256 and formats durations', () {
    expect(hashPin('1234'), hashPin('1234'));
    expect(hashPin('1234'), isNot(hashPin('4321')));
    expect(formatDurationSeconds(3661), '1:01:01');
    expect(formatDurationSeconds(75), '01:15');
  });
}
