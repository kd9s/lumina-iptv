import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../core/constants/app_constants.dart';
import '../../core/utils/encoding_utils.dart';
import '../models/epg_models.dart';
import '../models/media_models.dart';
import '../models/playlist_profile.dart';

class XtreamSyncResult {
  final PlaylistCatalog catalog;
  final XtreamAccountInfo accountInfo;

  const XtreamSyncResult({required this.catalog, required this.accountInfo});
}

class XtreamClient {
  XtreamClient._();

  static String normalizeServerUrl(String raw) {
    var clean = sanitizeUrlInput(raw);
    if (!RegExp(r'^https?://', caseSensitive: false).hasMatch(clean)) {
      clean = 'http://$clean';
    }
    return clean.replaceAll(RegExp(r'/+$'), '');
  }

  static Future<dynamic> _getJson(String url, String userAgent) async {
    final res = await http
        .get(Uri.parse(url), headers: {'User-Agent': userAgent})
        .timeout(const Duration(seconds: 30));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('HTTP ${res.statusCode}: ${res.reasonPhrase ?? 'Request failed'}');
    }
    return jsonDecode(utf8.decode(res.bodyBytes, allowMalformed: true));
  }

  static bool _isAdultLabel(String text) {
    final lower = text.toLowerCase();
    return AppConstants.adultCategoryKeywords.any(lower.contains);
  }

  static String _decodeBase64Utf8(String input) {
    if (input.isEmpty) return '';
    try {
      return utf8.decode(base64.decode(input), allowMalformed: true);
    } catch (_) {
      return input;
    }
  }

  static Future<XtreamSyncResult> fetchCatalog(
    PlaylistProfile profile,
    String defaultUserAgent, {
    void Function(String stage)? onStage,
  }) async {
    if (profile.serverUrl == null ||
        profile.username == null ||
        profile.password == null) {
      throw Exception('Missing Xtream Codes credentials');
    }

    final base = normalizeServerUrl(profile.serverUrl!);
    final rawUser = sanitizeInputText(profile.username!);
    final rawPass = sanitizeInputText(profile.password!);
    final user = Uri.encodeQueryComponent(rawUser);
    final pass = Uri.encodeQueryComponent(rawPass);
    final ua = (profile.customUserAgent != null &&
            sanitizeInputText(profile.customUserAgent!).isNotEmpty)
        ? sanitizeInputText(profile.customUserAgent!)
        : sanitizeInputText(defaultUserAgent);
    final apiBase = '$base/player_api.php?username=$user&password=$pass';

    onStage?.call('auth');
    final authRaw = await _getJson(apiBase, ua);
    if (authRaw is! Map) {
      throw Exception('Invalid Xtream server response');
    }
    final userInfo = authRaw['user_info'] is Map
        ? Map<String, dynamic>.from(authRaw['user_info'] as Map)
        : null;
    final serverInfo = authRaw['server_info'] is Map
        ? Map<String, dynamic>.from(authRaw['server_info'] as Map)
        : null;

    if (userInfo == null || userInfo['auth']?.toString() == '0') {
      throw Exception(userInfo?['message']?.toString() ?? 'Xtream authentication failed');
    }

    final accountInfo = XtreamAccountInfo(
      status: userInfo['status']?.toString() ?? 'Active',
      expDate: userInfo['exp_date']?.toString(),
      isTrial: userInfo['is_trial']?.toString() == '1',
      activeCons: userInfo['active_cons']?.toString(),
      maxConnections: userInfo['max_connections']?.toString(),
      serverTimezone: serverInfo?['timezone']?.toString(),
    );

    onStage?.call('catalog');
    Future<List<Map<String, dynamic>>> safeList(String action) async {
      try {
        final data = await _getJson('$apiBase&action=$action', ua);
        if (data is List) {
          return data
              .whereType<Map>()
              .map((m) => Map<String, dynamic>.from(m))
              .toList();
        }
        return [];
      } catch (_) {
        return [];
      }
    }

    final results = await Future.wait([
      safeList('get_live_categories'),
      safeList('get_live_streams'),
      safeList('get_vod_categories'),
      safeList('get_vod_streams'),
      safeList('get_series_categories'),
      safeList('get_series'),
    ]);

    final rawLiveCats = results[0];
    final rawLiveStreams = results[1];
    final rawVodCats = results[2];
    final rawVodStreams = results[3];
    final rawSeriesCats = results[4];
    final rawSeries = results[5];

    final liveCatMap = <String, String>{
      for (final c in rawLiveCats)
        c['category_id'].toString(): (c['category_name'] ?? 'Uncategorized').toString(),
    };
    final vodCatMap = <String, String>{
      for (final c in rawVodCats)
        c['category_id'].toString(): (c['category_name'] ?? 'Uncategorized').toString(),
    };
    final seriesCatMap = <String, String>{
      for (final c in rawSeriesCats)
        c['category_id'].toString(): (c['category_name'] ?? 'Uncategorized').toString(),
    };

    final liveCounts = <String, int>{};
    final liveChannels = <LiveChannel>[];
    for (int i = 0; i < rawLiveStreams.length; i++) {
      final s = rawLiveStreams[i];
      final catId = (s['category_id'] ?? 'uncategorized').toString();
      final catName = liveCatMap[catId] ?? 'Uncategorized';
      liveCounts[catId] = (liveCounts[catId] ?? 0) + 1;
      final sid = s['stream_id'].toString();
      final epgId = s['epg_channel_id']?.toString();
      liveChannels.add(
        LiveChannel(
          id: 'xt-live-$sid',
          streamId: sid,
          name: (s['name']?.toString().trim().isNotEmpty ?? false)
              ? s['name'].toString().trim()
              : 'Channel $sid',
          logo: (s['stream_icon']?.toString().isNotEmpty ?? false)
              ? s['stream_icon'].toString()
              : null,
          categoryId: 'live:$catId',
          categoryName: catName,
          url: '$base/live/$rawUser/$rawPass/$sid.m3u8',
          fallbackUrl: '$base/live/$rawUser/$rawPass/$sid.ts',
          tvgId: (epgId != null && epgId.isNotEmpty) ? epgId : null,
          epgChannelId: (epgId != null && epgId.isNotEmpty) ? epgId : null,
          isAdult: s['is_adult']?.toString() == '1' || _isAdultLabel(catName),
          num: int.tryParse(s['num']?.toString() ?? '') ?? (i + 1),
        ),
      );
    }

    final vodCounts = <String, int>{};
    final movies = <MovieItem>[];
    for (final m in rawVodStreams) {
      final catId = (m['category_id'] ?? 'uncategorized').toString();
      final catName = vodCatMap[catId] ?? 'Uncategorized';
      vodCounts[catId] = (vodCounts[catId] ?? 0) + 1;
      final sid = m['stream_id'].toString();
      final ext = (m['container_extension']?.toString() ?? 'mp4').replaceFirst(RegExp(r'^\.'), '');
      final ratingRaw = m['rating']?.toString();
      movies.add(
        MovieItem(
          id: 'xt-vod-$sid',
          streamId: sid,
          name: (m['name']?.toString().trim().isNotEmpty ?? false)
              ? m['name'].toString().trim()
              : 'Movie $sid',
          poster: (m['stream_icon']?.toString().isNotEmpty ?? false)
              ? m['stream_icon'].toString()
              : null,
          categoryId: 'movie:$catId',
          categoryName: catName,
          url: '$base/movie/$rawUser/$rawPass/$sid.$ext',
          containerExtension: ext,
          rating: (ratingRaw != null && ratingRaw.isNotEmpty && ratingRaw != '0')
              ? ratingRaw
              : null,
        ),
      );
    }

    final seriesCounts = <String, int>{};
    final seriesList = <SeriesItem>[];
    for (final sr in rawSeries) {
      final catId = (sr['category_id'] ?? 'uncategorized').toString();
      final catName = seriesCatMap[catId] ?? 'Uncategorized';
      seriesCounts[catId] = (seriesCounts[catId] ?? 0) + 1;
      final sid = sr['series_id'].toString();
      final ratingRaw = sr['rating']?.toString();
      final backdrops = sr['backdrop_path'];
      String? backdrop;
      if (backdrops is List && backdrops.isNotEmpty) {
        backdrop = backdrops.first?.toString();
      }
      final releaseDate = sr['releaseDate']?.toString();
      seriesList.add(
        SeriesItem(
          id: 'xt-ser-$sid',
          seriesId: sid,
          name: (sr['name']?.toString().trim().isNotEmpty ?? false)
              ? sr['name'].toString().trim()
              : 'Series $sid',
          poster: (sr['cover']?.toString().isNotEmpty ?? false)
              ? sr['cover'].toString()
              : null,
          backdrop: backdrop,
          categoryId: 'series:$catId',
          categoryName: catName,
          rating: (ratingRaw != null && ratingRaw.isNotEmpty && ratingRaw != '0')
              ? ratingRaw
              : null,
          year: (releaseDate != null && releaseDate.length >= 4)
              ? releaseDate.substring(0, 4)
              : null,
          plot: sr['plot']?.toString(),
          cast: sr['cast']?.toString(),
          director: sr['director']?.toString(),
          genre: sr['genre']?.toString(),
        ),
      );
    }

    List<CategoryItem> buildCats(
      List<Map<String, dynamic>> raw,
      Map<String, int> counts,
      MediaKind kind,
    ) {
      final seen = <String>{};
      final out = <CategoryItem>[];
      for (final c in raw) {
        final rawId = c['category_id'].toString();
        final cnt = counts[rawId] ?? 0;
        if (cnt > 0) {
          seen.add(rawId);
          out.add(
            CategoryItem(
              id: '${kind.name}:$rawId',
              name: (c['category_name'] ?? 'Uncategorized').toString(),
              kind: kind,
              count: cnt,
            ),
          );
        }
      }
      for (final entry in counts.entries) {
        if (!seen.contains(entry.key) && entry.value > 0) {
          out.add(
            CategoryItem(
              id: '${kind.name}:${entry.key}',
              name: 'Uncategorized',
              kind: kind,
              count: entry.value,
            ),
          );
        }
      }
      return out;
    }

    return XtreamSyncResult(
      accountInfo: accountInfo,
      catalog: PlaylistCatalog(
        profileId: profile.id,
        fetchedAt: DateTime.now().millisecondsSinceEpoch,
        detectedEpgUrl: '$base/xmltv.php?username=$user&password=$pass',
        liveCategories: buildCats(rawLiveCats, liveCounts, MediaKind.live),
        movieCategories: buildCats(rawVodCats, vodCounts, MediaKind.movie),
        seriesCategories: buildCats(rawSeriesCats, seriesCounts, MediaKind.series),
        liveChannels: liveChannels,
        movies: movies,
        series: seriesList,
      ),
    );
  }

  static Future<Map<String, dynamic>> fetchVodInfo(
    PlaylistProfile profile,
    String vodId,
    String defaultUserAgent,
  ) async {
    if (profile.serverUrl == null ||
        profile.username == null ||
        profile.password == null) {
      return {};
    }
    final base = normalizeServerUrl(profile.serverUrl!);
    final rawUser = sanitizeInputText(profile.username!);
    final rawPass = sanitizeInputText(profile.password!);
    final ua = (profile.customUserAgent != null &&
            sanitizeInputText(profile.customUserAgent!).isNotEmpty)
        ? sanitizeInputText(profile.customUserAgent!)
        : sanitizeInputText(defaultUserAgent);
    final url =
        '$base/player_api.php?username=${Uri.encodeQueryComponent(rawUser)}&password=${Uri.encodeQueryComponent(rawPass)}&action=get_vod_info&vod_id=${Uri.encodeQueryComponent(vodId)}';

    final raw = await _getJson(url, ua);
    if (raw is! Map || raw['info'] is! Map) return {};
    final info = Map<String, dynamic>.from(raw['info'] as Map);
    final backdrops = info['backdrop_path'];
    final backdrop = (backdrops is List && backdrops.isNotEmpty)
        ? backdrops.first?.toString()
        : info['movie_image']?.toString();
    final releaseDate = info['releasedate']?.toString();

    return {
      'plot': (info['plot'] ?? info['description'])?.toString(),
      'cast': (info['cast'] ?? info['actors'])?.toString(),
      'director': info['director']?.toString(),
      'genre': info['genre']?.toString(),
      'duration': info['duration']?.toString(),
      'year': (releaseDate != null && releaseDate.length >= 4)
          ? releaseDate.substring(0, 4)
          : null,
      'rating': info['rating']?.toString(),
      'backdrop': backdrop,
    };
  }

  static Future<List<SeriesSeason>> fetchSeriesSeasons(
    PlaylistProfile profile,
    String seriesId,
    String defaultUserAgent,
  ) async {
    if (profile.serverUrl == null ||
        profile.username == null ||
        profile.password == null) {
      return [];
    }
    final base = normalizeServerUrl(profile.serverUrl!);
    final rawUser = sanitizeInputText(profile.username!);
    final rawPass = sanitizeInputText(profile.password!);
    final ua = (profile.customUserAgent != null &&
            sanitizeInputText(profile.customUserAgent!).isNotEmpty)
        ? sanitizeInputText(profile.customUserAgent!)
        : sanitizeInputText(defaultUserAgent);
    final url =
        '$base/player_api.php?username=${Uri.encodeQueryComponent(rawUser)}&password=${Uri.encodeQueryComponent(rawPass)}&action=get_series_info&series_id=${Uri.encodeQueryComponent(seriesId)}';

    final raw = await _getJson(url, ua);
    if (raw is! Map) return [];

    final info = raw['info'] is Map
        ? Map<String, dynamic>.from(raw['info'] as Map)
        : <String, dynamic>{};
    final seasonMeta = <int, Map<String, dynamic>>{};
    if (raw['seasons'] is List) {
      for (final s in raw['seasons'] as List) {
        if (s is Map && s['season_number'] != null) {
          final num = int.tryParse(s['season_number'].toString());
          if (num != null) seasonMeta[num] = Map<String, dynamic>.from(s);
        }
      }
    }

    final seasons = <SeriesSeason>[];
    if (raw['episodes'] is Map) {
      final epMap = Map<String, dynamic>.from(raw['episodes'] as Map);
      final sortedKeys = epMap.keys.toList()
        ..sort((a, b) => (int.tryParse(a) ?? 0).compareTo(int.tryParse(b) ?? 0));

      for (final seasonKey in sortedKeys) {
        final seasonNum = int.tryParse(seasonKey) ?? 1;
        final rawEps = epMap[seasonKey];
        if (rawEps is! List) continue;
        final meta = seasonMeta[seasonNum];
        final episodes = <SeriesEpisode>[];

        for (int i = 0; i < rawEps.length; i++) {
          final e = rawEps[i];
          if (e is! Map) continue;
          final epId = e['id'].toString();
          final epNum = int.tryParse(e['episode_num']?.toString() ?? '') ?? (i + 1);
          final ext = (e['container_extension']?.toString() ?? 'mp4')
              .replaceFirst(RegExp(r'^\.'), '');
          final epInfo = e['info'] is Map
              ? Map<String, dynamic>.from(e['info'] as Map)
              : <String, dynamic>{};

          episodes.add(
            SeriesEpisode(
              id: 'xt-ep-$epId',
              episodeNum: epNum,
              seasonNumber: seasonNum,
              title: (e['title']?.toString().trim().isNotEmpty ?? false)
                  ? e['title'].toString().trim()
                  : 'Episode $epNum',
              url: '$base/series/$rawUser/$rawPass/$epId.$ext',
              containerExtension: ext,
              poster: epInfo['movie_image']?.toString() ??
                  meta?['cover']?.toString() ??
                  info['cover']?.toString(),
              plot: epInfo['plot']?.toString(),
              duration: epInfo['duration']?.toString(),
            ),
          );
        }

        seasons.add(
          SeriesSeason(
            seasonNumber: seasonNum,
            name: meta?['name']?.toString() ?? 'Season $seasonNum',
            poster: meta?['cover']?.toString() ?? info['cover']?.toString(),
            episodes: episodes,
          ),
        );
      }
    }

    return seasons;
  }

  static Future<List<EpgProgram>> fetchShortEpg(
    PlaylistProfile profile,
    String streamId,
    String defaultUserAgent,
  ) async {
    if (profile.serverUrl == null ||
        profile.username == null ||
        profile.password == null) {
      return [];
    }
    final base = normalizeServerUrl(profile.serverUrl!);
    final rawUser = sanitizeInputText(profile.username!);
    final rawPass = sanitizeInputText(profile.password!);
    final ua = (profile.customUserAgent != null &&
            sanitizeInputText(profile.customUserAgent!).isNotEmpty)
        ? sanitizeInputText(profile.customUserAgent!)
        : sanitizeInputText(defaultUserAgent);
    final url =
        '$base/player_api.php?username=${Uri.encodeQueryComponent(rawUser)}&password=${Uri.encodeQueryComponent(rawPass)}&action=get_short_epg&stream_id=${Uri.encodeQueryComponent(streamId)}&limit=10';

    try {
      final raw = await _getJson(url, ua);
      if (raw is! Map || raw['epg_listings'] is! List) return [];
      final list = raw['epg_listings'] as List;
      final out = <EpgProgram>[];
      for (int i = 0; i < list.length; i++) {
        final item = list[i];
        if (item is! Map) continue;
        final startSec = int.tryParse(item['start_timestamp']?.toString() ?? '');
        final stopSec = int.tryParse(item['stop_timestamp']?.toString() ?? '');
        if (startSec == null || stopSec == null || stopSec <= startSec) continue;
        out.add(
          EpgProgram(
            id: item['id']?.toString() ?? 'short-$streamId-$i',
            channelId: item['channel_id']?.toString() ?? streamId,
            title: _decodeBase64Utf8(item['title']?.toString() ?? ''),
            description: item['description'] != null
                ? _decodeBase64Utf8(item['description'].toString())
                : null,
            startMs: startSec * 1000,
            stopMs: stopSec * 1000,
          ),
        );
      }
      return out;
    } catch (_) {
      return [];
    }
  }
}
