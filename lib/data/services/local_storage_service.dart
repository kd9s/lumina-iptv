import 'dart:convert';
import 'dart:io';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import '../models/epg_models.dart';
import '../models/media_models.dart';
import '../models/playlist_profile.dart';
import '../models/sync_models.dart';
import '../models/user_state_models.dart';

class LocalStorageService {
  static const String _boxName = 'lumina_iptv_box';
  static const String _keyProfiles = 'profiles';
  static const String _keyActiveProfileId = 'active_profile_id';
  static const String _keyFavorites = 'favorites';
  static const String _keyWatchHistory = 'watch_history';
  static const String _keySettings = 'settings';
  static const String _keySyncConfig = 'sync_config';
  static const String _keySyncMeta = 'sync_meta';

  late final Box<String> _box;
  Directory? _cacheDir;

  Future<void> init() async {
    await Hive.initFlutter('lumina_iptv');
    _box = await Hive.openBox<String>(_boxName);
    final supportDir = await getApplicationSupportDirectory();
    _cacheDir = Directory('${supportDir.path}${Platform.pathSeparator}iptv_cache');
    if (!await _cacheDir!.exists()) {
      await _cacheDir!.create(recursive: true);
    }
  }

  String _safeId(String id) => id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');

  // ── Profiles ────────────────────────────────────────────────────────────────
  List<PlaylistProfile> loadProfiles() {
    final raw = _box.get(_keyProfiles);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => PlaylistProfile.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  String? loadActiveProfileId() => _box.get(_keyActiveProfileId);

  Future<void> saveProfiles(List<PlaylistProfile> profiles, String? activeId) async {
    await _box.put(
      _keyProfiles,
      jsonEncode(profiles.map((p) => p.toJson()).toList()),
    );
    if (activeId == null) {
      await _box.delete(_keyActiveProfileId);
    } else {
      await _box.put(_keyActiveProfileId, activeId);
    }
  }

  // ── Favorites ───────────────────────────────────────────────────────────────
  List<FavoriteItem> loadFavorites() {
    final raw = _box.get(_keyFavorites);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => FavoriteItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveFavorites(List<FavoriteItem> items) async {
    await _box.put(_keyFavorites, jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  // ── Watch History ───────────────────────────────────────────────────────────
  List<WatchHistoryItem> loadWatchHistory() {
    final raw = _box.get(_keyWatchHistory);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => WatchHistoryItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveWatchHistory(List<WatchHistoryItem> items) async {
    final trimmed = items.length > 200 ? items.sublist(0, 200) : items;
    await _box.put(_keyWatchHistory, jsonEncode(trimmed.map((e) => e.toJson()).toList()));
  }

  // ── Settings ────────────────────────────────────────────────────────────────
  AppSettings loadSettings() {
    final raw = _box.get(_keySettings);
    if (raw == null || raw.isEmpty) return const AppSettings();
    try {
      return AppSettings.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    await _box.put(_keySettings, jsonEncode(settings.toJson()));
  }

  // ── Cloud Sync Config & Tombstones ──────────────────────────────────────────
  SyncConfig loadSyncConfig() {
    final raw = _box.get(_keySyncConfig);
    if (raw == null || raw.isEmpty) return const SyncConfig();
    try {
      return SyncConfig.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return const SyncConfig();
    }
  }

  Future<void> saveSyncConfig(SyncConfig config) async {
    await _box.put(_keySyncConfig, jsonEncode(config.toJson()));
  }

  SyncMetadata loadSyncMetadata() {
    final raw = _box.get(_keySyncMeta);
    if (raw == null || raw.isEmpty) return const SyncMetadata();
    try {
      return SyncMetadata.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return const SyncMetadata();
    }
  }

  Future<void> saveSyncMetadata(SyncMetadata meta) async {
    await _box.put(_keySyncMeta, jsonEncode(meta.toJson()));
  }

  // ── Large Disk Cache (Catalogs & EPG) ───────────────────────────────────────
  Future<PlaylistCatalog?> loadCatalogCache(String profileId) async {
    if (_cacheDir == null) return null;
    final file = File(
      '${_cacheDir!.path}${Platform.pathSeparator}catalog_${_safeId(profileId)}.json',
    );
    if (!await file.exists()) return null;
    try {
      final content = await file.readAsString();
      return PlaylistCatalog.fromJson(
        Map<String, dynamic>.from(jsonDecode(content) as Map),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCatalogCache(String profileId, PlaylistCatalog catalog) async {
    if (_cacheDir == null) return;
    final file = File(
      '${_cacheDir!.path}${Platform.pathSeparator}catalog_${_safeId(profileId)}.json',
    );
    await file.writeAsString(jsonEncode(catalog.toJson()));
  }

  Future<void> deleteProfileCache(String profileId) async {
    if (_cacheDir == null) return;
    final safe = _safeId(profileId);
    for (final prefix in ['catalog_', 'epg_']) {
      final f = File('${_cacheDir!.path}${Platform.pathSeparator}$prefix$safe.json');
      if (await f.exists()) {
        await f.delete();
      }
    }
  }

  Future<EpgData?> loadEpgCache(String profileId) async {
    if (_cacheDir == null) return null;
    final file = File(
      '${_cacheDir!.path}${Platform.pathSeparator}epg_${_safeId(profileId)}.json',
    );
    if (!await file.exists()) return null;
    try {
      final content = await file.readAsString();
      return EpgData.fromJson(
        Map<String, dynamic>.from(jsonDecode(content) as Map),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveEpgCache(String profileId, EpgData epg) async {
    if (_cacheDir == null) return;
    final file = File(
      '${_cacheDir!.path}${Platform.pathSeparator}epg_${_safeId(profileId)}.json',
    );
    await file.writeAsString(jsonEncode(epg.toJson()));
  }

  Future<int> clearAllCaches() async {
    if (_cacheDir == null || !await _cacheDir!.exists()) return 0;
    int clearedBytes = 0;
    await for (final entity in _cacheDir!.list()) {
      if (entity is File) {
        try {
          clearedBytes += await entity.length();
          await entity.delete();
        } catch (_) {}
      }
    }
    return clearedBytes;
  }
}
