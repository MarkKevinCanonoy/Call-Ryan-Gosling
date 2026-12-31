import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/anime_models.dart';
import 'miruro_service.dart';
import 'storage_service.dart';

class SubtitleSearchResponse {
  final String? imdbId;
  final String? imdbTitle;
  final String type;
  final int season;
  final int episode;
  final List<ImdbMatch> imdbMatches;
  final List<SubtitleCandidate> results;

  const SubtitleSearchResponse({
    required this.imdbId,
    required this.imdbTitle,
    required this.type,
    required this.season,
    required this.episode,
    required this.imdbMatches,
    required this.results,
  });
}

class SubtitleService {
  SubtitleService._();
  static final SubtitleService instance = SubtitleService._();

  static const String cinemetaBase = 'https://v3-cinemeta.strem.io';
  static const String openSubtitlesBase = 'https://opensubtitles-v3.strem.io';

  final Map<String, ({int ts, List<ImdbMatch> matches})> _cinemetaCache = {};
  final Map<String, SavedSubtitle> _autoSubCache = {};

  static ({List<String> preview, bool likelyCC}) extractSrtPreview(
      String rawText) {
    final cleaned = rawText
        .replaceFirst(RegExp(r'^\uFEFF'), '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final lines = cleaned.split('\n');
    final dialogue = <String>[];
    var ccHits = 0;

    final headerRx = RegExp(
      r'^(WEBVTT|NOTE\b|Style:|\[Script Info\]|\[V4\+? Styles\]|\[Events\]|Format:|Title:)',
      caseSensitive: false,
    );
    final digitsRx = RegExp(r'^\d+$');
    final dialogueAssRx = RegExp(r'^Dialogue:', caseSensitive: false);
    final spamRx = RegExp(
      r'opensubtitles|subtitles?\s+by|synced\s+by|www\.|https?:\/\/',
      caseSensitive: false,
    );
    final ccCueRx =
        RegExp(r'\[[^\]]+\]|\([^)]+\)|♪|^[A-Z][A-Z0-9\s]{1,16}:');

    for (final raw in lines) {
      var line = raw.trim();
      if (line.isEmpty) continue;
      if (headerRx.hasMatch(line)) continue;
      if (digitsRx.hasMatch(line)) continue;
      if (line.contains('-->')) continue;

      if (dialogueAssRx.hasMatch(line)) {
        final parts = line.split(',');
        if (parts.length >= 10) {
          line = parts.sublist(9).join(',');
        }
      }

      line = line
          .replaceAll(RegExp(r'\{[^}]*\}'), '')
          .replaceAll(RegExp(r'<[^>]+>'), '')
          .replaceAll(r'\N', ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      if (line.isEmpty) continue;
      if (spamRx.hasMatch(line)) continue;

      if (ccCueRx.hasMatch(line)) ccHits += 1;
      if (dialogue.length < 3) {
        dialogue.add(line.length > 120 ? line.substring(0, 120) : line);
      }
    }

    return (preview: dialogue, likelyCC: ccHits >= 2);
  }

  Future<String> _fetchSubText(
    String url, {
    Duration timeout = const Duration(milliseconds: 4500),
    Map<String, String>? extraHeaders,
  }) async {
    final resp = await http.get(
      Uri.parse(url),
      headers: {
        'User-Agent': MiruroService.miruroUserAgent,
        ...?extraHeaders,
      },
    ).timeout(timeout);

    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('Subtitle download returned HTTP ${resp.statusCode}');
    }
    return utf8
        .decode(resp.bodyBytes, allowMalformed: true)
        .replaceFirst(RegExp(r'^\uFEFF'), '');
  }

  Future<List<ImdbMatch>> searchCinemeta(String title) async {
    final parsed = parseSeasonFromTitle(title);
    final key = parsed.baseTitle.toLowerCase();
    final now = DateTime.now().millisecondsSinceEpoch;
    final cached = _cinemetaCache[key];
    if (cached != null && now - cached.ts < 6 * 3600 * 1000) {
      return cached.matches;
    }

    final enc = Uri.encodeComponent(parsed.baseTitle);
    final matches = <ImdbMatch>[];

    for (final kind in const ['series', 'movie']) {
      try {
        final resp = await http
            .get(Uri.parse('$cinemetaBase/catalog/$kind/top/search=$enc.json'))
            .timeout(const Duration(milliseconds: 4800));
        if (resp.statusCode < 200 || resp.statusCode >= 300) continue;
        final json = jsonDecode(resp.body) as Map<String, dynamic>;
        final metas = json['metas'];
        if (metas is List) {
          for (final m in metas.take(4)) {
            if (m is! Map) continue;
            final id = m['id']?.toString() ?? '';
            final name = m['name']?.toString() ?? '';
            if (id.isEmpty || name.isEmpty) continue;
            matches.add(
              ImdbMatch(
                id: id,
                name: name,
                year: m['releaseInfo']?.toString(),
                type: kind,
              ),
            );
          }
        }
      } catch (_) {
        // Ignore single catalog failure
      }
    }

    final trimmed = matches.take(6).toList(growable: false);
    _cinemetaCache[key] = (ts: now, matches: trimmed);
    return trimmed;
  }

  Future<SubtitleSearchResponse> searchOpenSubtitles({
    required String title,
    required int season,
    required int episode,
    String? imdbIdOverride,
    String? typeOverride,
  }) async {
    final parsed = parseSeasonFromTitle(title);
    final safeSeason = season < 1 ? parsed.detectedSeason : season;
    final safeEpisode = episode < 1 ? 1 : episode;

    var imdbMatches = <ImdbMatch>[];
    if (title.trim().isNotEmpty) {
      imdbMatches = await searchCinemeta(parsed.baseTitle);
    }

    var imdbId = imdbIdOverride?.trim() ?? '';
    var type = typeOverride == 'movie' ? 'movie' : 'series';
    if (imdbId.isEmpty && imdbMatches.isNotEmpty) {
      imdbId = imdbMatches.first.id;
      type = imdbMatches.first.type;
    }

    if (imdbId.isEmpty || !RegExp(r'^tt\d+$', caseSensitive: false).hasMatch(imdbId)) {
      return SubtitleSearchResponse(
        imdbId: null,
        imdbTitle: null,
        type: type,
        season: safeSeason,
        episode: safeEpisode,
        imdbMatches: imdbMatches,
        results: const [],
      );
    }

    final endpoint = type == 'movie'
        ? '$openSubtitlesBase/subtitles/movie/$imdbId.json'
        : '$openSubtitlesBase/subtitles/series/$imdbId:$safeSeason:$safeEpisode.json';

    final resp = await http
        .get(Uri.parse(endpoint))
        .timeout(const Duration(milliseconds: 6500));
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('OpenSubtitles returned HTTP ${resp.statusCode}');
    }
    final json = jsonDecode(resp.body) as Map<String, dynamic>;
    final rawSubs = (json['subtitles'] as List?) ?? const [];

    final engCandidates = rawSubs
        .whereType<Map>()
        .where((s) =>
            s['lang'] == 'eng' &&
            s['url'] is String &&
            (s['url'] as String).startsWith('https://'))
        .take(6)
        .toList();

    final futures = <Future<SubtitleCandidate>>[];
    for (var idx = 0; idx < engCandidates.length; idx++) {
      final s = engCandidates[idx];
      final url = s['url'].toString();
      futures.add(() async {
        var preview = <String>[];
        var likelyCC = false;
        var sizeBytes = 0;
        try {
          final text = await _fetchSubText(
            url,
            timeout: const Duration(milliseconds: 3800),
          );
          sizeBytes = utf8.encode(text).length;
          final info = extractSrtPreview(text);
          preview = info.preview;
          likelyCC = info.likelyCC;
        } catch (_) {}
        return SubtitleCandidate(
          id: s['id']?.toString() ?? '${idx + 1}',
          label: likelyCC ? 'English CC #${idx + 1}' : 'English #${idx + 1}',
          url: url,
          lang: 'eng',
          likelyCC: likelyCC,
          preview: preview,
          sizeBytes: sizeBytes,
        );
      }());
    }

    final resolved = await Future.wait(futures);
    resolved.sort(
        (a, b) => (b.likelyCC ? 1 : 0).compareTo(a.likelyCC ? 1 : 0));

    final matchedEntry = imdbMatches.cast<ImdbMatch?>().firstWhere(
          (m) => m?.id == imdbId,
          orElse: () => null,
        );

    return SubtitleSearchResponse(
      imdbId: imdbId,
      imdbTitle: matchedEntry?.name ?? parsed.baseTitle,
      type: type,
      season: safeSeason,
      episode: safeEpisode,
      imdbMatches: imdbMatches,
      results: resolved,
    );
  }

  Future<SavedSubtitle> downloadAndSaveOpenSubtitle({
    required String url,
    required String label,
    String? forEpisode,
  }) async {
    final text = await _fetchSubText(
      url,
      timeout: const Duration(milliseconds: 8000),
    );
    if (text.trim().isEmpty) {
      throw Exception('Downloaded subtitle file was empty.');
    }
    final info = extractSrtPreview(text);
    return StorageService.instance.saveSubtitleFile(
      label: label,
      ext: '.srt',
      content: text,
      preview: info.preview,
      likelyCC: info.likelyCC,
      forEpisode: forEpisode,
    );
  }

  Future<({int mappedCount, SavedSubtitle? activeForCurrentEp})>
      importLocalSubtitles({
    required List<({String name, String content})> files,
    required String showTitle,
    required String currentEpisode,
  }) async {
    if (files.isEmpty) return (mappedCount: 0, activeForCurrentEp: null);
    final storage = StorageService.instance;

    if (files.length == 1) {
      final f = files.first;
      final dotIdx = f.name.lastIndexOf('.');
      final ext = dotIdx >= 0 ? f.name.substring(dotIdx).toLowerCase() : '.srt';
      final ep = parseEpisodeFromFilename(f.name) ?? currentEpisode;
      final info = extractSrtPreview(f.content);
      final saved = await storage.saveSubtitleFile(
        label: f.name,
        ext: ext,
        content: f.content,
        preview: info.preview,
        likelyCC: info.likelyCC,
        forEpisode: ep,
      );
      await storage.saveShowSubPref(
        showTitle,
        addLocalEpisodes: {ep: saved},
      );
      return (mappedCount: 1, activeForCurrentEp: saved);
    }

    final mapped = <String, SavedSubtitle>{};
    for (final f in files) {
      final dotIdx = f.name.lastIndexOf('.');
      final ext = dotIdx >= 0 ? f.name.substring(dotIdx).toLowerCase() : '';
      if (!const {'.srt', '.vtt', '.ass'}.contains(ext)) continue;
      final ep = parseEpisodeFromFilename(f.name);
      if (ep == null || f.content.trim().isEmpty) continue;
      final info = extractSrtPreview(f.content);
      final saved = await storage.saveSubtitleFile(
        label: f.name,
        ext: ext,
        content: f.content,
        preview: info.preview,
        likelyCC: info.likelyCC,
        forEpisode: ep,
      );
      mapped[ep] = saved;
    }

    if (mapped.isNotEmpty) {
      await storage.saveShowSubPref(showTitle, addLocalEpisodes: mapped);
    }
    return (
      mappedCount: mapped.length,
      activeForCurrentEp: mapped[currentEpisode],
    );
  }

  void invalidateAutoSubCacheForShow(String title) {
    final parsed = parseSeasonFromTitle(title);
    final baseKey = normalizeCacheKey(
        parsed.baseTitle.isNotEmpty ? parsed.baseTitle : title);
    _autoSubCache.removeWhere((k, _) => k.startsWith('$baseKey:'));
  }

  /// Fast non-blocking Auto-CC resolver (local season map -> OpenSubtitles CC -> watch-page .vtt fallback).
  Future<({SavedSubtitle? sub, double delay})> resolveAutoSubtitleFast({
    required String title,
    required String query,
    String? miruroId,
    int index = 1,
    required String episode,
    String? providerSubUrl,
    String? providerReferer,
    required bool allowVttFallback,
  }) async {
    final storage = StorageService.instance;
    final showPref = storage.getShowSubPref(title);
    final epStr = episode.trim();
    final delay = showPref?.subDelay ?? 0.0;

    // 1. Local season-mapped file (0 ms)
    final localSub = showPref?.localEpisodes[epStr];
    if (localSub != null && await File(localSub.filePath).exists()) {
      return (sub: localSub.copyWith(forEpisode: epStr), delay: delay);
    }

    final parsed = parseSeasonFromTitle(title);
    final season = showPref?.season ?? parsed.detectedSeason;
    final epNum = (double.tryParse(epStr)?.floor()) ?? 1;
    final cacheKey = '${normalizeCacheKey(parsed.baseTitle)}:s$season:e$epStr';

    final memHit = _autoSubCache[cacheKey];
    if (memHit != null && await File(memHit.filePath).exists()) {
      return (sub: memHit, delay: delay);
    }

    // 2. OpenSubtitles v3 English CC lookup (capped tightly so playback starts fast)
    try {
      var imdbId = showPref?.imdbId;
      var type = showPref?.type ?? 'series';
      if (imdbId == null || imdbId.isEmpty) {
        final matches = await searchCinemeta(parsed.baseTitle);
        if (matches.isNotEmpty) {
          imdbId = matches.first.id;
          type = matches.first.type;
        }
      }

      if (imdbId != null &&
          RegExp(r'^tt\d+$', caseSensitive: false).hasMatch(imdbId)) {
        final subUrl = type == 'movie'
            ? '$openSubtitlesBase/subtitles/movie/$imdbId.json'
            : '$openSubtitlesBase/subtitles/series/$imdbId:$season:$epNum.json';

        final resp = await http
            .get(Uri.parse(subUrl))
            .timeout(const Duration(milliseconds: 3600));
        if (resp.statusCode >= 200 && resp.statusCode < 300) {
          final json = jsonDecode(resp.body) as Map<String, dynamic>;
          final rawSubs = (json['subtitles'] as List?) ?? const [];
          final engCandidates = rawSubs
              .whereType<Map>()
              .where((s) =>
                  s['lang'] == 'eng' &&
                  s['url'] is String &&
                  (s['url'] as String).startsWith('https://'))
              .take(3)
              .toList();

          if (engCandidates.isNotEmpty) {
            final candidates =
                await Future.wait(engCandidates.map((c) async {
              try {
                final text = await _fetchSubText(
                  c['url'].toString(),
                  timeout: const Duration(milliseconds: 3000),
                );
                if (text.trim().isEmpty) return null;
                return (text: text, info: extractSrtPreview(text));
              } catch (_) {
                return null;
              }
            }));

            final valid = candidates
                .whereType<({String text, ({List<String> preview, bool likelyCC}) info})>()
                .toList();
            valid.sort((a, b) =>
                (b.info.likelyCC ? 1 : 0).compareTo(a.info.likelyCC ? 1 : 0));

            if (valid.isNotEmpty) {
              final best = valid.first;
              final label = best.info.likelyCC
                  ? 'Auto CC · Ep $epStr'
                  : 'Auto Eng · Ep $epStr';
              final saved = await storage.saveSubtitleFile(
                label: label,
                ext: '.srt',
                content: best.text,
                preview: best.info.preview,
                likelyCC: best.info.likelyCC,
                forEpisode: epStr,
              );
              _autoSubCache[cacheKey] = saved;
              return (sub: saved, delay: delay);
            }
          }
        }
      }
    } catch (_) {
      // Fall through to .vtt fallback
    }

    // 3. Fallback to watch-page Japanese stream's English .vtt track
    if (allowVttFallback) {
      try {
        final vttText = await MiruroService.instance.downloadProviderSubText(
          query: query,
          miruroId: miruroId,
          index: index,
          episode: epStr,
          directSubUrl: providerSubUrl,
          directReferer: providerReferer,
        );
        if (vttText != null && vttText.isNotEmpty) {
          final info = extractSrtPreview(vttText);
          final saved = await storage.saveSubtitleFile(
            label: 'Sub track · Ep $epStr (.vtt)',
            ext: '.vtt',
            content: vttText,
            preview: info.preview,
            likelyCC: info.likelyCC,
            forEpisode: epStr,
          );
          _autoSubCache[cacheKey] = saved;
          return (sub: saved, delay: delay);
        }
      } catch (_) {}
    }

    return (sub: null, delay: delay);
  }
}
