package service

import (
	"bytes"
	"context"
	"image"
	"image/color"
	"image/png"
	"strings"
	"testing"
)

// pngBytes 生成一张纯色小图，用来造「内容不同」的素材。
func pngBytes(t *testing.T, c color.RGBA, w, h int) []byte {
	t.Helper()
	img := image.NewRGBA(image.Rect(0, 0, w, h))
	for x := 0; x < w; x++ {
		for y := 0; y < h; y++ {
			img.Set(x, y, c)
		}
	}
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		t.Fatalf("造 png 失败: %v", err)
	}
	return buf.Bytes()
}

// hashSeg 取 key 里的 sha256 片段：listing/ads/<hash>-<ms>.<ext>
func hashSeg(t *testing.T, key string) string {
	t.Helper()
	base := strings.TrimPrefix(key, "listing/ads/")
	i := strings.LastIndex(base, "-")
	if i < 0 {
		t.Fatalf("key 格式不对: %q", key)
	}
	return base[:i]
}

// TestUploadAdImageDifferentContentDifferentKey 是这套命名规则存在的唯一理由：
// 内容变了 URL 必须跟着变，否则 CDN 与客户端磁盘缓存会继续发旧图。
func TestUploadAdImageDifferentContentDifferentKey(t *testing.T) {
	svc, _ := newTestService(t)
	ctx := context.Background()

	red, err := svc.UploadListingAdImage(ctx, pngBytes(t, color.RGBA{255, 0, 0, 255}, 4, 4))
	if err != nil {
		t.Fatalf("传红图失败: %v", err)
	}
	blue, err := svc.UploadListingAdImage(ctx, pngBytes(t, color.RGBA{0, 0, 255, 255}, 4, 4))
	if err != nil {
		t.Fatalf("传蓝图失败: %v", err)
	}
	if hashSeg(t, red.Key) == hashSeg(t, blue.Key) {
		t.Errorf("两张不同的图 hash 段相同，换图会被缓存挡住: %q vs %q", red.Key, blue.Key)
	}
	if red.URL == blue.URL {
		t.Errorf("两张不同的图拿到同一个 URL: %q", red.URL)
	}
}

// TestUploadAdImageSameContentSameHash 同一张图重传，hash 段应稳定（时间戳仍会让 key 不同）。
func TestUploadAdImageSameContentSameHash(t *testing.T) {
	svc, _ := newTestService(t)
	ctx := context.Background()
	data := pngBytes(t, color.RGBA{0, 255, 0, 255}, 4, 4)

	a, err := svc.UploadListingAdImage(ctx, data)
	if err != nil {
		t.Fatalf("第一次失败: %v", err)
	}
	b, err := svc.UploadListingAdImage(ctx, data)
	if err != nil {
		t.Fatalf("第二次失败: %v", err)
	}
	if hashSeg(t, a.Key) != hashSeg(t, b.Key) {
		t.Errorf("同一张图两次 hash 段不一致: %q vs %q", a.Key, b.Key)
	}
}

// TestUploadAdImageExtFromContentNotFilename 扩展名来自嗅探而非文件名——
// 老实现按文件名猜，webp 会被存成 .jpg，客户端解不开。
func TestUploadAdImageExtFromContentNotFilename(t *testing.T) {
	svc, _ := newTestService(t)
	res, err := svc.UploadListingAdImage(context.Background(), pngBytes(t, color.RGBA{1, 2, 3, 255}, 8, 6))
	if err != nil {
		t.Fatalf("上传失败: %v", err)
	}
	if !strings.HasSuffix(res.Key, ".png") {
		t.Errorf("png 应存成 .png，实际 %q", res.Key)
	}
	if res.Width != 8 || res.Height != 6 {
		t.Errorf("宽高应为 8x6，实际 %dx%d", res.Width, res.Height)
	}
}

// TestUploadAdImageAcceptsWebpType webp 必须在类型白名单里（老实现会把它当 jpg）。
// 这里只造 RIFF/WEBP 魔数，所以应当过了白名单、倒在解码上——
// 错误文案是「无法解析图片尺寸」而不是「仅支持」。
func TestUploadAdImageAcceptsWebpType(t *testing.T) {
	svc, _ := newTestService(t)
	fake := append([]byte("RIFF\x00\x00\x00\x00WEBPVP8 "), make([]byte, 32)...)
	_, err := svc.UploadListingAdImage(context.Background(), fake)
	if err == nil {
		t.Fatal("假 webp 应当解码失败")
	}
	if strings.Contains(err.Error(), "仅支持") {
		t.Errorf("webp 被挡在类型白名单外了: %v", err)
	}
	if !strings.Contains(err.Error(), "无法解析图片尺寸") {
		t.Errorf("预期解码失败，实际: %v", err)
	}
}

// TestUploadAdImageRejects 体积、空文件、非图片三条拦截。
func TestUploadAdImageRejects(t *testing.T) {
	svc, _ := newTestService(t)
	ctx := context.Background()

	if _, err := svc.UploadListingAdImage(ctx, nil); err == nil {
		t.Error("空文件应被拒")
	}
	if _, err := svc.UploadListingAdImage(ctx, []byte("这不是图片，是一段文本")); err == nil {
		t.Error("非图片应被拒")
	} else if !strings.Contains(err.Error(), "仅支持") {
		t.Errorf("非图片的报错应指明支持的类型，实际: %v", err)
	}
	big := make([]byte, listingAdImageMaxBytes+1)
	copy(big, pngBytes(t, color.RGBA{9, 9, 9, 255}, 2, 2)) // 前缀是真 png，确保卡在体积而不是类型
	if _, err := svc.UploadListingAdImage(ctx, big); err == nil {
		t.Error("超过 3MB 应被拒")
	} else if !strings.Contains(err.Error(), "3MB") {
		t.Errorf("超限报错应提到 3MB，实际: %v", err)
	}
}
