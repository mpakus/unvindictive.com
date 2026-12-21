import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'board.dart';
import 'history.dart';
import 'session.dart';
import 'targets.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const Unvindictive());
}

class Unvindictive extends StatelessWidget {
  const Unvindictive({super.key, this.store});
  final LocalHistory? store;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Unvindictive',
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('en')],
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: ink,
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: accent,
            brightness: Brightness.dark,
          ).copyWith(
            primary: accent,
            onPrimary: ink,
            surface: ink,
            surfaceContainerHighest: panel,
          ),
      appBarTheme: const AppBarTheme(
        backgroundColor: ink,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      bottomSheetTheme: const BottomSheetThemeData(backgroundColor: panel),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          side: const BorderSide(color: Color(0xff394655)),
        ),
      ),
      sliderTheme: const SliderThemeData(
        trackHeight: 3,
        thumbShape: RoundSliderThumbShape(enabledThumbRadius: 8),
      ),
    ),
    home: Home(store: store),
  );
}

class Home extends StatefulWidget {
  const Home({super.key, this.store});
  final LocalHistory? store;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  late final store = widget.store ?? LocalHistory();
  TargetProfile target = const TargetProfile();
  @override
  void initState() {
    super.initState();
    _last();
  }

  bool changed = false;
  Future<void> _last() async {
    try {
      final saved = await store.load();
      if (mounted && !changed && saved.isNotEmpty) {
        setState(() => target = saved.first.target);
      }
    } catch (_) {}
  }

  Future<void> _choose() async {
    changed = true;
    final profile = await chooseTarget(context, target);
    if (mounted && profile != null) setState(() => target = profile);
  }

  void _start(bool demo) {
    changed = true;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => SessionPage(store: store, target: target, demo: demo),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const FittedBox(child: Logo()),
      actions: [
        IconButton(
          tooltip: 'Privacy policy',
          icon: const Icon(Icons.privacy_tip_outlined),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const _PrivacyPage()),
          ),
        ),
        IconButton(
          tooltip: 'History',
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => HistoryPage(store: store)),
          ),
          icon: const Icon(Icons.history_rounded, size: 27),
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, c) {
          final preview = math.min(
            390.0,
            math.min(c.maxWidth - 40, math.max(176.0, c.maxHeight - 360)),
          );
          return SingleChildScrollView(
            child: Center(
              child: Container(
                constraints: BoxConstraints(
                  maxWidth: 490,
                  minHeight: c.maxHeight,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'New series',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -1,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      kIsWeb ? 'Manual scoring demo' : 'Paper target  ·  10 m',
                      style: TextStyle(color: muted, fontSize: 16),
                    ),
                    const SizedBox(height: 18),
                    Center(
                      child: SizedBox.square(
                        dimension: preview,
                        child: Semantics(
                          button: true,
                          label: 'Choose a target',
                          child: GestureDetector(
                            onTap: _choose,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                color: const Color(0xfffaf7ed),
                              ),
                              child: Padding(
                                padding: EdgeInsets.all(preview * .065),
                                child: Board(target: target, shots: const []),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Material(
                      color: panel,
                      borderRadius: BorderRadius.circular(16),
                      child: ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        leading: const Icon(Icons.tune_rounded, color: accent),
                        onTap: _choose,
                        title: Text(
                          target.title,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${_mm(target.diameterMm)} mm  ·  ${target.kind == TargetKind.free
                              ? 'Manual scoring'
                              : target.edge
                              ? 'Edge scoring'
                              : 'Center scoring'}',
                          style: const TextStyle(color: muted),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                    ),
                    const SizedBox(height: 15),
                    if (kIsWeb) ...[
                      FilledButton.icon(
                        onPressed: () => _start(true),
                        icon: const Icon(Icons.touch_app_outlined),
                        label: const Text('Start a series'),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Tap to mark hits. Use Cookie settings to keep history between visits. Camera detection is available in the mobile app.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted),
                      ),
                    ] else ...[
                      FilledButton.icon(
                        onPressed: () => _start(false),
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('Open camera'),
                      ),
                      const SizedBox(height: 6),
                      TextButton.icon(
                        onPressed: () => _start(true),
                        icon: const Icon(Icons.touch_app_outlined),
                        label: const Text('Try without a camera'),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 48),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
  String _mm(double value) =>
      value.toString().replaceFirst(RegExp(r'\.0$'), '');
}

class _PrivacyPage extends StatelessWidget {
  const _PrivacyPage();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Privacy policy')),
    body: SafeArea(
      child: FutureBuilder<String>(
        future: DefaultAssetBundle.of(context).loadString('docs/privacy.md'),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: SelectableText(
                'https://github.com/mpakus/unvindictive.com/blob/main/docs/privacy.md',
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final paragraphs = snapshot.requireData.trim().split('\n\n').skip(1);
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  for (final text in paragraphs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: text.startsWith('## ')
                          ? Text(
                              text.substring(3),
                              style: Theme.of(context).textTheme.titleLarge,
                            )
                          : SelectableText(
                              text,
                              style: const TextStyle(
                                height: 1.45,
                                fontSize: 16,
                              ),
                            ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}
