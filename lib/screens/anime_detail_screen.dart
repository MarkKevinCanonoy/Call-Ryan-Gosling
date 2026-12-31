import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../models/anime_models.dart';
import '../services/miruro_service.dart';
import '../services/storage_service.dart';
import '../state/app_controller.dart';
import '../theme/suno_theme.dart';
import '../widgets/suno_widgets.dart';
import 'discover_screen.dart';
import 'subtitles_sheet.dart';

class AnimeDetailScreen extends StatefulWidget {
  final AppController controller;
  final AnimeDetailTarget target;
  final Future<void> Function(PlaybackRequest request, {bool force})
      onPlayRequest;
  final VoidCallback? onResumeMiniPlayer;

  const AnimeDetailScreen({
    super.key,
    required this.controller,
    required this.target,
    required this.onPlayRequest,
    this.onResumeMiniPlayer,
  });

  @override
  State<AnimeDetailScreen> createState() => _AnimeDetailScreenState();
}

class _AnimeDetailScreenState extends State<AnimeDetailScreen> {
  static const int _rangeSize = 50;

  late String _mode;
  late String _quality;

  bool _loadingEps = true;
  String? _errorMsg;
  List<String> _episodes = [];
  int _rangeIndex = 0;

  SavedSubtitle? _manualSubtitle;
  double _subDelay = 0.0;
  bool _synopsisExpanded = false;

  @override
  void initState() {
    super.initState();
    _mode = widget.controller.searchMode;
    _quality = widget.controller.prefs.quality;
    final showPref =
        StorageService.instance.getShowSubPref(widget.target.title);
    _subDelay = showPref?.subDelay ?? 0.0;

    if (widget.target.prefetchedEpisodes != null &&
        widget.target.prefetchedEpisodes!.isNotEmpty) {
      _episodes = List<String>.from(widget.target.prefetchedEpisodes!);
      _loadingEps = false;
      _syncInitialRange();
    } else {
      _fetchEpisodes();
    }
  }

  void _syncInitialRange() {
    final nextEp = widget.target.nextEp;
    if (nextEp != null) {
      final idx = _episodes.indexOf(nextEp);
      if (idx >= 0) _rangeIndex = idx ~/ _rangeSize;
    }
  }

  Future<void> _fetchEpisodes({bool bypassCache = false}) async {
    setState(() {
      _loadingEps = true;
      _errorMsg = null;
    });
    try {
      final eps = await MiruroService.instance.fetchEpisodes(
        query: widget.target.query,
        miruroId:
            widget.target.miruroId.isNotEmpty ? widget.target.miruroId : null,
        index: widget.target.index,
        bypassCache: bypassCache,
      );
      if (!mounted) return;
      setState(() {
        _episodes = eps;
        _loadingEps = false;
        _syncInitialRange();
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _loadingEps = false;
        _errorMsg = err.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  PlaybackRequest _buildRequest(String episode, {String? overrideMode}) {
    return PlaybackRequest(
      query: widget.target.query,
      title: widget.target.title,
      miruroId: widget.target.miruroId,
      anilistId: widget.target.anilistId,
      index: widget.target.index,
      episode: episode,
      mode: overrideMode ?? _mode,
      quality: _quality,
      meta: widget.target.meta,
      knownEpisodes: _episodes.isNotEmpty ? _episodes : null,
      manualSubtitle: _manualSubtitle,
      manualSubDelay: _subDelay,
    );
  }

  Future<void> _triggerEpisode(
    String ep, {
    String? overrideMode,
    bool force = false,
  }) async {
    await widget.onPlayRequest(
      _buildRequest(ep, overrideMode: overrideMode),
      force: force,
    );
  }

  Future<void> _showJumpDialog() async {
    final ctrl = TextEditingController();
    final chosen = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: SunoTokens.surfacePlan,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SunoTokens.rXxl),
          side: const BorderSide(color: SunoTokens.hairlineStrong),
        ),
        title: Text(
          'Jump to episode',
          style: SunoTokens.displaySerif(fontSize: 26),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.go,
          onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
          style: SunoTokens.mono(fontSize: 16, color: SunoTokens.inkBright),
          decoration: InputDecoration(
            hintText: _episodes.isNotEmpty
                ? '${_episodes.first} – ${_episodes.last}'
                : 'Episode number',
            hintStyle:
                SunoTokens.mono(fontSize: 14, color: SunoTokens.inkMuted),
            filled: true,
            fillColor: SunoTokens.canvas,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(SunoTokens.rMd),
              borderSide: const BorderSide(color: SunoTokens.hairlineStrong),
            ),
          ),
        ),
        actions: [
          SunoGhostPill(
            label: 'Cancel',
            compact: true,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          SunoPrimaryPill(
            label: 'Play',
            compact: true,
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (chosen == null || chosen.isEmpty || !mounted) return;
    if (!RegExp(r'^\d+(?:\.\d+)?$').hasMatch(chosen) ||
        (double.tryParse(chosen) ?? 0) <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid episode number.')),
      );
      return;
    }
    if (_episodes.isNotEmpty && !_episodes.contains(chosen)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Episode $chosen isn\'t listed (${_episodes.first}–${_episodes.last}).',
          ),
        ),
      );
      return;
    }
    await _triggerEpisode(chosen);
  }

  Future<void> _openSubtitlesModal() async {
    final targetEp =
        widget.target.nextEp ?? widget.target.lastWatchedEp ?? '1';
    final res = await showSubtitlesSheet(
      context,
      controller: widget.controller,
      showTitle: widget.target.title,
      searchQuery: widget.target.query,
      miruroId: widget.target.miruroId,
      animeIndex: widget.target.index,
      currentEpisode: targetEp,
      activeSubtitle: _manualSubtitle,
      initialDelay: _subDelay,
    );
    if (res != null && mounted) {
      setState(() {
        _subDelay = res.subDelay;
        if (res.cleared) {
          _manualSubtitle = null;
        } else if (res.subtitle != null) {
          _manualSubtitle = res.subtitle;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.target.meta;
    final accent = SunoTokens.parseHexColor(m?.accentColor);
    final banner = m?.banner ?? m?.cover;
    final cover = m?.cover;
    final quickEp = widget.target.nextEp ??
        (_episodes.isNotEmpty ? _episodes.first : '1');
    final sidePad = MediaQuery.sizeOf(context).width >= 600 ? 24.0 : 16.0;

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final sess = widget.controller.activeSession;
        final localSubCount = StorageService.instance
                .getShowSubPref(widget.target.title)
                ?.localEpisodes
                .length ??
            0;
        final autoCcOn = widget.controller.prefs.autoSubs;
        final subsLabel = _manualSubtitle != null
            ? 'Sub attached'
            : (localSubCount > 0
                ? 'Local ($localSubCount)'
                : (autoCcOn ? 'Auto CC' : 'Subtitles'));
        final showSubsDot =
            _manualSubtitle != null || localSubCount > 0 || autoCcOn;

        final metaParts = <String>[
          if (m?.year != null) '${m!.year}',
          if (m?.format != null) m!.format!,
        ];
        final miniSession = widget.controller.miniPlayerSession;

        return Scaffold(
          backgroundColor: SunoTokens.canvas,
          body: Stack(
            children: [
              CustomScrollView(
            slivers: [
              // 1. Full-bleed edge-to-edge backdrop header
              SliverToBoxAdapter(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: banner != null && banner.isNotEmpty
                          ? ImageFiltered(
                              imageFilter:
                                  ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                              child: CachedNetworkImage(
                                imageUrl: banner,
                                fit: BoxFit.cover,
                                errorWidget: (_, _, _) => Container(
                                  color: accent.withValues(alpha: 0.16),
                                ),
                              ),
                            )
                          : Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    accent.withValues(alpha: 0.28),
                                    SunoTokens.canvas,
                                  ],
                                ),
                              ),
                            ),
                    ),
                    const Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [0.0, 0.35, 1.0],
                            colors: [
                              Color(0x88101012),
                              Color(0xBB101012),
                              SunoTokens.canvas,
                            ],
                          ),
                        ),
                      ),
                    ),
                    SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(sidePad, 8, sidePad, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Back button
                            SunoGlassIconButton(
                              icon: Icons.arrow_back_rounded,
                              tooltip: 'Back',
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                            const SizedBox(height: 18),

                            // Poster + Title + Meta
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                ClipRRect(
                                  borderRadius:
                                      BorderRadius.circular(SunoTokens.rMd),
                                  child: Container(
                                    width: 96,
                                    height: 136,
                                    color: SunoTokens.surface,
                                    child: cover != null && cover.isNotEmpty
                                        ? CachedNetworkImage(
                                            imageUrl: cover,
                                            fit: BoxFit.cover,
                                            errorWidget: (_, _, _) => Icon(
                                              Icons.movie_filter_rounded,
                                              color: accent,
                                            ),
                                          )
                                        : Icon(
                                            Icons.movie_filter_rounded,
                                            color: accent,
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (metaParts.isNotEmpty) ...[
                                        Text(
                                          metaParts.join(' · '),
                                          style: SunoTokens.mono(
                                            fontSize: 11.5,
                                            color: SunoTokens.inkSoft,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                      ],
                                      Text(
                                        widget.target.title,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: SunoTokens.displaySerif(
                                            fontSize: 30),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 2. Primary Action, Single-Row Controls, Synopsis & Episodes
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  sidePad,
                  18,
                  sidePad,
                  miniSession != null ? 104 : 40,
                ),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    // Full-width Ivory Primary Play / Resume CTA
                    SizedBox(
                      width: double.infinity,
                      child: SunoPrimaryPill(
                        label: widget.target.nextEp != null
                            ? 'Resume Ep ${widget.target.nextEp}'
                            : 'Play Episode $quickEp',
                        icon: Icons.play_arrow_rounded,
                        isLoading: widget.controller
                            .isSameRequestResolving(_buildRequest(quickEp)),
                        onPressed: () => _triggerEpisode(quickEp),
                      ),
                    ),

                    if (sess != null &&
                        (sess.status == 'resolving' ||
                            sess.status == 'error')) ...[
                      const SizedBox(height: 12),
                      ActiveSessionBanner(
                        session: sess,
                        onCancelOrDismiss:
                            widget.controller.dismissSessionBanner,
                        onPlayInSub: sess.suggestSub
                            ? () {
                                setState(() => _mode = 'sub');
                                _triggerEpisode(
                                  sess.request.episode,
                                  overrideMode: 'sub',
                                  force: true,
                                );
                              }
                            : null,
                        onRetry: () => _triggerEpisode(
                          sess.request.episode,
                          force: true,
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),

                    // Clean Single-Row Horizontal Control Strip (zero wrapping!)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          SunoModeToggle(
                            mode: _mode,
                            compact: true,
                            onChanged: (m) => setState(() => _mode = m),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            height: 44,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: SunoTokens.surfaceControl,
                              borderRadius:
                                  BorderRadius.circular(SunoTokens.rFull),
                              border:
                                  Border.all(color: SunoTokens.hairlineSoft),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: _quality,
                                dropdownColor: SunoTokens.surfaceControl,
                                style: SunoTokens.mono(
                                  fontSize: 12,
                                  color: SunoTokens.inkBright,
                                ),
                                items: [
                                  for (final q in AppPrefs.validQualities)
                                    DropdownMenuItem(value: q, child: Text(q)),
                                ],
                                onChanged: (q) {
                                  if (q != null) {
                                    setState(() => _quality = q);
                                    widget.controller.updatePrefs(
                                      widget.controller.prefs
                                          .copyWith(quality: q),
                                    );
                                  }
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _ControlActionPill(
                            label: subsLabel,
                            icon: Icons.closed_caption_rounded,
                            showGreenDot: showSubsDot,
                            onTap: _openSubtitlesModal,
                          ),
                          const SizedBox(width: 8),
                          _ControlActionPill(
                            label: 'Jump',
                            icon: Icons.tag_rounded,
                            onTap: _showJumpDialog,
                          ),
                        ],
                      ),
                    ),

                    // Collapsible Synopsis
                    if (m?.synopsis != null && m!.synopsis!.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      GestureDetector(
                        onTap: () => setState(
                            () => _synopsisExpanded = !_synopsisExpanded),
                        child: Text(
                          m.synopsis!,
                          maxLines: _synopsisExpanded ? 14 : 3,
                          overflow: TextOverflow.ellipsis,
                          style: SunoTokens.sans(
                            fontSize: 13.5,
                            color: SunoTokens.inkSoft,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 24),

                    // Episodes Section Header
                    Row(
                      children: [
                        Text(
                          'Episodes',
                          style: SunoTokens.displaySerif(fontSize: 26),
                        ),
                        const SizedBox(width: 10),
                        if (!_loadingEps && _episodes.isNotEmpty)
                          Text(
                            '${_episodes.length}',
                            style: SunoTokens.mono(
                              fontSize: 13,
                              color: SunoTokens.inkMuted,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    if (_loadingEps)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 36),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: SunoTokens.primary,
                          ),
                        ),
                      )
                    else if (_errorMsg != null)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: SunoTokens.surfacePlanPremier,
                          borderRadius: BorderRadius.circular(SunoTokens.rXl),
                          border: Border.all(
                            color: SunoTokens.accentPink.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _errorMsg!,
                                style: SunoTokens.sans(
                                  fontSize: 13.5,
                                  color: SunoTokens.inkBright,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            SunoGhostPill(
                              label: 'Retry',
                              compact: true,
                              onPressed: () =>
                                  _fetchEpisodes(bypassCache: true),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      if (_episodes.length > _rangeSize) ...[
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (var i = 0;
                                  i < (_episodes.length / _rangeSize).ceil();
                                  i++) ...[
                                _RangeTabChip(
                                  label:
                                      '${_episodes[i * _rangeSize]}–${_episodes[((i + 1) * _rangeSize - 1).clamp(0, _episodes.length - 1)]}',
                                  selected: i == _rangeIndex,
                                  onTap: () => setState(() => _rangeIndex = i),
                                ),
                                const SizedBox(width: 8),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      _buildEpisodesGrid(sess),
                    ],
                  ]),
                ),
              ),
            ],
          ),
              if (miniSession != null && widget.onResumeMiniPlayer != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: FloatingMiniPlayerPill(
                          session: miniSession,
                          onResume: widget.onResumeMiniPlayer!,
                          onClose: () => widget.controller.closeMiniPlayer(),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEpisodesGrid(ActivePlaybackSession? sess) {
    final start = _rangeIndex * _rangeSize;
    final end = (start + _rangeSize).clamp(0, _episodes.length);
    final slice = _episodes.sublist(start, end);

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = (constraints.maxWidth / 66).floor().clamp(4, 8);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: slice.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            mainAxisExtent: 48,
          ),
          itemBuilder: (context, idx) {
            final ep = slice[idx];
            final isLast = widget.target.lastWatchedEp == ep;
            final isNext = widget.target.nextEp == ep;
            final isFetching = sess?.status == 'resolving' &&
                sess?.request.query.toLowerCase() ==
                    widget.target.query.toLowerCase() &&
                sess?.request.episode == ep;

            Color bg = SunoTokens.surfacePlan;
            Color fg = SunoTokens.inkBright;
            Color? border;
            if (isFetching) {
              bg = SunoTokens.auraPink.withValues(alpha: 0.25);
              border = SunoTokens.auraPink;
            } else if (isNext) {
              bg = SunoTokens.primary;
              fg = SunoTokens.onPrimary;
            } else if (isLast) {
              bg = SunoTokens.tagGreen;
              fg = SunoTokens.accentGreen;
              border = SunoTokens.accentGreen.withValues(alpha: 0.4);
            }

            return Semantics(
              button: true,
              label: 'Play episode $ep',
              child: Material(
                color: bg,
                borderRadius: BorderRadius.circular(SunoTokens.rMd),
                child: InkWell(
                  onTap: () => _triggerEpisode(ep),
                  borderRadius: BorderRadius.circular(SunoTokens.rMd),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: border != null
                        ? BoxDecoration(
                            borderRadius:
                                BorderRadius.circular(SunoTokens.rMd),
                            border: Border.all(color: border),
                          )
                        : null,
                    child: isFetching
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: SunoTokens.inkBright,
                            ),
                          )
                        : Text(
                            ep,
                            style: SunoTokens.mono(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: fg,
                            ),
                          ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _ControlActionPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool showGreenDot;
  final VoidCallback onTap;

  const _ControlActionPill({
    required this.label,
    required this.icon,
    this.showGreenDot = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: SunoTokens.surfaceControl,
      borderRadius: BorderRadius.circular(SunoTokens.rFull),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SunoTokens.rFull),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SunoTokens.rFull),
            border: Border.all(color: SunoTokens.hairlineSoft),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: SunoTokens.inkBright),
              const SizedBox(width: 6),
              Text(
                label,
                style: SunoTokens.sans(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: SunoTokens.inkBright,
                ),
              ),
              if (showGreenDot) ...[
                const SizedBox(width: 6),
                Container(
                  width: 6.5,
                  height: 6.5,
                  decoration: const BoxDecoration(
                    color: SunoTokens.accentGreen,
                    shape: BoxShape.circle,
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

class _RangeTabChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _RangeTabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? SunoTokens.primary : SunoTokens.surfacePlan,
      borderRadius: BorderRadius.circular(SunoTokens.rFull),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SunoTokens.rFull),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          child: Text(
            label,
            style: SunoTokens.mono(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected ? SunoTokens.onPrimary : SunoTokens.inkSoft,
            ),
          ),
        ),
      ),
    );
  }
}
