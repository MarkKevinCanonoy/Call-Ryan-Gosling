import 'package:material_ui/material_ui.dart';

import '../services/anilist_service.dart';
import '../state/app_controller.dart';
import '../theme/suno_theme.dart';
import '../widgets/suno_widgets.dart';
import 'anime_detail_screen.dart';
import 'discover_screen.dart';
import 'history_screen.dart';
import 'player_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';

class MainShell extends StatefulWidget {
  final AppController controller;

  const MainShell({super.key, required this.controller});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late final TextEditingController _searchCtrl;
  final FocusNode _searchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController(text: widget.controller.searchQuery);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _openSearchTab(String? query) {
    widget.controller.setTab(1);
    if (query != null && query.trim().isNotEmpty) {
      _searchCtrl.text = query.trim();
      widget.controller.performSearch(query.trim());
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
  }

  void _openMoodTab(MoodPreset mood) {
    _searchCtrl.clear();
    widget.controller.setTab(1);
    widget.controller.browseMood(mood);
  }

  Future<void> _handlePlayRequest(
    PlaybackRequest req, {
    bool force = false,
  }) async {
    final ctrl = widget.controller;

    if (!force && ctrl.isSameRequestResolving(req)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text('Already fetching ${req.title} · Ep ${req.episode}...'),
        ),
      );
      return;
    }

    if (!force && ctrl.activeSession?.status == 'resolving') {
      final confirm = await showPlaybackConflictDialog(
        context,
        active: ctrl.activeSession!,
        nextReq: req,
      );
      if (!confirm || !mounted) return;
      force = true;
    }

    final prepared = await ctrl.preparePlayback(req, forceReplace: force);
    if (!mounted || prepared == null) return;

    // Cleanly close any minimized floating player before launching the new episode
    await ctrl.closeMiniPlayer();
    if (!mounted) return;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          controller: ctrl,
          initialPlayback: prepared,
        ),
      ),
    );
  }

  Future<void> _handleResumeMiniPlayer() async {
    final session = widget.controller.takeMiniPlayerForResume();
    if (session == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          controller: widget.controller,
          resumeSession: session,
        ),
      ),
    );
  }

  void _handleOpenAnime(AnimeDetailTarget target) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AnimeDetailScreen(
          controller: widget.controller,
          target: target,
          onPlayRequest: _handlePlayRequest,
          onResumeMiniPlayer: _handleResumeMiniPlayer,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final sess = ctrl.activeSession;
        final miniSession = ctrl.miniPlayerSession;
        final showBanner = sess != null &&
            (sess.status == 'resolving' || sess.status == 'error');

        return PopScope(
          canPop: ctrl.currentTab == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && ctrl.currentTab != 0) {
              ctrl.setTab(0);
            }
          },
          child: Scaffold(
            backgroundColor: SunoTokens.canvas,
            body: Stack(
              children: [
                IndexedStack(
                  index: ctrl.currentTab,
                  children: [
                    DiscoverScreen(
                      controller: ctrl,
                      onOpenAnime: _handleOpenAnime,
                      onPlayEpisode: _handlePlayRequest,
                      onOpenSearch: _openSearchTab,
                      onBrowseMood: _openMoodTab,
                    ),
                    SearchScreen(
                      controller: ctrl,
                      searchController: _searchCtrl,
                      searchFocusNode: _searchFocus,
                      onOpenAnime: _handleOpenAnime,
                      onBrowseMood: _openMoodTab,
                    ),
                    HistoryScreen(
                      controller: ctrl,
                      onOpenAnime: _handleOpenAnime,
                      onPlayEpisode: _handlePlayRequest,
                    ),
                    SettingsScreen(controller: ctrl),
                  ],
                ),
                if (showBanner)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 8,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: ActiveSessionBanner(
                          session: sess,
                          onCancelOrDismiss: ctrl.dismissSessionBanner,
                          onPlayInSub: sess.suggestSub
                              ? () => _handlePlayRequest(
                                    sess.request.copyWith(mode: 'sub'),
                                    force: true,
                                  )
                              : null,
                          onRetry: () => _handlePlayRequest(
                            sess.request,
                            force: true,
                          ),
                        ),
                      ),
                    ),
                  )
                else if (miniSession != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 8,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: FloatingMiniPlayerPill(
                          session: miniSession,
                          onResume: _handleResumeMiniPlayer,
                          onClose: () => ctrl.closeMiniPlayer(),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            bottomNavigationBar: _SunoBottomNavBar(
              currentIndex: ctrl.currentTab,
              historyCount: ctrl.history.length,
              onSelect: ctrl.setTab,
            ),
          ),
        );
      },
    );
  }
}

/// Clean 4-tab Native Mobile Bottom Bar (stacked icon + 11sp label, zero cramped horizontal pills).
class _SunoBottomNavBar extends StatelessWidget {
  final int currentIndex;
  final int historyCount;
  final ValueChanged<int> onSelect;

  const _SunoBottomNavBar({
    required this.currentIndex,
    required this.historyCount,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: SunoTokens.surfaceBlack,
        border: Border(
          top: BorderSide(color: SunoTokens.hairlineSoft),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: _BottomNavTab(
                  label: 'Home',
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded,
                  selected: currentIndex == 0,
                  onTap: () => onSelect(0),
                ),
              ),
              Expanded(
                child: _BottomNavTab(
                  label: 'Search',
                  icon: Icons.search_rounded,
                  activeIcon: Icons.search_rounded,
                  selected: currentIndex == 1,
                  onTap: () => onSelect(1),
                ),
              ),
              Expanded(
                child: _BottomNavTab(
                  label: 'Watch Log',
                  icon: Icons.history_rounded,
                  activeIcon: Icons.history_rounded,
                  badgeCount: historyCount,
                  selected: currentIndex == 2,
                  onTap: () => onSelect(2),
                ),
              ),
              Expanded(
                child: _BottomNavTab(
                  label: 'Settings',
                  icon: Icons.tune_rounded,
                  activeIcon: Icons.tune_rounded,
                  selected: currentIndex == 3,
                  onTap: () => onSelect(3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomNavTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool selected;
  final int badgeCount;
  final VoidCallback onTap;

  const _BottomNavTab({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.selected,
    this.badgeCount = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? SunoTokens.primary : SunoTokens.inkMuted;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SunoTokens.rMd),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      decoration: selected
                          ? BoxDecoration(
                              color: SunoTokens.primary.withValues(alpha: 0.14),
                              borderRadius:
                                  BorderRadius.circular(SunoTokens.rFull),
                            )
                          : null,
                      child: Icon(
                        selected ? activeIcon : icon,
                        size: 21,
                        color: color,
                      ),
                    ),
                    if (badgeCount > 0)
                      Positioned(
                        right: 4,
                        top: -2,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4.5, vertical: 1),
                          decoration: BoxDecoration(
                            color: SunoTokens.auraPink,
                            borderRadius:
                                BorderRadius.circular(SunoTokens.rFull),
                          ),
                          child: Text(
                            badgeCount > 99 ? '99+' : '$badgeCount',
                            style: SunoTokens.mono(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: SunoTokens.surfaceWhite,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SunoTokens.sans(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
