import 'dart:async';

// 本包的 Card 是一张扑克牌，与 Flutter 的 Card 控件重名；这里不用那个控件。
import 'package:flutter/material.dart' hide Card;
import 'package:flutter/services.dart';

import '../logic/baccarat.dart';
import '../logic/roadmap.dart';
import '../storage/prefs_store.dart';
import '../ads/ad_placement.dart';
import '../ads/ad_service.dart';
import '../theme/app_colors.dart';
import '../widgets/bet_fan.dart';
import '../widgets/casino_chip.dart';
import '../widgets/dealer_area.dart';
import '../widgets/result_plaque.dart';
import '../widgets/flying_chips.dart';
import '../widgets/playing_card.dart';
import '../widgets/road_view.dart';
import '../widgets/table_felt.dart';
import 'rules_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  final Shoe _shoe = Shoe(decks: 8);

  int _chips = PrefsStore.startingChips;
  bool _commission = true;
  final List<Outcome> _history = [];

  Bet? _bet;
  int _stake = 0;
  int _chipValue = 25;

  Round? _round;
  double _lastPayout = 0;
  bool _dealing = false;

  /// 各家**已经翻开**的张数。牌局结果一发完就全在 _round 里了，
  /// 但不能一次全摆出来 —— 百家乐的看点正是「先看两张、再看要不要补」。
  /// 这两个计数把揭示过程切成阶段，点数也只按已翻开的牌算。
  /// **摆上桌**的张数：控制画出几张牌（含正在翻的那张）。
  int _shownPlayer = 0;
  int _shownBanker = 0;

  /// **已翻完**的张数：只有这些才计入点数。
  /// 两者必须分开 —— 牌一摆上去就把它算进点数，等于牌背朝上时
  /// 就把答案写在了上面。
  int _countedPlayer = 0;
  int _countedBanker = 0;

  /// 量位置用。飞行动画要知道「从哪个下注区飞到哪个余额牌」，
  /// 这些坐标只能在布局完成后从 RenderBox 取，不能写死。
  final GlobalKey _stackKey = GlobalKey();
  final GlobalKey _balanceKey = GlobalKey();
  final Map<Bet, GlobalKey> _betKeys = {
    Bet.player: GlobalKey(),
    Bet.tie: GlobalKey(),
    Bet.banker: GlobalKey(),
  };

  /// 当前正在飞的那一组筹码（同一时刻最多一组）。
  Widget? _flight;
  Widget? _burst;

  /// 结算后赢家那一侧的高亮呼吸。
  late final AnimationController _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  static const List<int> _chipValues = [5, 25, 100, 500];

  /// 发牌次序 闲庄闲庄，第三张再依次补 —— 动画延迟按这个次序排。
  /// 发牌间隔。单张牌本身要 1.18 秒（见 PlayingCard.duration），
  /// 所以这里只需错开「开始」的时刻，不必等上一张翻完 ——
  /// 真实牌桌上荷官也是边发边翻，不是一张一张等。
  /// 前四张的落位延迟（闲庄闲庄）。第三张不在这里 —— 它要等
  /// 「看完两张点数」那一拍之后才发，延迟为 0、由阶段控制。
  static const List<Duration> _playerDelays = [
    Duration.zero,
    Duration(milliseconds: 380),
    Duration.zero,
  ];
  static const List<Duration> _bankerDelays = [
    Duration(milliseconds: 190),
    Duration(milliseconds: 570),
    Duration.zero,
  ];

  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void dispose() {
    _glow.dispose();
    _afterHandTimer?.cancel();
    super.dispose();
  }

  Future<void> _restore() async {
    final c = await PrefsStore.instance.loadChips();
    final h = await PrefsStore.instance.loadHistory();
    final com = await PrefsStore.instance.loadCommission();
    if (!mounted) return;
    setState(() {
      _chips = c;
      _history
        ..clear()
        ..addAll(h);
      _commission = com;
    });
  }

  // 启动插屏在 2026-12-18 的统一里**砍掉了**：goldenjoker 没有这个点，而且
  // 启动那一刻已经被判 B 弹窗占着，再叠一个插屏，用户开 App 要连点两次关闭。

  /// 把某个控件的中心换算到 [_stackKey] 那层 Stack 的局部坐标。
  /// 直接用全局坐标会把状态栏和安全区算进去，位置会偏。
  Offset? _centerOf(GlobalKey k) {
    final box = k.currentContext?.findRenderObject() as RenderBox?;
    final stack = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || stack == null || !box.hasSize) return null;
    final g = box.localToGlobal(box.size.center(Offset.zero));
    return stack.globalToLocal(g);
  }

  /// 赢钱时放飞筹码：从赢的那个下注区飞到余额牌。
  void _flyWinnings(Bet bet, int amount, Color color) {
    final from = _centerOf(_betKeys[bet]!);
    final to = _centerOf(_balanceKey);
    if (from == null || to == null) return; // 量不到就安静跳过，不要因为特效崩掉
    setState(() {
      _burst = WinBurst(
        key: UniqueKey(),
        center: from,
        color: color,
        onDone: () {
          if (mounted) setState(() => _burst = null);
        },
      );
      _flight = FlyingChips(
        key: UniqueKey(),
        from: from,
        to: to,
        amount: amount,
        onDone: () {
          if (mounted) setState(() => _flight = null);
        },
      );
    });
  }

  /// 阶段之间的等待。
  Future<void> _wait(Duration d) => Future<void>.delayed(d);

  /// 牌翻到正面朝上的时刻 —— 大约在单张动画的 76%（旋转角越过 π/2 那一下）。
  /// 点数在这个时刻揭晓，早一点会剧透，晚一点会显得迟钝。
  static final Duration _faceUp = Duration(
    milliseconds: (PlayingCard.duration.inMilliseconds * 0.76).round(),
  );

  void _addStake() {
    if (_bet == null || _chips < _chipValue) return;
    setState(() {
      _chips -= _chipValue;
      _stake += _chipValue;
    });
    HapticFeedback.selectionClick();
  }

  void _clearBet() {
    setState(() {
      _chips += _stake;
      _stake = 0;
      _bet = null;
    });
  }

  Future<void> _deal() async {
    if (_bet == null || _stake == 0 || _dealing) return;
    setState(() {
      _dealing = true;
      _round = null;
      _shownPlayer = 0;
      _shownBanker = 0;
      _countedPlayer = 0;
      _countedBanker = 0;
    });
    _glow.reset();

    if (_shoe.needsReshuffle) _shoe.reshuffle();

    // 短暂停顿，让「牌靴准备」有个节拍；之后每张牌自己按延迟落下。
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (!mounted) return;

    final r = dealRound(_shoe);
    final payout = settle(
      bet: _bet!,
      outcome: r.outcome,
      stake: _stake.toDouble(),
      commission: _commission,
    );

    // —— 阶段一：发前四张（闲庄闲庄），等全部翻完 ——
    setState(() {
      _round = r;
      _shownPlayer = 2;
      _shownBanker = 2;
    });
    // 闲家第二张在 380ms 出发、庄家第二张在 570ms 出发，各自翻到正面
    // 的时刻不同 —— 点数就该先亮闲家、后亮庄家，和真实牌桌一致。
    await _wait(_playerDelays[1] + _faceUp);
    if (!mounted) return;
    setState(() => _countedPlayer = 2);
    await _wait(_bankerDelays[1] + _faceUp - (_playerDelays[1] + _faceUp));
    if (!mounted) return;
    setState(() => _countedBanker = 2);
    // 等最后那张彻底落定再进入停顿段
    await _wait(PlayingCard.duration - _faceUp);
    if (!mounted) return;

    // —— 阶段二：停一拍，让人看清两家各几点 ——
    // 天牌时这一拍尤其重要：牌面已经定了，停顿就是「不用补了」的信号。
    await _wait(Duration(milliseconds: r.natural ? 900 : 700));
    if (!mounted) return;

    // —— 阶段三：闲家补牌 ——
    if (r.playerCards.length > 2) {
      setState(() => _shownPlayer = 3);
      await _wait(_faceUp);
      if (!mounted) return;
      setState(() => _countedPlayer = 3);
      await _wait(
        PlayingCard.duration - _faceUp + const Duration(milliseconds: 260),
      );
      if (!mounted) return;
    }

    // —— 阶段四：庄家补牌 ——
    if (r.bankerCards.length > 2) {
      setState(() => _shownBanker = 3);
      await _wait(_faceUp);
      if (!mounted) return;
      setState(() => _countedBanker = 3);
      await _wait(PlayingCard.duration - _faceUp);
      if (!mounted) return;
    }

    final wonBet = _bet!; // 下面会把 _bet 清空，先留住
    setState(() {
      _lastPayout = payout;
      _chips += (_stake + payout).round();
      _history.add(r.outcome);
      _stake = 0;
      _bet = null;
      _dealing = false;
    });
    _glow.forward(from: 0);
    HapticFeedback.lightImpact();

    // 只有真的赢了钱才飞 —— 和局退本金（payout 为 0）不算赢。
    if (payout > 0) {
      final color = switch (r.outcome) {
        Outcome.player => AppColors.player,
        Outcome.banker => AppColors.banker,
        Outcome.tie => AppColors.tie,
      };
      _flyWinnings(wonBet, payout.round(), color);
    }

    // ignore: discarded_futures
    PrefsStore.instance.saveChips(_chips);
    // ignore: discarded_futures
    PrefsStore.instance.saveHistory(_history);

    // 一次「动作」= 一局，供 interstitial_periodic 的 everyNActions 计数。
    AdService.instance.countAction();
    _armAfterHandAds();
  }

  /// 看一次激励广告给多少筹码。
  ///
  /// **写死在客户端，不走后台**：这是游戏数值，不是投放参数。后台能改的是
  /// 「这个位投不投、投什么、多久一次」，给多少筹码跟广告没关系。
  static const int _rewardChips = 500;

  Timer? _afterHandTimer;

  /// 一局结束后的广告时机。顺序有讲究：**先插屏后激励** —— 两个一起弹的话
  /// 用户先看到插屏、关掉、再被要求看广告拿筹码，像连环弹窗。
  ///
  /// 两者都只在局间弹，发牌过程中不会被打断。延迟 2 秒是让用户先看清这局
  /// 是赢是输 —— 牌刚翻开就全屏盖掉，比广告本身更招骂。
  ///
  /// 用可取消的 Timer：界面销毁后还在倒计时、回来拿一个失效的 context 去
  /// push 全屏页，是个真实的 bug。
  void _armAfterHandAds() {
    _afterHandTimer?.cancel();
    _afterHandTimer = Timer(const Duration(seconds: 2), () async {
      if (!mounted) return;
      final shown = await AdService.instance.showInterstitial(
        context,
        AdPlacements.interstitialPeriodic,
      );
      if (shown || !mounted) return; // 这一局不再弹第二个

      // 连最小面额都下不起了才算「筹码耗尽」—— 还剩 3 个筹码但最小注是 5，
      // 对用户来说已经玩不下去了，等到 0 才提示太迟。
      if (_chips >= _chipValues.first) return;

      // 激励位：**真的看完才给筹码**。拿不到广告（没配、频控挡住、素材没加载）
      // 就什么都不发生 —— 用户仍然可以用「Reset」把筹码拿回来，不会卡死。
      final earned = await AdService.instance.showRewarded(
        context,
        AdPlacements.rewardedContinue,
      );
      if (!earned || !mounted) return;
      setState(() => _chips += _rewardChips);
      // ignore: discarded_futures
      PrefsStore.instance.saveChips(_chips);
    });
  }

  bool _exiting = false;

  /// 退出插屏（`interstitial_exit`）。
  ///
  /// **为什么挂在这一层**：`HomeScreen` 是根路由里直接渲染的（见 GateScreen），
  /// 这一层的返回键就是「退出 App」那一下。
  ///
  /// **拿不到广告就立刻退出，不拦人。** 为了放广告把退出键变得不灵，是 Play
  /// 《干扰性广告》点名的做法。
  Future<void> _exitWithAd() async {
    if (_exiting) return; // 连按两下返回不该放两次广告
    _exiting = true;
    try {
      if (mounted) {
        await AdService.instance.showInterstitial(
          context,
          AdPlacements.interstitialExit,
        );
      }
      await SystemNavigator.pop();
    } finally {
      _exiting = false;
    }
  }

  Future<void> _reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceHigh,
        title: const Text(
          'Reset chips?',
          style: TextStyle(color: AppColors.primaryText),
        ),
        content: const Text(
          'Your chip balance goes back to 1,000 and the road is cleared. '
          'Chips have no real-world value.',
          style: TextStyle(color: AppColors.mutedText),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset', style: TextStyle(color: AppColors.gold)),
          ),
        ],
      ),
    );
    if (ok != true) return;

    // 重置前放一次激励广告（rewarded_continue）。
    //
    // **拿不到广告照常重置。** 筹码归零又重置不了，游戏就彻底玩不下去了，
    // 那属于 Play 说的「广告让用户付出代价」，比少一次曝光严重得多。
    // 所以这里不看 showRewarded 的返回值。
    if (!mounted) return;
    await AdService.instance.showRewarded(
      context,
      AdPlacements.rewardedContinue,
    );
    if (!mounted) return;

    setState(() {
      _chips = PrefsStore.startingChips;
      _history.clear();
      _round = null;
      _shownPlayer = 0;
      _shownBanker = 0;
      _countedPlayer = 0;
      _countedBanker = 0;
      _stake = 0;
      _bet = null;
      _shoe.reshuffle();
    });
    // ignore: discarded_futures
    PrefsStore.instance.saveChips(_chips);
    // ignore: discarded_futures
    PrefsStore.instance.saveHistory(_history);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        unawaited(_exitWithAd());
      },
      child: _scaffold(),
    );
  }

  Widget _scaffold() {
    return Scaffold(
      // 底部横幅（home_banner）。**本包只用自有素材**（不装 AdMob SDK），
      // 没内容时渲染成零高度 —— 界面与接广告前完全一致。
      bottomNavigationBar: const _HomeBanner(),
      backgroundColor: AppColors.felt,
      body: Stack(
        key: _stackKey,
        children: [
          TableFelt(
            child: SafeArea(
              child: Column(
                children: [
                  _topBar(),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Column(
                        children: [
                          // 荷官区：筹码盘 + 牌靴 + 弃牌盒
                          DealerArea(
                            remaining: _shoe.remaining,
                            total: _shoe.decks * 52,
                          ),
                          const SizedBox(height: 6),
                          _handsArea(),
                          const SizedBox(height: 10),
                          _resultBanner(),
                          const SizedBox(height: 10),
                          // 路单在上、下注区在下 —— 下注区离筹码盘越近越顺手，
                          // 真实牌桌上也是这个次序。
                          RoadView(results: _history),
                          const SizedBox(height: 5),
                          _statsRow(),
                          const SizedBox(height: 8),
                          _betAreas(),
                          const SizedBox(height: 6),
                        ],
                      ),
                    ),
                  ),
                  _bottomBar(),
                ],
              ),
            ),
          ),
          // 特效层：盖在桌面之上，不挡点击（内部都是 IgnorePointer）
          ?_burst,
          ?_flight,
        ],
      ),
    );
  }

  // ——— 顶栏 ———

  Widget _topBar() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 11, 2),
    child: Row(
      children: [
        // 标题走金色渐变（上亮下暗，像打了光的金属字）。平涂的单色金
        // 在深绿毡面上发闷，渐变一上去立刻有分量。
        ShaderMask(
          shaderCallback: (r) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFCEBB0), AppColors.gold, Color(0xFF9A6C1C)],
            stops: [0, 0.52, 1],
          ).createShader(r),
          child: const Row(
            children: [
              Text(
                'BACCARAT',
                style: TextStyle(
                  fontSize: 16,
                  letterSpacing: 2.6,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              SizedBox(width: 6),
              Text(
                'ROAD',
                style: TextStyle(
                  fontSize: 16,
                  letterSpacing: 2.6,
                  fontWeight: FontWeight.w300,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        _balancePill(),
        const SizedBox(width: 5),
        _roundIcon(
          Icons.help_outline,
          'Rules & payouts',
          () => showRulesSheet(context),
        ),
        const SizedBox(width: 5),
        _roundIcon(Icons.refresh, 'Reset chips', _reset),
      ],
    ),
  );

  /// 顶栏的圆形小按钮。原来是裸 IconButton —— 在毡面上只是两个灰图标，
  /// 既看不出能点，也和金色的标题、余额牌不成一套。
  Widget _roundIcon(IconData icon, String tip, VoidCallback onTap) => Tooltip(
    message: tip,
    child: InkResponse(
      onTap: onTap,
      radius: 24,
      child: Container(
        width: 33,
        height: 33,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black.withValues(alpha: 0.30),
          border: Border.all(color: AppColors.gold.withValues(alpha: 0.28)),
        ),
        child: Icon(
          icon,
          size: 17,
          color: AppColors.gold.withValues(alpha: 0.80),
        ),
      ),
    ),
  );

  /// 余额牌。金边加厚、底色做成渐变并带投影，于是它是「桌上的一块牌子」，
  /// 不再是一个描了边的透明药丸。
  Widget _balancePill() => Container(
    key: _balanceKey,
    padding: const EdgeInsets.fromLTRB(7, 4, 14, 4),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.black.withValues(alpha: 0.54),
          Colors.black.withValues(alpha: 0.30),
        ],
      ),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(
        color: AppColors.gold.withValues(alpha: 0.48),
        width: 1.2,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.38),
          blurRadius: 7,
          offset: const Offset(0, 2),
        ),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CasinoChip(value: 100, size: 22),
        const SizedBox(width: 8),
        // 只给 end：TweenAnimationBuilder 会从「当前显示值」滚到新值。
        // 原来 begin 和 end 都写成当前余额，等于每次都从终点到终点 —— 不会动。
        TweenAnimationBuilder<double>(
          tween: Tween<double>(end: _chips.toDouble()),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) => Text(
            v.round().toString(),
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 17,
              height: 1.1,
              color: Color(0xFFF3D98A),
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    ),
  );

  // ——— 牌区 ———

  Widget _handsArea() {
    final o = _round?.outcome;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _hand(
            'PLAYER',
            AppColors.player,
            _shownCards(_round?.playerCards, _shownPlayer),
            _shownTotal(_round?.playerCards, _countedPlayer),
            _playerDelays,
            won: o == Outcome.player,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _hand(
            'BANKER',
            AppColors.banker,
            _shownCards(_round?.bankerCards, _shownBanker),
            _shownTotal(_round?.bankerCards, _countedBanker),
            _bankerDelays,
            won: o == Outcome.banker,
          ),
        ),
      ],
    );
  }

  Widget _hand(
    String title,
    Color color,
    List<Card>? cards,
    int? total,
    List<Duration> delays, {
    required bool won,
  }) {
    return AnimatedBuilder(
      animation: _glow,
      builder: (_, _) {
        final g = won
            ? (1 - (_glow.value - 0.5).abs() * 2).clamp(0.0, 1.0)
            : 0.0;
        return Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
          decoration: BoxDecoration(
            // 毡面提亮之后，原来那层 22% 黑显得发灰。现在用上浅下深的渐变
            // 而不是一层平涂 —— 平涂只是「变暗的一块」，渐变才像一块有厚度的
            // 板子搁在桌上。赢家一侧的底色还掺进一点本方色。
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.lerp(
                  Colors.black.withValues(alpha: 0.30),
                  color,
                  g * 0.20,
                )!,
                Colors.black.withValues(alpha: 0.50),
              ],
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: Color.lerp(
                AppColors.gold.withValues(alpha: 0.34),
                color,
                g * 0.9,
              )!,
              width: 1 + g * 1.2,
            ),
            boxShadow: [
              // 常驻投影：板子始终离桌面有一点距离
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.32),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
              if (g > 0)
                BoxShadow(
                  color: color.withValues(alpha: 0.34 * g),
                  blurRadius: 20 * g,
                  spreadRadius: 1.5 * g,
                ),
            ],
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 1.5,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                  _scoreBadge(total, color, g),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 76,
                child: Row(
                  children: [
                    for (var i = 0; i < 3; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 5),
                        child: PlayingCard(
                          card: cards != null && i < cards.length
                              ? cards[i]
                              : null,
                          delay: delays[i],
                          width: 48,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 点数徽章。
  ///
  /// 原来点数就是角落里一个裸数字，和标题一样大小量级，看牌的时候眼睛
  /// 不知道该落在哪。改成**带色环的圆牌**：有没有点数一眼可辨（没有时是
  /// 一个空的虚位），出点数时弹一下，赢家那侧环会亮起来。
  Widget _scoreBadge(int? total, Color color, double g) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 280),
    switchInCurve: Curves.easeOutBack,
    transitionBuilder: (child, anim) => ScaleTransition(
      scale: Tween<double>(begin: 0.55, end: 1).animate(anim),
      child: FadeTransition(opacity: anim, child: child),
    ),
    child: Container(
      key: ValueKey(total),
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.3, -0.45),
          colors: total == null
              ? [
                  Colors.white.withValues(alpha: 0.05),
                  Colors.black.withValues(alpha: 0.22),
                ]
              : [
                  Color.lerp(color, Colors.white, 0.26)!,
                  Color.lerp(color, Colors.black, 0.34)!,
                ],
        ),
        border: Border.all(
          color: total == null
              ? AppColors.gold.withValues(alpha: 0.20)
              : Color.lerp(color, Colors.white, 0.35)!.withValues(alpha: 0.85),
          width: 1.4,
        ),
        boxShadow: total == null
            ? null
            : [
                BoxShadow(
                  color: color.withValues(alpha: 0.30 + 0.35 * g),
                  blurRadius: 10 + 10 * g,
                ),
              ],
      ),
      child: Text(
        total == null ? '–' : '$total',
        style: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w900,
          height: 1,
          color: total == null
              ? AppColors.mutedText.withValues(alpha: 0.55)
              : Colors.white,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ),
  );

  /// 只取已翻开的那几张。
  List<Card>? _shownCards(List<Card>? all, int shown) {
    if (all == null || shown == 0) return null;
    return all.take(shown).toList();
  }

  /// 点数按**已翻开的牌**算：前两张时显示两张的点数，补牌落定后才变。
  /// 直接显示最终点数等于提前报答案。
  int? _shownTotal(List<Card>? all, int shown) {
    if (all == null || shown == 0) return null;
    return handTotal(all.take(shown).toList());
  }

  // ——— 结果条 ———

  Widget _resultBanner() {
    final r = _round;

    if (_dealing || r == null) {
      return ResultPlaque(
        text: r == null && !_dealing ? 'PLACE A BET' : 'DEALING',
        color: AppColors.mutedText,
        isResult: false,
      );
    }

    final who = switch (r.outcome) {
      Outcome.player => 'PLAYER WINS',
      Outcome.banker => 'BANKER WINS',
      Outcome.tie => 'TIE',
    };
    final color = switch (r.outcome) {
      Outcome.player => AppColors.player,
      Outcome.banker => AppColors.banker,
      Outcome.tie => AppColors.tie,
    };
    final delta = _lastPayout == 0
        ? (r.outcome == Outcome.tie ? '  ·  BET RETURNED' : '')
        : (_lastPayout > 0
              ? '  ·  +${_lastPayout.round()}'
              : '  ·  ${_lastPayout.round()}');

    return ResultPlaque(
      text: '$who${r.natural ? "  ·  NATURAL" : ""}$delta',
      color: color,
      isResult: true,
    );
  }

  /// 统计行。
  ///
  /// 原来是三个小灰点加一行「SHOE 416」—— 信息都在，但看上去像调试输出。
  /// 现在三个计数做成**本方色的胶囊**，右边的剩余张数配一条**进度条**：
  /// 一靴打到什么程度，不用读数字也看得出来。
  Widget _statsRow() {
    final s = RoadStats.from(_history);
    final total = _shoe.decks * 52;
    final left = (_shoe.remaining / total).clamp(0.0, 1.0);

    Widget pill(String label, int n, Color c) => Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.fromLTRB(7, 3, 9, 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: c.withValues(alpha: 0.42)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: c,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: c.withValues(alpha: 0.7), blurRadius: 5),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Text(
            '$label $n',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.1,
              fontWeight: FontWeight.w700,
              color: Color.lerp(c, Colors.white, 0.45),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );

    return Row(
      children: [
        pill('P', s.player, AppColors.player),
        pill('B', s.banker, AppColors.banker),
        pill('T', s.tie, AppColors.tie),
        const Spacer(),
        Text(
          'SHOE',
          style: TextStyle(
            fontSize: 9.5,
            letterSpacing: 1.4,
            fontWeight: FontWeight.w700,
            color: AppColors.mutedText.withValues(alpha: 0.8),
          ),
        ),
        const SizedBox(width: 6),
        // 剩余量条：满靴金色，发到最后转红，提示快要洗牌了
        SizedBox(
          width: 54,
          height: 5,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: Stack(
              children: [
                Container(color: Colors.black.withValues(alpha: 0.42)),
                FractionallySizedBox(
                  widthFactor: left,
                  child: Container(
                    color: Color.lerp(
                      AppColors.banker,
                      AppColors.gold,
                      left.clamp(0.0, 0.45) / 0.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '${_shoe.remaining}',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppColors.gold,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  // ——— 下注区 ———

  /// 扇形下注区。替掉了原来三个并排的方块 —— 真实百家乐桌上
  /// 下注区是从桌心辐射出来的楔形，那个形状本身就是最强的识别信号。
  Widget _betAreas() => SizedBox(
    height: 158,
    child: BetFan(
      selected: _bet,
      stake: _stake,
      commission: _commission,
      onPick: (b) {
        if (_dealing) return;
        setState(() {
          if (_bet != null && _bet != b) {
            _chips += _stake; // 换区先退回已下的注
            _stake = 0;
          }
          _bet = b;
        });
        _addStake();
      },
    ),
  );

  // ——— 底栏 ———

  Widget _bottomBar() => Container(
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.34),
      border: Border(
        top: BorderSide(color: AppColors.gold.withValues(alpha: 0.20)),
      ),
    ),
    child: Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final v in _chipValues)
              GestureDetector(
                onTap: _chips >= v
                    ? () {
                        setState(() => _chipValue = v);
                        HapticFeedback.selectionClick();
                      }
                    : null,
                child: CasinoChip(
                  value: v,
                  size: 48,
                  selected: _chipValue == v,
                  dimmed: _chips < v,
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            SizedBox(
              width: 88,
              child: OutlinedButton(
                onPressed: _stake == 0 || _dealing ? null : _clearBet,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  side: BorderSide(
                    color: AppColors.gold.withValues(alpha: 0.32),
                  ),
                  foregroundColor: AppColors.mutedText,
                ),
                child: const Text('CLEAR'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: _dealButton()),
          ],
        ),
      ],
    ),
  );

  /// 主按钮。
  ///
  /// 原来是一块平涂的金色 FilledButton —— 整屏最重要的操作，长得却和
  /// 系统默认按钮一样。现在：金色**渐变**（上亮下暗，像抛光的金属）、
  /// 一道斜向高光、金色外发光，按钮上还直接写出这一注下在哪、下了多少，
  /// 玩家不用回头去扇形区确认。
  ///
  /// 没下注时不画金色 —— 禁用态就该看起来按不动。但**不能看不见**：
  /// 整屏最重要的控件，禁用时也得留着轮廓，而且直接写出还差什么，
  /// 比干写一个按不动的「DEAL」有用得多。
  Widget _dealButton() {
    final ready = _bet != null && _stake > 0 && !_dealing;
    final label = _dealing
        ? 'DEALING…'
        : ready
        ? 'DEAL  ·  ${switch (_bet!) {
            Bet.player => 'P',
            Bet.banker => 'B',
            Bet.tie => 'T',
          }} $_stake'
        : _bet == null
        ? 'SELECT A SIDE'
        : 'TAP A CHIP';

    return GestureDetector(
      onTap: ready ? _deal : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: ready
                ? const [Color(0xFFF6DC9B), AppColors.gold, Color(0xFF9D6D1B)]
                : [
                    Colors.white.withValues(alpha: 0.13),
                    Colors.white.withValues(alpha: 0.05),
                    Colors.black.withValues(alpha: 0.12),
                  ],
            stops: const [0, 0.48, 1],
          ),
          border: Border.all(
            color: ready
                ? const Color(0xFFFFEFC2).withValues(alpha: 0.75)
                : AppColors.gold.withValues(alpha: 0.34),
            width: 1.1,
          ),
          boxShadow: ready
              ? [
                  BoxShadow(
                    color: AppColors.gold.withValues(alpha: 0.38),
                    blurRadius: 16,
                    spreadRadius: -1,
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 6,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: ready || _dealing ? 15 : 13,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.2,
            color: ready
                ? const Color(0xFF2A1E04)
                : AppColors.gold.withValues(alpha: 0.62),
          ),
        ),
      ),
    );
  }
}

/// 底部横幅。
///
/// 监听 [AdService]：配置（网关响应）是异步到的，不监听的话这个 const widget
/// 不会重建，横幅就永远不出现。实测踩过。
class _HomeBanner extends StatelessWidget {
  const _HomeBanner();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AdService.instance,
      builder: (context, _) {
        final ad = AdService.instance.banner(AdPlacements.homeBanner);
        if (ad == null) return const SizedBox.shrink();
        return ad;
      },
    );
  }
}
