package service

import (
	"context"
	"fmt"
	"net/url"
	"regexp"
	"strings"

	"github.com/hybrid-app/server/internal/model"
	"github.com/hybrid-app/server/internal/repo"
)

// CreateChannelInput 新增渠道入参。
// applicationId 不在入参里：按 ADR-0009 由 <品牌包前缀>.<flavor> 派生，不信任外部传入。
//
// AdjustAppToken/AdjustEvents（ADR-0013）：JSON 字段名 adjustAppToken / adjustEvents，
// 与本结构体其余字段一致走 camelCase。二者均可选——空 App Token 表示该渠道未绑定 Adjust（合法状态）。
type CreateChannelInput struct {
	BrandCode      string            `json:"brandCode" validate:"required"`
	FlavorName     string            `json:"flavorName" validate:"required"`
	PalCode        string            `json:"palCode" validate:"required"`
	AppName        string            `json:"appName" validate:"required"`
	Remark         string            `json:"remark"`
	LiveVersion    string            `json:"liveVersion"`
	SigningKey     string            `json:"signingKey"`
	StoreID        *uint64           `json:"storeId"`
	AdjustAppToken string            `json:"adjustAppToken"`
	AdjustEvents   map[string]string `json:"adjustEvents"`
	// HMSEnabled 是否集成华为 HMS/OAID：不传（null）= 跟随默认规则（品牌整体开 HMS 或 _hw 华为商店包），
	// 传 true/false = 该渠道显式指定（见 model.Channel.HMSEnabled）。
	HMSEnabled *bool `json:"hmsEnabled"`
	// AdjustBpRawEvents：BP 原始事件开关，未传 = false（不启用）。只有所属品牌 code == "bp" 时
	// 才允许传 true，否则 400（见 validateAdjustBpRawEvents）。
	AdjustBpRawEvents *bool `json:"adjustBpRawEvents"`
	// AfOneLinkHost：AppsFlyer OneLink 子域名，可选，未传/空 = 未配置。规范化与格式校验见
	// normalizeAfOneLinkHost，跨渠道唯一。
	AfOneLinkHost string `json:"afOneLinkHost"`
	// ExtraQuery：落地页自定义附加参数，选填，运营从 ? 开始手输（见 normalizeChannelExtraQuery）。
	ExtraQuery string `json:"extraQuery"`
	// AdjustDefaultTracker：Adjust 默认跟踪链接 token，选填。仅开启了传音归因的渠道可填，
	// 未开启却传非空 → 400（ADR-0022）。规范化见 normalizeAdjustDefaultTracker。
	AdjustDefaultTracker string `json:"adjustDefaultTracker"`
	// TranssionAttribution 是否打传音归因标记：不传（null）= 跟随默认规则（应用商店为传音即开），
	// 传 true/false = 该渠道显式指定，非传音商店的包也可以开（见 model.Channel.TranssionAttribution）。
	TranssionAttribution *bool `json:"transsionAttribution"`
}

// UpdateChannelInput 修改渠道入参（指针字段表示可选更新）。
// 无 applicationId：改 flavor 会自动重新派生 appId；palCode 可自由编辑（不再唯一）。
//
// AdjustAppToken/AdjustEvents 同样是指针字段（未传 = 不改动）：
//   - AdjustAppToken 传空字符串 → 显式解绑 Adjust；
//   - AdjustEvents 传 nil/空对象 → 清空事件表。
//
// LiveVersion（线上版本号，人工备忘）：传空字符串 → 清空；未传 → 不改动。
// 卡片上的就地编辑只发这一个字段，其余字段保持原值。
//
// SigningKey（签名 key 注册表 ID）：未传 → 不改动；传 "" → 恢复默认 key；传其它值必须是
// 已注册的 key ID，否则 400。DB 只存 ID，不存密钥材料（见 model.SigningKeyInfo）。
type UpdateChannelInput struct {
	FlavorName     *string            `json:"flavorName"`
	PalCode        *string            `json:"palCode"`
	AppName        *string            `json:"appName"`
	Status         *string            `json:"status"`
	Remark         *string            `json:"remark"`
	LiveVersion    *string            `json:"liveVersion"`
	SigningKey     *string            `json:"signingKey"`
	AdjustAppToken *string            `json:"adjustAppToken"`
	AdjustEvents   *map[string]string `json:"adjustEvents"`
	// HMSEnabled 是否集成华为 HMS/OAID：未传 = 不改动（含保持「跟随默认规则」的 NULL 状态）；
	// 传 true/false = 显式固化该渠道的取值。
	HMSEnabled *bool `json:"hmsEnabled"`
	// AdjustBpRawEvents：未传 = 不改动；传了必须满足「只有 bp 品牌渠道能置 true」（校验时用渠道
	// 当前所属品牌，flavor 变更不影响所属品牌）。
	AdjustBpRawEvents *bool `json:"adjustBpRawEvents"`
	// AfOneLinkHost：未传 = 不改动；传 "" = 清空（该包不再注册 App Links）；其它值规范化后校验格式与唯一（排除自身）。
	AfOneLinkHost *string `json:"afOneLinkHost"`
	// ExtraQuery：未传 = 不改动；传 "" = 清空；其它值规范化后保存（见 normalizeChannelExtraQuery）。
	ExtraQuery *string `json:"extraQuery"`
	// AdjustDefaultTracker：未传 = 不改动；传 "" = 清空；非空仅开启了传音归因的渠道可填（ADR-0022）。
	AdjustDefaultTracker *string `json:"adjustDefaultTracker"`
	// TranssionAttribution 是否打传音归因标记：未传 = 不改动（含保持「跟随默认规则」的 NULL 状态）；
	// 传 true/false = 显式固化该渠道的取值。关闭时须同时清空 adjustDefaultTracker，否则 400。
	TranssionAttribution *bool `json:"transsionAttribution"`
}

// ListChannels 列表查询，并为每条渠道填充 latestApkUrl（按 flavor 取最近成功构建产物，ADR-0008）。
func (s *Service) ListChannels(ctx context.Context, f repo.ChannelFilter) ([]model.Channel, int64, error) {
	list, total, err := s.repo.ListChannels(ctx, f)
	if err != nil {
		return nil, 0, err
	}
	if len(list) > 0 {
		flavors := make([]string, len(list))
		for i := range list {
			flavors[i] = list[i].FlavorName
		}
		latest, err := s.repo.LatestArtifactURLsByFlavors(ctx, flavors)
		if err != nil {
			return nil, 0, err
		}
		for i := range list {
			list[i].LatestApkURL = latest[list[i].FlavorName]
		}
	}
	return list, total, nil
}

// GetChannel 详情。
func (s *Service) GetChannel(ctx context.Context, id uint64) (*model.Channel, error) {
	return s.repo.GetChannel(ctx, id)
}

// CreateChannel 新增渠道。applicationId 派生自品牌包前缀 + flavor；唯一性以 applicationId 与 (brand,flavor) 为准（ADR-0009）。
func (s *Service) CreateChannel(ctx context.Context, in CreateChannelInput) (*model.Channel, error) {
	in.normalize()
	if err := in.validate(); err != nil {
		return nil, err
	}
	adjustToken, err := normalizeAdjustAppToken(in.AdjustAppToken)
	if err != nil {
		return nil, err
	}
	if err := validateAdjustEvents(in.AdjustEvents); err != nil {
		return nil, err
	}
	afHost, err := normalizeAfOneLinkHost(in.AfOneLinkHost)
	if err != nil {
		return nil, err
	}
	extraQuery, err := normalizeChannelExtraQuery(in.ExtraQuery)
	if err != nil {
		return nil, err
	}
	defaultTracker, err := normalizeAdjustDefaultTracker(in.AdjustDefaultTracker)
	if err != nil {
		return nil, err
	}

	brand, err := s.repo.GetBrandByCode(ctx, in.BrandCode)
	if err != nil {
		return nil, errBadRequest(fmt.Sprintf("品牌 %q 不存在", in.BrandCode))
	}
	// 只做上架包的品牌不能建渠道（ADR-0017）：它不在 app/build.gradle 的 brandConfig 里，
	// 渠道真被建出来并由 CLI 渲染进 channels/<brand>.csv 的话，Gradle 配置阶段会直接报错。
	if !brand.SupportsChannels {
		return nil, errBadRequest(fmt.Sprintf("品牌 %q 只支持上架包，不能建小渠道包", brand.Name))
	}
	if err := validateAdjustBpRawEvents(brand.Code, in.AdjustBpRawEvents); err != nil {
		return nil, err
	}

	if err := s.ensureAfOneLinkHostUnique(ctx, afHost, 0); err != nil {
		return nil, err
	}

	// 若指定了应用商店，校验其存在且已启用；并要求 flavor 以 "_"+store.Code 结尾，
	// 保证派生出的 applicationId 分段与所选商店一致。
	storeCode := ""
	if in.StoreID != nil {
		store, err := s.repo.GetStoreByID(ctx, *in.StoreID)
		if err != nil {
			return nil, errBadRequest(fmt.Sprintf("应用商店 id=%d 不存在", *in.StoreID))
		}
		if store.Status != model.StoreEnabled {
			return nil, errBadRequest(fmt.Sprintf("应用商店 %q 已停用，不能新建渠道", store.Name))
		}
		if !strings.HasSuffix(in.FlavorName, "_"+store.Code) {
			return nil, errBadRequest(fmt.Sprintf("flavor 后缀与所选商店不一致（应以 _%s 结尾）", store.Code))
		}
		storeCode = store.Code
	} else if strings.Contains(in.FlavorName, "_") {
		// 下划线仅用于商店后缀分段；未选商店时不应出现，避免派生出无商店归属的点号包名。
		return nil, errBadRequest("未选择应用商店时 flavor 不能包含下划线")
	}
	transsionOn := model.DefaultTranssionAttribution(storeCode)
	if in.TranssionAttribution != nil {
		transsionOn = *in.TranssionAttribution
	}
	if err := validateAdjustDefaultTrackerAttribution(defaultTracker, transsionOn); err != nil {
		return nil, err
	}

	// applicationId 派生（事实来源），不信任输入。
	appID := brand.DeriveApplicationID(in.FlavorName)

	// 唯一性校验：applicationId 与 (brand, flavor)；pal_code 不再查重（ADR-0009）。
	conflicts, err := s.repo.UniqueConflicts(ctx, repo.UniqueCheck{
		ApplicationID: appID,
		BrandID:       brand.ID,
		FlavorName:    in.FlavorName,
	})
	if err != nil {
		return nil, err
	}
	if len(conflicts) > 0 {
		return nil, errConflict("以下字段已存在，必须唯一: " + strings.Join(conflicts, ", "))
	}

	ch := &model.Channel{
		BrandID:         brand.ID,
		FlavorName:      in.FlavorName,
		ApplicationID:   appID,
		PalCode:         in.PalCode,
		AppName:         in.AppName,
		Status:          model.ChannelEnabled,
		UseBrandDomains: true,
		Remark:          in.Remark,
		LiveVersion:     in.LiveVersion,
		SigningKey:      in.SigningKey,
		StoreID:         in.StoreID,
		AdjustAppToken:  adjustToken,
		AdjustEvents:    model.AdjustEvents(in.AdjustEvents),
		HMSEnabled:      in.HMSEnabled,
		AfOneLinkHost:   afHost,
		ExtraQuery:      extraQuery,

		AdjustDefaultTracker: defaultTracker,
		TranssionAttribution: in.TranssionAttribution,
	}
	if in.AdjustBpRawEvents != nil {
		ch.AdjustBpRawEvents = *in.AdjustBpRawEvents
	}
	if err := s.repo.CreateChannel(ctx, ch); err != nil {
		return nil, err
	}
	// 新渠道默认继承品牌域名：立即生成其 CDN 配置快照，保证 /api/app/config 一上线即有抗封兜底（ADR-0002）。
	// 解析键已改为 applicationId（ADR-0009）。
	s.regenSnapshot(ctx, ch.ApplicationID)
	return s.repo.GetChannel(ctx, ch.ID)
}

// UpdateChannel 修改渠道。改 flavor 会重新派生 applicationId 并校验唯一；palCode 自由编辑。
func (s *Service) UpdateChannel(ctx context.Context, id uint64, in UpdateChannelInput) (*model.Channel, error) {
	ch, err := s.repo.GetChannel(ctx, id)
	if err != nil {
		return nil, err
	}
	brand, err := s.repo.GetBrandByID(ctx, ch.BrandID)
	if err != nil {
		return nil, err
	}

	// 计算变更后的 flavor 与（派生）appId。
	newFlavor := ch.FlavorName
	if in.FlavorName != nil {
		newFlavor = strings.TrimSpace(*in.FlavorName)
	}
	if newFlavor == "" {
		return nil, errBadRequest("flavorName 不能为空")
	}
	if !looksLikeFlavor(newFlavor) {
		return nil, errBadRequest(fmt.Sprintf("flavorName %q 非法（仅允许字母、数字，可用下划线分段）", newFlavor))
	}
	newAppID := brand.DeriveApplicationID(newFlavor)

	// flavor 变更时，保持 flavor 与所属商店的一致性（前端编辑态已禁用 flavor/商店，此处兜底直连 API 的场景）。
	if newFlavor != ch.FlavorName {
		if ch.StoreID != nil {
			store, err := s.repo.GetStoreByID(ctx, *ch.StoreID)
			if err != nil {
				return nil, errBadRequest(fmt.Sprintf("渠道关联的应用商店 id=%d 不存在", *ch.StoreID))
			}
			if !strings.HasSuffix(newFlavor, "_"+store.Code) {
				return nil, errBadRequest(fmt.Sprintf("flavor 后缀与所属商店不一致（应以 _%s 结尾）", store.Code))
			}
		} else if strings.Contains(newFlavor, "_") {
			return nil, errBadRequest("未关联应用商店的渠道 flavor 不能包含下划线")
		}
	}

	// 仅当 flavor（从而 appId）实际变化时做唯一性检查（排除自身）。
	if newFlavor != ch.FlavorName {
		conflicts, err := s.repo.UniqueConflicts(ctx, repo.UniqueCheck{
			ApplicationID: newAppID,
			BrandID:       ch.BrandID,
			FlavorName:    newFlavor,
			ExcludeID:     ch.ID,
		})
		if err != nil {
			return nil, err
		}
		if len(conflicts) > 0 {
			return nil, errConflict("以下字段已存在，必须唯一: " + strings.Join(conflicts, ", "))
		}
	}

	oldAppID := ch.ApplicationID
	ch.FlavorName = newFlavor
	ch.ApplicationID = newAppID
	if in.PalCode != nil {
		pal := strings.TrimSpace(*in.PalCode)
		if pal == "" {
			return nil, errBadRequest("palCode 不能为空")
		}
		ch.PalCode = pal
	}
	if in.AppName != nil {
		ch.AppName = strings.TrimSpace(*in.AppName)
	}
	if in.Remark != nil {
		ch.Remark = *in.Remark
	}
	if in.LiveVersion != nil {
		v, err := normalizeLiveVersion(*in.LiveVersion)
		if err != nil {
			return nil, err
		}
		ch.LiveVersion = v
	}
	if in.SigningKey != nil {
		v, err := normalizeSigningKey(*in.SigningKey)
		if err != nil {
			return nil, err
		}
		ch.SigningKey = v
	}
	// HMSEnabled：未传 = 不改动（保持 NULL 的「跟随默认」语义）；传了就固化成显式值。
	if in.HMSEnabled != nil {
		ch.HMSEnabled = in.HMSEnabled
	}
	// AdjustBpRawEvents：未传 = 不改动；传了必须满足「只有 bp 品牌渠道能置 true」。
	if in.AdjustBpRawEvents != nil {
		if err := validateAdjustBpRawEvents(brand.Code, in.AdjustBpRawEvents); err != nil {
			return nil, err
		}
		ch.AdjustBpRawEvents = *in.AdjustBpRawEvents
	}
	// AfOneLinkHost：未传 = 不改动；传 "" = 清空；非空须格式合法且跨渠道唯一（排除自身）。
	if in.AfOneLinkHost != nil {
		host, err := normalizeAfOneLinkHost(*in.AfOneLinkHost)
		if err != nil {
			return nil, err
		}
		if err := s.ensureAfOneLinkHostUnique(ctx, host, ch.ID); err != nil {
			return nil, err
		}
		ch.AfOneLinkHost = host
	}
	// ExtraQuery：未传 = 不改动；传 "" = 清空。保存后 regenSnapshot 会把新值带进运行时配置。
	if in.ExtraQuery != nil {
		q, err := normalizeChannelExtraQuery(*in.ExtraQuery)
		if err != nil {
			return nil, err
		}
		ch.ExtraQuery = q
	}
	// TranssionAttribution：未传 = 不改动（保持 NULL 的「跟随默认」语义）；传了就固化成显式值。
	// AdjustDefaultTracker：未传 = 不改动；传 "" = 清空。
	// 两者任一传了，就按改完后的最终状态校验「非空 tracker 只能出现在开了传音归因的渠道」；
	// 都没传则不校验，避免库里的历史值卡住无关字段的修改（如卡片上只改线上版本号）。
	if in.TranssionAttribution != nil {
		ch.TranssionAttribution = in.TranssionAttribution
	}
	if in.AdjustDefaultTracker != nil {
		tr, err := normalizeAdjustDefaultTracker(*in.AdjustDefaultTracker)
		if err != nil {
			return nil, err
		}
		ch.AdjustDefaultTracker = tr
	}
	if in.TranssionAttribution != nil || in.AdjustDefaultTracker != nil {
		if err := validateAdjustDefaultTrackerAttribution(ch.AdjustDefaultTracker, ch.EffectiveTranssionAttribution()); err != nil {
			return nil, err
		}
	}
	if in.Status != nil {
		st := *in.Status
		if st != model.ChannelEnabled && st != model.ChannelDisabled && st != model.ChannelArchived {
			return nil, errBadRequest("status 非法（enabled/disabled/archived）")
		}
		ch.Status = st
	}
	// AdjustAppToken：传空字符串表示显式解绑 Adjust（ADR-0013）。
	if in.AdjustAppToken != nil {
		tok, err := normalizeAdjustAppToken(*in.AdjustAppToken)
		if err != nil {
			return nil, err
		}
		ch.AdjustAppToken = tok
	}
	// AdjustEvents：传 nil/空对象清空事件表。
	if in.AdjustEvents != nil {
		if err := validateAdjustEvents(*in.AdjustEvents); err != nil {
			return nil, err
		}
		if len(*in.AdjustEvents) == 0 {
			ch.AdjustEvents = nil
		} else {
			ch.AdjustEvents = model.AdjustEvents(*in.AdjustEvents)
		}
	}

	if err := s.repo.UpdateChannel(ctx, ch); err != nil {
		return nil, err
	}
	// applicationId 是解析键：若它变了，旧快照置为「已归档」（避免旧 APK 继续命中），并生成新键快照。
	if oldAppID != ch.ApplicationID {
		s.archiveSnapshot(ctx, oldAppID)
	}
	s.regenSnapshot(ctx, ch.ApplicationID)
	return s.repo.GetChannel(ctx, ch.ID)
}

// ArchiveChannel 软删除（置 archived），保留归因历史。
// 归档后该 applicationId 的 /api/app/config 返回 404，CDN 快照也置为「已归档」标记，避免旧域名继续被取用。
func (s *Service) ArchiveChannel(ctx context.Context, id uint64) error {
	ch, err := s.repo.GetChannel(ctx, id)
	if err != nil {
		return err
	}
	if err := s.repo.UpdateChannelFields(ctx, id, map[string]any{"status": model.ChannelArchived}); err != nil {
		return err
	}
	s.archiveSnapshot(ctx, ch.ApplicationID)
	return nil
}

func (in *CreateChannelInput) normalize() {
	in.BrandCode = strings.TrimSpace(in.BrandCode)
	in.FlavorName = strings.TrimSpace(in.FlavorName)
	in.PalCode = strings.TrimSpace(in.PalCode)
	in.AppName = strings.TrimSpace(in.AppName)
	in.LiveVersion = strings.TrimSpace(in.LiveVersion)
	in.SigningKey = strings.TrimSpace(in.SigningKey)
}

func (in *CreateChannelInput) validate() error {
	if in.BrandCode == "" || in.FlavorName == "" || in.PalCode == "" || in.AppName == "" {
		return errBadRequest("brandCode / flavorName / palCode / appName 均为必填")
	}
	if _, err := normalizeLiveVersion(in.LiveVersion); err != nil {
		return err
	}
	if _, err := normalizeSigningKey(in.SigningKey); err != nil {
		return err
	}
	// flavor 仅允许小写字母数字与下划线分段（下划线用于商店后缀，如 <base>_<storeCode>）。
	if !looksLikeFlavor(in.FlavorName) {
		return errBadRequest(fmt.Sprintf("flavorName %q 非法（仅允许小写字母、数字，可用下划线分段）", in.FlavorName))
	}
	return nil
}

// looksLikeFlavor 校验 flavor 命名：按 "_" 分段，每段须匹配 ^[a-z][a-z0-9]*$
// （即段首小写字母、其余小写字母数字），不允许空段（含前导/尾随/连续下划线）。
// 只允许小写：applicationId 由 flavor 派生，又被用作包级 deeplink scheme（ADR-0020）；
// 浏览器会把 scheme 转成小写，而 Android 的 intent 匹配区分大小写，带大写的包会唤不起来。
// 与前端 FLAVOR_RE 一致；线上存量 flavor 全部是小写（2026-11-20 核对），收紧不影响老数据。
// 下划线用于承载商店后缀（<base>_<storeCode>），派生 appId 时会被转换为 "."（见 Brand.DeriveApplicationID）。
// 老数据（无下划线）天然只有一段，规则退化为原先「仅字母数字、段首非数字」，向后兼容。
func looksLikeFlavor(s string) bool {
	if s == "" {
		return false
	}
	segs := strings.Split(s, "_")
	for _, seg := range segs {
		if !looksLikeFlavorSegment(seg) {
			return false
		}
	}
	return true
}

// looksLikeFlavorSegment 校验单个分段：^[a-z][a-z0-9]*$。
func looksLikeFlavorSegment(seg string) bool {
	if seg == "" {
		return false
	}
	for i := 0; i < len(seg); i++ {
		ch := seg[i]
		if !((ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9')) {
			return false
		}
	}
	if seg[0] >= '0' && seg[0] <= '9' {
		return false
	}
	return true
}

// maxLiveVersionLen 与 channel.live_version 列定义 VARCHAR(32) 对齐。
const maxLiveVersionLen = 32

// normalizeLiveVersion 规范化线上版本号：去首尾空白；空串合法（= 未记录/清空）；超长拒绝。
// 不校验格式——它只是人工备忘，运营想写 "1.2.3" 还是 "1.2.3(商店审核中)" 都行。
func normalizeLiveVersion(raw string) (string, error) {
	v := strings.TrimSpace(raw)
	if len(v) > maxLiveVersionLen {
		return "", errBadRequest(fmt.Sprintf("liveVersion 长度不能超过 %d", maxLiveVersionLen))
	}
	return v, nil
}

// signingKeyRe 签名 key 注册表 ID 命名规范：小写字母开头，其余小写字母数字下划线短横线，
// 与 channel.signing_key 列定义 VARCHAR(32) 对齐。
var signingKeyRe = regexp.MustCompile(`^[a-z][a-z0-9_-]{0,31}$`)

// normalizeSigningKey 规范化并校验签名 key 注册表 ID：去首尾空白；空串合法（= 默认 key）；
// 非空必须匹配命名规范且已在 model.SigningKeys() 注册表中登记，否则拒绝——
// 服务端只存并下发这个 ID 字符串，密钥材料全在构建机镜像里（CLAUDE.md 护栏 4），
// 未注册的 ID 到了构建机会因找不到对应 keystore 而重签失败，必须在此拦截。
func normalizeSigningKey(raw string) (string, error) {
	v := strings.TrimSpace(raw)
	if v == "" {
		return "", nil
	}
	if !signingKeyRe.MatchString(v) || !model.IsKnownSigningKey(v) {
		known := make([]string, 0, len(model.SigningKeys()))
		for _, k := range model.SigningKeys() {
			if k.ID != "" {
				known = append(known, k.ID)
			}
		}
		return "", errBadRequest(fmt.Sprintf("signingKey %q 未注册（可选：%s，或留空使用默认 key）", v, strings.Join(known, ", ")))
	}
	return v, nil
}

// maxAdjustAppTokenLen 与 channel.adjust_app_token 列定义 VARCHAR(64) 对齐（ADR-0013）。
const maxAdjustAppTokenLen = 64

// normalizeAdjustAppToken 校验并规范化 Adjust App Token：去空白；超长拒绝；
// 空字符串是合法值（表示未绑定/解绑），归一化为 nil（对应 DB NULL）。
func normalizeAdjustAppToken(raw string) (*string, error) {
	tok := strings.TrimSpace(raw)
	if tok == "" {
		return nil, nil
	}
	if len(tok) > maxAdjustAppTokenLen {
		return nil, errBadRequest(fmt.Sprintf("adjustAppToken 长度不能超过 %d", maxAdjustAppTokenLen))
	}
	return &tok, nil
}

// afOneLinkHostRe OneLink 子域名格式：单段子域（字母数字，中间可含短横线，≤63）+ .onelink.me。
// 只接受 onelink.me（App 侧暂不支持 AF 自定义品牌域名）。
var afOneLinkHostRe = regexp.MustCompile(`^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.onelink\.me$`)

// normalizeAfOneLinkHost 规范化并校验 OneLink 子域名（服务端为准，前端镜像同一规则）：
//  1. trim、转小写；
//  2. 容错运营直接粘贴整条 OneLink 链接：去掉开头的 http:// 或 https://，再在第一个 / ? # 处截断；
//  3. 结果为空 = 未配置（合法，返回 ""）；非空必须匹配 afOneLinkHostRe，否则 400。
func normalizeAfOneLinkHost(raw string) (string, error) {
	v := strings.ToLower(strings.TrimSpace(raw))
	v = strings.TrimPrefix(v, "https://")
	v = strings.TrimPrefix(v, "http://")
	if i := strings.IndexAny(v, "/?#"); i >= 0 {
		v = v[:i]
	}
	if v == "" {
		return "", nil
	}
	if !afOneLinkHostRe.MatchString(v) {
		return "", errBadRequest("OneLink 子域名格式应为 xxx.onelink.me")
	}
	return v, nil
}

// ensureAfOneLinkHostUnique 校验 OneLink 子域名跨渠道（跨品牌）唯一；excludeID>0 时排除自身。
// 空串（未配置）直接放行。冲突返回 409 并点名占用它的渠道 flavor。
func (s *Service) ensureAfOneLinkHostUnique(ctx context.Context, host string, excludeID uint64) error {
	if host == "" {
		return nil
	}
	flavor, err := s.repo.FindChannelByAfOneLinkHost(ctx, host, excludeID)
	if err != nil {
		return err
	}
	if flavor != "" {
		return errConflict(fmt.Sprintf("OneLink 子域名已被渠道 %s 使用", flavor))
	}
	return nil
}

// adjustTrackerTokenRe Adjust tracker token：字母数字（实际多为 6~7 位小写），放宽到 6~12 位，
// 只拦明显填错的值（带空格、标点、整段说明文字等）。
var adjustTrackerTokenRe = regexp.MustCompile(`^[A-Za-z0-9]{6,12}$`)

// normalizeAdjustDefaultTracker 规范化并校验 Adjust 默认跟踪链接 token（服务端为准，前端镜像同一规则）：
//  1. trim；结果为空 = 不设置（合法，返回 ""）；
//  2. 容错运营直接粘贴整条 tracker 链接（见 trackerFromAdjustURL）；链接里找不到 tracker → 400，
//     不能退而取路径里的普通单词（如 impression / welcome），那样会静默存进错误的 tracker；
//  3. 非空必须匹配 adjustTrackerTokenRe，否则 400。
func normalizeAdjustDefaultTracker(raw string) (string, error) {
	v := strings.TrimSpace(raw)
	if v == "" {
		return "", nil
	}
	if strings.Contains(v, "://") {
		tok, ok := trackerFromAdjustURL(v)
		if !ok {
			return "", errBadRequest("没能从链接里找到 Adjust tracker，请直接填 tracker token")
		}
		v = tok
	}
	if !adjustTrackerTokenRe.MatchString(v) {
		return "", errBadRequest("Adjust 默认 tracker 应为 6~12 位字母数字的 tracker token")
	}
	return v, nil
}

// trackerFromAdjustURL 从一条 Adjust 链接里取 tracker token：
//   - 优先读 adj_t / adjust_t 参数（go.link、adj.st 等深度链接，host 不限）；
//   - 否则只认 Adjust 自家的 tracker 域名（*.adjust.com / *.adjust.net.in / *.adjust.world），
//     取最后一段路径：https://app.adjust.com/<token>、https://view.adjust.com/impression/<token>；
//   - 其它链接一律视为「找不到」。
func trackerFromAdjustURL(raw string) (string, bool) {
	u, err := url.Parse(raw)
	if err != nil {
		return "", false
	}
	q := u.Query()
	for _, key := range []string{"adj_t", "adjust_t"} {
		if t := strings.TrimSpace(q.Get(key)); t != "" {
			return t, true
		}
	}
	if !isAdjustTrackerHost(strings.ToLower(u.Hostname())) {
		return "", false
	}
	segs := strings.Split(strings.Trim(u.Path, "/"), "/")
	last := segs[len(segs)-1]
	return last, last != ""
}

// isAdjustTrackerHost 是否为 Adjust 自家的 tracker 域名（含 app. / view. / s2s. 等子域）。
func isAdjustTrackerHost(host string) bool {
	for _, d := range []string{"adjust.com", "adjust.net.in", "adjust.world"} {
		if host == d || strings.HasSuffix(host, "."+d) {
			return true
		}
	}
	return false
}

// validateAdjustDefaultTrackerAttribution 非空的默认 tracker 只允许出现在开了传音归因的渠道
// （ADR-0022 修订）：关着开关还留着 tracker，Console 上看不到、manifest 也不下发，只会让人误以为生效了。
// 空串对任何渠道都合法。
func validateAdjustDefaultTrackerAttribution(tracker string, transsionOn bool) error {
	if tracker != "" && !transsionOn {
		return errBadRequest("Adjust 默认 tracker 只用于开启了「传音归因」的渠道，关闭开关时请一并清空")
	}
	return nil
}

// validateAdjustBpRawEvents 校验 BP 原始事件开关：nil（未传）恒放行；非 nil 时若为 true，
// 所属品牌必须是 bp，否则 400。false 对任何品牌都合法（等价于「不启用」，与默认值一致）。
func validateAdjustBpRawEvents(brandCode string, v *bool) error {
	if v == nil || !*v {
		return nil
	}
	if brandCode != "bp" {
		return errBadRequest("BP 原始事件仅 BP 品牌可用")
	}
	return nil
}

// validateAdjustEvents 校验 adjustEvents 的形状：要么为空，要么是 string→string 的 JSON 对象
// （类型层面已由 JSON 反序列化到 map[string]string 保证；这里补业务侧校验：key/value 不允许空白）。
// server 不解析上传的 Adjust CSV，也不理解具体的事件 name/token 含义，只做这层最基础的形状校验。
func validateAdjustEvents(m map[string]string) error {
	for k, v := range m {
		if strings.TrimSpace(k) == "" {
			return errBadRequest("adjustEvents 的事件名（key）不能为空")
		}
		if strings.TrimSpace(v) == "" {
			return errBadRequest(fmt.Sprintf("adjustEvents[%q] 的 token 不能为空", k))
		}
	}
	return nil
}
