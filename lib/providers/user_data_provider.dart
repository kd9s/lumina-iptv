import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/models/media_models.dart';
import '../data/models/user_state_models.dart';
import '../data/services/local_storage_service.dart';
import 'playlist_provider.dart';
import 'storage_provider.dart';

class FavoritesNotifier extends StateNotifier<List<FavoriteItem>> {
  final LocalStorageService _storage;
  final Ref _ref;

  FavoritesNotifier(this._storage, this._ref) : super(_storage.loadFavorites());

  bool isFavorite(MediaKind kind, String itemId) {
    final profileId = _ref.read(playlistProvider).activeProfileId;
    if (profileId == null) return false;
    final key = '$profileId:${kind.name}:$itemId';
    return state.any((f) => f.key == key);
  }

  Future<void> toggle(MediaKind kind, String itemId) async {
    final profileId = _ref.read(playlistProvider).activeProfileId;
    if (profileId == null) return;
    final key = '$profileId:${kind.name}:$itemId';
    final exists = state.any((f) => f.key == key);
    if (exists) {
      state = state.where((f) => f.key != key).toList();
    } else {
      state = [
        FavoriteItem(
          key: key,
          profileId: profileId,
          itemId: itemId,
          kind: kind,
          addedAt: DateTime.now().millisecondsSinceEpoch,
        ),
        ...state,
      ];
    }
    await _storage.saveFavorites(state);
  }
}

final favoritesProvider =
    StateNotifierProvider<FavoritesNotifier, List<FavoriteItem>>((ref) {
  return FavoritesNotifier(ref.watch(localStorageProvider), ref);
});

class WatchHistoryNotifier extends StateNotifier<List<WatchHistoryItem>> {
  final LocalStorageService _storage;
  final Ref _ref;
  Timer? _debounce;

  WatchHistoryNotifier(this._storage, this._ref)
      : super(_storage.loadWatchHistory());

  void recordProgress(
    PlayableMedia media, {
    required int currentSeconds,
    required int durationSeconds,
  }) {
    final profileId = _ref.read(playlistProvider).activeProfileId;
    if (profileId == null) return;
    final key = '$profileId:${media.kind.name}:${media.id}';
    final entry = WatchHistoryItem(
      key: key,
      profileId: profileId,
      itemId: media.id,
      kind: media.kind,
      title: media.title,
      subtitle: media.subtitle,
      poster: media.poster,
      url: media.url,
      fallbackUrl: media.fallbackUrl,
      currentSeconds: currentSeconds,
      durationSeconds: durationSeconds,
      lastWatchedAt: DateTime.now().millisecondsSinceEpoch,
      categoryName: media.categoryName,
      tvgId: media.tvgId,
      epgChannelId: media.epgChannelId,
      streamId: media.streamId,
      userAgent: media.userAgent,
      referer: media.referer,
    );

    final filtered = state.where((h) => h.key != key).toList();
    state = [entry, ...filtered].take(200).toList();

    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 1200), () {
      _storage.saveWatchHistory(state);
    });
  }

  Future<void> clearAll() async {
    _debounce?.cancel();
    state = [];
    await _storage.saveWatchHistory(const []);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
}

final watchHistoryProvider =
    StateNotifierProvider<WatchHistoryNotifier, List<WatchHistoryItem>>((ref) {
  return WatchHistoryNotifier(ref.watch(localStorageProvider), ref);
});
