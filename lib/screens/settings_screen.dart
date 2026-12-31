import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/anime_models.dart';
import '../services/miruro_service.dart';
import '../state/app_controller.dart';
import '../theme/suno_theme.dart';
import '../widgets/suno_widgets.dart';

class SettingsScreen extends StatefulWidget {
  final AppController controller;

  const SettingsScreen({super.key, required this.controller});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _probing = false;
  String _probeStatus = 'Miruro Direct + libmpv';
  bool _probeOk = true;

  Future<void> _testConnection() async {
    setState(() {
      _probing = true;
      _probeStatus = 'Checking Miruro...';
    });
    final sw = Stopwatch()..start();
    try {
      final res = await MiruroService.instance.search(
        'Naruto',
        bypassCache: true,
      );
      sw.stop();
      if (!mounted) return;
      setState(() {
        _probing = false;
        _probeOk = res.isNotEmpty;
        _probeStatus = res.isNotEmpty
            ? 'Connected (${res.length} titles · ${sw.elapsedMilliseconds} ms)'
            : 'Reachable (0 results)';
      });
    } catch (err) {
      sw.stop();
      if (!mounted) return;
      setState(() {
        _probing = false;
        _probeOk = false;
        _probeStatus = err.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ctrl = widget.controller;
        final prefs = ctrl.prefs;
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
                    Text(
                      'Settings',
                      style: SunoTokens.displaySerif(fontSize: 34),
                    ),
                    const SizedBox(height: 16),

                    // Top Responsive Support / Creator Hero Card
                    _CreatorSupportCard(screenWidth: width),
                    const SizedBox(height: 24),

                    // Section 1: Playback
                    const _SectionHeader(title: 'PLAYBACK'),
                    _SettingsGroup(
                      children: [
                        _RowSetting(
                          label: 'Default audio',
                          sublabel: 'Starts searches & episodes in Dub or Sub',
                          trailing: SunoModeToggle(
                            mode: prefs.mode,
                            compact: true,
                            onChanged: (m) =>
                                ctrl.updatePrefs(prefs.copyWith(mode: m)),
                          ),
                        ),
                        const Divider(color: SunoTokens.hairlineSoft, height: 1),
                        _RowSetting(
                          label: 'Default resolution',
                          sublabel: 'Falls back to best available HLS variant',
                          trailing: _QualitySelect(
                            value: prefs.quality,
                            onChanged: (q) =>
                                ctrl.updatePrefs(prefs.copyWith(quality: q)),
                          ),
                        ),
                        const Divider(color: SunoTokens.hairlineSoft, height: 1),
                        _RowSetting(
                          label: 'Video decoder',
                          sublabel: prefs.decoderMode == 'software'
                              ? 'Software CPU decoding (zero GPU glitches)'
                              : 'Safe HW (mediacodec-copy, MediaTek-friendly)',
                          trailing: _DecoderToggle(
                            mode: prefs.decoderMode,
                            onChanged: (d) =>
                                ctrl.updatePrefs(prefs.copyWith(decoderMode: d)),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    // Section 2: Subtitles & Artwork
                    const _SectionHeader(title: 'SUBTITLES & ARTWORK'),
                    _SettingsGroup(
                      children: [
                        _SwitchRow(
                          label: 'Auto English CC on Dub',
                          sublabel:
                              'Matches OpenSubtitles v3 Closed Captions per episode',
                          value: prefs.autoSubs,
                          onChanged: (v) =>
                              ctrl.updatePrefs(prefs.copyWith(autoSubs: v)),
                        ),
                        const Divider(color: SunoTokens.hairlineSoft, height: 1),
                        _SwitchRow(
                          label: 'Fallback to .vtt sub track',
                          sublabel:
                              'Uses episode .vtt subtitles if OpenSubtitles has none',
                          value: prefs.autoSubsFallbackVtt,
                          onChanged: (v) => ctrl.updatePrefs(
                            prefs.copyWith(autoSubsFallbackVtt: v),
                          ),
                        ),
                        const Divider(color: SunoTokens.hairlineSoft, height: 1),
                        _SwitchRow(
                          label: 'AniList cover art',
                          sublabel:
                              'Cached HD posters, banners & synopses (30 days)',
                          value: prefs.enrichArt,
                          onChanged: (v) =>
                              ctrl.updatePrefs(prefs.copyWith(enrichArt: v)),
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),

                    // Section 3: Engine Diagnostics
                    const _SectionHeader(title: 'DIAGNOSTICS'),
                    _SettingsGroup(
                      children: [
                        _InfoRow(
                          label: 'Stream engine',
                          value: _probeStatus,
                          valueColor: _probeOk
                              ? SunoTokens.accentGreen
                              : SunoTokens.accentPink,
                        ),
                        const Divider(color: SunoTokens.hairlineSoft, height: 1),
                        const _InfoRow(
                          label: 'Video engine',
                          value: 'Embedded libmpv (HLS master sync)',
                        ),
                        const Divider(color: SunoTokens.hairlineSoft, height: 1),
                        _InfoRow(
                          label: 'Cached posters',
                          value: '${ctrl.posterCacheCount} titles',
                        ),
                        const Divider(color: SunoTokens.hairlineSoft, height: 1),
                        _InfoRow(
                          label: 'Watch log',
                          value: '${ctrl.history.length} series',
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SunoGhostPill(
                        label: _probing ? 'Testing...' : 'Test Miruro connection',
                        icon: Icons.wifi_tethering_rounded,
                        compact: true,
                        onPressed: _probing ? null : _testConnection,
                      ),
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

class _CreatorSupportCard extends StatelessWidget {
  final double screenWidth;

  const _CreatorSupportCard({required this.screenWidth});

  static const String _messengerUrl = 'https://m.me/khevz.canonoy';
  static const String _facebookUrl =
      'https://www.facebook.com/share/1Eeggyr2Pe/';
  static const String _instagramUrl =
      'https://www.instagram.com/m_0no111?avpt=cGJzaHNnMmpjYzZj';

  Future<void> _openLink(BuildContext context, String url) async {
    final uri = Uri.parse(url);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open link on this device.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final aspect = screenWidth >= 600 ? 16 / 9 : 4 / 4.2;

    return ClipRRect(
      borderRadius: BorderRadius.circular(SunoTokens.rXxl),
      child: Container(
        decoration: BoxDecoration(
          color: SunoTokens.surfacePlan,
          borderRadius: BorderRadius.circular(SunoTokens.rXxl),
          border: Border.all(color: SunoTokens.hairlineSoft),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: aspect,
              child: Image.asset(
                'assets/icon/myself.jpg',
                fit: BoxFit.cover,
                alignment: const Alignment(0, -0.25),
                errorBuilder: (_, _, _) => Container(
                  color: SunoTokens.surface,
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.person_rounded,
                    size: 48,
                    color: SunoTokens.inkMuted,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'If an error occurs, message this cutiepatootie.',
                    style: SunoTokens.displaySerif(
                      fontSize: screenWidth < 360 ? 23 : 26,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _SocialPill(
                        label: 'Messenger',
                        icon: Icons.chat_bubble_rounded,
                        primary: true,
                        onTap: () => _openLink(context, _messengerUrl),
                      ),
                      _SocialPill(
                        label: 'Facebook',
                        icon: Icons.public_rounded,
                        onTap: () => _openLink(context, _facebookUrl),
                      ),
                      _SocialPill(
                        label: 'Instagram',
                        icon: Icons.camera_alt_rounded,
                        onTap: () => _openLink(context, _instagramUrl),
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

class _SocialPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool primary;
  final VoidCallback onTap;

  const _SocialPill({
    required this.label,
    required this.icon,
    this.primary = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = primary ? SunoTokens.primary : const Color(0x991C1C1F);
    final fg = primary ? SunoTokens.onPrimary : SunoTokens.inkBright;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(SunoTokens.rFull),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SunoTokens.rFull),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SunoTokens.rFull),
            border: primary
                ? null
                : Border.all(color: SunoTokens.hairlineStrong),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 6),
              Text(
                label,
                style: SunoTokens.sans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: SunoTokens.mono(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: SunoTokens.inkMuted,
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  final List<Widget> children;
  const _SettingsGroup({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: SunoTokens.surfacePlan,
        borderRadius: BorderRadius.circular(SunoTokens.rXl),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _RowSetting extends StatelessWidget {
  final String label;
  final String sublabel;
  final Widget trailing;

  const _RowSetting({
    required this.label,
    required this.sublabel,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: SunoTokens.sans(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: SunoTokens.inkBright,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sublabel,
                  style: SunoTokens.sans(
                    fontSize: 12,
                    color: SunoTokens.inkMuted,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          trailing,
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  final String label;
  final String sublabel;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchRow({
    required this.label,
    required this.sublabel,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: SunoTokens.sans(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: SunoTokens.inkBright,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sublabel,
                    style: SunoTokens.sans(
                      fontSize: 12,
                      color: SunoTokens.inkMuted,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Switch(
              value: value,
              activeThumbColor: SunoTokens.onPrimary,
              activeTrackColor: SunoTokens.primary,
              inactiveThumbColor: SunoTokens.inkMuted,
              inactiveTrackColor: SunoTokens.surfaceControl,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _InfoRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: SunoTokens.sans(
                fontSize: 13.5,
                color: SunoTokens.inkMuted,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: SunoTokens.mono(
                fontSize: 12,
                color: valueColor ?? SunoTokens.inkBright,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QualitySelect extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;

  const _QualitySelect({required this.value, required this.onChanged});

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
          style: SunoTokens.mono(fontSize: 12.5, color: SunoTokens.inkBright),
          items: [
            for (final q in AppPrefs.validQualities)
              DropdownMenuItem(value: q, child: Text(q)),
          ],
          onChanged: (q) {
            if (q != null) onChanged(q);
          },
        ),
      ),
    );
  }
}

class _DecoderToggle extends StatelessWidget {
  final String mode;
  final ValueChanged<String> onChanged;

  const _DecoderToggle({required this.mode, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(3.5),
      decoration: BoxDecoration(
        color: SunoTokens.surfaceControl,
        borderRadius: BorderRadius.circular(SunoTokens.rFull),
        border: Border.all(color: SunoTokens.hairlineSoft),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _seg('auto', 'Safe HW'),
          const SizedBox(width: 2),
          _seg('software', 'SW'),
        ],
      ),
    );
  }

  Widget _seg(String value, String label) {
    final active = mode == value;
    return Material(
      color: active ? SunoTokens.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(SunoTokens.rFull),
      child: InkWell(
        onTap: () => onChanged(value),
        borderRadius: BorderRadius.circular(SunoTokens.rFull),
        child: Container(
          constraints: const BoxConstraints(minHeight: 37),
          padding: const EdgeInsets.symmetric(horizontal: 11),
          alignment: Alignment.center,
          child: Text(
            label,
            style: SunoTokens.sans(
              fontSize: 12.5,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: active ? SunoTokens.onPrimary : SunoTokens.inkMuted,
            ),
          ),
        ),
      ),
    );
  }
}
