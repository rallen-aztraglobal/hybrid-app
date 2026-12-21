import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../ads/ad_service.dart';
import '../popups/popup_service.dart';
import 'gate_config.dart';

/// B 面 url 是否可用：能解析、且是 http/https、且有主机名。
///
/// 对齐 decktallypro `GateService.parse` 里的 `URL(string:)` 校验 —— 那边解析失败即判 A。
/// Flutter 的 `Uri.tryParse` 比 iOS 宽松（'not a url' 也能解析成一个只有 path 的 Uri），
/// 故这里额外要求 scheme 与 host，免得把一个 WebView 加载不了的地址当成有效 B 面。
bool _isUsableUrl(String raw) {
  if (raw.isEmpty) return false;
  final uri = Uri.tryParse(raw);
  if (uri == null) return false;
  return (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty;
}

/// 网关判定结果。默认构造即「A 面」——任何不确定都应落到这个安全默认值上。
class GateResult {
  const GateResult.aSide()
    : mode = 'A',
      url = null,
      openMode = 'internal',
      popupTitle = null,
      popupBody = null,
      popupImageUrl = null,
      popupCtaLabel = null,
      popupMaxPerDay = 0,
      popupMinSecondsBetween = 0;
  const GateResult.bSide(
    this.url, {
    this.openMode = 'internal',
    this.popupTitle,
    this.popupBody,
    this.popupImageUrl,
    this.popupCtaLabel,
    this.popupMaxPerDay = 0,
    this.popupMinSecondsBetween = 0,
  }) : mode = 'B';

  final String mode;
  final String? url;

  /// B 面打开方式：'internal'=内开（应用内 WebView）/ 'external'=外开（外部浏览器）。
  ///
  /// **2026-12-15 起这个字段重新生效。** 判 B 弹窗对齐 goldenjoker 之后，CTA 的
  /// 打开方式就由它决定：默认内开（应用内 WebView + 域名白名单），运营在 Console 里
  /// 改成外开即生效，客户端不用发版。
  final String openMode;

  /// 判 B 时弹窗的文案、配图与按钮文案，全部可选，服务端 `popup` 段下发。
  /// 不下发就用 PopupService 里的默认文案。
  final String? popupTitle;
  final String? popupBody;
  final String? popupImageUrl;
  final String? popupCtaLabel;

  /// 判 B 弹窗的频次上限（服务端 `popup.frequencyCap` 下发）。
  ///
  /// **默认 0 = 不限**，即维持改版前「每次启动都弹」的行为。把默认值设成 1
  /// 会在下个版本里悄悄砍掉大部分 B 面曝光 —— 要限频是运营在 Console 里配的决定。
  final int popupMaxPerDay;
  final int popupMinSecondsBetween;

  bool get isBSide => mode == 'B' && url != null && _isUsableUrl(url!);

  /// 是否外开（外部浏览器）。判 B 一律先弹窗，这个值决定**点了 CTA 之后**怎么开。
  bool get isExternal => openMode == 'external';
}

/// 调用服务端 AB 面网关。判定全在服务端（按请求真实 IP 查国家 + 时区/IP 规则）；
/// 客户端只上报 platform/bundleId/timezone，从不上报 IP，也从不内置 B 面地址。
///
/// 安全不变量：**任何异常（超时、网络错误、非 200、解析失败）一律返回 A 面**。
/// 与后端 fail-closed 一致——判错成 A 只是少放一个用户，判错成 B 可能放进审核员。
class GateService {
  const GateService();

  Future<GateResult> evaluate({required String timezone}) async {
    final body = jsonEncode(<String, String>{
      'platform': GateConfig.platform,
      'bundleId': GateConfig.bundleId,
      'timezone': timezone,
    });

    // 依次尝试各候选基址，任一成功即返回；全部失败落到 A 面。
    for (final base in GateConfig.apiBases) {
      final result = await _post(base, body);
      if (result != null) return result;
    }
    return const GateResult.aSide();
  }

  /// 向单个基址发一次判定请求。返回 null 表示这个基址不可用（外层继续试下一个）。
  Future<GateResult?> _post(String base, String body) async {
    final uri = Uri.tryParse('$base${GateConfig.gatePath}');
    if (uri == null) return null;

    final client = HttpClient()..connectionTimeout = GateConfig.requestTimeout;
    try {
      final req = await client.postUrl(uri).timeout(GateConfig.requestTimeout);
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(body));

      final resp = await req.close().timeout(GateConfig.requestTimeout);
      if (resp.statusCode != HttpStatus.ok) {
        return const GateResult.aSide();
      }
      final text = await resp
          .transform(utf8.decoder)
          .join()
          .timeout(GateConfig.requestTimeout);
      return _parse(text);
    } on TimeoutException {
      return const GateResult.aSide();
    } on SocketException {
      // 连不上这个基址：返回 null 让外层尝试下一个候选。
      return null;
    } catch (_) {
      return const GateResult.aSide();
    } finally {
      client.close(force: true);
    }
  }

  /// 解析响应体。形状不符一律当 A 面。
  GateResult _parse(String text) {
    try {
      final data = jsonDecode(text);
      if (data is Map) {
        // 弹窗配置与域名白名单：A 面 B 面都应用 —— 判 A 的用户也该能收到
        // 公告类弹窗，那正是把 goldenjoker 那套搬过来的意义。
        PopupService.instance.applyFromGate(
          data['popups'],
          data['webviewAllowlist'],
        );
        // 广告位（AdMob / 自有素材）。白名单两边都从原始值解析，共用
        // UrlPolicy.parseAllowlist —— 自有素材位的 CTA 和弹窗 CTA 过的是同一条
        // 白名单，各写一个解析就会各写错一次。
        //
        // **A/B 的差异在服务端，不在这里。** 判 B 时服务端只下发自有素材位，
        // AdMob 那种（source: provider）一条都不给（见 placementsForBSide）。
        // 客户端照单全收是故意的：规则改了不用重新发版，别在这里再加一层
        // 按 mode 的判断 —— 两处规则早晚会不一致。
        AdService.instance.applyFromGate(
          data['adsEnabled'],
          data['placements'],
          data['webviewAllowlist'],
        );
      }
      if (data is Map && data['mode'] == 'B') {
        final url = data['url'];
        // 非空之外还必须真的能解析成 http(s) 地址，对齐 decktallypro 的
        // `URL(string:)` 校验（解析不出就判 A）。colorstack 只校验非空，一个畸形
        // url 会让内开路径的 Uri.parse 抛 FormatException、B 面白屏；这里前置挡掉，
        // 挡不住的畸形值宁可判 A 也不带着崩。
        if (url is String && _isUsableUrl(url)) {
          // openMode 只认 'external'，其余（含缺省）一律 internal（默认内开）。
          final openMode = data['openMode'] == 'external'
              ? 'external'
              : 'internal';
          // 弹窗文案与配图：服务端可选下发，形状不对就当没给，用默认文案。
          final popup = data['popup'];
          String? s(String k) {
            if (popup is! Map) return null;
            final v = popup[k];
            return (v is String && v.isNotEmpty) ? v : null;
          }

          // 频次上限藏在 popup.frequencyCap 下，和 popups[] 每一条的形状一致。
          int cap(String k, int fallback, int lo, int hi) {
            if (popup is! Map) return fallback;
            final c = popup['frequencyCap'];
            if (c is! Map) return fallback;
            final v = c[k];
            if (v is! num) return fallback;
            final i = v.toInt();
            return (i < lo || i > hi) ? fallback : i;
          }

          return GateResult.bSide(
            url,
            openMode: openMode,
            popupTitle: s('title'),
            popupBody: s('body'),
            popupImageUrl: s('imageUrl'),
            popupCtaLabel: s('ctaLabel'),
            popupMaxPerDay: cap('maxPerDay', 0, 0, 50),
            popupMinSecondsBetween: cap('minSecondsBetween', 0, 0, 86400),
          );
        }
      }
    } catch (_) {
      // 落到 A 面。
    }
    return const GateResult.aSide();
  }
}
