import '../../core/constants/app_constants.dart';
import 'media_models.dart';

enum AspectFitMode {
  contain,
  cover,
  fill,
  ratio16x9,
  ratio4x3;

  static AspectFitMode fromString(String? value) {
    return AspectFitMode.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AspectFitMode.contain,
    );
  }
}

class FavoriteItem {
  final String key;
  final String profileId;
  final String itemId;
  final MediaKind kind;
  final int addedAt;

  const FavoriteItem({
    required this.key,
    required this.profileId,
    required this.itemId,
    required this.kind,
    required this.addedAt,
  });

  Map<String, dynamic> toJson() => {
        'key': key,
        'profileId': profileId,
        'itemId': itemId,
        'kind': kind.name,
        'addedAt': addedAt,
      };

  factory FavoriteItem.fromJson(Map<String, dynamic> json) => FavoriteItem(
        key: json['key'].toString(),
        profileId: json['profileId'].toString(),
        itemId: json['itemId'].toString(),
        kind: MediaKind.values.firstWhere(
          (k) => k.name == json['kind'],
          orElse: () => MediaKind.live,
        ),
        addedAt: (json['addedAt'] as num?)?.toInt() ?? 0,
      );
}

class WatchHistoryItem {
  final String key;
  final String profileId;
  final String itemId;
  final PlayableKind kind;
  final String title;
  final String? subtitle;
  final String? poster;
  final String url;
  final String? fallbackUrl;
  final int currentSeconds;
  final int durationSeconds;
  final int lastWatchedAt;
  final String? categoryName;
  final String? tvgId;
  final String? epgChannelId;
  final String? streamId;
  final String? userAgent;
  final String? referer;

  const WatchHistoryItem({
    required this.key,
    required this.profileId,
    required this.itemId,
    required this.kind,
    required this.title,
    this.subtitle,
    this.poster,
    required this.url,
    this.fallbackUrl,
    required this.currentSeconds,
    required this.durationSeconds,
    required this.lastWatchedAt,
    this.categoryName,
    this.tvgId,
    this.epgChannelId,
    this.streamId,
    this.userAgent,
    this.referer,
  });

  double get progressRatio =>
      durationSeconds > 0 ? (currentSeconds / durationSeconds).clamp(0.0, 1.0) : 0.0;

  Map<String, dynamic> toJson() => {
        'key': key,
        'profileId': profileId,
        'itemId': itemId,
        'kind': kind.name,
        'title': title,
        'subtitle': subtitle,
        'poster': poster,
        'url': url,
        'fallbackUrl': fallbackUrl,
        'currentSeconds': currentSeconds,
        'durationSeconds': durationSeconds,
        'lastWatchedAt': lastWatchedAt,
        'categoryName': categoryName,
        'tvgId': tvgId,
        'epgChannelId': epgChannelId,
        'streamId': streamId,
        'userAgent': userAgent,
        'referer': referer,
      };

  factory WatchHistoryItem.fromJson(Map<String, dynamic> json) =>
      WatchHistoryItem(
        key: json['key'].toString(),
        profileId: json['profileId'].toString(),
        itemId: json['itemId'].toString(),
        kind: PlayableKind.values.firstWhere(
          (k) => k.name == json['kind'],
          orElse: () => PlayableKind.live,
        ),
        title: json['title'].toString(),
        subtitle: json['subtitle']?.toString(),
        poster: json['poster']?.toString(),
        url: json['url'].toString(),
        fallbackUrl: json['fallbackUrl']?.toString(),
        currentSeconds: (json['currentSeconds'] as num?)?.toInt() ?? 0,
        durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
        lastWatchedAt: (json['lastWatchedAt'] as num?)?.toInt() ?? 0,
        categoryName: json['categoryName']?.toString(),
        tvgId: json['tvgId']?.toString(),
        epgChannelId: json['epgChannelId']?.toString(),
        streamId: json['streamId']?.toString(),
        userAgent: json['userAgent']?.toString(),
        referer: json['referer']?.toString(),
      );
}

class ParentalControlSettings {
  final bool enabled;
  final String pinHash;
  final List<String> lockedCategories;

  const ParentalControlSettings({
    this.enabled = false,
    this.pinHash = '',
    this.lockedCategories = const [],
  });

  ParentalControlSettings copyWith({
    bool? enabled,
    String? pinHash,
    List<String>? lockedCategories,
  }) =>
      ParentalControlSettings(
        enabled: enabled ?? this.enabled,
        pinHash: pinHash ?? this.pinHash,
        lockedCategories: lockedCategories ?? this.lockedCategories,
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'pinHash': pinHash,
        'lockedCategories': lockedCategories,
      };

  factory ParentalControlSettings.fromJson(Map<String, dynamic> json) =>
      ParentalControlSettings(
        enabled: json['enabled'] == true,
        pinHash: (json['pinHash'] ?? '').toString(),
        lockedCategories: (json['lockedCategories'] as List? ?? [])
            .map((e) => e.toString())
            .toList(),
      );
}

class AppSettings {
  final String language; // 'ar' | 'en'
  final String userAgent;
  final bool hardwareAcceleration;
  final AspectFitMode defaultAspectFit;
  final String subtitleEncoding; // 'auto' | 'utf-8' | 'windows-1256'
  final bool autoPlayNextEpisode;
  final ParentalControlSettings parentalControl;

  const AppSettings({
    this.language = 'ar',
    this.userAgent = AppConstants.defaultUserAgent,
    this.hardwareAcceleration = true,
    this.defaultAspectFit = AspectFitMode.contain,
    this.subtitleEncoding = 'auto',
    this.autoPlayNextEpisode = true,
    this.parentalControl = const ParentalControlSettings(),
  });

  AppSettings copyWith({
    String? language,
    String? userAgent,
    bool? hardwareAcceleration,
    AspectFitMode? defaultAspectFit,
    String? subtitleEncoding,
    bool? autoPlayNextEpisode,
    ParentalControlSettings? parentalControl,
  }) =>
      AppSettings(
        language: language ?? this.language,
        userAgent: userAgent ?? this.userAgent,
        hardwareAcceleration: hardwareAcceleration ?? this.hardwareAcceleration,
        defaultAspectFit: defaultAspectFit ?? this.defaultAspectFit,
        subtitleEncoding: subtitleEncoding ?? this.subtitleEncoding,
        autoPlayNextEpisode: autoPlayNextEpisode ?? this.autoPlayNextEpisode,
        parentalControl: parentalControl ?? this.parentalControl,
      );

  Map<String, dynamic> toJson() => {
        'language': language,
        'userAgent': userAgent,
        'hardwareAcceleration': hardwareAcceleration,
        'defaultAspectFit': defaultAspectFit.name,
        'subtitleEncoding': subtitleEncoding,
        'autoPlayNextEpisode': autoPlayNextEpisode,
        'parentalControl': parentalControl.toJson(),
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
        language: (json['language'] ?? 'ar').toString(),
        userAgent: (json['userAgent'] ?? AppConstants.defaultUserAgent).toString(),
        hardwareAcceleration: json['hardwareAcceleration'] != false,
        defaultAspectFit: AspectFitMode.fromString(json['defaultAspectFit']?.toString()),
        subtitleEncoding: (json['subtitleEncoding'] ?? 'auto').toString(),
        autoPlayNextEpisode: json['autoPlayNextEpisode'] != false,
        parentalControl: json['parentalControl'] is Map
            ? ParentalControlSettings.fromJson(
                Map<String, dynamic>.from(json['parentalControl'] as Map),
              )
            : const ParentalControlSettings(),
      );
}
