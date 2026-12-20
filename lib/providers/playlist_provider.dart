import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../core/constants/app_constants.dart';
import '../core/utils/encoding_utils.dart';
import '../data/models/epg_models.dart';
import '../data/models/media_models.dart';
import '../data/models/playlist_profile.dart';
import '../data/services/local_storage_service.dart';
import '../data/services/m3u_parser.dart';
import '../data/services/xtream_client.dart';
import 'epg_provider.dart';
import 'settings_provider.dart';
import 'storage_provider.dart';
import 'sync_provider.dart';

class PlaylistState {
  final List<PlaylistProfile> profiles;
  final String? activeProfileId;
  final PlaylistCatalog? catalog;
  final bool isSyncing;
  final String syncStage;
  final String? errorMessage;

  const PlaylistState({
    this.profiles = const [],
    this.activeProfileId,
    this.catalog,
    this.isSyncing = false,
    this.syncStage = '',
    this.errorMessage,
  });

  PlaylistProfile? get activeProfile {
    if (activeProfileId == null) return null;
    for (final p in profiles) {
      if (p.id == activeProfileId) return p;
    }
    return null;
  }

  PlaylistState copyWith({
    List<PlaylistProfile>? profiles,
    String? activeProfileId,
    bool clearActiveProfile = false,
    PlaylistCatalog? catalog,
    bool clearCatalog = false,
    bool? isSyncing,
    String? syncStage,
    String? errorMessage,
    bool clearError = false,
  }) =>
      PlaylistState(
        profiles: profiles ?? this.profiles,
        activeProfileId: clearActiveProfile
            ? null
            : (activeProfileId ?? this.activeProfileId),
        catalog: clearCatalog ? null : (catalog ?? this.catalog),
        isSyncing: isSyncing ?? this.isSyncing,
        syncStage: syncStage ?? this.syncStage,
        errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      );
}

class PlaylistNotifier extends StateNotifier<PlaylistState> {
  final LocalStorageService _storage;
  final Ref _ref;

  PlaylistNotifier(this._storage, this._ref) : super(const PlaylistState()) {
    _hydrate();
  }

  Future<void> _hydrate() async {
    final profiles = _storage.loadProfiles();
    final activeId = _storage.loadActiveProfileId();
    state = PlaylistState(profiles: profiles, activeProfileId: activeId);

    if (activeId != null) {
      final cached = await _storage.loadCatalogCache(activeId);
      if (cached != null) {
        state = state.copyWith(catalog: cached);
      }
      await _ref.read(epgProvider.notifier).loadCachedForProfile(activeId);
    }
  }

  String _genId(String prefix) =>
      '$prefix-${DateTime.now().millisecondsSinceEpoch}';

  Future<String?> addAndSyncProfile({
    required String name,
    required PlaylistType type,
    String? serverUrl,
    String? username,
    String? password,
    String? m3uUrl,
    String? localFileName,
    Uint8List? localFileBytes,
    String? epgUrl,
    String? customUserAgent,
  }) async {
    final settings = _ref.read(settingsProvider);
    final profileId = _genId('prof');
    final cleanServerUrl =
        serverUrl != null ? sanitizeUrlInput(serverUrl) : null;
    final cleanUsername =
        username != null ? sanitizeInputText(username) : null;
    final cleanPassword =
        password != null ? sanitizeInputText(password) : null;
    final cleanM3uUrl = m3uUrl != null ? sanitizeUrlInput(m3uUrl) : null;
    final cleanEpgUrl =
        (epgUrl != null && sanitizeUrlInput(epgUrl).isNotEmpty)
            ? sanitizeUrlInput(epgUrl)
            : null;
    final cleanUa =
        (customUserAgent != null && sanitizeInputText(customUserAgent).isNotEmpty)
            ? sanitizeInputText(customUserAgent)
            : null;

    final draft = PlaylistProfile(
      id: profileId,
      name: sanitizeInputText(name),
      type: type,
      serverUrl: cleanServerUrl,
      username: cleanUsername,
      password: cleanPassword,
      m3uUrl: cleanM3uUrl,
      localFileName: localFileName,
      epgUrl: cleanEpgUrl,
      customUserAgent: cleanUa,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );

    state = state.copyWith(isSyncing: true, syncStage: 'syncingM3u', clearError: true);

    try {
      PlaylistCatalog catalog;
      XtreamAccountInfo? accountInfo;

      if (type == PlaylistType.xtream) {
        final res = await XtreamClient.fetchCatalog(
          draft,
          settings.userAgent,
          onStage: (stage) {
            state = state.copyWith(
              syncStage: stage == 'auth' ? 'syncingAuth' : 'syncingCatalog',
            );
          },
        );
        catalog = res.catalog;
        accountInfo = res.accountInfo;
      } else if (type == PlaylistType.m3uUrl) {
        if (draft.m3uUrl == null || draft.m3uUrl!.isEmpty) {
          throw Exception('Missing M3U URL');
        }
        final ua = draft.customUserAgent ?? settings.userAgent;
        final res = await http
            .get(Uri.parse(sanitizeUrlInput(draft.m3uUrl!)), headers: {'User-Agent': ua})
            .timeout(const Duration(seconds: 45));
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw Exception('HTTP ${res.statusCode}');
        }
        final text = decodeTextBytes(res.bodyBytes, encoding: 'auto').text;
        catalog = await compute(
          parseM3uIsolate,
          M3uParseArgs(content: text, profileId: profileId),
        );
      } else {
        if (localFileBytes == null) {
          throw Exception('No local M3U file selected');
        }
        final text = decodeTextBytes(localFileBytes, encoding: 'auto').text;
        catalog = await compute(
          parseM3uIsolate,
          M3uParseArgs(content: text, profileId: profileId),
        );
      }

      final finalized = draft.copyWith(
        accountInfo: accountInfo,
        epgUrl: draft.epgUrl ?? catalog.detectedEpgUrl,
        lastSyncedAt: DateTime.now().millisecondsSinceEpoch,
        counts: PlaylistCounts(
          live: catalog.liveChannels.length,
          movies: catalog.movies.length,
          series: catalog.series.length,
        ),
      );

      final nextProfiles = [...state.profiles, finalized];
      await _storage.saveProfiles(nextProfiles, finalized.id);
      await _storage.saveCatalogCache(finalized.id, catalog);

      state = state.copyWith(
        profiles: nextProfiles,
        activeProfileId: finalized.id,
        catalog: catalog,
        isSyncing: false,
        syncStage: '',
      );

      await _ref.read(epgProvider.notifier).loadCachedForProfile(finalized.id);
      if (finalized.epgUrl != null && finalized.epgUrl!.isNotEmpty) {
        _ref.read(epgProvider.notifier).syncEpg(overrideUrl: finalized.epgUrl);
      }
      _ref.read(cloudSyncProvider.notifier).notifyLocalChange();

      return null;
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      state = state.copyWith(isSyncing: false, syncStage: '', errorMessage: msg);
      return msg;
    }
  }

  Future<void> selectProfile(String profileId) async {
    if (!state.profiles.any((p) => p.id == profileId)) return;
    await _storage.saveProfiles(state.profiles, profileId);
    state = state.copyWith(activeProfileId: profileId, isSyncing: true, clearError: true);

    final cached = await _storage.loadCatalogCache(profileId);
    await _ref.read(epgProvider.notifier).loadCachedForProfile(profileId);

    if (cached != null) {
      state = state.copyWith(catalog: cached, isSyncing: false);
    } else {
      state = state.copyWith(clearCatalog: true, isSyncing: false);
      final target = state.activeProfile;
      if (target != null && target.type != PlaylistType.m3uFile) {
        await refreshActivePlaylist();
      }
    }
  }

  Future<String?> refreshActivePlaylist() async {
    final active = state.activeProfile;
    if (active == null || active.type == PlaylistType.m3uFile) return null;
    final settings = _ref.read(settingsProvider);

    state = state.copyWith(isSyncing: true, syncStage: 'syncingM3u', clearError: true);

    try {
      PlaylistCatalog catalog;
      XtreamAccountInfo? accountInfo = active.accountInfo;

      if (active.type == PlaylistType.xtream) {
        final res = await XtreamClient.fetchCatalog(
          active,
          settings.userAgent,
          onStage: (stage) {
            state = state.copyWith(
              syncStage: stage == 'auth' ? 'syncingAuth' : 'syncingCatalog',
            );
          },
        );
        catalog = res.catalog;
        accountInfo = res.accountInfo;
      } else {
        final ua = active.customUserAgent ?? settings.userAgent;
        final res = await http
            .get(Uri.parse(sanitizeUrlInput(active.m3uUrl!)), headers: {'User-Agent': ua})
            .timeout(const Duration(seconds: 45));
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw Exception('HTTP ${res.statusCode}');
        }
        final text = decodeTextBytes(res.bodyBytes, encoding: 'auto').text;
        catalog = await compute(
          parseM3uIsolate,
          M3uParseArgs(content: text, profileId: active.id),
        );
      }

      final updated = active.copyWith(
        accountInfo: accountInfo,
        epgUrl: active.epgUrl ?? catalog.detectedEpgUrl,
        lastSyncedAt: DateTime.now().millisecondsSinceEpoch,
        counts: PlaylistCounts(
          live: catalog.liveChannels.length,
          movies: catalog.movies.length,
          series: catalog.series.length,
        ),
      );

      final nextProfiles =
          state.profiles.map((p) => p.id == active.id ? updated : p).toList();
      await _storage.saveProfiles(nextProfiles, active.id);
      await _storage.saveCatalogCache(active.id, catalog);

      state = state.copyWith(
        profiles: nextProfiles,
        catalog: catalog,
        isSyncing: false,
        syncStage: '',
      );
      return null;
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      state = state.copyWith(isSyncing: false, syncStage: '', errorMessage: msg);
      return msg;
    }
  }

  Future<void> deleteProfile(String profileId) async {
    final nextProfiles = state.profiles.where((p) => p.id != profileId).toList();
    final wasActive = state.activeProfileId == profileId;
    final nextActive = wasActive
        ? (nextProfiles.isNotEmpty ? nextProfiles.first.id : null)
        : state.activeProfileId;

    await _storage.saveProfiles(nextProfiles, nextActive);
    await _storage.deleteProfileCache(profileId);
    final meta = _storage.loadSyncMetadata();
    final delMap = Map<String, int>.from(meta.deletedProfiles);
    delMap[profileId] = DateTime.now().millisecondsSinceEpoch;
    await _storage.saveSyncMetadata(meta.copyWith(deletedProfiles: delMap));
    _ref.read(cloudSyncProvider.notifier).notifyLocalChange();

    state = state.copyWith(
      profiles: nextProfiles,
      activeProfileId: nextActive,
      clearActiveProfile: nextActive == null,
      clearCatalog: wasActive,
    );

    if (wasActive && nextActive != null) {
      await selectProfile(nextActive);
    } else if (nextActive == null) {
      await _ref.read(epgProvider.notifier).loadCachedForProfile(null);
    }
  }

  Future<void> loadDemoPlaylist() async {
    final demoId = _genId('demo');
    final isAr = _ref.read(settingsProvider).language == 'ar';
    final catalog = M3uParser.parse(AppConstants.demoM3uContent, demoId);
    final now = DateTime.now().millisecondsSinceEpoch;
    const hourMs = 3600 * 1000;
    final baseHour = (now ~/ hourMs) * hourMs;

    final demoEpg = EpgData(
      profileId: demoId,
      fetchedAt: now,
      programsByChannel: {
        'aljaz.ar': [
          EpgProgram(
            id: 'd1',
            channelId: 'aljaz.ar',
            title: 'النشرة الإخبارية الرئيسية | Main News',
            description: 'تغطية مباشرة لأبرز الأحداث العربية والعالمية.',
            category: 'News',
            startMs: baseHour,
            stopMs: baseHour + hourMs,
          ),
          EpgProgram(
            id: 'd2',
            channelId: 'aljaz.ar',
            title: 'ما وراء الخبر | Beyond the News',
            description: 'تحليل معمّق لأبرز التطورات السياسية والاقتصادية.',
            category: 'Analysis',
            startMs: baseHour + hourMs,
            stopMs: baseHour + 2 * hourMs,
          ),
        ],
        'aljaz.en': [
          EpgProgram(
            id: 'd3',
            channelId: 'aljaz.en',
            title: 'NewsHour Live',
            description: 'International breaking news and live reports.',
            category: 'News',
            startMs: baseHour,
            stopMs: baseHour + hourMs,
          ),
          EpgProgram(
            id: 'd4',
            channelId: 'aljaz.en',
            title: 'Inside Story',
            description: 'In-depth panel analyzing global affairs.',
            category: 'Current Affairs',
            startMs: baseHour + hourMs,
            stopMs: baseHour + 2 * hourMs,
          ),
        ],
        'aljaz.doc': [
          EpgProgram(
            id: 'd5',
            channelId: 'aljaz.doc',
            title: 'أسرار الحضارات القديمة',
            description: 'فيلم وثائقي يستكشف الهندسة والعلوم في العالم القديم.',
            category: 'Documentary',
            startMs: baseHour - (hourMs ~/ 2),
            stopMs: baseHour + hourMs,
          ),
        ],
        'nasa.tv': [
          EpgProgram(
            id: 'd6',
            channelId: 'nasa.tv',
            title: 'ISS Live Earth Views & Mission Control',
            description: 'Live orbital broadcast from the International Space Station.',
            category: 'Science',
            startMs: baseHour,
            stopMs: baseHour + 2 * hourMs,
          ),
        ],
        'redbull.tv': [
          EpgProgram(
            id: 'd7',
            channelId: 'redbull.tv',
            title: 'World Extreme Sports Championship',
            description: 'Live coverage of international motorsport & extreme events.',
            category: 'Sports',
            startMs: baseHour,
            stopMs: baseHour + 2 * hourMs,
          ),
        ],
      },
    );

    final demoProfile = PlaylistProfile(
      id: demoId,
      name: isAr ? 'القائمة التجريبية المجانية' : 'Free Demo Playlist',
      type: PlaylistType.m3uFile,
      localFileName: 'lumina-demo.m3u',
      createdAt: now,
      lastSyncedAt: now,
      counts: PlaylistCounts(
        live: catalog.liveChannels.length,
        movies: catalog.movies.length,
        series: catalog.series.length,
      ),
    );

    final nextProfiles = [...state.profiles, demoProfile];
    await _storage.saveProfiles(nextProfiles, demoId);
    await _storage.saveCatalogCache(demoId, catalog);
    await _ref.read(epgProvider.notifier).setDemoEpg(demoId, demoEpg);

    state = state.copyWith(
      profiles: nextProfiles,
      activeProfileId: demoId,
      catalog: catalog,
      isSyncing: false,
      clearError: true,
    );
    _ref.read(cloudSyncProvider.notifier).notifyLocalChange();
  }

  /// Applies merged remote profiles without re-triggering an upload loop,
  /// and automatically hydrates or fetches the active catalog if missing locally.
  Future<void> applyFromSync(
    List<PlaylistProfile> syncedProfiles,
    String? syncedActiveId,
  ) async {
    final prevActiveId = state.activeProfileId;
    await _storage.saveProfiles(syncedProfiles, syncedActiveId);

    state = state.copyWith(
      profiles: syncedProfiles,
      activeProfileId: syncedActiveId,
      clearActiveProfile: syncedActiveId == null,
      clearCatalog: syncedActiveId == null,
    );

    if (syncedActiveId != null &&
        (state.catalog == null || prevActiveId != syncedActiveId)) {
      final cached = await _storage.loadCatalogCache(syncedActiveId);
      await _ref.read(epgProvider.notifier).loadCachedForProfile(syncedActiveId);
      if (cached != null) {
        state = state.copyWith(catalog: cached);
      } else {
        final target = state.activeProfile;
        if (target != null && target.type != PlaylistType.m3uFile) {
          await refreshActivePlaylist();
        }
      }
    }
  }
}

final playlistProvider =
    StateNotifierProvider<PlaylistNotifier, PlaylistState>((ref) {
  return PlaylistNotifier(ref.watch(localStorageProvider), ref);
});
