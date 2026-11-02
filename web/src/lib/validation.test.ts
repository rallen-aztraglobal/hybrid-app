import { describe, expect, it } from 'vitest';
import type { DomainEntry } from './types';
import { validateChannelDomains } from './validation';

const domains = (...urls: string[]): DomainEntry[] => urls.map((url, position) => ({ position, url, enabled: true }));

describe('子渠道独立 URL 校验', () => {
  it('允许带路径的主域名和备用域名', () => {
    expect(validateChannelDomains(domains(
      'https://www.bingoplus.com/gc/strategy-user',
      'https://backup.example.com/GC/Strategy-User/?source=app#guide',
    ))).toEqual([]);
  });

  it('255 字节边界按规范化后的完整 URL 计算', () => {
    const origin = 'https://example.com/';
    const limit = origin + 'x'.repeat(255 - origin.length);
    expect(validateChannelDomains(domains(limit))).toEqual([]);
    expect(validateChannelDomains(domains(limit + 'x'))[0]).toContain('255');
  });

  it('路径编码后超长时明确报错', () => {
    expect(validateChannelDomains(domains('https://example.com/' + '路'.repeat(30)))[0]).toContain('255');
  });

  it('显式默认端口和空 query 也计入长度限制', () => {
    for (const suffix of [':443/', '/']) {
      const prefix = 'https://example.com' + suffix;
      const value = prefix + 'x'.repeat(255 - prefix.length) + '?';
      expect(validateChannelDomains(domains(value))[0]).toContain('255');
    }
  });

  it('同 host 不同路径仍拦截重复域名', () => {
    expect(validateChannelDomains(domains(
      'https://example.com/main',
      'https://EXAMPLE.com/backup',
    ))[0]).toContain('域名重复');
  });

  it('继续校验 HTTPS 和必填主域名', () => {
    expect(validateChannelDomains(domains('http://example.com/path'))[0]).toContain('https://');
    expect(validateChannelDomains(domains(''))[0]).toContain('主域名必填');
  });
});
