/**
 * 上架包「广告」小节 —— 挂在 ListingDrawer 里，和 AB 面网关那节并列。
 *
 * 设计目标只有一个：**让运营换广告像换头像一样简单**。所以每个广告位就一行：
 * 缩略图 + 上传按钮 + 落地地址。节奏参数折叠起来，不是每次换图都要看的东西。
 *
 * 几条刻意的取舍：
 *
 * - **留空 = 不投放。** 没有额外的开关，少一个要理解的状态。想停掉某个位就清空它。
 * - **改完不立刻生效，要点保存。** 这是整份覆盖的接口，中途自动保存会把半成品推上线。
 * - **图片传完只回填 URL，不预览远端**（缩略图直接用返回的 URL）——传失败就看不到图，
 *   一眼能发现，比"看起来成功了其实没传上去"好。
 */
import { useEffect, useState } from 'react';
import type { AdCreative, ListingAds } from '@/lib/types';
import { useListingAds, useSaveListingAds, useUploadAdImage } from '@/hooks/queries';
import { Button, Note, SectionHeading } from './ui';
import { Field } from './FormField';

/** 四个广告位的展示信息。顺序 = 运营最常改的在上面。 */
const SLOTS = [
  {
    key: 'interstitialLaunch' as const,
    label: '启动插屏',
    hint: '开 App 几秒后在屏幕中间弹一张卡片，倒计时结束才能关',
  },
  {
    key: 'interstitialPeriodic' as const,
    label: '周期插屏',
    hint: '玩够若干局后，在结算画面之后盖满全屏',
  },
  {
    key: 'rewardedChips' as const,
    label: '强制看广告',
    hint: '重置筹码 / 开新局 / 筹码用完时盖满全屏，看完才执行',
  },
  { key: 'bannerBottom' as const, label: '底部横幅', hint: '主界面底部常驻' },
];

type SlotKey = (typeof SLOTS)[number]['key'];

export function ListingAdsSection({ listingId }: { listingId: string | null }) {
  const { data, isLoading } = useListingAds(listingId);
  const save = useSaveListingAds();
  const upload = useUploadAdImage();

  const [cfg, setCfg] = useState<ListingAds | null>(null);
  const [advanced, setAdvanced] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const [savedAt, setSavedAt] = useState<string | null>(null);

  // 服务端数据到了就灌进本地草稿。只在 data 变化时同步，不覆盖用户正在改的内容。
  useEffect(() => {
    if (data) setCfg(structuredClone(data));
  }, [data]);

  if (!listingId) {
    return <Note>先保存这个上架包，再配置广告。</Note>;
  }
  if (isLoading || !cfg) {
    return <Note>读取广告配置…</Note>;
  }

  const slot = (k: SlotKey): AdCreative => cfg.ads[k] ?? { imageUrl: '', clickUrl: '' };

  const setSlot = (k: SlotKey, next: Partial<AdCreative>) => {
    setCfg((c) => {
      if (!c) return c;
      const cur = c.ads[k] ?? { imageUrl: '', clickUrl: '' };
      return { ...c, ads: { ...c.ads, [k]: { ...cur, ...next } } };
    });
  };

  const pickImage = async (k: SlotKey) => {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = 'image/png,image/jpeg,image/webp';
    input.onchange = async () => {
      const f = input.files?.[0];
      if (!f) return;
      setErr(null);
      try {
        const url = await upload.mutateAsync(f);
        setSlot(k, { imageUrl: url });
      } catch {
        setErr('图片上传失败，请重试');
      }
    };
    input.click();
  };

  /**
   * 保存前先在本地查一遍。
   *
   * 服务端也校验，但「图传了、落地地址忘了填」是最容易犯的错，而客户端对这种
   * 半条素材的处理是**整条丢弃**（见 ads.dart 的 AdCreative.parse）——
   * 也就是配了等于没配，还不报错。所以这里要当场拦住。
   */
  const localErrors = (): string | null => {
    for (const { key, label } of SLOTS) {
      const c = slot(key);
      const img = c.imageUrl.trim();
      const click = c.clickUrl.trim();
      if (!img && !click) continue; // 整条留空 = 这个位不投，合法
      if (!img || !click) {
        return `${label}：图片地址和落地地址要么都填，要么都留空`;
      }
      if (!img.startsWith('https://') || !click.startsWith('https://')) {
        return `${label}：地址必须以 https:// 开头`;
      }
      if (key === 'bannerBottom') {
        const h = c.height ?? 0;
        if (h < 24 || h > 320) return '底部横幅：高度需在 24–320 之间';
      }
    }
    return null;
  };

  const onSave = async () => {
    setErr(null);
    const bad = localErrors();
    if (bad) {
      setErr(bad);
      return;
    }
    try {
      await save.mutateAsync({ id: listingId, cfg });
      setSavedAt(new Date().toLocaleTimeString());
    } catch (e) {
      setErr(e instanceof Error ? e.message : '保存失败');
    }
  };

  const num = (v: number, set: (n: number) => void) => (
    <input
      className="field-input"
      type="number"
      value={v}
      onChange={(e) => set(Number(e.target.value))}
    />
  );

  const rules = cfg.ads.rules;
  const setRule = (k: keyof typeof rules, v: number) =>
    setCfg((c) => (c ? { ...c, ads: { ...c.ads, rules: { ...c.ads.rules, [k]: v } } } : c));

  return (
    <>
      <div className="flex items-start justify-between">
        <SectionHeading num={5}>
          广告{' '}
          <span className="font-normal text-muted text-[11.5px]">
            · 传图即换，不用重新发版
          </span>
        </SectionHeading>
        <div className="flex flex-none items-center gap-2">
          {savedAt && <span className="text-[11.5px] text-muted">已保存 {savedAt}</span>}
          <Button variant="primary" onClick={onSave} disabled={save.isPending}>
            {save.isPending ? '保存中…' : '保存广告'}
          </Button>
        </div>
      </div>

      <Note>
        素材留空 = 这个位不投放。改完要点右上角「保存广告」才生效，用户下次打开 App
        就是新的，不用重新发版。图片地址必须是 https。
      </Note>

      {err && <div className="mt-2 text-[12px] text-down">{err}</div>}

      <div className="mt-3 space-y-3">
        {SLOTS.map(({ key, label, hint }) => {
          const c = slot(key);
          return (
            <div key={key} className="rounded-lg border border-line p-3">
              <div className="mb-2 flex items-baseline gap-2">
                <span className="text-[12.5px] font-semibold text-ink-2">{label}</span>
                <span className="text-[11.5px] text-muted">{hint}</span>
              </div>

              <div className="flex items-start gap-3">
                {/* 缩略图：直接用回填的 URL。传失败就是空的，一眼看得出来。 */}
                <div className="h-[56px] w-[88px] shrink-0 overflow-hidden rounded border border-line bg-panel-2">
                  {c.imageUrl ? (
                    <img src={c.imageUrl} alt="" className="h-full w-full object-cover" />
                  ) : (
                    <div className="flex h-full items-center justify-center text-[11px] text-muted">
                      无图
                    </div>
                  )}
                </div>

                <div className="min-w-0 flex-1 space-y-2">
                  <div className="flex gap-2">
                    <input
                      className="field-input mono min-w-0 flex-1"
                      placeholder="图片地址 https://…"
                      value={c.imageUrl}
                      onChange={(e) => setSlot(key, { imageUrl: e.target.value })}
                    />
                    <Button
                      variant="ghost"
                      onClick={() => void pickImage(key)}
                      disabled={upload.isPending}
                    >
                      {upload.isPending ? '上传中…' : '上传'}
                    </Button>
                  </div>
                  <input
                    className="field-input mono"
                    placeholder="点击后打开的地址 https://…"
                    value={c.clickUrl}
                    onChange={(e) => setSlot(key, { clickUrl: e.target.value })}
                  />
                  {key === 'bannerBottom' && (
                    <input
                      className="field-input"
                      type="number"
                      placeholder="高度（24–320）"
                      value={c.height ?? 56}
                      onChange={(e) => setSlot(key, { height: Number(e.target.value) })}
                    />
                  )}
                </div>
              </div>
            </div>
          );
        })}
      </div>

      {/* 判 B 弹窗 —— 和广告位不是一回事，单独一块，免得混淆 */}
      <div className="mt-4 rounded-lg border border-line p-3">
        <div className="mb-2 flex items-baseline gap-2">
          <span className="text-[12.5px] font-semibold text-ink-2">判 B 时的跳转卡片</span>
          <span className="text-[11.5px] text-muted">
            只有判 B 的用户看得到，倒计时结束自动跳 B 面
          </span>
        </div>
        <Field label="标题" hint="留空用默认文案">
          <input
            className="field-input"
            value={cfg.popup.title ?? ''}
            onChange={(e) => setCfg((c) => (c ? { ...c, popup: { ...c.popup, title: e.target.value } } : c))}
          />
        </Field>
        <Field label="正文" hint="留空用默认文案">
          <input
            className="field-input"
            value={cfg.popup.body ?? ''}
            onChange={(e) => setCfg((c) => (c ? { ...c, popup: { ...c.popup, body: e.target.value } } : c))}
          />
        </Field>
        <Field label="倒计时秒数" hint="0–15，默认 5">
          {num(cfg.popup.countdownSeconds ?? 5, (v) =>
            setCfg((c) => (c ? { ...c, popup: { ...c.popup, countdownSeconds: v } } : c)),
          )}
        </Field>
      </div>

      {/* 节奏参数：换图时用不到，默认折叠 */}
      <button
        type="button"
        className="mt-3 text-[12px] text-muted underline"
        onClick={() => setAdvanced((v) => !v)}
      >
        {advanced ? '收起节奏参数' : '节奏参数（弹多勤、倒计时多久）'}
      </button>

      {advanced && (
        <div className="mt-3 grid grid-cols-2 gap-x-4 rounded-lg border border-line p-3">
          <Field label="启动插屏延迟（秒）" hint="2–120">
            {num(rules.launchDelaySeconds, (v) => setRule('launchDelaySeconds', v))}
          </Field>
          <Field label="关闭倒计时（秒）" hint="0–15">
            {num(rules.closeDelaySeconds, (v) => setRule('closeDelaySeconds', v))}
          </Field>
          <Field label="周期插屏：最少局数" hint="1–50">
            {num(rules.periodicMinHands, (v) => setRule('periodicMinHands', v))}
          </Field>
          <Field label="周期插屏：间隔（秒）" hint="0 = 只看局数">
            {num(rules.periodicIntervalSeconds, (v) => setRule('periodicIntervalSeconds', v))}
          </Field>
          <Field label="结算后延迟（秒）" hint="0–10，看清结果再弹">
            {num(rules.postResultDelaySeconds, (v) => setRule('postResultDelaySeconds', v))}
          </Field>
          <Field label="奖励筹码数" hint="0 = 不给筹码">
            {num(rules.rewardChips, (v) => setRule('rewardChips', v))}
          </Field>
          <Field label="奖励冷却（秒）" hint="0–3600">
            {num(rules.rewardCooldownSeconds, (v) => setRule('rewardCooldownSeconds', v))}
          </Field>
          <Field label="单次启动奖励上限" hint="0–50">
            {num(rules.rewardSessionCap, (v) => setRule('rewardSessionCap', v))}
          </Field>
        </div>
      )}
    </>
  );
}
