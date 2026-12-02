import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/word_store.dart';
import '../services/quote_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_tab_bar.dart';
import '../widgets/check_in_dialog.dart';
import 'mine_screen.dart';
import 'practice_screen.dart';
import 'vocab_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;
  bool _remindOpen = false;
  bool _waitingReady = false;

  final _pages = const [
    VocabScreen(),
    PracticeScreen(),
    MineScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeRemindCheckIn());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _maybeRemindCheckIn();
    }
  }

  Future<void> _maybeRemindCheckIn() async {
    if (_remindOpen || !mounted) return;
    // 我的 Tab / 个人资料等子页：不弹「今日还未打卡」
    if (_index == 2) return;
    final store = context.read<WordStore>();
    // 等本地词库 ready；打卡状态另拉服务器，避免空 checkInDays 误判未打卡
    if (!store.ready) {
      if (_waitingReady) return;
      _waitingReady = true;
      void listener() {
        if (!store.ready) return;
        store.removeListener(listener);
        _waitingReady = false;
        _maybeRemindCheckIn();
      }

      store.addListener(listener);
      return;
    }

    _remindOpen = true;
    try {
      await store.refreshCheckInsForRemind();
      if (!mounted || _index == 2) return;
      if (!store.shouldShowCheckInRemind) return;
      await Future<void>.delayed(const Duration(milliseconds: 320));
      if (!mounted || _index == 2) return;
      if (!store.shouldShowCheckInRemind) return;
      // 任意二级页（含个人资料/设置）盖住时也不弹
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) return;
      await showCheckInDialog(
        context,
        checkedIn: false,
        onPrimary: () {
          if (!mounted) return;
          setState(() => _index = 1);
        },
      );
    } finally {
      _remindOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final clearance = AppTabBar.clearanceOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    // 键盘弹出时 Tab 被挡住，只留键盘高度，避免多出一块 Tab 等高遮挡
    final bottomPad = keyboard > 0 ? keyboard : clearance;

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      // 禁止整页被键盘顶起，否则悬浮 Tab 会跟着键盘跑
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: Image(
              image: AssetImage(dark ? 'assets/bg-dark.png' : 'assets/bg.png'),
              fit: BoxFit.cover,
              alignment: Alignment.center,
              gaplessPlayback: true,
            ),
          ),
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPad),
              child: IndexedStack(index: _index, children: _pages),
            ),
          ),
          if (keyboard <= 0)
            Align(
              alignment: Alignment.bottomCenter,
              child: AppTabBar(
                index: _index,
                onChanged: (i) {
                  if (i == _index) return;
                  setState(() => _index = i);
                  final slot = switch (i) {
                    0 => QuoteSlots.vocab,
                    1 => QuoteSlots.practice,
                    _ => QuoteSlots.mine,
                  };
                  context.read<QuoteService>().refresh(slot);
                  // 回到词库时拉一次，吃到网页端的增删
                  if (i == 0) {
                    context.read<WordStore>().syncFromRemote();
                  }
                },
              ),
            ),
        ],
      ),
    );
  }
}
