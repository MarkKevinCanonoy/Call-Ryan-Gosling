import 'dart:convert';

class AppPrefs {
  final String mode; // 'dub' | 'sub'
  final String quality; // 'best' | '1080p' | '720p' | '480p' | '360p' | 'worst'
  final String decoderMode; // 'auto' (auto-copy) | 'software' (no)
  final double subtitleSize; // 20.0 .. 56.0 (default 34.0)
  final bool autoSubs;
  final bool autoSubsFallbackVtt;
  final bool enrichArt;

  const AppPrefs({
    this.mode = 'dub',
    this.quality = 'best',
    this.decoderMode = 'auto',
    this.subtitleSize = 34.0,
    this.autoSubs = true,
    this.autoSubsFallbackVtt = true,
    this.enrichArt = true,
  });

  static const Set<String> validModes = {'dub', 'sub'};
  static const Set<String> validDecoders = {'auto', 'software'};
  static const List<String> validQualities = [
    'best',
    '1080p',
    '720p',
    '480p',
    '360p',
    'worst',
  ];

  AppPrefs copyWith({
    String? mode,
    String? quality,
    String? decoderMode,
    double? subtitleSize,
    bool? autoSubs,
    bool? autoSubsFallbackVtt,
    bool? enrichArt,
  }) {
    final nextMode = mode != null && validModes.contains(mode) ? mode : this.mode;
    final nextQuality =
        quality != null && validQualities.contains(quality) ? quality : this.quality;
    final nextDecoder =
        decoderMode != null && validDecoders.contains(decoderMode)
            ? decoderMode
            : this.decoderMode;
    final nextSubSize =
        (subtitleSize ?? this.subtitleSize).clamp(20.0, 56.0).toDouble();
    return AppPrefs(
      mode: nextMode,
      quality: nextQuality,
      decoderMode: nextDecoder,
      subtitleSize: nextSubSize,
      autoSubs: autoSubs ?? this.autoSubs,
      autoSubsFallbackVtt: autoSubsFallbackVtt ?? this.autoSubsFallbackVtt,
      enrichArt: enrichArt ?? this.enrichArt,
    );
  }

  Map<String, dynamic> toJson() => {
        'mode': mode,
        'quality': quality,
        'decoderMode': decoderMode,
        'subtitleSize': subtitleSize,
        'autoSubs': autoSubs,
        'autoSubsFallbackVtt': autoSubsFallbackVtt,
        'enrichArt': enrichArt,
      };

  factory AppPrefs.fromJson(Map<String, dynamic> json) {
    final rawMode = json['mode']?.toString() ?? 'dub';
    final rawQuality = json['quality']?.toString() ?? 'best';
    final rawDecoder = json['decoderMode']?.toString() ?? 'auto';
    final rawSubSize = (json['subtitleSize'] as num?)?.toDouble() ?? 34.0;
    return AppPrefs(
      mode: validModes.contains(rawMode) ? rawMode : 'dub',
      quality: validQualities.contains(rawQuality) ? rawQuality : 'best',
      decoderMode: validDecoders.contains(rawDecoder) ? rawDecoder : 'auto',
      subtitleSize: rawSubSize.clamp(20.0, 56.0).toDouble(),
      autoSubs: json['autoSubs'] != false,
      autoSubsFallbackVtt: json['autoSubsFallbackVtt'] != false,
      enrichArt: json['enrichArt'] != false,
    );
  }
}

class AniListMeta {
  final int? anilistId;
  final String displayTitle;
  final String? romajiTitle;
  final String? cover;
  final String? accentColor;
  final String? banner;
  final int? score;
  final int? totalEpisodes;
  final String? format;
  final int? year;
  final String? status;
  final String? synopsis;

  const AniListMeta({
    this.anilistId,
    required this.displayTitle,
    this.romajiTitle,
    this.cover,
    this.accentColor,
    this.banner,
    this.score,
    this.totalEpisodes,
    this.format,
    this.year,
    this.status,
    this.synopsis,
  });

  Map<String, dynamic> toJson() => {
        'anilistId': anilistId,
        'displayTitle': displayTitle,
        'romajiTitle': romajiTitle,
        'cover': cover,
        'accentColor': accentColor,
        'banner': banner,
        'score': score,
        'totalEpisodes': totalEpisodes,
        'format': format,
        'year': year,
        'status': status,
        'synopsis': synopsis,
      };

  factory AniListMeta.fromJson(Map<String, dynamic> json) => AniListMeta(
        anilistId: (json['anilistId'] as num?)?.toInt(),
        displayTitle: json['displayTitle']?.toString() ?? '',
        romajiTitle: json['romajiTitle']?.toString(),
        cover: json['cover']?.toString(),
        accentColor: json['accentColor']?.toString(),
        banner: json['banner']?.toString(),
        score: (json['score'] as num?)?.toInt(),
        totalEpisodes: (json['totalEpisodes'] as num?)?.toInt(),
        format: json['format']?.toString(),
        year: (json['year'] as num?)?.toInt(),
        status: json['status']?.toString(),
        synopsis: json['synopsis']?.toString(),
      );
}

class AnimeSearchResult {
  final int index;
  final String miruroId;
  final String anilistId;
  final String malId;
  final String title;
  final String cleanTitle;
  AniListMeta? meta;
  final List<String>? prefetchedEpisodes;

  AnimeSearchResult({
    required this.index,
    required this.miruroId,
    this.anilistId = '',
    this.malId = '',
    required this.title,
    required this.cleanTitle,
    this.meta,
    this.prefetchedEpisodes,
  });

  String get displayTitle => meta?.displayTitle.isNotEmpty == true
      ? meta!.displayTitle
      : (cleanTitle.isNotEmpty ? cleanTitle : title);
}

class WatchHistoryEntry {
  final String episode;
  final String nextEpisode;
  final String miruroId;
  final String anilistId;
  final String title;
  final String cleanTitle;
  final int? totalEpisodesHint;
  final int updatedAtMs;
  final int lastPositionSec;
  final int durationSec;
  AniListMeta? meta;

  WatchHistoryEntry({
    required this.episode,
    required this.nextEpisode,
    this.miruroId = '',
    this.anilistId = '',
    required this.title,
    required this.cleanTitle,
    this.totalEpisodesHint,
    required this.updatedAtMs,
    this.lastPositionSec = 0,
    this.durationSec = 0,
    this.meta,
  });

  String get displayTitle => meta?.displayTitle.isNotEmpty == true
      ? meta!.displayTitle
      : (cleanTitle.isNotEmpty ? cleanTitle : title);

  int? get totalEpisodes => meta?.totalEpisodes ?? totalEpisodesHint;

  double get progressFraction {
    final total = totalEpisodes;
    final epNum = double.tryParse(episode);
    if (total != null && total > 0 && epNum != null) {
      return (epNum / total).clamp(0.03, 1.0);
    }
    if (durationSec > 0 && lastPositionSec > 0) {
      return (lastPositionSec / durationSec).clamp(0.03, 1.0);
    }
    return 0.0;
  }

  WatchHistoryEntry copyWith({
    String? episode,
    String? nextEpisode,
    String? miruroId,
    String? anilistId,
    String? title,
    String? cleanTitle,
    int? totalEpisodesHint,
    int? updatedAtMs,
    int? lastPositionSec,
    int? durationSec,
    AniListMeta? meta,
  }) {
    return WatchHistoryEntry(
      episode: episode ?? this.episode,
      nextEpisode: nextEpisode ?? this.nextEpisode,
      miruroId: miruroId ?? this.miruroId,
      anilistId: anilistId ?? this.anilistId,
      title: title ?? this.title,
      cleanTitle: cleanTitle ?? this.cleanTitle,
      totalEpisodesHint: totalEpisodesHint ?? this.totalEpisodesHint,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      lastPositionSec: lastPositionSec ?? this.lastPositionSec,
      durationSec: durationSec ?? this.durationSec,
      meta: meta ?? this.meta,
    );
  }

  Map<String, dynamic> toJson() => {
        'episode': episode,
        'nextEpisode': nextEpisode,
        'miruroId': miruroId,
        'anilistId': anilistId,
        'title': title,
        'cleanTitle': cleanTitle,
        'totalEpisodesHint': totalEpisodesHint,
        'updatedAtMs': updatedAtMs,
        'lastPositionSec': lastPositionSec,
        'durationSec': durationSec,
        if (meta != null) 'meta': meta!.toJson(),
      };

  factory WatchHistoryEntry.fromJson(Map<String, dynamic> json) {
    final epStr = json['episode']?.toString() ?? '1';
    final epNum = double.tryParse(epStr);
    final computedNext =
        epNum != null ? (epNum.floor() + 1).toString() : '1';
    return WatchHistoryEntry(
      episode: epStr,
      nextEpisode: json['nextEpisode']?.toString() ?? computedNext,
      miruroId: json['miruroId']?.toString() ?? '',
      anilistId: json['anilistId']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      cleanTitle: cleanAnimeTitle(
          json['cleanTitle']?.toString() ?? json['title']?.toString() ?? ''),
      totalEpisodesHint: (json['totalEpisodesHint'] as num?)?.toInt(),
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      lastPositionSec: (json['lastPositionSec'] as num?)?.toInt() ?? 0,
      durationSec: (json['durationSec'] as num?)?.toInt() ?? 0,
      meta: json['meta'] is Map<String, dynamic>
          ? AniListMeta.fromJson(json['meta'] as Map<String, dynamic>)
          : null,
    );
  }
}

class M3u8Variant {
  final String quality;
  final int height;
  final int bandwidth;
  final String url;

  const M3u8Variant({
    required this.quality,
    required this.height,
    this.bandwidth = 0,
    required this.url,
  });
}

class ResolvedStream {
  final bool noSources;
  final String? masterUrl;
  final String? videoUrl;
  final String? resolvedQuality;
  final int pickedBandwidth;
  final String? audioUrl;
  final String? refr;
  final String? origin;
  final bool hls;
  final String? serverName;
  final String? providerSubUrl;
  final String? fallbackProviderSub;
  final String? notice;
  final List<M3u8Variant> variants;

  const ResolvedStream({
    this.noSources = false,
    this.masterUrl,
    this.videoUrl,
    this.resolvedQuality,
    this.pickedBandwidth = 0,
    this.audioUrl,
    this.refr,
    this.origin,
    this.hls = true,
    this.serverName,
    this.providerSubUrl,
    this.fallbackProviderSub,
    this.notice,
    this.variants = const [],
  });
}

class ImdbMatch {
  final String id;
  final String name;
  final String? year;
  final String type; // 'series' | 'movie'

  const ImdbMatch({
    required this.id,
    required this.name,
    this.year,
    required this.type,
  });
}

class SubtitleCandidate {
  final String id;
  final String label;
  final String url;
  final String lang;
  final bool likelyCC;
  final List<String> preview;
  final int sizeBytes;

  const SubtitleCandidate({
    required this.id,
    required this.label,
    required this.url,
    required this.lang,
    required this.likelyCC,
    required this.preview,
    required this.sizeBytes,
  });
}

class SavedSubtitle {
  final String id;
  final String label;
  final String filePath;
  final String ext;
  final int sizeBytes;
  final List<String> preview;
  final bool likelyCC;
  final String? forEpisode;

  const SavedSubtitle({
    required this.id,
    required this.label,
    required this.filePath,
    required this.ext,
    required this.sizeBytes,
    this.preview = const [],
    this.likelyCC = false,
    this.forEpisode,
  });

  SavedSubtitle copyWith({String? forEpisode}) => SavedSubtitle(
        id: id,
        label: label,
        filePath: filePath,
        ext: ext,
        sizeBytes: sizeBytes,
        preview: preview,
        likelyCC: likelyCC,
        forEpisode: forEpisode ?? this.forEpisode,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'filePath': filePath,
        'ext': ext,
        'sizeBytes': sizeBytes,
        'preview': preview,
        'likelyCC': likelyCC,
        'forEpisode': forEpisode,
      };

  factory SavedSubtitle.fromJson(Map<String, dynamic> json) => SavedSubtitle(
        id: json['id']?.toString() ?? '',
        label: json['label']?.toString() ?? 'English .srt',
        filePath: json['filePath']?.toString() ?? '',
        ext: json['ext']?.toString() ?? '.srt',
        sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
        preview: (json['preview'] as List?)
                ?.map((e) => e.toString())
                .toList(growable: false) ??
            const [],
        likelyCC: json['likelyCC'] == true,
        forEpisode: json['forEpisode']?.toString(),
      );
}

class ShowSubPref {
  final String? imdbId;
  final String? imdbTitle;
  final String type;
  final int? season;
  final double subDelay;
  final Map<String, SavedSubtitle> localEpisodes;

  const ShowSubPref({
    this.imdbId,
    this.imdbTitle,
    this.type = 'series',
    this.season,
    this.subDelay = 0.0,
    this.localEpisodes = const {},
  });

  ShowSubPref copyWith({
    String? imdbId,
    String? imdbTitle,
    String? type,
    int? season,
    double? subDelay,
    Map<String, SavedSubtitle>? localEpisodes,
  }) {
    return ShowSubPref(
      imdbId: imdbId ?? this.imdbId,
      imdbTitle: imdbTitle ?? this.imdbTitle,
      type: type ?? this.type,
      season: season ?? this.season,
      subDelay: subDelay ?? this.subDelay,
      localEpisodes: localEpisodes ?? this.localEpisodes,
    );
  }

  Map<String, dynamic> toJson() => {
        'imdbId': imdbId,
        'imdbTitle': imdbTitle,
        'type': type,
        'season': season,
        'subDelay': subDelay,
        'localEpisodes':
            localEpisodes.map((key, value) => MapEntry(key, value.toJson())),
      };

  factory ShowSubPref.fromJson(Map<String, dynamic> json) {
    final rawMap = json['localEpisodes'];
    final parsedLocal = <String, SavedSubtitle>{};
    if (rawMap is Map) {
      rawMap.forEach((k, v) {
        if (v is Map<String, dynamic>) {
          parsedLocal[k.toString()] = SavedSubtitle.fromJson(v);
        } else if (v is Map) {
          parsedLocal[k.toString()] =
              SavedSubtitle.fromJson(Map<String, dynamic>.from(v));
        }
      });
    }
    return ShowSubPref(
      imdbId: json['imdbId']?.toString(),
      imdbTitle: json['imdbTitle']?.toString(),
      type: json['type']?.toString() == 'movie' ? 'movie' : 'series',
      season: (json['season'] as num?)?.toInt(),
      subDelay: (json['subDelay'] as num?)?.toDouble() ?? 0.0,
      localEpisodes: parsedLocal,
    );
  }
}

class CancellationToken {
  bool _isCancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _isCancelled;

  void cancel() {
    if (_isCancelled) return;
    _isCancelled = true;
    for (final fn in List<void Function()>.from(_listeners)) {
      try {
        fn();
      } catch (_) {}
    }
    _listeners.clear();
  }

  void onCancel(void Function() listener) {
    if (_isCancelled) {
      listener();
    } else {
      _listeners.add(listener);
    }
  }
}

String cleanAnimeTitle(String raw) {
  return raw
      .replaceAll(
          RegExp(r'\s*\(\d+\s*episodes?\)\s*$', caseSensitive: false), '')
      .replaceAll(
          RegExp(r'\s*\[\s*(dub|sub)\s*\]\s*$', caseSensitive: false), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

String normalizeCacheKey(String title) {
  return cleanAnimeTitle(title).toLowerCase();
}

({String baseTitle, int detectedSeason}) parseSeasonFromTitle(String title) {
  var baseTitle = cleanAnimeTitle(title);
  var detectedSeason = 1;

  final patterns = [
    RegExp(r'\s*[-:]?\s*season\s+(\d+)\b', caseSensitive: false),
    RegExp(r'\s*[-:]?\s*(\d+)(?:st|nd|rd|th)\s+season\b', caseSensitive: false),
    RegExp(r'\s+s(\d+)\b', caseSensitive: false),
  ];

  for (final rx in patterns) {
    final m = rx.firstMatch(baseTitle);
    if (m != null) {
      final parsed = int.tryParse(m.group(1) ?? '') ?? 1;
      detectedSeason = parsed < 1 ? 1 : parsed;
      baseTitle = baseTitle
          .replaceFirst(rx, ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      break;
    }
  }

  return (
    baseTitle: baseTitle.isEmpty ? cleanAnimeTitle(title) : baseTitle,
    detectedSeason: detectedSeason,
  );
}

String? parseEpisodeFromFilename(String filename) {
  final patterns = [
    RegExp(r'S\d{1,2}E(\d{1,4}(?:\.\d(?!\d))?)', caseSensitive: false),
    RegExp(r'(?:ep|episode|e)[\s._-]*(\d{1,4}(?:\.\d(?!\d))?)\b',
        caseSensitive: false),
    RegExp(r'[\s._-]+(\d{1,4})\s*(?:v\d)?\s*(?:\[|\(|\.)',
        caseSensitive: false),
    RegExp(r'(\d{1,4})\.(?:srt|vtt|ass)$', caseSensitive: false),
  ];

  for (final rx in patterns) {
    final m = rx.firstMatch(filename);
    if (m != null) {
      final raw = m.group(1) ?? '';
      if (raw.contains('.')) {
        final d = double.tryParse(raw);
        if (d != null) {
          final whole = d.truncate();
          return d == whole ? whole.toString() : d.toString();
        }
      }
      final n = int.tryParse(raw);
      if (n != null) return n.toString();
    }
  }
  return null;
}

String encodeJsonPretty(Object? value) =>
    const JsonEncoder.withIndent('  ').convert(value);
