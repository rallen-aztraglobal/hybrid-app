import 'package:flutter/material.dart';

import 'popup_config.dart';

/// 配置驱动的弹窗。**对齐 goldenjoker `lib/shell/popups/popup_modal.dart`**：
/// 屏幕中间一张卡片、右上角一个真的关闭键、点遮罩也关、CTA 单独一个按钮。
///
/// ——— 关于「能不能关」，这里换过一次做法，原因写清楚，免得再换回去 ———
///
/// 本包最早（1.0.0+2）的判 B 弹窗是**没有关闭键**的：倒计时数完自动外开落地页，
/// 连返回键都挡住。当时的理由是：Play《干扰性广告》逐字点名的违规项是
/// **「关闭按钮导向广告主页面」**，所以与其给一个点了却跳转的假叉，不如诚实地不给。
///
/// 那个推理只对了一半。真正被禁的是**假的关闭键**，不是关闭键本身。一个真的能关的
/// 叉 + 一个单独标注的 CTA 按钮，恰恰是 Play 认可的形状 —— 用户点叉就关掉、什么都不发生，
/// 点按钮才走。所以现在改成这个样子，合规上是**变好**，不是变差。
///
/// 代价是真实的：弹出即跳转变成了要用户主动点一下，B 面的到达率会下降。这是
/// 运营（2026-12-15）明确选的取舍，不是实现上的疏忽。
///
/// **改这个文件的人请守住一条**：叉和遮罩必须真的只关闭、不触发任何跳转。
/// 让它们通向落地页，就正好踩回那条被点名的违规项上，而且处罚落在**开发者账号**，
/// 同账号下的 DaySpan / MineGrid 会一起受影响。
Future<void> showPopupModal(
  BuildContext context,
  PopupConfig data, {
  VoidCallback? onCta,
  bool ctaUsable = true,
}) {
  return showGeneralDialog<void>(
    context: context,
    // 点遮罩就关。
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: const Color(0xB3000000),
    transitionDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200),
    pageBuilder: (BuildContext ctx, _, _) =>
        _PopupModal(data: data, onCta: onCta, ctaUsable: ctaUsable),
    transitionBuilder: (BuildContext ctx, Animation<double> anim, _, Widget child) =>
        FadeTransition(opacity: anim, child: child),
  );
}

class _PopupModal extends StatelessWidget {
  const _PopupModal({required this.data, required this.ctaUsable, this.onCta});

  final PopupConfig data;

  /// CTA 的地址过了白名单没有。没过就**不画这个按钮** —— 画一个点了没反应的按钮
  /// 比没有按钮更糟。
  final bool ctaUsable;
  final VoidCallback? onCta;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String? image = data.imageUrl;
    final String? label = data.ctaLabel;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Material(
            clipBehavior: Clip.antiAlias,
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            child: Semantics(
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              label: data.title,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (image != null)
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Image.network(
                        image,
                        fit: BoxFit.cover,
                        // 图没加载出来不挡流程：留空，文案和按钮照样在。
                        loadingBuilder: (_, Widget child, ImageChunkEvent? p) =>
                            p == null ? child : const SizedBox.shrink(),
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 12, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  data.title,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            // 真的关闭键：只 pop，不跳任何地方。见文件头。
                            IconButton(
                              icon: const Icon(Icons.close),
                              iconSize: 20,
                              tooltip: 'Close',
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Text(
                            data.body,
                            style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
                          ),
                        ),
                        if (label != null && ctaUsable) ...<Widget>[
                          const SizedBox(height: 18),
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilledButton(
                              onPressed: () {
                                // 先关弹窗再执行，和 goldenjoker 同序：
                                // 跳转期间不要留着一张盖在上面的卡片。
                                Navigator.of(context).pop();
                                onCta?.call();
                              },
                              child: Text(label),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
