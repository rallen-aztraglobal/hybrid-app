import 'package:flutter/material.dart';

import 'ad_theme.dart';

/// 等待指示。激励视频是用户自己点的，万一没预加载好、必须现拉一条，
/// 屏幕上得有东西告诉他「在加载」—— 否则点完按钮好几秒毫无反应，看起来就是卡死。
///
/// 插屏不走这里：插屏不是用户点出来的，没备好就直接跳过（见 AdMobProvider）。
Future<T> whileWaitingForAd<T>(
  BuildContext context,
  Future<T> Function() run,
) async {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return run();
  final entry = OverlayEntry(
    builder: (_) => const Stack(
      children: [
        // 挡住点击：加载中再点一次只会多发一次请求。
        ModalBarrier(dismissible: false, color: Color(0x66000000)),
        Center(
          child: SizedBox(
            width: 36,
            height: 36,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: AdTheme.accent,
            ),
          ),
        ),
      ],
    ),
  );
  overlay.insert(entry);
  try {
    return await run();
  } finally {
    entry.remove();
  }
}
