import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/models/sync_models.dart';
import '../data/services/cloud_sync_service.dart';
import '../data/services/local_storage_service.dart';
import 'playlist_provider.dart';
import 'settings_provider.dart';
import 'storage_provider.dart';
import 'user_data_provider.dart';

class CloudSyncState {
  final SyncConfig config;
  final bool isSyncing;
  final String? lastError;

  const CloudSyncState({
    this.config = const SyncConfig(),
    this.isSyncing = false,
    this.lastError,
  });

  CloudSyncState copyWith({
    SyncConfig? config,
    bool? isSyncing,
    String? lastError,
    bool clearError = false,
  }) =>
      CloudSyncState(
        config: config ?? this.config,
        isSyncing: isSyncing ?? this.isSyncing,
        lastError: clearError ? null : (lastError ?? this.lastError),
      );
}

class CloudSyncNotifier extends StateNotifier<CloudSyncState> {
  final LocalStorageService _storage;
  final Ref _ref;
  Timer? _autoPushTimer;
  Timer? _periodicPullTimer;
  bool _isApplyingRemote = false;

  CloudSyncNotifier(this._storage, this._ref)
      : super(CloudSyncState(config: _storage.loadSyncConfig())) {
    _startPeriodicSyncLoop();
    // Auto-pull once shortly after startup if linked
    if (state.config.isLinked && state.config.autoSync) {
      Future.delayed(const Duration(milliseconds: 900), () {
        if (mounted) syncNow(silent: true);
      });
    }
  }

  void _startPeriodicSyncLoop() {
    _periodicPullTimer?.cancel();
    // Periodically pull remote changes every 20 seconds so open devices stay in sync
    _periodicPullTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && state.config.isLinked && state.config.autoSync && !state.isSyncing) {
        pullOnlyIfNewer();
      }
    });
  }

  /// Lightweight background poll: pulls remote vault and applies locally ONLY if cloud
  /// revision advanced (avoids redundant KV writes on every 20s tick).
  Future<void> pullOnlyIfNewer() async {
    final cfg = state.config;
    if (!cfg.isLinked || state.isSyncing) return;
    try {
      final pulled = await CloudSyncService.pull(cfg);
      if (pulled.payload == null) return;
      if (pulled.revision > cfg.lastRevision || cfg.lastSyncedAt == null) {
        final localPayload = _buildLocalPayload();
        final merged = CloudSyncService.mergePayloads(localPayload, pulled.payload!);
        await _applyMergedPayload(merged);
        final updatedCfg = state.config.copyWith(
          lastSyncedAt: pulled.updatedAt > 0
              ? pulled.updatedAt
              : DateTime.now().millisecondsSinceEpoch,
          lastRevision: pulled.revision,
        );
        await _storage.saveSyncConfig(updatedCfg);
        if (mounted) {
          state = state.copyWith(config: updatedCfg, clearError: true);
        }
      }
    } catch (_) {
      // Silent background poll failure — retry on next tick
    }
  }

  /// Immediate flush (used when pausing/closing video player so exact second uploads right away).
  Future<void> flushNow() async {
    if (_isApplyingRemote || !state.config.isLinked || !state.config.autoSync) {
      return;
    }
    _autoPushTimer?.cancel();
    await syncNow(silent: true);
  }

  SyncPayload _buildLocalPayload() {
    final playlistState = _ref.read(playlistProvider);
    final favorites = _ref.read(favoritesProvider);
    final history = _ref.read(watchHistoryProvider);
    final settings = _ref.read(settingsProvider);
    final meta = _storage.loadSyncMetadata();

    return SyncPayload(
      version: 1,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      profiles: playlistState.profiles,
      activeProfileId: playlistState.activeProfileId,
      favorites: favorites,
      watchHistory: history,
      settings: settings,
      metadata: meta,
    );
  }

  Future<void> _applyMergedPayload(SyncPayload merged) async {
    _isApplyingRemote = true;
    try {
      await _storage.saveSyncMetadata(merged.metadata);
      await _ref.read(settingsProvider.notifier).applyFromSync(merged.settings);
      await _ref.read(favoritesProvider.notifier).applyFromSync(merged.favorites);
      await _ref.read(watchHistoryProvider.notifier).applyFromSync(merged.watchHistory);
      await _ref
          .read(playlistProvider.notifier)
          .applyFromSync(merged.profiles, merged.activeProfileId);
    } finally {
      _isApplyingRemote = false;
    }
  }

  /// Called by local notifiers whenever profiles, favorites, watch history, or settings change.
  void notifyLocalChange() {
    if (_isApplyingRemote) return;
    if (!state.config.isLinked || !state.config.autoSync) return;

    _autoPushTimer?.cancel();
    _autoPushTimer = Timer(const Duration(milliseconds: 2500), () {
      if (mounted) {
        syncNow(silent: true);
      }
    });
  }

  /// Generates a fresh Sync Code, saves config, and immediately uploads encrypted snapshot.
  Future<String?> enableNewSync() async {
    final newCode = CloudSyncService.generateSyncCode();
    final nextConfig = state.config.copyWith(
      syncCode: newCode,
      autoSync: true,
      clearLastSynced: true,
      lastRevision: 0,
    );
    await _storage.saveSyncConfig(nextConfig);
    state = state.copyWith(config: nextConfig, clearError: true);
    return syncNow();
  }

  /// Links this device to an existing Sync Code, merges cloud + local data, and updates both.
  Future<String?> linkWithCode(String rawCode) async {
    final normalized = CloudSyncService.normalizeSyncCode(rawCode);
    if (!CloudSyncService.isValidSyncCode(normalized)) {
      return 'Invalid sync code';
    }

    final nextConfig = state.config.copyWith(
      syncCode: normalized,
      autoSync: true,
      clearLastSynced: true,
      lastRevision: 0,
    );
    await _storage.saveSyncConfig(nextConfig);
    state = state.copyWith(config: nextConfig, clearError: true);
    return syncNow();
  }

  /// Pulls remote encrypted vault, smart-merges with local data, applies locally, and pushes back.
  Future<String?> syncNow({bool silent = false}) async {
    final cfg = state.config;
    if (!cfg.isLinked) return 'Not linked';
    if (state.isSyncing) return null;

    state = state.copyWith(isSyncing: true, clearError: true);
    try {
      final localPayload = _buildLocalPayload();
      final pulled = await CloudSyncService.pull(cfg);

      final SyncPayload merged = pulled.payload != null
          ? CloudSyncService.mergePayloads(localPayload, pulled.payload!)
          : localPayload;

      if (pulled.payload != null) {
        await _applyMergedPayload(merged);
      }

      final pushed = await CloudSyncService.push(cfg, merged);
      final updatedConfig = state.config.copyWith(
        lastSyncedAt: pushed.updatedAt,
        lastRevision: pushed.revision,
      );
      await _storage.saveSyncConfig(updatedConfig);
      state = state.copyWith(
        config: updatedConfig,
        isSyncing: false,
        clearError: true,
      );
      return null;
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      if (kDebugMode) {
        debugPrint('[LuminaSync] Sync error: $msg');
      }
      state = state.copyWith(
        isSyncing: false,
        lastError: silent ? state.lastError : msg,
      );
      return msg;
    }
  }

  Future<void> setAutoSync(bool enabled) async {
    final next = state.config.copyWith(autoSync: enabled);
    await _storage.saveSyncConfig(next);
    state = state.copyWith(config: next);
  }

  Future<void> setEndpointUrl(String url) async {
    final clean = url.trim();
    if (clean.isEmpty) return;
    final next = state.config.copyWith(endpointUrl: clean);
    await _storage.saveSyncConfig(next);
    state = state.copyWith(config: next);
  }

  Future<void> unlinkDevice({bool deleteCloud = false}) async {
    _autoPushTimer?.cancel();
    if (deleteCloud && state.config.isLinked) {
      try {
        await CloudSyncService.deleteCloudVault(state.config);
      } catch (_) {}
    }
    final cleared = state.config.copyWith(
      clearSyncCode: true,
      clearLastSynced: true,
      lastRevision: 0,
    );
    await _storage.saveSyncConfig(cleared);
    state = CloudSyncState(config: cleared);
  }

  /// 1-click Offline Backup Export (.lumina JSON file).
  Future<String?> exportBackupToFile() async {
    final payload = _buildLocalPayload();
    final jsonStr = CloudSyncService.encodeBackupFile(payload);
    final bytes = Uint8List.fromList(utf8.encode(jsonStr));

    final outputPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Export Lumina IPTV Backup',
      fileName: 'lumina-iptv-backup.lumina',
      type: FileType.custom,
      allowedExtensions: ['lumina', 'json'],
      bytes: bytes,
    );

    if (outputPath == null) return null;
    // On desktop platforms saveFile returns a path without always writing bytes
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      await File(outputPath).writeAsBytes(bytes, flush: true);
    }
    return outputPath;
  }

  /// 1-click Offline Backup Import (.lumina JSON file) merged cleanly into local state.
  Future<bool> importBackupFromFile() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['lumina', 'json'],
      withData: true,
    );
    if (res == null || res.files.isEmpty) return false;

    final file = res.files.first;
    Uint8List? bytes = file.bytes;
    if (bytes == null && file.path != null) {
      bytes = await File(file.path!).readAsBytes();
    }
    if (bytes == null) return false;

    final remotePayload = CloudSyncService.decodeBackupFile(
      utf8.decode(bytes, allowMalformed: true),
    );
    final localPayload = _buildLocalPayload();
    final merged = CloudSyncService.mergePayloads(localPayload, remotePayload);
    await _applyMergedPayload(merged);

    if (state.config.isLinked) {
      await syncNow(silent: true);
    }
    return true;
  }

  @override
  void dispose() {
    _autoPushTimer?.cancel();
    _periodicPullTimer?.cancel();
    super.dispose();
  }
}

final cloudSyncProvider =
    StateNotifierProvider<CloudSyncNotifier, CloudSyncState>((ref) {
  return CloudSyncNotifier(ref.watch(localStorageProvider), ref);
});
