/**
 * 新增/编辑渠道抽屉 —— 复刻原型抽屉，落地为可用表单：
 *  1) 基本信息（名称/flavor/PAL_CODE/包名）+ **实时唯一性 & 格式校验**（CLAUDE.md #5）；
 *  2) Xcode 式图标九宫格（IconNineGrid）；
 *  3) splash 上传；
 *  4) 域名配置：「继承大渠道」开关 + 关闭后渠道级覆盖（ADR-0006）。
 *
 * 唯一性是硬约束：applicationId / pal_code / (brand,flavor) 重复时禁止保存并红字提示——
 * 这正是用来拦住 ap01035 / gzmarket062 这类脏数据的闸门。
 */
import { useEffect, useMemo, useRef, useState } from 'react';
import { BRAND_META, defaultHmsEnabled, deriveApplicationId, type BrandMeta } from '@/lib/brands';
import type { Channel, ChannelInput, DomainEntry } from '@/lib/types';
import { useBrands, useChannels, useSaveChannel, useSigningKeys, useStores } from '@/hooks/queries';
import { useUiStore } from '@/store/uiStore';
import { useAuthStore } from '@/store/authStore';
import { PERM } from '@/lib/permissions';
import { friendlyNotFoundMessage } from '@/lib/api';
import {
  validateChannel,
  composeFlavor,
  defaultTranssionAttribution,
  normalizeAdjustDefaultTracker,
  normalizeAfOneLinkHost,
  TRANSSION_AF_PREINSTALL_NAME,
  TRANSSION_STORE_CODE,
  type FieldError,
} from '@/lib/validation';
import { loadImageFile, urlToDataUrl } from '@/lib/icon';
import { previewLandingUrl } from '@/lib/landingUrl';
import { shortFingerprint } from '@/lib/text';
import { cn } from '@/lib/cn';
import { Button, Note, SectionHeading, Select, Switch } from './ui';
import { CloseIcon, InfoIcon, SaveCheckIcon } from './icons';
import { IconNineGrid, emptyIconState, type IconState } from './IconNineGrid';
import { DomainEditor } from './DomainEditor';
import { AdjustSection } from './AdjustSection';
import { Field } from './FormField';

type Err = FieldError;

const EMPTY_DOMAINS: DomainEntry[] = [{ position: 0, url: '', enabled: true, health: 'unconfigured' }];

export function ChannelDrawer({ brandMeta }: { brandMeta: BrandMeta }) {
  const target = useUiStore((s) => s.drawerTarget);
  const close = useUiStore((s) => s.closeDrawer);
  const { data: channels } = useChannels();
  const { data: brands } = useBrands();
  const { data: stores } = useStores();
  const { data: signingKeys } = useSigningKeys();
  const save = useSaveChannel();
  // 域名管理是独立权限点（10-rbac.md domain:edit「修改品牌域名、渠道域名」），
  // 即便拥有 channel:edit 也不代表能改渠道级覆盖域名——本区块单独按 domain:edit 收紧。
  const canEditDomain = useAuthStore((s) => s.hasPerm(PERM.DOMAIN_EDIT));

  // 表单可选商店：仅 enabled，按 sort 升序（停用的商店不应再被选用于新渠道）。
  const storeOptions = useMemo(
    () => (stores ?? []).filter((s) => s.status === 'enabled').slice().sort((a, b) => a.sort - b.sort),
    [stores],
  );

  // 签名 key 下拉选项：清单固定很短，含默认项（id===''）；每项展示 name + SHA-1 前 8 位辨识用。
  const signingKeyOptions = useMemo(
    () =>
      (signingKeys ?? []).map((k) => ({
        value: k.id,
        label: (
          <span className="flex items-center justify-between gap-2 w-full">
            <span className="truncate">{k.name}</span>
            <span className="flex-none text-[11px] text-muted font-mono">SHA-1 {shortFingerprint(k.certSha1)}</span>
          </span>
        ),
      })),
    [signingKeys],
  );

  // 后端下发的本品牌视图（含真实域名 / 包前缀）。
  const brandView = brands?.find((b) => b.code === brandMeta.code);

  // ADR-0009：品牌包前缀（优先后端下发，回落 BRAND_META）。applicationId 据此派生。
  const packagePrefix = brandView?.packagePrefix ?? brandMeta.packagePrefix;

  // 该品牌是否整体集成 HMS（优先后端下发，回落 BRAND_META）：渠道级开关未显式配置时的默认依据。
  const brandHms = brandView?.hmsEnabled ?? brandMeta.hmsEnabled;

  // 继承大渠道时展示的域名：优先后端**真实**配置；后端未加载到才回落静态兜底常量。
  // （修复：原先恒用 brandMeta.fallbackDomains，导致后台只配 1 个也固定显示兜底的 2 个。）
  const inheritedDomains = useMemo<DomainEntry[]>(() => {
    const real = (brandView?.domains ?? []).filter((d) => d.url.trim());
    if (real.length) return real.map((d) => ({ ...d }));
    return brandMeta.fallbackDomains.map((url, i) => ({
      position: i,
      url,
      enabled: true,
      health: 'unknown' as const,
    }));
  }, [brandView, brandMeta.fallbackDomains]);

  const editing = target && target !== 'new' ? target.id : null;
  const editChannel = useMemo(
    () => (editing ? channels?.find((c) => c.id === editing) : undefined),
    [editing, channels],
  );

  const [form, setForm] = useState<ChannelInput>(blankForm(brandMeta.code));
  // 用户在表单里实际填写的「基础 flavor」（不含商店后缀）；form.flavorName 是合成值。
  const [baseFlavor, setBaseFlavor] = useState('');
  // 「集成华为 HMS」开关是否被人工拨过：新增态未拨动时让它跟随所选商店的默认规则自动变化。
  const [hmsTouched, setHmsTouched] = useState(false);
  // 选中的商店 code（''  = 无/默认）。提交时据此在 stores 中查回 storeId。
  const [storeCode, setStoreCode] = useState('');
  // 「传音归因」开关是否被人工拨过：新增态未拨动时让它跟随所选商店的默认规则（传音开、其它关）。
  const [transsionTouched, setTranssionTouched] = useState(false);
  const isTranssion = storeCode === TRANSSION_STORE_CODE;
  const [icon, setIcon] = useState<IconState>(emptyIconState());
  const [splash, setSplash] = useState<string | null>(null);
  const [touched, setTouched] = useState(false);
  // 「从已有渠道复制」反馈：复制源名 + 图片抓取中标记
  const [copiedFrom, setCopiedFrom] = useState<string | null>(null);
  const [copyingAssets, setCopyingAssets] = useState(false);
  // 提交（create/update）失败时的展示文案；校验未通过不走这里（走下方 touched && !canSave 的计数提示）。
  const [submitError, setSubmitError] = useState<string | null>(null);

  // 打开/切换目标时初始化表单
  useEffect(() => {
    if (!target) return;
    setTouched(false);
    setHmsTouched(false);
    setTranssionTouched(false);
    setCopiedFrom(null);
    setCopyingAssets(false);
    setSubmitError(null);
    if (editChannel) {
      // 编辑态：从存量 flavorName 反解出 base + 商店 code（base = flavorName 去掉尾部 `_`+code）。
      const editStoreCode = editChannel.store?.code ?? '';
      const derivedBase = editStoreCode ? stripStoreSuffix(editChannel.flavorName, editStoreCode) : editChannel.flavorName;
      setBaseFlavor(derivedBase);
      setStoreCode(editStoreCode);
      setForm({
        brandCode: editChannel.brandCode,
        flavorName: editChannel.flavorName,
        applicationId: editChannel.applicationId,
        palCode: editChannel.palCode,
        appName: editChannel.appName,
        useBrandDomains: editChannel.useBrandDomains,
        domains: editChannel.domains ?? EMPTY_DOMAINS,
        status: editChannel.status,
        remark: editChannel.remark,
        liveVersion: editChannel.liveVersion ?? '',
        storeId: editChannel.storeId ?? null,
        signingKey: editChannel.signingKey ?? '',
        // 存量渠道多半没显式配过（undefined）→ 用与 build.gradle 一致的默认规则回显当前实际行为。
        hmsEnabled: editChannel.hmsEnabled ?? defaultHmsEnabled(editChannel.brandCode, editChannel.flavorName, brandHms),
        adjustAppToken: editChannel.adjustAppToken ?? '',
        adjustEvents: editChannel.adjustEvents ?? {},
        adjustBpRawEvents: editChannel.adjustBpRawEvents ?? false,
        afOneLinkHost: editChannel.afOneLinkHost ?? '',
        // 存的是规范化值（无前导 ?），回显补上 ?，与输入习惯一致。
        extraQuery: editChannel.extraQuery ? `?${editChannel.extraQuery}` : '',
        adjustDefaultTracker: editChannel.adjustDefaultTracker ?? '',
        // 存量渠道多半没显式配过（undefined）→ 按商店推断当前实际行为（传音开、其它关）。
        transsionAttribution: editChannel.transsionAttribution ?? defaultTranssionAttribution(editStoreCode),
      });
      setIcon(emptyIconState(editChannel.iconMasterUrl ?? null));
      setSplash(editChannel.splashUrl ?? null);
    } else {
      setBaseFlavor('');
      setStoreCode('');
      setForm({ ...blankForm(brandMeta.code), hmsEnabled: defaultHmsEnabled(brandMeta.code, '', brandHms) });
      setIcon(emptyIconState());
      setSplash(null);
    }
  }, [target, editChannel, brandMeta.code, brandHms]);

  const open = target !== null;

  // 传音归因开关（ADR-0022 修订）：传音商店的包默认开，其它商店的包可手动打开。
  // 关着时 tracker 输入框隐藏、不校验、提交恒为 ""；表单里填过的值保留，重新打开还在。
  const transsionOn = form.transsionAttribution ?? false;

  // 加载链接预览：生效域名里第一个启用的主域名 + palcode + 附加参数（与 APK buildLoadUrl 同口径）。
  const loadUrlPreview = useMemo(() => {
    const list = form.useBrandDomains ? inheritedDomains : (form.domains ?? []);
    const primary = [...list]
      .sort((a, b) => a.position - b.position)
      .find((d) => d.enabled && d.url.trim());
    if (!primary) return null;
    return previewLandingUrl(primary.url.trim(), form.palCode.trim(), form.extraQuery ?? '');
  }, [form.useBrandDomains, inheritedDomains, form.domains, form.palCode, form.extraQuery]);

  // 实时校验（含唯一性）。仅在用户触碰过后展示，避免初始就标红。
  // baseFlavor 传给格式校验（避免合成 flavor 的下划线被误判非法）；
  // form.flavorName 此时已是合成值，供唯一性/包名校验。
  const errors: Err[] = useMemo(() => {
    if (!open) return [];
    // 传音默认 tracker 只在开了传音归因时显示、也只在那时提交；关着时不校验这个看不见的字段，
    // 否则残留的非法值会让渠道保存不了、错误还指向一个不在页面上的输入框。
    return validateChannel(form, channels ?? [], editing ?? undefined, baseFlavor).filter(
      (e) => transsionOn || e.field !== 'adjustDefaultTracker',
    );
  }, [open, form, channels, editing, baseFlavor, transsionOn]);

  const errOf = (field: Err['field']): string | undefined =>
    touched ? errors.find((e) => e.field === field)?.message : undefined;

  const canSave = errors.length === 0;

  // 可复制的源渠道：本品牌、非归档，按 flavor 排序（新增模式才用）。
  const copySources = useMemo<Channel[]>(
    () =>
      (channels ?? [])
        .filter((c) => c.brandCode === brandMeta.code && c.status !== 'archived')
        .sort((a, b) => a.flavorName.localeCompare(b.flavorName)),
    [channels, brandMeta.code],
  );

  function set<K extends keyof ChannelInput>(key: K, value: ChannelInput[K]) {
    setForm((f) => ({ ...f, [key]: value }));
  }

  /**
   * 基础 flavor 变更时：与当前选中商店合成 flavor，同步派生只读 applicationId
   * （ADR-0009：不手填；商店后缀方案：合成 flavor 里的下划线在派生包名时转点号）。
   */
  function setFlavor(nextBase: string) {
    setBaseFlavor(nextBase);
    const composed = composeFlavor(nextBase, storeCode);
    setForm((f) => ({
      ...f,
      flavorName: composed,
      applicationId: deriveApplicationId(f.brandCode, composed, packagePrefix),
    }));
  }

  /** 应用商店变更时：重新合成 flavor + 派生 applicationId。 */
  function setStore(nextCode: string) {
    setStoreCode(nextCode);
    const composed = composeFlavor(baseFlavor, nextCode);
    const store = storeOptions.find((s) => s.code === nextCode);
    setForm((f) => ({
      ...f,
      flavorName: composed,
      applicationId: deriveApplicationId(f.brandCode, composed, packagePrefix),
      storeId: store ? store.id : null,
      // 传音归因默认跟随商店（传音开、其它关），除非运营已手动拨过这个开关。
      transsionAttribution: transsionTouched ? f.transsionAttribution : defaultTranssionAttribution(nextCode),
      // 选中华为商店即自动打开 HMS（默认规则），除非运营已手动拨过这个开关。
      hmsEnabled: hmsTouched ? f.hmsEnabled : defaultHmsEnabled(f.brandCode, composed, brandHms),
    }));
  }

  /**
   * 从已有渠道复制（仅新增模式）：搬过来「可复用」项——应用名 / 域名配置（含继承开关）/
   * 状态 / 备注 / 图标 / 启动图；但**留空唯一字段**（flavor、派生 applicationId、PAL_CODE），
   * 强制用户填新值，从源头避免复制出重复脏数据（ADR-0009 唯一性护栏）。
   * 线上版本号也不复制：它是「这个包」上线到哪了的备忘，新包还没上线。
   * 图标/splash 必须抓成 dataURL 才能随新渠道真正上传（见 urlToDataUrl 注释）。
   */
  function copyFrom(src: Channel) {
    setBaseFlavor('');
    setStoreCode('');
    setForm({
      brandCode: brandMeta.code,
      flavorName: '',
      applicationId: '',
      palCode: '',
      appName: src.appName,
      useBrandDomains: src.useBrandDomains,
      domains: (src.domains ?? EMPTY_DOMAINS).map((d) => ({ ...d, health: 'unconfigured' })),
      status: src.status === 'archived' ? 'enabled' : src.status,
      remark: src.remark,
      liveVersion: '',
      storeId: null,
      // 复制不带商店（storeId 置空、flavor 清空），故 HMS 回到「本品牌默认规则」而不是照搬源渠道——
      // 漏了这行会让 submit 的 `?? false` 把新包显式存成不集成，bp 包会静默丢掉 OAID。
      hmsEnabled: defaultHmsEnabled(brandMeta.code, '', brandHms),
      // OneLink 子域名一个包一个（服务端跨渠道唯一），复制不带，避免撞唯一。
      afOneLinkHost: '',
      // 附加参数不唯一，随域名配置一起复制。
      extraQuery: src.extraQuery ? `?${src.extraQuery}` : '',
      // 传音默认 tracker 属于源渠道自己的 Adjust app，且复制不带商店，不复制；
      // 传音归因开关同 HMS，回到「未选商店」的默认规则（关），选了传音商店会自动打开。
      adjustDefaultTracker: '',
      transsionAttribution: defaultTranssionAttribution(''),
    });
    setTouched(false);
    setHmsTouched(false);
    setTranssionTouched(false);
    setCopiedFrom(`${src.flavorName}（${src.appName}）`);

    const iconUrl = src.iconMasterUrl;
    const splashUrl = src.splashUrl;
    setIcon(emptyIconState());
    setSplash(null);
    if (!iconUrl && !splashUrl) return;

    // 图标/splash 各抓一次源图转 dataURL；失败则仅作预览（提交时不上传，需用户重选）。
    setCopyingAssets(true);
    const jobs: Promise<unknown>[] = [];
    if (iconUrl) {
      jobs.push(
        urlToDataUrl(iconUrl)
          .then((d) => setIcon(emptyIconState(d)))
          .catch(() => setIcon(emptyIconState(iconUrl))),
      );
    }
    if (splashUrl) {
      jobs.push(
        urlToDataUrl(splashUrl)
          .then((d) => setSplash(d))
          .catch(() => setSplash(splashUrl)),
      );
    }
    void Promise.allSettled(jobs).finally(() => setCopyingAssets(false));
  }

  async function onSplashFile(file: File) {
    try {
      const img = await loadImageFile(file);
      setSplash(img.dataUrl);
    } catch {
      /* ignore */
    }
  }

  async function submit() {
    setTouched(true);
    setSubmitError(null);
    if (!canSave) return;
    const payload: ChannelInput = {
      ...form,
      flavorName: form.flavorName.trim(),
      applicationId: form.applicationId.trim(),
      palCode: form.palCode.trim(),
      appName: form.appName.trim(),
      iconMasterDataUrl: icon.master ?? undefined,
      splashDataUrl: splash ?? undefined,
      domains: form.useBrandDomains ? undefined : form.domains,
      adjustAppToken: form.adjustAppToken?.trim() ?? '',
      adjustEvents: form.adjustEvents ?? {},
      // 开关只对 bp 渲染，非 bp 无从置 true；后端再校验一道（非 bp 传 true → 400）。
      adjustBpRawEvents: form.adjustBpRawEvents ?? false,
      liveVersion: form.liveVersion?.trim() ?? '',
      signingKey: form.signingKey?.trim() ?? '',
      // 总是带规范化后的值（含空串），清空才能生效。
      afOneLinkHost: normalizeAfOneLinkHost(form.afOneLinkHost ?? ''),
      // 总是带（含空串），清空才能生效。
      extraQuery: form.extraQuery?.trim() ?? '',
      // 只有开了传音归因才带值；关着恒传 ""（服务端也会拒收关着开关的非空值）。
      adjustDefaultTracker: transsionOn ? normalizeAdjustDefaultTracker(form.adjustDefaultTracker ?? '') : '',
      // 开关总有确定值：保存即把该渠道固化为显式配置。
      transsionAttribution: transsionOn,
      // 开关总有确定值：保存即把该渠道固化为显式配置，之后不再随默认规则漂移。
      hmsEnabled: form.hmsEnabled ?? false,
    };
    try {
      await save.mutateAsync({ id: editing ?? undefined, input: payload });
      close();
    } catch (err) {
      // 编辑态的渠道越界后端故意返回 404（10-rbac.md「数据权限」）：不能照搬「不存在」类文案。
      setSubmitError(friendlyNotFoundMessage(err, '保存失败'));
    }
  }

  return (
    <>
      <div
        onClick={close}
        className={cn(
          'fixed inset-0 z-40 transition',
          open ? 'opacity-100 visible' : 'opacity-0 invisible',
        )}
        style={{ background: 'rgba(15,23,42,.45)', backdropFilter: 'blur(2px)' }}
      />
      <aside
        className={cn(
          'fixed top-0 right-0 h-full w-[560px] max-w-[94vw] z-50 flex flex-col bg-bg shadow-lg2 transition-transform duration-300',
          open ? 'translate-x-0' : 'translate-x-full',
        )}
        style={{ transitionTimingFunction: 'cubic-bezier(.4,0,.1,1)' }}
      >
        {/* 头 */}
        <div className="flex-none flex items-center gap-3 px-6 py-5 bg-panel border-b border-line">
          <div className="flex-1">
            <div className="text-[16px] font-bold">
              {editing ? `编辑渠道 · ${editChannel?.appName ?? ''}` : '新增小渠道'}
            </div>
            <div className="text-[12px] text-muted mt-0.5">
              大渠道：{brandMeta.name}（{brandMeta.code}）
              {brandMeta.hmsEnabled && ' · 含 HMS/OAID'}
            </div>
          </div>
          <button
            onClick={close}
            className="grid place-items-center w-[38px] h-[38px] rounded-[10px] border border-line text-ink-2 hover:bg-bg"
          >
            <CloseIcon className="w-[18px] h-[18px]" />
          </button>
        </div>

        {/* 体 */}
        <div className="overflow-auto px-6 py-5 flex-1 flex flex-col gap-5">
          {/* 0. 从已有渠道复制（仅新增模式）—— 选一个同品牌包，搬来可复用项再改改 */}
          {!editing && copySources.length > 0 && (
            <div className="flex items-center gap-[10px] p-[11px_13px] bg-panel-2 border border-line rounded-[10px]">
              <div className="flex-none text-[12.5px] font-semibold text-ink-2 whitespace-nowrap">
                从已有渠道复制
              </div>
              <Select
                className="flex-1"
                value=""
                placeholder="选择一个包，自动带入名称/域名/图标…"
                onChange={(v) => {
                  const src = copySources.find((c) => c.id === v);
                  if (src) copyFrom(src);
                }}
                options={copySources.map((c) => ({
                  value: c.id,
                  label: `${c.flavorName} · ${c.appName}`,
                }))}
              />
            </div>
          )}
          {!editing && copiedFrom && (
            <Note>
              <InfoIcon className="w-[17px] h-[17px] flex-none mt-0.5" style={{ color: 'var(--brand)' }} />
              <div>
                已从「{copiedFrom}」复制可复用项{copyingAssets && '（图标/启动图抓取中…）'}。
                请填写本渠道的 <b>Flavor 名</b> 与 <b>PAL_CODE</b>（唯一字段不会被复制），其余按需修改。
              </div>
            </Note>
          )}

          {/* 1. 基本信息 */}
          <div className="section-card">
            <SectionHeading num={1}>基本信息</SectionHeading>
            <Field label="应用名称" required hint="桌面图标下显示" error={errOf('appName')}>
              <input
                className="field-input"
                placeholder="例如 ArenaPlus:USA Basketball Live"
                value={form.appName}
                onChange={(e) => set('appName', e.target.value)}
              />
            </Field>
            <div className="grid grid-cols-2 gap-3">
              <Field label="基础 Flavor" required error={errOf('flavorName')}>
                <input
                  className="field-input mono"
                  placeholder="ap01060"
                  value={baseFlavor}
                  disabled={!!editing}
                  onChange={(e) => setFlavor(e.target.value)}
                />
              </Field>
              <Field label="PAL_CODE" required hint="URL 参数，跨品牌可重复" error={errOf('palCode')}>
                <input
                  className="field-input mono"
                  placeholder="1053259…"
                  value={form.palCode}
                  onChange={(e) => set('palCode', e.target.value)}
                />
              </Field>
            </div>
            <Field
              label="应用商店"
              hint="选中后自动把后缀拼进包名，如 _hw；不选则为默认包名"
            >
              <Select
                value={storeCode}
                disabled={!!editing}
                placeholder="无（默认）"
                onChange={(v) => setStore(v)}
                options={[
                  { value: '', label: '无（默认）' },
                  ...storeOptions.map((s) => ({ value: s.code, label: `${s.name}（${s.code}）` })),
                ]}
              />
              {editing && (
                <div className="mt-1 text-[11.5px] text-muted">
                  已发布渠道不可更换商店（会改变 flavor/包名，等同换包）
                </div>
              )}
            </Field>
            {/* ADR-0009：applicationId 由「品牌包前缀 + flavor」派生、只读展示，不手填、不查重歧义。
                商店后缀方案：合成 flavor（含 `_`）派生包名时下划线转点号。 */}
            <Field
              label="包名 applicationId"
              hint="自动派生：品牌包前缀 + 合成 flavor（只读）"
            >
              <div className="flex items-center gap-2">
                <input
                  className="field-input mono bg-[#f1f5f9] text-ink-2 cursor-not-allowed flex-1"
                  value={form.applicationId || `${packagePrefix}.<flavor>`}
                  readOnly
                  tabIndex={-1}
                  title="由品牌包前缀 + flavor 自动派生，不可手填（ADR-0009）"
                />
                <span className="text-[11px] text-muted font-mono whitespace-nowrap">
                  合成 flavor：<b className="text-ink-2">{form.flavorName || '…'}</b>
                </span>
              </div>
              {errOf('applicationId') && (
                <div className="mt-1 text-[12px] text-down">{errOf('applicationId')}</div>
              )}
            </Field>
            {/* 线上版本号：纯人工备忘（包太多记不清上次发的版本）。不参与打包、不下发；卡片正面也能就地改。 */}
            <Field
              label="线上版本号"
              hint="人工备忘：当前已上线的版本，例如 1.2.3；不参与打包，卡片上也可直接改"
            >
              <input
                className="field-input mono"
                placeholder="例如 1.2.3（未记录可留空）"
                maxLength={32}
                value={form.liveVersion ?? ''}
                onChange={(e) => set('liveVersion', e.target.value)}
              />
            </Field>
            {/* 签名 key：默认沿用统一 key；仅早年少数已上架商店的渠道需切到商店登记的老证书。 */}
            <Field label="签名 key" hint="默认沿用统一签名 key；仅已上架商店且证书已登记的渠道需要切换" error={errOf('signingKey')}>
              <Select
                value={form.signingKey ?? ''}
                onChange={(v) => set('signingKey', v)}
                placeholder="默认 key"
                options={signingKeyOptions}
              />
              <div className="mt-1 text-[11.5px] text-muted">
                已上架商店的渠道必须与商店登记的证书一致；选错会导致商店拒收或用户无法覆盖安装。
              </div>
            </Field>
            {/* 华为 HMS/OAID：华为设备无 GMS 拿不到 GAID，缺 OAID 会让 AppsFlyer 归因丢事件。
                默认按「品牌整体开 HMS 或 _hw 华为商店包」推断，这里可对单个渠道单独覆盖——
                典型场景：已上架华为商店、但 flavor 不带 _hw 后缀的老渠道。 */}
            <Field label="集成华为 HMS" hint="上架华为应用市场的包必须开启，否则华为设备无广告标识、AppsFlyer 归因会丢事件">
              <div className="flex items-center gap-3">
                <Switch
                  checked={form.hmsEnabled ?? false}
                  onChange={(v) => {
                    setHmsTouched(true);
                    set('hmsEnabled', v);
                  }}
                />
                <span className="text-[12.5px] text-ink-2">
                  {form.hmsEnabled ? '集成 HMS / OAID 采集' : '不集成'}
                  <span className="text-muted">
                    {form.hmsEnabled === defaultHmsEnabled(form.brandCode, form.flavorName, brandHms)
                      ? `（与默认规则一致：${brandHms ? '本品牌整体开启' : form.flavorName.endsWith('_hw') ? '华为商店包' : '非华为商店包'}）`
                      : '（已覆盖默认规则）'}
                  </span>
                </span>
              </div>
            </Field>
          </div>

          {/* 2. 图标九宫格 */}
          <div className="section-card">
            <SectionHeading num={2}>
              App 图标{' '}
              <span className="font-normal text-muted text-[11.5px]">· 拖入一张主图自动生成全部尺寸</span>
            </SectionHeading>
            <IconNineGrid value={icon} onChange={setIcon} accentHex={brandMeta.accentColor} />
          </div>

          {/* 3. splash */}
          <div className="section-card">
            <SectionHeading num={3}>启动图 splash</SectionHeading>
            <SplashDrop value={splash} onFile={onSplashFile} onClear={() => setSplash(null)} />
          </div>

          {/* 4. 域名配置 */}
          <div className="section-card">
            <SectionHeading num={4}>
              域名配置 <span className="font-normal text-muted text-[11.5px]">· 1 主 + 最多 3 备用</span>
            </SectionHeading>
            <div className="flex items-center gap-[10px] p-[11px_13px] bg-panel-2 border border-line rounded-[10px] mb-[14px]">
              <Switch
                checked={form.useBrandDomains}
                onChange={(v) => set('useBrandDomains', v)}
                disabled={!canEditDomain}
              />
              <div className="flex-1">
                <div className="text-[13px] font-semibold">继承大渠道默认域名</div>
                <div className="text-[11.5px] text-muted">关闭后可为本渠道单独配置（覆盖品牌默认）</div>
              </div>
            </div>

            {form.useBrandDomains ? (
              <DomainEditor domains={inheritedDomains} onChange={() => {}} disabled />
            ) : (
              <>
                <DomainEditor
                  domains={form.domains ?? EMPTY_DOMAINS}
                  onChange={(next) => set('domains', next)}
                  disabled={!canEditDomain}
                />
                <div className="text-[11.5px] text-muted mb-2">
                  支持带路径的 HTTPS URL，如 https://www.bingoplus.com/gc/strategy-user，保存后保留路径。
                </div>
                {errOf('domains') && (
                  <div className="text-[12px] text-down mb-2">{errOf('domains')}</div>
                )}
              </>
            )}
            {!canEditDomain && (
              <div className="text-[11.5px] text-muted">当前账号无域名编辑权限（domain:edit），此区块为只读展示。</div>
            )}

            <Field
              label="附加参数"
              hint="选填，从 ? 开始写，拼在 palcode 之后；继承域名时同样生效，主备域名都会带上"
              error={errOf('extraQuery')}
            >
              <input
                className="field-input mono"
                placeholder="?channel=fb&lang=en"
                value={form.extraQuery ?? ''}
                onChange={(e) => set('extraQuery', e.target.value)}
                disabled={!canEditDomain}
              />
              {loadUrlPreview && (
                <div className="mt-1 text-[11.5px] text-muted break-all">
                  加载链接预览：<span className="mono text-ink-2">{loadUrlPreview}</span>
                </div>
              )}
            </Field>

            <Note>
              <InfoIcon className="w-[17px] h-[17px] flex-none mt-0.5" style={{ color: 'var(--brand)' }} />
              <div>
                APK 启动按 <b>主 → 备用</b> 顺序探测，命中后加载{' '}
                配置的完整 URL（保留路径，拼上 <span className="mono">palcode</span> 与附加参数）。附加参数保存后下次启动生效，需包含本功能的 APK 版本。只有<b>确认域名故障</b>才切换；本机断网只提示「网络异常」<b>不乱换</b>。域名可在后台随时热更；支持路径的 APK 下次启动即可生效。
              </div>
            </Note>
          </div>

          {/* 5. Adjust 归因 */}
          <div className="section-card">
            <SectionHeading num={5}>
              Adjust 归因{' '}
              <span className="font-normal text-muted text-[11.5px]">
                · 填 App Token + 上传事件 CSV 才集成，未填不启用
              </span>
            </SectionHeading>
            <AdjustSection
              brandCode={form.brandCode}
              appToken={form.adjustAppToken ?? ''}
              onAppTokenChange={(v) => set('adjustAppToken', v)}
              events={form.adjustEvents ?? {}}
              onEventsChange={(v) => set('adjustEvents', v)}
              bpRawEvents={form.adjustBpRawEvents ?? false}
              onBpRawEventsChange={(v) => set('adjustBpRawEvents', v)}
            />
          </div>

          {/* 6. AppsFlyer OneLink 拉活：每个包一个独立子域名；deeplink scheme 由包名派生只读 */}
          <div className="section-card">
            <SectionHeading num={6}>
              AppsFlyer OneLink{' '}
              <span className="font-normal text-muted text-[11.5px]">· 填了才会在该包注册 App Links</span>
            </SectionHeading>
            <Field
              label="AF OneLink 子域名"
              hint="一个包一个"
              error={errOf('afOneLinkHost')}
            >
              <input
                className="field-input mono"
                placeholder="bpocmk001.onelink.me"
                autoCapitalize="off"
                autoCorrect="off"
                spellCheck={false}
                value={form.afOneLinkHost ?? ''}
                onChange={(e) => set('afOneLinkHost', e.target.value)}
                onBlur={() => {
                  const v = normalizeAfOneLinkHost(form.afOneLinkHost ?? '');
                  if (v !== (form.afOneLinkHost ?? '')) set('afOneLinkHost', v);
                }}
              />
              <div className="mt-1 text-[11.5px] text-muted">
                填了才会在该包注册 App Links，修改后需重新打包才生效。可直接粘贴 OneLink 链接，失焦后自动提取域名；留空 = 不启用。
              </div>
            </Field>
            {form.applicationId && (
              <Field label="包级 deeplink scheme" hint="由包名派生（只读）">
                <div className="flex items-center gap-2">
                  <input
                    className="field-input mono bg-[#f1f5f9] text-ink-2 flex-1"
                    value={`${form.applicationId}://`}
                    readOnly
                    onFocus={(e) => e.currentTarget.select()}
                  />
                  <CopyButton text={`${form.applicationId}://`} />
                </div>
                <div className="mt-1 text-[11.5px] text-muted">
                  AppsFlyer OneLink 的 af_dp / URI scheme 填这个，例如{' '}
                  <span className="mono">{form.applicationId}://home</span>
                </div>
              </Field>
            )}
          </div>

          {/* 7. 传音归因：传音商店的包默认开，其它商店的包可手动打开（ADR-0022 修订） */}
          <div className="section-card">
            <SectionHeading num={7}>
              传音归因{' '}
              <span className="font-normal text-muted text-[11.5px]">· 让 Palm Store 的安装记到传音名下</span>
            </SectionHeading>
            <div className="flex items-center gap-[10px] p-[11px_13px] bg-panel-2 border border-line rounded-[10px]">
              <Switch
                checked={transsionOn}
                onChange={(v) => {
                  setTranssionTouched(true);
                  set('transsionAttribution', v);
                }}
              />
              <div className="flex-1">
                <div className="text-[13px] font-semibold">给本包打传音归因标记</div>
                <div className="text-[11.5px] text-muted">
                  {isTranssion ? '传音商店的包默认开启' : '非传音商店的包默认关闭，需要时可手动打开'}
                  {transsionOn !== defaultTranssionAttribution(storeCode) && '（已覆盖默认规则）'}
                  。修改后需重新打包才生效。
                </div>
              </div>
            </div>
            {transsionOn && !isTranssion && (
              <div className="mt-[10px] text-[12px] text-[#92681a] bg-[#fef3c7] rounded-lg px-3 py-2">
                本包的应用商店不是传音，打开后它的安装也会记到传音名下。确认这个包要交给传音分发再打开。
              </div>
            )}
            {!transsionOn && isTranssion && (
              <div className="mt-[10px] text-[12px] text-[#92681a] bg-[#fef3c7] rounded-lg px-3 py-2">
                关闭后，Palm Store 的安装会被记成自然量，传音那边看不到、也认领不了。
              </div>
            )}
            {transsionOn && (
              <div className="mt-[14px]">
                <Field
                  label="Adjust 默认 tracker"
                  hint="在本渠道的 Adjust app 里、网络 Transsion Holdings 下建的 tracker"
                  error={errOf('adjustDefaultTracker')}
                >
                  <input
                    className="field-input mono"
                    placeholder="例如 abc123（留空 = 不设置）"
                    autoCapitalize="off"
                    autoCorrect="off"
                    spellCheck={false}
                    value={form.adjustDefaultTracker ?? ''}
                    onChange={(e) => set('adjustDefaultTracker', e.target.value)}
                    onBlur={() => {
                      const v = normalizeAdjustDefaultTracker(form.adjustDefaultTracker ?? '');
                      if (v !== (form.adjustDefaultTracker ?? '')) set('adjustDefaultTracker', v);
                    }}
                  />
                  <div className="mt-1 text-[11.5px] text-muted">
                    可直接粘贴整条 tracker 链接，失焦后自动提取 token。修改后需重新打包才生效。
                  </div>
                  {(form.adjustDefaultTracker ?? '').trim() && !(form.adjustAppToken ?? '').trim() && (
                    <div className="mt-2 text-[12px] text-[#92681a] bg-[#fef3c7] rounded-lg px-3 py-2">
                      上面「Adjust 归因」未填 App Token，默认 tracker 不会生效。
                    </div>
                  )}
                </Field>
                <Field label="AppsFlyer 预装名称" hint="开启后自动写入（只读）">
                  <input
                    className="field-input mono bg-[#f1f5f9] text-ink-2"
                    value={TRANSSION_AF_PREINSTALL_NAME}
                    readOnly
                  />
                  <div className="mt-1 text-[11.5px] text-muted">
                    打包时写进 manifest 的 <span className="mono">AF_PRE_INSTALL_NAME</span>，与是否绑定 Adjust 无关。
                  </div>
                </Field>
              </div>
            )}
          </div>
        </div>

        {/* 脚 */}
        <div className="flex-none flex justify-end gap-[10px] px-6 py-[14px] bg-panel border-t border-line">
          {submitError ? (
            <span className="mr-auto self-center text-[12px] text-down truncate">{submitError}</span>
          ) : (
            touched &&
            !canSave && (
              <span className="mr-auto self-center text-[12px] text-down">
                有 {errors.length} 处校验未通过
              </span>
            )
          )}
          <Button onClick={close}>取消</Button>
          <Button variant="primary" onClick={submit} disabled={save.isPending || (touched && !canSave)}>
            <SaveCheckIcon />
            {save.isPending ? '保存中…' : '保存渠道'}
          </Button>
        </div>
      </aside>
    </>
  );
}

// ---------- 子组件 ----------
function CopyButton({ text }: { text: string }) {
  const [copied, setCopied] = useState(false);
  async function copy() {
    try {
      await navigator.clipboard.writeText(text);
      setCopied(true);
      window.setTimeout(() => setCopied(false), 1500);
    } catch {
      /* 非安全上下文/权限被拒：用户仍可从只读输入框手动选中复制 */
    }
  }
  return (
    <Button onClick={copy} type="button">
      {copied ? '已复制' : '复制'}
    </Button>
  );
}

function SplashDrop({
  value,
  onFile,
  onClear,
}: {
  value: string | null;
  onFile: (f: File) => void;
  onClear: () => void;
}) {
  const ref = useRef<HTMLInputElement>(null);
  return (
    <div
      onClick={() => ref.current?.click()}
      onDragOver={(e) => e.preventDefault()}
      onDrop={(e) => {
        e.preventDefault();
        const f = e.dataTransfer.files?.[0];
        if (f) onFile(f);
      }}
      className="rounded-[12px] p-4 text-center cursor-pointer border-2 border-dashed border-[#c7d2e6] hover:border-brand transition"
      style={{
        background: value
          ? undefined
          : 'repeating-linear-gradient(45deg,#fbfcfe,#fbfcfe 12px,#f6f8fc 12px,#f6f8fc 24px)',
      }}
    >
      {value ? (
        <div className="flex items-center gap-3 justify-center">
          <img src={value} alt="splash" className="h-16 rounded-md object-cover border border-line" />
          <div className="text-left">
            <div className="text-[13px] font-semibold">已选择启动图</div>
            <button
              onClick={(e) => {
                e.stopPropagation();
                onClear();
              }}
              className="text-[12px] text-down hover:underline"
            >
              移除
            </button>
          </div>
        </div>
      ) : (
        <>
          <div className="text-[13px] font-bold">拖入全屏启动图 splash_fullscreen</div>
          <div className="text-[12px] text-muted mt-0.5">全屏 CENTER_CROP，建议竖屏高清大图</div>
        </>
      )}
      <input
        ref={ref}
        type="file"
        accept="image/png,image/jpeg,image/webp"
        hidden
        onChange={(e) => {
          const f = e.target.files?.[0];
          e.target.value = '';
          if (f) onFile(f);
        }}
      />
    </div>
  );
}

function blankForm(brandCode: BrandMeta['code']): ChannelInput {
  return {
    brandCode,
    flavorName: '',
    applicationId: '',
    palCode: '',
    appName: '',
    useBrandDomains: true,
    domains: EMPTY_DOMAINS,
    status: 'enabled',
    storeId: null,
    signingKey: '',
    hmsEnabled: BRAND_META[brandCode].hmsEnabled,
    adjustAppToken: '',
    adjustEvents: {},
    adjustBpRawEvents: false,
    afOneLinkHost: '',
    extraQuery: '',
    adjustDefaultTracker: '',
    // 新增态未选商店：按默认规则关；选了传音商店由 setStore 自动打开。
    transsionAttribution: false,
    liveVersion: '',
  };
}

/** 反解基础 flavor：从存量合成 flavor 中去掉尾部 `_`+商店 code（编辑态回显用）。 */
function stripStoreSuffix(flavorName: string, storeCode: string): string {
  const suffix = `_${storeCode}`;
  return flavorName.endsWith(suffix) ? flavorName.slice(0, -suffix.length) : flavorName;
}
