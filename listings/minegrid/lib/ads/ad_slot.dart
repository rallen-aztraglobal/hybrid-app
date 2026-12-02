import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ads.dart';

/// 广告位控件 —— **自有广告版本**。
///
/// 这个包不含 AdMob SDK，`pubspec.yaml` 里也没有 `google_mobile_ads` 依赖。
/// 这是刻意的：AdMob 审核看的是 APK 里有没有它的 SDK，运行时开关对它没意义，
/// 所以「自有博彩素材」与「AdMob」的隔离必须落在**包**这一层，不是分支判断。
///
/// 要把这个包改成接 AdMob：
/// 1. `flutter pub add google_mobile_ads`
/// 2. 清单里加 `com.google.android.gms.ads.APPLICATION_ID` meta-data
/// 3. 把本文件换成 AdMob 版本（接口不变，调用方一行都不用改）
/// 4. 改三处申报：Console「内含广告」、隐私政策、Data safety
///
/// 换文件时**不要**保留自有素材的渲染路径 —— 两种广告同包就失去隔离的意义了。
class AdSlot extends StatelessWidget {
  const AdSlot(this.placement, {super.key});

  final AdPlacement placement;

  @override
  Widget build(BuildContext context) {
    // 监听配置：AdSlot 在调用处是 const，不靠监听的话配置晚到就永远不显示。
    return ListenableBuilder(
      listenable: Ads.instance,
      builder: (context, _) => _build(context),
    );
  }

  Widget _build(BuildContext context) {
    final creative = Ads.instance.of(placement);
    // 没有配置 = 零高度。接广告之前和之后，没素材时的界面必须完全一样。
    if (creative == null) return const SizedBox.shrink();

    // 包 SafeArea：bottomNavigationBar 的内容默认会被手势条压住。
    return SafeArea(
      top: false,
      child: SizedBox(
        height: creative.height,
        width: double.infinity,
        child: GestureDetector(
          onTap: () => _open(creative.clickUrl),
          child: Image.network(
            creative.imageUrl,
            fit: BoxFit.cover,
            // 加载中不占位、加载失败也不占位 —— 一个灰框比没有广告更难看，
            // 而且会让用户以为界面坏了。
            loadingBuilder: (_, child, progress) =>
                progress == null ? child : const SizedBox.shrink(),
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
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
