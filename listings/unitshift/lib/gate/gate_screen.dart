import 'package:flutter/material.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

import '../push/push_service.dart';
import '../screens/converter_screen.dart';
import '../theme/app_colors.dart';
import '../tracking/tracking_service.dart';
import '../popups/popup_config.dart';
import '../ads/admob_provider.dart';
import '../ads/ad_service.dart';
import '../popups/popup_service.dart';
import 'gate_service.dart';
import 'web_screen.dart';

/// 启动闸：App 的真正入口。启动即请求服务端 AB 面判定，据结果决定进 A 面（工具本体）
/// 还是 B 面（服务端下发的 web）。判定完成前显示与工具同底色的加载页，避免白屏。
///
/// 安全默认：判定进行中、失败、或结果非 B，一律进 A 面 —— 即工具本体（[ConverterScreen]），
/// 工具侧代码对网关零感知。
class GateScreen extends StatefulWidget {
  const GateScreen({super.key});

  @override
  State<GateScreen> createState() => _GateScreenState();
}

/// bSide 这一档**已经走不到了** —— 本包改成判 B 弹窗、用户点了才外开。
/// 保留它和下面的 WebScreen 分支，是为了要退回「整屏跳 B 面」时改一行就行。
enum _Phase { deciding, aSide, bSide }

class _GateScreenState extends State<GateScreen> with WidgetsBindingObserver {
  _Phase _phase = _Phase.deciding;
  String? _bUrl;

  /// 弹窗计数文件的读盘。和判定并行跑，到要弹的时候才等它。
  late final Future<void> _popupsReady = PopupService.instance.init();

  /// 广告初始化：读频控计数 + 跑 AdMob 的同意书流程（UMP 可能要弹一个对话框）。
  /// 和判定并行跑，**绝不等它** —— 同意书是用户交互，等它就等于把启动页卡住。
  late final Future<void> _adsReady = AdService.instance.init(
    provider: AdMobProvider(),
    // 把广告埋点接到本包的 AppsFlyer 上。`lib/ads/` 不认识 TrackingService，
    // 这一行是两者唯一的接缝 —— 新包照搬时改这里就行。
    onEvent: TrackingService.instance.logAd,
  );

  @override
  void initState() {
    super.initState();
    // resume 点位要靠生命周期回调，见 didChangeAppLifecycleState。
    WidgetsBinding.instance.addObserver(this);
    // ignore: discarded_futures
    _bootstrap();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// `resume` 点位（对应 goldenjoker 的 free_spins_end）：从后台切回前台。
  ///
  /// 这里会弹两种：服务端 `popups[]` 里挂 `resume` 的公告类弹窗，以及判 B 时
  /// 合成的 `b_side_resume`（见 PopupService.applyBSide）。
  ///
  /// **切回前台包含「从 B 面落地页切回来」**，所以 `b_side_resume` 的节流下限是
  /// 300 秒：用户刚关掉浏览器回到 App 就又被同一张卡片堵住，是最明显的骚扰。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (_phase != _Phase.aSide || !mounted) return;
    // ignore: discarded_futures
    PopupService.instance.maybeShow(context, PopupTrigger.resume);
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

    if (!mounted) return;

    // **这个包不再整屏跳 B 面**：判 A 判 B 都先进工具本体，判 B 只是在上面
    // 多弹一个窗，用户自己点了才打开。
    setState(() => _phase = _Phase.aSide);

    // 配置已应用（GateService 在解析时就喂给了 AdService），这时才知道有哪些位，
    // 可以开始预热。不等它完成。
    // ignore: discarded_futures
    _warmUpAds();

    if (result.isBSide) {
      // 给服务端下发的地址补上 AppsFlyer 归因参数（af_id / af_campaign）：Wave Play 据此
      // 按本包的 App 用户注册、按 campaign 末尾 _P{代理ID} 认代理，注册充值才能回传广告平台。
      // 首次启动归因可能还没回来，最多等 3 秒；工具界面已经在显示，用户感觉不到。
      final bUrl = await TrackingService.instance.decorateBSideUrl(result.url!);
      PushService.instance.updateBSideUrl(bUrl);
      if (!mounted) return;

      // 弹窗出现即算「进入 B 面」，和原先整屏跳转时的口径一致。
      await TrackingService.instance.onEnterBSide();
      if (!mounted) return;

      // B 面合成为 app_open 点位上的一条弹窗，之后走和别的弹窗完全一样的
      // 频次 / 关闭 / 上报 / 打开路径（见 PopupService）。
      PopupService.instance.applyBSide(
        bUrl,
        openMode: result.openMode,
        title: result.popupTitle,
        body: result.popupBody,
        imageUrl: result.popupImageUrl,
        ctaLabel: result.popupCtaLabel,
        maxPerDay: result.popupMaxPerDay,
        minSecondsBetween: result.popupMinSecondsBetween,
      );
    }

    // 计数文件读完才知道今天弹过几次。读盘失败也照弹（退化成只在内存里计数）。
    try {
      await _popupsReady;
    } catch (_) {}
    if (!mounted) return;

    // app_open 和 home 前后脚跑，**弹了一个就不弹另一个** —— 一次启动只打扰一次。
    // 这两个点位由启动闸统一发：A 面首页出现的时刻就是这里切 _Phase.aSide 的时刻，
    // 放到 ConverterScreen 里发的话，判 B 时它会抢在上面那几秒归因之前先弹。
    final shown = await PopupService.instance.maybeShow(
      context,
      PopupTrigger.appOpen,
    );
    if (shown || !mounted) return;
    await PopupService.instance.maybeShow(context, PopupTrigger.home);
  }

  /// 预热插屏与激励视频。
  ///
  /// 必须排在「网关配置已应用」之后 —— 预热要先知道有哪些位、用哪个 unit id。
  /// 同意书没跑完时 provider 还没 ready，预热是空操作；那种情况下第一次插屏
  /// 大概率放不出来（没备好就跳过），这是刻意的取舍：宁可少放一次，
  /// 也不让界面停在那儿等网络。
  Future<void> _warmUpAds() async {
    try {
      await _adsReady;
    } catch (_) {
      return;
    }
    AdService.instance.warmUp();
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
        return const ConverterScreen();
      case _Phase.bSide:
        return WebScreen(url: _bUrl!);
      case _Phase.deciding:
        return const _LoadingScreen();
    }
  }
}

/// 判定期加载页。底色沿用工具的 AppColors.background，判定结束切过去时背景不跳变。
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
            // 用工具的强调色，与本体的视觉语言一致。
            child: CircularProgressIndicator(color: AppColors.accent),
          ),
        ),
      ),
    );
  }
}
