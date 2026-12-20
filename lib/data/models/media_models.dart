enum MediaKind { live, movie, series }

enum PlayableKind { live, movie, episode }

class CategoryItem {
  final String id;
  final String name;
  final MediaKind kind;
  final int count;

  const CategoryItem({
    required this.id,
    required this.name,
    required this.kind,
    required this.count,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'kind': kind.name,
        'count': count,
      };

  factory CategoryItem.fromJson(Map<String, dynamic> json) => CategoryItem(
        id: json['id'].toString(),
        name: json['name'].toString(),
        kind: MediaKind.values.firstWhere(
          (k) => k.name == json['kind'],
          orElse: () => MediaKind.live,
        ),
        count: (json['count'] as num?)?.toInt() ?? 0,
      );
}

class LiveChannel {
  final String id;
  final String? streamId;
  final String name;
  final String? logo;
  final String categoryId;
  final String categoryName;
  final String url;
  final String? fallbackUrl;
  final String? tvgId;
  final String? tvgName;
  final String? epgChannelId;
  final String? userAgent;
  final String? referer;
  final bool isAdult;
  final int num;

  const LiveChannel({
    required this.id,
    this.streamId,
    required this.name,
    this.logo,
    required this.categoryId,
    required this.categoryName,
    required this.url,
    this.fallbackUrl,
    this.tvgId,
    this.tvgName,
    this.epgChannelId,
    this.userAgent,
    this.referer,
    this.isAdult = false,
    this.num = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'streamId': streamId,
        'name': name,
        'logo': logo,
        'categoryId': categoryId,
        'categoryName': categoryName,
        'url': url,
        'fallbackUrl': fallbackUrl,
        'tvgId': tvgId,
        'tvgName': tvgName,
        'epgChannelId': epgChannelId,
        'userAgent': userAgent,
        'referer': referer,
        'isAdult': isAdult,
        'num': num,
      };

  factory LiveChannel.fromJson(Map<String, dynamic> json) => LiveChannel(
        id: json['id'].toString(),
        streamId: json['streamId']?.toString(),
        name: json['name'].toString(),
        logo: json['logo']?.toString(),
        categoryId: json['categoryId'].toString(),
        categoryName: json['categoryName'].toString(),
        url: json['url'].toString(),
        fallbackUrl: json['fallbackUrl']?.toString(),
        tvgId: json['tvgId']?.toString(),
        tvgName: json['tvgName']?.toString(),
        epgChannelId: json['epgChannelId']?.toString(),
        userAgent: json['userAgent']?.toString(),
        referer: json['referer']?.toString(),
        isAdult: json['isAdult'] == true,
        num: int.tryParse(json['num']?.toString() ?? '') ?? 0,
      );
}

class MovieItem {
  final String id;
  final String? streamId;
  final String name;
  final String? poster;
  final String? backdrop;
  final String categoryId;
  final String categoryName;
  final String url;
  final String? containerExtension;
  final String? rating;
  final String? year;
  final String? plot;
  final String? cast;
  final String? director;
  final String? genre;
  final String? duration;
  final String? userAgent;
  final String? referer;

  const MovieItem({
    required this.id,
    this.streamId,
    required this.name,
    this.poster,
    this.backdrop,
    required this.categoryId,
    required this.categoryName,
    required this.url,
    this.containerExtension,
    this.rating,
    this.year,
    this.plot,
    this.cast,
    this.director,
    this.genre,
    this.duration,
    this.userAgent,
    this.referer,
  });

  MovieItem mergeExtra(Map<String, dynamic> extra) => MovieItem(
        id: id,
        streamId: streamId,
        name: name,
        poster: poster,
        backdrop: (extra['backdrop'] as String?) ?? backdrop,
        categoryId: categoryId,
        categoryName: categoryName,
        url: url,
        containerExtension: containerExtension,
        rating: (extra['rating'] as String?) ?? rating,
        year: (extra['year'] as String?) ?? year,
        plot: (extra['plot'] as String?) ?? plot,
        cast: (extra['cast'] as String?) ?? cast,
        director: (extra['director'] as String?) ?? director,
        genre: (extra['genre'] as String?) ?? genre,
        duration: (extra['duration'] as String?) ?? duration,
        userAgent: userAgent,
        referer: referer,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'streamId': streamId,
        'name': name,
        'poster': poster,
        'backdrop': backdrop,
        'categoryId': categoryId,
        'categoryName': categoryName,
        'url': url,
        'containerExtension': containerExtension,
        'rating': rating,
        'year': year,
        'plot': plot,
        'cast': cast,
        'director': director,
        'genre': genre,
        'duration': duration,
        'userAgent': userAgent,
        'referer': referer,
      };

  factory MovieItem.fromJson(Map<String, dynamic> json) => MovieItem(
        id: json['id'].toString(),
        streamId: json['streamId']?.toString(),
        name: json['name'].toString(),
        poster: json['poster']?.toString(),
        backdrop: json['backdrop']?.toString(),
        categoryId: json['categoryId'].toString(),
        categoryName: json['categoryName'].toString(),
        url: json['url'].toString(),
        containerExtension: json['containerExtension']?.toString(),
        rating: json['rating']?.toString(),
        year: json['year']?.toString(),
        plot: json['plot']?.toString(),
        cast: json['cast']?.toString(),
        director: json['director']?.toString(),
        genre: json['genre']?.toString(),
        duration: json['duration']?.toString(),
        userAgent: json['userAgent']?.toString(),
        referer: json['referer']?.toString(),
      );
}

class SeriesEpisode {
  final String id;
  final int episodeNum;
  final int seasonNumber;
  final String title;
  final String url;
  final String? containerExtension;
  final String? poster;
  final String? plot;
  final String? duration;
  final String? userAgent;
  final String? referer;

  const SeriesEpisode({
    required this.id,
    required this.episodeNum,
    required this.seasonNumber,
    required this.title,
    required this.url,
    this.containerExtension,
    this.poster,
    this.plot,
    this.duration,
    this.userAgent,
    this.referer,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'episodeNum': episodeNum,
        'seasonNumber': seasonNumber,
        'title': title,
        'url': url,
        'containerExtension': containerExtension,
        'poster': poster,
        'plot': plot,
        'duration': duration,
        'userAgent': userAgent,
        'referer': referer,
      };

  factory SeriesEpisode.fromJson(Map<String, dynamic> json) => SeriesEpisode(
        id: json['id'].toString(),
        episodeNum: (json['episodeNum'] as num?)?.toInt() ?? 1,
        seasonNumber: (json['seasonNumber'] as num?)?.toInt() ?? 1,
        title: json['title'].toString(),
        url: json['url'].toString(),
        containerExtension: json['containerExtension']?.toString(),
        poster: json['poster']?.toString(),
        plot: json['plot']?.toString(),
        duration: json['duration']?.toString(),
        userAgent: json['userAgent']?.toString(),
        referer: json['referer']?.toString(),
      );
}

class SeriesSeason {
  final int seasonNumber;
  final String name;
  final String? poster;
  final List<SeriesEpisode> episodes;

  const SeriesSeason({
    required this.seasonNumber,
    required this.name,
    this.poster,
    required this.episodes,
  });

  Map<String, dynamic> toJson() => {
        'seasonNumber': seasonNumber,
        'name': name,
        'poster': poster,
        'episodes': episodes.map((e) => e.toJson()).toList(),
      };

  factory SeriesSeason.fromJson(Map<String, dynamic> json) => SeriesSeason(
        seasonNumber: (json['seasonNumber'] as num?)?.toInt() ?? 1,
        name: json['name'].toString(),
        poster: json['poster']?.toString(),
        episodes: (json['episodes'] as List? ?? [])
            .map((e) => SeriesEpisode.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class SeriesItem {
  final String id;
  final String? seriesId;
  final String name;
  final String? poster;
  final String? backdrop;
  final String categoryId;
  final String categoryName;
  final String? rating;
  final String? year;
  final String? plot;
  final String? cast;
  final String? director;
  final String? genre;
  final List<SeriesSeason>? seasons;

  const SeriesItem({
    required this.id,
    this.seriesId,
    required this.name,
    this.poster,
    this.backdrop,
    required this.categoryId,
    required this.categoryName,
    this.rating,
    this.year,
    this.plot,
    this.cast,
    this.director,
    this.genre,
    this.seasons,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'seriesId': seriesId,
        'name': name,
        'poster': poster,
        'backdrop': backdrop,
        'categoryId': categoryId,
        'categoryName': categoryName,
        'rating': rating,
        'year': year,
        'plot': plot,
        'cast': cast,
        'director': director,
        'genre': genre,
        'seasons': seasons?.map((s) => s.toJson()).toList(),
      };

  factory SeriesItem.fromJson(Map<String, dynamic> json) => SeriesItem(
        id: json['id'].toString(),
        seriesId: json['seriesId']?.toString(),
        name: json['name'].toString(),
        poster: json['poster']?.toString(),
        backdrop: json['backdrop']?.toString(),
        categoryId: json['categoryId'].toString(),
        categoryName: json['categoryName'].toString(),
        rating: json['rating']?.toString(),
        year: json['year']?.toString(),
        plot: json['plot']?.toString(),
        cast: json['cast']?.toString(),
        director: json['director']?.toString(),
        genre: json['genre']?.toString(),
        seasons: json['seasons'] is List
            ? (json['seasons'] as List)
                .map((s) => SeriesSeason.fromJson(Map<String, dynamic>.from(s as Map)))
                .toList()
            : null,
      );
}

class PlaylistCatalog {
  final String profileId;
  final int fetchedAt;
  final String? detectedEpgUrl;
  final List<CategoryItem> liveCategories;
  final List<CategoryItem> movieCategories;
  final List<CategoryItem> seriesCategories;
  final List<LiveChannel> liveChannels;
  final List<MovieItem> movies;
  final List<SeriesItem> series;

  const PlaylistCatalog({
    required this.profileId,
    required this.fetchedAt,
    this.detectedEpgUrl,
    required this.liveCategories,
    required this.movieCategories,
    required this.seriesCategories,
    required this.liveChannels,
    required this.movies,
    required this.series,
  });

  Map<String, dynamic> toJson() => {
        'profileId': profileId,
        'fetchedAt': fetchedAt,
        'detectedEpgUrl': detectedEpgUrl,
        'liveCategories': liveCategories.map((c) => c.toJson()).toList(),
        'movieCategories': movieCategories.map((c) => c.toJson()).toList(),
        'seriesCategories': seriesCategories.map((c) => c.toJson()).toList(),
        'liveChannels': liveChannels.map((c) => c.toJson()).toList(),
        'movies': movies.map((m) => m.toJson()).toList(),
        'series': series.map((s) => s.toJson()).toList(),
      };

  factory PlaylistCatalog.fromJson(Map<String, dynamic> json) => PlaylistCatalog(
        profileId: json['profileId'].toString(),
        fetchedAt: (json['fetchedAt'] as num?)?.toInt() ?? 0,
        detectedEpgUrl: json['detectedEpgUrl']?.toString(),
        liveCategories: (json['liveCategories'] as List? ?? [])
            .map((e) => CategoryItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        movieCategories: (json['movieCategories'] as List? ?? [])
            .map((e) => CategoryItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        seriesCategories: (json['seriesCategories'] as List? ?? [])
            .map((e) => CategoryItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        liveChannels: (json['liveChannels'] as List? ?? [])
            .map((e) => LiveChannel.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        movies: (json['movies'] as List? ?? [])
            .map((e) => MovieItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        series: (json['series'] as List? ?? [])
            .map((e) => SeriesItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class PlayableMedia {
  final String id;
  final PlayableKind kind;
  final String title;
  final String? subtitle;
  final String? poster;
  final String url;
  final String? fallbackUrl;
  final String? tvgId;
  final String? epgChannelId;
  final String? streamId;
  final String? categoryName;
  final String? userAgent;
  final String? referer;
  final int resumeSeconds;
  final String? seriesId;
  final int? seasonNumber;
  final int? episodeNumber;
  final PlayableMedia? nextEpisode;

  const PlayableMedia({
    required this.id,
    required this.kind,
    required this.title,
    this.subtitle,
    this.poster,
    required this.url,
    this.fallbackUrl,
    this.tvgId,
    this.epgChannelId,
    this.streamId,
    this.categoryName,
    this.userAgent,
    this.referer,
    this.resumeSeconds = 0,
    this.seriesId,
    this.seasonNumber,
    this.episodeNumber,
    this.nextEpisode,
  });

  factory PlayableMedia.fromLiveChannel(LiveChannel ch) => PlayableMedia(
        id: ch.id,
        kind: PlayableKind.live,
        title: ch.name,
        subtitle: ch.categoryName,
        poster: ch.logo,
        url: ch.url,
        fallbackUrl: ch.fallbackUrl,
        tvgId: ch.tvgId,
        epgChannelId: ch.epgChannelId,
        streamId: ch.streamId,
        categoryName: ch.categoryName,
        userAgent: ch.userAgent,
        referer: ch.referer,
      );
}
