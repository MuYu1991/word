import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'providers/word_store.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'services/api_service.dart';
import 'services/audio_service.dart';
import 'services/quote_service.dart';
import 'theme/app_theme.dart';
import 'theme/system_ui.dart';

const _startTop = 'assets/start/top.png';
const _startCenter = 'assets/start/center.png';
const _startText = 'assets/start/text.png';
const _startRight = 'assets/start/right.png';
const _startBottom = 'assets/start/bottom.png';

const _startAssets = <String>[
  _startTop,
  _startCenter,
  _startText,
  _startRight,
  _startBottom,
];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await AppSystemUi.applyStyle(AppSystemUi.onLight);
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  // 首帧前解码分层启动图，避免 Image 异步加载时露白
  await _precacheStartAssets();

  final api = ApiService();
  final audio = AudioService();
  final quotes = QuoteService();
  final store = WordStore(api);

  runApp(
    MultiProvider(
      providers: [
        Provider<ApiService>.value(value: api),
        ChangeNotifierProvider<AudioService>.value(value: audio),
        ChangeNotifierProvider<WordStore>.value(value: store),
        ChangeNotifierProvider<QuoteService>.value(value: quotes),
      ],
      child: const WordApp(),
    ),
  );

  unawaited(store.init());
  unawaited(quotes.refreshAll());
}

Future<void> _precacheStartAssets() async {
  await Future.wait(_startAssets.map((asset) async {
    try {
      final data = await rootBundle.load(asset);
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
      );
      await codec.getNextFrame();
    } catch (_) {}
  }));
}

class WordApp extends StatefulWidget {
  const WordApp({super.key});

  @override
  State<WordApp> createState() => _WordAppState();
}

class _WordAppState extends State<WordApp> with WidgetsBindingObserver {
  bool _showSplash = true;
  bool? _wasLoggedIn;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _awaitReadyThenHide());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      final store = context.read<WordStore>();
      if (store.loggedIn) store.syncFromRemote();
      // WordApp 在 MaterialApp 外，用系统亮度，避免 Theme fallback 误判
      AppSystemUi.applyPlatform();
    }
  }

  @override
  void didChangePlatformBrightness() {
    // 系统深浅色切换：必须主动重刷，否则安卓容易卡在白色图标
    AppSystemUi.applyPlatform();
  }

  void _clearStackIfLoggedOut(BuildContext context, WordStore store) {
    final was = _wasLoggedIn;
    _wasLoggedIn = store.loggedIn;
    if (was == true && !store.loggedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final nav = Navigator.maybeOf(context);
        if (nav != null && nav.canPop()) {
          nav.popUntil((route) => route.isFirst);
        }
      });
    }
  }

  Future<void> _awaitReadyThenHide() async {
    final store = context.read<WordStore>();
    final started = DateTime.now();

    if (!store.ready) {
      final done = Completer<void>();
      void listener() {
        if (store.ready && !done.isCompleted) done.complete();
      }

      store.addListener(listener);
      try {
        await done.future.timeout(const Duration(seconds: 20));
      } catch (_) {
        // 超时也进入主界面，由页面自己展示加载态
      } finally {
        store.removeListener(listener);
      }
    }

    final left = const Duration(milliseconds: 800) -
        DateTime.now().difference(started);
    if (left > Duration.zero) {
      await Future<void>.delayed(left);
    }
    if (!mounted) return;
    setState(() => _showSplash = false);
    // 启动图去掉后 edge-to-edge 可能冲掉图标颜色，再同步一次
    AppSystemUi.applyPlatform();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '抽记',
      debugShowCheckedModeBanner: false,
      // 强制中文：粘贴/复制/全选等系统文案
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [
        Locale('zh', 'CN'),
      ],
      localeResolutionCallback: (locale, supported) =>
          const Locale('zh', 'CN'),
      localeListResolutionCallback: (locales, supported) =>
          const Locale('zh', 'CN'),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildLightTheme(),
      darkTheme: buildDarkTheme(),
      themeMode: ThemeMode.system,
      builder: (context, child) {
        // 浅色 → 黑色状态栏图标；深色 → 白色
        final overlay = AppSystemUi.of(context);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          AppSystemUi.applyStyle(overlay);
        });
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlay,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: Consumer<WordStore>(
        builder: (context, store, _) {
          _clearStackIfLoggedOut(context, store);
          return Stack(
            fit: StackFit.expand,
            children: [
              // 主界面 / 登录页在下层，去掉 splash 时不整树闪白
              if (store.ready && store.loggedIn)
                const HomeShell()
              else if (store.ready)
                const LoginScreen()
              else
                const ColoredBox(color: Color(0xFFFFFFFF)),
              if (_showSplash) const _StartSplash(),
            ],
          );
        },
      ),
    );
  }
}

class _StartSplash extends StatelessWidget {
  const _StartSplash();

  static Widget _piece(
    String asset, {
    double? width,
    double? height,
    BoxFit fit = BoxFit.contain,
  }) {
    return Image(
      image: AssetImage(asset),
      width: width,
      height: height,
      fit: fit,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;

    return ColoredBox(
      color: const Color(0xFFFFFFFF),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 左上角装饰（略缩小）
          Positioned(
            top: 0,
            left: 0,
            child: _piece(_startTop, width: w * 0.28),
          ),
          // 底部插画贴底按宽铺满（高度随素材比例）
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _piece(_startBottom, width: w, fit: BoxFit.fitWidth),
          ),
          // 文字右侧贴边装饰（缩小 40%）
          Positioned(
            right: -100,
            top: h * 0.37,
            child: _piece(_startRight, width: w * 0.75 * 0.8),
          ),
          // 中部：图标 + 下方文案（整体下移 10%）
          Positioned(
            left: 0,
            right: 0,
            top: h * 0.28,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _piece(_startCenter, width: w * 0.36),
                SizedBox(height: h * 0.018),
                _piece(_startText, width: w * 0.72),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
