import type { ListingAds } from './types';
import { AD_PLACEMENTS, AD_SOURCE_PROVIDER, AD_UNIT_RE, APP_KIND_GAME } from './types';

/**
 * 保存前的本地校验（广告位部分）。服务端同样会校验并报同样的话 ——
 * 这里拦一道是因为「填错一位 AdMob id」在后台当场看出来，比保存成功、
 * 装到手机上发现不出广告强。
 *
 * **只校验界面上配得出来的位**：工具包看不到激励位，就不校验激励位。
 * 服务端那一道照样拦，所以漏不掉。
 */
export function placementErrors(cfg: ListingAds): string | null {
  const isGame = cfg.appKind === APP_KIND_GAME;
  // 同一平台的 AdMob 广告位 id 查重：客户端按 unit id 缓存预加载，两个位共用
  // 同一个 id 会互相抢 —— 一个位放出来，另一个就说「没备好」。
  const seenUnit: Record<string, Record<string, string>> = { android: {}, ios: {} };

  for (const meta of AD_PLACEMENTS) {
    if (meta.gamesOnly && !isGame) continue;
    const p = (cfg.placements ?? []).find((x) => x.id === meta.id);
    if (!p || !p.enabled) continue;

    if (p.source === AD_SOURCE_PROVIDER) {
      for (const [platform, name, v] of [
        ['android', 'Android 广告位 id', p.unitIdAndroid],
        ['ios', 'iOS 广告位 id', p.unitIdIos],
      ] as const) {
        const t = (v ?? '').trim();
        // 留空是合法的：客户端 debug 构建一律用 Google 的测试 id。
        if (!t) continue;
        if (!AD_UNIT_RE.test(t)) {
          return `${meta.label}：${name} 格式不对，应形如 ca-app-pub-1234567890123456/1234567890`;
        }
        const prev = seenUnit[platform][t];
        if (prev) {
          return `${meta.label}：${name} 和「${prev}」填了同一个，两个位会互相抢预加载的广告`;
        }
        seenUnit[platform][t] = meta.label;
      }
    } else {
      const c = p.custom;
      if (!c) return `${meta.label}：选了自有素材，但没填内容`;

      if (meta.format === 'banner') {
        // 横幅上画不下标题正文，但没有图就是个空白条。
        if (!(c.imageUrl ?? '').trim()) {
          return `${meta.label}：自有横幅必须填图片地址`;
        }
        const h = c.bannerHeight ?? 0;
        if (h !== 0 && (h < 24 || h > 320)) {
          return `${meta.label}：横幅高度需在 24–320 之间（0 = 客户端默认 50）`;
        }
      } else if (!c.title.trim() || !c.body.trim()) {
        return `${meta.label}：选了自有素材，标题和正文都要填`;
      }

      for (const [name, v] of [
        ['素材图片地址', c.imageUrl],
        ['落地地址', c.ctaUrl],
      ] as const) {
        const t = (v ?? '').trim();
        if (t && !t.startsWith('https://')) return `${meta.label}：${name}必须以 https:// 开头`;
      }
      if ((c.ctaLabel ?? '').trim() && !(c.ctaUrl ?? '').trim()) {
        return `${meta.label}：填了按钮文案但没填落地地址`;
      }
      // 和弹窗同口径：不在白名单里的地址，客户端根本不画按钮。
      const cta = (c.ctaUrl ?? '').trim();
      if (cta) {
        let host = '';
        try {
          host = new URL(cta).hostname.toLowerCase();
        } catch {
          return `${meta.label}：落地地址不是合法的网址`;
        }
        if (!(cfg.webviewAllowlist ?? []).map((h) => h.toLowerCase()).includes(host)) {
          return `${meta.label}：落地地址的域名 ${host} 不在应用内 WebView 白名单里，加进白名单才会显示按钮`;
        }
      }
      const skip = c.skipAfterSeconds ?? 0;
      if (skip < 0 || skip > 30) return `${meta.label}：跳过倒计时需在 0–30 秒之间`;
    }

    for (const [name, v, hi] of [
      ['每多少次动作出一次', p.everyNActions ?? 0, 100],
      ['两次之间至少隔（秒）', p.minSecondsBetween ?? 0, 86400],
      ['每天最多出几次', p.maxPerDay ?? 0, 100],
    ] as const) {
      if (v < 0 || v > hi) return `${meta.label}：「${name}」需在 0–${hi} 之间`;
    }
  }
  return null;
}
