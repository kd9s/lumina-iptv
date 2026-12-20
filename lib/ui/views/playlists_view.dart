import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/cinema_theme.dart';
import '../../core/utils/crypto_utils.dart';
import '../../data/models/playlist_profile.dart';
import '../../providers/playlist_provider.dart';
import '../../providers/settings_provider.dart';

class PlaylistsView extends ConsumerWidget {
  const PlaylistsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final state = ref.watch(playlistProvider);
    final lang = ref.watch(settingsProvider).language;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.t('playlists.title'),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                Text(
                  s.t('playlists.subtitle'),
                  style: const TextStyle(
                    fontSize: 12,
                    color: CinemaColors.textSecondary,
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: state.isSyncing
                      ? null
                      : () async {
                          await ref
                              .read(playlistProvider.notifier)
                              .loadDemoPlaylist();
                        },
                  icon: const Icon(
                    Icons.auto_awesome_rounded,
                    size: 16,
                    color: CinemaColors.gold,
                  ),
                  label: Text(s.t('playlists.loadDemo')),
                ),
                ElevatedButton.icon(
                  onPressed: state.isSyncing
                      ? null
                      : () => _showAddPlaylistDialog(context, ref),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(s.t('playlists.addNew')),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 22),
        if (state.profiles.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 54, horizontal: 24),
            decoration: BoxDecoration(
              color: CinemaColors.panel,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: CinemaColors.border),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.playlist_add_rounded,
                  size: 48,
                  color: CinemaColors.textMuted,
                ),
                const SizedBox(height: 12),
                Text(
                  s.t('home.welcomeTitle'),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () => _showAddPlaylistDialog(context, ref),
                  icon: const Icon(Icons.add_rounded),
                  label: Text(s.t('playlists.addNew')),
                ),
              ],
            ),
          )
        else
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: state.profiles.map((prof) {
              final isActive = prof.id == state.activeProfileId;
              return ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 290, maxWidth: 380),
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: isActive ? CinemaColors.card : CinemaColors.panel,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isActive ? CinemaColors.accent : CinemaColors.border,
                      width: isActive ? 1.4 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              prof.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (isActive)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: CinemaColors.emerald.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                s.t('playlists.active'),
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: CinemaColors.emerald,
                                ),
                              ),
                            ),
                          IconButton(
                            onPressed: () => ref
                                .read(playlistProvider.notifier)
                                .deleteProfile(prof.id),
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: CinemaColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        prof.type == PlaylistType.xtream
                            ? s.t('playlists.typeXtream')
                            : prof.type == PlaylistType.m3uUrl
                                ? s.t('playlists.typeM3uUrl')
                                : s.t('playlists.typeM3uFile'),
                        style: const TextStyle(
                          fontSize: 11,
                          color: CinemaColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: CinemaColors.bg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          prof.serverUrl ?? prof.m3uUrl ?? prof.localFileName ?? '—',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                            fontSize: 11,
                            fontFamily: 'monospace',
                            color: CinemaColors.textSecondary,
                          ),
                        ),
                      ),
                      if (prof.counts != null) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            _miniCount(prof.counts!.live, s.t('nav.live')),
                            const SizedBox(width: 8),
                            _miniCount(prof.counts!.movies, s.t('nav.movies')),
                            const SizedBox(width: 8),
                            _miniCount(prof.counts!.series, s.t('nav.series')),
                          ],
                        ),
                      ],
                      if (prof.accountInfo != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          '${s.t('home.expiryDate')}: ${formatExpDate(prof.accountInfo!.expDate, lang)}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: CinemaColors.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          if (!isActive)
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () => ref
                                    .read(playlistProvider.notifier)
                                    .selectProfile(prof.id),
                                child: Text(s.t('playlists.activate')),
                              ),
                            ),
                          if (isActive && prof.type != PlaylistType.m3uFile)
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: state.isSyncing
                                    ? null
                                    : () => ref
                                        .read(playlistProvider.notifier)
                                        .refreshActivePlaylist(),
                                icon: const Icon(Icons.refresh_rounded, size: 16),
                                label: Text(s.t('playlists.sync')),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
      ],
    );
  }

  Widget _miniCount(int value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: CinemaColors.bg.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              '$value',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: CinemaColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddPlaylistDialog(BuildContext context, WidgetRef ref) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _AddPlaylistDialog(),
    );
  }
}

class _AddPlaylistDialog extends ConsumerStatefulWidget {
  const _AddPlaylistDialog();

  @override
  ConsumerState<_AddPlaylistDialog> createState() => _AddPlaylistDialogState();
}

class _AddPlaylistDialogState extends ConsumerState<_AddPlaylistDialog> {
  PlaylistType _type = PlaylistType.xtream;
  final _nameCtrl = TextEditingController();
  final _serverCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _m3uUrlCtrl = TextEditingController();
  final _epgUrlCtrl = TextEditingController();
  final _uaCtrl = TextEditingController();

  String? _pickedFileName;
  Uint8List? _pickedFileBytes;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _serverCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    _m3uUrlCtrl.dispose();
    _epgUrlCtrl.dispose();
    _uaCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickLocalM3u() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['m3u', 'm3u8', 'txt'],
      withData: true,
    );
    if (res == null || res.files.isEmpty) return;
    final file = res.files.first;
    Uint8List? bytes = file.bytes;
    if (bytes == null && file.path != null) {
      bytes = await File(file.path!).readAsBytes();
    }
    if (bytes == null) return;
    setState(() {
      _pickedFileName = file.name;
      _pickedFileBytes = bytes;
      if (_nameCtrl.text.trim().isEmpty) {
        _nameCtrl.text = file.name.replaceAll(RegExp(r'\.(m3u8?|txt)$', caseSensitive: false), '');
      }
    });
  }

  Future<void> _submit() async {
    final s = AppStrings.of(context);
    setState(() {
      _submitting = true;
      _error = null;
    });

    final fallbackName = _type == PlaylistType.xtream
        ? (_userCtrl.text.trim().isNotEmpty ? _userCtrl.text.trim() : 'Xtream Profile')
        : _type == PlaylistType.m3uFile
            ? (_pickedFileName ?? 'Local M3U')
            : 'M3U Playlist';

    final err = await ref.read(playlistProvider.notifier).addAndSyncProfile(
          name: _nameCtrl.text.trim().isNotEmpty ? _nameCtrl.text.trim() : fallbackName,
          type: _type,
          serverUrl: _type == PlaylistType.xtream ? _serverCtrl.text : null,
          username: _type == PlaylistType.xtream ? _userCtrl.text : null,
          password: _type == PlaylistType.xtream ? _passCtrl.text : null,
          m3uUrl: _type == PlaylistType.m3uUrl ? _m3uUrlCtrl.text : null,
          localFileName: _type == PlaylistType.m3uFile ? _pickedFileName : null,
          localFileBytes: _type == PlaylistType.m3uFile ? _pickedFileBytes : null,
          epgUrl: _epgUrlCtrl.text,
          customUserAgent: _uaCtrl.text,
        );

    if (!mounted) return;
    if (err == null) {
      final catalog = ref.read(playlistProvider).catalog;
      Navigator.of(context).pop();
      if (catalog != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.t('playlists.syncSuccess', {
                'live': catalog.liveChannels.length,
                'movies': catalog.movies.length,
                'series': catalog.series.length,
              }),
            ),
          ),
        );
      }
    } else {
      setState(() {
        _submitting = false;
        _error = s.t('playlists.syncFailed', {'error': err});
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AlertDialog(
      title: Text(
        s.t('playlists.addNew'),
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<PlaylistType>(
                selected: {_type},
                onSelectionChanged: (set) => setState(() => _type = set.first),
                segments: [
                  ButtonSegment(
                    value: PlaylistType.xtream,
                    label: Text(
                      'Xtream',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                  ),
                  ButtonSegment(
                    value: PlaylistType.m3uUrl,
                    label: Text(
                      s.isArabic ? 'رابط M3U' : 'M3U URL',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                  ),
                  ButtonSegment(
                    value: PlaylistType.m3uFile,
                    label: Text(
                      s.isArabic ? 'ملف M3U' : 'M3U File',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: s.t('playlists.profileName'),
                  hintText: s.t('playlists.profileNamePlaceholder'),
                ),
              ),
              const SizedBox(height: 12),
              if (_type == PlaylistType.xtream) ...[
                TextField(
                  controller: _serverCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: s.t('playlists.serverUrl'),
                    hintText: 'http://example.com:8080',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _userCtrl,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          labelText: s.t('playlists.username'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _passCtrl,
                        obscureText: true,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          labelText: s.t('playlists.password'),
                        ),
                      ),
                    ),
                  ],
                ),
              ] else if (_type == PlaylistType.m3uUrl) ...[
                TextField(
                  controller: _m3uUrlCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: s.t('playlists.m3uUrl'),
                    hintText: 'http://example.com/playlist.m3u8',
                  ),
                ),
              ] else ...[
                OutlinedButton.icon(
                  onPressed: _pickLocalM3u,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                  ),
                  icon: const Icon(Icons.upload_file_rounded, color: CinemaColors.accent),
                  label: Text(
                    _pickedFileName != null
                        ? s.t('playlists.fileSelected', {'name': _pickedFileName})
                        : s.t('playlists.pickFile'),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _epgUrlCtrl,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: s.t('playlists.epgUrl'),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _uaCtrl,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: s.t('playlists.customUa'),
                  hintText: 'VLC/3.0.20 LibVLC/3.0.20',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFEF4444),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: Text(s.t('app.cancel')),
        ),
        ElevatedButton(
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(s.t('app.save')),
        ),
      ],
    );
  }
}
