import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../models/anime_models.dart';
import '../services/anilist_service.dart';
import '../state/app_controller.dart';
import '../theme/suno_theme.dart';
import '../widgets/suno_widgets.dart';

class AnimeDetailTarget {
  final String query;
  final String title;
  final String miruroId;
  final String anilistId;
  final int index;
  final AniListMeta? meta;
  final String? lastWatchedEp;
  final String? nextEp;
  final int? totalEpisodesHint;
  final List<String>? prefetchedEpisodes;

  const AnimeDetailTarget({
    required this.query,
    required this.title,
    this.miruroId = '',
    this.anilistId = '',
    this.index = 1,
    this.meta,
    this.lastWatchedEp,
    this.nextEp,
    this.totalEpisodesHint,
    this.prefetchedEpisodes,
  });
}

class DiscoverScreen extends StatelessWidget {
  final AppController controller;
  final void Function(AnimeDetailTarget target) onOpenAnime;
  final void Function(PlaybackRequest request) onPlayEpisode;
  final void Function(String? initialQuery) onOpenSearch;
  final void Function(MoodPreset mood) onBrowseMood;

  const DiscoverScreen({
    super.key,
    required this.controller,
    required this.onOpenAnime,
    required this.onPlayEpisode,
    required this.onOpenSearch,
    required this.onBrowseMood,
  });

  static IconData _iconForMood(String id) {
    switch (id) {
      case 'trending':
        return Icons.bolt_rounded;
      case 'shonen':
        return Icons.auto_awesome_rounded;
      case 'dark_fantasy':
        return Icons.shield_outlined;
      case 'sci_fi':
        return Icons.memory_rounded;
      case 'isekai':
        return Icons.public_rounded;
      default:
        return Icons.local_fire_department_rounded;
    }
  }

  static const List<({String title, String tag, Color accent})> _starterPicks =
      [
    (title: 'Solo Leveling', tag: 'Action · Fantasy', accent: SunoTokens.auraPink),
    (title: 'Jujutsu Kaisen', tag: 'Supernatural', accent: SunoTokens.accentPink),
    (title: 'Attack on Titan', tag: 'Dark Fantasy', accent: SunoTokens.auraOrange),
    (title: 'Demon Slayer', tag: 'Historical · Action', accent: SunoTokens.accentGreen),
    (title: 'Cyberpunk Edgerunners', tag: 'Sci-Fi · Noir', accent: SunoTokens.premierPink),
    (title: 'Hunter x Hunter', tag: 'Adventure', accent: SunoTokens.auraPink),
  ];

  AnimeDetailTarget _targetFromHistory(WatchHistoryEntry entry) {
    return AnimeDetailTarget(
      query: entry.cleanTitle.isNotEmpty ? entry.cleanTitle : entry.title,
      title: entry.displayTitle,
      miruroId: entry.miruroId,
      anilistId: entry.anilistId,
      index: 1,
      meta: entry.meta,
      lastWatchedEp: entry.episode,
      nextEp: entry.nextEpisode,
      totalEpisodesHint: entry.totalEpisodesHint,
    );
  }

  void _handleSurpriseMe() {
    final rng = math.Random();
    final hist = controller.history;
    if (hist.isNotEmpty && rng.nextDouble() < 0.45) {
      onOpenAnime(_targetFromHistory(hist[rng.nextInt(hist.length)]));
      return;
    }
    final picks = AppController.curatedPicks;
    onOpenSearch(picks[rng.nextInt(picks.length)]);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final history = controller.history;
        final width = MediaQuery.sizeOf(context).width;
        final sidePad = width >= 600 ? 24.0 : 16.0;

        return CustomScrollView(
          slivers: [
            // 1. Edge-to-Edge Full-Bleed Hero (bleeds behind status bar / punch-hole cleanly)
            SliverToBoxAdapter(
              child: history.isNotEmpty
                  ? _buildHistorySpotlightHero(context, history, sidePad)
                  : _buildWelcomeAuraHero(context, sidePad),
            ),

            // 2. Continue Watching Horizontal Swipe Rail
            if (history.isNotEmpty) ...[
              SliverPadding(
                padding: EdgeInsets.fromLTRB(sidePad, 28, sidePad, 12),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          'Continue watching',
                          style: SunoTokens.displaySerif(fontSize: 28),
                        ),
                      ),
                      TextButton(
                        onPressed: () => controller.setTab(2),
                        style: TextButton.styleFrom(
                          foregroundColor: SunoTokens.inkSoft,
                          minimumSize: const Size(48, 44),
                        ),
                        child: Text(
                          'See all',
                          style: SunoTokens.sans(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: SunoTokens.inkSoft,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: _ContinueWatchingCarousel(
                  entries: history.take(10).toList(),
                  sidePad: sidePad,
                  onTapEntry: (e) => onOpenAnime(_targetFromHistory(e)),
                ),
              ),
            ],

            // 3. Explore by Mood Strip
            SliverPadding(
              padding: EdgeInsets.fromLTRB(sidePad, 28, sidePad, 12),
              sliver: SliverToBoxAdapter(
                child: Text(
                  'Explore by mood',
                  style: SunoTokens.displaySerif(fontSize: 28),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: sidePad),
                child: Row(
                  children: [
                    for (final mood in MoodPreset.all) ...[
                      _MoodPill(
                        label: mood.label,
                        icon: _iconForMood(mood.id),
                        onTap: () => onBrowseMood(mood),
                      ),
                      const SizedBox(width: 8),
                    ],
                    _MoodPill(
                      label: 'Surprise me',
                      icon: Icons.shuffle_rounded,
                      accented: true,
                      onTap: _handleSurpriseMe,
                    ),
                  ],
                ),
              ),
            ),

            // 4. Quick Picks Horizontal Rail (always lush, never cramped)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(sidePad, 28, sidePad, 12),
              sliver: SliverToBoxAdapter(
                child: Text(
                  'Jump right in',
                  style: SunoTokens.displaySerif(fontSize: 28),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 118,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: sidePad),
                  itemCount: _starterPicks.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, idx) {
                    final pick = _starterPicks[idx];
                    return _QuickPickTile(
                      title: pick.title,
                      tag: pick.tag,
                      accent: pick.accent,
                      onTap: () => onOpenSearch(pick.title),
                    );
                  },
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 112)),
          ],
        );
      },
    );
  }

  Widget _buildFloatingHeader(double sidePad) {
    return Padding(
      padding: EdgeInsets.fromLTRB(sidePad, 8, sidePad, 0),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Image.asset(
              'assets/icon/ttsahur.jpg',
              width: 32,
              height: 32,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                width: 30,
                height: 30,
                color: SunoTokens.surfaceControl,
                child: const Icon(
                  Icons.play_arrow_rounded,
                  size: 18,
                  color: SunoTokens.primary,
                ),
              ),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              'ani-ui',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SunoTokens.sans(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: SunoTokens.inkBright,
                letterSpacing: -0.35,
              ),
            ),
          ),
          SunoGlassIconButton(
            icon: Icons.search_rounded,
            tooltip: 'Search anime',
            onPressed: () => onOpenSearch(null),
          ),
        ],
      ),
    );
  }

  Widget _buildHistorySpotlightHero(
    BuildContext context,
    List<WatchHistoryEntry> history,
    double sidePad,
  ) {
    final withArt = history
        .where((h) => h.meta?.cover != null || h.meta?.banner != null)
        .toList();
    final pool = withArt.isNotEmpty ? withArt : history;
    final item = pool[controller.spotlightIndex % pool.length];
    final m = item.meta;
    final bgUrl = m?.cover ?? m?.banner;
    final accent = SunoTokens.parseHexColor(m?.accentColor);

    final req = PlaybackRequest(
      query: item.cleanTitle.isNotEmpty ? item.cleanTitle : item.title,
      title: item.displayTitle,
      miruroId: item.miruroId,
      anilistId: item.anilistId,
      index: 1,
      episode: item.nextEpisode,
      mode: controller.prefs.mode,
      quality: controller.prefs.quality,
      meta: item.meta,
    );
    final isFetchingThis = controller.isSameRequestResolving(req);

    final metaParts = <String>[
      if (m?.year != null) '${m!.year}',
      if (item.totalEpisodes != null)
        'Ep ${item.episode} of ${item.totalEpisodes}'
      else
        'Watched Ep ${item.episode}',
    ];

    return SizedBox(
      width: double.infinity,
      child: Stack(
        children: [
          // Full-bleed background artwork (no outer box borders!)
          Positioned.fill(
            child: bgUrl != null && bgUrl.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: bgUrl,
                    fit: BoxFit.cover,
                    alignment: Alignment.topCenter,
                    errorWidget: (_, _, _) => Container(
                      color: accent.withValues(alpha: 0.16),
                    ),
                  )
                : Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          accent.withValues(alpha: 0.34),
                          SunoTokens.canvas,
                        ],
                      ),
                    ),
                  ),
          ),

          // Cinema vignette melting artwork smoothly into #101012 canvas
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.0, 0.25, 0.65, 1.0],
                  colors: [
                    Color(0x99101012),
                    Color(0x33101012),
                    Color(0xCC101012),
                    SunoTokens.canvas,
                  ],
                ),
              ),
            ),
          ),

          SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildFloatingHeader(sidePad),
                const SizedBox(height: 110),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: sidePad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Minimal Next Up Tag
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.26),
                          borderRadius: BorderRadius.circular(SunoTokens.rFull),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          'NEXT UP · EP ${item.nextEpisode}',
                          style: SunoTokens.mono(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: SunoTokens.inkBright,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        item.displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: SunoTokens.displaySerif(fontSize: 38),
                      ),
                      if (metaParts.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          metaParts.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SunoTokens.mono(
                            fontSize: 12,
                            color: SunoTokens.inkSoft,
                          ),
                        ),
                      ],
                      if (item.progressFraction > 0) ...[
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: item.progressFraction,
                            minHeight: 3.5,
                            backgroundColor: const Color(0x33FFFFFF),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              SunoTokens.accentGreen,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: SunoPrimaryPill(
                              label: isFetchingThis
                                  ? 'Fetching Ep ${item.nextEpisode}...'
                                  : 'Resume Ep ${item.nextEpisode}',
                              icon: Icons.play_arrow_rounded,
                              isLoading: isFetchingThis,
                              onPressed: () => onPlayEpisode(req),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SunoGlassIconButton(
                            icon: Icons.list_rounded,
                            tooltip: 'All episodes',
                            onPressed: () =>
                                onOpenAnime(_targetFromHistory(item)),
                          ),
                          if (pool.length > 1) ...[
                            const SizedBox(width: 8),
                            SunoGlassIconButton(
                              icon: Icons.shuffle_rounded,
                              tooltip: 'Shuffle spotlight',
                              onPressed: controller.shuffleSpotlight,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWelcomeAuraHero(BuildContext context, double sidePad) {
    final screenW = MediaQuery.sizeOf(context).width;
    return SunoAuraBackdrop(
      borderRadius: 0,
      showBorder: false,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildFloatingHeader(sidePad),
            Padding(
              padding: EdgeInsets.fromLTRB(sidePad, 34, sidePad, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cue your next episode',
                    style: SunoTokens.displaySerif(
                      fontSize: screenW < 360 ? 36 : 42,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Ad-free anime cinema with Dub, Sub, and automatic English CC.',
                    style: SunoTokens.sans(
                      fontSize: 14.5,
                      color: SunoTokens.inkSoft,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: SunoPrimaryPill(
                          label: 'Search anime',
                          icon: Icons.search_rounded,
                          onPressed: () => onOpenSearch(null),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SunoGlassIconButton(
                        icon: Icons.shuffle_rounded,
                        tooltip: 'Surprise me',
                        onPressed: _handleSurpriseMe,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContinueWatchingCarousel extends StatelessWidget {
  final List<WatchHistoryEntry> entries;
  final double sidePad;
  final void Function(WatchHistoryEntry entry) onTapEntry;

  const _ContinueWatchingCarousel({
    required this.entries,
    required this.sidePad,
    required this.onTapEntry,
  });

  @override
  Widget build(BuildContext context) {
    final textScale =
        MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.4);
    const cardW = 136.0;
    final cardH = (cardW * (311.0 / 228.0)) + (66.0 * textScale);

    return SizedBox(
      height: cardH,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: sidePad),
        itemCount: entries.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, idx) {
          final item = entries[idx];
          final total = item.totalEpisodes;
          final sub = total != null
              ? 'Ep ${item.episode} of $total'
              : 'Ep ${item.episode}';
          return SizedBox(
            width: cardW,
            child: AnimePosterCard(
              title: item.displayTitle,
              subtitle: sub,
              meta: item.meta,
              leftBadgeText: 'Ep ${item.episode}',
              leftBadgeGreen: true,
              progressFraction: item.progressFraction,
              onTap: () => onTapEntry(item),
            ),
          );
        },
      ),
    );
  }
}

class _MoodPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool accented;
  final VoidCallback onTap;

  const _MoodPill({
    required this.label,
    required this.icon,
    this.accented = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: accented
          ? SunoTokens.tagPink.withValues(alpha: 0.72)
          : SunoTokens.surfacePlan,
      borderRadius: BorderRadius.circular(SunoTokens.rFull),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SunoTokens.rFull),
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SunoTokens.rFull),
            border: Border.all(
              color: accented
                  ? SunoTokens.accentPink.withValues(alpha: 0.45)
                  : SunoTokens.hairlineSoft,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: accented ? SunoTokens.premierPink : SunoTokens.inkSoft,
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: SunoTokens.sans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: SunoTokens.inkBright,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickPickTile extends StatelessWidget {
  final String title;
  final String tag;
  final Color accent;
  final VoidCallback onTap;

  const _QuickPickTile({
    required this.title,
    required this.tag,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SunoTokens.rLg),
        child: Container(
          width: 172,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SunoTokens.rLg),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                accent.withValues(alpha: 0.22),
                SunoTokens.surfacePlan,
              ],
            ),
            border: Border.all(color: SunoTokens.hairlineSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                tag,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SunoTokens.mono(
                  fontSize: 10.5,
                  color: SunoTokens.inkSoft,
                ),
              ),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: SunoTokens.sans(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  color: SunoTokens.inkBright,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
