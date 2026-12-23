/**
 * 上架包「广告」小节 —— 挂在 ListingDrawer 里，和 AB 面网关那节并列。
 *
 * 设计目标只有一个：**让运营换广告像换头像一样简单**。所有上架包共用同一套
 * 广告位（见 `AD_PLACEMENTS`），每个位一个卡片：开关 + 来源（AdMob / 自有素材）
 * + 频控。新包照搬同一份清单，不用每个包各自想一套。
 *
 * 几条刻意的取舍：
 *
 * - **改完不立刻生效，要点保存。** 这是整份覆盖的接口，中途自动保存会把半成品推上线。
 * - **图片传完只回填 URL，不预览远端**（缩略图直接用返回的 URL）——传失败就看不到图，
 *   一眼能发现，比"看起来成功了其实没传上去"好。
 * - **激励位只对游戏类的包显示**：工具包没有可发的奖励，配了之后用户看完广告
 *   什么都拿不到。服务端也会拒，这里只是不让人配出那种位。
 */
import { useEffect, useState } from 'react';
import type { AdPlacement, ListingAds, ListingPopup } from '@/lib/types';
import {
  AD_PLACEMENTS,
  AD_SOURCE_CUSTOM,
  AD_SOURCE_PROVIDER,
  APP_KIND_GAME,
  APP_KIND_TOOL,
  APP_KINDS,
  POPUP_TRIGGERS,
} from '@/lib/types';
import { placementErrors } from '@/lib/adPlacementCheck';
import { useListingAds, useSaveListingAds, useUploadAdImage } from '@/hooks/queries';
import { Button, Note, SectionHeading } from './ui';
import { Field } from './FormField';

export function ListingAdsSection({ listingId }: { listingId: string | null }) {
  const { data, isLoading } = useListingAds(listingId);
  const save = useSaveListingAds();
  const upload = useUploadAdImage();

  const [cfg, setCfg] = useState<ListingAds | null>(null);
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

  /** 传自有素材的图，传完回填到调用方给的位置。 */
  const pickCustomImage = async (onUrl: (url: string) => void) => {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = 'image/png,image/jpeg,image/webp';
    input.onchange = async () => {
      const f = input.files?.[0];
      if (!f) return;
      setErr(null);
      try {
        onUrl(await upload.mutateAsync(f));
      } catch {
        setErr('图片上传失败，请重试');
      }
    };
    input.click();
  };

  /**
   * 保存前先在本地查一遍。
   *
   * 服务端也校验，但「图传了、落地地址忘了填」这类错在本地当场拦住，运营不用
   * 等一次往返。逻辑拆在 `lib/adPlacementCheck.ts`，那样它能被单测覆盖。
   */
  const localErrors = (): string | null => placementErrors(cfg);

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
        改完要点右上角「保存广告」才生效。生效时机是用户下次打开 App ——
        网关只在启动时拉一次，已经开着 App 的用户要等他下次冷启动。图片地址必须是 https。
      </Note>

      {err && <div className="mt-2 text-[12px] text-down">{err}</div>}

      <PlacementsBlock cfg={cfg} setCfg={setCfg} onPickImage={pickCustomImage} />

      {/* 弹窗 —— 和广告不是一回事，单独一组，免得在「广告」里找不到 */}
      <div className="mt-5 mb-1 flex items-baseline gap-2 border-t border-line pt-4">
        <span className="text-[12.5px] font-semibold text-ink-2">弹窗</span>
        <span className="text-[11.5px] text-muted">不是广告位，走的是另一套下发</span>
      </div>

      {/* 判 B 弹窗 —— 和广告位不是一回事，单独一块，免得混淆 */}
      <div className="mt-4 rounded-lg border border-line p-3">
        <div className="mb-2 flex items-baseline gap-2">
          <span className="text-[12.5px] font-semibold text-ink-2">判 B 时的跳转卡片</span>
          <span className="text-[11.5px] text-muted">
            只有判 B 的用户看得到。有关闭键，用户点按钮才去 B 面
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
        <Field label="按钮文案" hint="留空用默认「Continue」">
          <input
            className="field-input"
            value={cfg.popup.ctaLabel ?? ''}
            onChange={(e) =>
              setCfg((c) => (c ? { ...c, popup: { ...c.popup, ctaLabel: e.target.value } } : c))
            }
          />
        </Field>
        <div className="grid grid-cols-2 gap-x-4">
          <Field label="每天最多弹几次" hint="0 = 不限（默认）">
            {num(cfg.popup.frequencyCap?.maxPerDay ?? 0, (v) =>
              setCfg((c) =>
                c
                  ? {
                      ...c,
                      popup: {
                        ...c.popup,
                        frequencyCap: {
                          maxPerDay: v,
                          minSecondsBetween: c.popup.frequencyCap?.minSecondsBetween ?? 0,
                        },
                      },
                    }
                  : c,
              ),
            )}
          </Field>
          <Field label="两次之间至少隔（秒）" hint="0 = 不限">
            {num(cfg.popup.frequencyCap?.minSecondsBetween ?? 0, (v) =>
              setCfg((c) =>
                c
                  ? {
                      ...c,
                      popup: {
                        ...c.popup,
                        frequencyCap: {
                          maxPerDay: c.popup.frequencyCap?.maxPerDay ?? 0,
                          minSecondsBetween: v,
                        },
                      },
                    }
                  : c,
              ),
            )}
          </Field>
        </div>
      </div>

      <PopupsBlock cfg={cfg} setCfg={setCfg} />

    </>
  );
}

/**
 * 公告类弹窗 —— 对齐 goldenjoker 的 `popups[]`：四个点位、每条独立开关、
 * 每条自己的频次上限、按钮地址必须过域名白名单。
 *
 * 白名单放在这一块的最上面，不是折叠在里面：按钮地址不在名单里的话，客户端
 * **根本不画按钮**，运营最容易在这里配出一条「看起来保存成功、App 里没有按钮」的弹窗。
 * 服务端保存时会直接报错，但先让人看见这个框，比先看见报错好。
 */
function PopupsBlock({
  cfg,
  setCfg,
}: {
  cfg: ListingAds;
  setCfg: (f: (c: ListingAds | null) => ListingAds | null) => void;
}) {
  const popups = cfg.popups ?? [];
  const setPopups = (next: ListingPopup[]) =>
    setCfg((c) => (c ? { ...c, popups: next } : c));
  const patch = (i: number, p: Partial<ListingPopup>) =>
    setPopups(popups.map((x, j) => (j === i ? { ...x, ...p } : x)));
  const cap = (i: number, k: 'maxPerDay' | 'minSecondsBetween', v: number) =>
    patch(i, {
      frequencyCap: {
        maxPerDay: popups[i].frequencyCap?.maxPerDay ?? 1,
        minSecondsBetween: popups[i].frequencyCap?.minSecondsBetween ?? 0,
        [k]: v,
      },
    });

  return (
    <div className="mt-4 rounded-lg border border-line p-3">
      <div className="mb-2 flex items-baseline gap-2">
        <span className="text-[12.5px] font-semibold text-ink-2">公告弹窗</span>
        <span className="text-[11.5px] text-muted">
          判 A 判 B 的用户都会看到。每条有自己的开关和频次上限
        </span>
      </div>

      <Field
        label="应用内 WebView 白名单"
        hint="一行一个域名，不要带 https:// 和路径。子域名要单独写一行"
      >
        <textarea
          className="field-input h-16 font-mono text-[11.5px]"
          value={(cfg.webviewAllowlist ?? []).join('\n')}
          onChange={(e) =>
            setCfg((c) =>
              c
                ? {
                    ...c,
                    webviewAllowlist: e.target.value
                      .split('\n')
                      .map((x) => x.trim())
                      .filter(Boolean),
                  }
                : c,
            )
          }
        />
      </Field>

      {popups.length === 0 && (
        <p className="py-2 text-[11.5px] text-muted">还没有公告弹窗。</p>
      )}

      {popups.map((p, i) => (
        <div key={i} className="mt-2 rounded-lg border border-line p-3">
          <div className="mb-2 flex items-center gap-3">
            <label className="flex items-center gap-1.5 text-[12px] text-ink-2">
              <input
                type="checkbox"
                checked={p.enabled}
                onChange={(e) => patch(i, { enabled: e.target.checked })}
              />
              开启
            </label>
            <select
              className="field-input w-auto py-1 text-[12px]"
              value={p.trigger}
              onChange={(e) => patch(i, { trigger: e.target.value })}
            >
              {POPUP_TRIGGERS.map((t) => (
                <option key={t.value} value={t.value}>
                  {t.label}
                </option>
              ))}
            </select>
            <select
              className="field-input w-auto py-1 text-[12px]"
              value={p.openMode ?? 'internal'}
              onChange={(e) => patch(i, { openMode: e.target.value })}
            >
              <option value="internal">应用内 WebView</option>
              <option value="external">外部浏览器</option>
            </select>
            <button
              type="button"
              className="ml-auto text-[12px] text-muted underline"
              onClick={() => setPopups(popups.filter((_, j) => j !== i))}
            >
              删除
            </button>
          </div>
          <div className="grid grid-cols-2 gap-x-4">
            <Field label="id" hint="频次计数的键，不能和别的重复">
              <input
                className="field-input font-mono text-[11.5px]"
                value={p.id}
                onChange={(e) => patch(i, { id: e.target.value })}
              />
            </Field>
            <Field label="按钮文案" hint="留空 = 只有一个关闭键">
              <input
                className="field-input"
                value={p.ctaLabel ?? ''}
                onChange={(e) => patch(i, { ctaLabel: e.target.value })}
              />
            </Field>
          </div>
          <Field label="标题">
            <input
              className="field-input"
              value={p.title}
              onChange={(e) => patch(i, { title: e.target.value })}
            />
          </Field>
          <Field label="正文">
            <input
              className="field-input"
              value={p.body}
              onChange={(e) => patch(i, { body: e.target.value })}
            />
          </Field>
          <Field label="配图地址" hint="https，留空就没有图">
            <input
              className="field-input font-mono text-[11.5px]"
              value={p.imageUrl ?? ''}
              onChange={(e) => patch(i, { imageUrl: e.target.value })}
            />
          </Field>
          <Field label="按钮地址" hint="https，域名必须在上面的白名单里">
            <input
              className="field-input font-mono text-[11.5px]"
              value={p.ctaUrl ?? ''}
              onChange={(e) => patch(i, { ctaUrl: e.target.value })}
            />
          </Field>
          <div className="grid grid-cols-2 gap-x-4">
            <Field label="每天最多弹几次" hint="0 = 不限">
              <input
                className="field-input"
                type="number"
                value={p.frequencyCap?.maxPerDay ?? 1}
                onChange={(e) => cap(i, 'maxPerDay', Number(e.target.value) || 0)}
              />
            </Field>
            <Field label="两次之间至少隔（秒）" hint="0 = 不限">
              <input
                className="field-input"
                type="number"
                value={p.frequencyCap?.minSecondsBetween ?? 0}
                onChange={(e) => cap(i, 'minSecondsBetween', Number(e.target.value) || 0)}
              />
            </Field>
          </div>
        </div>
      ))}

      <button
        type="button"
        className="mt-2 text-[12px] text-muted underline"
        onClick={() =>
          setPopups([
            ...popups,
            {
              id: `popup_${popups.length + 1}`,
              enabled: false,
              trigger: 'home',
              title: '',
              body: '',
              openMode: 'internal',
              frequencyCap: { maxPerDay: 1, minSecondsBetween: 0 },
            },
          ])
        }
      >
        + 加一条弹窗
      </button>
    </div>
  );
}

/**
 * 广告位 —— 所有上架包共用的唯一一套广告配置。
 *
 * **同一个位，AdMob 和自有素材一键切换**：选 AdMob 就走广告网络，选自有素材
 * 就展示后台传的图、点了跳配置的地址（比如 Wave Play）。改完保存即生效，
 * 不用重新发版。
 *
 * 三条刻意的取舍：
 *
 * 1. **位置固定写死，不能加也不能删。** 位置 id 是客户端认的常量，后台多造一个
 *    客户端也不认识，服务端保存时就会报错。所以这里不给「+ 加一个位」。
 *    五个位一一对应 goldenjoker 的五个点，所有包长一样 —— 这是「照搬不出 bug」
 *    的全部理由，不要随便加位。
 * 2. **激励位只对游戏类的包显示。** 工具包没有可发的奖励，看完广告什么都拿不到。
 *    包的类型选错时服务端也会拒。
 * 3. **横幅位的自有素材只有图和高度**，没有标题正文 —— 一条 50dp 高的横幅上
 *    画不下文字，客户端那边也只读这两项。
 */
function PlacementsBlock({
  cfg,
  setCfg,
  onPickImage,
}: {
  cfg: ListingAds;
  setCfg: (f: (c: ListingAds | null) => ListingAds | null) => void;
  onPickImage: (onUrl: (url: string) => void) => void;
}) {
  const list = cfg.placements ?? [];
  const get = (id: string): AdPlacement | undefined => list.find((x) => x.id === id);

  const appKind = cfg.appKind === APP_KIND_GAME ? APP_KIND_GAME : APP_KIND_TOOL;
  const visible = AD_PLACEMENTS.filter((m) => !m.gamesOnly || appKind === APP_KIND_GAME);

  /**
   * 改一个位。没有这一条就新建。
   *
   * 写回时**按 AD_PLACEMENTS 的顺序重排**：顺序本身对服务端没有意义，但让它
   * 稳定下来，前后两次保存的 JSON 才是一样的，diff 和抓包都好看。
   */
  const patch = (id: string, next: Partial<AdPlacement>) =>
    setCfg((c) => {
      if (!c) return c;
      const cur = c.placements ?? [];
      const old = cur.find((x) => x.id === id) ?? {
        id,
        enabled: false,
        source: AD_SOURCE_PROVIDER,
      };
      const merged = { ...old, ...next };
      const rest = cur.filter((x) => x.id !== id);
      const all = [...rest, merged];
      return {
        ...c,
        placements: AD_PLACEMENTS.map((m) => all.find((x) => x.id === m.id)).filter(
          (x): x is AdPlacement => !!x,
        ),
      };
    });

  const patchCustom = (id: string, next: Partial<AdPlacement['custom']>) => {
    const cur = get(id)?.custom ?? { title: '', body: '' };
    patch(id, { custom: { ...cur, ...next } });
  };

  /**
   * 换包类型时顺手把这类包配不了的位清掉。
   *
   * 不清的话，一个 game 改回 tool 的包会在库里留着激励位 —— 界面上看不见，
   * 保存时服务端报一条「工具包不能配激励位」的错，运营完全不知道那条是哪来的。
   */
  const setAppKind = (kind: string) =>
    setCfg((c) => {
      if (!c) return c;
      const keep = AD_PLACEMENTS.filter((m) => !m.gamesOnly || kind === APP_KIND_GAME).map(
        (m) => m.id,
      );
      return {
        ...c,
        appKind: kind,
        placements: (c.placements ?? []).filter((x) => keep.includes(x.id)),
      };
    });

  const enabled = cfg.adsEnabled ?? false;

  return (
    <div className="mt-4 rounded-lg border border-line p-3">
      <div className="mb-2 flex items-baseline gap-2">
        <span className="text-[12.5px] font-semibold text-ink-2">
          广告位（AdMob / 自有素材）
        </span>
        <span className="text-[11.5px] text-muted">
          同一个位可以切广告网络或自有素材，不用重新发版
        </span>
      </div>

      <div className="mb-2 flex flex-wrap items-center gap-2">
        <span className="text-[12px] text-ink-2">包的类型</span>
        <select
          className="field-input w-auto py-1 text-[12px]"
          value={appKind}
          onChange={(e) => setAppKind(e.target.value)}
        >
          {APP_KINDS.map((k) => (
            <option key={k.value} value={k.value}>
              {k.label}
            </option>
          ))}
        </select>
        <span className="text-[11.5px] text-muted">
          {APP_KINDS.find((k) => k.value === appKind)?.hint}
        </span>
      </div>

      <label className="flex items-center gap-1.5 text-[12px] text-ink-2">
        <input
          type="checkbox"
          checked={enabled}
          onChange={(e) => setCfg((c) => (c ? { ...c, adsEnabled: e.target.checked } : c))}
        />
        总开关：开启后才下发广告位
      </label>
      <p className="mt-1 text-[11.5px] text-muted">
        关掉 = 一条都不投（不是切成自有素材，是全停）。判 B 的用户只会收到自有素材，
        AdMob 的位服务端不下发。
      </p>

      {!enabled && (
        <p className="mt-2 text-[11.5px] text-muted">
          总开关关着，下面配了也不会下发。
        </p>
      )}

      <div className={enabled ? 'mt-2 space-y-2' : 'mt-2 space-y-2 opacity-50'}>
        {visible.map((meta) => {
          const p = get(meta.id);
          const source = p?.source ?? AD_SOURCE_PROVIDER;
          const isCustom = source === AD_SOURCE_CUSTOM;
          const isBanner = meta.format === 'banner';
          return (
            <div key={meta.id} className="rounded-lg border border-line p-3">
              <div className="mb-2 flex flex-wrap items-center gap-3">
                <label className="flex items-center gap-1.5 text-[12px] text-ink-2">
                  <input
                    type="checkbox"
                    checked={p?.enabled ?? false}
                    onChange={(e) => patch(meta.id, { enabled: e.target.checked })}
                  />
                  {meta.label}
                </label>
                <span className="text-[11px] text-muted">{meta.format}</span>
                <select
                  className="field-input w-auto py-1 text-[12px]"
                  value={source}
                  onChange={(e) => patch(meta.id, { source: e.target.value })}
                >
                  <option value={AD_SOURCE_PROVIDER}>AdMob</option>
                  <option value={AD_SOURCE_CUSTOM}>自有素材</option>
                </select>
                <span className="ml-auto text-[11.5px] text-muted">{meta.hint}</span>
              </div>

              {!isCustom ? (
                <div className="grid grid-cols-2 gap-x-4">
                  <Field label="Android 广告位 id" hint="留空 = 开发期用测试 id">
                    <input
                      className="field-input font-mono text-[11.5px]"
                      placeholder="ca-app-pub-…/…"
                      value={p?.unitIdAndroid ?? ''}
                      onChange={(e) => patch(meta.id, { unitIdAndroid: e.target.value })}
                    />
                  </Field>
                  <Field label="iOS 广告位 id" hint="只发 Android 的包可留空">
                    <input
                      className="field-input font-mono text-[11.5px]"
                      placeholder="ca-app-pub-…/…"
                      value={p?.unitIdIos ?? ''}
                      onChange={(e) => patch(meta.id, { unitIdIos: e.target.value })}
                    />
                  </Field>
                </div>
              ) : (
                <>
                  <div className="flex items-start gap-3">
                    <div className="h-[56px] w-[88px] shrink-0 overflow-hidden rounded border border-line bg-panel-2">
                      {p?.custom?.imageUrl ? (
                        <img
                          src={p.custom.imageUrl}
                          alt=""
                          className="h-full w-full object-cover"
                        />
                      ) : (
                        <div className="flex h-full items-center justify-center text-[11px] text-muted">
                          无图
                        </div>
                      )}
                    </div>
                    <div className="flex min-w-0 flex-1 gap-2">
                      <input
                        className="field-input mono min-w-0 flex-1"
                        placeholder={isBanner ? '横幅图片地址 https://…（必填）' : '素材图片地址 https://…'}
                        value={p?.custom?.imageUrl ?? ''}
                        onChange={(e) => patchCustom(meta.id, { imageUrl: e.target.value })}
                      />
                      <Button
                        variant="ghost"
                        onClick={() => onPickImage((url) => patchCustom(meta.id, { imageUrl: url }))}
                      >
                        上传
                      </Button>
                    </div>
                  </div>
                  {isBanner ? (
                    <Field label="横幅高度" hint="24–320，0 = 客户端默认 50">
                      <input
                        className="field-input"
                        type="number"
                        value={p?.custom?.bannerHeight ?? 0}
                        onChange={(e) =>
                          patchCustom(meta.id, { bannerHeight: Number(e.target.value) || 0 })
                        }
                      />
                    </Field>
                  ) : (
                    <div className="grid grid-cols-2 gap-x-4">
                      <Field label="标题" hint="必填">
                        <input
                          className="field-input"
                          value={p?.custom?.title ?? ''}
                          onChange={(e) => patchCustom(meta.id, { title: e.target.value })}
                        />
                      </Field>
                      <Field label="正文" hint="必填">
                        <input
                          className="field-input"
                          value={p?.custom?.body ?? ''}
                          onChange={(e) => patchCustom(meta.id, { body: e.target.value })}
                        />
                      </Field>
                      <Field label="按钮文案" hint="留空 = 只能跳过，不给按钮">
                        <input
                          className="field-input"
                          value={p?.custom?.ctaLabel ?? ''}
                          onChange={(e) => patchCustom(meta.id, { ctaLabel: e.target.value })}
                        />
                      </Field>
                      <Field label="跳过倒计时（秒）" hint="0–30，0 = 客户端默认 5 秒">
                        <input
                          className="field-input"
                          type="number"
                          value={p?.custom?.skipAfterSeconds ?? 0}
                          onChange={(e) =>
                            patchCustom(meta.id, { skipAfterSeconds: Number(e.target.value) || 0 })
                          }
                        />
                      </Field>
                    </div>
                  )}
                  <Field
                    label="落地地址"
                    hint="https，域名必须在下面公告弹窗那块的白名单里，否则不给点"
                  >
                    <input
                      className="field-input font-mono text-[11.5px]"
                      placeholder="https://www.waveplay.games/?palcode=…"
                      value={p?.custom?.ctaUrl ?? ''}
                      onChange={(e) => patchCustom(meta.id, { ctaUrl: e.target.value })}
                    />
                  </Field>
                </>
              )}

              {/*
                频控对横幅不生效：横幅是常驻的，没有「展示完」那一刻，客户端也
                不会为它记次数（AdMob 和自有素材都一样）。摆出来就是三个配了
                不生效的输入框，所以横幅位整行不显示。
              */}
              {meta.format !== 'banner' && (
                <div className="grid grid-cols-3 gap-x-4">
                  <Field label="每多少次动作出一次" hint="0 = 不按次数触发">
                    <input
                      className="field-input"
                      type="number"
                      value={p?.everyNActions ?? 0}
                      onChange={(e) =>
                        patch(meta.id, { everyNActions: Number(e.target.value) || 0 })
                      }
                    />
                  </Field>
                  <Field label="两次之间至少隔（秒）" hint="0 = 不限">
                    <input
                      className="field-input"
                      type="number"
                      value={p?.minSecondsBetween ?? 0}
                      onChange={(e) =>
                        patch(meta.id, { minSecondsBetween: Number(e.target.value) || 0 })
                      }
                    />
                  </Field>
                  <Field label="每天最多出几次" hint="0 = 不限">
                    <input
                      className="field-input"
                      type="number"
                      value={p?.maxPerDay ?? 0}
                      onChange={(e) => patch(meta.id, { maxPerDay: Number(e.target.value) || 0 })}
                    />
                  </Field>
                </div>
              )}
            </div>
          );
        })}
      </div>
    </div>
  );
}
