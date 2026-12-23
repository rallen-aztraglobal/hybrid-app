// Package service —— 上架包广告素材上传。
//
// 这套命名与校验规则**照搬 allen 的弹窗素材实现**（dev_all 分支
// `UploadPopupImage`，契约见 docs/admin/12-popup.md §3「换图必须换 URL」）。
// 原先上架包广告位是蹭推送的 `/api/push/upload-image`，key 只有毫秒时间戳、
// 扩展名靠文件名猜，三个毛病：
//
//  1. **没有内容 hash**：同一张图反复上传会生成一堆不同 key 的副本；而真正要防的
//     「同 URL 换图」靠时间戳也挡不住——运营若用外链覆盖同名文件，CDN 与客户端
//     磁盘缓存会挡住新图，最长数天。hash 进文件名后，内容变了 URL 必然变。
//  2. **信扩展名不信内容**：前端文件选择器放行 webp，服务端却按 `.png` 后缀判断，
//     webp 会被存成 `.jpg` + `image/jpeg`，客户端解码直接失败。
//  3. **不校验**：没有体积上限、不解码，坏文件要到客户端才暴露。
//
// 客户端磁盘缓存以完整 URL 为 key（见 listings/*/lib/popups/），所以这里的不变量是：
// **内容不同 → key 必不同**。改这个文件时别把 hash 去掉。
package service

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"image"
	_ "image/gif"  // 注册 gif 解码器（DecodeConfig 取宽高）
	_ "image/jpeg" // 注册 jpeg 解码器
	_ "image/png"  // 注册 png 解码器
	"net/http"
	"time"

	_ "golang.org/x/image/webp" // 注册 webp 解码器（标准库不认 webp）
)

// listingAdImageMaxBytes 是广告素材体积上限。横幅与弹窗图都是手机屏尺寸，
// 3MB 足够；再大基本是运营误传原图，挡在服务端比让用户去下载强。
const listingAdImageMaxBytes = 3 << 20

// listingAdImageExt 是允许的类型白名单，key 是 http.DetectContentType 嗅探出的真实类型。
var listingAdImageExt = map[string]string{
	"image/png": "png", "image/jpeg": "jpg", "image/webp": "webp", "image/gif": "gif",
}

// ListingAdImageResult 回给前端：URL 入库，宽高用于在 Console 里提示尺寸是否偏离建议值。
type ListingAdImageResult struct {
	URL    string `json:"url"`
	Key    string `json:"key"`
	Width  int    `json:"width"`
	Height int    `json:"height"`
	Size   int    `json:"size"`
}

// UploadListingAdImage 校验并上传上架包广告素材。
// 对象 key 恒为 listing/ads/<sha256 前 12 位>-<unix 毫秒>.<ext>，每次上传都是新文件名、从不覆盖。
func (s *Service) UploadListingAdImage(ctx context.Context, data []byte) (*ListingAdImageResult, error) {
	if len(data) == 0 {
		return nil, errBadRequest("文件为空")
	}
	if len(data) > listingAdImageMaxBytes {
		return nil, errBadRequest("图片不得超过 3MB")
	}
	// 按内容嗅探，不看文件名——扩展名是用户可控的，存错类型客户端解不开。
	ct := http.DetectContentType(data)
	ext, ok := listingAdImageExt[ct]
	if !ok {
		return nil, errBadRequest("仅支持 png / jpeg / webp / gif 图片")
	}
	cfg, _, err := image.DecodeConfig(bytes.NewReader(data))
	if err != nil {
		return nil, errBadRequest("无法解析图片尺寸，文件可能已损坏")
	}
	sum := sha256.Sum256(data)
	key := fmt.Sprintf("listing/ads/%s-%d.%s", hex.EncodeToString(sum[:])[:12], time.Now().UnixMilli(), ext)
	u, err := s.storage.Put(ctx, key, bytes.NewReader(data), int64(len(data)), ct)
	if err != nil {
		return nil, fmt.Errorf("上传广告素材失败: %w", err)
	}
	return &ListingAdImageResult{URL: u, Key: key, Width: cfg.Width, Height: cfg.Height, Size: len(data)}, nil
}
