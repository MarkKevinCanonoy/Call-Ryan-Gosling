import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/anime_models.dart';
import '../services/miruro_service.dart';
import '../state/app_controller.dart';
import '../theme/suno_theme.dart';
import '../widgets/suno_widgets.dart';
import 'subtitles_sheet.dart';

class PlayerScreen extends StatefulWidget {
  final AppController controller;
  final PreparedPlayback? initialPlayback;
  final LivePlayerSession? resumeSession;

  const PlayerScreen({
    super.key,
    required this.controller,
    this.initialPlayback,
    this.resumeSession,
  }) : assert(initialPlayback != null || resumeSession != null);

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late final Player _player;
  late final VideoController _videoController;

  late PreparedPlayback _current;
  late String _decoderMode;
  SavedSubtitle? _activeSubtitle;
  double _subDelay = 0.0;
  late double _subtitleSize;
  bool _subtitlesVisible = true;
  bool _fillWidescreen = false;

  bool _overlayVisible = true;
  bool _loadingNextEp = false;
  bool _handedOffToMiniPlayer = false;
  bool _switchingToNextEpisode = false;
  String? _seekFeedbackText;
  Timer? _hideOverlayTimer;
  Timer? _progressTimer;
  Timer? _seekFeedbackTimer;

  bool _isPlaying = false;
  bool _isBuffering = true;
  Duration _position = Duration.zero;
  Duration _buffered = Duration.zero;
  Duration _duration = Duration.zero;
  String? _playerError;

  int? _pendingMasterHeightTarget;
  bool _usingMasterPlaylist = false;

  final List<StreamSubscription<dynamic>> _subs = [];

  @override
  void initState() {
    super.initState();
    _subtitleSize = widget.controller.prefs.subtitleSize;
    _enterLandscapeFullscreen();

    final resumed = widget.resumeSession;
    if (resumed != null) {
      _player = resumed.player;
      _videoController = resumed.videoController;
      _current = resumed.playback;
      _decoderMode = resumed.decoderMode;
      _activeSubtitle = resumed.activeSubtitle;
      _subDelay = resumed.subDelay;
      _subtitlesVisible = resumed.subtitlesVisible;
      _fillWidescreen = resumed.fillWidescreen;
      _position = resumed.position;
      _duration = resumed.duration;
      _buffered = resumed.buffered;
      _isPlaying = resumed.isPlaying;
      _isBuffering = false;
    } else {
      _current = widget.initialPlayback!;
      _decoderMode = widget.controller.prefs.decoderMode;
      _activeSubtitle = _current.subtitle;
      _subDelay = _current.subDelay;

      _player = Player(
        configuration: const PlayerConfiguration(
          title: 'ani-ui',
          bufferSize: 200 * 1024 * 1024,
        ),
      );
      final safeHwdec = Platform.isAndroid ? 'auto-copy' : 'auto-safe';
      _videoController = VideoController(
        _player,
        configuration: VideoControllerConfiguration(
          enableHardwareAcceleration: _decoderMode != 'software',
          hwdec: _decoderMode == 'software' ? 'no' : safeHwdec,
        ),
      );
    }

    _subs.add(_player.stream.playing.listen((playing) {
      if (mounted) setState(() => _isPlaying = playing);
    }));
    _subs.add(_player.stream.buffering.listen((buffering) {
      if (mounted) setState(() => _isBuffering = buffering);
    }));
    _subs.add(_player.stream.position.listen((pos) {
      if (mounted) setState(() => _position = pos);
    }));
    _subs.add(_player.stream.buffer.listen((buf) {
      if (mounted) setState(() => _buffered = buf);
    }));
    _subs.add(_player.stream.duration.listen((dur) {
      if (mounted) setState(() => _duration = dur);
    }));
    _subs.add(_player.stream.tracks.listen(_handleTracksUpdated));
    _subs.add(_player.stream.error.listen((err) {
      if (err.trim().isNotEmpty && mounted) {
        if (_duration == Duration.zero && !_isPlaying) {
          setState(() => _playerError = err);
        }
      }
    }));

    if (resumed != null) {
      // Resume existing live Player cleanly right after texture re-mounts
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        if (_position > Duration.zero) {
          await _player.seek(_position);
        }
        await _player.play();
        _scheduleOverlayAutoHide();
      });
    } else {
      _loadPreparedPlayback(_current);
    }

    _progressTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_position.inSeconds > 0 && _duration.inSeconds > 0) {
        widget.controller.recordProgress(
          title: _current.request.title,
          episode: _current.request.episode,
          positionSec: _position.inSeconds,
          durationSec: _duration.inSeconds,
        );
      }
    });
  }

  void _handleTracksUpdated(Tracks tracks) {
    final targetH = _pendingMasterHeightTarget;
    if (!_usingMasterPlaylist || targetH == null || targetH <= 0) return;

    final videoTracks =
        tracks.video.where((t) => t.id != 'auto' && t.id != 'no').toList();
    if (videoTracks.isEmpty) return;

    VideoTrack? bestMatch;
    var bestDiff = 999999;
    for (final vt in videoTracks) {
      final h = vt.h ?? 0;
      if (h <= 0) continue;
      final diff = (h - targetH).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        bestMatch = vt;
      }
    }
    if (bestMatch != null) {
      _pendingMasterHeightTarget = null;
      unawaited(_player.setVideoTrack(bestMatch));
    }
  }

  Future<void> _enterLandscapeFullscreen() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  Future<void> _restorePortraitSystemUi() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);
  }

  Future<void> _minimizeAndExit() async {
    if (_handedOffToMiniPlayer) return;
    _handedOffToMiniPlayer = true;
    _hideOverlayTimer?.cancel();

    // Pause cleanly so audio doesn't play unexpectedly while browsing,
    // while keeping the exact buffered Player alive for instant resume!
    unawaited(_player.pause());
    if (_position.inSeconds > 0 && _duration.inSeconds > 0) {
      unawaited(
        widget.controller.recordProgress(
          title: _current.request.title,
          episode: _current.request.episode,
          positionSec: _position.inSeconds,
          durationSec: _duration.inSeconds,
        ),
      );
    }

    widget.controller.minimizePlayer(
      LivePlayerSession(
        player: _player,
        videoController: _videoController,
        playback: _current,
        activeSubtitle: _activeSubtitle,
        subDelay: _subDelay,
        subtitlesVisible: _subtitlesVisible,
        fillWidescreen: _fillWidescreen,
        decoderMode: _decoderMode,
        position: _position,
        duration: _duration,
        buffered: _buffered,
        isPlaying: false,
      ),
    );

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _hideOverlayTimer?.cancel();
    _progressTimer?.cancel();
    _seekFeedbackTimer?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    if (_position.inSeconds > 0 && _duration.inSeconds > 0) {
      widget.controller.recordProgress(
        title: _current.request.title,
        episode: _current.request.episode,
        positionSec: _position.inSeconds,
        durationSec: _duration.inSeconds,
      );
    }
    if (!_handedOffToMiniPlayer) {
      _player.dispose();
      widget.controller.markPlayerExited();
    }
    if (!_switchingToNextEpisode) {
      _restorePortraitSystemUi();
    }
    super.dispose();
  }

  Map<String, String> _buildStreamHeaders(ResolvedStream stream) {
    return <String, String>{
      'User-Agent': MiruroService.miruroUserAgent,
      if (stream.refr != null && stream.refr!.isNotEmpty)
        'Referer': stream.refr!,
      if (stream.origin != null && stream.origin!.isNotEmpty)
        'Origin': stream.origin!,
    };
  }

  Future<void> _configureNativeMpvProperties(
    ResolvedStream stream,
    double delaySec, {
    required bool useMaster,
    required String requestedQuality,
  }) async {
    final platform = _player.platform;
    if (platform is! NativePlayer) return;

    final safeHwdec = Platform.isAndroid ? 'auto-copy' : 'auto-safe';
    final props = <String, String>{
      'hwdec': _decoderMode == 'software' ? 'no' : safeHwdec,
      'video-sync': 'audio',
      'framedrop': 'vo',
      'autosync': '30',
      'hr-seek': 'yes',
      'cache': 'yes',
      'cache-secs': '1800',
      'demuxer-readahead-secs': '1800',
      'demuxer-max-bytes': '209715200',
      'demuxer-max-back-bytes': '52428800',
      'user-agent': MiruroService.miruroUserAgent,
      'sub-delay': delaySec.toStringAsFixed(2),
      if (stream.refr != null && stream.refr!.isNotEmpty)
        'referrer': stream.refr!,
    };

    // Enforce exact chosen quality on master .m3u8 via libmpv's hls-bitrate!
    if (useMaster) {
      if (requestedQuality == 'best') {
        props['hls-bitrate'] = 'max';
      } else if (requestedQuality == 'worst') {
        props['hls-bitrate'] = 'min';
      } else if (stream.pickedBandwidth > 0) {
        props['hls-bitrate'] = '${stream.pickedBandwidth}';
      }
    }

    for (final entry in props.entries) {
      try {
        await platform.setProperty(entry.key, entry.value);
      } catch (_) {}
    }
  }

  int? _heightFromQuality(String? quality) {
    if (quality == null) return null;
    final clean = quality.toLowerCase().replaceAll('p', '').trim();
    return int.tryParse(clean);
  }

  Future<void> _loadPreparedPlayback(
    PreparedPlayback prepared, {
    Duration? resumeAt,
    bool forceDirectVariant = false,
  }) async {
    setState(() {
      _playerError = null;
      _isBuffering = true;
      _buffered = Duration.zero;
    });

    try {
      await _videoController.platform.future
          .timeout(const Duration(seconds: 3));
    } catch (_) {}
    if (!mounted) return;

    final stream = prepared.stream;
    final headers = _buildStreamHeaders(stream);

    // Use master .m3u8 whenever split audio is present (keeps video & audio on one clock)
    // AND enforce exact chosen quality via hls-bitrate + video track selection.
    final canUseMaster = !forceDirectVariant &&
        stream.hls &&
        stream.masterUrl != null &&
        stream.masterUrl!.isNotEmpty &&
        (stream.audioUrl != null ||
            prepared.request.quality == 'best' ||
            stream.variants.length <= 1);

    _usingMasterPlaylist = canUseMaster;
    _pendingMasterHeightTarget =
        canUseMaster ? _heightFromQuality(stream.resolvedQuality) : null;

    final targetUrl = canUseMaster ? stream.masterUrl! : stream.videoUrl!;

    await _configureNativeMpvProperties(
      stream,
      _subDelay,
      useMaster: canUseMaster,
      requestedQuality: prepared.request.quality,
    );
    await _player.open(
      Media(
        targetUrl,
        httpHeaders: headers,
        start: resumeAt,
      ),
      play: true,
    );

    if (!mounted) return;

    if (!canUseMaster &&
        stream.audioUrl != null &&
        stream.audioUrl!.isNotEmpty) {
      try {
        await _player.setAudioTrack(
          AudioTrack.uri(stream.audioUrl!, title: 'Primary Audio'),
        );
      } catch (_) {}
    }

    if (_activeSubtitle != null && _subtitlesVisible) {
      await _applySubtitleTrack(_activeSubtitle!);
    }

    if (stream.notice != null && stream.notice!.isNotEmpty) {
      _showSeekBadge(stream.notice!);
    }

    _scheduleOverlayAutoHide();
  }

  Future<void> _applySubtitleTrack(SavedSubtitle? sub) async {
    if (sub == null || !_subtitlesVisible) {
      await _player.setSubtitleTrack(SubtitleTrack.no());
      return;
    }
    try {
      final file = File(sub.filePath);
      if (await file.exists()) {
        final data = await file.readAsString();
        await _player.setSubtitleTrack(
          SubtitleTrack.data(
            data,
            title: sub.label,
            language: 'eng',
          ),
        );
      } else {
        await _player.setSubtitleTrack(
          SubtitleTrack.uri(sub.filePath, title: sub.label, language: 'eng'),
        );
      }
      await _applySubDelay(_subDelay);
    } catch (_) {}
  }

  Future<void> _applySubDelay(double delaySec) async {
    final platform = _player.platform;
    if (platform is NativePlayer) {
      try {
        await platform.setProperty('sub-delay', delaySec.toStringAsFixed(2));
      } catch (_) {}
    }
  }

  void _showSeekBadge(String text) {
    _seekFeedbackTimer?.cancel();
    setState(() => _seekFeedbackText = text);
    _seekFeedbackTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _seekFeedbackText = null);
    });
  }

  Future<void> _resyncAudioVideo() async {
    final cur = _position;
    await _player.seek(cur);
    _showSeekBadge('A/V Re-synced');
    _scheduleOverlayAutoHide();
  }

  Future<void> _setDecoderMode(String nextMode) async {
    if (_decoderMode == nextMode) return;
    setState(() => _decoderMode = nextMode);
    await widget.controller.updatePrefs(
      widget.controller.prefs.copyWith(decoderMode: nextMode),
    );
    final platform = _player.platform;
    if (platform is NativePlayer) {
      try {
        final safeHwdec = Platform.isAndroid ? 'auto-copy' : 'auto-safe';
        await platform.setProperty(
          'hwdec',
          nextMode == 'software' ? 'no' : safeHwdec,
        );
      } catch (_) {}
    }
    await _player.seek(_position);
    _showSeekBadge(
      nextMode == 'software' ? 'Decoder: Software' : 'Decoder: Safe HW',
    );
    _scheduleOverlayAutoHide();
  }

  void _scheduleOverlayAutoHide() {
    _hideOverlayTimer?.cancel();
    _hideOverlayTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _isPlaying && !_loadingNextEp) {
        setState(() => _overlayVisible = false);
      }
    });
  }

  void _toggleOverlay() {
    _hideOverlayTimer?.cancel();
    setState(() => _overlayVisible = !_overlayVisible);
    if (_overlayVisible) {
      _scheduleOverlayAutoHide();
    }
  }

  void _seekRelative(int deltaSeconds) {
    final maxBound = _duration.inSeconds > 0 ? _duration.inSeconds : 999999;
    final targetSec = (_position.inSeconds + deltaSeconds).clamp(0, maxBound);
    _player.seek(Duration(seconds: targetSec));
    _showSeekBadge(
      deltaSeconds > 0 ? '+${deltaSeconds}s' : '${deltaSeconds}s',
    );
    if (_overlayVisible) _scheduleOverlayAutoHide();
  }

  String? _computeNextEpisode() {
    final curEp = _current.request.episode;
    final known = _current.request.knownEpisodes;
    if (known != null && known.isNotEmpty) {
      final idx = known.indexOf(curEp);
      if (idx >= 0 && idx + 1 < known.length) return known[idx + 1];
      if (idx >= 0 && idx + 1 >= known.length) return null;
    }
    final numEp = double.tryParse(curEp);
    if (numEp == null) return null;
    final nextInt = numEp.floor() + 1;
    final total = _current.request.meta?.totalEpisodes;
    if (total != null && nextInt > total) return null;
    return nextInt.toString();
  }

  /// Launches Next Episode in a FRESH Player + VideoController via pushReplacement
  /// (eliminates AndroidVideoController stale-surface black screen & flickering buffer!).
  Future<void> _playNextEpisode() async {
    final nextEp = _computeNextEpisode();
    if (nextEp == null || _loadingNextEp) return;

    setState(() {
      _loadingNextEp = true;
      _overlayVisible = true;
    });
    await _player.pause();

    final nextReq = PlaybackRequest(
      query: _current.request.query,
      title: _current.request.title,
      miruroId: _current.request.miruroId,
      anilistId: _current.request.anilistId,
      index: _current.request.index,
      episode: nextEp,
      mode: _current.request.mode,
      quality: _current.request.quality,
      meta: _current.request.meta,
      knownEpisodes: _current.request.knownEpisodes,
    );

    final prepared = await widget.controller.preparePlayback(
      nextReq,
      forceReplace: true,
    );
    if (!mounted) return;

    if (prepared == null) {
      setState(() => _loadingNextEp = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.controller.activeSession?.message ??
                'Could not load Episode $nextEp.',
          ),
        ),
      );
      return;
    }

    // Keep landscape orientation smoothly while replacing PlayerScreen with a fresh Player!
    _switchingToNextEpisode = true;
    await Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => PlayerScreen(
          controller: widget.controller,
          initialPlayback: prepared,
        ),
      ),
    );
  }

  Future<void> _switchQualityVariant(M3u8Variant variant) async {
    if (_usingMasterPlaylist && variant.height > 0) {
      final videoTracks = _player.state.tracks.video
          .where((t) => t.id != 'auto' && t.id != 'no')
          .toList();
      VideoTrack? match;
      var bestDiff = 999999;
      for (final vt in videoTracks) {
        final h = vt.h ?? 0;
        if (h <= 0) continue;
        final diff = (h - variant.height).abs();
        if (diff < bestDiff) {
          bestDiff = diff;
          match = vt;
        }
      }
      if (match != null) {
        await _player.setVideoTrack(match);
        setState(() {
          _current = PreparedPlayback(
            request: _current.request.copyWith(quality: variant.quality),
            stream: ResolvedStream(
              noSources: false,
              masterUrl: _current.stream.masterUrl,
              videoUrl: variant.url,
              resolvedQuality: variant.quality,
              pickedBandwidth: variant.bandwidth,
              audioUrl: _current.stream.audioUrl,
              refr: _current.stream.refr,
              origin: _current.stream.origin,
              hls: _current.stream.hls,
              serverName: _current.stream.serverName,
              providerSubUrl: _current.stream.providerSubUrl,
              fallbackProviderSub: _current.stream.fallbackProviderSub,
              variants: _current.stream.variants,
            ),
            subtitle: _activeSubtitle,
            subDelay: _subDelay,
          );
        });
        _showSeekBadge('Quality: ${variant.quality}');
        return;
      }
    }

    final resumePos = _position;
    final updatedStream = ResolvedStream(
      noSources: false,
      masterUrl: _current.stream.masterUrl,
      videoUrl: variant.url,
      resolvedQuality: variant.quality,
      pickedBandwidth: variant.bandwidth,
      audioUrl: _current.stream.audioUrl,
      refr: _current.stream.refr,
      origin: _current.stream.origin,
      hls: _current.stream.hls,
      serverName: _current.stream.serverName,
      providerSubUrl: _current.stream.providerSubUrl,
      fallbackProviderSub: _current.stream.fallbackProviderSub,
      variants: _current.stream.variants,
    );
    final updatedPlayback = PreparedPlayback(
      request: _current.request.copyWith(quality: variant.quality),
      stream: updatedStream,
      subtitle: _activeSubtitle,
      subDelay: _subDelay,
    );
    setState(() => _current = updatedPlayback);
    await _loadPreparedPlayback(
      updatedPlayback,
      resumeAt: resumePos,
      forceDirectVariant: true,
    );
  }

  Future<void> _openLiveSubtitleControls() async {
    _hideOverlayTimer?.cancel();
    final res = await showSubtitlesSheet(
      context,
      controller: widget.controller,
      showTitle: _current.request.title,
      searchQuery: _current.request.query,
      miruroId: _current.request.miruroId,
      animeIndex: _current.request.index,
      currentEpisode: _current.request.episode,
      activeSubtitle: _activeSubtitle,
      initialDelay: _subDelay,
      directProviderSubUrl:
          _current.stream.providerSubUrl ?? _current.stream.fallbackProviderSub,
      directProviderReferer: _current.stream.refr,
    );
    if (!mounted) return;
    if (res != null) {
      setState(() {
        _subDelay = res.subDelay;
        _subtitleSize = res.subtitleSize;
        if (res.cleared) {
          _activeSubtitle = null;
          _subtitlesVisible = false;
        } else if (res.subtitle != null) {
          _activeSubtitle = res.subtitle;
          _subtitlesVisible = true;
        }
      });
      await _applySubDelay(_subDelay);
      if (res.cleared || res.subtitle != null) {
        await _applySubtitleTrack(_activeSubtitle);
      }
    }
    _scheduleOverlayAutoHide();
  }

  Future<void> _openExternalPlayer() async {
    final url = _current.stream.masterUrl ?? _current.stream.videoUrl;
    if (url == null) return;
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  static String _fmtDuration(Duration d) {
    final total = d.inSeconds;
    if (total <= 0) return '00:00';
    final hrs = total ~/ 3600;
    final mins = (total % 3600) ~/ 60;
    final secs = total % 60;
    final mm = mins.toString().padLeft(2, '0');
    final ss = secs.toString().padLeft(2, '0');
    return hrs > 0 ? '$hrs:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final nextEp = _computeNextEpisode();
    final variants = _current.stream.variants;
    final maxSec =
        _duration.inSeconds > 0 ? _duration.inSeconds.toDouble() : 1.0;
    final curSec = _position.inSeconds.toDouble().clamp(0.0, maxSec);
    final bufSec = _buffered.inSeconds.toDouble().clamp(curSec, maxSec);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _minimizeAndExit();
        }
      },
      child: Scaffold(
        backgroundColor: SunoTokens.surfaceBlack,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: Video(
                controller: _videoController,
                fit: _fillWidescreen ? BoxFit.cover : BoxFit.contain,
                controls: NoVideoControls,
                subtitleViewConfiguration: SubtitleViewConfiguration(
                  visible: _subtitlesVisible,
                  style: TextStyle(
                    height: 1.35,
                    fontSize: _subtitleSize,
                    letterSpacing: 0.0,
                    wordSpacing: 0.0,
                    color: SunoTokens.surfaceWhite,
                    fontWeight: FontWeight.w600,
                    backgroundColor: const Color(0xAA000000),
                  ),
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                ),
              ),
            ),

            // Single-tap opens HUD, Left/Right Double-tap seeks ±10s
            Positioned.fill(
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _toggleOverlay,
                      onDoubleTap: () => _seekRelative(-10),
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _toggleOverlay,
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _toggleOverlay,
                      onDoubleTap: () => _seekRelative(10),
                    ),
                  ),
                ],
              ),
            ),

            if (_seekFeedbackText != null)
              Center(
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xD9101012),
                      borderRadius: BorderRadius.circular(SunoTokens.rFull),
                      border: Border.all(color: SunoTokens.hairlineStrong),
                    ),
                    child: Text(
                      _seekFeedbackText!,
                      style: SunoTokens.mono(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: SunoTokens.primary,
                      ),
                    ),
                  ),
                ),
              ),

            if (_playerError != null)
              Center(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 440),
                  margin: const EdgeInsets.all(24),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: SunoTokens.surfacePlan,
                    borderRadius: BorderRadius.circular(SunoTokens.rXxl),
                    border: Border.all(color: SunoTokens.accentPink),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Stream mirror interrupted',
                        style: SunoTokens.sans(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: SunoTokens.inkBright,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _playerError!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: SunoTokens.mono(
                          fontSize: 11.5,
                          color: SunoTokens.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          SunoPrimaryPill(
                            label: 'Retry stream',
                            compact: true,
                            onPressed: () => _loadPreparedPlayback(_current),
                          ),
                          SunoGhostPill(
                            label: 'External player',
                            compact: true,
                            onPressed: _openExternalPlayer,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

            // Refined minimal Suno Cinema Overlay (tap outside controls closes HUD immediately)
            if (_overlayVisible)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _toggleOverlay,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: [0.0, 0.24, 0.74, 1.0],
                        colors: [
                          Color(0xCC000000),
                          Color(0x18000000),
                          Color(0x18000000),
                          Color(0xDD000000),
                        ],
                      ),
                    ),
                    child: SafeArea(
                      minimum: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // SLIM TOP BAR
                          Row(
                            children: [
                              IconButton(
                                tooltip: 'Minimize to floating pill',
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                onPressed: _minimizeAndExit,
                                icon: const Icon(
                                  Icons.arrow_back_rounded,
                                  color: SunoTokens.inkBright,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _current.request.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: SunoTokens.sans(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: SunoTokens.inkBright,
                                      ),
                                    ),
                                    Text(
                                      'Ep ${_current.request.episode} · ${_current.request.mode.toUpperCase()} · ${_current.stream.resolvedQuality ?? _current.request.quality}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: SunoTokens.mono(
                                        fontSize: 11,
                                        color: SunoTokens.inkSoft,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),

                              // Subtitles / CC (+ Subtitle Size!)
                              _PlayerIconChip(
                                icon: _subtitlesVisible && _activeSubtitle != null
                                    ? Icons.closed_caption_rounded
                                    : Icons.closed_caption_off_rounded,
                                label: 'CC',
                                highlighted:
                                    _activeSubtitle != null && _subtitlesVisible,
                                onTap: _openLiveSubtitleControls,
                              ),
                              const SizedBox(width: 6),

                              // Quality Switcher
                              if (variants.length > 1) ...[
                                PopupMenuButton<M3u8Variant>(
                                  tooltip: 'Quality',
                                  color: SunoTokens.surfaceControl,
                                  onSelected: _switchQualityVariant,
                                  itemBuilder: (_) => [
                                    for (final v in variants)
                                      PopupMenuItem(
                                        value: v,
                                        child: Text(
                                          v.quality,
                                          style: SunoTokens.mono(
                                            fontSize: 12.5,
                                            color: v.quality ==
                                                    _current
                                                        .stream.resolvedQuality
                                                ? SunoTokens.accentGreen
                                                : SunoTokens.inkBright,
                                          ),
                                        ),
                                      ),
                                  ],
                                  child: IgnorePointer(
                                    child: _PlayerIconChip(
                                      icon: Icons.hd_outlined,
                                      label: _current.stream.resolvedQuality ??
                                          'HD',
                                      onTap: () {},
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],

                              // Fit / Fill 20.5:9 Toggle
                              _PlayerIconChip(
                                icon: _fillWidescreen
                                    ? Icons.fullscreen_exit_rounded
                                    : Icons.aspect_ratio_rounded,
                                label: _fillWidescreen ? 'Fill' : 'Fit',
                                onTap: () {
                                  setState(
                                      () => _fillWidescreen = !_fillWidescreen);
                                  _scheduleOverlayAutoHide();
                                },
                              ),
                              const SizedBox(width: 6),

                              // Sync & Decoder Quick Menu
                              PopupMenuButton<String>(
                                tooltip: 'Sync & decoder',
                                color: SunoTokens.surfaceControl,
                                onSelected: (val) {
                                  if (val == 'resync') {
                                    _resyncAudioVideo();
                                  } else if (val == 'auto' ||
                                      val == 'software') {
                                    _setDecoderMode(val);
                                  }
                                },
                                itemBuilder: (_) => [
                                  PopupMenuItem(
                                    value: 'resync',
                                    child: Row(
                                      children: [
                                        const Icon(Icons.sync_rounded,
                                            size: 18,
                                            color: SunoTokens.inkBright),
                                        const SizedBox(width: 10),
                                        Text(
                                          'Re-sync Audio & Video',
                                          style: SunoTokens.sans(
                                            fontSize: 13.5,
                                            color: SunoTokens.inkBright,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const PopupMenuDivider(),
                                  PopupMenuItem(
                                    value: 'auto',
                                    child: Row(
                                      children: [
                                        Icon(
                                          _decoderMode == 'auto'
                                              ? Icons.check_circle_rounded
                                              : Icons.circle_outlined,
                                          size: 17,
                                          color: _decoderMode == 'auto'
                                              ? SunoTokens.accentGreen
                                              : SunoTokens.inkMuted,
                                        ),
                                        const SizedBox(width: 10),
                                        Text(
                                          'Safe HW (MediaTek)',
                                          style: SunoTokens.sans(
                                            fontSize: 13.5,
                                            color: SunoTokens.inkBright,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  PopupMenuItem(
                                    value: 'software',
                                    child: Row(
                                      children: [
                                        Icon(
                                          _decoderMode == 'software'
                                              ? Icons.check_circle_rounded
                                              : Icons.circle_outlined,
                                          size: 17,
                                          color: _decoderMode == 'software'
                                              ? SunoTokens.accentGreen
                                              : SunoTokens.inkMuted,
                                        ),
                                        const SizedBox(width: 10),
                                        Text(
                                          'Software (No glitches)',
                                          style: SunoTokens.sans(
                                            fontSize: 13.5,
                                            color: SunoTokens.inkBright,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                child: IgnorePointer(
                                  child: _PlayerIconChip(
                                    icon: Icons.tune_rounded,
                                    onTap: () {},
                                  ),
                                ),
                              ),
                            ],
                          ),

                          // CENTER TRANSPORT
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _TransportCircleButton(
                                icon: Icons.replay_10_rounded,
                                tooltip: 'Rewind 10 seconds',
                                size: 50,
                                onTap: () => _seekRelative(-10),
                              ),
                              const SizedBox(width: 28),
                              if (_isBuffering || _loadingNextEp)
                                Container(
                                  width: 64,
                                  height: 64,
                                  padding: const EdgeInsets.all(18),
                                  decoration: BoxDecoration(
                                    color: SunoTokens.primary
                                        .withValues(alpha: 0.92),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const CircularProgressIndicator(
                                    strokeWidth: 2.6,
                                    color: SunoTokens.onPrimary,
                                  ),
                                )
                              else
                                _TransportCircleButton(
                                  icon: _isPlaying
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  tooltip: _isPlaying ? 'Pause' : 'Play',
                                  size: 64,
                                  primary: true,
                                  onTap: () {
                                    _player.playOrPause();
                                    _scheduleOverlayAutoHide();
                                  },
                                ),
                              const SizedBox(width: 28),
                              _TransportCircleButton(
                                icon: Icons.forward_10_rounded,
                                tooltip: 'Forward 10 seconds',
                                size: 50,
                                onTap: () => _seekRelative(10),
                              ),
                            ],
                          ),

                          // BOTTOM SEEKBAR + NEXT EP (no +85s Intro clutter!)
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    _fmtDuration(_position),
                                    style: SunoTokens.mono(
                                      fontSize: 12,
                                      color: SunoTokens.inkBright,
                                    ),
                                  ),
                                  Expanded(
                                    child: SliderTheme(
                                      data: SliderTheme.of(context).copyWith(
                                        activeTrackColor: SunoTokens.auraPink,
                                        secondaryActiveTrackColor:
                                            const Color(0xCCFFFFFF),
                                        inactiveTrackColor:
                                            const Color(0x33FFFFFF),
                                        thumbColor: SunoTokens.primary,
                                        overlayColor: SunoTokens.auraPink
                                            .withValues(alpha: 0.22),
                                        trackHeight: 3.5,
                                      ),
                                      child: Slider(
                                        value: curSec,
                                        secondaryTrackValue: bufSec,
                                        min: 0.0,
                                        max: maxSec,
                                        onChanged: (v) {
                                          setState(() {
                                            _position =
                                                Duration(seconds: v.round());
                                          });
                                        },
                                        onChangeEnd: (v) {
                                          _player.seek(
                                            Duration(seconds: v.round()),
                                          );
                                          _scheduleOverlayAutoHide();
                                        },
                                      ),
                                    ),
                                  ),
                                  Text(
                                    _fmtDuration(_duration),
                                    style: SunoTokens.mono(
                                      fontSize: 12,
                                      color: SunoTokens.inkSoft,
                                    ),
                                  ),
                                ],
                              ),
                              if (nextEp != null)
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    SunoPrimaryPill(
                                      label: _loadingNextEp
                                          ? 'Loading Ep $nextEp...'
                                          : 'Next · Ep $nextEp',
                                      icon: Icons.skip_next_rounded,
                                      compact: true,
                                      isLoading: _loadingNextEp,
                                      onPressed: _playNextEpisode,
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PlayerIconChip extends StatelessWidget {
  final IconData icon;
  final String? label;
  final bool highlighted;
  final VoidCallback onTap;

  const _PlayerIconChip({
    required this.icon,
    this.label,
    this.highlighted = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: highlighted
          ? SunoTokens.tagGreen.withValues(alpha: 0.85)
          : const Color(0x8818181B),
      borderRadius: BorderRadius.circular(SunoTokens.rFull),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SunoTokens.rFull),
        child: Container(
          constraints: const BoxConstraints(minHeight: 42, minWidth: 42),
          padding: EdgeInsets.symmetric(
            horizontal: label != null ? 11 : 10,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SunoTokens.rFull),
            border: Border.all(
              color: highlighted
                  ? SunoTokens.accentGreen.withValues(alpha: 0.5)
                  : SunoTokens.hairlineStrong,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color:
                    highlighted ? SunoTokens.accentGreen : SunoTokens.inkBright,
              ),
              if (label != null) ...[
                const SizedBox(width: 5),
                Text(
                  label!,
                  style: SunoTokens.sans(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: SunoTokens.inkBright,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TransportCircleButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final double size;
  final bool primary;
  final VoidCallback onTap;

  const _TransportCircleButton({
    required this.icon,
    required this.tooltip,
    required this.size,
    this.primary = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: Material(
        color: primary ? SunoTokens.primary : const Color(0x991C1C1F),
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: primary
                  ? null
                  : Border.all(color: SunoTokens.hairlineStrong),
            ),
            child: Icon(
              icon,
              size: primary ? 34 : 26,
              color: primary ? SunoTokens.onPrimary : SunoTokens.inkBright,
            ),
          ),
        ),
      ),
    );
  }
}
