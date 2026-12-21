import type { Channel, ChannelInput, DomainEntry, BrandCode } from './types';
import { validateExtraQuery } from './landingUrl';

/**
 * 校验层 —— 落实 CLAUDE.md 硬护栏 #5 与 ADR-0009（身份唯一性）+ 01-architecture.md §5.7（域名规则）。
 *
 * 前端校验是「即时提示」，后端仍是最终权威（DB 唯一约束 + 保存时探测）。
 * ADR-0009 更正：唯一性以 **applicationId（= 派生）与 (brand, flavor)** 为准；
 * **PAL_CODE 不再全局唯一**（跨品牌可重复），故移除 palCode 全局查重。
 * applicationId 由 `<品牌包前缀>.<flavor>` 派生（表单只读），从构造上保证唯一且与 flavor 一致。
 */

export interface FieldError {
  field: keyof ChannelInput | 'domains';
  message: string;
}

const FLAVOR_RE = /^[a-z][a-z0-9]*$/; // Gradle flavor：小写字母开头，字母数字
const APPID_RE = /^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/; // 反域名包名，至少两段
const PAL_RE = /^\d{6,}$/; // 现网 pal_code 都是长数字串
const SIGNING_KEY_RE = /^[a-z][a-z0-9_-]{0,31}$/; // 签名 key ID：小写字母开头，字母数字/下划线/连字符，≤32 位

const AF_ONELINK_HOST_RE = /^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.onelink\.me$/;

/**
 * AF OneLink 子域名规范化（与服务端一致）：
 * trim + 转小写 → 去掉开头 http(s):// → 在第一个 `/`、`?`、`#` 处截断。
 * 运营可能直接粘贴整条 OneLink 链接（`https://bpocmk001.onelink.me/ABCD?pid=x` → `bpocmk001.onelink.me`）。
 * 纯函数；不做合法性判断（见 validateAfOneLinkHost）。
 */
export function normalizeAfOneLinkHost(raw: string): string {
  let v = (raw ?? '').trim().toLowerCase();
  v = v.replace(/^https?:\/\//, '');
  const cut = v.search(/[/?#]/);
  if (cut >= 0) v = v.slice(0, cut);
  return v;
}

/**
 * AF OneLink 子域名校验：入参可为原始输入，内部先规范化。
 * 空合法（未配置）；非空须匹配 `xxx.onelink.me`。返回错误信息或 null。
 * 跨渠道唯一由服务端校验，此处不查。
 */
export function validateAfOneLinkHost(raw: string): string | null {
  const v = normalizeAfOneLinkHost(raw);
  if (!v) return null;
  return AF_ONELINK_HOST_RE.test(v) ? null : '格式应为 xxx.onelink.me';
}

/** 传音商店（Palm Store）的 store.code（ADR-0022）：这个商店的渠道默认开「传音归因」。 */
export const TRANSSION_STORE_CODE = 'tr';

/** 传音在 AppsFlyer 的预装名称（固定值，服务端对开了传音归因的渠道自动下发，前端只做展示）。 */
export const TRANSSION_AF_PREINSTALL_NAME = 'shalltry_int';

/**
 * 渠道未显式配置「传音归因」时的默认规则（与服务端 model.DefaultTranssionAttribution 一致）：
 * 应用商店为传音即开，其它商店 / 未选商店不开（ADR-0022 修订）。
 */
export function defaultTranssionAttribution(storeCode: string | null | undefined): boolean {
  return storeCode === TRANSSION_STORE_CODE;
}

const ADJUST_TRACKER_RE = /^[A-Za-z0-9]{6,12}$/;

/**
 * Adjust 默认 tracker 规范化（与服务端 normalizeAdjustDefaultTracker 一致）：trim；运营可能粘贴整条链接，
 * 按 trackerFromAdjustUrl 取 token。**链接里找不到 tracker 时原样返回**，交给校验报错——不能退而取路径里的
 * 普通单词（impression / welcome 等），那样会静默存进错误的 tracker。纯函数。
 */
export function normalizeAdjustDefaultTracker(raw: string): string {
  const v = (raw ?? '').trim();
  if (!v.includes('://')) return v;
  return trackerFromAdjustUrl(v) ?? v;
}

/**
 * 从 Adjust 链接里取 tracker token：优先 `adj_t` / `adjust_t` 参数（host 不限）；否则只认 Adjust 自家
 * tracker 域名（*.adjust.com / *.adjust.net.in / *.adjust.world）的最后一段路径，如
 * `https://app.adjust.com/<token>`、`https://view.adjust.com/impression/<token>`。找不到返回 null。
 */
function trackerFromAdjustUrl(raw: string): string | null {
  let u: URL;
  try {
    u = new URL(raw);
  } catch {
    return null;
  }
  for (const key of ['adj_t', 'adjust_t']) {
    const t = u.searchParams.get(key)?.trim();
    if (t) return t;
  }
  const host = u.hostname.toLowerCase();
  const isAdjustHost = ['adjust.com', 'adjust.net.in', 'adjust.world'].some(
    (d) => host === d || host.endsWith(`.${d}`),
  );
  if (!isAdjustHost) return null;
  const segs = u.pathname.replace(/^\/+|\/+$/g, '').split('/');
  const last = segs[segs.length - 1];
  return last || null;
}

/** Adjust 默认 tracker 校验：空合法（不设置）；非空须为 6~12 位字母数字。返回错误信息或 null。 */
export function validateAdjustDefaultTracker(raw: string): string | null {
  const v = normalizeAdjustDefaultTracker(raw);
  if (!v) return null;
  if (v.includes('://')) return '没能从链接里找到 tracker，请直接填 tracker token';
  return ADJUST_TRACKER_RE.test(v) ? null : '应为 6~12 位字母数字的 tracker token';
}

/**
 * 合成 flavor：基础 flavor + 可选商店后缀（下划线连接）。
 * 无商店（storeCode 为空）时行为不变，等于基础 flavor。
 */
export function composeFlavor(baseFlavor: string, storeCode?: string | null): string {
  const base = baseFlavor.trim();
  const store = (storeCode ?? '').trim();
  return store ? `${base}_${store}` : base;
}

/**
 * 唯一性校验：在「除自己以外」的现有渠道里查重。
 * ADR-0009：以 applicationId（派生）与 (brand, flavor) 为准；PAL_CODE 不查重。
 * 注意：此处的 input.flavorName 须已是「合成 flavor」（含商店后缀），
 * 以便与既有渠道的 flavorName 直接比对——同 base + 同 store 才算重复，不同 store 允许并存。
 * @param existing 当前全量渠道（含其它品牌——applicationId 全局唯一）
 * @param selfId   编辑场景下排除自身；新增传 undefined
 */
export function checkUniqueness(
  input: Pick<ChannelInput, 'flavorName' | 'applicationId' | 'brandCode'>,
  existing: Channel[],
  selfId?: string,
): FieldError[] {
  const errors: FieldError[] = [];
  const others = existing.filter((c) => c.id !== selfId);

  const flavor = input.flavorName.trim();
  const appId = input.applicationId.trim();

  // applicationId 全局唯一（派生值；冲突即说明 (brand,flavor) 撞了或脏数据）。
  if (appId && others.some((c) => c.applicationId.toLowerCase() === appId.toLowerCase())) {
    const dup = others.find((c) => c.applicationId.toLowerCase() === appId.toLowerCase())!;
    errors.push({
      field: 'flavorName',
      message: `派生包名 ${appId} 已被渠道「${dup.flavorName}」占用`,
    });
  }

  // (brand, flavor) 唯一
  if (
    flavor &&
    others.some((c) => c.brandCode === input.brandCode && c.flavorName.toLowerCase() === flavor.toLowerCase())
  ) {
    errors.push({
      field: 'flavorName',
      message: `该品牌下已存在 flavor「${flavor}」`,
    });
  }

  return errors;
}

/**
 * 字段格式校验（必填 + 形态）。
 * @param baseFlavor 用户在表单里实际填写的「基础 flavor」（不含商店后缀）；
 *   缺省时回落用 input.flavorName（无商店场景下二者相同，向后兼容）。
 *   格式校验必须对**基础** flavor 做，而非合成 flavor——合成值含下划线，
 *   会被 FLAVOR_RE（不允许下划线）误判为不合法。
 */
export function checkFormat(input: ChannelInput, baseFlavor?: string): FieldError[] {
  const errors: FieldError[] = [];

  if (!input.appName.trim()) {
    errors.push({ field: 'appName', message: '应用名称必填' });
  }

  const flavor = (baseFlavor ?? input.flavorName).trim();
  if (!flavor) {
    errors.push({ field: 'flavorName', message: 'Flavor 名必填' });
  } else if (!FLAVOR_RE.test(flavor)) {
    errors.push({ field: 'flavorName', message: 'Flavor 须小写字母开头、仅含字母数字（如 ap01060）' });
  }

  const appId = input.applicationId.trim();
  if (!appId) {
    errors.push({ field: 'applicationId', message: '包名 applicationId 必填' });
  } else if (!APPID_RE.test(appId)) {
    errors.push({ field: 'applicationId', message: '包名须为合法反域名（如 com.arenaplus.ap01060）' });
  }

  const pal = input.palCode.trim();
  if (!pal) {
    errors.push({ field: 'palCode', message: 'PAL_CODE 必填' });
  } else if (!PAL_RE.test(pal)) {
    errors.push({ field: 'palCode', message: 'PAL_CODE 应为纯数字串' });
  }

  // 签名 key：空 = 默认，非空须匹配 GET /api/signing-keys 下发的 id 格式。
  const signingKey = (input.signingKey ?? '').trim();
  if (signingKey && !SIGNING_KEY_RE.test(signingKey)) {
    errors.push({ field: 'signingKey', message: '签名 key ID 须小写字母开头，仅含字母数字/下划线/连字符（≤32 位）' });
  }

  const afErr = validateAfOneLinkHost(input.afOneLinkHost ?? '');
  if (afErr) {
    errors.push({ field: 'afOneLinkHost', message: afErr });
  }

  const trackerErr = validateAdjustDefaultTracker(input.adjustDefaultTracker ?? '');
  if (trackerErr) {
    errors.push({ field: 'adjustDefaultTracker', message: trackerErr });
  }

  const extraErr = validateExtraQuery(input.extraQuery ?? '');
  if (extraErr) {
    errors.push({ field: 'extraQuery', message: extraErr });
  }

  return errors;
}

/**
 * 综合校验：格式 + 唯一性 + （未继承时）域名。返回去重后的错误列表。
 * @param baseFlavor 见 checkFormat；input.flavorName 此时应已是合成 flavor（供唯一性/包名校验）。
 */
export function validateChannel(
  input: ChannelInput,
  existing: Channel[],
  selfId?: string,
  baseFlavor?: string,
): FieldError[] {
  const errors = [...checkFormat(input, baseFlavor), ...checkUniqueness(input, existing, selfId)];
  if (!input.useBrandDomains) {
    const de = validateLandingDomains(input.domains ?? []);
    if (de.length) {
      errors.push({ field: 'domains', message: de[0] });
    }
  }
  return errors;
}

/**
 * 域名校验（01-architecture.md §5.7）：
 * - 必须 https://
 * - 必须合法域名
 * - 主域名必填，备用 0~3，去重
 * 返回人类可读的错误信息数组（空 = 通过）。
 */
export function validateDomains(domains: DomainEntry[]): string[] {
  const errors: string[] = [];
  const filled = domains
    .filter((d) => d.url.trim().length > 0)
    .sort((a, b) => a.position - b.position);

  const main = domains.find((d) => d.position === 0);
  if (!main || !main.url.trim()) {
    errors.push('主域名必填');
  }

  const backups = filled.filter((d) => d.position > 0);
  if (backups.length > 3) {
    errors.push('备用域名最多 3 个');
  }

  for (const d of filled) {
    const v = validateDomainUrl(d.url.trim());
    if (v) {
      const tag = d.position === 0 ? '主域名' : `备用${d.position}`;
      errors.push(`${tag}：${v}`);
    }
  }

  // 去重
  const seen = new Set<string>();
  for (const d of filled) {
    const norm = d.url.trim().toLowerCase().replace(/\/+$/, '');
    if (seen.has(norm)) {
      errors.push(`域名重复：${d.url.trim()}`);
    }
    seen.add(norm);
  }

  return errors;
}

/** 子渠道 / 上架包独立 URL：保留落地页路径，同时与后端的列宽、按 host 去重规则一致。 */
export function validateLandingDomains(domains: DomainEntry[]): string[] {
  const errors = validateDomains(domains);
  if (errors.length) return errors;
  const seenHosts = new Set<string>();
  const encoder = new TextEncoder();
  for (const domain of domains.filter((d) => d.url.trim())) {
    const raw = domain.url.trim();
    const parsed = new URL(raw);
    const normalized = parsed.origin + (parsed.pathname === '/' ? '' : parsed.pathname) + parsed.search + parsed.hash;
    // URL 会省略显式 :443、解析点路径；同时检查原始长度，避免后端保留它们时超出列宽。
    if (Math.max(encoder.encode(raw).length, encoder.encode(normalized).length) > 255) {
      const tag = domain.position === 0 ? '主域名' : `备用${domain.position}`;
      errors.push(`${tag}：URL 不能超过 255 字节（含路径编码）`);
    }
    if (seenHosts.has(parsed.hostname)) {
      errors.push(`域名重复：${parsed.hostname}（不同路径仍属于同一域名）`);
    }
    seenHosts.add(parsed.hostname);
  }
  return errors;
}

/** 单个域名 URL 形态校验。返回错误信息或 null。 */
export function validateDomainUrl(url: string): string | null {
  if (!url) return '不能为空';
  let parsed: URL;
  try {
    parsed = new URL(url);
  } catch {
    return '不是合法 URL';
  }
  if (parsed.protocol !== 'https:') {
    return '线上一律 https://';
  }
  // 合法域名：含点、无空格、非纯 IP（这里仅做轻量形态校验，后端做 DNS 解析）
  const host = parsed.hostname;
  if (!host.includes('.') || /\s/.test(host)) {
    return '不是合法域名';
  }
  return null;
}

/**
 * Adjust 短链 host 校验（仅存 host，如 `link.bingoplus.com`，不含 `https://` 或路径）。
 * 与后端 PUT /api/brands/:code/adjust 的校验保持一致：去空白、转小写、不含 `/`/`:`/空白、超 128 报错。
 * 返回归一化后的值 + 错误信息（空字符串合法，代表清空/未配置）。
 */
export function normalizeAdjustDeepLinkHost(raw: string): { value: string; error: string | null } {
  const value = raw.trim().toLowerCase();
  if (!value) return { value, error: null };
  if (value.length > 128) return { value, error: 'Adjust 短链 host 不能超过 128 字符' };
  // 与后端 normalizeAdjustDeepLinkHost 同一字符集：只允许字母数字点横线，不带 scheme/路径/端口。
  if (!/^[a-z0-9.-]+$/.test(value)) return { value, error: '只能是 host（字母、数字、点、横线），不要带 https://、路径或端口' };
  return { value, error: null };
}

/** 品牌下渠道计数（不含 archived），用于 Tab/侧栏徽标。 */
export function countChannels(channels: Channel[], brand: BrandCode): number {
  return channels.filter((c) => c.brandCode === brand && c.status !== 'archived').length;
}

/** versionName 校验（ADR-0008 打包中心）：必须 X.Y.Z（各段为非负整数）。 */
const VERSION_RE = /^\d+\.\d+\.\d+$/;
export function validateVersionName(v: string): string | null {
  const s = v.trim();
  if (!s) return '版本号必填';
  if (!VERSION_RE.test(s)) return '版本号须为 X.Y.Z（如 1.0.3）';
  return null;
}

/**
 * Android 开发者验证（包名注册）标识校验：选填；填了须是 Google 控制台复制的单行 token。
 * 规则与后端 service.adiRegistrationRe 保持一致（它会被原样写进 APK 的 assets 文件）。
 */
const ADI_REGISTRATION_RE = /^[A-Za-z0-9_=-]{1,128}$/;
export function validateAdiRegistration(v: string): string | null {
  const s = v.trim();
  if (!s) return null;
  if (!ADI_REGISTRATION_RE.test(s)) return '标识格式不对：应为 Google 控制台复制的一段字母数字，不含空格/换行';
  return null;
}

/**
 * 默认任务名（ADR-0008）：`<品牌code>-<versionName>-<YYYYMMDD-HHmm>`。
 * 打包中心初始填入、可改；留空则后端用同规则生成。
 */
export function defaultJobName(brand: BrandCode, versionName: string, when = new Date()): string {
  const p = (n: number) => String(n).padStart(2, '0');
  const stamp = `${when.getFullYear()}${p(when.getMonth() + 1)}${p(when.getDate())}-${p(when.getHours())}${p(when.getMinutes())}`;
  return `${brand}-${versionName || '0.0.0'}-${stamp}`;
}
