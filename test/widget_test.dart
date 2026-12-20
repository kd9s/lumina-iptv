import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_iptv/core/utils/crypto_utils.dart';
import 'package:lumina_iptv/core/utils/encoding_utils.dart';
import 'package:lumina_iptv/data/models/media_models.dart';
import 'package:lumina_iptv/data/models/playlist_profile.dart';
import 'package:lumina_iptv/data/models/sync_models.dart';
import 'package:lumina_iptv/data/models/user_state_models.dart';
import 'package:lumina_iptv/data/services/cloud_sync_service.dart';
import 'package:lumina_iptv/data/services/epg_parser.dart';
import 'package:lumina_iptv/data/services/m3u_parser.dart';
import 'package:lumina_iptv/data/services/xtream_client.dart';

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

  test('End-to-end encrypts/decrypts SyncPayload with AES-256-GCM and merges multi-device state cleanly', () async {
    final code = CloudSyncService.generateSyncCode();
    expect(CloudSyncService.isValidSyncCode(code), isTrue);

    final keys = await CloudSyncService.deriveKeys(code);
    expect(keys.vaultId.length, 64);
    expect(keys.authToken.length, 64);
    expect(keys.vaultId, isNot(keys.authToken));

    const profA = PlaylistProfile(
      id: 'p1',
      name: 'VIP IPTV',
      type: PlaylistType.xtream,
      serverUrl: 'http://iptv.local:8080',
      username: 'user1',
      password: 'secret_password',
      createdAt: 1000,
    );
    const profDeleted = PlaylistProfile(
      id: 'p2',
      name: 'Old List',
      type: PlaylistType.m3uUrl,
      m3uUrl: 'http://old.local/list.m3u',
      createdAt: 1000,
    );

    final local = SyncPayload(
      updatedAt: 2000,
      profiles: const [profA, profDeleted],
      activeProfileId: 'p1',
      favorites: const [
        FavoriteItem(
          key: 'p1:live:ch1',
          profileId: 'p1',
          itemId: 'ch1',
          kind: MediaKind.live,
          addedAt: 1500,
        ),
      ],
      watchHistory: const [
        WatchHistoryItem(
          key: 'p1:movie:m1',
          profileId: 'p1',
          itemId: 'm1',
          kind: PlayableKind.movie,
          title: 'Movie A',
          url: 'http://iptv.local/m1.mp4',
          currentSeconds: 120,
          durationSeconds: 3600,
          lastWatchedAt: 1500,
        ),
      ],
      settings: const AppSettings(language: 'ar'),
      metadata: const SyncMetadata(settingsUpdatedAt: 1500),
    );

    // Device 2 deleted profDeleted, added favorite ch2, watched Movie A further to 950s!
    final remote = SyncPayload(
      updatedAt: 3000,
      profiles: const [profA],
      activeProfileId: 'p1',
      favorites: const [
        FavoriteItem(
          key: 'p1:live:ch2',
          profileId: 'p1',
          itemId: 'ch2',
          kind: MediaKind.live,
          addedAt: 2500,
        ),
      ],
      watchHistory: const [
        WatchHistoryItem(
          key: 'p1:movie:m1',
          profileId: 'p1',
          itemId: 'm1',
          kind: PlayableKind.movie,
          title: 'Movie A',
          url: 'http://iptv.local/m1.mp4',
          currentSeconds: 950,
          durationSeconds: 3600,
          lastWatchedAt: 2800,
        ),
      ],
      settings: const AppSettings(language: 'en'),
      metadata: const SyncMetadata(
        deletedProfiles: {'p2': 2200},
        settingsUpdatedAt: 2600,
      ),
    );

    final merged = CloudSyncService.mergePayloads(local, remote);
    expect(merged.profiles.map((p) => p.id), ['p1']);
    expect(merged.favorites.map((f) => f.itemId).toSet(), {'ch1', 'ch2'});
    expect(merged.watchHistory.first.currentSeconds, 950);
    expect(merged.settings.language, 'en');

    // Encrypt & verify ciphertext hides credentials, then decrypt cleanly
    final envelope = await CloudSyncService.encryptPayload(merged, keys.encryptionKey);
    expect(envelope['ciphertext'].toString().contains('secret_password'), isFalse);

    final decrypted = await CloudSyncService.decryptEnvelope(envelope, keys.encryptionKey);
    expect(decrypted.profiles.first.password, 'secret_password');
    expect(decrypted.watchHistory.first.currentSeconds, 950);
    expect(decrypted.favorites.length, 2);
  });

  test('Strips invisible Arabic BiDi marks (RLM U+200F / LRM / BOM) pasted from WhatsApp/iOS', () {
    const pollutedUrl = '\u200Fhttp://example.xyz:2052/\u200E ';
    final clean = XtreamClient.normalizeServerUrl(pollutedUrl);
    expect(clean, 'http://example.xyz:2052');
    expect(Uri.parse('$clean/player_api.php').host, 'example.xyz');
    expect(sanitizeInputText('\u200F8754527981\u200B'), '8754527981');
    expect(
      CloudSyncService.normalizeSyncCode('\u200FLUMN-AB12-CD34-EF56\u200E'),
      'LUMN-AB12-CD34-EF56',
    );
  });

  test('Deduplicates same Xtream subscription added on two devices and remaps movie watch history', () {
    const winProfile = PlaylistProfile(
      id: 'prof-win-100',
      name: 'Saleh PC',
      type: PlaylistType.xtream,
      serverUrl: 'http://subspro.xyz:2052',
      username: 'user875',
      password: 'pw',
      createdAt: 1000,
    );
    const iosProfile = PlaylistProfile(
      id: 'prof-ios-200',
      name: 'Saleh iPhone',
      type: PlaylistType.xtream,
      serverUrl: 'http://subspro.xyz:2052/',
      username: 'user875',
      password: 'pw',
      createdAt: 2000,
    );

    final windowsLocal = SyncPayload(
      updatedAt: 2500,
      profiles: const [winProfile],
      activeProfileId: 'prof-win-100',
      favorites: const [],
      watchHistory: const [],
      settings: const AppSettings(),
      metadata: const SyncMetadata(),
    );

    final iphoneRemote = SyncPayload(
      updatedAt: 3500,
      profiles: const [iosProfile],
      activeProfileId: 'prof-ios-200',
      favorites: const [
        FavoriteItem(
          key: 'prof-ios-200:movie:xt-vod-99',
          profileId: 'prof-ios-200',
          itemId: 'xt-vod-99',
          kind: MediaKind.movie,
          addedAt: 3200,
        ),
      ],
      watchHistory: const [
        WatchHistoryItem(
          key: 'prof-ios-200:movie:xt-vod-99',
          profileId: 'prof-ios-200',
          itemId: 'xt-vod-99',
          kind: PlayableKind.movie,
          title: 'Interstellar',
          url: 'http://subspro.xyz:2052/movie/user875/pw/99.mp4',
          currentSeconds: 1425,
          durationSeconds: 7200,
          lastWatchedAt: 3400,
        ),
      ],
      settings: const AppSettings(),
      metadata: const SyncMetadata(),
    );

    final merged = CloudSyncService.mergePayloads(windowsLocal, iphoneRemote);
    expect(merged.profiles.length, 1);
    expect(merged.profiles.first.id, 'prof-win-100');
    expect(merged.activeProfileId, 'prof-win-100');
    expect(merged.watchHistory.length, 1);
    expect(merged.watchHistory.first.profileId, 'prof-win-100');
    expect(merged.watchHistory.first.title, 'Interstellar');
    expect(merged.watchHistory.first.currentSeconds, 1425);
    expect(merged.favorites.length, 1);
    expect(merged.favorites.first.profileId, 'prof-win-100');
  });
}
