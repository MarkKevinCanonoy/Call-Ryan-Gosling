import 'package:ani_ui/main.dart';
import 'package:ani_ui/models/anime_models.dart';
import 'package:ani_ui/services/miruro_service.dart';
import 'package:ani_ui/services/storage_service.dart';
import 'package:ani_ui/services/subtitle_service.dart';
import 'package:ani_ui/state/app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('Miruro, Decoder Prefs & Auto-CC Subtitle Parsers', () {
    test('parses Miruro search HTML items accurately', () {
      const html = '''
        <script>
        const data = {items:[{id:"solo-leveling-1825",title:{english:"Solo Leveling",romaji:"Ore dake Level Up na Ken"},anilist:["151807"],mal:["52299"]},{id:"naruto-20",title:{english:"Naruto",romaji:"Naruto"},anilist:["20"],mal:["20"]}],entityItems:[]};
        </script>
      ''';
      final results = MiruroService.parseMiruroSearchHtml(html);
      expect(results, isNotNull);
      expect(results!.length, 2);
      expect(results[0].miruroId, 'solo-leveling-1825');
      expect(results[0].title, 'Solo Leveling');
      expect(results[0].anilistId, '151807');
      expect(results[1].miruroId, 'naruto-20');
    });

    test('parses and numerically sorts Miruro episode numbers', () {
      const html = 'episodes:[{number:10},{number:2},{number:1},{number:12.5}]';
      final eps = MiruroService.parseMiruroEpisodesHtml(html);
      expect(eps, ['1', '2', '10', '12.5']);
    });

    test('parses HLS master m3u8 variants and separate audio stream', () {
      const m3u8 = '''
#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="audio",NAME="English",DEFAULT=YES,URI="audio/eng.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=4500000,RESOLUTION=1920x1080,AUDIO="audio"
1080/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=2500000,RESOLUTION=1280x720,AUDIO="audio"
720/index.m3u8
''';
      final parsed = MiruroService.parseM3u8Variants(
        m3u8,
        'https://cdn.example.com/hls/master.m3u8',
      );
      expect(parsed, isNotNull);
      expect(parsed!.audioUrl, 'https://cdn.example.com/hls/audio/eng.m3u8');
      expect(parsed.variants.length, 2);
      expect(parsed.variants.first.quality, '1080p');
      expect(parsed.variants.first.url,
          'https://cdn.example.com/hls/1080/index.m3u8');
    });

    test('preserves AppPrefs decoderMode, subtitleSize, and true quality fallback', () {
      const prefs = AppPrefs(
        decoderMode: 'software',
        mode: 'dub',
        subtitleSize: 42.0,
      );
      final roundTrip = AppPrefs.fromJson(prefs.toJson());
      expect(roundTrip.decoderMode, 'software');
      expect(roundTrip.mode, 'dub');
      expect(roundTrip.subtitleSize, 42.0);

      // When a mirror only has 1080p and 480p (like AoT), selecting 720p must pick 480p (never jump UP to 1080p!)
      const variants = [
        M3u8Variant(quality: '1080p', height: 1080, bandwidth: 12000000, url: 'https://cdn/1080.m3u8'),
        M3u8Variant(quality: '480p', height: 480, bandwidth: 2900000, url: 'https://cdn/480.m3u8'),
      ];
      final picked720 = MiruroService.pickQualityVariant(variants, '720p');
      expect(picked720.picked.quality, '480p');
      expect(picked720.picked.bandwidth, 2900000);
      expect(picked720.notice, contains('480p'));

      const stream = ResolvedStream(
        masterUrl: 'https://cdn.example.com/master.m3u8',
        videoUrl: 'https://cdn.example.com/480.m3u8',
        pickedBandwidth: 2900000,
        audioUrl: 'https://cdn.example.com/audio.m3u8',
      );
      expect(stream.masterUrl, 'https://cdn.example.com/master.m3u8');
      expect(stream.pickedBandwidth, 2900000);
    });

    test('extracts hoisted English .vtt subtitle URL from Miruro watch HTML', () {
      const hoisted =
          's[0]={language:"ja",file:"https://subs.example/jp.vtt"};s[1]={language:"en-US",file:"https:\\/\\/subs.example\\/en.vtt",default:true};';
      const chunk = 'provider:"kiwi",subtitles:s,servers:[]}';
      final sub = MiruroService.extractMiruroEnglishSub(chunk, hoisted);
      expect(sub, 'https://subs.example/en.vtt');
    });

    test('scores Closed Captions (CC/SDH) and extracts clean preview lines', () {
      const srt = '''
1
00:00:01,000 --> 00:00:03,000
[dramatic music playing]

2
00:00:03,500 --> 00:00:06,000
JINWOO: Get back right now! (gasps)
''';
      final info = SubtitleService.extractSrtPreview(srt);
      expect(info.likelyCC, isTrue);
      expect(info.preview.length, 2);
      expect(info.preview.last, contains('JINWOO: Get back right now!'));
    });

    test('detects season numbers and maps multi-episode subtitle filenames', () {
      final s2 = parseSeasonFromTitle('Solo Leveling Season 2 (13 episodes)');
      expect(s2.baseTitle, 'Solo Leveling');
      expect(s2.detectedSeason, 2);

      expect(parseEpisodeFromFilename('Solo.Leveling.S01E07.1080p.srt'), '7');
      expect(parseEpisodeFromFilename('[Subs] Jujutsu Kaisen - 14 [BD].ass'), '14');
      expect(parseEpisodeFromFilename('Episode 03.vtt'), '3');
    });
  });

  group('Mobile-First Responsive UI Verification (Infinix Hot 30 & Small Phones)', () {
    Future<AppController> buildSeededController() async {
      SharedPreferences.setMockInitialValues({});
      final ctrl = AppController();
      await ctrl.init();
      await StorageService.instance.upsertHistory(
        episode: '6',
        title: 'Solo Leveling',
        miruroId: 'solo-leveling-1825',
        meta: const AniListMeta(
          displayTitle: 'Solo Leveling',
          score: 87,
          year: 2024,
          totalEpisodes: 12,
          format: 'TV',
          synopsis:
              'Ten years ago, the Gate appeared and connected the real world with the realm of magic and monsters.',
        ),
      );
      ctrl.searchQuery = 'Solo Leveling';
      ctrl.searchResults = [
        AnimeSearchResult(
          index: 1,
          miruroId: 'solo-leveling-1825',
          title: 'Solo Leveling',
          cleanTitle: 'Solo Leveling',
          prefetchedEpisodes: const ['1', '2', '3', '4', '5', '6', '7'],
          meta: const AniListMeta(
            displayTitle: 'Solo Leveling',
            score: 87,
            year: 2024,
            totalEpisodes: 12,
            format: 'TV',
          ),
        ),
        AnimeSearchResult(
          index: 2,
          miruroId: 'solo-leveling-s2',
          title: 'Solo Leveling Season 2: Arise from the Shadow',
          cleanTitle: 'Solo Leveling Season 2: Arise from the Shadow',
          prefetchedEpisodes: const ['1', '2', '3'],
          meta: const AniListMeta(
            displayTitle: 'Solo Leveling Season 2: Arise from the Shadow',
            score: 90,
            year: 2025,
            totalEpisodes: 13,
            format: 'TV',
          ),
        ),
      ];
      return ctrl;
    }

    testWidgets(
      'Infinix Hot 30 portrait (360x820 @ 3.0 DPR, 20.5:9, punch-hole SafeArea) across all 4 tabs + AnimeDetailScreen',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2460);
        tester.view.devicePixelRatio = 3.0;
        tester.view.padding =
            const FakeViewPadding(top: 108, bottom: 72);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.view.resetPadding();
        });

        final ctrl = await buildSeededController();
        await tester.pumpWidget(AniUiApp(controller: ctrl));
        await tester.pump(const Duration(milliseconds: 200));

        // 1. Home tab: full-bleed Spotlight + Resume Ep 7 visible above the fold!
        expect(find.text('ani-ui'), findsOneWidget);
        expect(find.text('Resume Ep 7'), findsOneWidget);
        expect(find.text('Continue watching'), findsOneWidget);

        // 2. Search tab
        await tester.tap(find.text('Search').last);
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('2 results · DUB'), findsOneWidget);

        // Open full-screen AnimeDetailScreen from Search result
        await tester.tap(
          find.text('Solo Leveling Season 2: Arise from the Shadow').last,
        );
        await tester.pumpAndSettle(const Duration(milliseconds: 250));
        expect(find.text('Episodes'), findsOneWidget);
        expect(find.text('Play Episode 1'), findsOneWidget);

        // Navigate back from AnimeDetailScreen
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle(const Duration(milliseconds: 250));

        // 3. Watch Log tab
        await tester.tap(find.text('Watch Log'));
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Watch log'), findsOneWidget);

        // 4. Settings tab (unobstructed photo card + scrolled Video decoder toggle)
        await tester.tap(find.text('Settings').last);
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('If an error occurs, message this cutiepatootie.'),
            findsOneWidget);
        expect(find.text('Messenger'), findsOneWidget);
        await tester.drag(
          find.byType(CustomScrollView).last,
          const Offset(0, -450),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.text('Video decoder'), findsOneWidget);
        expect(find.text('Safe HW'), findsOneWidget);
      },
    );

    testWidgets(
      'Compact 320dp phone with 1.25x accessibility font scale has zero overflow across all 4 tabs',
      (tester) async {
        tester.view.physicalSize = const Size(640, 1480);
        tester.view.devicePixelRatio = 2.0; // 320 x 740 logical
        tester.platformDispatcher.textScaleFactorTestValue = 1.25;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.platformDispatcher.clearTextScaleFactorTestValue();
        });

        final ctrl = await buildSeededController();
        await tester.pumpWidget(AniUiApp(controller: ctrl));
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('Resume Ep 7'), findsOneWidget);

        await tester.tap(find.text('Search').last);
        await tester.pump(const Duration(milliseconds: 200));

        await tester.tap(find.text('Watch Log'));
        await tester.pump(const Duration(milliseconds: 200));

        await tester.tap(find.text('Settings').last);
        await tester.pump(const Duration(milliseconds: 200));
      },
    );
  });
}
