import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../models/anime_models.dart';
import '../state/app_controller.dart';
import '../theme/suno_theme.dart';
import '../widgets/suno_widgets.dart';
import 'discover_screen.dart';

class HistoryScreen extends StatelessWidget {
  final AppController controller;
  final void Function(AnimeDetailTarget target) onOpenAnime;
  final void Function(PlaybackRequest request) onPlayEpisode;

  const HistoryScreen({
    super.key,
    required this.controller,
    required this.onOpenAnime,
    required this.onPlayEpisode,
  });

  Future<void> _confirmClear(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: SunoTokens.surfacePlan,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(SunoTokens.rXxl),
          side: const BorderSide(color: SunoTokens.hairlineStrong),
        ),
        title: Text(
          'Clear watch log?',
          style: SunoTokens.displaySerif(fontSize: 28),
        ),
        content: Text(
          'This removes all locally saved watch progress on this device.',
          style: SunoTokens.sans(fontSize: 14, color: SunoTokens.inkSoft),
        ),
        actions: [
          SunoGhostPill(
            label: 'Cancel',
            compact: true,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          SunoGhostPill(
            label: 'Clear log',
            compact: true,
            danger: true,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (ok == true) {
      await controller.clearWatchHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final entries = controller.history;
        final width = MediaQuery.sizeOf(context).width;
        final pad = width >= 600 ? 24.0 : 16.0;

        return SafeArea(
          bottom: false,
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, 14, pad, 120),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Watch log',
                                style: SunoTokens.displaySerif(fontSize: 34),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Tap any series for episodes, or hit play to continue.',
                                style: SunoTokens.sans(
                                  fontSize: 13.5,
                                  color: SunoTokens.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (entries.isNotEmpty)
                          TextButton(
                            onPressed: () => _confirmClear(context),
                            style: TextButton.styleFrom(
                              foregroundColor: SunoTokens.accentPink,
                              minimumSize: const Size(48, 44),
                            ),
                            child: Text(
                              'Clear',
                              style: SunoTokens.sans(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                color: SunoTokens.accentPink,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (entries.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 28),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Your watch log is empty',
                              style: SunoTokens.sans(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: SunoTokens.inkBright,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Play any episode and your progress will show up here automatically.',
                              style: SunoTokens.sans(
                                fontSize: 14,
                                color: SunoTokens.inkMuted,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 16),
                            SunoPrimaryPill(
                              label: 'Search anime',
                              icon: Icons.search_rounded,
                              compact: true,
                              onPressed: () => controller.setTab(1),
                            ),
                          ],
                        ),
                      )
                    else
                      for (final entry in entries)
                        _FramelessHistoryRow(
                          entry: entry,
                          onOpenEpisodes: () {
                            onOpenAnime(
                              AnimeDetailTarget(
                                query: entry.cleanTitle.isNotEmpty
                                    ? entry.cleanTitle
                                    : entry.title,
                                title: entry.displayTitle,
                                miruroId: entry.miruroId,
                                anilistId: entry.anilistId,
                                index: 1,
                                meta: entry.meta,
                                lastWatchedEp: entry.episode,
                                nextEp: entry.nextEpisode,
                                totalEpisodesHint: entry.totalEpisodesHint,
                              ),
                            );
                          },
                          onPlayNext: () {
                            onPlayEpisode(
                              PlaybackRequest(
                                query: entry.cleanTitle.isNotEmpty
                                    ? entry.cleanTitle
                                    : entry.title,
                                title: entry.displayTitle,
                                miruroId: entry.miruroId,
                                anilistId: entry.anilistId,
                                index: 1,
                                episode: entry.nextEpisode,
                                mode: controller.prefs.mode,
                                quality: controller.prefs.quality,
                                meta: entry.meta,
                              ),
                            );
                          },
                        ),
                  ]),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Clean frameless list row (no heavy card boxes; artwork + typography + 1-tap play circle).
class _FramelessHistoryRow extends StatelessWidget {
  final WatchHistoryEntry entry;
  final VoidCallback onPlayNext;
  final VoidCallback onOpenEpisodes;

  const _FramelessHistoryRow({
    required this.entry,
    required this.onPlayNext,
    required this.onOpenEpisodes,
  });

  @override
  Widget build(BuildContext context) {
    final cover = entry.meta?.cover;
    final accent = SunoTokens.parseHexColor(entry.meta?.accentColor);

    return InkWell(
      onTap: onOpenEpisodes,
      borderRadius: BorderRadius.circular(SunoTokens.rMd),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: SunoTokens.hairlineSoft),
          ),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(SunoTokens.rMd),
              child: Container(
                width: 56,
                height: 78,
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
                    : Icon(Icons.movie_filter_rounded, color: accent),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.displayTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: SunoTokens.sans(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: SunoTokens.inkBright,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Watched Ep ${entry.episode} · Next Ep ${entry.nextEpisode}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SunoTokens.mono(
                      fontSize: 11.5,
                      color: SunoTokens.inkMuted,
                    ),
                  ),
                  if (entry.progressFraction > 0) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: entry.progressFraction,
                        minHeight: 3,
                        backgroundColor: SunoTokens.surface,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          SunoTokens.accentGreen,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Semantics(
              button: true,
              label: 'Play episode ${entry.nextEpisode}',
              child: Material(
                color: SunoTokens.primary,
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: onPlayNext,
                  customBorder: const CircleBorder(),
                  child: const SizedBox(
                    width: 48,
                    height: 48,
                    child: Icon(
                      Icons.play_arrow_rounded,
                      size: 24,
                      color: SunoTokens.onPrimary,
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
