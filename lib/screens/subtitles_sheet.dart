import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/anime_models.dart';
import '../services/miruro_service.dart';
import '../services/storage_service.dart';
import '../services/subtitle_service.dart';
import '../state/app_controller.dart';
import '../theme/suno_theme.dart';
import '../widgets/suno_widgets.dart';

class SubtitlesSheetResult {
  final SavedSubtitle? subtitle;
  final double subDelay;
  final double subtitleSize;
  final bool cleared;

  const SubtitlesSheetResult({
    this.subtitle,
    required this.subDelay,
    required this.subtitleSize,
    this.cleared = false,
  });
}

Future<SubtitlesSheetResult?> showSubtitlesSheet(
  BuildContext context, {
  required AppController controller,
  required String showTitle,
  required String searchQuery,
  required String miruroId,
  required int animeIndex,
  required String currentEpisode,
  SavedSubtitle? activeSubtitle,
  double initialDelay = 0.0,
  String? directProviderSubUrl,
  String? directProviderReferer,
}) {
  return showModalBottomSheet<SubtitlesSheetResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => SubtitlesSheet(
      controller: controller,
      showTitle: showTitle,
      searchQuery: searchQuery,
      miruroId: miruroId,
      animeIndex: animeIndex,
      currentEpisode: currentEpisode,
      initialSubtitle: activeSubtitle,
      initialDelay: initialDelay,
      directProviderSubUrl: directProviderSubUrl,
      directProviderReferer: directProviderReferer,
    ),
  );
}

class SubtitlesSheet extends StatefulWidget {
  final AppController controller;
  final String showTitle;
  final String searchQuery;
  final String miruroId;
  final int animeIndex;
  final String currentEpisode;
  final SavedSubtitle? initialSubtitle;
  final double initialDelay;
  final String? directProviderSubUrl;
  final String? directProviderReferer;

  const SubtitlesSheet({
    super.key,
    required this.controller,
    required this.showTitle,
    required this.searchQuery,
    required this.miruroId,
    required this.animeIndex,
    required this.currentEpisode,
    this.initialSubtitle,
    this.initialDelay = 0.0,
    this.directProviderSubUrl,
    this.directProviderReferer,
  });

  @override
  State<SubtitlesSheet> createState() => _SubtitlesSheetState();
}

class _SubtitlesSheetState extends State<SubtitlesSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _seasonCtrl;
  late final TextEditingController _epCtrl;

  SavedSubtitle? _activeSub;
  double _subDelay = 0.0;
  double _subtitleSize = 34.0;
  ShowSubPref? _showPref;

  bool _searching = false;
  bool _pullingVtt = false;
  String? _downloadingId;
  String? _errorMsg;
  List<ImdbMatch> _imdbMatches = [];
  String? _selectedImdbId;
  List<SubtitleCandidate> _results = [];

  static const List<double> _delayOptions = [
    -2.0,
    -1.5,
    -1.0,
    -0.5,
    0.0,
    0.5,
    1.0,
    1.5,
    2.0,
  ];

  @override
  void initState() {
    super.initState();
    _showPref = StorageService.instance.getShowSubPref(widget.showTitle);
    final parsed = parseSeasonFromTitle(widget.showTitle);
    _titleCtrl = TextEditingController(text: parsed.baseTitle);
    _seasonCtrl = TextEditingController(
      text: (_showPref?.season ?? parsed.detectedSeason).toString(),
    );
    _epCtrl = TextEditingController(text: widget.currentEpisode);
    _activeSub = widget.initialSubtitle ??
        _showPref?.localEpisodes[widget.currentEpisode];
    _subDelay = _showPref?.subDelay ?? widget.initialDelay;
    _subtitleSize = widget.controller.prefs.subtitleSize;
    _selectedImdbId = _showPref?.imdbId;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runSearch(imdbOverride: _selectedImdbId);
    });
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _seasonCtrl.dispose();
    _epCtrl.dispose();
    super.dispose();
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor:
            isError ? SunoTokens.surfacePlanPremier : SunoTokens.surfaceControl,
      ),
    );
  }

  Future<void> _runSearch({String? imdbOverride}) async {
    final title = _titleCtrl.text.trim();
    final season = int.tryParse(_seasonCtrl.text.trim()) ?? 1;
    final ep =
        (double.tryParse(_epCtrl.text.trim())?.floor()) ?? 1;
    if (title.isEmpty && (imdbOverride == null || imdbOverride.isEmpty)) return;

    setState(() {
      _searching = true;
      _errorMsg = null;
      _results = [];
    });

    try {
      String? typeOverride;
      if (imdbOverride != null) {
        final found = _imdbMatches.cast<ImdbMatch?>().firstWhere(
              (m) => m?.id == imdbOverride,
              orElse: () => null,
            );
        typeOverride = found?.type;
      }

      final res = await SubtitleService.instance.searchOpenSubtitles(
        title: title,
        season: season,
        episode: ep,
        imdbIdOverride: imdbOverride,
        typeOverride: typeOverride,
      );
      if (!mounted) return;
      setState(() {
        _searching = false;
        _imdbMatches = res.imdbMatches;
        _selectedImdbId = res.imdbId;
        _results = res.results;
      });

      if (res.imdbId != null) {
        _showPref = await StorageService.instance.saveShowSubPref(
          widget.showTitle,
          imdbId: res.imdbId,
          imdbTitle: res.imdbTitle,
          type: res.type,
          season: season,
        );
      }
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _errorMsg = err.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _selectCandidate(SubtitleCandidate c) async {
    setState(() => _downloadingId = c.id);
    try {
      final epStr = _epCtrl.text.trim().isNotEmpty
          ? _epCtrl.text.trim()
          : widget.currentEpisode;
      final saved = await SubtitleService.instance.downloadAndSaveOpenSubtitle(
        url: c.url,
        label: c.label,
        forEpisode: epStr,
      );
      if (!mounted) return;
      setState(() {
        _downloadingId = null;
        _activeSub = saved;
      });
      Navigator.of(context).pop(
        SubtitlesSheetResult(
          subtitle: saved,
          subDelay: _subDelay,
          subtitleSize: _subtitleSize,
        ),
      );
    } catch (err) {
      if (!mounted) return;
      setState(() => _downloadingId = null);
      _showSnack(
        'Could not download subtitle: ${err.toString().replaceFirst('Exception: ', '')}',
        isError: true,
      );
    }
  }

  Future<void> _pickLocalFiles() async {
    try {
      final pickedFiles = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['srt', 'vtt', 'ass'],
      );
      if (pickedFiles.isEmpty) return;

      final loaded = <({String name, String content})>[];
      for (final pf in pickedFiles) {
        final bytes = await pf.readAsBytes();
        final content = utf8.decode(bytes, allowMalformed: true);
        if (content.trim().isNotEmpty) {
          loaded.add((name: pf.name, content: content));
        }
      }

      if (loaded.isEmpty) {
        _showSnack('Selected subtitle file was empty.', isError: true);
        return;
      }

      final epStr = _epCtrl.text.trim().isNotEmpty
          ? _epCtrl.text.trim()
          : widget.currentEpisode;
      final res = await SubtitleService.instance.importLocalSubtitles(
        files: loaded,
        showTitle: widget.showTitle,
        currentEpisode: epStr,
      );
      _showPref = StorageService.instance.getShowSubPref(widget.showTitle);

      if (!mounted) return;
      if (res.mappedCount <= 0) {
        _showSnack(
          'Could not detect episode numbers in filenames (e.g. S01E02, Ep 02).',
          isError: true,
        );
        return;
      }

      setState(() {
        if (res.activeForCurrentEp != null) {
          _activeSub = res.activeForCurrentEp;
        }
      });

      if (loaded.length == 1 && res.activeForCurrentEp != null) {
        Navigator.of(context).pop(
          SubtitlesSheetResult(
            subtitle: res.activeForCurrentEp,
            subDelay: _subDelay,
            subtitleSize: _subtitleSize,
          ),
        );
      } else {
        _showSnack(
          'Mapped ${res.mappedCount} episode subtitle(s) automatically for this series!',
        );
      }
    } catch (err) {
      _showSnack(
        'File picker error: ${err.toString().replaceFirst('Exception: ', '')}',
        isError: true,
      );
    }
  }

  Future<void> _pullProviderVtt() async {
    setState(() => _pullingVtt = true);
    try {
      final epStr = _epCtrl.text.trim().isNotEmpty
          ? _epCtrl.text.trim()
          : widget.currentEpisode;
      final text = await MiruroService.instance.downloadProviderSubText(
        query: widget.searchQuery,
        miruroId: widget.miruroId.isNotEmpty ? widget.miruroId : null,
        index: widget.animeIndex,
        episode: epStr,
        directSubUrl:
            epStr == widget.currentEpisode ? widget.directProviderSubUrl : null,
        directReferer:
            epStr == widget.currentEpisode ? widget.directProviderReferer : null,
      );
      if (!mounted) return;
      setState(() => _pullingVtt = false);

      if (text == null || text.isEmpty) {
        _showSnack('No provider .vtt track found for Episode $epStr.',
            isError: true);
        return;
      }

      final info = SubtitleService.extractSrtPreview(text);
      final saved = await StorageService.instance.saveSubtitleFile(
        label: 'Sub track Ep $epStr (.vtt)',
        ext: '.vtt',
        content: text,
        preview: info.preview,
        likelyCC: info.likelyCC,
        forEpisode: epStr,
      );
      if (!mounted) return;
      Navigator.of(context).pop(
        SubtitlesSheetResult(
          subtitle: saved,
          subDelay: _subDelay,
          subtitleSize: _subtitleSize,
        ),
      );
    } catch (err) {
      if (!mounted) return;
      setState(() => _pullingVtt = false);
      _showSnack(
        'Could not pull .vtt track: ${err.toString().replaceFirst('Exception: ', '')}',
        isError: true,
      );
    }
  }

  Future<void> _updateDelay(double next) async {
    setState(() => _subDelay = next);
    _showPref = await StorageService.instance.saveShowSubPref(
      widget.showTitle,
      subDelay: next,
    );
  }

  Future<void> _updateSubtitleSize(double next) async {
    final clamped = next.clamp(20.0, 56.0).toDouble();
    setState(() => _subtitleSize = clamped);
    await widget.controller.updatePrefs(
      widget.controller.prefs.copyWith(subtitleSize: clamped),
    );
  }

  @override
  Widget build(BuildContext context) {
    final localCount = _showPref?.localEpisodes.length ?? 0;
    final viewInsets = MediaQuery.viewInsetsOf(context);

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: DraggableScrollableSheet(
        initialChildSize: 0.86,
        minChildSize: 0.55,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scrollController) {
          return Container(
            decoration: const BoxDecoration(
              color: SunoTokens.canvas,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(SunoTokens.rXxl),
              ),
              border: Border(
                top: BorderSide(color: SunoTokens.hairlineStrong),
              ),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: SunoTokens.hairlineStrong,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Subtitles & Closed Captions',
                              style: SunoTokens.displaySerif(fontSize: 28),
                            ),
                            Text(
                              'Auto English CC for Dub, local season packs, or .vtt track',
                              style: SunoTokens.sans(
                                fontSize: 12.5,
                                color: SunoTokens.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        constraints:
                            const BoxConstraints(minWidth: 48, minHeight: 48),
                        onPressed: () {
                          Navigator.of(context).pop(
                            SubtitlesSheetResult(
                              subtitle: _activeSub,
                              subDelay: _subDelay,
                              subtitleSize: _subtitleSize,
                            ),
                          );
                        },
                        icon: const Icon(
                          Icons.close_rounded,
                          color: SunoTokens.inkSoft,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: SunoTokens.hairlineSoft),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
                    children: [
                      // Auto-CC Toggle Card
                      ListenableBuilder(
                        listenable: widget.controller,
                        builder: (context, _) {
                          final autoOn = widget.controller.prefs.autoSubs;
                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: SunoTokens.surfacePlan,
                              borderRadius:
                                  BorderRadius.circular(SunoTokens.rXl),
                              border: Border.all(color: SunoTokens.hairline),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Auto-attach subtitles every episode',
                                        style: SunoTokens.sans(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w600,
                                          color: SunoTokens.inkBright,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        localCount > 0
                                            ? '$localCount local episode subtitle(s) mapped for this show.'
                                            : (autoOn
                                                ? 'Matches English CC per episode on Dub (falls back to .vtt).'
                                                : 'Off — turn on so you never need to re-attach per episode.'),
                                        style: SunoTokens.sans(
                                          fontSize: 12,
                                          color: localCount > 0
                                              ? SunoTokens.accentGreen
                                              : SunoTokens.inkMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: autoOn,
                                  activeThumbColor: SunoTokens.onPrimary,
                                  activeTrackColor: SunoTokens.primary,
                                  onChanged: (v) {
                                    widget.controller.updatePrefs(
                                      widget.controller.prefs
                                          .copyWith(autoSubs: v),
                                    );
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 12),

                      // Active Subtitle & Sync Offset Bar
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: SunoTokens.surfacePlan,
                          borderRadius: BorderRadius.circular(SunoTokens.rXl),
                          border: Border.all(
                            color: _activeSub != null
                                ? SunoTokens.accentGreen.withValues(alpha: 0.4)
                                : SunoTokens.hairline,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.subtitles_rounded,
                                  size: 18,
                                  color: _activeSub != null
                                      ? SunoTokens.accentGreen
                                      : SunoTokens.inkMuted,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _activeSub != null
                                        ? _activeSub!.label
                                        : 'No manual override selected (using Auto CC)',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: SunoTokens.sans(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: SunoTokens.inkBright,
                                    ),
                                  ),
                                ),
                                if (_activeSub != null)
                                  TextButton(
                                    onPressed: () {
                                      setState(() => _activeSub = null);
                                      Navigator.of(context).pop(
                                        SubtitlesSheetResult(
                                          subtitle: null,
                                          subDelay: _subDelay,
                                          subtitleSize: _subtitleSize,
                                          cleared: true,
                                        ),
                                      );
                                    },
                                    child: Text(
                                      'Clear',
                                      style: SunoTokens.sans(
                                        fontSize: 13,
                                        color: SunoTokens.accentPink,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'Sync offset (saved for series):',
                                  style: SunoTokens.sans(
                                    fontSize: 13,
                                    color: SunoTokens.inkSoft,
                                  ),
                                ),
                                Container(
                                  height: 44,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: SunoTokens.surfaceControl,
                                    borderRadius: BorderRadius.circular(
                                        SunoTokens.rFull),
                                    border: Border.all(
                                        color: SunoTokens.hairlineStrong),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<double>(
                                      value: _delayOptions.contains(_subDelay)
                                          ? _subDelay
                                          : 0.0,
                                      dropdownColor: SunoTokens.surfaceControl,
                                      style: SunoTokens.mono(
                                        fontSize: 12.5,
                                        color: SunoTokens.inkBright,
                                      ),
                                      items: [
                                        for (final d in _delayOptions)
                                          DropdownMenuItem(
                                            value: d,
                                            child: Text(
                                              d == 0
                                                  ? '0.0s (default)'
                                                  : '${d > 0 ? '+' : ''}${d.toStringAsFixed(1)}s',
                                            ),
                                          ),
                                      ],
                                      onChanged: (d) {
                                        if (d != null) _updateDelay(d);
                                      },
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(
                              height: 22,
                              color: SunoTokens.hairlineSoft,
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Subtitle size',
                                    style: SunoTokens.sans(
                                      fontSize: 13,
                                      color: SunoTokens.inkSoft,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: SunoTokens.surfaceControl,
                                    borderRadius:
                                        BorderRadius.circular(SunoTokens.rFull),
                                  ),
                                  child: Text(
                                    '${_subtitleSize.round()} px',
                                    style: SunoTokens.mono(
                                      fontSize: 11.5,
                                      color: SunoTokens.inkBright,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                IconButton(
                                  tooltip: 'Decrease subtitle size',
                                  constraints: const BoxConstraints(
                                    minWidth: 40,
                                    minHeight: 40,
                                  ),
                                  onPressed: _subtitleSize > 20
                                      ? () => _updateSubtitleSize(
                                          _subtitleSize - 2)
                                      : null,
                                  icon: const Icon(
                                    Icons.remove_circle_outline_rounded,
                                    size: 20,
                                    color: SunoTokens.inkBright,
                                  ),
                                ),
                                Expanded(
                                  child: SliderTheme(
                                    data: const SliderThemeData(
                                      activeTrackColor: SunoTokens.primary,
                                      inactiveTrackColor:
                                          SunoTokens.surfaceControl,
                                      thumbColor: SunoTokens.auraPink,
                                      trackHeight: 3,
                                    ),
                                    child: Slider(
                                      value: _subtitleSize,
                                      min: 20,
                                      max: 56,
                                      divisions: 18,
                                      onChanged: (v) =>
                                          setState(() => _subtitleSize = v),
                                      onChangeEnd: _updateSubtitleSize,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Increase subtitle size',
                                  constraints: const BoxConstraints(
                                    minWidth: 40,
                                    minHeight: 40,
                                  ),
                                  onPressed: _subtitleSize < 56
                                      ? () => _updateSubtitleSize(
                                          _subtitleSize + 2)
                                      : null,
                                  icon: const Icon(
                                    Icons.add_circle_outline_rounded,
                                    size: 20,
                                    color: SunoTokens.inkBright,
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xCC000000),
                                borderRadius:
                                    BorderRadius.circular(SunoTokens.rMd),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                'Preview subtitle text size',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: SunoTokens.sans(
                                  fontSize: (_subtitleSize * 0.44).clamp(11, 24),
                                  fontWeight: FontWeight.w600,
                                  color: SunoTokens.surfaceWhite,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Local File / Whole-Season Picker + Pull .vtt Track
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          SunoGhostPill(
                            label: 'Pick .srt / season pack',
                            icon: Icons.folder_open_rounded,
                            compact: true,
                            onPressed: _pickLocalFiles,
                          ),
                          SunoGhostPill(
                            label: _pullingVtt
                                ? 'Pulling .vtt...'
                                : 'Pull episode .vtt track',
                            icon: Icons.closed_caption_off_rounded,
                            compact: true,
                            onPressed: _pullingVtt ? null : _pullProviderVtt,
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // OpenSubtitles Search Controls
                      Text(
                        'Search OpenSubtitles v3 (CC / SDH)',
                        style: SunoTokens.sans(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: SunoTokens.inkBright,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _titleCtrl,
                        style: SunoTokens.sans(
                            fontSize: 14.5, color: SunoTokens.inkBright),
                        decoration: _inputDecoration('Anime title'),
                        onSubmitted: (_) => _runSearch(),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _seasonCtrl,
                              keyboardType: TextInputType.number,
                              style: SunoTokens.mono(
                                  fontSize: 14, color: SunoTokens.inkBright),
                              decoration: _inputDecoration('Season'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _epCtrl,
                              keyboardType: TextInputType.number,
                              style: SunoTokens.mono(
                                  fontSize: 14, color: SunoTokens.inkBright),
                              decoration: _inputDecoration('Episode'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SunoPrimaryPill(
                            label: 'Find',
                            icon: Icons.search_rounded,
                            compact: true,
                            isLoading: _searching,
                            onPressed: () => _runSearch(),
                          ),
                        ],
                      ),

                      if (_imdbMatches.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: SunoTokens.surfacePlan,
                            borderRadius:
                                BorderRadius.circular(SunoTokens.rMd),
                            border: Border.all(color: SunoTokens.hairline),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              value: _imdbMatches
                                      .any((m) => m.id == _selectedImdbId)
                                  ? _selectedImdbId
                                  : _imdbMatches.first.id,
                              dropdownColor: SunoTokens.surfaceControl,
                              style: SunoTokens.sans(
                                fontSize: 13.5,
                                color: SunoTokens.inkBright,
                              ),
                              items: [
                                for (final m in _imdbMatches)
                                  DropdownMenuItem(
                                    value: m.id,
                                    child: Text(
                                      '${m.name}${m.year != null ? ' (${m.year})' : ''} · ${m.type}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (nextId) {
                                if (nextId != null) {
                                  setState(() => _selectedImdbId = nextId);
                                  _runSearch(imdbOverride: nextId);
                                }
                              },
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),

                      if (_searching)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 28),
                          child: Center(
                            child: CircularProgressIndicator(
                              color: SunoTokens.primary,
                            ),
                          ),
                        )
                      else if (_errorMsg != null)
                        Text(
                          _errorMsg!,
                          style: SunoTokens.sans(
                            fontSize: 13.5,
                            color: SunoTokens.accentPink,
                          ),
                        )
                      else if (_results.isEmpty)
                        Text(
                          'No OpenSubtitles tracks matched this season/episode. Try adjusting Season or tap "Pull episode .vtt track" above.',
                          style: SunoTokens.sans(
                            fontSize: 13.5,
                            color: SunoTokens.inkMuted,
                            height: 1.4,
                          ),
                        )
                      else
                        for (final sub in _results) ...[
                          _SubtitleCandidateCard(
                            candidate: sub,
                            isSaving: _downloadingId == sub.id,
                            onUse: () => _selectCandidate(sub),
                          ),
                          const SizedBox(height: 10),
                        ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: SunoTokens.sans(fontSize: 12.5, color: SunoTokens.inkMuted),
      filled: true,
      fillColor: SunoTokens.surfacePlan,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SunoTokens.rMd),
        borderSide: const BorderSide(color: SunoTokens.hairline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(SunoTokens.rMd),
        borderSide: const BorderSide(color: SunoTokens.primary),
      ),
    );
  }
}

class _SubtitleCandidateCard extends StatelessWidget {
  final SubtitleCandidate candidate;
  final bool isSaving;
  final VoidCallback onUse;

  const _SubtitleCandidateCard({
    required this.candidate,
    required this.isSaving,
    required this.onUse,
  });

  @override
  Widget build(BuildContext context) {
    final kb = candidate.sizeBytes > 0
        ? '${(candidate.sizeBytes / 1024).round().clamp(1, 9999)} KB'
        : '';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: SunoTokens.surfacePlan,
        borderRadius: BorderRadius.circular(SunoTokens.rXl),
        border: Border.all(
          color: candidate.likelyCC
              ? SunoTokens.accentGreen.withValues(alpha: 0.35)
              : SunoTokens.hairline,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      candidate.label,
                      style: SunoTokens.sans(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: SunoTokens.inkBright,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: candidate.likelyCC
                            ? SunoTokens.tagGreen
                            : SunoTokens.surfaceControl,
                        borderRadius: BorderRadius.circular(SunoTokens.rSm),
                      ),
                      child: Text(
                        candidate.likelyCC ? 'Likely CC / Dub' : 'English .srt',
                        style: SunoTokens.mono(
                          fontSize: 10.5,
                          color: candidate.likelyCC
                              ? SunoTokens.accentGreen
                              : SunoTokens.inkSoft,
                        ),
                      ),
                    ),
                    if (kb.isNotEmpty)
                      Text(
                        kb,
                        style: SunoTokens.mono(
                          fontSize: 11,
                          color: SunoTokens.inkMuted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SunoPrimaryPill(
                label: 'Use',
                compact: true,
                isLoading: isSaving,
                onPressed: onUse,
              ),
            ],
          ),
          if (candidate.preview.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final line in candidate.preview)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  '“$line”',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SunoTokens.sans(
                    fontSize: 12.5,
                    color: SunoTokens.inkMuted,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
