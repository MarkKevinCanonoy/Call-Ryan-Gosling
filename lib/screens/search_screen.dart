import 'package:material_ui/material_ui.dart';

import '../models/anime_models.dart';
import '../services/anilist_service.dart';
import '../state/app_controller.dart';
import '../theme/suno_theme.dart';
import '../widgets/suno_widgets.dart';
import 'discover_screen.dart';

class SearchScreen extends StatefulWidget {
  final AppController controller;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final void Function(AnimeDetailTarget target) onOpenAnime;
  final void Function(MoodPreset mood) onBrowseMood;

  const SearchScreen({
    super.key,
    required this.controller,
    required this.searchController,
    required this.searchFocusNode,
    required this.onOpenAnime,
    required this.onBrowseMood,
  });

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {

  @override
  void initState() {
    super.initState();
    widget.searchController.addListener(_onTextChange);
  }

  @override
  void dispose() {
    widget.searchController.removeListener(_onTextChange);
    super.dispose();
  }

  void _onTextChange() {
    if (mounted) setState(() {});
  }

  void _submit([String? customQuery]) {
    final q = (customQuery ?? widget.searchController.text).trim();
    if (q.isEmpty) {
      widget.searchFocusNode.requestFocus();
      return;
    }
    if (customQuery != null) {
      widget.searchController.text = q;
    }
    FocusScope.of(context).unfocus();
    widget.controller.performSearch(q);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final width = MediaQuery.sizeOf(context).width;
        final pad = width >= 600 ? 24.0 : 16.0;
        final hasActiveQuery = ctrl.isSearching ||
            ctrl.searchError != null ||
            ctrl.searchQuery.isNotEmpty ||
            ctrl.activeMoodLabel != null;

        return SafeArea(
          bottom: false,
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              // Clean single-row search bar + slim scrollable filter strip
              SliverPadding(
                padding: EdgeInsets.fromLTRB(pad, 14, pad, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Search',
                        style: SunoTokens.displaySerif(fontSize: 34),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        height: 52,
                        padding: const EdgeInsets.only(left: 14, right: 6),
                        decoration: BoxDecoration(
                          color: SunoTokens.surfacePlan,
                          borderRadius: BorderRadius.circular(SunoTokens.rFull),
                          border: Border.all(color: SunoTokens.hairlineStrong),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.search_rounded,
                              size: 20,
                              color: SunoTokens.inkMuted,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: widget.searchController,
                                focusNode: widget.searchFocusNode,
                                textInputAction: TextInputAction.search,
                                onSubmitted: _submit,
                                style: SunoTokens.sans(
                                  fontSize: 15.5,
                                  color: SunoTokens.surfaceWhite,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Anime, movies, or arcs',
                                  hintStyle: SunoTokens.sans(
                                    fontSize: 15,
                                    color: SunoTokens.inkMuted,
                                  ),
                                  border: InputBorder.none,
                                  isDense: true,
                                ),
                              ),
                            ),
                            if (widget.searchController.text.isNotEmpty)
                              IconButton(
                                tooltip: 'Clear search',
                                constraints: const BoxConstraints(
                                  minWidth: 44,
                                  minHeight: 44,
                                ),
                                onPressed: () {
                                  widget.searchController.clear();
                                  ctrl.clearSearch();
                                  widget.searchFocusNode.requestFocus();
                                },
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 19,
                                  color: SunoTokens.inkSoft,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Single-row horizontal filter pills (never wraps awkwardly!)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            SunoModeToggle(
                              mode: ctrl.searchMode,
                              compact: true,
                              onChanged: ctrl.setSearchMode,
                            ),
                            const SizedBox(width: 8),
                            _FilterToggleChip(
                              label: 'Auto CC',
                              icon: Icons.closed_caption_rounded,
                              active: ctrl.prefs.autoSubs,
                              onTap: () => ctrl.updatePrefs(
                                ctrl.prefs.copyWith(
                                  autoSubs: !ctrl.prefs.autoSubs,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _CompactQualityPill(
                              value: ctrl.prefs.quality,
                              onChanged: (q) => ctrl.updatePrefs(
                                ctrl.prefs.copyWith(quality: q),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (!hasActiveQuery)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(pad, 24, pad, 120),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      Text(
                        'Browse moods',
                        style: SunoTokens.sans(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: SunoTokens.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final mood in MoodPreset.all)
                            _SuggestionChip(
                              label: mood.label,
                              onTap: () {
                                FocusScope.of(context).unfocus();
                                widget.onBrowseMood(mood);
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 28),
                      Text(
                        'Popular searches',
                        style: SunoTokens.sans(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: SunoTokens.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final title in AppController.curatedPicks)
                        InkWell(
                          onTap: () => _submit(title),
                          borderRadius: BorderRadius.circular(SunoTokens.rMd),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 52),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 4, vertical: 12),
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: SunoTokens.hairlineSoft,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.north_west_rounded,
                                  size: 16,
                                  color: SunoTokens.inkMuted,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    title,
                                    style: SunoTokens.sans(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w500,
                                      color: SunoTokens.inkBright,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ]),
                  ),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(pad, 20, pad, 120),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              ctrl.isSearching
                                  ? (ctrl.activeMoodLabel != null
                                      ? 'Loading ${ctrl.activeMoodLabel}...'
                                      : 'Searching ${ctrl.searchMode.toUpperCase()}...')
                                  : (ctrl.searchError != null
                                      ? 'Search failed'
                                      : (ctrl.activeMoodLabel != null
                                          ? '${ctrl.searchResults.length} ${ctrl.activeMoodLabel} anime · ${ctrl.searchMode.toUpperCase()}'
                                          : '${ctrl.searchResults.length} results · ${ctrl.searchMode.toUpperCase()}')),
                              style: SunoTokens.mono(
                                fontSize: 12,
                                color: SunoTokens.inkMuted,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              widget.searchController.clear();
                              ctrl.clearSearch();
                            },
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 40),
                            ),
                            child: Text(
                              'Clear',
                              style: SunoTokens.sans(
                                fontSize: 13,
                                color: SunoTokens.inkSoft,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (ctrl.isSearching)
                        const PosterSkeletonGrid(count: 6)
                      else if (ctrl.searchError != null)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: SunoTokens.surfacePlanPremier,
                            borderRadius: BorderRadius.circular(SunoTokens.rXl),
                            border: Border.all(
                              color:
                                  SunoTokens.accentPink.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  ctrl.searchError!,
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
                                    ctrl.performSearch(ctrl.searchQuery),
                              ),
                            ],
                          ),
                        )
                      else if (ctrl.searchResults.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 28),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'No titles matched “${ctrl.searchQuery}”',
                                style: SunoTokens.sans(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                  color: SunoTokens.inkBright,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Try a shorter title, romaji spelling, or flip between Dub and Sub.',
                                style: SunoTokens.sans(
                                  fontSize: 14,
                                  color: SunoTokens.inkMuted,
                                ),
                              ),
                              const SizedBox(height: 14),
                              SunoPrimaryPill(
                                label: 'Switch audio & retry',
                                compact: true,
                                onPressed: () {
                                  final alt =
                                      ctrl.searchMode == 'dub' ? 'sub' : 'dub';
                                  ctrl.performSearch(ctrl.searchQuery,
                                      mode: alt);
                                },
                              ),
                            ],
                          ),
                        )
                      else
                        ResponsivePosterGrid(
                          itemCount: ctrl.searchResults.length,
                          itemBuilder: (context, idx) {
                            final item = ctrl.searchResults[idx];
                            final metaParts = <String>[
                              if (item.meta?.year != null) '${item.meta!.year}',
                              if (item.meta?.totalEpisodes != null)
                                '${item.meta!.totalEpisodes} ep',
                            ];
                            return AnimePosterCard(
                              title: item.displayTitle,
                              subtitle: metaParts.isNotEmpty
                                  ? metaParts.join(' · ')
                                  : (item.meta?.format ?? 'Series'),
                              meta: item.meta,
                              leftBadgeText: ctrl.searchMode.toUpperCase(),
                              leftBadgeGreen: ctrl.searchMode == 'dub',
                              onTap: () {
                                final itemQuery = ctrl.searchQuery.isNotEmpty
                                    ? ctrl.searchQuery
                                    : (item.cleanTitle.isNotEmpty
                                        ? item.cleanTitle
                                        : item.title);
                                widget.onOpenAnime(
                                  AnimeDetailTarget(
                                    query: itemQuery,
                                    title: item.displayTitle,
                                    miruroId: item.miruroId,
                                    anilistId: item.anilistId,
                                    index: item.miruroId.isNotEmpty
                                        ? item.index
                                        : 1,
                                    meta: item.meta,
                                    prefetchedEpisodes: item.prefetchedEpisodes,
                                  ),
                                );
                              },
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

class _FilterToggleChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  const _FilterToggleChip({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active
          ? SunoTokens.tagGreen.withValues(alpha: 0.72)
          : SunoTokens.surfaceControl,
      borderRadius: BorderRadius.circular(SunoTokens.rFull),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SunoTokens.rFull),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SunoTokens.rFull),
            border: Border.all(
              color: active
                  ? SunoTokens.accentGreen.withValues(alpha: 0.45)
                  : SunoTokens.hairlineSoft,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: active ? SunoTokens.accentGreen : SunoTokens.inkMuted,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: SunoTokens.sans(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: active ? SunoTokens.inkBright : SunoTokens.inkMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactQualityPill extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;

  const _CompactQualityPill({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: SunoTokens.surfaceControl,
        borderRadius: BorderRadius.circular(SunoTokens.rFull),
        border: Border.all(color: SunoTokens.hairlineSoft),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: AppPrefs.validQualities.contains(value) ? value : 'best',
          dropdownColor: SunoTokens.surfaceControl,
          style: SunoTokens.mono(fontSize: 12, color: SunoTokens.inkBright),
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 17,
            color: SunoTokens.inkSoft,
          ),
          items: const [
            DropdownMenuItem(value: 'best', child: Text('Best')),
            DropdownMenuItem(value: '1080p', child: Text('1080p')),
            DropdownMenuItem(value: '720p', child: Text('720p')),
            DropdownMenuItem(value: '480p', child: Text('480p')),
            DropdownMenuItem(value: '360p', child: Text('360p')),
          ],
          onChanged: (next) {
            if (next != null) onChanged(next);
          },
        ),
      ),
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _SuggestionChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: SunoTokens.surfacePlan,
      borderRadius: BorderRadius.circular(SunoTokens.rFull),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SunoTokens.rFull),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SunoTokens.rFull),
            border: Border.all(color: SunoTokens.hairlineSoft),
          ),
          child: Text(
            label,
            style: SunoTokens.sans(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: SunoTokens.inkBright,
            ),
          ),
        ),
      ),
    );
  }
}
