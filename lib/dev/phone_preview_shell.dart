import 'package:material_ui/material_ui.dart';

import '../services/anilist_service.dart';
import '../services/storage_service.dart';
import '../state/app_controller.dart';
import '../theme/suno_theme.dart';

class DevicePreset {
  final String name;
  final String subtitle;
  final Size size;
  final double dpr;
  final bool hasPunchHole;
  final double topInset;
  final double bottomInset;

  const DevicePreset({
    required this.name,
    required this.subtitle,
    required this.size,
    required this.dpr,
    this.hasPunchHole = true,
    this.topInset = 34,
    this.bottomInset = 20,
  });
}

/// Lightweight desktop-only phone simulator (zero extra Android APK size).
/// Injects exact MediaQuery size, SafeArea punch-hole insets, and font scaling
/// so you can test Infinix Hot 30 and other phone sizes live on Windows.
class PhonePreviewShell extends StatefulWidget {
  final AppController controller;
  final Widget child;

  const PhonePreviewShell({
    super.key,
    required this.controller,
    required this.child,
  });

  static const List<DevicePreset> presets = [
    DevicePreset(
      name: 'Infinix Hot 30',
      subtitle: '360 × 820 · 20.5:9',
      size: Size(360, 820),
      dpr: 3.0,
      hasPunchHole: true,
      topInset: 36,
      bottomInset: 22,
    ),
    DevicePreset(
      name: 'Infinix Hot 30 (Wide)',
      subtitle: '393 × 895 · 20.5:9',
      size: Size(393, 895),
      dpr: 2.75,
      hasPunchHole: true,
      topInset: 36,
      bottomInset: 22,
    ),
    DevicePreset(
      name: 'Compact Phone',
      subtitle: '320 × 740 · Small',
      size: Size(320, 740),
      dpr: 2.0,
      hasPunchHole: false,
      topInset: 28,
      bottomInset: 18,
    ),
    DevicePreset(
      name: 'Large Phone',
      subtitle: '412 × 915 · S24 / Pixel',
      size: Size(412, 915),
      dpr: 3.0,
      hasPunchHole: true,
      topInset: 34,
      bottomInset: 20,
    ),
    DevicePreset(
      name: 'Tablet / Fold',
      subtitle: '680 × 960 · Wide',
      size: Size(680, 960),
      dpr: 2.0,
      hasPunchHole: false,
      topInset: 24,
      bottomInset: 18,
    ),
  ];

  @override
  State<PhonePreviewShell> createState() => _PhonePreviewShellState();
}

class _PhonePreviewShellState extends State<PhonePreviewShell> {
  int _presetIndex = 0;
  bool _landscape = false;
  double _textScale = 1.0;
  bool _seedingDemo = false;

  Future<void> _seedDemoHistory() async {
    if (_seedingDemo) return;
    setState(() => _seedingDemo = true);
    try {
      final titles = [
        'Solo Leveling',
        'Jujutsu Kaisen',
        'Attack on Titan',
        'Cyberpunk Edgerunners',
      ];
      final metas = await AniListService.instance.fetchBatch(titles);
      final samples = [
        (title: 'Cyberpunk Edgerunners', ep: '4'),
        (title: 'Attack on Titan', ep: '18'),
        (title: 'Jujutsu Kaisen', ep: '11'),
        (title: 'Solo Leveling', ep: '6'),
      ];
      for (final s in samples) {
        final key = s.title.toLowerCase();
        await StorageService.instance.upsertHistory(
          episode: s.ep,
          title: s.title,
          meta: metas[key],
        );
      }
      // Trigger rebuild on all screens
      await widget.controller.updatePrefs(widget.controller.prefs);
    } finally {
      if (mounted) setState(() => _seedingDemo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final preset = PhonePreviewShell.presets[_presetIndex];
    final logicalSize = _landscape
        ? Size(preset.size.height, preset.size.width)
        : preset.size;

    final padding = _landscape
        ? EdgeInsets.only(
            left: preset.hasPunchHole ? preset.topInset : 16,
            right: 16,
            bottom: 14,
          )
        : EdgeInsets.only(
            top: preset.topInset,
            bottom: preset.bottomInset,
          );

    return MaterialApp(
      title: 'ani-ui — Live Mobile Preview',
      debugShowCheckedModeBanner: false,
      theme: SunoTokens.buildTheme(),
      home: Scaffold(
        backgroundColor: const Color(0xFF09090B),
        body: Row(
          children: [
            // Left control panel for switching devices, orientation & font scale
            Container(
              width: 268,
              decoration: const BoxDecoration(
                color: Color(0xFF111114),
                border: Border(
                  right: BorderSide(color: SunoTokens.hairlineSoft),
                ),
              ),
              child: ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.asset(
                          'assets/icon/ttsahur.jpg',
                          width: 28,
                          height: 28,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox(
                            width: 28,
                            height: 28,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ani-ui Preview',
                            style: SunoTokens.sans(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: SunoTokens.inkBright,
                            ),
                          ),
                          Text(
                            'Live Windows Simulator',
                            style: SunoTokens.mono(
                              fontSize: 10.5,
                              color: SunoTokens.accentGreen,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),

                  Text(
                    'DEVICE PRESET',
                    style: SunoTokens.mono(
                      fontSize: 10.5,
                      color: SunoTokens.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < PhonePreviewShell.presets.length; i++) ...[
                    _PresetButton(
                      preset: PhonePreviewShell.presets[i],
                      selected: i == _presetIndex,
                      onTap: () => setState(() => _presetIndex = i),
                    ),
                    const SizedBox(height: 6),
                  ],

                  const SizedBox(height: 18),
                  Text(
                    'ORIENTATION',
                    style: SunoTokens.mono(
                      fontSize: 10.5,
                      color: SunoTokens.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _ToggleChip(
                          label: 'Portrait',
                          icon: Icons.stay_current_portrait_rounded,
                          selected: !_landscape,
                          onTap: () => setState(() => _landscape = false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ToggleChip(
                          label: 'Landscape',
                          icon: Icons.stay_current_landscape_rounded,
                          selected: _landscape,
                          onTap: () => setState(() => _landscape = true),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),
                  Text(
                    'FONT SCALE',
                    style: SunoTokens.mono(
                      fontSize: 10.5,
                      color: SunoTokens.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (final scale in const [1.0, 1.15, 1.25]) ...[
                        Expanded(
                          child: _ToggleChip(
                            label: '${scale}x',
                            selected: (_textScale - scale).abs() < 0.01,
                            onTap: () => setState(() => _textScale = scale),
                          ),
                        ),
                        if (scale != 1.25) const SizedBox(width: 6),
                      ],
                    ],
                  ),

                  const SizedBox(height: 22),
                  Text(
                    'DEMO DATA',
                    style: SunoTokens.mono(
                      fontSize: 10.5,
                      color: SunoTokens.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: _seedingDemo ? null : _seedDemoHistory,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: SunoTokens.primary,
                      foregroundColor: SunoTokens.onPrimary,
                      minimumSize: const Size(double.infinity, 44),
                      shape: const StadiumBorder(),
                    ),
                    icon: _seedingDemo
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: SunoTokens.onPrimary,
                            ),
                          )
                        : const Icon(Icons.auto_awesome_rounded, size: 17),
                    label: Text(
                      _seedingDemo ? 'Loading posters...' : 'Seed sample history',
                      style: SunoTokens.sans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: SunoTokens.onPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => widget.controller.clearWatchHistory(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: SunoTokens.inkSoft,
                      side: const BorderSide(color: SunoTokens.hairlineStrong),
                      minimumSize: const Size(double.infinity, 40),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      'Reset to empty home',
                      style: SunoTokens.sans(
                        fontSize: 12.5,
                        color: SunoTokens.inkSoft,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Right stage: scaled realistic phone bezel
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${preset.name} · ${logicalSize.width.toInt()}×${logicalSize.height.toInt()} dp · ${_textScale}x font',
                        style: SunoTokens.mono(
                          fontSize: 12,
                          color: SunoTokens.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.contain,
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1A1A1E),
                              borderRadius: BorderRadius.circular(42),
                              border: Border.all(
                                color: const Color(0xFF34343B),
                                width: 2,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0xAA000000),
                                  blurRadius: 48,
                                  offset: Offset(0, 20),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(32),
                              child: SizedBox(
                                width: logicalSize.width,
                                height: logicalSize.height,
                                child: Stack(
                                  children: [
                                    // Actual mobile app with injected MediaQuery
                                    Positioned.fill(
                                      child: MediaQuery(
                                        data: MediaQuery.of(context).copyWith(
                                          size: logicalSize,
                                          devicePixelRatio: preset.dpr,
                                          padding: padding,
                                          viewPadding: padding,
                                          textScaler:
                                              TextScaler.linear(_textScale),
                                        ),
                                        child: widget.child,
                                      ),
                                    ),

                                    // Visual Android Status Bar + Center Punch-Hole Cutout
                                    if (!_landscape)
                                      Positioned(
                                        top: 0,
                                        left: 0,
                                        right: 0,
                                        height: preset.topInset,
                                        child: IgnorePointer(
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 20),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.spaceBetween,
                                              children: [
                                                Text(
                                                  '13:45',
                                                  style: SunoTokens.mono(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: SunoTokens.inkBright,
                                                  ),
                                                ),
                                                if (preset.hasPunchHole)
                                                  Container(
                                                    width: 14,
                                                    height: 14,
                                                    decoration:
                                                        const BoxDecoration(
                                                      color: Color(0xFF000000),
                                                      shape: BoxShape.circle,
                                                    ),
                                                  ),
                                                const Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      Icons.wifi_rounded,
                                                      size: 13,
                                                      color:
                                                          SunoTokens.inkBright,
                                                    ),
                                                    SizedBox(width: 4),
                                                    Icon(
                                                      Icons
                                                          .battery_full_rounded,
                                                      size: 14,
                                                      color:
                                                          SunoTokens.inkBright,
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),

                                    // Visual Android Bottom Gesture Pill
                                    Positioned(
                                      left: 0,
                                      right: 0,
                                      bottom: 6,
                                      child: IgnorePointer(
                                        child: Center(
                                          child: Container(
                                            width: 110,
                                            height: 4,
                                            decoration: BoxDecoration(
                                              color: const Color(0x88FFFFFF),
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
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

class _PresetButton extends StatelessWidget {
  final DevicePreset preset;
  final bool selected;
  final VoidCallback onTap;

  const _PresetButton({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? SunoTokens.primary : SunoTokens.surfacePlan,
      borderRadius: BorderRadius.circular(SunoTokens.rMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SunoTokens.rMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                preset.name,
                style: SunoTokens.sans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: selected ? SunoTokens.onPrimary : SunoTokens.inkBright,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                preset.subtitle,
                style: SunoTokens.mono(
                  fontSize: 10.5,
                  color: selected
                      ? SunoTokens.onPrimary.withValues(alpha: 0.72)
                      : SunoTokens.inkMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToggleChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  const _ToggleChip({
    required this.label,
    this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? SunoTokens.primary : SunoTokens.surfacePlan,
      borderRadius: BorderRadius.circular(SunoTokens.rMd),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SunoTokens.rMd),
        child: Container(
          height: 38,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 15,
                  color:
                      selected ? SunoTokens.onPrimary : SunoTokens.inkSoft,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: SunoTokens.sans(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected ? SunoTokens.onPrimary : SunoTokens.inkSoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
