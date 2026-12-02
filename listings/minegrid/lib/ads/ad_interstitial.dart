import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ads.dart';

/// 插屏广告。右上角先显示一个倒计时数字，数完才变成可点的关闭键。倒计时期间
/// 遮罩和系统返回键都挡住 —— 否则倒计时形同虚设。
///
/// **两种形态，按广告位分**：
///
/// - **启动插屏（[AdPlacement.interstitialLaunch]）→ 屏幕中间一张卡片。**
///   刚进 App 就糊一整屏，用户第一反应是「点错了/被劫持了」，直接退出的不少。
///   居中卡片留出周边的 App 界面，用户知道自己还在哪儿。
/// - **其余（中途、重来）→ 盖满整屏。** 这时用户已经在玩了，知道自己在哪儿，
///   全屏的曝光更好。
///
/// **倒计时一结束，关闭键、遮罩点击、返回键同时恢复。** Play《干扰性广告》真正
/// 禁的是「关不掉」：没有关闭、关闭键极小藏起来、点关闭反而跳落地页、关掉要
/// 付出代价。倒计时之后给真实关闭键是行业标准（AdMob 自家插屏视频用 5 秒），
/// 但**不能留任何「其实关不掉」的状态**，改这个文件时守住这条。
///
/// 时长由服务端 `ads.rules.closeDelaySeconds` 给，客户端上限 15 秒。
class AdInterstitial {
  AdInterstitial._();

  /// 弹一个插屏。调用方负责判断「该不该弹」（见 [Ads.canShowLaunch] 等），
  /// 这里只负责「弹得对不对」。
  static Future<void> show(BuildContext context, AdPlacement placement) async {
    final creative = Ads.instance.of(placement);
    if (creative == null) return;
    if (!context.mounted) return;

    // 启动位居中，其余全屏。见类注释。
    final fullscreen = placement != AdPlacement.interstitialLaunch;

    await showDialog<void>(
      context: context,
      // 倒计时期间不许点遮罩关闭；倒计时结束后由 _Body 自己放开。
      barrierDismissible: false,
      // 居中卡片的遮罩淡一些，让周边的 App 界面还看得见 —— 那正是它不吓人的原因。
      barrierColor: Colors.black.withValues(alpha: fullscreen ? 0.92 : 0.72),
      builder: (c) => _InterstitialBody(
        creative: creative,
        closeDelay: Ads.instance.rules.closeDelaySeconds,
        fullscreen: fullscreen,
      ),
    );
  }
}

class _InterstitialBody extends StatefulWidget {
  const _InterstitialBody({
    required this.creative,
    required this.closeDelay,
    required this.fullscreen,
  });

  final AdCreative creative;
  final int closeDelay;
  final bool fullscreen;

  @override
  State<_InterstitialBody> createState() => _InterstitialBodyState();
}

class _InterstitialBodyState extends State<_InterstitialBody> {
  late int _left = widget.closeDelay;
  Timer? _timer;

  bool get _closable => _left <= 0;

  @override
  void initState() {
    super.initState();
    if (_left > 0) {
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() => _left--);
        if (_left <= 0) t.cancel();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _close() {
    if (!_closable) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // 倒计时期间连系统返回键一起挡住，数完立刻放开。
      canPop: _closable,
      child: widget.fullscreen ? _buildFullscreen() : _buildCard(),
    );
  }

  Widget _buildFullscreen() {
    return Dialog.fullscreen(
      backgroundColor: Colors.transparent,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          _image(),
          Positioned(top: 10, right: 10, child: SafeArea(child: _badge())),
        ],
      ),
    );
  }

  /// 居中卡片：按图片自身比例收缩，最多占屏幕 86% 宽、72% 高。
  /// 关闭键压在卡片右上角内侧 —— 放到卡片外面会贴到屏幕边缘，小屏上够不着。
  Widget _buildCard() {
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: size.width * 0.86,
          maxHeight: size.height * 0.72,
        ),
        child: Stack(
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: _image(fit: BoxFit.contain),
            ),
            Positioned(top: 8, right: 8, child: _badge()),
          ],
        ),
      ),
    );
  }

  Widget _image({BoxFit fit = BoxFit.contain}) {
    // 点图跳落地页。**关闭键不在这块热区里**（它在上层 Stack 里，且自带手势），
    // 不会出现「想关却跳走」。
    return GestureDetector(
      onTap: () {
        Navigator.of(context).pop();
        _open(widget.creative.clickUrl);
      },
      child: Image.network(
        widget.creative.imageUrl,
        fit: fit,
        // 图加载不出来就整个关掉 —— 让用户盯着一块空黑屏数 10 秒是最糟的情况。
        errorBuilder: (c, _, _) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (Navigator.of(c).canPop()) Navigator.of(c).pop();
          });
          return const SizedBox.shrink();
        },
        loadingBuilder: (_, child, progress) => progress == null
            ? child
            : const Center(
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: Colors.white70,
                  ),
                ),
              ),
      ),
    );
  }

  /// 倒计时 → 关闭键。位置固定，不会跳动。
  Widget _badge() {
    return Material(
      color: Colors.black.withValues(alpha: 0.72),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: _closable ? _close : null,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: _closable
                ? const Icon(Icons.close, color: Colors.white, size: 22)
                : Text(
                    '$_left',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // 忽略：打不开不弹错误打扰用户。
    }
  }
}
