import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../models/anime_models.dart';
import '../services/anilist_service.dart';
import '../services/miruro_service.dart';
import '../services/storage_service.dart';
import '../services/subtitle_service.dart';

class PlaybackRequest {
  final String query;
  final String title;
  final String miruroId;
  final String anilistId;
  final int index;
  final String episode;
  final String mode; // 'dub' | 'sub'
  final String quality;
  final AniListMeta? meta;
  final List<String>? knownEpisodes;
  final SavedSubtitle? manualSubtitle;
  final double? manualSubDelay;

  const PlaybackRequest({
    required this.query,
    required this.title,
    this.miruroId = '',
    this.anilistId = '',
    this.index = 1,
    required this.episode,
    required this.mode,
    required this.quality,
    this.meta,
    this.knownEpisodes,
    this.manualSubtitle,
    this.manualSubDelay,
  });

  PlaybackRequest copyWith({
    String? episode,
    String? mode,
    String? quality,
    SavedSubtitle? manualSubtitle,
    double? manualSubDelay,
  }) {
    return PlaybackRequest(
      query: query,
      title: title,
      miruroId: miruroId,
      anilistId: anilistId,
      index: index,
      episode: episode ?? this.episode,
      mode: mode ?? this.mode,
      quality: quality ?? this.quality,
      meta: meta,
      knownEpisodes: knownEpisodes,
      manualSubtitle: manualSubtitle ?? this.manualSubtitle,
      manualSubDelay: manualSubDelay ?? this.manualSubDelay,
    );
  }
}

class ActivePlaybackSession {
  final PlaybackRequest request;
  final String status; // 'resolving' | 'playing' | 'error'
  final DateTime startedAt;
  final String message;
  final bool suggestSub;
  final ResolvedStream? stream;
  final SavedSubtitle? subtitle;
  final double subDelay;

  const ActivePlaybackSession({
    required this.request,
    required this.status,
    required this.startedAt,
    required this.message,
    this.suggestSub = false,
    this.stream,
    this.subtitle,
    this.subDelay = 0.0,
  });

  int get elapsedSeconds =>
      DateTime.now().difference(startedAt).inSeconds.clamp(0, 999);

  bool get isBusy => status == 'resolving';
}

class PreparedPlayback {
  final PlaybackRequest request;
  final ResolvedStream stream;
  final SavedSubtitle? subtitle;
  final double subDelay;

  const PreparedPlayback({
    required this.request,
    required this.stream,
    this.subtitle,
    this.subDelay = 0.0,
  });
}

/// Keeps an active Player alive when minimized to the floating bottom pill.
class LivePlayerSession {
  final Player player;
  final VideoController videoController;
  PreparedPlayback playback;
  SavedSubtitle? activeSubtitle;
  double subDelay;
  bool subtitlesVisible;
  bool fillWidescreen;
  String decoderMode;
  Duration position;
  Duration duration;
  Duration buffered;
  bool isPlaying;

  LivePlayerSession({
    required this.player,
    required this.videoController,
    required this.playback,
    this.activeSubtitle,
    this.subDelay = 0.0,
    this.subtitlesVisible = true,
    this.fillWidescreen = false,
    this.decoderMode = 'auto',
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.buffered = Duration.zero,
    this.isPlaying = false,
  });
}

class AppController extends ChangeNotifier {
  final StorageService _storage = StorageService.instance;
  final MiruroService _miruro = MiruroService.instance;
  final AniListService _anilist = AniListService.instance;
  final SubtitleService _subtitles = SubtitleService.instance;

  static const List<String> curatedPicks = [
    'Solo Leveling',
    'Cyberpunk Edgerunners',
    'Jujutsu Kaisen',
    'Attack on Titan',
    'Hunter x Hunter',
    'Demon Slayer',
  ];

  int currentTab = 0;
  int spotlightIndex = 0;

  String searchQuery = '';
  String? activeMoodLabel;
  String searchMode = 'dub';
  bool isSearching = false;
  String? searchError;
  List<AnimeSearchResult> searchResults = [];

  ActivePlaybackSession? activeSession;
  LivePlayerSession? miniPlayerSession;
  CancellationToken? _resolveCancelToken;
  Timer? _elapsedTicker;

  AppPrefs get prefs => _storage.prefs;
  List<WatchHistoryEntry> get history => _storage.history;
  int get posterCacheCount => _storage.posterCacheCount;

  Future<void> init() async {
    await _storage.init();
    searchMode = _storage.prefs.mode;
    notifyListeners();
    unawaited(_hydrateHistoryMeta());
  }

  void setTab(int index) {
    if (currentTab == index) return;
    currentTab = index;
    notifyListeners();
  }

  void shuffleSpotlight() {
    spotlightIndex += 1;
    notifyListeners();
  }

  Future<void> updatePrefs(AppPrefs next) async {
    final prevMode = _storage.prefs.mode;
    await _storage.updatePrefs(next);
    if (next.mode != prevMode) {
      searchMode = next.mode;
    }
    notifyListeners();
  }

  void setSearchMode(String mode) {
    if (!AppPrefs.validModes.contains(mode) || searchMode == mode) return;
    searchMode = mode;
    notifyListeners();
    if (searchQuery.trim().isNotEmpty) {
      unawaited(performSearch(searchQuery, mode: searchMode));
    }
  }

  void clearSearch() {
    searchQuery = '';
    activeMoodLabel = null;
    searchError = null;
    isSearching = false;
    searchResults = [];
    notifyListeners();
  }

  Future<void> browseMood(MoodPreset mood) async {
    searchQuery = '';
    activeMoodLabel = mood.label;
    isSearching = true;
    searchError = null;
    searchResults = [];
    notifyListeners();

    try {
      final results = await _anilist.fetchByMood(mood);
      if (activeMoodLabel != mood.label) return;
      searchResults = results;
      isSearching = false;
      notifyListeners();
    } catch (err) {
      if (activeMoodLabel != mood.label) return;
      isSearching = false;
      searchError = err.toString().replaceFirst('Exception: ', '');
      notifyListeners();
    }
  }

  Future<void> performSearch(String rawQuery, {String? mode}) async {
    final q = rawQuery.trim();
    if (q.isEmpty) return;
    final targetMode = mode ?? searchMode;

    searchQuery = q;
    activeMoodLabel = null;
    searchMode = targetMode;
    isSearching = true;
    searchError = null;
    searchResults = [];
    notifyListeners();

    try {
      final results = await _miruro.search(q, mode: targetMode);
      if (searchQuery != q) return;
      searchResults = results;
      isSearching = false;
      notifyListeners();

      unawaited(_hydrateSearchMeta(q, results));
    } catch (err) {
      if (searchQuery != q) return;
      isSearching = false;
      searchError = err.toString().replaceFirst('Exception: ', '');
      notifyListeners();
    }
  }

  Future<void> _hydrateSearchMeta(
      String activeQuery, List<AnimeSearchResult> items) async {
    if (!prefs.enrichArt || items.isEmpty) return;
    final missing = items
        .where((i) => i.meta == null)
        .map((i) => i.cleanTitle.isNotEmpty ? i.cleanTitle : i.title)
        .take(12)
        .toList();
    if (missing.isEmpty) return;

    final metas = await _anilist.fetchBatch(missing);
    if (searchQuery != activeQuery || metas.isEmpty) return;

    var updated = false;
    for (final item in items) {
      if (item.meta != null) continue;
      final key = normalizeCacheKey(
          item.cleanTitle.isNotEmpty ? item.cleanTitle : item.title);
      if (metas[key] != null) {
        item.meta = metas[key];
        updated = true;
      }
    }
    if (updated) notifyListeners();
  }

  Future<void> _hydrateHistoryMeta() async {
    if (!prefs.enrichArt || history.isEmpty) return;
    final missing = history
        .where((h) => h.meta == null)
        .map((h) => h.cleanTitle.isNotEmpty ? h.cleanTitle : h.title)
        .take(12)
        .toList();
    if (missing.isEmpty) return;

    final metas = await _anilist.fetchBatch(missing);
    if (metas.isEmpty) return;
    _storage.attachCachedMetaToHistory(_storage.history);
    notifyListeners();
  }

  Future<void> clearWatchHistory() async {
    await _storage.clearHistory();
    spotlightIndex = 0;
    notifyListeners();
  }

  bool isSameRequestResolving(PlaybackRequest req) {
    final s = activeSession;
    if (s == null || s.status != 'resolving') return false;
    return s.request.query.toLowerCase() == req.query.toLowerCase() &&
        s.request.episode == req.episode &&
        s.request.mode == req.mode;
  }

  void cancelActiveResolution() {
    _resolveCancelToken?.cancel();
    _resolveCancelToken = null;
    _stopTicker();
    activeSession = null;
    notifyListeners();
  }

  void dismissSessionBanner() {
    if (activeSession?.status == 'resolving') {
      cancelActiveResolution();
      return;
    }
    _stopTicker();
    activeSession = null;
    notifyListeners();
  }

  void _startTicker() {
    _elapsedTicker?.cancel();
    _elapsedTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (activeSession?.status == 'resolving') {
        notifyListeners();
      } else {
        _stopTicker();
      }
    });
  }

  void _stopTicker() {
    _elapsedTicker?.cancel();
    _elapsedTicker = null;
  }

  /// Resolves stream + automatic per-episode CC/VTT subtitle in parallel!
  Future<PreparedPlayback?> preparePlayback(
    PlaybackRequest req, {
    bool forceReplace = false,
  }) async {
    if (activeSession?.status == 'resolving' && !forceReplace) {
      return null;
    }
    if (forceReplace) {
      _resolveCancelToken?.cancel();
    }

    final token = CancellationToken();
    _resolveCancelToken = token;

    activeSession = ActivePlaybackSession(
      request: req,
      status: 'resolving',
      startedAt: DateTime.now(),
      message: 'Fetching stream',
    );
    _startTicker();
    notifyListeners();

    try {
      // Run Miruro parallel HLS race
      final stream = await _miruro.resolveMedia(
        query: req.query,
        miruroId: req.miruroId.isNotEmpty ? req.miruroId : null,
        index: req.index,
        episode: req.episode,
        mode: req.mode,
        quality: req.quality,
        cancelToken: token,
      );

      if (token.isCancelled) return null;

      if (stream.noSources || stream.videoUrl == null || stream.videoUrl!.isEmpty) {
        throw MiruroException(
          req.mode == 'dub'
              ? 'No Dub streams found for Episode ${req.episode}.'
              : 'No playable stream mirrors found for Episode ${req.episode}.',
          code: req.mode == 'dub' ? 'NO_DUB' : 'NO_SOURCES',
          suggestSub: req.mode == 'dub',
        );
      }

      // Resolve subtitle:
      // 1. Explicit manual subtitle attached for this episode
      // 2. Auto-CC / local season map / .vtt fallback when autoSubs is ON (on Dub) or when on Sub (uses .vtt sub track!)
      SavedSubtitle? resolvedSub;
      var subDelay = req.manualSubDelay ??
          (_storage.getShowSubPref(req.title)?.subDelay ?? 0.0);

      if (req.manualSubtitle != null &&
          (req.manualSubtitle!.forEpisode == null ||
              req.manualSubtitle!.forEpisode == req.episode)) {
        resolvedSub = req.manualSubtitle;
      } else if (req.mode == 'sub') {
        // 1. Check local season-mapped file first
        final localSub =
            _storage.getShowSubPref(req.title)?.localEpisodes[req.episode];
        if (localSub != null) {
          resolvedSub = localSub;
        } else {
          // 2. Try Miruro watch-page English .vtt tracks (validating real VTT/SRT text)
          activeSession = ActivePlaybackSession(
            request: req,
            status: 'resolving',
            startedAt: activeSession?.startedAt ?? DateTime.now(),
            message: 'Loading English subtitles',
          );
          notifyListeners();
          final vttText = await _miruro.downloadProviderSubText(
            query: req.query,
            miruroId: req.miruroId.isNotEmpty ? req.miruroId : null,
            index: req.index,
            episode: req.episode,
            directSubUrl: stream.providerSubUrl ?? stream.fallbackProviderSub,
            directReferer: stream.refr,
          );
          if (vttText != null && vttText.isNotEmpty) {
            final info = SubtitleService.extractSrtPreview(vttText);
            resolvedSub = await _storage.saveSubtitleFile(
              label: 'English Sub · Ep ${req.episode}',
              ext: '.vtt',
              content: vttText,
              preview: info.preview,
              likelyCC: info.likelyCC,
              forEpisode: req.episode,
            );
          } else if (prefs.autoSubs) {
            // 3. Automatic fallback to OpenSubtitles Auto-CC when Miruro .vtt is missing or 403!
            activeSession = ActivePlaybackSession(
              request: req,
              status: 'resolving',
              startedAt: activeSession?.startedAt ?? DateTime.now(),
              message: 'Matching OpenSubtitles CC',
            );
            notifyListeners();
            final autoRes = await _subtitles.resolveAutoSubtitleFast(
              title: req.title,
              query: req.query,
              miruroId: req.miruroId.isNotEmpty ? req.miruroId : null,
              index: req.index,
              episode: req.episode,
              providerSubUrl: null,
              providerReferer: null,
              allowVttFallback: false,
            );
            resolvedSub = autoRes.sub;
            if (req.manualSubDelay == null) {
              subDelay = autoRes.delay;
            }
          }
        }
      } else if (prefs.autoSubs) {
        activeSession = ActivePlaybackSession(
          request: req,
          status: 'resolving',
          startedAt: activeSession?.startedAt ?? DateTime.now(),
          message: 'Matching English CC',
        );
        notifyListeners();
        final autoRes = await _subtitles.resolveAutoSubtitleFast(
          title: req.title,
          query: req.query,
          miruroId: req.miruroId.isNotEmpty ? req.miruroId : null,
          index: req.index,
          episode: req.episode,
          providerSubUrl: stream.providerSubUrl ?? stream.fallbackProviderSub,
          providerReferer: stream.refr,
          allowVttFallback: prefs.autoSubsFallbackVtt,
        );
        resolvedSub = autoRes.sub;
        if (req.manualSubDelay == null) {
          subDelay = autoRes.delay;
        }
      }

      if (token.isCancelled) return null;

      await _storage.upsertHistory(
        episode: req.episode,
        title: req.title,
        miruroId: req.miruroId,
        anilistId: req.anilistId,
        meta: req.meta,
        totalEpisodesHint: req.meta?.totalEpisodes ?? req.knownEpisodes?.length,
      );

      _stopTicker();
      activeSession = ActivePlaybackSession(
        request: req,
        status: 'playing',
        startedAt: DateTime.now(),
        message:
            'Playing · ${stream.resolvedQuality ?? req.quality} (${stream.serverName ?? 'HLS'})',
        stream: stream,
        subtitle: resolvedSub,
        subDelay: subDelay,
      );
      notifyListeners();

      return PreparedPlayback(
        request: req,
        stream: stream,
        subtitle: resolvedSub,
        subDelay: subDelay,
      );
    } on MiruroException catch (err) {
      if (token.isCancelled) return null;
      _stopTicker();
      activeSession = ActivePlaybackSession(
        request: req,
        status: 'error',
        startedAt: DateTime.now(),
        message: err.message,
        suggestSub: err.suggestSub,
      );
      notifyListeners();
      return null;
    } catch (err) {
      if (token.isCancelled) return null;
      _stopTicker();
      activeSession = ActivePlaybackSession(
        request: req,
        status: 'error',
        startedAt: DateTime.now(),
        message: err.toString().replaceFirst('Exception: ', ''),
      );
      notifyListeners();
      return null;
    }
  }

  void minimizePlayer(LivePlayerSession session) {
    if (miniPlayerSession != null && miniPlayerSession != session) {
      unawaited(miniPlayerSession!.player.dispose());
    }
    miniPlayerSession = session;
    activeSession = null;
    notifyListeners();
  }

  LivePlayerSession? takeMiniPlayerForResume() {
    final s = miniPlayerSession;
    miniPlayerSession = null;
    notifyListeners();
    return s;
  }

  Future<void> closeMiniPlayer() async {
    final s = miniPlayerSession;
    if (s == null) return;
    miniPlayerSession = null;
    notifyListeners();
    try {
      await s.player.dispose();
    } catch (_) {}
  }

  void markPlayerExited() {
    if (activeSession?.status == 'playing') {
      activeSession = null;
      notifyListeners();
    }
  }

  Future<void> recordProgress({
    required String title,
    required String episode,
    required int positionSec,
    required int durationSec,
  }) async {
    await _storage.updatePlaybackPosition(
      title: title,
      episode: episode,
      positionSec: positionSec,
      durationSec: durationSec,
    );
  }

  @override
  void dispose() {
    _stopTicker();
    _resolveCancelToken?.cancel();
    unawaited(closeMiniPlayer());
    super.dispose();
  }
}
