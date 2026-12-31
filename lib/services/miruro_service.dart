import 'dart:async';

import 'package:http/http.dart' as http;

import '../models/anime_models.dart';
import 'storage_service.dart';

class MiruroException implements Exception {
  final String message;
  final String code;
  final bool suggestSub;

  const MiruroException(
    this.message, {
    this.code = 'MIRURO_ERROR',
    this.suggestSub = false,
  });

  @override
  String toString() => message;
}

class MiruroService {
  MiruroService._();
  static final MiruroService instance = MiruroService._();

  static const String miruroBase = 'https://miruro.cx';
  static const String miruroUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';
  static const int memCacheTtlMs = 10 * 60 * 1000; // 10 minutes

  final Map<String, ({int ts, List<AnimeSearchResult> results})> _searchCache =
      {};
  final Map<String, ({int ts, List<String> episodes})> _episodesCache = {};

  static String decodeJsString(String str) {
    return str
        .replaceAllMapped(RegExp(r'\\u([0-9a-fA-F]{4})'), (m) {
          final code = int.tryParse(m.group(1) ?? '', radix: 16);
          return code != null ? String.fromCharCode(code) : m.group(0)!;
        })
        .replaceAll(r'\"', '"')
        .replaceAll(r'\/', '/')
        .replaceAll(r'\\', r'\')
        .trim();
  }

  static String resolveRelativeUrl(String uri, String baseUrl) {
    final u = uri.trim();
    if (u.isEmpty) return '';
    if (u.startsWith('http://') || u.startsWith('https://')) return u;
    if (u.startsWith('//')) return 'https:$u';
    try {
      return Uri.parse(baseUrl).resolve(u).toString();
    } catch (_) {
      return u;
    }
  }

  static List<AnimeSearchResult>? parseMiruroSearchHtml(String html) {
    final start = html.indexOf('items:[');
    if (start < 0) return null;
    final end = html.indexOf('],entityItems:', start);
    final sliceEnd = end > start
        ? end
        : (start + 7 + 120000 < html.length ? start + 7 + 120000 : html.length);
    final slice = html.substring(start + 7, sliceEnd);
    final items = slice.split('},{id:"');
    final results = <AnimeSearchResult>[];

    final titleBlockRx = RegExp(r'title:\{([^}]*)\}');
    final englishRx = RegExp(r'english:"((?:\\.|[^"\\])*)"');
    final romajiRx = RegExp(r'romaji:"((?:\\.|[^"\\])*)"');
    final anilistRx = RegExp(r'anilist:\["([^"]+)"\]');
    final malRx = RegExp(r'mal:\["([^"]+)"\]');

    for (var i = 0; i < items.length; i++) {
      final raw = i == 0
          ? items[i].replaceFirst(RegExp(r'^\{id:"'), '')
          : items[i];
      final idEnd = raw.indexOf('"');
      if (idEnd <= 0) continue;
      final miruroId = raw.substring(0, idEnd);
      final titleBlock = titleBlockRx.firstMatch(raw)?.group(1) ?? '';
      final english = englishRx.firstMatch(titleBlock)?.group(1);
      final romaji = romajiRx.firstMatch(titleBlock)?.group(1);
      final title = decodeJsString(english ?? romaji ?? '');
      if (title.isEmpty) continue;
      final anilistId = anilistRx.firstMatch(raw)?.group(1) ?? '';
      final malId = malRx.firstMatch(raw)?.group(1) ?? '';
      results.add(
        AnimeSearchResult(
          index: results.length + 1,
          miruroId: miruroId,
          anilistId: anilistId,
          malId: malId,
          title: title,
          cleanTitle: cleanAnimeTitle(title),
        ),
      );
    }
    return results;
  }

  static List<String> parseMiruroEpisodesHtml(String html) {
    final epSet = <String>{};
    final rx = RegExp(r'(?:[,{;]number:|\.number=)(\d+(?:\.\d+)?)');
    for (final m in rx.allMatches(html)) {
      final ep = m.group(1);
      if (ep != null && ep.isNotEmpty) epSet.add(ep);
    }
    final list = epSet.toList();
    list.sort((a, b) =>
        (double.tryParse(a) ?? 0.0).compareTo(double.tryParse(b) ?? 0.0));
    return list;
  }

  static String? extractMiruroEnglishSub(
      String providerChunk, String hoistedPrefix) {
    String? findBest(String text) {
      final rx = RegExp(
        r'\{[^}]*(?:language:"en(?:-[^"]+|g)?"|language:"[Ee]nglish"|label:"[Ee]nglish)[^}]*\}',
      );
      final fileRx = RegExp(r'file:"([^"]+)"');
      final defaultRx = RegExp(r'[,{]default:true[,}]');
      String? picked;
      for (final m in rx.allMatches(text)) {
        final obj = m.group(0) ?? '';
        final file = fileRx.firstMatch(obj)?.group(1);
        if (file == null || file.isEmpty) continue;
        if (picked == null || defaultRx.hasMatch(obj)) {
          picked = decodeJsString(file);
        }
      }
      return picked;
    }

    var sub = findBest(providerChunk);
    if (sub == null && hoistedPrefix.isNotEmpty) {
      final varName = RegExp(r'subtitles:([a-zA-Z_$][\w$]*)[,}]')
          .firstMatch(providerChunk)
          ?.group(1);
      if (varName != null && varName.isNotEmpty) {
        final rx = RegExp('${RegExp.escape(varName)}\\[\\d+\\]=(\\{[^;]*\\})');
        final langRx =
            RegExp(r'language:"en|label:"[Ee]nglish', caseSensitive: false);
        final fileRx = RegExp(r'file:"([^"]+)"');
        final defaultRx = RegExp(r'[,{]default:true[,}]');
        String? best;
        for (final m in rx.allMatches(hoistedPrefix)) {
          final obj = m.group(1) ?? '';
          if (!langRx.hasMatch(obj)) continue;
          final file = fileRx.firstMatch(obj)?.group(1);
          if (file == null || file.isEmpty) continue;
          if (best == null || defaultRx.hasMatch(obj)) {
            best = decodeJsString(file);
          }
        }
        sub = best;
      }
    }
    return sub;
  }

  static ({List<M3u8Variant> variants, String? audioUrl})? parseM3u8Variants(
    String playlistText,
    String playlistUrl,
  ) {
    if (!playlistText.contains('#EXTM3U')) return null;
    final lines = playlistText.replaceAll('\r', '').split('\n');

    String? audioUrl;
    final uriRx = RegExp(r'URI="([^"]+)"');
    for (final line in lines) {
      if (!line.startsWith('#EXT-X-MEDIA:') || !line.contains('TYPE=AUDIO')) {
        continue;
      }
      final uri = uriRx.firstMatch(line)?.group(1);
      if (uri == null || uri.isEmpty) continue;
      if (audioUrl == null || line.contains('DEFAULT=YES')) {
        audioUrl = resolveRelativeUrl(uri, playlistUrl);
      }
    }

    final variants = <M3u8Variant>[];
    final resRx = RegExp(r'RESOLUTION=\d+x(\d+)');
    final bwRx = RegExp(r'BANDWIDTH=(\d+)');
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (!line.startsWith('#EXT-X-STREAM-INF:')) continue;
      final hStr = resRx.firstMatch(line)?.group(1);
      final height = int.tryParse(hStr ?? '') ?? 0;
      final bwStr = bwRx.firstMatch(line)?.group(1);
      final bandwidth = int.tryParse(bwStr ?? '') ?? 0;
      final nextUrl = i + 1 < lines.length ? lines[i + 1].trim() : '';
      if (nextUrl.isNotEmpty && !nextUrl.startsWith('#')) {
        variants.add(
          M3u8Variant(
            quality: height > 0 ? '${height}p' : 'default',
            height: height,
            bandwidth: bandwidth,
            url: resolveRelativeUrl(nextUrl, playlistUrl),
          ),
        );
      }
    }

    if (variants.isEmpty) {
      variants.add(
          M3u8Variant(quality: 'default', height: 0, url: playlistUrl));
    } else {
      variants.sort((a, b) => b.height.compareTo(a.height));
    }

    return (variants: variants, audioUrl: audioUrl);
  }

  static ({M3u8Variant picked, String? notice}) pickQualityVariant(
    List<M3u8Variant> variants,
    String requestedQuality,
  ) {
    if (requestedQuality == 'best') {
      return (picked: variants.first, notice: null);
    }
    if (requestedQuality == 'worst') {
      final numbered = variants.where((v) => v.height > 0).toList();
      return (
        picked: numbered.isNotEmpty ? numbered.last : variants.last,
        notice: null,
      );
    }

    final targetH =
        int.tryParse(requestedQuality.toLowerCase().replaceAll('p', '').trim());

    // 1. Exact or near-exact match (within ±20px, e.g. 718p/720p/722p)
    for (final v in variants) {
      if (v.quality.toLowerCase() == requestedQuality.toLowerCase()) {
        return (picked: v, notice: null);
      }
      if (targetH != null && v.height > 0 && (v.height - targetH).abs() <= 20) {
        return (picked: v, notice: null);
      }
    }

    // 2. Highest variant <= requested height (never jump UP to 1080p when 720p is requested!)
    if (targetH != null) {
      final underOrEqual =
          variants.where((v) => v.height > 0 && v.height <= targetH).toList();
      if (underOrEqual.isNotEmpty) {
        final bestUnder = underOrEqual.first; // variants is sorted descending
        return (
          picked: bestUnder,
          notice: '$requestedQuality unavailable — playing ${bestUnder.quality}',
        );
      }
      // 3. All available variants are taller than requested -> pick lowest available
      final numbered = variants.where((v) => v.height > 0).toList();
      if (numbered.isNotEmpty) {
        return (
          picked: numbered.last,
          notice:
              '$requestedQuality unavailable — playing ${numbered.last.quality}',
        );
      }
    }

    return (
      picked: variants.first,
      notice: '$requestedQuality unavailable — playing ${variants.first.quality}',
    );
  }

  Future<String> _fetchText(
    String url, {
    Map<String, String>? extraHeaders,
    Duration timeout = const Duration(milliseconds: 8500),
    CancellationToken? cancelToken,
    http.Client? customClient,
  }) async {
    if (cancelToken?.isCancelled == true) {
      throw const MiruroException('Cancelled', code: 'CANCELLED');
    }
    final client = customClient ?? http.Client();
    final ownsClient = customClient == null;
    if (cancelToken != null) {
      cancelToken.onCancel(() {
        try {
          client.close();
        } catch (_) {}
      });
    }
    try {
      final headers = <String, String>{
        'User-Agent': miruroUserAgent,
        ...?extraHeaders,
      };
      final resp =
          await client.get(Uri.parse(url), headers: headers).timeout(timeout);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw MiruroException('HTTP ${resp.statusCode}', code: 'HTTP_ERROR');
      }
      final text = resp.body;
      if (RegExp(r'<title>\s*Just a moment', caseSensitive: false)
          .hasMatch(text)) {
        throw const MiruroException(
          'Source temporarily protected by Cloudflare check. Please retry in a moment.',
          code: 'CLOUDFLARE',
        );
      }
      return text;
    } finally {
      if (ownsClient) {
        client.close();
      }
    }
  }

  Future<List<AnimeSearchResult>> search(
    String query, {
    String mode = 'dub',
    bool bypassCache = false,
    CancellationToken? cancelToken,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];
    final cacheKey = trimmed.toLowerCase();
    final now = DateTime.now().millisecondsSinceEpoch;
    final cached = _searchCache[cacheKey];
    if (!bypassCache && cached != null && now - cached.ts < memCacheTtlMs) {
      final cloned = cached.results
          .map((r) => AnimeSearchResult(
                index: r.index,
                miruroId: r.miruroId,
                anilistId: r.anilistId,
                malId: r.malId,
                title: r.title,
                cleanTitle: r.cleanTitle,
              ))
          .toList();
      StorageService.instance.attachCachedMetaToSearch(cloned);
      return cloned;
    }

    final url = '$miruroBase/search?q=${Uri.encodeQueryComponent(trimmed)}';
    final html = await _fetchText(
      url,
      timeout: const Duration(milliseconds: 9000),
      cancelToken: cancelToken,
    );
    final parsed = parseMiruroSearchHtml(html);
    if (parsed == null) {
      throw const MiruroException(
        'Could not parse catalog response from Miruro.',
        code: 'PARSE_ERROR',
      );
    }

    _searchCache[cacheKey] = (ts: now, results: parsed);
    final cloned = parsed
        .map((r) => AnimeSearchResult(
              index: r.index,
              miruroId: r.miruroId,
              anilistId: r.anilistId,
              malId: r.malId,
              title: r.title,
              cleanTitle: r.cleanTitle,
            ))
        .toList();
    StorageService.instance.attachCachedMetaToSearch(cloned);
    return cloned;
  }

  Future<String> _resolveMiruroId({
    required String query,
    String? miruroId,
    int index = 1,
    CancellationToken? cancelToken,
  }) async {
    if (miruroId != null && miruroId.trim().isNotEmpty) {
      return miruroId.trim();
    }
    final results = await search(query, cancelToken: cancelToken);
    if (results.isEmpty) {
      throw MiruroException('No catalog entry found for "$query".',
          code: 'NOT_FOUND');
    }
    if (index == 1) {
      final targetNorm = normalizeCacheKey(query);
      for (final r in results) {
        if (normalizeCacheKey(r.cleanTitle) == targetNorm ||
            normalizeCacheKey(r.title) == targetNorm) {
          return r.miruroId;
        }
      }
    }
    final match = results.firstWhere(
      (r) => r.index == index,
      orElse: () => results.first,
    );
    return match.miruroId;
  }

  Future<List<String>> fetchEpisodes({
    required String query,
    String? miruroId,
    int index = 1,
    bool bypassCache = false,
    CancellationToken? cancelToken,
  }) async {
    final resolvedId = await _resolveMiruroId(
      query: query,
      miruroId: miruroId,
      index: index,
      cancelToken: cancelToken,
    );
    final now = DateTime.now().millisecondsSinceEpoch;
    final cached = _episodesCache[resolvedId];
    if (!bypassCache && cached != null && now - cached.ts < memCacheTtlMs) {
      return List<String>.from(cached.episodes);
    }

    final url =
        '$miruroBase/watch/${Uri.encodeComponent(resolvedId)}/x?ep=1';
    final html = await _fetchText(
      url,
      timeout: const Duration(milliseconds: 9000),
      cancelToken: cancelToken,
    );
    final eps = parseMiruroEpisodesHtml(html);
    if (eps.isEmpty) {
      throw const MiruroException(
        'No episodes listed for this anime yet.',
        code: 'NO_EPISODES',
      );
    }
    _episodesCache[resolvedId] = (ts: now, episodes: eps);
    return eps;
  }

  Future<ResolvedStream> resolveMedia({
    required String query,
    String? miruroId,
    int index = 1,
    required String episode,
    required String mode,
    required String quality,
    CancellationToken? cancelToken,
  }) async {
    final resolvedId = await _resolveMiruroId(
      query: query,
      miruroId: miruroId,
      index: index,
      cancelToken: cancelToken,
    );

    final watchUrl =
        '$miruroBase/watch/${Uri.encodeComponent(resolvedId)}/x?ep=${Uri.encodeQueryComponent(episode)}';
    final html = await _fetchText(
      watchUrl,
      timeout: const Duration(milliseconds: 9500),
      cancelToken: cancelToken,
    );

    final trackIdx = html.indexOf('tracks:[');
    if (trackIdx < 0) {
      throw const MiruroException(
        'No stream tracks available for this episode right now.',
        code: 'NO_TRACKS',
      );
    }
    final trackEnd = html.indexOf('],config:', trackIdx);
    final prefixStart = trackIdx - 12000 > 0 ? trackIdx - 12000 : 0;
    final hoistedPrefix = html.substring(prefixStart, trackIdx);
    final tracksStr = trackEnd > trackIdx
        ? html.substring(trackIdx + 8, trackEnd)
        : html.substring(trackIdx + 8);
    final trackChunks = tracksStr.split('{track:"');

    final byKind = <String, String>{};
    for (var i = 1; i < trackChunks.length; i++) {
      final ch = trackChunks[i];
      final kEnd = ch.indexOf('"');
      if (kEnd <= 0) continue;
      final kind = ch.substring(0, kEnd);
      byKind.putIfAbsent(kind, () => ch);
    }

    // Extract English .vtt fallback subtitle from the exact same watch HTML (0 extra HTTP calls!)
    String? fallbackProviderSub;
    String? fallbackProviderReferer;
    final refrRx = RegExp(r'Referer:"([^"]+)"');
    for (final k in const ['ssub', 'sub', 'dub']) {
      final chunk = byKind[k];
      if (chunk == null) continue;
      final provs = chunk.split('{provider:"');
      for (var i = 1; i < provs.length; i++) {
        final sub = extractMiruroEnglishSub(provs[i], hoistedPrefix);
        if (sub != null && sub.isNotEmpty) {
          fallbackProviderSub = sub;
          fallbackProviderReferer =
              decodeJsString(refrRx.firstMatch(provs[i])?.group(1) ?? '');
          break;
        }
      }
      if (fallbackProviderSub != null) break;
    }

    final wantedKinds = mode == 'dub' ? const ['dub'] : const ['ssub', 'sub'];
    final candidates = <_StreamCandidate>[];
    final originRx = RegExp(r'Origin:"([^"]+)"');
    final hostOriginRx = RegExp(r'^(https?:\/\/[^/]+)');
    final streamsRx = RegExp(r'streams:\[([^\]]*)\]');
    final urlRx = RegExp(r'url:"(https?:\/\/[^"]+)"');
    final formatRx = RegExp(r'format:"([^"]+)"');
    final qualityRx = RegExp(r'quality:"([^"]+)"');

    for (final kind in wantedKinds) {
      final chunk = byKind[kind];
      if (chunk == null) continue;
      final provs = chunk.split('{provider:"');
      for (var p = 1; p < provs.length; p++) {
        final prov = provs[p];
        final provSub = extractMiruroEnglishSub(prov, hoistedPrefix);
        final srvs = prov.split('{server:"');
        for (var s = 1; s < srvs.length; s++) {
          final srv = srvs[s];
          final nameEnd = srv.indexOf('"');
          final srvName = nameEnd > 0 ? srv.substring(0, nameEnd) : 'mirror';
          final refr =
              decodeJsString(refrRx.firstMatch(srv)?.group(1) ?? '');
          var origin =
              decodeJsString(originRx.firstMatch(srv)?.group(1) ?? '');
          if (origin.isEmpty && refr.isNotEmpty) {
            origin = hostOriginRx.firstMatch(refr)?.group(1) ?? '';
          }

          final streamsRaw = streamsRx.firstMatch(srv)?.group(1) ?? '';
          for (final sm in streamsRaw.split('},{url:"')) {
            final cleanSm =
                sm.startsWith('{url:"') ? sm : '{url:"$sm';
            final streamUrl =
                decodeJsString(urlRx.firstMatch(cleanSm)?.group(1) ?? '');
            if (streamUrl.isEmpty) continue;
            final fmt = formatRx.firstMatch(cleanSm)?.group(1) ?? '';
            final qHint =
                qualityRx.firstMatch(cleanSm)?.group(1) ?? 'default';
            candidates.add(
              _StreamCandidate(
                serverName: srvName,
                refr: refr,
                origin: origin,
                url: streamUrl,
                isHls: fmt.toLowerCase().contains('hls'),
                qHint: qHint,
                subUrl: provSub ?? fallbackProviderSub,
              ),
            );
          }
        }
      }
      if (candidates.isNotEmpty) break;
    }

    if (candidates.isEmpty) {
      if (mode == 'dub' &&
          (byKind.containsKey('ssub') || byKind.containsKey('sub'))) {
        throw MiruroException(
          'English Dub is not available for Episode $episode yet.',
          code: 'NO_DUB',
          suggestSub: true,
        );
      }
      return ResolvedStream(
        noSources: true,
        fallbackProviderSub: fallbackProviderSub,
        refr: fallbackProviderReferer,
      );
    }

    // Parallel HLS mirror race (up to 10 mirrors simultaneously; abort slower ones once winner arrives!)
    final racePool = candidates.take(10).toList();
    final raceToken = CancellationToken();
    cancelToken?.onCancel(raceToken.cancel);

    final completer = Completer<_RaceWinner>();
    var remaining = racePool.length;
    Object? lastErr;

    for (final c in racePool) {
      unawaited(() async {
        final client = http.Client();
        raceToken.onCancel(() {
          try {
            client.close();
          } catch (_) {}
        });
        try {
          if (!c.isHls) {
            final h = int.tryParse(c.qHint.replaceAll('p', '')) ?? 0;
            if (!completer.isCompleted) {
              completer.complete(
                _RaceWinner(
                  candidate: c,
                  variants: [
                    M3u8Variant(quality: c.qHint, height: h, url: c.url)
                  ],
                  audioUrl: null,
                  hls: false,
                ),
              );
              raceToken.cancel();
            }
            return;
          }

          final hdrs = <String, String>{
            if (c.refr.isNotEmpty) 'Referer': c.refr,
            if (c.origin.isNotEmpty) 'Origin': c.origin,
          };
          final playlist = await _fetchText(
            c.url,
            extraHeaders: hdrs,
            timeout: const Duration(milliseconds: 5800),
            customClient: client,
          );
          final parsed = parseM3u8Variants(playlist, c.url);
          if (parsed == null) {
            throw const MiruroException('Invalid m3u8');
          }
          if (!completer.isCompleted) {
            completer.complete(
              _RaceWinner(
                candidate: c,
                variants: parsed.variants,
                audioUrl: parsed.audioUrl,
                hls: true,
              ),
            );
            raceToken.cancel();
          }
        } catch (err) {
          lastErr = err;
          remaining -= 1;
          if (remaining <= 0 && !completer.isCompleted) {
            completer.completeError(
              MiruroException(
                'All ${racePool.length} stream mirrors timed out or rejected playback (${lastErr ?? 'offline'}). Please retry.',
                code: 'MIRRORS_FAILED',
              ),
            );
          }
        } finally {
          try {
            client.close();
          } catch (_) {}
        }
      }());
    }

    final winner = await completer.future;
    final pickedResult = pickQualityVariant(winner.variants, quality);
    return ResolvedStream(
      noSources: false,
      masterUrl: winner.hls ? winner.candidate.url : null,
      videoUrl: pickedResult.picked.url,
      resolvedQuality: pickedResult.picked.quality,
      pickedBandwidth: pickedResult.picked.bandwidth,
      audioUrl: winner.audioUrl,
      refr: winner.candidate.refr,
      origin: winner.candidate.origin,
      hls: winner.hls,
      serverName: winner.candidate.serverName,
      providerSubUrl: winner.candidate.subUrl ?? fallbackProviderSub,
      fallbackProviderSub: fallbackProviderSub,
      notice: pickedResult.notice,
      variants: winner.variants,
    );
  }

  static bool _looksLikeSubtitleText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    final lowerHead =
        trimmed.substring(0, trimmed.length < 160 ? trimmed.length : 160).toLowerCase();
    if (lowerHead.contains('<!doctype') || lowerHead.contains('<html')) {
      return false;
    }
    return trimmed.contains('-->') ||
        trimmed.startsWith('WEBVTT') ||
        trimmed.contains('Dialogue:');
  }

  Future<String?> _tryDownloadValidSub(String url, String? referer) async {
    final attempts = <Map<String, String>>[
      if (referer != null && referer.isNotEmpty) {'Referer': referer},
      {'Referer': '$miruroBase/'},
      {},
    ];
    for (final hdrs in attempts) {
      try {
        final text = await _fetchText(
          url,
          extraHeaders: hdrs,
          timeout: const Duration(milliseconds: 4200),
        );
        final cleaned = text.replaceFirst(RegExp(r'^\uFEFF'), '').trim();
        if (_looksLikeSubtitleText(cleaned)) return cleaned;
      } catch (_) {}
    }
    return null;
  }

  Future<String?> downloadProviderSubText({
    required String query,
    String? miruroId,
    int index = 1,
    required String episode,
    String? directSubUrl,
    String? directReferer,
  }) async {
    final triedUrls = <String>{};
    if (directSubUrl != null && directSubUrl.isNotEmpty) {
      triedUrls.add(directSubUrl);
      final direct = await _tryDownloadValidSub(directSubUrl, directReferer);
      if (direct != null) return direct;
    }

    final resolvedId = await _resolveMiruroId(
      query: query,
      miruroId: miruroId,
      index: index,
    );
    final watchHtml = await _fetchText(
      '$miruroBase/watch/${Uri.encodeComponent(resolvedId)}/x?ep=${Uri.encodeQueryComponent(episode)}',
      timeout: const Duration(milliseconds: 8000),
    );
    final trackIdx = watchHtml.indexOf('tracks:[');
    if (trackIdx < 0) return null;
    final trackEnd = watchHtml.indexOf('],config:', trackIdx);
    final prefixStart = trackIdx - 12000 > 0 ? trackIdx - 12000 : 0;
    final hoisted = watchHtml.substring(prefixStart, trackIdx);
    final tracks = trackEnd > trackIdx
        ? watchHtml.substring(trackIdx + 8, trackEnd)
        : watchHtml.substring(trackIdx + 8);
    final refrRx = RegExp(r'Referer:"([^"]+)"');

    for (final ch in tracks.split('{track:"').skip(1)) {
      for (final prov in ch.split('{provider:"').skip(1)) {
        final subUrl = extractMiruroEnglishSub(prov, hoisted);
        if (subUrl == null || subUrl.isEmpty || triedUrls.contains(subUrl)) {
          continue;
        }
        triedUrls.add(subUrl);
        final refr =
            decodeJsString(refrRx.firstMatch(prov)?.group(1) ?? '$miruroBase/');
        final valid = await _tryDownloadValidSub(subUrl, refr);
        if (valid != null) return valid;
      }
    }
    return null;
  }
}

class _StreamCandidate {
  final String serverName;
  final String refr;
  final String origin;
  final String url;
  final bool isHls;
  final String qHint;
  final String? subUrl;

  const _StreamCandidate({
    required this.serverName,
    required this.refr,
    required this.origin,
    required this.url,
    required this.isHls,
    required this.qHint,
    this.subUrl,
  });
}

class _RaceWinner {
  final _StreamCandidate candidate;
  final List<M3u8Variant> variants;
  final String? audioUrl;
  final bool hls;

  const _RaceWinner({
    required this.candidate,
    required this.variants,
    required this.audioUrl,
    required this.hls,
  });
}
