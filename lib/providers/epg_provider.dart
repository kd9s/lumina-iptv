import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../core/utils/encoding_utils.dart';
import '../data/models/epg_models.dart';
import '../data/services/epg_parser.dart';
import '../data/services/local_storage_service.dart';
import 'playlist_provider.dart';
import 'settings_provider.dart';
import 'storage_provider.dart';

class EpgState {
  final EpgData? data;
  final bool isLoading;
  final String? error;

  const EpgState({
    this.data,
    this.isLoading = false,
    this.error,
  });

  EpgState copyWith({
    EpgData? data,
    bool clearData = false,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) =>
      EpgState(
        data: clearData ? null : (data ?? this.data),
        isLoading: isLoading ?? this.isLoading,
        error: clearError ? null : (error ?? this.error),
      );
}

class EpgNotifier extends StateNotifier<EpgState> {
  final LocalStorageService _storage;
  final Ref _ref;

  EpgNotifier(this._storage, this._ref) : super(const EpgState());

  Future<void> loadCachedForProfile(String? profileId) async {
    if (profileId == null) {
      state = const EpgState();
      return;
    }
    final cached = await _storage.loadEpgCache(profileId);
    state = EpgState(data: cached);
  }

  Future<void> setDemoEpg(String profileId, EpgData demoEpg) async {
    await _storage.saveEpgCache(profileId, demoEpg);
    state = EpgState(data: demoEpg);
  }

  Future<bool> syncEpg({String? overrideUrl}) async {
    final activeProfile = _ref.read(playlistProvider).activeProfile;
    final rawUrl = overrideUrl ?? activeProfile?.epgUrl;
    final url = rawUrl != null ? sanitizeUrlInput(rawUrl) : '';
    if (activeProfile == null || url.isEmpty) {
      return false;
    }

    final settings = _ref.read(settingsProvider);
    final ua = (activeProfile.customUserAgent?.trim().isNotEmpty ?? false)
        ? sanitizeInputText(activeProfile.customUserAgent!)
        : sanitizeInputText(settings.userAgent);

    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final res = await http
          .get(
            Uri.parse(url),
            headers: {
              'User-Agent': ua,
              'Accept-Encoding': 'gzip',
            },
          )
          .timeout(const Duration(seconds: 45));

      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('HTTP ${res.statusCode}');
      }

      Uint8List bytes = res.bodyBytes;
      // Handle .xml.gz payloads automatically (magic bytes 0x1f 0x8b)
      if (bytes.length >= 2 && bytes[0] == 0x1F && bytes[1] == 0x8B) {
        bytes = Uint8List.fromList(gzip.decode(bytes));
      }

      final xmlText = decodeTextBytes(bytes, encoding: 'auto').text;
      final parsed = await compute(
        parseXmltvIsolate,
        XmltvParseArgs(xmlText: xmlText, profileId: activeProfile.id),
      );
      await _storage.saveEpgCache(activeProfile.id, parsed);
      state = EpgState(data: parsed, isLoading: false);
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }
}

final epgProvider = StateNotifierProvider<EpgNotifier, EpgState>((ref) {
  return EpgNotifier(ref.watch(localStorageProvider), ref);
});
