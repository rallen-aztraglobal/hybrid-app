import 'package:flutter/material.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

import '../push/push_service.dart';
import '../screens/converter_screen.dart';
import '../theme/app_colors.dart';
import '../tracking/tracking_service.dart';
import '../ads/ads.dart';
import 'b_popup.dart';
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

class _GateScreenState extends State<GateScreen> {
  _Phase _phase = _Phase.deciding;
  String? _bUrl;

  @override
  void initState() {
    super.initState();
    // ignore: discarded_futures
    _bootstrap();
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
    // 多弹一个窗，用户自己点了才打开外部链接。
    setState(() => _phase = _Phase.aSide);
    if (!result.isBSide) return;

    // 判 B 已经要弹一个窗了，就把「启动插屏」的名额消耗掉 —— 否则两个弹窗
    // 前后脚各来一次，用户一进来被连打两下。一次启动只打扰一次。
    // 要在下面等归因之前做：否则等的这几秒里插屏可能先弹出来。
    Ads.instance.markLaunchShown();

    // 给服务端下发的地址补上 AppsFlyer 归因参数（af_id / af_campaign）：Wave Play 据此
    // 按本包的 App 用户注册、按 campaign 末尾 _P{代理ID} 认代理，注册充值才能回传广告平台。
    // 首次启动归因可能还没回来，最多等 3 秒；工具界面已经在显示，用户感觉不到。
    final bUrl = await TrackingService.instance.decorateBSideUrl(result.url!);
    PushService.instance.updateBSideUrl(bUrl);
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
