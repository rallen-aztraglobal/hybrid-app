import { keepPreviousData, useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  brandApi,
  buildApi,
  channelApi,
  deviceApi,
  listingAdsApi,
  listingApi,
  listingCampaignApi,
  permsApi,
  popupApi,
  pushApi,
  rolesApi,
  signingKeyApi,
  storeApi,
  usersApi,
} from '@/lib/api';
import { useAuthStore } from '@/store/authStore';
import type { PushScheduleAction, PushSchedulePayload } from '@/lib/pushSchedule';
import type {
  AdminUserInput,
  BrandCode,
  BuildJobRequest,
  ChannelInput,
  DeviceFilter,
  DomainEntry,
  ListingAds,
  ListingCampaignInput,
  ListingCampaignSendResult,
  ListingInput,
  PopupInput,
  PopupListFilter,
  PopupPositionCode,
  PopupStatsQuery,
  PushCampaignInput,
  PushSendResult,
  RoleInput,
  StoreInput,
  StoreUpdateInput,
} from '@/lib/types';

/**
 * 服务端状态层（TanStack Query）。组件只消费这些 hook，不直接碰 api 模块，
 * 便于缓存、失效、乐观更新统一管理。
 */

export const qk = {
  brands: ['brands'] as const,
  brandDomains: (code: BrandCode) => ['brands', code, 'domains'] as const,
  channels: ['channels'] as const,
  channel: (id: string) => ['channels', id] as const,
  builds: (brand?: BrandCode) => ['builds', brand ?? 'all'] as const,
  buildLogs: (jobId: string) => ['builds', 'logs', jobId] as const,
  pushStatus: ['push', 'status'] as const,
  pushCampaigns: (brand?: BrandCode) => ['push', 'campaigns', brand ?? 'all'] as const,
  pushCampaign: (id: string) => ['push', 'campaigns', id] as const,
  pushAudience: (appIds: string[]) => ['push', 'audience', ...appIds.slice().sort()] as const,
  stores: ['stores'] as const,
  signingKeys: ['signing-keys'] as const,
  listings: ['listings'] as const,
  listingGateLogs: (id: string) => ['listings', id, 'gateLogs'] as const,
  listingAds: (id: string) => ['listings', id, 'ads'] as const,
  listingCampaigns: ['push', 'listing-campaigns'] as const,
  permsCatalog: ['perms', 'catalog'] as const,
  popupPositions: ['popups', 'positions'] as const,
  popups: (f: PopupListFilter) => ['popups', 'list', f.position ?? '', f.brand ?? '', f.status ?? '', f.keyword ?? ''] as const,
  popup: (id: number) => ['popups', 'detail', id] as const,
  popupStats: (q: PopupStatsQuery) =>
    ['popups', 'stats', q.from ?? '', q.to ?? '', q.brand ?? '', q.appId ?? '', q.popupId ?? 0, q.position ?? ''] as const,
  popupRuntime: (appId: string, country: string) => ['popups', 'runtime', appId, country] as const,
  roles: ['roles'] as const,
  users: ['users'] as const,
  devices: (filter: DeviceFilter) =>
    [
      'devices',
      (filter.applicationIds ?? []).join(','),
      filter.device ?? '',
      filter.packageName ?? '',
      filter.from ?? '',
      filter.to ?? '',
      filter.activeFrom ?? '',
      filter.activeTo ?? '',
      filter.page,
      filter.pageSize,
    ] as const,
};

export function useBrands() {
  return useQuery({ queryKey: qk.brands, queryFn: brandApi.list });
}

export function useChannels() {
  return useQuery({ queryKey: qk.channels, queryFn: channelApi.list });
}

export function useChannel(id: string | null) {
  return useQuery({
    queryKey: id ? qk.channel(id) : ['channels', 'none'],
    queryFn: () => channelApi.get(id!),
    enabled: !!id,
  });
}

export function useBrandDomains(code: BrandCode) {
  return useQuery({ queryKey: qk.brandDomains(code), queryFn: () => brandApi.getDomains(code) });
}

export function useBuildJobs(brand?: BrandCode) {
  return useQuery({ queryKey: qk.builds(brand), queryFn: () => buildApi.listJobs(brand) });
}

/** 应用商店清单（含 disabled）。渠道表单只取 enabled 项，设置页展示全部。 */
export function useStores() {
  return useQuery({ queryKey: qk.stores, queryFn: storeApi.list });
}

/** 签名 key 清单（含默认项，id===''）。清单固定很短，长缓存即可。 */
export function useSigningKeys() {
  return useQuery({ queryKey: qk.signingKeys, queryFn: signingKeyApi.list, staleTime: 5 * 60_000 });
}

// ---------- mutations ----------

export function useSaveChannel() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ id, input }: { id?: string; input: ChannelInput }) =>
      id ? channelApi.update(id, input) : channelApi.create(input),
    // onSettled：图片上传失败时基本信息其实已落库，也要刷新列表。
    onSettled: () => {
      void qc.invalidateQueries({ queryKey: qk.channels });
      void qc.invalidateQueries({ queryKey: qk.brands });
    },
  });
}

/** 卡片就地改「线上版本号」（只发这一个字段）；成功后失效渠道列表让各处展示同步。 */
export function useSaveChannelLiveVersion() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ id, liveVersion }: { id: string; liveVersion: string }) =>
      channelApi.updateLiveVersion(id, liveVersion),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: qk.channels });
    },
  });
}

export function useArchiveChannel() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (id: string) => channelApi.archive(id),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: qk.channels });
      void qc.invalidateQueries({ queryKey: qk.brands });
    },
  });
}

export function useSaveBrandDomains(code: BrandCode) {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (domains: DomainEntry[]) => brandApi.updateDomains(code, domains),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: qk.brandDomains(code) });
      void qc.invalidateQueries({ queryKey: qk.brands });
    },
  });
}

/** 保存品牌级 Adjust 短链 host（仅 bp 品牌在 UI 展示入口，见 BrandDomainsCard）。 */
export function useUpdateBrandAdjust(code: BrandCode) {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (adjustDeepLinkHost: string) => brandApi.updateAdjust(code, adjustDeepLinkHost),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: qk.brands });
    },
  });
}

// ---------- 应用商店 mutations ----------

export function useCreateStore() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (input: StoreInput) => storeApi.create(input),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: qk.stores });
    },
  });
}

export function useUpdateStore() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ id, input }: { id: number; input: StoreUpdateInput }) => storeApi.update(id, input),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: qk.stores });
    },
  });
}

export function useDeleteStore() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (id: number) => storeApi.remove(id),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: qk.stores });
    },
  });
}

export function useSubmitBuildJob() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (req: BuildJobRequest) => buildApi.submitJob(req),
    onSuccess: (job) => {
      void qc.invalidateQueries({ queryKey: qk.builds(job.brandCode) });
      void qc.invalidateQueries({ queryKey: qk.builds() });
    },
  });
}

// =========================================================================
// 推送管理查询 hooks（07-push.md）
// =========================================================================

export function usePushStatus() {
  return useQuery({ queryKey: qk.pushStatus, queryFn: pushApi.getStatus, staleTime: 60_000 });
}

export function usePushCampaigns(brand?: BrandCode) {
  return useQuery({
    queryKey: qk.pushCampaigns(brand),
    queryFn: () => pushApi.listCampaigns(brand),
  });
}

export function usePushCampaign(id: string | null) {
  return useQuery({
    queryKey: id ? qk.pushCampaign(id) : ['push', 'none'],
    queryFn: () => pushApi.getCampaign(id!),
    enabled: !!id,
  });
}

export function usePushAudience(appIds: string[]) {
  return useQuery({
    queryKey: qk.pushAudience(appIds),
    queryFn: () => pushApi.getAudience(appIds),
    enabled: appIds.length > 0,
    staleTime: 30_000,
  });
}

export function useSavePushCampaign() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ id, input }: { id?: string; input: PushCampaignInput }) =>
      id ? pushApi.updateCampaign(id, input) : pushApi.createCampaign(input),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: ['push', 'campaigns'] });
    },
  });
}

export function useSendPushCampaign() {
  const qc = useQueryClient();
  return useMutation<PushSendResult, Error, { id: string; dryRun?: boolean }>({
    mutationFn: ({ id, dryRun }) => pushApi.sendCampaign(id, dryRun),
    onSuccess: (result) => {
      // dry-run 时 campaign 状态未变、历史列表不应出现新完成记录，不做 invalidate。
      // 真发时刷新列表 + 详情，让状态更新可见。
      if (!result.dryRun) {
        void qc.invalidateQueries({ queryKey: ['push', 'campaigns'] });
        void qc.invalidateQueries({ queryKey: qk.pushCampaign(result.campaign.id) });
      }
    },
  });
}

// =========================================================================
// 上架包管理查询 hooks（09-listing.md / ADR-0014）
// =========================================================================

/** 全量上架包（含品牌/域名/网关）；数据量小，页面自行按平台/状态/关键词过滤，不做服务端分页。 */
export function useListings() {
  return useQuery({ queryKey: qk.listings, queryFn: listingApi.list });
}

export function useSaveListing() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ id, input }: { id?: string; input: ListingInput }) =>
      id ? listingApi.update(id, input) : listingApi.create(input),
    // 用 onSettled（而非 onSuccess）：保存是多步提交（基本信息→域名→网关规则→总开关，
    // 见 lib/api.ts applyListingSideEffects），后面某一步失败时前面的步骤已经落库，
    // 缓存也要刷新以反映「部分保存成功」的真实后端状态，不能让 UI 停留在旧快照上。
    onSettled: () => {
      void qc.invalidateQueries({ queryKey: qk.listings });
    },
  });
}

export function useDeleteListing() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (id: string) => listingApi.remove(id),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: qk.listings });
    },
  });
}

/** 网关试算（后台自查工具）：每次调用都是独立一次性动作，用 mutation 而非 query。 */
export function useTestListingGate() {
  return useMutation({
    mutationFn: ({ id, ip, timezone }: { id: string; ip: string; timezone: string }) =>
      listingApi.testGate(id, ip, timezone),
  });
}

/** 判定流水，惰性加载（enabled 由调用方控制，避免抽屉一打开就多发一个请求）。 */
export function useListingGateLogs(id: string | null, enabled: boolean) {
  return useQuery({
    queryKey: id ? qk.listingGateLogs(id) : ['listings', 'none', 'gateLogs'],
    queryFn: () => listingApi.gateLogs(id!, 100),
    enabled: !!id && enabled,
  });
}

export function useSchedulePushCampaign() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ id, payload }: { id: string; payload: PushSchedulePayload }) =>
      pushApi.scheduleCampaign(id, payload),
    onSuccess: (campaign) => {
      void qc.invalidateQueries({ queryKey: ['push', 'campaigns'] });
      void qc.invalidateQueries({ queryKey: qk.pushCampaign(campaign.id) });
    },
  });
}

// =========================================================================
// 上架包推送查询 hooks（09-listing.md §6）
// =========================================================================

/** 上架包推送活动列表（kind=listing，与渠道推送历史分开展示）。 */
export function useListingCampaigns() {
  return useQuery({ queryKey: qk.listingCampaigns, queryFn: listingCampaignApi.listCampaigns });
}

/** 创建上架包推送活动草稿。后端无编辑端点，创建成功后内容视为锁定。 */
export function useCreateListingCampaign() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (input: ListingCampaignInput) => listingCampaignApi.createCampaign(input),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: qk.listingCampaigns });
    },
  });
}

/** 上架包活动设置定时 / 周期（仅 draft；到点同样只投 B 面设备）。 */
export function useScheduleListingCampaign() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ id, payload }: { id: string; payload: PushSchedulePayload }) =>
      listingCampaignApi.scheduleCampaign(id, payload),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: qk.listingCampaigns });
    },
  });
}

/** 定时任务 暂停 / 恢复 / 取消（渠道与上架包共用端点），成功后两类列表都刷新。 */
export function usePushScheduleAction() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ id, action }: { id: string; action: PushScheduleAction }) => pushApi.scheduleAction(id, action),
    onSettled: () => {
      void qc.invalidateQueries({ queryKey: ['push'] });
    },
  });
}

/** 发送（dry-run 预览 / 真发）。统一用 onSettled 失效列表缓存，保证 status/统计数字与后端一致。 */
export function useSendListingCampaign() {
  const qc = useQueryClient();
  return useMutation<ListingCampaignSendResult, Error, { id: string; dryRun: boolean }>({
    mutationFn: ({ id, dryRun }) => listingCampaignApi.sendCampaign(id, dryRun),
    onSettled: () => {
      void qc.invalidateQueries({ queryKey: qk.listingCampaigns });
    },
  });
}

// ——— 上架包广告位配置 ———

export function useListingAds(id: string | null) {
  return useQuery({
    queryKey: id ? qk.listingAds(id) : ['listings', 'none', 'ads'],
    queryFn: () => listingAdsApi.get(id!),
    enabled: !!id,
  });
}

export function useSaveListingAds() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ id, cfg }: { id: string; cfg: ListingAds }) => listingAdsApi.save(id, cfg),
    onSuccess: (_d, { id }) => {
      void qc.invalidateQueries({ queryKey: qk.listingAds(id) });
    },
  });
}

// =========================================================================
// RBAC：权限点清单 + 角色 + 用户（10-rbac.md）
// =========================================================================

/** 权限点清单（登录即可），渲染角色管理的勾选树；变化极少，长缓存。 */
export function usePermsCatalog() {
  return useQuery({ queryKey: qk.permsCatalog, queryFn: permsApi.catalog, staleTime: 5 * 60_000 });
}

/** 角色列表（需 role:manage，仅在角色管理分区渲染时才会被组件挂载触发请求）。 */
export function useRoles() {
  return useQuery({ queryKey: qk.roles, queryFn: rolesApi.list });
}

export function useSaveRole() {
  const qc = useQueryClient();
  const refreshMe = useAuthStore((s) => s.refreshMe);
  return useMutation({
    mutationFn: ({ id, input }: { id?: string; input: RoleInput }) => (id ? rolesApi.update(id, input) : rolesApi.create(input)),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: qk.roles });
      // 编辑的可能正是当前登录用户所属的角色（权限即时收紧/放宽）：立即拉最新 perms 自愈
      // 侧边栏/按钮显隐，不必等下一次 401 才被踢、或手动刷新页面。
      void refreshMe();
    },
  });
}

export function useUploadAdImage() {
  return useMutation({ mutationFn: (file: File) => listingAdsApi.uploadImage(file) });
}

export function useDeleteRole() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (id: string) => rolesApi.remove(id),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: qk.roles });
    },
  });
}

/** 用户列表（需 user:manage）。 */
export function useUsers() {
  return useQuery({ queryKey: qk.users, queryFn: usersApi.list });
}

export function useCreateUser() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (input: AdminUserInput) => usersApi.create(input),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: qk.users });
      // 新用户挂到某角色下，该角色 userCount 变化。
      void qc.invalidateQueries({ queryKey: qk.roles });
    },
  });
}

export function useUpdateUserRole() {
  const qc = useQueryClient();
  const refreshMe = useAuthStore((s) => s.refreshMe);
  return useMutation({
    mutationFn: ({ id, roleId }: { id: string; roleId: string }) => usersApi.updateRole(id, roleId),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: qk.users });
      void qc.invalidateQueries({ queryKey: qk.roles });
      // 可能改的正是当前登录用户自己的角色：立即拉最新 perms 自愈界面，不必等下一次 401。
      void refreshMe();
    },
  });
}

export function useResetUserPassword() {
  return useMutation({
    mutationFn: ({ id, password }: { id: string; password: string }) => usersApi.resetPassword(id, password),
  });
}

export function useDeleteUser() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (id: string) => usersApi.remove(id),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: qk.users });
      void qc.invalidateQueries({ queryKey: qk.roles });
    },
  });
}

// =========================================================================
// 设备管理（GET /api/devices）
// =========================================================================

/** 设备列表（分页 + 筛选）；keepPreviousData 让翻页时旧数据先留在屏幕上，不闪白。 */
export function useDevices(filter: DeviceFilter) {
  return useQuery({
    queryKey: qk.devices(filter),
    queryFn: () => deviceApi.listDevices(filter),
    placeholderData: keepPreviousData,
  });
}

// ---------- 弹窗管理（12-popup.md） ----------

export function usePopupPositions() {
  return useQuery({ queryKey: qk.popupPositions, queryFn: popupApi.listPositions });
}

export function useSetPopupPosition() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ code, enabled }: { code: PopupPositionCode; enabled: boolean }) =>
      popupApi.setPositionEnabled(code, enabled),
    onSuccess: () => {
      // 位置开关会改变每个弹窗的 positionEnabled 回显，列表一并失效
      void qc.invalidateQueries({ queryKey: ['popups'] });
    },
  });
}

export function usePopups(filter: PopupListFilter) {
  return useQuery({ queryKey: qk.popups(filter), queryFn: () => popupApi.list(filter), placeholderData: keepPreviousData });
}

/** 全量弹窗（不带筛选）：位置开关条的计数、看板的弹窗名解析共用。 */
export function useAllPopups() {
  return usePopups({});
}

export function usePopupDetail(id: number | null) {
  return useQuery({
    queryKey: id ? qk.popup(id) : ['popups', 'detail', 'none'],
    queryFn: () => popupApi.get(id!),
    enabled: !!id,
    staleTime: 0,
    gcTime: 0, // 编辑抽屉每次打开都要拿最新详情，不复用旧缓存
  });
}

export function useSavePopup() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ id, input }: { id?: number; input: PopupInput }) =>
      id ? popupApi.update(id, input) : popupApi.create(input),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: ['popups'] });
    },
  });
}

export function useSetPopupEnabled() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: ({ id, enabled }: { id: number; enabled: boolean }) => popupApi.setEnabled(id, enabled),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: ['popups'] });
    },
  });
}

export function useDeletePopup() {
  const qc = useQueryClient();
  return useMutation({
    mutationFn: (id: number) => popupApi.remove(id),
    onSuccess: () => {
      void qc.invalidateQueries({ queryKey: ['popups'] });
    },
  });
}

export function usePopupStats(q: PopupStatsQuery, enabled = true) {
  return useQuery({
    queryKey: qk.popupStats(q),
    queryFn: () => popupApi.stats(q),
    enabled,
    placeholderData: keepPreviousData,
  });
}

/** 运行时预览：手动触发（appId 为空不请求）。 */
export function usePopupRuntimePreview(appId: string, country: string, nonce: number) {
  return useQuery({
    queryKey: [...qk.popupRuntime(appId, country), nonce],
    queryFn: () => popupApi.runtimePreview(appId, country || undefined),
    enabled: !!appId && nonce > 0,
    staleTime: 0,
  });
}
