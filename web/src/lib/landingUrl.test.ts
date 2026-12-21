import { describe, expect, it } from 'vitest';
import { previewLandingUrl, validateExtraQuery } from './landingUrl';

describe('previewLandingUrl', () => {
  it('与后端 buildLandingURL 同口径', () => {
    expect(previewLandingUrl('https://arenaplus.ph', '1053259', '?a=1')).toBe('https://arenaplus.ph/?palcode=1053259&a=1');
    expect(previewLandingUrl('https://arenaplus.ph/', '1053259', '')).toBe('https://arenaplus.ph/?palcode=1053259');
    expect(previewLandingUrl('https://www.bingoplus.com/gc/strategy-user', '9', '?channel=fb')).toBe(
      'https://www.bingoplus.com/gc/strategy-user?palcode=9&channel=fb',
    );
    expect(
      previewLandingUrl('https://x.com/gc/user%2Fvip?source=app&palcode=old&pal%63ode=old2#guide', '9', 'lang=en'),
    ).toBe('https://x.com/gc/user%2Fvip?source=app&palcode=9&lang=en#guide');
    expect(previewLandingUrl('https://x.com/p?q=1', '', '')).toBe('https://x.com/p?q=1');
    expect(previewLandingUrl('https://x.com', '9', '?tag=中文 x')).toBe('https://x.com/?palcode=9&tag=%E4%B8%AD%E6%96%87%20x');
  });
});

describe('validateExtraQuery', () => {
  it('拦 palcode、缺参数名、悬空 %', () => {
    expect(validateExtraQuery('?channel=fb&lang=en')).toBeNull();
    expect(validateExtraQuery('')).toBeNull();
    expect(validateExtraQuery('?PalCode=1')).toContain('PAL_CODE');
    expect(validateExtraQuery('?pal%63ode=1', 'B 面附加参数', '参考渠道包 PAL_CODE')).toContain('参考渠道包 PAL_CODE');
    expect(validateExtraQuery('?=1')).toContain('缺少参数名');
    expect(validateExtraQuery('?a=100%')).toContain('%25');
    expect(validateExtraQuery('?APPSOURCE=x')).toContain('appSource');
    expect(validateExtraQuery('?appSource=x', 'B 面附加参数', '参考渠道包 PAL_CODE', {})).toBeNull();
  });
});
