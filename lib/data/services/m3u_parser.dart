import '../../core/constants/app_constants.dart';
import '../models/media_models.dart';

class M3uParseArgs {
  final String content;
  final String profileId;

  const M3uParseArgs({required this.content, required this.profileId});
}

final RegExp _vodExtRegex = RegExp(
  r'\.(mp4|mkv|avi|mov|wmv|flv|webm|m4v)(\?.*)?$',
  caseSensitive: false,
);
final RegExp _seriesEpisodeRegex = RegExp(
  r'^(.*?)\s*(?:[-–:|]\s*)?(?:S(\d{1,2})\s*[.\-_ ]*E(\d{1,3})|Season\s*(\d{1,2})\s*Episode\s*(\d{1,3})|(\d{1,2})x(\d{1,3}))(?:\s*[-–:|]?\s*(.*))?$',
  caseSensitive: false,
);
final RegExp _yearRegex = RegExp(r'\((19\d{2}|20\d{2})\)');

String _extractAttr(String line, String attr) {
  final dq = RegExp('$attr="([^"]*)"', caseSensitive: false).firstMatch(line);
  if (dq != null) return dq.group(1)!.trim();
  final sq = RegExp("$attr='([^']*)'", caseSensitive: false).firstMatch(line);
  if (sq != null) return sq.group(1)!.trim();
  return '';
}

bool _isAdultText(String text) {
  final lower = text.toLowerCase();
  return AppConstants.adultCategoryKeywords.any(lower.contains);
}

class _CatCounter {
  final String id;
  final String name;
  int count;

  _CatCounter(this.id, this.name, this.count);
}

class _SeriesAccumulator {
  final SeriesItem item;
  final Map<int, List<SeriesEpisode>> seasons = {};

  _SeriesAccumulator(this.item);
}

/// Top-level isolate-friendly parser for `compute(parseM3uIsolate, args)`.
PlaylistCatalog parseM3uIsolate(M3uParseArgs args) =>
    M3uParser.parse(args.content, args.profileId);

class M3uParser {
  M3uParser._();

  static PlaylistCatalog parse(String content, String profileId) {
    final lines = content.split(RegExp(r'\r?\n'));
    String? detectedEpgUrl;

    final liveChannels = <LiveChannel>[];
    final movies = <MovieItem>[];
    final seriesMap = <String, _SeriesAccumulator>{};

    final liveCatCounts = <String, _CatCounter>{};
    final movieCatCounts = <String, _CatCounter>{};
    final seriesCatCounts = <String, _CatCounter>{};

    String? currentExtInf;
    String currentExtGrp = '';
    String currentUa = '';
    String currentReferer = '';
    int entryCounter = 0;

    _CatCounter bumpCategory(
      Map<String, _CatCounter> map,
      String prefix,
      String rawName,
    ) {
      final clean = rawName.trim().isEmpty ? 'General' : rawName.trim();
      final id = '$prefix:${clean.toLowerCase()}';
      final existing = map[id];
      if (existing != null) {
        existing.count += 1;
        return existing;
      }
      final created = _CatCounter(id, clean, 1);
      map[id] = created;
      return created;
    }

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;

      if (line.startsWith('#EXTM3U')) {
        final epg = _extractAttr(line, 'url-tvg').isNotEmpty
            ? _extractAttr(line, 'url-tvg')
            : _extractAttr(line, 'x-tvg-url').isNotEmpty
                ? _extractAttr(line, 'x-tvg-url')
                : _extractAttr(line, 'tvg-url');
        if (epg.isNotEmpty) {
          detectedEpgUrl = epg.split(',').first.trim();
        }
        continue;
      }

      if (line.startsWith('#EXTINF')) {
        currentExtInf = line;
        currentExtGrp = '';
        currentUa = '';
        currentReferer = '';
        continue;
      }

      if (line.startsWith('#EXTGRP:')) {
        currentExtGrp = line.substring(8).trim();
        continue;
      }

      if (line.startsWith('#EXTVLCOPT:')) {
        final opt = line.substring(11).trim();
        final lowerOpt = opt.toLowerCase();
        if (lowerOpt.startsWith('http-user-agent=')) {
          currentUa = opt.substring(16).trim();
        } else if (lowerOpt.startsWith('http-referrer=')) {
          currentReferer = opt.substring(14).trim();
        }
        continue;
      }

      if (line.startsWith('#')) continue;
      if (currentExtInf == null) continue;

      final url = line;
      final extinf = currentExtInf;
      currentExtInf = null;
      entryCounter += 1;

      final commaIdx = extinf.lastIndexOf(',');
      final displayName = commaIdx >= 0
          ? extinf.substring(commaIdx + 1).trim()
          : 'Channel $entryCounter';
      final tvgId = _extractAttr(extinf, 'tvg-id');
      final tvgName = _extractAttr(extinf, 'tvg-name');
      final tvgLogo = _extractAttr(extinf, 'tvg-logo');
      final groupAttr = _extractAttr(extinf, 'group-title');
      final groupTitle = groupAttr.isNotEmpty
          ? groupAttr
          : (currentExtGrp.isNotEmpty ? currentExtGrp : 'General');

      final lowerUrl = url.toLowerCase();
      final lowerGroup = groupTitle.toLowerCase();

      final seriesMatch = _seriesEpisodeRegex.firstMatch(displayName);
      final isSeriesUrl = lowerUrl.contains('/series/');
      final isMovieUrl = lowerUrl.contains('/movie/') || _vodExtRegex.hasMatch(url);
      final isMovieGroup = lowerGroup.contains('movie') ||
          lowerGroup.contains('vod') ||
          lowerGroup.contains('أفلام') ||
          lowerGroup.contains('افلام');

      if (seriesMatch != null || (isSeriesUrl && !isMovieUrl)) {
        final seriesTitle =
            (seriesMatch?.group(1)?.trim().isNotEmpty ?? false)
                ? seriesMatch!.group(1)!.trim()
                : displayName;
        final seasonNum = int.tryParse(
              seriesMatch?.group(2) ??
                  seriesMatch?.group(4) ??
                  seriesMatch?.group(6) ??
                  '1',
            ) ??
            1;
        final epNum = int.tryParse(
              seriesMatch?.group(3) ??
                  seriesMatch?.group(5) ??
                  seriesMatch?.group(7) ??
                  '1',
            ) ??
            1;
        final epSubtitle = seriesMatch?.group(8)?.trim();
        final key = '${groupTitle.toLowerCase()}::${seriesTitle.toLowerCase()}';

        var acc = seriesMap[key];
        if (acc == null) {
          final cat = bumpCategory(seriesCatCounts, 'series', groupTitle);
          acc = _SeriesAccumulator(
            SeriesItem(
              id: 'm3u-ser-${seriesMap.length + 1}',
              name: seriesTitle,
              poster: tvgLogo.isNotEmpty ? tvgLogo : null,
              categoryId: cat.id,
              categoryName: cat.name,
              year: _yearRegex.firstMatch(seriesTitle)?.group(1),
            ),
          );
          seriesMap[key] = acc;
        }

        acc.seasons.putIfAbsent(seasonNum, () => []).add(
              SeriesEpisode(
                id: 'm3u-ep-$entryCounter',
                episodeNum: epNum,
                seasonNumber: seasonNum,
                title: (epSubtitle != null && epSubtitle.isNotEmpty)
                    ? epSubtitle
                    : 'S${seasonNum.toString().padLeft(2, '0')}E${epNum.toString().padLeft(2, '0')} - $seriesTitle',
                url: url,
                poster: tvgLogo.isNotEmpty ? tvgLogo : acc.item.poster,
                userAgent: currentUa.isNotEmpty ? currentUa : null,
                referer: currentReferer.isNotEmpty ? currentReferer : null,
              ),
            );
        continue;
      }

      if (isMovieUrl || (isMovieGroup && !lowerUrl.contains('/live/'))) {
        final cat = bumpCategory(movieCatCounts, 'movie', groupTitle);
        final extMatch = RegExp(r'\.([a-z0-9]{2,4})(\?.*)?$', caseSensitive: false)
            .firstMatch(url);
        movies.add(
          MovieItem(
            id: 'm3u-mov-$entryCounter',
            name: displayName,
            poster: tvgLogo.isNotEmpty ? tvgLogo : null,
            categoryId: cat.id,
            categoryName: cat.name,
            url: url,
            containerExtension: extMatch?.group(1)?.toLowerCase(),
            year: _yearRegex.firstMatch(displayName)?.group(1),
            userAgent: currentUa.isNotEmpty ? currentUa : null,
            referer: currentReferer.isNotEmpty ? currentReferer : null,
          ),
        );
        continue;
      }

      final cat = bumpCategory(liveCatCounts, 'live', groupTitle);
      String? fallbackUrl;
      if (lowerUrl.contains('/live/') &&
          RegExp(r'\.m3u8(\?.*)?$', caseSensitive: false).hasMatch(url)) {
        fallbackUrl = url.replaceFirstMapped(
          RegExp(r'\.m3u8(\?.*)?$', caseSensitive: false),
          (m) => '.ts${m.group(1) ?? ''}',
        );
      }

      liveChannels.add(
        LiveChannel(
          id: 'm3u-live-$entryCounter',
          name: displayName,
          logo: tvgLogo.isNotEmpty ? tvgLogo : null,
          categoryId: cat.id,
          categoryName: cat.name,
          url: url,
          fallbackUrl: fallbackUrl,
          tvgId: tvgId.isNotEmpty ? tvgId : null,
          tvgName: tvgName.isNotEmpty ? tvgName : null,
          epgChannelId: tvgId.isNotEmpty ? tvgId : null,
          userAgent: currentUa.isNotEmpty ? currentUa : null,
          referer: currentReferer.isNotEmpty ? currentReferer : null,
          isAdult: _isAdultText(groupTitle) || _isAdultText(displayName),
          num: liveChannels.length + 1,
        ),
      );
    }

    final seriesList = <SeriesItem>[];
    for (final acc in seriesMap.values) {
      final sortedKeys = acc.seasons.keys.toList()..sort();
      final seasons = sortedKeys.map((seasonNum) {
        final eps = acc.seasons[seasonNum]!
          ..sort((a, b) => a.episodeNum.compareTo(b.episodeNum));
        return SeriesSeason(
          seasonNumber: seasonNum,
          name: 'Season $seasonNum',
          poster: acc.item.poster,
          episodes: eps,
        );
      }).toList();
      seriesList.add(
        SeriesItem(
          id: acc.item.id,
          name: acc.item.name,
          poster: acc.item.poster,
          categoryId: acc.item.categoryId,
          categoryName: acc.item.categoryName,
          year: acc.item.year,
          seasons: seasons,
        ),
      );
    }

    List<CategoryItem> toCatList(Map<String, _CatCounter> map, MediaKind kind) =>
        map.values
            .map(
              (c) => CategoryItem(
                id: c.id,
                name: c.name,
                kind: kind,
                count: c.count,
              ),
            )
            .toList();

    return PlaylistCatalog(
      profileId: profileId,
      fetchedAt: DateTime.now().millisecondsSinceEpoch,
      detectedEpgUrl: detectedEpgUrl,
      liveCategories: toCatList(liveCatCounts, MediaKind.live),
      movieCategories: toCatList(movieCatCounts, MediaKind.movie),
      seriesCategories: toCatList(seriesCatCounts, MediaKind.series),
      liveChannels: liveChannels,
      movies: movies,
      series: seriesList,
    );
  }
}
