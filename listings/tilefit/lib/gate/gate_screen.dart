import 'package:flutter/material.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:url_launcher/url_launcher.dart';

import '../push/push_service.dart';
import '../screens/game_screen.dart';
import '../theme/app_colors.dart';
import '../tracking/tracking_service.dart';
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
    if (result.isBSide) {
      // 给服务端下发的地址补上 AppsFlyer 归因参数（af_id / af_campaign）：Wave Play 据此
      // 按本包的 App 用户注册、按 campaign 末尾 _P{代理ID} 认代理，注册充值才能回传广告平台。
      // 首次启动归因可能还没回来，最多等约 4 秒，这期间仍停在加载页（之后启动读缓存，几乎不等）。
      // 不先进游戏再跳浏览器：玩着玩着突然被切走比多等一会儿更突兀。
      final bUrl = await TrackingService.instance.decorateBSideUrl(result.url!);
      try {
        if (!mounted) return;
        // 进 B 面前补发 AF 标准事件（内部已容错）。内开/外开都算进入 B 面。
        await TrackingService.instance.onEnterBSide();
        if (!mounted) return;
        if (result.isExternal) {
          // 外开：唤起系统浏览器打开 B 面，App 本体展示 A 面（游戏）——既送用户去 B 面，
          // 又让 App 看起来仍是干净游戏。浏览器打不开时静默降级，仍停在 A 面。
          final opened = await _openExternal(bUrl);
          // 确实唤起浏览器成功才补发 OpenBLanding（AF + Adjust）；失败不发。
          if (opened) await TrackingService.instance.onOpenBLanding();
          if (!mounted) return;
          setState(() => _phase = _Phase.aSide);
        } else {
          // 内开：App 内嵌全屏 WebView 打开 B 面（默认，与渠道壳 App 一致）。
          setState(() {
            _bUrl = bUrl;
            _phase = _Phase.bSide;
          });
        }
      } finally {
        // B 面打开之后才放行排队的推送（冷启点通知那条）：先开推送页、紧接着又开 B 面首页的话，
        // 推送页会被压在下面，用户等于白点。任何提前 return 也都要走到这里，否则那条推送永远不开。
        PushService.instance.updateBSideUrl(bUrl);
      }
    } else {
      setState(() => _phase = _Phase.aSide);
    }
  }

  /// 用系统外部浏览器打开 url，返回是否唤起成功。失败（无浏览器、地址非法等）一律吞掉、返回 false：
  /// 此时 App 停在 A 面，属于可接受的降级（不影响审核安全，该设备已判 B）。
  Future<bool> _openExternal(String url) async {
    try {
      final uri = Uri.tryParse(url);
      if (uri == null) return false;
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // 落到 A 面。
      return false;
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
