import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../models/anime_models.dart';
import '../state/app_controller.dart';
import '../theme/suno_theme.dart';

/// Suno Warm Ivory Primary Pill Button (minimum 48dp touch height on Android).
class SunoPrimaryPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool compact;
  final bool isLoading;

  const SunoPrimaryPill({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.compact = false,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: SunoTokens.primary,
          foregroundColor: SunoTokens.onPrimary,
          disabledBackgroundColor: SunoTokens.primary.withValues(alpha: 0.55),
          disabledForegroundColor: SunoTokens.onPrimary,
          elevation: 0,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 16 : 22,
            vertical: 12,
          ),
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isLoading) ...[
              const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: SunoTokens.onPrimary,
                ),
              ),
              const SizedBox(width: 8),
            ] else if (icon != null) ...[
              Icon(icon, size: 19, color: SunoTokens.onPrimary),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SunoTokens.sans(
                  fontSize: compact ? 13.5 : 15,
                  fontWeight: FontWeight.w600,
                  color: SunoTokens.onPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Suno Outlined Ghost / Glass Pill Button (>= 48dp touch height).
class SunoGhostPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool compact;
  final bool danger;
  final Widget? trailingDot;

  const SunoGhostPill({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.compact = false,
    this.danger = false,
    this.trailingDot,
  });

  @override
  Widget build(BuildContext context) {
    final fg = danger ? SunoTokens.accentPink : SunoTokens.inkBright;
    final border = danger
        ? SunoTokens.accentPink.withValues(alpha: 0.35)
        : SunoTokens.hairlineStrong;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: fg,
          backgroundColor: const Color(0x0DFFFFFF),
          side: BorderSide(color: border),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 14 : 18,
            vertical: 11,
          ),
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: fg),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SunoTokens.sans(
                  fontSize: compact ? 13.5 : 14.5,
                  fontWeight: FontWeight.w500,
                  color: fg,
                ),
              ),
            ),
            if (trailingDot != null) ...[
              const SizedBox(width: 7),
              trailingDot!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Circular translucent glass icon button (48x48dp touch target for mobile headers & hero bars).
class SunoGlassIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final double size;

  const SunoGlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: const Color(0x991C1C1F),
          shape: const CircleBorder(),
          child: InkWell(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: SunoTokens.hairlineStrong),
              ),
              child: Icon(icon, size: 20, color: SunoTokens.inkBright),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dub / Sub Segmented Pill Track (44-48dp touch height for Android accessibility).
class SunoModeToggle extends StatelessWidget {
  final String mode; // 'dub' | 'sub'
  final ValueChanged<String> onChanged;
  final bool compact;

  const SunoModeToggle({
    super.key,
    required this.mode,
    required this.onChanged,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: compact ? 44 : 48,
      padding: const EdgeInsets.all(3.5),
      decoration: BoxDecoration(
        color: SunoTokens.surfaceControl,
        borderRadius: BorderRadius.circular(SunoTokens.rFull),
        border: Border.all(color: SunoTokens.hairlineSoft),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildSegment('dub', 'Dub'),
          const SizedBox(width: 2),
          _buildSegment('sub', 'Sub'),
        ],
      ),
    );
  }

  Widget _buildSegment(String value, String label) {
    final active = mode == value;
    return Semantics(
      button: true,
      selected: active,
      label: '$label audio track',
      child: Material(
        color: active ? SunoTokens.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(SunoTokens.rFull),
        child: InkWell(
          onTap: () => onChanged(value),
          borderRadius: BorderRadius.circular(SunoTokens.rFull),
          child: Container(
            constraints: BoxConstraints(
              minWidth: compact ? 46 : 52,
              minHeight: compact ? 37 : 40,
            ),
            padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 14),
            alignment: Alignment.center,
            child: Text(
              label,
              style: SunoTokens.sans(
                fontSize: compact ? 13 : 13.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                color: active ? SunoTokens.onPrimary : SunoTokens.inkMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Edge-to-edge or rounded Animated Suno Crimson / Orange / Magenta Aura Backdrop.
class SunoAuraBackdrop extends StatefulWidget {
  final Widget child;
  final double borderRadius;
  final bool showBorder;

  const SunoAuraBackdrop({
    super.key,
    required this.child,
    this.borderRadius = 0,
    this.showBorder = false,
  });

  @override
  State<SunoAuraBackdrop> createState() => _SunoAuraBackdropState();
}

class _SunoAuraBackdropState extends State<SunoAuraBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: Container(
        decoration: BoxDecoration(
          color: SunoTokens.canvas,
          borderRadius: BorderRadius.circular(widget.borderRadius),
          border: widget.showBorder
              ? Border.all(color: SunoTokens.hairlineSoft)
              : null,
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _ctrl,
                builder: (context, _) {
                  final t = reduceMotion ? 0.35 : _ctrl.value;
                  return CustomPaint(
                    painter: _AuraPainter(progress: t),
                  );
                },
              ),
            ),
            // Smooth melt into #101012 canvas at the bottom
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.0, 0.65, 1.0],
                    colors: [
                      Color(0x00101012),
                      Color(0x44101012),
                      SunoTokens.canvas,
                    ],
                  ),
                ),
              ),
            ),
            widget.child,
          ],
        ),
      ),
    );
  }
}

class _AuraPainter extends CustomPainter {
  final double progress;
  const _AuraPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final angle = progress * math.pi;
    final c1 = Offset(
      size.width * (0.20 + 0.14 * math.sin(angle)),
      size.height * (0.18 + 0.08 * math.cos(angle)),
    );
    final c2 = Offset(
      size.width * (0.82 - 0.12 * math.cos(angle)),
      size.height * (0.30 + 0.10 * math.sin(angle)),
    );

    final r = size.longestSide * 0.68;
    canvas.drawCircle(
      c1,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            SunoTokens.auraPink.withValues(alpha: 0.34),
            SunoTokens.auraPink.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: c1, radius: r)),
    );
    canvas.drawCircle(
      c2,
      r * 0.85,
      Paint()
        ..shader = RadialGradient(
          colors: [
            SunoTokens.auraOrange.withValues(alpha: 0.26),
            SunoTokens.auraOrange.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: c2, radius: r * 0.85)),
    );
  }

  @override
  bool shouldRepaint(covariant _AuraPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Clean, Frameless Portrait Anime Poster Card (artwork carries the mood; zero border clutter).
class AnimePosterCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final AniListMeta? meta;
  final String leftBadgeText;
  final bool leftBadgeGreen;
  final double progressFraction;
  final VoidCallback onTap;

  const AnimePosterCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.meta,
    required this.leftBadgeText,
    this.leftBadgeGreen = true,
    this.progressFraction = 0.0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = SunoTokens.parseHexColor(meta?.accentColor);
    final cover = meta?.cover;

    return Semantics(
      button: true,
      label: '$title, $subtitle',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(SunoTokens.rLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 228 / 311,
                child: Container(
                  decoration: BoxDecoration(
                    color: SunoTokens.surface,
                    borderRadius: BorderRadius.circular(SunoTokens.rLg),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (cover != null && cover.isNotEmpty)
                        CachedNetworkImage(
                          imageUrl: cover,
                          fit: BoxFit.cover,
                          placeholder: (_, _) =>
                              _PosterFallback(title: title, accent: accent),
                          errorWidget: (_, _, _) =>
                              _PosterFallback(title: title, accent: accent),
                        )
                      else
                        _PosterFallback(title: title, accent: accent),

                      // Subtle bottom scrim so progress bar stays crisp
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: [0.0, 0.68, 1.0],
                            colors: [
                              Color(0x28000000),
                              Color(0x00000000),
                              Color(0xAA0A0A0C),
                            ],
                          ),
                        ),
                      ),

                      // Minimal top-left badge (no cluttered % score badge)
                      Positioned(
                        top: 8,
                        left: 8,
                        right: 8,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.start,
                          children: [
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: leftBadgeGreen
                                      ? SunoTokens.tagGreen
                                          .withValues(alpha: 0.90)
                                      : SunoTokens.tagPink
                                          .withValues(alpha: 0.90),
                                  borderRadius:
                                      BorderRadius.circular(SunoTokens.rSm),
                                ),
                                child: Text(
                                  leftBadgeText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: SunoTokens.mono(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: leftBadgeGreen
                                        ? SunoTokens.accentGreen
                                        : SunoTokens.accentPink,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Watch progress bar
                      if (progressFraction > 0)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: SizedBox(
                            height: 3.5,
                            child: LinearProgressIndicator(
                              value: progressFraction.clamp(0.0, 1.0),
                              backgroundColor: const Color(0x44FFFFFF),
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                SunoTokens.accentGreen,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: SunoTokens.sans(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: SunoTokens.ink,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SunoTokens.mono(
                  fontSize: 11,
                  fontWeight: FontWeight.w400,
                  color: SunoTokens.inkMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PosterFallback extends StatelessWidget {
  final String title;
  final Color accent;

  const _PosterFallback({required this.title, required this.accent});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0.28),
            SunoTokens.surface,
            SunoTokens.canvas,
          ],
        ),
      ),
      padding: const EdgeInsets.all(12),
      alignment: Alignment.bottomLeft,
      child: Text(
        title,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: SunoTokens.displaySerif(
          fontSize: 21,
          color: SunoTokens.inkBright,
          height: 1.06,
        ),
      ),
    );
  }
}

/// Adaptive Responsive Poster Grid using LayoutBuilder (2 cols on Infinix Hot 30, 3-4 on wider screens).
class ResponsivePosterGrid extends StatelessWidget {
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  const ResponsivePosterGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
  });

  static int columnsForWidth(double width) {
    if (width >= 880) return 4;
    if (width >= 540) return 3;
    return 2;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = columnsForWidth(constraints.maxWidth);
        const spacing = 14.0;
        final totalSpacing = spacing * (cols - 1);
        final cardWidth = (constraints.maxWidth - totalSpacing) / cols;
        final textScale =
            MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.4);
        final extraTextHeight = 66.0 * textScale;
        final cardHeight = (cardWidth * (311.0 / 228.0)) + extraTextHeight;

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: itemCount,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: spacing,
            mainAxisSpacing: 18,
            mainAxisExtent: cardHeight,
          ),
          itemBuilder: itemBuilder,
        );
      },
    );
  }
}

/// Loading Skeleton Poster Grid.
class PosterSkeletonGrid extends StatelessWidget {
  final int count;
  const PosterSkeletonGrid({super.key, this.count = 4});

  @override
  Widget build(BuildContext context) {
    return ResponsivePosterGrid(
      itemCount: count,
      itemBuilder: (_, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 228 / 311,
            child: Container(
              decoration: BoxDecoration(
                color: SunoTokens.surfacePlan,
                borderRadius: BorderRadius.circular(SunoTokens.rLg),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            height: 13,
            width: double.infinity,
            decoration: BoxDecoration(
              color: SunoTokens.surface,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            height: 11,
            width: 82,
            decoration: BoxDecoration(
              color: SunoTokens.surfacePlan,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ),
    );
  }
}

/// Floating bottom pill shown when user presses Back during playback.
/// Tapping anywhere on the pill jumps right back into the live episode; X closes it completely.
class FloatingMiniPlayerPill extends StatelessWidget {
  final LivePlayerSession session;
  final VoidCallback onResume;
  final VoidCallback onClose;

  const FloatingMiniPlayerPill({
    super.key,
    required this.session,
    required this.onResume,
    required this.onClose,
  });

  static String _fmt(Duration d) {
    final s = d.inSeconds;
    if (s <= 0) return '00:00';
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final r = s % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = r.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final req = session.playback.request;
    final cover = req.meta?.cover;
    final frac = session.duration.inSeconds > 0
        ? (session.position.inSeconds / session.duration.inSeconds)
            .clamp(0.0, 1.0)
        : 0.0;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xF518181C),
        borderRadius: BorderRadius.circular(SunoTokens.rFull),
        border: Border.all(
          color: SunoTokens.auraPink.withValues(alpha: 0.45),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x99000000),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onResume,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 7, 6, 7),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(SunoTokens.rFull),
                      child: Container(
                        width: 40,
                        height: 40,
                        color: SunoTokens.surface,
                        child: cover != null && cover.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: cover,
                                fit: BoxFit.cover,
                                errorWidget: (_, _, _) => const Icon(
                                  Icons.play_arrow_rounded,
                                  color: SunoTokens.primary,
                                ),
                              )
                            : const Icon(
                                Icons.play_arrow_rounded,
                                color: SunoTokens.primary,
                              ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            req.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SunoTokens.sans(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: SunoTokens.inkBright,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'Ep ${req.episode} · ${_fmt(session.position)}${session.duration.inSeconds > 0 ? ' / ${_fmt(session.duration)}' : ''} · Tap to resume',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SunoTokens.mono(
                              fontSize: 10.5,
                              color: SunoTokens.inkSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 34,
                      height: 34,
                      decoration: const BoxDecoration(
                        color: SunoTokens.primary,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        size: 20,
                        color: SunoTokens.onPrimary,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close player',
                      constraints: const BoxConstraints(
                        minWidth: 42,
                        minHeight: 42,
                      ),
                      onPressed: onClose,
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 19,
                        color: SunoTokens.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
              if (frac > 0)
                SizedBox(
                  height: 2.5,
                  child: LinearProgressIndicator(
                    value: frac,
                    backgroundColor: Colors.transparent,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      SunoTokens.auraPink,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Centered Floating Active Resolving / Error Recovery Pill.
class ActiveSessionBanner extends StatelessWidget {
  final ActivePlaybackSession session;
  final VoidCallback onCancelOrDismiss;
  final VoidCallback? onPlayInSub;
  final VoidCallback? onRetry;

  const ActiveSessionBanner({
    super.key,
    required this.session,
    required this.onCancelOrDismiss,
    this.onPlayInSub,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final isResolving = session.status == 'resolving';
    final isError = session.status == 'error';
    final borderColor = isError
        ? SunoTokens.accentPink.withValues(alpha: 0.45)
        : (isResolving
            ? SunoTokens.auraPink.withValues(alpha: 0.45)
            : SunoTokens.accentGreen.withValues(alpha: 0.45));

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xF517171A),
        borderRadius: BorderRadius.circular(SunoTokens.rXl),
        border: Border.all(color: borderColor),
        boxShadow: const [
          BoxShadow(
            color: Color(0x88000000),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (isResolving)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: SunoTokens.auraPink,
                  ),
                )
              else
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: isError
                        ? SunoTokens.accentPink
                        : SunoTokens.accentGreen,
                    shape: BoxShape.circle,
                  ),
                ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${session.request.title} · Ep ${session.request.episode}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SunoTokens.sans(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: SunoTokens.inkBright,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isResolving
                          ? '${session.message} · ${session.request.mode.toUpperCase()} · ${session.elapsedSeconds}s'
                          : session.message,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: SunoTokens.mono(
                        fontSize: 11.5,
                        color: isError
                            ? SunoTokens.premierPink
                            : SunoTokens.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: onCancelOrDismiss,
                style: TextButton.styleFrom(
                  foregroundColor: SunoTokens.inkSoft,
                  minimumSize: const Size(48, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: Text(
                  isResolving ? 'Cancel' : 'Dismiss',
                  style: SunoTokens.sans(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: SunoTokens.inkSoft,
                  ),
                ),
              ),
            ],
          ),
          if (isError && (session.suggestSub || onRetry != null)) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (session.suggestSub && onPlayInSub != null)
                  SunoPrimaryPill(
                    label: 'Play in Sub',
                    icon: Icons.subtitles_rounded,
                    compact: true,
                    onPressed: onPlayInSub,
                  ),
                if (onRetry != null)
                  SunoGhostPill(
                    label: 'Retry',
                    icon: Icons.refresh_rounded,
                    compact: true,
                    onPressed: onRetry,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Confirmation Dialog when user triggers another episode while one is actively fetching.
Future<bool> showPlaybackConflictDialog(
  BuildContext context, {
  required ActivePlaybackSession active,
  required PlaybackRequest nextReq,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: SunoTokens.surfacePlan,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SunoTokens.rXxl),
        side: const BorderSide(color: SunoTokens.hairlineStrong),
      ),
      title: Text(
        'Already fetching an episode',
        style: SunoTokens.displaySerif(fontSize: 28),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Currently fetching:',
            style: SunoTokens.mono(fontSize: 11.5, color: SunoTokens.inkMuted),
          ),
          const SizedBox(height: 3),
          Text(
            '${active.request.title} · Ep ${active.request.episode} (${active.request.mode.toUpperCase()})',
            style: SunoTokens.sans(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: SunoTokens.inkBright,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Switch to:',
            style: SunoTokens.mono(fontSize: 11.5, color: SunoTokens.inkMuted),
          ),
          const SizedBox(height: 3),
          Text(
            '${nextReq.title} · Ep ${nextReq.episode} (${nextReq.mode.toUpperCase()})',
            style: SunoTokens.sans(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: SunoTokens.accentGreen,
            ),
          ),
        ],
      ),
      actions: [
        SunoGhostPill(
          label: 'Keep current',
          compact: true,
          onPressed: () => Navigator.of(ctx).pop(false),
        ),
        SunoPrimaryPill(
          label: 'Switch & Play',
          compact: true,
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ],
    ),
  );
  return result == true;
}
