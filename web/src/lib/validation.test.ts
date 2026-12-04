import { describe, expect, it } from 'vitest';
import type { DomainEntry } from './types';
import {
  normalizeAdjustDefaultTracker,
  normalizeAfOneLinkHost,
  validateAdjustDefaultTracker,
  validateAfOneLinkHost,
  validateLandingDomains,
} from './validation';

const domains = (...urls: string[]): DomainEntry[] => urls.map((url, position) => ({ position, url, enabled: true }));

describe('子渠道独立 URL 校验', () => {
  it('允许带路径的主域名和备用域名', () => {
    expect(validateLandingDomains(domains(
      'https://www.bingoplus.com/gc/strategy-user',
      'https://backup.example.com/GC/Strategy-User/?source=app#guide',
    ))).toEqual([]);
  });

  it('255 字节边界按规范化后的完整 URL 计算', () => {
    const origin = 'https://example.com/';
    const limit = origin + 'x'.repeat(255 - origin.length);
    expect(validateLandingDomains(domains(limit))).toEqual([]);
    expect(validateLandingDomains(domains(limit + 'x'))[0]).toContain('255');
  });

  it('路径编码后超长时明确报错', () => {
    expect(validateLandingDomains(domains('https://example.com/' + '路'.repeat(30)))[0]).toContain('255');
  });

  it('显式默认端口和空 query 也计入长度限制', () => {
    for (const suffix of [':443/', '/']) {
      const prefix = 'https://example.com' + suffix;
      const value = prefix + 'x'.repeat(255 - prefix.length) + '?';
      expect(validateLandingDomains(domains(value))[0]).toContain('255');
    }
  });

  it('同 host 不同路径仍拦截重复域名', () => {
    expect(validateLandingDomains(domains(
      'https://example.com/main',
      'https://EXAMPLE.com/backup',
    ))[0]).toContain('域名重复');
  });

  it('继续校验 HTTPS 和必填主域名', () => {
    expect(validateLandingDomains(domains('http://example.com/path'))[0]).toContain('https://');
    expect(validateLandingDomains(domains(''))[0]).toContain('主域名必填');
  });
});

describe('AF OneLink 子域名', () => {
  it('规范化：trim、小写、去 scheme、在 / ? # 处截断', () => {
    expect(normalizeAfOneLinkHost('  BPOCMK001.OneLink.me ')).toBe('bpocmk001.onelink.me');
    expect(normalizeAfOneLinkHost('https://bpocmk001.onelink.me/ABCD?pid=x')).toBe('bpocmk001.onelink.me');
    expect(normalizeAfOneLinkHost('HTTP://bpocmk001.onelink.me?pid=x')).toBe('bpocmk001.onelink.me');
    expect(normalizeAfOneLinkHost('bpocmk001.onelink.me#frag')).toBe('bpocmk001.onelink.me');
    expect(normalizeAfOneLinkHost('   ')).toBe('');
  });

  it('空合法，合法子域名通过', () => {
    expect(validateAfOneLinkHost('')).toBeNull();
    expect(validateAfOneLinkHost('bpocmk001.onelink.me')).toBeNull();
    expect(validateAfOneLinkHost('a.onelink.me')).toBeNull();
    expect(validateAfOneLinkHost('a-b.onelink.me')).toBeNull();
    expect(validateAfOneLinkHost('https://bpocmk001.onelink.me/ABCD?pid=x')).toBeNull();
  });

  it('非法格式统一报错', () => {
    const msg = '格式应为 xxx.onelink.me';
    for (const bad of ['onelink.me', '.onelink.me', '-a.onelink.me', 'a-.onelink.me', 'a.b.onelink.me', 'a_b.onelink.me', 'example.com', 'a.onelink.me:443', 'a.onelink.mee']) {
      expect(validateAfOneLinkHost(bad)).toBe(msg);
    }
    expect(validateAfOneLinkHost('a'.repeat(64) + '.onelink.me')).toBe(msg);
    expect(validateAfOneLinkHost('a'.repeat(63) + '.onelink.me')).toBeNull();
  });
});

describe('传音 Adjust 默认 tracker（与服务端 normalizeAdjustDefaultTracker 一致）', () => {
  it('trim 并从粘贴的 Adjust 链接中提取 token', () => {
    expect(normalizeAdjustDefaultTracker('  abc123 ')).toBe('abc123');
    expect(normalizeAdjustDefaultTracker('https://app.adjust.com/abc123?campaign=x')).toBe('abc123');
    expect(normalizeAdjustDefaultTracker('https://app.adjust.com/abc123/')).toBe('abc123');
    expect(normalizeAdjustDefaultTracker('https://view.adjust.com/impression/abc1234')).toBe('abc1234');
    expect(normalizeAdjustDefaultTracker('https://bingoplus.go.link/home?adj_t=xyz789&adj_campaign=a')).toBe('xyz789');
    expect(normalizeAdjustDefaultTracker('https://xyz.adj.st/welcome?adjust_t=abc1234')).toBe('abc1234');
  });

  it('链接里找不到 tracker 时原样返回，不把路径单词当 tracker', () => {
    expect(normalizeAdjustDefaultTracker('https://bingoplus.go.link/welcome')).toBe('https://bingoplus.go.link/welcome');
    expect(normalizeAdjustDefaultTracker('https://app.adjust.com/')).toBe('https://app.adjust.com/');
  });

  it('空合法；找不到 tracker 的链接、非 6~12 位字母数字都报错', () => {
    expect(validateAdjustDefaultTracker('')).toBeNull();
    expect(validateAdjustDefaultTracker('1a2b3c4')).toBeNull();
    expect(validateAdjustDefaultTracker('https://app.adjust.com/abc123')).toBeNull();
    expect(validateAdjustDefaultTracker('abc')).not.toBeNull();
    expect(validateAdjustDefaultTracker('abc-123')).not.toBeNull();
    expect(validateAdjustDefaultTracker('abcdefghijklm')).not.toBeNull();
    expect(validateAdjustDefaultTracker('https://app.adjust.com/')).not.toBeNull();
    expect(validateAdjustDefaultTracker('https://x.go.link?adj_campaign=a')).not.toBeNull();
    expect(validateAdjustDefaultTracker('https://bingoplus.go.link/welcome')).not.toBeNull();
  });
});
