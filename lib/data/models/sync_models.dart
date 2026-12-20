import '../../core/constants/app_constants.dart';
import 'playlist_profile.dart';
import 'user_state_models.dart';

class SyncConfig {
  final String? syncCode;
  final String endpointUrl;
  final bool autoSync;
  final int? lastSyncedAt;
  final int lastRevision;

  const SyncConfig({
    this.syncCode,
    this.endpointUrl = AppConstants.defaultSyncEndpoint,
    this.autoSync = true,
    this.lastSyncedAt,
    this.lastRevision = 0,
  });

  bool get isLinked => syncCode != null && syncCode!.trim().isNotEmpty;

  SyncConfig copyWith({
    String? syncCode,
    bool clearSyncCode = false,
    String? endpointUrl,
    bool? autoSync,
    int? lastSyncedAt,
    bool clearLastSynced = false,
    int? lastRevision,
  }) =>
      SyncConfig(
        syncCode: clearSyncCode ? null : (syncCode ?? this.syncCode),
        endpointUrl: endpointUrl ?? this.endpointUrl,
        autoSync: autoSync ?? this.autoSync,
        lastSyncedAt: clearLastSynced ? null : (lastSyncedAt ?? this.lastSyncedAt),
        lastRevision: lastRevision ?? this.lastRevision,
      );

  Map<String, dynamic> toJson() => {
        'syncCode': syncCode,
        'endpointUrl': endpointUrl,
        'autoSync': autoSync,
        'lastSyncedAt': lastSyncedAt,
        'lastRevision': lastRevision,
      };

  factory SyncConfig.fromJson(Map<String, dynamic> json) => SyncConfig(
        syncCode: json['syncCode']?.toString(),
        endpointUrl: (json['endpointUrl']?.toString().trim().isNotEmpty ?? false)
            ? json['endpointUrl'].toString().trim()
            : AppConstants.defaultSyncEndpoint,
        autoSync: json['autoSync'] != false,
        lastSyncedAt: (json['lastSyncedAt'] as num?)?.toInt(),
        lastRevision: (json['lastRevision'] as num?)?.toInt() ?? 0,
      );
}

class SyncMetadata {
  final Map<String, int> deletedProfiles;
  final Map<String, int> deletedFavorites;
  final int historyClearedAt;
  final int settingsUpdatedAt;

  const SyncMetadata({
    this.deletedProfiles = const {},
    this.deletedFavorites = const {},
    this.historyClearedAt = 0,
    this.settingsUpdatedAt = 0,
  });

  SyncMetadata copyWith({
    Map<String, int>? deletedProfiles,
    Map<String, int>? deletedFavorites,
    int? historyClearedAt,
    int? settingsUpdatedAt,
  }) =>
      SyncMetadata(
        deletedProfiles: deletedProfiles ?? this.deletedProfiles,
        deletedFavorites: deletedFavorites ?? this.deletedFavorites,
        historyClearedAt: historyClearedAt ?? this.historyClearedAt,
        settingsUpdatedAt: settingsUpdatedAt ?? this.settingsUpdatedAt,
      );

  Map<String, dynamic> toJson() => {
        'deletedProfiles': deletedProfiles,
        'deletedFavorites': deletedFavorites,
        'historyClearedAt': historyClearedAt,
        'settingsUpdatedAt': settingsUpdatedAt,
      };

  factory SyncMetadata.fromJson(Map<String, dynamic> json) {
    Map<String, int> parseIntMap(dynamic raw) {
      if (raw is! Map) return {};
      final out = <String, int>{};
      raw.forEach((k, v) {
        final parsed = (v as num?)?.toInt();
        if (parsed != null) out[k.toString()] = parsed;
      });
      return out;
    }

    return SyncMetadata(
      deletedProfiles: parseIntMap(json['deletedProfiles']),
      deletedFavorites: parseIntMap(json['deletedFavorites']),
      historyClearedAt: (json['historyClearedAt'] as num?)?.toInt() ?? 0,
      settingsUpdatedAt: (json['settingsUpdatedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

class SyncPayload {
  final int version;
  final int updatedAt;
  final List<PlaylistProfile> profiles;
  final String? activeProfileId;
  final List<FavoriteItem> favorites;
  final List<WatchHistoryItem> watchHistory;
  final AppSettings settings;
  final SyncMetadata metadata;

  const SyncPayload({
    this.version = 1,
    required this.updatedAt,
    required this.profiles,
    this.activeProfileId,
    required this.favorites,
    required this.watchHistory,
    required this.settings,
    required this.metadata,
  });

  Map<String, dynamic> toJson() => {
        'version': version,
        'updatedAt': updatedAt,
        'profiles': profiles.map((p) => p.toJson()).toList(),
        'activeProfileId': activeProfileId,
        'favorites': favorites.map((f) => f.toJson()).toList(),
        'watchHistory': watchHistory.map((h) => h.toJson()).toList(),
        'settings': settings.toJson(),
        'metadata': metadata.toJson(),
      };

  factory SyncPayload.fromJson(Map<String, dynamic> json) => SyncPayload(
        version: (json['version'] as num?)?.toInt() ?? 1,
        updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
        profiles: (json['profiles'] as List? ?? [])
            .map((e) => PlaylistProfile.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        activeProfileId: json['activeProfileId']?.toString(),
        favorites: (json['favorites'] as List? ?? [])
            .map((e) => FavoriteItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        watchHistory: (json['watchHistory'] as List? ?? [])
            .map((e) => WatchHistoryItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        settings: json['settings'] is Map
            ? AppSettings.fromJson(Map<String, dynamic>.from(json['settings'] as Map))
            : const AppSettings(),
        metadata: json['metadata'] is Map
            ? SyncMetadata.fromJson(Map<String, dynamic>.from(json['metadata'] as Map))
            : const SyncMetadata(),
      );
}
