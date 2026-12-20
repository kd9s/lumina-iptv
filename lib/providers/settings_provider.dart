import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/utils/crypto_utils.dart';
import '../data/models/user_state_models.dart';
import '../data/services/local_storage_service.dart';
import 'storage_provider.dart';
import 'sync_provider.dart';

class SettingsNotifier extends StateNotifier<AppSettings> {
  final LocalStorageService _storage;
  final Ref _ref;

  SettingsNotifier(this._storage, this._ref) : super(_storage.loadSettings());

  Future<void> update(AppSettings next) async {
    state = next;
    await _storage.saveSettings(next);
    final meta = _storage.loadSyncMetadata();
    await _storage.saveSyncMetadata(
      meta.copyWith(settingsUpdatedAt: DateTime.now().millisecondsSinceEpoch),
    );
    _ref.read(cloudSyncProvider.notifier).notifyLocalChange();
  }

  Future<void> applyFromSync(AppSettings synced) async {
    state = synced;
    await _storage.saveSettings(synced);
  }

  Future<void> setLanguage(String lang) => update(state.copyWith(language: lang));

  Future<void> setUserAgent(String ua) => update(state.copyWith(userAgent: ua));

  Future<void> setHardwareAcceleration(bool enabled) =>
      update(state.copyWith(hardwareAcceleration: enabled));

  Future<void> setDefaultAspectFit(AspectFitMode fit) =>
      update(state.copyWith(defaultAspectFit: fit));

  Future<void> setSubtitleEncoding(String encoding) =>
      update(state.copyWith(subtitleEncoding: encoding));

  Future<void> setAutoPlayNext(bool enabled) =>
      update(state.copyWith(autoPlayNextEpisode: enabled));

  Future<void> setParentalEnabled(bool enabled) => update(
        state.copyWith(
          parentalControl: state.parentalControl.copyWith(enabled: enabled),
        ),
      );

  Future<void> setParentalPin(String rawPin) => update(
        state.copyWith(
          parentalControl: state.parentalControl.copyWith(
            enabled: true,
            pinHash: hashPin(rawPin),
          ),
        ),
      );

  Future<void> toggleLockedCategory(String categoryId) {
    final current = List<String>.from(state.parentalControl.lockedCategories);
    if (current.contains(categoryId)) {
      current.remove(categoryId);
    } else {
      current.add(categoryId);
    }
    return update(
      state.copyWith(
        parentalControl: state.parentalControl.copyWith(lockedCategories: current),
      ),
    );
  }

  Future<void> addLockedCategories(Iterable<String> categoryIds) {
    final merged = {...state.parentalControl.lockedCategories, ...categoryIds}.toList();
    return update(
      state.copyWith(
        parentalControl: state.parentalControl.copyWith(lockedCategories: merged),
      ),
    );
  }

  bool verifyPin(String rawPin) {
    if (state.parentalControl.pinHash.isEmpty) return true;
    return hashPin(rawPin) == state.parentalControl.pinHash;
  }
}

final settingsProvider = StateNotifierProvider<SettingsNotifier, AppSettings>((ref) {
  return SettingsNotifier(ref.watch(localStorageProvider), ref);
});

/// Session-only unlock state for parental control categories.
final parentalUnlockedProvider = StateProvider<bool>((ref) => false);
