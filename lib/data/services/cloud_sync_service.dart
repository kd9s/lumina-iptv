import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart' as crypto_pkg;
import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;
import '../../core/utils/encoding_utils.dart';
import '../models/playlist_profile.dart';
import '../models/sync_models.dart';
import '../models/user_state_models.dart';
import 'xtream_client.dart';

class DerivedVaultKeys {
  final String vaultId;
  final String authToken;
  final SecretKey encryptionKey;

  const DerivedVaultKeys({
    required this.vaultId,
    required this.authToken,
    required this.encryptionKey,
  });
}

class CloudPullResult {
  final SyncPayload? payload;
  final int revision;
  final int updatedAt;

  const CloudPullResult({
    this.payload,
    this.revision = 0,
    this.updatedAt = 0,
  });
}

class CloudPushResult {
  final int revision;
  final int updatedAt;

  const CloudPushResult({required this.revision, required this.updatedAt});
}

class CloudSyncService {
  CloudSyncService._();

  static const String _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static final AesGcm _aesGcm = AesGcm.with256bits();
  static final Pbkdf2 _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 10000,
    bits: 256,
  );

  /// Generates a high-entropy human-friendly code: LUMN-XXXX-XXXX-XXXX (60-bit entropy).
  static String generateSyncCode() {
    final rng = Random.secure();
    String chunk() => List.generate(
          4,
          (_) => _codeAlphabet[rng.nextInt(_codeAlphabet.length)],
        ).join();
    return 'LUMN-${chunk()}-${chunk()}-${chunk()}';
  }

  /// Normalizes user-entered or QR-scanned sync codes (stripping invisible BiDi marks).
  static String normalizeSyncCode(String raw) {
    final cleaned = sanitizeUrlInput(raw).toUpperCase();
    if (cleaned.startsWith('LUMN-')) return cleaned;
    final alnum = cleaned.replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (alnum.length == 16 && alnum.startsWith('LUMN')) {
      return 'LUMN-${alnum.substring(4, 8)}-${alnum.substring(8, 12)}-${alnum.substring(12, 16)}';
    }
    if (alnum.length == 12) {
      return 'LUMN-${alnum.substring(0, 4)}-${alnum.substring(4, 8)}-${alnum.substring(8, 12)}';
    }
    return cleaned;
  }

  static bool isValidSyncCode(String raw) {
    final norm = normalizeSyncCode(raw);
    return norm.replaceAll('-', '').length >= 10;
  }

  static String _sha256Hex(String input) {
    return crypto_pkg.sha256.convert(utf8.encode(input)).toString();
  }

  /// Zero-knowledge key derivation:
  /// - vaultId & authToken are one-way SHA-256 hashes (server never sees raw code)
  /// - encryptionKey is PBKDF2-HMAC-SHA256 derived locally and never leaves the device
  static Future<DerivedVaultKeys> deriveKeys(String rawCode) async {
    final code = normalizeSyncCode(rawCode);
    final vaultId = _sha256Hex('lumina-sync-vault-id::v1::$code');
    final authToken = _sha256Hex('lumina-sync-auth-token::v1::$code');
    final secretKey = await _pbkdf2.deriveKeyFromPassword(
      password: code,
      nonce: utf8.encode('lumina-iptv-e2ee-salt-v1'),
    );
    return DerivedVaultKeys(
      vaultId: vaultId,
      authToken: authToken,
      encryptionKey: secretKey,
    );
  }

  static Future<Map<String, dynamic>> encryptPayload(
    SyncPayload payload,
    SecretKey key,
  ) async {
    final plaintext = utf8.encode(jsonEncode(payload.toJson()));
    final nonce = _aesGcm.newNonce();
    final box = await _aesGcm.encrypt(
      plaintext,
      secretKey: key,
      nonce: nonce,
    );
    return {
      'ciphertext': base64Encode(box.cipherText),
      'nonce': base64Encode(box.nonce),
      'mac': base64Encode(box.mac.bytes),
      'updatedAt': payload.updatedAt,
    };
  }

  static Future<SyncPayload> decryptEnvelope(
    Map<String, dynamic> envelope,
    SecretKey key,
  ) async {
    final cipherBytes = base64Decode(envelope['ciphertext'].toString());
    final nonceBytes = base64Decode(envelope['nonce'].toString());
    final macBytes = base64Decode(envelope['mac'].toString());

    final clearBytes = await _aesGcm.decrypt(
      SecretBox(cipherBytes, nonce: nonceBytes, mac: Mac(macBytes)),
      secretKey: key,
    );
    final jsonMap = Map<String, dynamic>.from(
      jsonDecode(utf8.decode(clearBytes)) as Map,
    );
    return SyncPayload.fromJson(jsonMap);
  }

  /// Computes a stable cross-device signature so identical Xtream/M3U subscriptions
  /// added independently on two devices merge into one canonical profile instead of duplicating.
  static String profileSignature(PlaylistProfile p) {
    if (p.type == PlaylistType.xtream &&
        p.serverUrl != null &&
        p.username != null) {
      final normServer = XtreamClient.normalizeServerUrl(p.serverUrl!).toLowerCase();
      final normUser = sanitizeInputText(p.username!).toLowerCase();
      return 'xtream::$normServer::$normUser';
    }
    if (p.type == PlaylistType.m3uUrl && p.m3uUrl != null) {
      return 'm3u_url::${sanitizeUrlInput(p.m3uUrl!).toLowerCase()}';
    }
    if (p.localFileName == 'lumina-demo.m3u') {
      return 'demo::lumina-demo.m3u';
    }
    return 'id::${p.id}';
  }

  /// Conflict-free multi-device merge combining profiles, favorites, watch history & settings.
  static SyncPayload mergePayloads(SyncPayload local, SyncPayload remote) {
    // 1. Merge deletion tombstones (newest tombstone wins)
    final mergedDeletedProfiles = <String, int>{
      ...local.metadata.deletedProfiles,
    };
    remote.metadata.deletedProfiles.forEach((id, ts) {
      final prev = mergedDeletedProfiles[id] ?? 0;
      if (ts > prev) mergedDeletedProfiles[id] = ts;
    });

    final mergedDeletedFavs = <String, int>{
      ...local.metadata.deletedFavorites,
    };
    remote.metadata.deletedFavorites.forEach((key, ts) {
      final prev = mergedDeletedFavs[key] ?? 0;
      if (ts > prev) mergedDeletedFavs[key] = ts;
    });

    final historyClearedAt =
        max(local.metadata.historyClearedAt, remote.metadata.historyClearedAt);

    // 2. Merge & deduplicate Playlist Profiles by canonical signature (respecting deletions)
    final bySig = <String, PlaylistProfile>{};
    final idRemap = <String, String>{};

    // Process oldest profiles first so the canonical profile ID stays stable across syncs
    final allCandidates = [...remote.profiles, ...local.profiles]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    for (final p in allCandidates) {
      final deletedAt = mergedDeletedProfiles[p.id] ?? 0;
      final itemTs = max(p.createdAt, p.lastSyncedAt ?? 0);
      if (deletedAt >= itemTs && deletedAt > 0) continue;

      final sig = profileSignature(p);
      final existing = bySig[sig];
      if (existing == null) {
        bySig[sig] = p;
        idRemap[p.id] = p.id;
      } else {
        // Keep the canonical (oldest) ID, while adopting fresher metadata/counts if newer
        idRemap[p.id] = existing.id;
        final existingTs = max(existing.createdAt, existing.lastSyncedAt ?? 0);
        if (itemTs > existingTs) {
          bySig[sig] = PlaylistProfile(
            id: existing.id,
            name: p.name,
            type: p.type,
            serverUrl: p.serverUrl,
            username: p.username,
            password: p.password,
            m3uUrl: p.m3uUrl,
            localFileName: p.localFileName,
            epgUrl: p.epgUrl ?? existing.epgUrl,
            customUserAgent: p.customUserAgent ?? existing.customUserAgent,
            createdAt: existing.createdAt,
            lastSyncedAt: p.lastSyncedAt ?? existing.lastSyncedAt,
            accountInfo: p.accountInfo ?? existing.accountInfo,
            counts: p.counts ?? existing.counts,
          );
        }
      }
    }

    final profileMap = <String, PlaylistProfile>{
      for (final p in bySig.values) p.id: p,
    };
    final mergedProfiles = profileMap.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    // Active profile: remap local active ID first, then remote, else first available
    String? activeId =
        local.activeProfileId != null ? (idRemap[local.activeProfileId!] ?? local.activeProfileId) : null;
    if (activeId == null || !profileMap.containsKey(activeId)) {
      final remappedRemote = remote.activeProfileId != null
          ? (idRemap[remote.activeProfileId!] ?? remote.activeProfileId)
          : null;
      if (remappedRemote != null && profileMap.containsKey(remappedRemote)) {
        activeId = remappedRemote;
      } else {
        activeId = mergedProfiles.isNotEmpty ? mergedProfiles.first.id : null;
      }
    }

    // 3. Merge Favorites (remapped to canonical profile ID, respecting deletions)
    final favMap = <String, FavoriteItem>{};
    for (final rawFav in [...remote.favorites, ...local.favorites]) {
      final canonicalProfileId = idRemap[rawFav.profileId] ?? rawFav.profileId;
      if (!profileMap.containsKey(canonicalProfileId)) continue;

      final canonicalKey = '$canonicalProfileId:${rawFav.kind.name}:${rawFav.itemId}';
      final deletedAt = max(
        mergedDeletedFavs[rawFav.key] ?? 0,
        mergedDeletedFavs[canonicalKey] ?? 0,
      );
      if (deletedAt >= rawFav.addedAt && deletedAt > 0) continue;

      final remapped = FavoriteItem(
        key: canonicalKey,
        profileId: canonicalProfileId,
        itemId: rawFav.itemId,
        kind: rawFav.kind,
        addedAt: rawFav.addedAt,
      );

      final existing = favMap[canonicalKey];
      if (existing == null || remapped.addedAt > existing.addedAt) {
        favMap[canonicalKey] = remapped;
      }
    }
    final mergedFavorites = favMap.values.toList()
      ..sort((a, b) => b.addedAt.compareTo(a.addedAt));

    // 4. Merge Watch History (remapped to canonical profile ID, newest lastWatchedAt wins)
    final histMap = <String, WatchHistoryItem>{};
    for (final rawHist in [...remote.watchHistory, ...local.watchHistory]) {
      if (rawHist.lastWatchedAt <= historyClearedAt) continue;
      final canonicalProfileId = idRemap[rawHist.profileId] ?? rawHist.profileId;
      if (!profileMap.containsKey(canonicalProfileId)) continue;

      final canonicalKey = '$canonicalProfileId:${rawHist.kind.name}:${rawHist.itemId}';
      final remapped = WatchHistoryItem(
        key: canonicalKey,
        profileId: canonicalProfileId,
        itemId: rawHist.itemId,
        kind: rawHist.kind,
        title: rawHist.title,
        subtitle: rawHist.subtitle,
        poster: rawHist.poster,
        url: rawHist.url,
        fallbackUrl: rawHist.fallbackUrl,
        currentSeconds: rawHist.currentSeconds,
        durationSeconds: rawHist.durationSeconds,
        lastWatchedAt: rawHist.lastWatchedAt,
        categoryName: rawHist.categoryName,
        tvgId: rawHist.tvgId,
        epgChannelId: rawHist.epgChannelId,
        streamId: rawHist.streamId,
        userAgent: rawHist.userAgent,
        referer: rawHist.referer,
      );

      final existing = histMap[canonicalKey];
      if (existing == null || remapped.lastWatchedAt > existing.lastWatchedAt) {
        histMap[canonicalKey] = remapped;
      }
    }
    final mergedHistory = histMap.values.toList()
      ..sort((a, b) => b.lastWatchedAt.compareTo(a.lastWatchedAt));

    // 5. Merge Settings (newer settingsUpdatedAt wins)
    final useRemoteSettings =
        remote.metadata.settingsUpdatedAt > local.metadata.settingsUpdatedAt;
    final mergedSettings = useRemoteSettings ? remote.settings : local.settings;
    final mergedSettingsTs =
        max(local.metadata.settingsUpdatedAt, remote.metadata.settingsUpdatedAt);

    return SyncPayload(
      version: 1,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      profiles: mergedProfiles,
      activeProfileId: activeId,
      favorites: mergedFavorites,
      watchHistory: mergedHistory.take(200).toList(),
      settings: mergedSettings,
      metadata: SyncMetadata(
        deletedProfiles: mergedDeletedProfiles,
        deletedFavorites: mergedDeletedFavs,
        historyClearedAt: historyClearedAt,
        settingsUpdatedAt: mergedSettingsTs,
      ),
    );
  }

  static Uri _vaultUri(String endpointUrl, String vaultId) {
    final cleanBase = endpointUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$cleanBase/v1/vault/$vaultId');
  }

  static Future<CloudPullResult> pull(SyncConfig config) async {
    if (!config.isLinked) {
      throw Exception('Sync is not linked');
    }
    final keys = await deriveKeys(config.syncCode!);
    final res = await http.get(
      _vaultUri(config.endpointUrl, keys.vaultId),
      headers: {'X-Sync-Auth': keys.authToken},
    ).timeout(const Duration(seconds: 20));

    if (res.statusCode == 404) {
      return const CloudPullResult(payload: null, revision: 0, updatedAt: 0);
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Cloud sync pull failed (HTTP ${res.statusCode})');
    }

    final body = Map<String, dynamic>.from(jsonDecode(res.body) as Map);
    final payload = await decryptEnvelope(body, keys.encryptionKey);
    return CloudPullResult(
      payload: payload,
      revision: (body['revision'] as num?)?.toInt() ?? 0,
      updatedAt: (body['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }

  static Future<CloudPushResult> push(
    SyncConfig config,
    SyncPayload payload,
  ) async {
    if (!config.isLinked) {
      throw Exception('Sync is not linked');
    }
    final keys = await deriveKeys(config.syncCode!);
    final envelope = await encryptPayload(payload, keys.encryptionKey);
    final res = await http
        .put(
          _vaultUri(config.endpointUrl, keys.vaultId),
          headers: {
            'Content-Type': 'application/json; charset=utf-8',
            'X-Sync-Auth': keys.authToken,
          },
          body: jsonEncode(envelope),
        )
        .timeout(const Duration(seconds: 25));

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Cloud sync push failed (HTTP ${res.statusCode})');
    }

    final body = Map<String, dynamic>.from(jsonDecode(res.body) as Map);
    return CloudPushResult(
      revision: (body['revision'] as num?)?.toInt() ?? 1,
      updatedAt: (body['updatedAt'] as num?)?.toInt() ?? payload.updatedAt,
    );
  }

  static Future<void> deleteCloudVault(SyncConfig config) async {
    if (!config.isLinked) return;
    final keys = await deriveKeys(config.syncCode!);
    await http.delete(
      _vaultUri(config.endpointUrl, keys.vaultId),
      headers: {'X-Sync-Auth': keys.authToken},
    ).timeout(const Duration(seconds: 15));
  }

  static String encodeBackupFile(SyncPayload payload) =>
      const JsonEncoder.withIndent('  ').convert(payload.toJson());

  static SyncPayload decodeBackupFile(String content) {
    final map = Map<String, dynamic>.from(jsonDecode(content) as Map);
    return SyncPayload.fromJson(map);
  }
}
