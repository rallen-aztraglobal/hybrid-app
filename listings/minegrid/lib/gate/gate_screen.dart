import 'package:flutter/material.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

import '../push/push_service.dart';
import '../screens/game_screen.dart';
import '../theme/app_colors.dart';
import '../tracking/tracking_service.dart';
import '../ads/ad_service.dart';
import '../ads/admob_provider.dart';
import 'b_popup.dart';
import 'gate_service.dart';
import 'web_screen.dart';

/// 启动闸：App 的真正入口。启动即请求服务端 AB 面判定，据结果决定进 A 面（游戏本体）
/// 还是 B 面（服务端下发的 web）。判定完成前显示与游戏同底色的加载页，避免白屏。
///
/// 安全默认：判定进行中、失败、或结果非 B，一律进 A 面 —— 即游戏本体（[GameScreen]），
/// 游戏侧代码对网关零感知。
class GateScreen extends StatefulWidget {
  const GateScreen({super.key});

  @override
  State<GateScreen> createState() => _GateScreenState();
}

/// bSide 这一档**已经走不到了** —— 本包改成判 B 弹窗、用户点了才外开。
/// 保留它和下面的 WebScreen 分支，是为了要退回「整屏跳 B 面」时改一行就行。
enum _Phase { deciding, aSide, bSide }

class _GateScreenState extends State<GateScreen> {
  _Phase _phase = _Phase.deciding;
  String? _bUrl;

  @override
  void initState() {
    super.initState();
    // ignore: discarded_futures
    _bootstrap();
  }

  /// 广告初始化：读频控计数 + 跑 AdMob 的同意书流程（UMP 可能要弹一个对话框）。
  /// 和判定并行跑，**绝不等它** —— 同意书是用户交互，等它就等于把启动页卡住。
  late final Future<void> _adsReady = AdService.instance.init(
    provider: AdMobProvider(),
    // 把广告埋点接到本包的 AppsFlyer 上。`lib/ads/` 不认识 TrackingService，
    // 这一行是两者唯一的接缝。
    onEvent: TrackingService.instance.logAd,
  );

  /// 预热要等两件事都好：配置到了（GateService 解析时就喂给了 AdService）、
  /// SDK 初始化完。失败就算了，少一次预加载而已。
  Future<void> _warmUpAds() async {
    try {
      await _adsReady;
    } catch (_) {
      return;
    }
    AdService.instance.warmUp();
  }

  Future<void> _bootstrap() async {
    // 归因初始化不阻塞判定：A/B 都要初始化，失败也不影响启动。
    unawaitedInit();

    final tz = await _localTimezone();
    final result = await const GateService().evaluate(timezone: tz);

    // 带本次判定结果注册推送 token（后端据 gateMode 只推 B 面设备）。不阻塞 UI。
    // ignore: discarded_futures
    PushService.instance.registerWithGateMode(
      result.isBSide ? 'B' : 'A',
      bUrl: result.url,
    );

    // 配置已应用，这时才知道有哪些位，可以开始预热。不等它完成。
    // ignore: discarded_futures
    _warmUpAds();

    if (!mounted) return;

    // **这个包不再整屏跳 B 面**：判 A 判 B 都先进本体，判 B 只是在上面
    // 多弹一个窗，用户自己点了才打开外部链接。
    setState(() => _phase = _Phase.aSide);
    if (!result.isBSide) return;

    // 给服务端下发的地址补上 AppsFlyer 归因参数（af_id / af_campaign）：Wave Play 据此
    // 按本包的 App 用户注册、按 campaign 末尾 _P{代理ID} 认代理，注册充值才能回传广告平台。
    // 首次启动归因可能还没回来，最多等 3 秒；游戏界面已经在显示，用户感觉不到。
    final bUrl = await TrackingService.instance.decorateBSideUrl(result.url!);
    try {
      if (!mounted) return;

      // 弹窗出现即算「进入 B 面」，和原先整屏跳转时的口径一致。
      await TrackingService.instance.onEnterBSide();
      if (!mounted) return;

      final opened = await BPopup.show(
        context,
        bUrl,
        title: result.popupTitle,
        body: result.popupBody,
        imageUrl: result.popupImageUrl,
        countdownSeconds: result.popupCountdownSeconds,
      );
      // 用户真的点了并成功唤起浏览器才补发 OpenBLanding；关掉弹窗不发。
      if (opened) await TrackingService.instance.onOpenBLanding();
    } finally {
      // 弹窗走完（B 面已打开或没打开）才放行排队的推送（冷启点通知那条）：弹窗倒计时到点会自动打开
      // B 面首页，推送页先开的话会被压在下面。任何提前 return 也都要走到这里，否则那条推送永远不开。
      PushService.instance.updateBSideUrl(bUrl);
    }
  }

  /// 触发归因 SDK 初始化，不等待其完成。
  void unawaitedInit() {
    // ignore: discarded_futures
    TrackingService.instance.init();
  }

  /// 取本机 IANA 时区名（如 Asia/Manila）。失败返回空串——时区是服务端的可选收紧条件，
  /// 空串时若服务端未配时区白名单不受影响；配了则该设备判 A（安全侧）。
  Future<String> _localTimezone() async {
    try {
      return await FlutterTimezone.getLocalTimezone();
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    // 判定完成切 A/B 面时淡入，不生硬跳变（对齐 decktallypro setRoot 的 0.25s cross dissolve）。
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: _current(),
    );
  }

  Widget _current() {
    switch (_phase) {
      case _Phase.aSide:
        return const GameScreen();
      case _Phase.bSide:
        return WebScreen(url: _bUrl!);
      case _Phase.deciding:
        return const _LoadingScreen();
    }
  }
}

/// 判定期加载页。底色沿用游戏的 AppColors.background，判定结束切到游戏时背景不跳变。
class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(color: AppColors.background),
        child: Center(
          child: SizedBox(
            width: 40,
            height: 40,
            // 用游戏的强调色，与本体的视觉语言一致。
            child: CircularProgressIndicator(color: AppColors.accent),
          ),
        ),
      ),
    );
  }
}
