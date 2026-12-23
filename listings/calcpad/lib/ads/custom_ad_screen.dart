import 'dart:async';

import 'package:flutter/material.dart';

import '../gate/web_screen.dart';
import '../core/url_policy.dart';
import 'ad_theme.dart';
import 'ad_placement.dart';

/// 自有素材位的全屏广告 —— 对齐 goldenjoker 的 `custom_ad_screen.dart`。
///
/// 和 `lib/popups/popup_modal.dart` 那张卡片的区别：这个是**全屏**、有倒计时，
/// 倒计时走完才出现关闭键；挂在激励位上时，等满那几秒就算拿到奖励。
///
/// **「广告」角标是必须的，别删。** Play 要求自有推广内容可被识别为广告；
/// 一个看起来像 App 自身功能的全屏页面，点进去却是外部落地页，正是
/// 《干扰性广告》里点名的那种。角标 + 真关闭键 + 单独标注的 CTA，
/// 这三样凑齐才是合规的形状。
///
/// CTA 只开白名单内的地址，且只在应用内 WebView 打开（ADR-0014）。
/// 白名单由服务端下发、客户端零内置。
class CustomAdScreen extends StatefulWidget {
  const CustomAdScreen({
    super.key,
    required this.ad,
    required this.rewarded,
    required this.allowlist,
  });

  final AdCustomCreative ad;
  final bool rewarded;
  final Set<String> allowlist;

  @override
  State<CustomAdScreen> createState() => _CustomAdScreenState();
}

class _CustomAdScreenState extends State<CustomAdScreen> {
  late int _left = widget.ad.skipAfterSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _left--);
      if (_left <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = widget.ad;
    final done = _left <= 0;
    final image = ad.imageUrl;
    final ctaAllowed =
        ad.ctaLabel != null && UrlPolicy.allows(ad.ctaUrl, widget.allowlist);

    return PopScope(
      // 倒计时期间返回键不生效 —— 和关闭键同一条规则，不搞「返回能跳过、
      // 关闭键不能」这种不一致。
      canPop: done,
      child: Scaffold(
        backgroundColor: AdTheme.background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const _AdTag(),
                    const Spacer(),
                    if (done)
                      IconButton(
                        icon: const Icon(Icons.close),
                        color: AdTheme.mutedText,
                        tooltip: widget.rewarded
                            ? 'Close and collect'
                            : 'Close ad',
                        onPressed: () => Navigator.of(context).pop(true),
                      )
                    else
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          widget.rewarded
                              ? 'Reward in $_left s'
                              : 'Skip in $_left s',
                          style: const TextStyle(
                            fontSize: 14,
                            color: AdTheme.mutedText,
                          ),
                        ),
                      ),
                  ],
                ),
                const Spacer(),
                if (image != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Image.network(
                        image,
                        fit: BoxFit.cover,
                        // 图挂了就空着，不画占位块 —— 一个灰方块比没有更像坏掉。
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                Text(
                  ad.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AdTheme.primaryText,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  ad.body,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.4,
                    color: AdTheme.mutedText,
                  ),
                ),
                const Spacer(),
                if (ctaAllowed)
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AdTheme.accent,
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => WebScreen(url: ad.ctaUrl!),
                      ),
                    ),
                    child: Text(ad.ctaLabel!),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 「广告」角标。合规要求，见类文档。
class _AdTag extends StatelessWidget {
  const _AdTag();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AdTheme.badge,
        borderRadius: BorderRadius.circular(4),
      ),
      child: const Text(
        'Ad',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
          color: AdTheme.mutedText,
        ),
      ),
    );
  }
}
