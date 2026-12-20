import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:window_manager/window_manager.dart';
import '../../core/constants/app_constants.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/cinema_theme.dart';
import '../../core/utils/crypto_utils.dart';
import '../../core/utils/encoding_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../data/models/epg_models.dart';
import '../../data/models/media_models.dart';
import '../../data/models/user_state_models.dart';
import '../../data/services/epg_parser.dart';
import '../../data/services/xtream_client.dart';
import '../../providers/epg_provider.dart';
import '../../providers/playlist_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/user_data_provider.dart';

class LuminaPlayerScreen extends ConsumerStatefulWidget {
  final PlayableMedia initialMedia;
  final List<LiveChannel> liveChannelContext;

  const LuminaPlayerScreen({
    super.key,
    required this.initialMedia,
    this.liveChannelContext = const [],
  });

  static Future<void> open(
    BuildContext context, {
    required PlayableMedia media,
    List<LiveChannel> liveChannelContext = const [],
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => LuminaPlayerScreen(
          initialMedia: media,
          liveChannelContext: liveChannelContext,
        ),
      ),
    );
  }

  @override
  ConsumerState<LuminaPlayerScreen> createState() => _LuminaPlayerScreenState();
}

class _LuminaPlayerScreenState extends ConsumerState<LuminaPlayerScreen> {
  late Player _player;
  late VideoController _videoController;
  late PlayableMedia _media;
  late final WatchHistoryNotifier _historyNotifier;

  final FocusNode _keyboardFocus = FocusNode();
  final List<StreamSubscription<dynamic>> _subs = [];

  bool _isPlaying = true;
  bool _isBuffering = true;
  bool _isMuted = false;
  bool _isFullscreen = false;
  bool _controlsVisible = true;
  bool _showChannelDrawer = false;
  bool _triedFallbackUrl = false;
  bool _hwAccel = true;

  double _volume = 100.0;
  double _lastNonZeroVolume = 100.0;
  double _brightness = 1.0; // Software brightness layer (0.2..1.0)
  double _playbackSpeed = 1.0;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _buffer = Duration.zero;

  String? _errorMessage;
  late AspectFitMode _fitMode;

  // Tracks
  List<AudioTrack> _audioTracks = const [];
  AudioTrack _activeAudio = AudioTrack.auto();
  List<SubtitleTrack> _subtitleTracks = const [];
  SubtitleTrack _activeSubtitle = SubtitleTrack.no();

  // External Subtitle Bytes (for instant UTF-8 / Windows-1256 re-encoding)
  Uint8List? _extSubBytes;
  String? _extSubName;
  late String _subEncoding;
  String? _detectedSubEncoding;

  // On-demand Xtream short EPG
  List<EpgProgram> _shortEpg = const [];

  // Touch gesture HUD feedback
  String? _gestureHudText;
  IconData? _gestureHudIcon;
  Timer? _hideControlsTimer;
  Timer? _gestureHudTimer;
  double _horizontalDragSeconds = 0;
  int _lastHistorySavedSecond = -10;

  @override
  void initState() {
    super.initState();
    _media = widget.initialMedia;
    _historyNotifier = ref.read(watchHistoryProvider.notifier);
    final settings = ref.read(settingsProvider);
    _fitMode = settings.defaultAspectFit;
    _hwAccel = settings.hardwareAcceleration;
    _subEncoding = settings.subtitleEncoding;

    _initPlayerInstance(_hwAccel);
    _openCurrentMedia();
    _enterImmersiveModeIfMobile();
    _resetHideTimer();
  }

  void _initPlayerInstance(bool hwAccel) {
    _player = Player(
      configuration: const PlayerConfiguration(
        bufferSize: 64 * 1024 * 1024, // 64MB smooth buffer for 4K / HEVC / IPTV
      ),
    );
    _videoController = VideoController(
      _player,
      configuration: VideoControllerConfiguration(
        enableHardwareAcceleration: hwAccel,
      ),
    );

    _subs.addAll([
      _player.stream.playing.listen((v) {
        if (!mounted) return;
        final wasPlaying = _isPlaying;
        setState(() => _isPlaying = v);
        // Flush exact timestamp immediately when pausing a movie/episode
        if (wasPlaying && !v && _media.kind != PlayableKind.live) {
          ref.read(watchHistoryProvider.notifier).recordProgress(
                _media,
                currentSeconds: _position.inSeconds,
                durationSeconds: _duration.inSeconds,
                immediate: true,
              );
        }
      }),
      _player.stream.buffering.listen((v) {
        if (mounted) setState(() => _isBuffering = v);
      }),
      _player.stream.position.listen((pos) {
        if (!mounted) return;
        setState(() => _position = pos);
        if (_media.kind != PlayableKind.live &&
            (pos.inSeconds - _lastHistorySavedSecond).abs() >= 5) {
          _lastHistorySavedSecond = pos.inSeconds;
          ref.read(watchHistoryProvider.notifier).recordProgress(
                _media,
                currentSeconds: pos.inSeconds,
                durationSeconds: _duration.inSeconds,
              );
        }
      }),
      _player.stream.duration.listen((dur) {
        if (mounted) setState(() => _duration = dur);
      }),
      _player.stream.buffer.listen((buf) {
        if (mounted) setState(() => _buffer = buf);
      }),
      _player.stream.volume.listen((vol) {
        if (mounted) {
          setState(() {
            _volume = vol;
            _isMuted = vol <= 0.1;
          });
        }
      }),
      _player.stream.tracks.listen((tracks) {
        if (mounted) {
          setState(() {
            _audioTracks = tracks.audio;
            _subtitleTracks = tracks.subtitle;
          });
        }
      }),
      _player.stream.track.listen((track) {
        if (mounted) {
          setState(() {
            _activeAudio = track.audio;
            _activeSubtitle = track.subtitle;
          });
        }
      }),
      _player.stream.completed.listen((done) {
        if (done &&
            _media.nextEpisode != null &&
            ref.read(settingsProvider).autoPlayNextEpisode) {
          _switchToMedia(_media.nextEpisode!);
        }
      }),
      _player.stream.error.listen((err) {
        if (!mounted || err.trim().isEmpty) return;
        debugPrint('[LuminaPlayer/libmpv] Stream error: $err');
        // Auto-fallback to .ts if Xtream .m3u8 fails
        if (!_triedFallbackUrl &&
            _media.fallbackUrl != null &&
            _media.fallbackUrl!.isNotEmpty) {
          _triedFallbackUrl = true;
          debugPrint(
            '[LuminaPlayer/libmpv] Falling back to MPEG-TS: ${_media.fallbackUrl}',
          );
          _openUrl(_media.fallbackUrl!);
          return;
        }
        setState(() {
          _errorMessage = err;
          _isBuffering = false;
        });
      }),
    ]);
  }

  Future<void> _enterImmersiveModeIfMobile() async {
    if (PlatformUtils.isIOS) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
        DeviceOrientation.portraitUp,
      ]);
    }
  }

  Future<void> _restorePlatformWindow() async {
    if (PlatformUtils.isWindows && _isFullscreen) {
      await windowManager.setFullScreen(false);
    }
    if (PlatformUtils.isIOS) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
  }

  Map<String, String> _buildHttpHeaders() {
    final settings = ref.read(settingsProvider);
    final activeProfile = ref.read(playlistProvider).activeProfile;
    final ua = (_media.userAgent?.trim().isNotEmpty ?? false)
        ? _media.userAgent!.trim()
        : (activeProfile?.customUserAgent?.trim().isNotEmpty ?? false)
            ? activeProfile!.customUserAgent!.trim()
            : settings.userAgent;

    return <String, String>{
      'User-Agent': ua,
      if (_media.referer != null && _media.referer!.trim().isNotEmpty)
        'Referer': _media.referer!.trim(),
    };
  }

  Future<void> _openCurrentMedia() async {
    _triedFallbackUrl = false;
    _lastHistorySavedSecond = -10;
    _shortEpg = const [];
    setState(() {
      _errorMessage = null;
      _isBuffering = true;
      _position = Duration.zero;
      _duration = Duration.zero;
    });

    // Record watch history entry immediately and trigger sync
    ref.read(watchHistoryProvider.notifier).recordProgress(
          _media,
          currentSeconds: _media.resumeSeconds,
          durationSeconds: 0,
          immediate: true,
        );

    await _openUrl(
      _media.url,
      start: (_media.kind != PlayableKind.live && _media.resumeSeconds > 5)
          ? Duration(seconds: _media.resumeSeconds)
          : null,
    );

    _fetchShortEpgIfNeeded();
  }

  Future<void> _openUrl(String url, {Duration? start}) async {
    final cleanUrl = sanitizeUrlInput(url);
    try {
      await _player.open(
        Media(
          cleanUrl,
          httpHeaders: _buildHttpHeaders(),
          start: start,
        ),
        play: true,
      );
      if (_playbackSpeed != 1.0 && _media.kind != PlayableKind.live) {
        await _player.setRate(_playbackSpeed);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isBuffering = false;
        });
      }
    }
  }

  Future<void> _fetchShortEpgIfNeeded() async {
    if (_media.kind != PlayableKind.live || _media.streamId == null) return;
    final epg = ref.read(epgProvider).data;
    final existing = EpgParser.getNowNextByIds(
      epg,
      epgChannelId: _media.epgChannelId,
      tvgId: _media.tvgId,
      name: _media.title,
    );
    if (existing.current != null) return;

    final profile = ref.read(playlistProvider).activeProfile;
    if (profile == null) return;
    final list = await XtreamClient.fetchShortEpg(
      profile,
      _media.streamId!,
      ref.read(settingsProvider).userAgent,
    );
    if (mounted && list.isNotEmpty) {
      setState(() => _shortEpg = list);
    }
  }

  void _switchToMedia(PlayableMedia next) {
    setState(() => _media = next);
    _openCurrentMedia();
    _resetHideTimer();
  }

  void _zapChannel(int delta) {
    if (_media.kind != PlayableKind.live || widget.liveChannelContext.length < 2) {
      return;
    }
    final idx = widget.liveChannelContext.indexWhere((c) => c.id == _media.id);
    if (idx == -1) return;
    final nextIdx =
        (idx + delta + widget.liveChannelContext.length) % widget.liveChannelContext.length;
    _switchToMedia(PlayableMedia.fromLiveChannel(widget.liveChannelContext[nextIdx]));
  }

  Future<void> _toggleHardwareAcceleration() async {
    final next = !_hwAccel;
    final resumePos = _position;
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    await _player.dispose();

    await ref.read(settingsProvider.notifier).setHardwareAcceleration(next);
    setState(() => _hwAccel = next);
    _initPlayerInstance(next);
    await _openUrl(
      _triedFallbackUrl && _media.fallbackUrl != null
          ? _media.fallbackUrl!
          : _media.url,
      start: _media.kind != PlayableKind.live ? resumePos : null,
    );
  }

  Future<void> _toggleFullscreen() async {
    final next = !_isFullscreen;
    setState(() => _isFullscreen = next);
    if (PlatformUtils.isWindows) {
      await windowManager.setFullScreen(next);
    } else if (PlatformUtils.isIOS) {
      if (next) {
        await SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      } else {
        await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      }
    }
  }

  void _toggleMute() {
    if (_isMuted || _volume <= 0.1) {
      _player.setVolume(_lastNonZeroVolume > 5 ? _lastNonZeroVolume : 80);
    } else {
      _lastNonZeroVolume = _volume;
      _player.setVolume(0);
    }
  }

  void _seekBy(int deltaSeconds) {
    if (_media.kind == PlayableKind.live || _duration.inSeconds <= 0) return;
    final targetSec = (_position.inSeconds + deltaSeconds).clamp(0, _duration.inSeconds);
    _player.seek(Duration(seconds: targetSec));
    _showGestureHud(
      deltaSeconds > 0 ? Icons.fast_forward_rounded : Icons.fast_rewind_rounded,
      '${deltaSeconds > 0 ? '+' : ''}${deltaSeconds}s',
    );
  }

  void _cycleAspectFit() {
    const values = AspectFitMode.values;
    final next = values[(values.indexOf(_fitMode) + 1) % values.length];
    setState(() => _fitMode = next);
    final str = AppStrings.of(context);
    _showGestureHud(Icons.aspect_ratio_rounded, _fitLabel(str, next));
  }

  void _resetHideTimer() {
    if (!_controlsVisible) {
      setState(() => _controlsVisible = true);
    }
    _hideControlsTimer?.cancel();
    _hideControlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && !_showChannelDrawer && _errorMessage == null) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _showGestureHud(IconData icon, String text) {
    setState(() {
      _gestureHudIcon = icon;
      _gestureHudText = text;
    });
    _gestureHudTimer?.cancel();
    _gestureHudTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) {
        setState(() {
          _gestureHudIcon = null;
          _gestureHudText = null;
        });
      }
    });
  }

  Future<void> _pickExternalSubtitle() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['srt', 'vtt', 'ass', 'ssa', 'sub'],
      withData: true,
    );
    if (res == null || res.files.isEmpty) return;
    final file = res.files.first;
    Uint8List? bytes = file.bytes;
    if (bytes == null && file.path != null) {
      bytes = await File(file.path!).readAsBytes();
    }
    if (bytes == null) return;

    _extSubBytes = bytes;
    _extSubName = file.name;
    await _applyExternalSubtitle();
  }

  Future<void> _applyExternalSubtitle() async {
    if (_extSubBytes == null) return;
    final decoded = decodeTextBytes(_extSubBytes!, encoding: _subEncoding);
    final vtt = normalizeToWebVtt(decoded.text);
    setState(() => _detectedSubEncoding = decoded.detectedEncoding);
    await _player.setSubtitleTrack(
      SubtitleTrack.data(vtt, title: _extSubName ?? 'External', language: 'ar'),
    );
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return;
    _resetHideTimer();
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final isShift = HardwareKeyboard.instance.isShiftPressed;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyK) {
      _player.playOrPause();
    } else if (key == LogicalKeyboardKey.keyF) {
      _toggleFullscreen();
    } else if (key == LogicalKeyboardKey.keyM) {
      _toggleMute();
    } else if (key == LogicalKeyboardKey.keyA) {
      _cycleAspectFit();
    } else if (key == LogicalKeyboardKey.keyC) {
      if (_activeSubtitle != SubtitleTrack.no()) {
        _player.setSubtitleTrack(SubtitleTrack.no());
      } else if (_subtitleTracks.length > 2) {
        _player.setSubtitleTrack(_subtitleTracks[2]);
      }
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _seekBy(isRtl ? -10 : 10);
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _seekBy(isRtl ? 10 : -10);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      if (isShift && _media.kind == PlayableKind.live) {
        _zapChannel(-1);
      } else {
        final next = (_volume + 5).clamp(0.0, 100.0);
        _player.setVolume(next);
        _showGestureHud(Icons.volume_up_rounded, '${next.round()}%');
      }
    } else if (key == LogicalKeyboardKey.arrowDown) {
      if (isShift && _media.kind == PlayableKind.live) {
        _zapChannel(1);
      } else {
        final next = (_volume - 5).clamp(0.0, 100.0);
        _player.setVolume(next);
        _showGestureHud(Icons.volume_down_rounded, '${next.round()}%');
      }
    } else if (key == LogicalKeyboardKey.escape) {
      if (_showChannelDrawer) {
        setState(() => _showChannelDrawer = false);
      } else if (_isFullscreen) {
        _toggleFullscreen();
      } else {
        Navigator.of(context).pop();
      }
    }
  }

  String _fitLabel(AppStrings s, AspectFitMode mode) {
    switch (mode) {
      case AspectFitMode.contain:
        return s.t('player.fitContain');
      case AspectFitMode.cover:
        return s.t('player.fitCover');
      case AspectFitMode.fill:
        return s.t('player.fitFill');
      case AspectFitMode.ratio16x9:
        return s.t('player.fit169');
      case AspectFitMode.ratio4x3:
        return s.t('player.fit43');
    }
  }

  BoxFit get _boxFit {
    switch (_fitMode) {
      case AspectFitMode.contain:
        return BoxFit.contain;
      case AspectFitMode.cover:
        return BoxFit.cover;
      case AspectFitMode.fill:
      case AspectFitMode.ratio16x9:
      case AspectFitMode.ratio4x3:
        return BoxFit.fill;
    }
  }

  double? get _forcedAspectRatio {
    switch (_fitMode) {
      case AspectFitMode.ratio16x9:
        return 16 / 9;
      case AspectFitMode.ratio4x3:
        return 4 / 3;
      default:
        return null;
    }
  }

  NowNextInfo _resolveNowNext() {
    if (_media.kind != PlayableKind.live) return NowNextInfo.empty;
    final epg = ref.read(epgProvider).data;
    final xml = EpgParser.getNowNextByIds(
      epg,
      epgChannelId: _media.epgChannelId,
      tvgId: _media.tvgId,
      name: _media.title,
    );
    if (xml.current != null || xml.next != null) return xml;
    if (_shortEpg.isEmpty) return NowNextInfo.empty;

    final now = DateTime.now().millisecondsSinceEpoch;
    EpgProgram? cur;
    EpgProgram? nxt;
    for (int i = 0; i < _shortEpg.length; i++) {
      final p = _shortEpg[i];
      if (p.startMs <= now && p.stopMs > now) {
        cur = p;
        nxt = i + 1 < _shortEpg.length ? _shortEpg[i + 1] : null;
        break;
      }
    }
    if (cur == null) return NowNextInfo(next: _shortEpg.first);
    final total = (cur.stopMs - cur.startMs).clamp(1, 1 << 31);
    final pct = (((now - cur.startMs).clamp(0, total) / total) * 100).round();
    final rem = ((cur.stopMs - now) / 60000).ceil().clamp(1, 999);
    return NowNextInfo(current: cur, next: nxt, progressPercent: pct, remainingMinutes: rem);
  }

  @override
  void dispose() {
    // Immediately flush final playback position to local storage & cloud sync on player exit
    _historyNotifier.recordProgress(
      _media,
      currentSeconds: _position.inSeconds,
      durationSeconds: _duration.inSeconds,
      immediate: true,
    );
    _hideControlsTimer?.cancel();
    _gestureHudTimer?.cancel();
    _keyboardFocus.dispose();
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    _restorePlatformWindow();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final lang = ref.watch(settingsProvider).language;
    final isRtl = lang == 'ar';
    final nowNext = _resolveNowNext();

    return Scaffold(
      backgroundColor: Colors.black,
      body: KeyboardListener(
        focusNode: _keyboardFocus,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: MouseRegion(
          onHover: (_) => _resetHideTimer(),
          child: LayoutBuilder(
            builder: (context, constraints) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  // 1. Native libmpv Video Surface
                  Center(
                    child: _forcedAspectRatio != null
                        ? AspectRatio(
                            aspectRatio: _forcedAspectRatio!,
                            child: _buildVideoWidget(),
                          )
                        : _buildVideoWidget(),
                  ),

                  // 2. Software Brightness Dimmer Layer (for touch left-edge brightness gesture)
                  if (_brightness < 0.99)
                    IgnorePointer(
                      child: Container(
                        color: Colors.black.withValues(alpha: (1.0 - _brightness).clamp(0.0, 0.8)),
                      ),
                    ),

                  // 3. Unified Tap + Touch Gesture Detector (Brightness / Volume / Seek / Double-tap)
                  GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: () {
                      if (_controlsVisible) {
                        setState(() => _controlsVisible = false);
                      } else {
                        _resetHideTimer();
                      }
                    },
                    onDoubleTapDown: (details) {
                      final x = details.localPosition.dx;
                      final w = constraints.maxWidth;
                      if (_media.kind == PlayableKind.live) {
                        _toggleFullscreen();
                        return;
                      }
                      if (x < w * 0.35) {
                        _seekBy(isRtl ? 10 : -10);
                      } else if (x > w * 0.65) {
                        _seekBy(isRtl ? -10 : 10);
                      } else {
                        _player.playOrPause();
                      }
                    },
                    onVerticalDragUpdate: (details) {
                      final x = details.localPosition.dx;
                      final delta = -details.delta.dy / (constraints.maxHeight * 0.65);
                      if (x < constraints.maxWidth / 2) {
                        // Left side -> Brightness
                        final next = (_brightness + delta).clamp(0.2, 1.0);
                        setState(() => _brightness = next);
                        _showGestureHud(
                          Icons.brightness_6_rounded,
                          '${s.t('player.brightness')} ${(next * 100).round()}%',
                        );
                      } else {
                        // Right side -> Volume
                        final next = (_volume + delta * 100).clamp(0.0, 100.0);
                        _player.setVolume(next);
                        _showGestureHud(
                          next <= 0.1
                              ? Icons.volume_off_rounded
                              : Icons.volume_up_rounded,
                          '${s.t('player.volume')} ${next.round()}%',
                        );
                      }
                    },
                    onHorizontalDragStart: (_) {
                      _horizontalDragSeconds = 0;
                    },
                    onHorizontalDragUpdate: (details) {
                      if (_media.kind == PlayableKind.live || _duration.inSeconds <= 0) {
                        return;
                      }
                      final dir = isRtl ? -1 : 1;
                      _horizontalDragSeconds += (details.delta.dx * dir) * 0.25;
                      final secs = _horizontalDragSeconds.round();
                      if (secs != 0) {
                        _showGestureHud(
                          secs > 0 ? Icons.fast_forward_rounded : Icons.fast_rewind_rounded,
                          '${secs > 0 ? '+' : ''}${secs}s',
                        );
                      }
                    },
                    onHorizontalDragEnd: (_) {
                      final secs = _horizontalDragSeconds.round();
                      if (secs != 0) _seekBy(secs);
                      _horizontalDragSeconds = 0;
                    },
                    child: const SizedBox.expand(),
                  ),

                  // 4. Center Gesture HUD Pill
                  if (_gestureHudText != null)
                    IgnorePointer(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_gestureHudIcon != null) ...[
                                Icon(_gestureHudIcon, color: CinemaColors.accent, size: 22),
                                const SizedBox(width: 10),
                              ],
                              Text(
                                _gestureHudText!,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // 5. Loading / Buffering Indicator
                  if (_isBuffering && _errorMessage == null)
                    IgnorePointer(
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(
                              color: CinemaColors.accent,
                              strokeWidth: 3.5,
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                _position == Duration.zero
                                    ? s.t('player.loading')
                                    : s.t('player.buffering'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // 6. Error Overlay
                  if (_errorMessage != null)
                    Container(
                      color: Colors.black.withValues(alpha: 0.85),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(24),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: CinemaColors.panel,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: CinemaColors.borderStrong),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                color: Color(0xFFEF4444),
                                size: 42,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                s.t('player.errorTitle'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _errorMessage!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: CinemaColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 20),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                alignment: WrapAlignment.center,
                                children: [
                                  ElevatedButton.icon(
                                    onPressed: _openCurrentMedia,
                                    icon: const Icon(Icons.refresh_rounded, size: 18),
                                    label: Text(s.t('player.retry')),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _toggleHardwareAcceleration,
                                    icon: const Icon(Icons.memory_rounded, size: 18),
                                    label: Text(
                                      '${s.t('player.hwAccel')}: ${_hwAccel ? 'OFF' : 'ON'}',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // 7. Top & Bottom Controls Overlay
                  AnimatedOpacity(
                    opacity: _controlsVisible ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 220),
                    child: IgnorePointer(
                      ignoring: !_controlsVisible,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildTopBar(s, lang, nowNext),
                          _buildBottomBar(s, isRtl),
                        ],
                      ),
                    ),
                  ),

                  // 8. Quick Live Channel Zapping Drawer
                  if (_showChannelDrawer && widget.liveChannelContext.isNotEmpty)
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Container(
                        width: 300,
                        color: CinemaColors.surface.withValues(alpha: 0.96),
                        child: SafeArea(
                          child: Column(
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        s.t('live.channelsDrawer'),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      onPressed: () =>
                                          setState(() => _showChannelDrawer = false),
                                      icon: const Icon(Icons.close_rounded, size: 20),
                                    ),
                                  ],
                                ),
                              ),
                              const Divider(height: 1),
                              Expanded(
                                child: ListView.builder(
                                  itemCount: widget.liveChannelContext.length,
                                  itemExtent: 60,
                                  itemBuilder: (context, index) {
                                    final ch = widget.liveChannelContext[index];
                                    final active = ch.id == _media.id;
                                    return ListTile(
                                      selected: active,
                                      selectedTileColor:
                                          CinemaColors.accent.withValues(alpha: 0.2),
                                      leading: Container(
                                        width: 38,
                                        height: 38,
                                        decoration: BoxDecoration(
                                          color: Colors.black45,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: ch.logo != null
                                            ? Image.network(
                                                ch.logo!,
                                                fit: BoxFit.contain,
                                                errorBuilder: (_, _, _) => const Icon(
                                                  Icons.live_tv_rounded,
                                                  size: 18,
                                                  color: CinemaColors.textMuted,
                                                ),
                                              )
                                            : const Icon(
                                                Icons.live_tv_rounded,
                                                size: 18,
                                                color: CinemaColors.textMuted,
                                              ),
                                      ),
                                      title: Text(
                                        ch.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      subtitle: Text(
                                        ch.categoryName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: CinemaColors.textSecondary,
                                        ),
                                      ),
                                      onTap: () => _switchToMedia(
                                        PlayableMedia.fromLiveChannel(ch),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildVideoWidget() {
    return Video(
      controller: _videoController,
      fit: _boxFit,
      controls: NoVideoControls,
      wakelock: true,
      subtitleViewConfiguration: SubtitleViewConfiguration(
        style: GoogleFonts.cairo(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          backgroundColor: const Color(0xBB08090D),
          height: 1.45,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      ),
    );
  }

  Widget _buildTopBar(AppStrings s, String lang, NowNextInfo nowNext) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xE6000000), Color(0x80000000), Colors.transparent],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: IconButton.styleFrom(backgroundColor: Colors.white12),
                    icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                _media.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (_media.kind == PlayableKind.live) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: CinemaColors.accent,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  s.t('live.liveBadge'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (_media.subtitle != null && _media.subtitle!.isNotEmpty)
                          Text(
                            '${_media.subtitle!}  •  ${s.t('player.nativeEngine')} (${_hwAccel ? 'GPU' : 'CPU'})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: CinemaColors.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (_media.kind == PlayableKind.live &&
                      widget.liveChannelContext.length > 1)
                    IconButton(
                      onPressed: () =>
                          setState(() => _showChannelDrawer = !_showChannelDrawer),
                      style: IconButton.styleFrom(
                        backgroundColor: _showChannelDrawer
                            ? CinemaColors.accent
                            : Colors.white12,
                      ),
                      tooltip: s.t('live.channelsDrawer'),
                      icon: const Icon(Icons.list_rounded, color: Colors.white),
                    ),
                  const SizedBox(width: 6),
                  IconButton(
                    onPressed: _toggleHardwareAcceleration,
                    style: IconButton.styleFrom(
                      backgroundColor: _hwAccel
                          ? CinemaColors.emerald.withValues(alpha: 0.25)
                          : Colors.white12,
                    ),
                    tooltip: s.t('player.hwAccel'),
                    icon: Icon(
                      Icons.memory_rounded,
                      color: _hwAccel ? CinemaColors.emerald : Colors.white70,
                      size: 20,
                    ),
                  ),
                  if (PlatformUtils.isDesktopPlatform) ...[
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: () => _showShortcutsDialog(s),
                      style: IconButton.styleFrom(backgroundColor: Colors.white12),
                      tooltip: s.t('player.shortcuts'),
                      icon: const Icon(Icons.keyboard_rounded, color: Colors.white, size: 20),
                    ),
                  ],
                ],
              ),
              if (nowNext.current != null) ...[
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              '${s.t('live.nowPlaying')}: ',
                              style: const TextStyle(
                                color: CinemaColors.accent,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Expanded(
                              child: Text(
                                nowNext.current!.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              '${formatClockMs(nowNext.current!.startMs, lang)} – ${formatClockMs(nowNext.current!.stopMs, lang)}',
                              style: const TextStyle(
                                color: CinemaColors.textSecondary,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: nowNext.progressPercent / 100.0,
                            minHeight: 3,
                            backgroundColor: Colors.white12,
                            color: CinemaColors.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomBar(AppStrings s, bool isRtl) {
    final isVod = _media.kind != PlayableKind.live && _duration.inSeconds > 0;
    final posSec = _position.inSeconds.toDouble();
    final durSec = _duration.inSeconds.toDouble().clamp(1.0, double.infinity);

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Color(0xF2000000), Color(0x99000000), Colors.transparent],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isVod)
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    children: [
                      Text(
                        formatDurationObj(_position),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      Expanded(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3.5,
                            activeTrackColor: CinemaColors.accent,
                            secondaryActiveTrackColor: Colors.white30,
                            inactiveTrackColor: Colors.white12,
                            thumbColor: CinemaColors.accentHover,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 6,
                            ),
                          ),
                          child: Slider(
                            value: posSec.clamp(0.0, durSec),
                            secondaryTrackValue:
                                _buffer.inSeconds.toDouble().clamp(0.0, durSec),
                            max: durSec,
                            onChanged: (v) {
                              _resetHideTimer();
                              _player.seek(Duration(seconds: v.round()));
                            },
                          ),
                        ),
                      ),
                      Text(
                        formatDurationObj(_duration),
                        style: const TextStyle(
                          color: CinemaColors.textSecondary,
                          fontSize: 11,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),

              // Control Buttons Row
              Row(
                children: [
                  IconButton(
                    onPressed: _player.playOrPause,
                    style: IconButton.styleFrom(
                      backgroundColor: CinemaColors.accent,
                      foregroundColor: Colors.white,
                    ),
                    icon: Icon(
                      _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (_media.kind == PlayableKind.live &&
                      widget.liveChannelContext.length > 1) ...[
                    IconButton(
                      onPressed: () => _zapChannel(-1),
                      tooltip: s.t('live.prevChannel'),
                      icon: Icon(
                        isRtl
                            ? Icons.skip_next_rounded
                            : Icons.skip_previous_rounded,
                        color: Colors.white,
                      ),
                    ),
                    IconButton(
                      onPressed: () => _zapChannel(1),
                      tooltip: s.t('live.nextChannel'),
                      icon: Icon(
                        isRtl
                            ? Icons.skip_previous_rounded
                            : Icons.skip_next_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ] else ...[
                    IconButton(
                      onPressed: () => _seekBy(-10),
                      icon: const Icon(Icons.replay_10_rounded, color: Colors.white),
                    ),
                    IconButton(
                      onPressed: () => _seekBy(10),
                      icon: const Icon(Icons.forward_10_rounded, color: Colors.white),
                    ),
                  ],

                  if (_media.nextEpisode != null)
                    TextButton.icon(
                      onPressed: () => _switchToMedia(_media.nextEpisode!),
                      icon: const Icon(Icons.skip_next_rounded, size: 18),
                      label: Text(s.t('series.nextEpisode')),
                      style: TextButton.styleFrom(foregroundColor: Colors.white),
                    ),

                  // Desktop volume slider
                  if (PlatformUtils.isDesktopPlatform) ...[
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: _toggleMute,
                      icon: Icon(
                        _isMuted || _volume <= 0.1
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded,
                        color: _isMuted ? Colors.redAccent : Colors.white,
                        size: 20,
                      ),
                    ),
                    SizedBox(
                      width: 90,
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Slider(
                          value: _volume.clamp(0.0, 100.0),
                          max: 100,
                          activeColor: CinemaColors.accent,
                          inactiveColor: Colors.white24,
                          onChanged: (v) => _player.setVolume(v),
                        ),
                      ),
                    ),
                  ],

                  const Spacer(),

                  // Audio Tracks
                  IconButton(
                    onPressed: () => _showAudioSheet(s),
                    tooltip: s.t('player.audioTracks'),
                    icon: const Icon(Icons.audiotrack_rounded, color: Colors.white, size: 20),
                  ),
                  // Subtitles + UTF-8 / Windows-1256
                  IconButton(
                    onPressed: () => _showSubtitlesSheet(s),
                    tooltip: s.t('player.subtitles'),
                    icon: Icon(
                      Icons.subtitles_rounded,
                      color: _activeSubtitle != SubtitleTrack.no()
                          ? CinemaColors.accent
                          : Colors.white,
                      size: 20,
                    ),
                  ),
                  // Speed (VOD)
                  if (_media.kind != PlayableKind.live)
                    TextButton(
                      onPressed: () => _showSpeedSheet(s),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        minimumSize: const Size(44, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: Text(
                        '${_playbackSpeed}x',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                      ),
                    ),
                  // Aspect Ratio / Fit
                  IconButton(
                    onPressed: () => _showAspectFitSheet(s),
                    tooltip: s.t('player.aspectRatio'),
                    icon: const Icon(Icons.aspect_ratio_rounded, color: Colors.white, size: 20),
                  ),
                  // Fullscreen
                  IconButton(
                    onPressed: _toggleFullscreen,
                    tooltip: _isFullscreen
                        ? s.t('player.exitFullscreen')
                        : s.t('player.fullscreen'),
                    icon: Icon(
                      _isFullscreen
                          ? Icons.fullscreen_exit_rounded
                          : Icons.fullscreen_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAudioSheet(AppStrings s) {
    final tracks = _audioTracks
        .where((t) => t.id != 'no' && t.id != 'auto')
        .toList();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: CinemaColors.panel,
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              s.t('player.audioTracks'),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 10),
            ListTile(
              title: const Text('Auto'),
              trailing: _activeAudio.id == 'auto'
                  ? const Icon(Icons.check_rounded, color: CinemaColors.accent)
                  : null,
              onTap: () {
                _player.setAudioTrack(AudioTrack.auto());
                Navigator.pop(context);
              },
            ),
            ...tracks.map(
              (tr) => ListTile(
                title: Text(
                  tr.title ?? tr.language ?? 'Audio #${tr.id}',
                  style: const TextStyle(fontSize: 14),
                ),
                subtitle: Text(
                  [tr.language, tr.codec, tr.channels]
                      .where((e) => e != null && e.isNotEmpty)
                      .join(' · '),
                  style: const TextStyle(fontSize: 11, color: CinemaColors.textSecondary),
                ),
                trailing: _activeAudio.id == tr.id
                    ? const Icon(Icons.check_rounded, color: CinemaColors.accent)
                    : null,
                onTap: () {
                  _player.setAudioTrack(tr);
                  Navigator.pop(context);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSubtitlesSheet(AppStrings s) {
    final embedded = _subtitleTracks
        .where((t) => t.id != 'no' && t.id != 'auto')
        .toList();

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: CinemaColors.panel,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                s.t('player.subtitles'),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const SizedBox(height: 10),
              ListTile(
                title: Text(s.t('player.subtitlesOff')),
                trailing: _activeSubtitle.id == 'no'
                    ? const Icon(Icons.check_rounded, color: CinemaColors.accent)
                    : null,
                onTap: () {
                  _player.setSubtitleTrack(SubtitleTrack.no());
                  Navigator.pop(ctx);
                },
              ),
              ...embedded.map(
                (tr) => ListTile(
                  title: Text(tr.title ?? tr.language ?? 'Subtitle #${tr.id}'),
                  subtitle: tr.language != null
                      ? Text(
                          tr.language!,
                          style: const TextStyle(
                            fontSize: 11,
                            color: CinemaColors.textSecondary,
                          ),
                        )
                      : null,
                  trailing: _activeSubtitle.id == tr.id
                      ? const Icon(Icons.check_rounded, color: CinemaColors.accent)
                      : null,
                  onTap: () {
                    _player.setSubtitleTrack(tr);
                    Navigator.pop(ctx);
                  },
                ),
              ),
              if (_extSubName != null)
                ListTile(
                  leading: const Icon(Icons.description_rounded, color: CinemaColors.accent),
                  title: Text(
                    '$_extSubName (${_detectedSubEncoding ?? _subEncoding})',
                    style: const TextStyle(fontSize: 13),
                  ),
                  onTap: () {
                    _applyExternalSubtitle();
                    Navigator.pop(ctx);
                  },
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  Navigator.pop(ctx);
                  await _pickExternalSubtitle();
                },
                icon: const Icon(Icons.upload_file_rounded, size: 18),
                label: Text(s.t('player.loadExternalSub')),
              ),
              const Divider(height: 24),
              Text(
                s.t('player.subEncoding'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: CinemaColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ('auto', s.t('player.encodingAuto')),
                  ('utf-8', s.t('player.encodingUtf8')),
                  ('windows-1256', s.t('player.encodingWin1256')),
                ].map((pair) {
                  final selected = _subEncoding == pair.$1;
                  return ChoiceChip(
                    label: Text(pair.$2, style: const TextStyle(fontSize: 12)),
                    selected: selected,
                    selectedColor: CinemaColors.accent,
                    onSelected: (_) {
                      setState(() => _subEncoding = pair.$1);
                      setSheetState(() {});
                      if (_extSubBytes != null) {
                        _applyExternalSubtitle();
                      }
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAspectFitSheet(AppStrings s) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: CinemaColors.panel,
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              s.t('player.aspectRatio'),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 8),
            ...AspectFitMode.values.map(
              (mode) => ListTile(
                title: Text(_fitLabel(s, mode)),
                trailing: _fitMode == mode
                    ? const Icon(Icons.check_rounded, color: CinemaColors.accent)
                    : null,
                onTap: () {
                  setState(() => _fitMode = mode);
                  Navigator.pop(context);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSpeedSheet(AppStrings s) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: CinemaColors.panel,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.t('player.speed'),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AppConstants.playbackSpeeds.map((spd) {
                  return ChoiceChip(
                    label: Text('${spd}x'),
                    selected: _playbackSpeed == spd,
                    selectedColor: CinemaColors.accent,
                    onSelected: (_) {
                      setState(() => _playbackSpeed = spd);
                      _player.setRate(spd);
                      Navigator.pop(context);
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showShortcutsDialog(AppStrings s) {
    final shortcuts = [
      ('Space / K', 'Play / Pause'),
      ('F', s.t('player.fullscreen')),
      ('M', 'Mute / Unmute'),
      ('← / →', 'Seek ±10s'),
      ('↑ / ↓', '${s.t('player.volume')} ±5%'),
      ('Shift + ↑ / ↓', '${s.t('live.prevChannel')} / ${s.t('live.nextChannel')}'),
      ('A', s.t('player.aspectRatio')),
      ('C', s.t('player.subtitles')),
      ('Esc', s.t('app.close')),
    ];
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(s.t('player.shortcuts')),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: shortcuts
                .map(
                  (pair) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(pair.$2, style: const TextStyle(fontSize: 13)),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white10,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            pair.$1,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(s.t('app.close')),
          ),
        ],
      ),
    );
  }
}
