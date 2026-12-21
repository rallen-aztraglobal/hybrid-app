import { describe, expect, it } from 'vitest';
import { placementErrors } from './adPlacementCheck';
import type { AdPlacement, ListingAds } from './types';

/**
 * 这些错都有同一个共性：**保存成功、App 里却没反应**。
 * 服务端也会拦，但等到那时运营已经点了保存、以为配好了。所以本地这道闸要钉死。
 */
const base = (placements: AdPlacement[], allowlist: string[] = []): ListingAds =>
  ({
    popup: {},
    appKind: 'tool',
    adsEnabled: true,
    webviewAllowlist: allowlist,
    placements,
  }) as unknown as ListingAds;

/** 同上，但是游戏包 —— 激励位只有游戏包配得出来。 */
const game = (placements: AdPlacement[], allowlist: string[] = []): ListingAds =>
  ({ ...base(placements, allowlist), appKind: 'game' }) as ListingAds;

const ADMOB = 'ca-app-pub-3940256099942544/6300978111';

describe('广告位本地校验', () => {
  it('没配 / 没开的位不校验', () => {
    expect(placementErrors(base([]))).toBeNull();
    expect(
      placementErrors(base([{ id: 'home_banner', enabled: false, source: 'provider', unitIdAndroid: '乱填' }])),
    ).toBeNull();
  });

  it('AdMob id 留空是合法的（开发期用测试 id）', () => {
    expect(placementErrors(base([{ id: 'home_banner', enabled: true, source: 'provider' }]))).toBeNull();
  });

  it('AdMob id 形状不对要拦住', () => {
    const e = placementErrors(
      base([{ id: 'home_banner', enabled: true, source: 'provider', unitIdAndroid: 'ca-app-pub-123/456' }]),
    );
    expect(e).toContain('格式不对');
  });

  it('合法的 AdMob id 放行', () => {
    expect(
      placementErrors(base([{ id: 'home_banner', enabled: true, source: 'provider', unitIdAndroid: ADMOB }])),
    ).toBeNull();
  });

  it('自有素材缺标题正文要拦住', () => {
    const e = placementErrors(
      base([{ id: 'interstitial_periodic', enabled: true, source: 'custom', custom: { title: '', body: 'x' } }]),
    );
    expect(e).toContain('标题和正文');
  });

  it('落地地址的域名不在白名单里要拦住 —— 客户端根本不画按钮', () => {
    const e = placementErrors(
      base([
        {
          id: 'interstitial_periodic',
          enabled: true,
          source: 'custom',
          custom: { title: 'T', body: 'B', ctaLabel: 'Play', ctaUrl: 'https://www.waveplay.games/?palcode=1' },
        },
      ]),
    );
    expect(e).toContain('不在应用内 WebView 白名单里');
  });

  it('域名进了白名单就放行', () => {
    expect(
      placementErrors(
        base(
          [
            {
              id: 'interstitial_periodic',
              enabled: true,
              source: 'custom',
              custom: { title: 'T', body: 'B', ctaLabel: 'Play', ctaUrl: 'https://www.waveplay.games/?palcode=1' },
            },
          ],
          ['www.waveplay.games'],
        ),
      ),
    ).toBeNull();
  });

  it('有按钮文案没地址要拦住', () => {
    const e = placementErrors(
      base([
        {
          id: 'interstitial_periodic',
          enabled: true,
          source: 'custom',
          custom: { title: 'T', body: 'B', ctaLabel: 'Play' },
        },
      ]),
    );
    expect(e).toContain('没填落地地址');
  });

  it('http 地址要拦住', () => {
    const e = placementErrors(
      base([
        {
          id: 'interstitial_periodic',
          enabled: true,
          source: 'custom',
          custom: { title: 'T', body: 'B', imageUrl: 'http://x.com/a.png' },
        },
      ]),
    );
    expect(e).toContain('https://');
  });

  it('频控越界要拦住', () => {
    const e = placementErrors(
      base([{ id: 'interstitial_periodic', enabled: true, source: 'provider', maxPerDay: 101 }]),
    );
    expect(e).toContain('0–100');
  });

  it('跳过倒计时越界要拦住', () => {
    const e = placementErrors(
      base([
        {
          id: 'interstitial_exit',
          enabled: true,
          source: 'custom',
          custom: { title: 'T', body: 'B', skipAfterSeconds: 31 },
        },
      ]),
    );
    expect(e).toContain('0–30');
  });

  /**
   * 工具包界面上看不到激励位，本地就不校验它。拦一个配不出来的位没有意义，
   * 而服务端那一道会直接拒绝保存，漏不掉。
   */
  it('工具包不校验激励位，游戏包校验', () => {
    const bad: AdPlacement[] = [
      { id: 'rewarded_continue', enabled: true, source: 'provider', unitIdAndroid: '乱填' },
    ];
    expect(placementErrors(base(bad))).toBeNull();
    expect(placementErrors(game(bad))).toContain('格式不对');
  });

  /**
   * 两个位填同一个 AdMob 广告位 id 会互相抢：客户端的预加载缓存按 unit id 存，
   * 一个位放出来，另一个就说「没备好」。装到手机上才会发现，所以在这里拦。
   */
  it('两个位共用同一个 AdMob id 要拦住', () => {
    const e = placementErrors(
      base([
        { id: 'interstitial_periodic', enabled: true, source: 'provider', unitIdAndroid: ADMOB },
        { id: 'interstitial_exit', enabled: true, source: 'provider', unitIdAndroid: ADMOB },
      ]),
    );
    expect(e).toContain('互相抢');
  });

  it('同一个位的 Android 和 iOS 填同值不算冲突', () => {
    expect(
      placementErrors(
        base([
          { id: 'home_banner', enabled: true, source: 'provider', unitIdAndroid: ADMOB, unitIdIos: ADMOB },
        ]),
      ),
    ).toBeNull();
  });

  /** 横幅上画不下标题正文，但没有图就是个空白条。 */
  it('自有横幅必须有图，标题正文可以空', () => {
    expect(
      placementErrors(
        base([{ id: 'home_banner', enabled: true, source: 'custom', custom: { title: '', body: '' } }]),
      ),
    ).toContain('必须填图片地址');
    expect(
      placementErrors(
        base([
          {
            id: 'home_banner',
            enabled: true,
            source: 'custom',
            custom: { title: '', body: '', imageUrl: 'https://cdn.example.com/b.png' },
          },
        ]),
      ),
    ).toBeNull();
  });

  it('自有横幅的高度越界要拦住', () => {
    const mk = (bannerHeight: number) =>
      base([
        {
          id: 'home_banner',
          enabled: true,
          source: 'custom',
          custom: { title: '', body: '', imageUrl: 'https://cdn.example.com/b.png', bannerHeight },
        },
      ]);
    expect(placementErrors(mk(23))).toContain('24–320');
    expect(placementErrors(mk(321))).toContain('24–320');
    expect(placementErrors(mk(0))).toBeNull(); // 0 = 用客户端默认
    expect(placementErrors(mk(50))).toBeNull();
  });
});
