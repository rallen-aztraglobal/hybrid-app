import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// 判 B 时的跳转提示。**只有判 B 的设备会看到**，判 A 的用户完全不知道它存在。
///
/// 形态：屏幕中间一张卡片（不是全屏）+ 倒计时 → **数完自动打开落地页**。
///
/// **故意不给关闭键。** 这是一次有意的取舍：
///
/// - 「必须等满 N 秒」只是限制什么时候走，合规；
/// - 但「给一个打叉、点了却跳落地页」是 Play《干扰性广告》逐字点名的违规项
///   （关闭按钮导向广告主页面），审核一抓一个准，而且处罚落在**开发者账号**上，
///   同账号下的其他包会一起受影响。
///
/// 所以这里选了诚实的强制：**没有关闭键，也不伪装成能关**。改这个文件的人
/// 如果想加一个「X」或「Not now」，请先读完上面这段 —— 加了反而更危险。
///
/// 倒计时期间返回键也挡住，否则倒计时没有意义。跳转发起后立刻关掉本页，
/// 用户从浏览器切回来时看到的是 App 本体，不是一张卡住的卡片。
class BPopup {
  BPopup._();

  /// 返回是否成功唤起了浏览器（用来决定要不要补发 OpenBLanding 归因事件）。
  static Future<bool> show(
    BuildContext context,
    String url, {
    String? title,
    String? body,
    String? imageUrl,
    int countdownSeconds = 5,
  }) async {
    if (!context.mounted) return false;
    final opened = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => _Body(
        url: url,
        title: title,
        body: body,
        imageUrl: imageUrl,
        seconds: countdownSeconds,
      ),
    );
    return opened == true;
  }
}

class _Body extends StatefulWidget {
  const _Body({
    required this.url,
    required this.seconds,
    this.title,
    this.body,
    this.imageUrl,
  });

  final String url;
  final int seconds;
  final String? title;
  final String? body;
  final String? imageUrl;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  late int _left = widget.seconds;
  Timer? _timer;
  bool _fired = false;

  @override
  void initState() {
    super.initState();
    if (_left <= 0) {
      // 配 0 就不等，直接跳。
      WidgetsBinding.instance.addPostFrameCallback((_) => _go());
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) {
        t.cancel();
        _go();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// 打开落地页并关掉本页。**无论浏览器唤起成功与否都要关** ——
  /// 否则用户会卡在一张关不掉的卡片上，那是真正的「关不掉」。
  Future<void> _go() async {
    if (_fired) return;
    _fired = true;
    var ok = false;
    final uri = Uri.tryParse(widget.url);
    if (uri != null) {
      try {
        ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        ok = false;
      }
    }
    if (mounted) Navigator.of(context).pop(ok);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final img = widget.imageUrl;
    return PopScope(
      // 倒计时期间连返回键一起挡住，否则倒计时形同虚设。
      canPop: false,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
        contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
        title: Text(
          widget.title ?? 'One moment',
          style: theme.textTheme.titleMedium,
        ),
        content: GestureDetector(
          // 点卡片可以提前跳，不用等倒计时数完。
          onTap: _go,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(widget.body ?? 'Taking you there…'),
              if (img != null && img.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(
                    img,
                    fit: BoxFit.cover,
                    // 图挂了不挡流程：没有图照样会自动跳。
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    loadingBuilder: (_, child, progress) =>
                        progress == null ? child : const SizedBox.shrink(),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              // 倒计时。**这里没有按钮** —— 只是告诉用户还有几秒。
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  '$_left',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
