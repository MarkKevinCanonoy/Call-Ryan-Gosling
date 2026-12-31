import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/anime_models.dart';

class StorageService {
  StorageService._();
  static final StorageService instance = StorageService._();

  static const String _kPrefsKey = 'ani_ui_prefs_v1';
  static const String _kHistoryKey = 'ani_ui_history_v1';
  static const String _kPostersKey = 'ani_ui_posters_v1';
  static const String _kShowSubsKey = 'ani_ui_show_subs_v1';
  static const int cacheTtlMs = 30 * 24 * 60 * 60 * 1000; // 30 days

  SharedPreferences? _sp;
  Directory? _subsDir;

  AppPrefs _prefs = const AppPrefs();
  final List<WatchHistoryEntry> _history = [];
  final Map<String, ({int ts, AniListMeta? data})> _posterCache = {};
  final Map<String, ShowSubPref> _showSubsPrefs = {};
  bool _initialized = false;

  AppPrefs get prefs => _prefs;
  List<WatchHistoryEntry> get history => List.unmodifiable(_history);
  int get posterCacheCount => _posterCache.length;

  Future<void> init() async {
    if (_initialized) return;
    _sp = await SharedPreferences.getInstance();

    // Load prefs
    final rawPrefs = _sp?.getString(_kPrefsKey);
    if (rawPrefs != null && rawPrefs.isNotEmpty) {
      try {
        _prefs = AppPrefs.fromJson(
            jsonDecode(rawPrefs) as Map<String, dynamic>);
      } catch (_) {}
    }

    // Load poster cache
    final rawPosters = _sp?.getString(_kPostersKey);
    if (rawPosters != null && rawPosters.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawPosters) as Map<String, dynamic>;
        decoded.forEach((key, val) {
          if (val is Map<String, dynamic>) {
            final ts = (val['ts'] as num?)?.toInt() ?? 0;
            final dataMap = val['data'];
            _posterCache[key] = (
              ts: ts,
              data: dataMap is Map<String, dynamic>
                  ? AniListMeta.fromJson(dataMap)
                  : null,
            );
          }
        });
      } catch (_) {}
    }

    // Load history
    final rawHistory = _sp?.getString(_kHistoryKey);
    if (rawHistory != null && rawHistory.isNotEmpty) {
      try {
        final list = jsonDecode(rawHistory) as List<dynamic>;
        _history
          ..clear()
          ..addAll(list
              .whereType<Map<String, dynamic>>()
              .map(WatchHistoryEntry.fromJson));
        attachCachedMetaToHistory(_history);
      } catch (_) {}
    }

    // Load per-show subtitle prefs
    final rawShowSubs = _sp?.getString(_kShowSubsKey);
    if (rawShowSubs != null && rawShowSubs.isNotEmpty) {
      try {
        final map = jsonDecode(rawShowSubs) as Map<String, dynamic>;
        map.forEach((key, val) {
          if (val is Map<String, dynamic>) {
            _showSubsPrefs[key] = ShowSubPref.fromJson(val);
          }
        });
      } catch (_) {}
    }

    _initialized = true;
  }

  Future<Directory> _ensureSubsDir() async {
    if (_subsDir != null) return _subsDir!;
    Directory base;
    try {
      base = await getApplicationSupportDirectory();
    } catch (_) {
      base = Directory.systemTemp;
    }
    final dir = Directory('${base.path}${Platform.pathSeparator}ani_ui_subs');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _subsDir = dir;
    return dir;
  }

  Future<AppPrefs> updatePrefs(AppPrefs next) async {
    _prefs = next;
    await _sp?.setString(_kPrefsKey, jsonEncode(_prefs.toJson()));
    return _prefs;
  }

  AniListMeta? getCachedMeta(String title) {
    if (!_prefs.enrichArt) return null;
    final key = normalizeCacheKey(title);
    final hit = _posterCache[key];
    if (hit == null) return null;
    if (DateTime.now().millisecondsSinceEpoch - hit.ts >= cacheTtlMs) {
      return null;
    }
    return hit.data;
  }

  bool hasFreshPosterCacheEntry(String title) {
    final key = normalizeCacheKey(title);
    final hit = _posterCache[key];
    if (hit == null) return false;
    return DateTime.now().millisecondsSinceEpoch - hit.ts < cacheTtlMs;
  }

  Future<void> putCachedMetas(Map<String, AniListMeta?> entries) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    entries.forEach((key, meta) {
      _posterCache[key] = (
        ts: meta != null ? now : (now - cacheTtlMs + 24 * 3600 * 1000),
        data: meta,
      );
    });
    await _persistPosters();
  }

  Future<void> _persistPosters() async {
    final serializable = <String, dynamic>{};
    _posterCache.forEach((key, value) {
      serializable[key] = {
        'ts': value.ts,
        'data': value.data?.toJson(),
      };
    });
    await _sp?.setString(_kPostersKey, jsonEncode(serializable));
  }

  void attachCachedMetaToSearch(List<AnimeSearchResult> items) {
    if (!_prefs.enrichArt) return;
    for (final item in items) {
      item.meta ??= getCachedMeta(
          item.cleanTitle.isNotEmpty ? item.cleanTitle : item.title);
    }
  }

  void attachCachedMetaToHistory(List<WatchHistoryEntry> items) {
    if (!_prefs.enrichArt) return;
    for (final item in items) {
      item.meta ??= getCachedMeta(
          item.cleanTitle.isNotEmpty ? item.cleanTitle : item.title);
    }
  }

  Future<WatchHistoryEntry> upsertHistory({
    required String episode,
    required String title,
    String miruroId = '',
    String anilistId = '',
    AniListMeta? meta,
    int? totalEpisodesHint,
    int lastPositionSec = 0,
    int durationSec = 0,
  }) async {
    final cleaned = cleanAnimeTitle(title);
    final normTitle = normalizeCacheKey(cleaned);
    final normAnilist = anilistId.trim();
    final normMiruro = miruroId.trim();

    WatchHistoryEntry? prev;
    _history.removeWhere((item) {
      final matches = (normMiruro.isNotEmpty && item.miruroId == normMiruro) ||
          (normAnilist.isNotEmpty && item.anilistId == normAnilist) ||
          normalizeCacheKey(item.cleanTitle) == normTitle;
      if (matches) prev = item;
      return matches;
    });

    final epNum = double.tryParse(episode);
    final nextEp = epNum != null ? (epNum.floor() + 1).toString() : '1';
    final resolvedMeta = meta ?? prev?.meta ?? getCachedMeta(cleaned);

    final entry = WatchHistoryEntry(
      episode: episode,
      nextEpisode: nextEp,
      miruroId: normMiruro.isNotEmpty ? normMiruro : (prev?.miruroId ?? ''),
      anilistId:
          normAnilist.isNotEmpty ? normAnilist : (prev?.anilistId ?? ''),
      title: title.trim(),
      cleanTitle: cleaned,
      totalEpisodesHint: totalEpisodesHint ??
          resolvedMeta?.totalEpisodes ??
          prev?.totalEpisodesHint,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      lastPositionSec: lastPositionSec,
      durationSec: durationSec,
      meta: resolvedMeta,
    );

    _history.insert(0, entry);
    await _persistHistory();
    return entry;
  }

  Future<void> updatePlaybackPosition({
    required String title,
    required String episode,
    required int positionSec,
    required int durationSec,
  }) async {
    final normTitle = normalizeCacheKey(title);
    final idx = _history.indexWhere(
      (h) =>
          normalizeCacheKey(h.cleanTitle) == normTitle && h.episode == episode,
    );
    if (idx < 0) return;
    _history[idx] = _history[idx].copyWith(
      lastPositionSec: positionSec,
      durationSec: durationSec,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await _persistHistory();
  }

  Future<void> clearHistory() async {
    _history.clear();
    await _sp?.remove(_kHistoryKey);
  }

  Future<void> _persistHistory() async {
    final encoded = jsonEncode(_history.map((e) => e.toJson()).toList());
    await _sp?.setString(_kHistoryKey, encoded);
  }

  String _showSubKey(String title) {
    final parsed = parseSeasonFromTitle(title);
    return normalizeCacheKey(
        parsed.baseTitle.isNotEmpty ? parsed.baseTitle : title);
  }

  ShowSubPref? getShowSubPref(String title) {
    final key = _showSubKey(title);
    return _showSubsPrefs[key];
  }

  Future<ShowSubPref> saveShowSubPref(
    String title, {
    String? imdbId,
    String? imdbTitle,
    String? type,
    int? season,
    double? subDelay,
    Map<String, SavedSubtitle>? addLocalEpisodes,
  }) async {
    final key = _showSubKey(title);
    final cur = _showSubsPrefs[key] ?? const ShowSubPref();
    final mergedLocals = <String, SavedSubtitle>{
      ...cur.localEpisodes,
      ...?addLocalEpisodes,
    };
    final updated = ShowSubPref(
      imdbId: imdbId ?? cur.imdbId,
      imdbTitle: imdbTitle ?? cur.imdbTitle,
      type: type ?? cur.type,
      season: season ?? cur.season,
      subDelay: subDelay ?? cur.subDelay,
      localEpisodes: mergedLocals,
    );
    _showSubsPrefs[key] = updated;
    final serializable =
        _showSubsPrefs.map((k, v) => MapEntry(k, v.toJson()));
    await _sp?.setString(_kShowSubsKey, jsonEncode(serializable));
    return updated;
  }

  Future<SavedSubtitle> saveSubtitleFile({
    required String label,
    required String ext,
    required String content,
    List<String> preview = const [],
    bool likelyCC = false,
    String? forEpisode,
  }) async {
    final dir = await _ensureSubsDir();
    final safeExt = const {'.srt', '.vtt', '.ass'}.contains(ext.toLowerCase())
        ? ext.toLowerCase()
        : '.srt';
    final rand = Random().nextInt(99999).toString().padLeft(5, '0');
    final id = 'sub-${DateTime.now().millisecondsSinceEpoch}-$rand';
    final file = File('${dir.path}${Platform.pathSeparator}$id$safeExt');
    final bytes = utf8.encode(content);
    await file.writeAsBytes(bytes, flush: true);
    return SavedSubtitle(
      id: id,
      label: label,
      filePath: file.path,
      ext: safeExt,
      sizeBytes: bytes.length,
      preview: preview,
      likelyCC: likelyCC,
      forEpisode: forEpisode,
    );
  }
}
