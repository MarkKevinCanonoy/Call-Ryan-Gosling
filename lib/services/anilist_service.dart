import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/anime_models.dart';
import 'storage_service.dart';

class MoodPreset {
  final String id;
  final String label;
  final String? genre;
  final String? tag;
  final String sort;

  const MoodPreset({
    required this.id,
    required this.label,
    this.genre,
    this.tag,
    this.sort = 'POPULARITY_DESC',
  });

  static const List<MoodPreset> all = [
    MoodPreset(
      id: 'trending',
      label: 'Trending',
      sort: 'TRENDING_DESC',
    ),
    MoodPreset(
      id: 'shonen',
      label: 'Shonen',
      tag: 'Shounen',
      sort: 'POPULARITY_DESC',
    ),
    MoodPreset(
      id: 'dark_fantasy',
      label: 'Dark Fantasy',
      genre: 'Fantasy',
      tag: 'Tragedy',
      sort: 'POPULARITY_DESC',
    ),
    MoodPreset(
      id: 'sci_fi',
      label: 'Sci-Fi',
      genre: 'Sci-Fi',
      sort: 'POPULARITY_DESC',
    ),
    MoodPreset(
      id: 'isekai',
      label: 'Isekai',
      tag: 'Isekai',
      sort: 'POPULARITY_DESC',
    ),
    MoodPreset(
      id: 'action',
      label: 'Action',
      genre: 'Action',
      sort: 'POPULARITY_DESC',
    ),
  ];
}

class AniListService {
  AniListService._();
  static final AniListService instance = AniListService._();

  static const String _endpoint = 'https://graphql.anilist.co';
  static const int _moodCacheTtlMs = 10 * 60 * 1000;
  final Map<String, ({int ts, List<AnimeSearchResult> items})> _moodCache = {};

  AniListMeta? _mapMedia(Map<String, dynamic>? media, String fallbackTitle) {
    if (media == null) return null;
    final titleObj = media['title'] as Map<String, dynamic>?;
    final coverObj = media['coverImage'] as Map<String, dynamic>?;
    final rawDesc = media['description']?.toString();
    String? synopsis;
    if (rawDesc != null && rawDesc.trim().isNotEmpty) {
      final cleaned = rawDesc
          .replaceAll(RegExp(r'<[^>]*>'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      synopsis =
          cleaned.length > 420 ? '${cleaned.substring(0, 417)}...' : cleaned;
    }

    return AniListMeta(
      anilistId: (media['id'] as num?)?.toInt(),
      displayTitle: (titleObj?['english']?.toString().isNotEmpty == true
              ? titleObj!['english'].toString()
              : titleObj?['romaji']?.toString()) ??
          fallbackTitle,
      romajiTitle: titleObj?['romaji']?.toString(),
      cover: coverObj?['extraLarge']?.toString() ??
          coverObj?['large']?.toString(),
      accentColor: coverObj?['color']?.toString(),
      banner: media['bannerImage']?.toString(),
      score: (media['averageScore'] as num?)?.toInt(),
      totalEpisodes: (media['episodes'] as num?)?.toInt(),
      format: media['format']?.toString(),
      year: (media['seasonYear'] as num?)?.toInt(),
      status: media['status']?.toString(),
      synopsis: synopsis,
    );
  }

  /// Single-request batched AniList GraphQL lookup (up to 12 titles at once, non-blocking).
  Future<Map<String, AniListMeta?>> fetchBatch(List<String> rawTitles) async {
    final storage = StorageService.instance;
    if (!storage.prefs.enrichArt || rawTitles.isEmpty) return {};

    final metas = <String, AniListMeta?>{};
    final missing = <({String key, String cleaned})>[];
    final seen = <String>{};

    for (final raw in rawTitles.take(14)) {
      final cleaned = cleanAnimeTitle(raw);
      final key = normalizeCacheKey(cleaned);
      if (key.isEmpty || seen.contains(key)) continue;
      seen.add(key);

      if (storage.hasFreshPosterCacheEntry(cleaned)) {
        metas[key] = storage.getCachedMeta(cleaned);
      } else {
        missing.add((key: key, cleaned: cleaned));
      }
    }

    if (missing.isEmpty) return metas;

    final varDefs =
        List.generate(missing.length, (i) => '\$q$i: String').join(', ');
    final fields = List.generate(
      missing.length,
      (i) => '''
      m$i: Media(search: \$q$i, type: ANIME, sort: [SEARCH_MATCH, POPULARITY_DESC]) {
        id
        title { english romaji }
        coverImage { extraLarge large color }
        bannerImage
        averageScore
        episodes
        format
        seasonYear
        status
        description(asHtml: false)
      }
      ''',
    ).join('\n');

    final query = 'query ($varDefs) { $fields }';
    final variables = <String, dynamic>{};
    for (var i = 0; i < missing.length; i++) {
      variables['q$i'] = missing[i].cleaned;
    }

    try {
      final resp = await http
          .post(
            Uri.parse(_endpoint),
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({'query': query, 'variables': variables}),
          )
          .timeout(const Duration(milliseconds: 4800));

      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final json = jsonDecode(resp.body) as Map<String, dynamic>;
        final dataObj = json['data'] as Map<String, dynamic>? ?? const {};
        final toCache = <String, AniListMeta?>{};

        for (var i = 0; i < missing.length; i++) {
          final rawMedia = dataObj['m$i'] as Map<String, dynamic>?;
          final mapped = _mapMedia(rawMedia, missing[i].cleaned);
          metas[missing[i].key] = mapped;
          toCache[missing[i].key] = mapped;
        }
        await storage.putCachedMetas(toCache);
      }
    } catch (_) {
      // Non-fatal: UI keeps clean Suno fallback posters
    }

    return metas;
  }

  /// Fetches real popular/trending anime for a mood/genre directly from AniList GraphQL.
  Future<List<AnimeSearchResult>> fetchByMood(
    MoodPreset mood, {
    int perPage = 16,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final cached = _moodCache[mood.id];
    if (cached != null && now - cached.ts < _moodCacheTtlMs) {
      return List<AnimeSearchResult>.from(cached.items);
    }

    final query = '''
      query (\$perPage: Int, \$genre: String, \$tag: String, \$sort: [MediaSort]) {
        Page(page: 1, perPage: \$perPage) {
          media(type: ANIME, genre: \$genre, tag: \$tag, sort: \$sort, isAdult: false) {
            id
            title { english romaji }
            coverImage { extraLarge large color }
            bannerImage
            averageScore
            episodes
            format
            seasonYear
            status
            description(asHtml: false)
          }
        }
      }
    ''';

    final variables = <String, dynamic>{
      'perPage': perPage,
      'sort': [mood.sort],
      if (mood.genre != null) 'genre': mood.genre,
      if (mood.tag != null) 'tag': mood.tag,
    };

    final resp = await http
        .post(
          Uri.parse(_endpoint),
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({'query': query, 'variables': variables}),
        )
        .timeout(const Duration(milliseconds: 6500));

    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw Exception('AniList returned HTTP ${resp.statusCode}');
    }

    final json = jsonDecode(resp.body) as Map<String, dynamic>;
    final page = json['data']?['Page'] as Map<String, dynamic>?;
    final mediaList = (page?['media'] as List?) ?? const [];

    final results = <AnimeSearchResult>[];
    final toCache = <String, AniListMeta?>{};

    for (final raw in mediaList) {
      if (raw is! Map<String, dynamic>) continue;
      final titleObj = raw['title'] as Map<String, dynamic>?;
      final eng = titleObj?['english']?.toString().trim();
      final rom = titleObj?['romaji']?.toString().trim();
      final display = (eng != null && eng.isNotEmpty)
          ? eng
          : (rom != null && rom.isNotEmpty ? rom : '');
      if (display.isEmpty) continue;

      final mapped = _mapMedia(raw, display);
      final cleaned = cleanAnimeTitle(display);
      toCache[normalizeCacheKey(cleaned)] = mapped;

      results.add(
        AnimeSearchResult(
          index: results.length + 1,
          miruroId: '',
          anilistId: mapped?.anilistId?.toString() ?? '',
          title: display,
          cleanTitle: cleaned,
          meta: mapped,
        ),
      );
    }

    if (toCache.isNotEmpty) {
      await StorageService.instance.putCachedMetas(toCache);
    }
    _moodCache[mood.id] = (ts: now, items: results);
    return results;
  }
}
