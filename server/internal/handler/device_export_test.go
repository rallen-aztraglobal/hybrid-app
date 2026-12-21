package handler

import (
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/labstack/echo/v4"

	"github.com/hybrid-app/server/internal/model"
	"github.com/hybrid-app/server/internal/service"
)

// 设备导出下载端点鉴权回归测试（2026-12-03 事故：token 校验失败时 401 写出后 handler 没有
// 中断，导出数据照样跟在 401 后面流出，等于公网无鉴权拖全表）。

var deviceExportPaths = []string{"/api/devices/export.csv", "/api/devices/export.xlsx"}

// assertNoExportPayload 断言响应体里没有任何导出数据（CSV 表头 / XLSX zip 头 / 设备 GAID）。
func assertNoExportPayload(t *testing.T, label, body string) {
	t.Helper()
	for _, bad := range []string{"device_name", "PK\x03\x04", "gaid-"} {
		if strings.Contains(body, bad) {
			t.Fatalf("%s：响应体不应包含导出数据（命中 %q），实际: %.200q", label, bad, body)
		}
	}
}

// exportToken 用 access token 走正常接口换一个导出下载令牌。
func exportToken(t *testing.T, app *testApp, access string) string {
	t.Helper()
	rec := app.do(http.MethodGet, "/api/devices/export-token", access, nil)
	if rec.Code != http.StatusOK {
		t.Fatalf("换导出令牌应 200，实际 %d: %s", rec.Code, rec.Body.String())
	}
	var env struct {
		Data struct {
			Token string `json:"token"`
		} `json:"data"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &env); err != nil || env.Data.Token == "" {
		t.Fatalf("解析导出令牌失败: %v, body=%s", err, rec.Body.String())
	}
	return env.Data.Token
}

// TestDeviceExportRejectsMissingOrInvalidToken：无 token、乱填 token、拿 access token 冒充，
// 一律 401 且响应体不得夹带任何导出数据。
func TestDeviceExportRejectsMissingOrInvalidToken(t *testing.T) {
	f := newScopeFixture(t)
	_, rootTok := f.app.createUser(t, "export-root", "超级管理员")

	cases := map[string]string{
		"无 token":         "",
		"乱填 token":        "?token=not-a-jwt",
		"access token 冒充": "?token=" + rootTok,
	}
	for _, p := range deviceExportPaths {
		for name, qs := range cases {
			rec := f.app.do(http.MethodGet, p+qs, "", nil)
			if rec.Code != http.StatusUnauthorized {
				t.Errorf("%s %s 应 401，实际 %d", p, name, rec.Code)
			}
			assertNoExportPayload(t, p+" "+name, rec.Body.String())
		}
	}
}

// TestDeviceExportTokenRechecksPermission：令牌本身合法，但签发对象没有 device:export（只读角色）
// 或账号已被删除，下载时都要被拒绝——令牌不能比账号当前的权限活得更久。
func TestDeviceExportTokenRechecksPermission(t *testing.T) {
	f := newScopeFixture(t)
	viewerID, viewerTok := f.app.createUser(t, "export-viewer", "只读")

	// 只读角色走正常接口换令牌即被拒。
	if rec := f.app.do(http.MethodGet, "/api/devices/export-token", viewerTok, nil); rec.Code != http.StatusForbidden {
		t.Fatalf("只读换导出令牌应 403，实际 %d: %s", rec.Code, rec.Body.String())
	}
	// 即便手里有一张签给它的合法令牌，下载端点也要重新校验权限。
	tok, err := f.app.authMgr.IssueScopedToken(service.DeviceExportScope, time.Minute, viewerID, "export-viewer")
	if err != nil {
		t.Fatalf("签发令牌失败: %v", err)
	}
	for _, p := range deviceExportPaths {
		rec := f.app.do(http.MethodGet, p+"?token="+tok, "", nil)
		if rec.Code != http.StatusForbidden {
			t.Errorf("只读账号的令牌下载 %s 应 403，实际 %d", p, rec.Code)
		}
		assertNoExportPayload(t, p+" 只读", rec.Body.String())
	}

	// 有权限的账号先换到令牌、随后被超管删号（走删号接口，会清 RBAC 缓存）：令牌立即失效。
	_, rootTok := f.app.createUser(t, "export-root-deleter", "超级管理员")
	opID, opTok := f.app.createUser(t, "export-op-deleted", "超级管理员")
	opExportTok := exportToken(t, f.app, opTok)
	if rec := f.app.do(http.MethodDelete, fmt.Sprintf("/api/users/%d", opID), rootTok, nil); rec.Code != http.StatusOK {
		t.Fatalf("超管删号应成功，实际 %d: %s", rec.Code, rec.Body.String())
	}
	rec := f.app.do(http.MethodGet, "/api/devices/export.csv?token="+opExportTok, "", nil)
	if rec.Code != http.StatusUnauthorized {
		t.Errorf("删号后令牌下载应 401，实际 %d", rec.Code)
	}
	assertNoExportPayload(t, "删号后", rec.Body.String())

	// 不挂用户身份的令牌（修复前签发的老格式）一律拒收。
	if _, err := f.app.authMgr.IssueScopedToken(service.DeviceExportScope, time.Minute, 0, ""); err == nil {
		t.Errorf("userID=0 不应能签发 scoped token")
	}
}

// TestDeviceExportAppliesScopeAndAudits：按筛选导出要按令牌签发者的数据范围过滤（限定 ap 的角色
// 导不出 bp 的设备），并且每次导出都写一条带账号/IP/筛选条件的审计日志。
func TestDeviceExportAppliesScopeAndAudits(t *testing.T) {
	f := newScopeFixture(t)
	apUser, err := f.app.repo.GetUserByUsername(t.Context(), "ap-all-caller")
	if err != nil {
		t.Fatalf("取 ap-all-caller 失败: %v", err)
	}

	tok := exportToken(t, f.app, f.apAllTok)
	req := f.app.do(http.MethodGet, "/api/devices/export.csv?packageName=com&token="+tok, "", nil)
	if req.Code != http.StatusOK {
		t.Fatalf("ap 角色导出应 200，实际 %d: %s", req.Code, req.Body.String())
	}
	body := req.Body.String()
	if !strings.Contains(body, "gaid-ap001") {
		t.Errorf("ap 角色导出应包含 ap001 的设备，实际: %s", body)
	}
	if strings.Contains(body, "gaid-bp001") {
		t.Errorf("ap 角色导出不应包含 bp001 的设备（数据范围越界），实际: %s", body)
	}

	var logs []model.AuditLog
	if err := f.app.repo.DB().Where("action = ?", service.AuditActionDeviceExport).Find(&logs).Error; err != nil {
		t.Fatalf("查审计日志失败: %v", err)
	}
	if len(logs) != 1 {
		t.Fatalf("应恰好 1 条导出审计，实际 %d", len(logs))
	}
	got := logs[0]
	if got.UserID != apUser.ID || got.Target != "csv" {
		t.Errorf("审计记录账号/格式不对: userID=%d target=%q", got.UserID, got.Target)
	}
	if !strings.Contains(got.Detail, `"packageName":"com"`) || !strings.Contains(got.Detail, `"username":"ap-all-caller"`) {
		t.Errorf("审计详情应含筛选条件与账号名，实际: %s", got.Detail)
	}
	if strings.Contains(got.Detail, tok) {
		t.Errorf("审计详情不应记录下载令牌本身")
	}
}

// TestDeviceExportErrorDropsAttachmentHeader：参数错误时返回 JSON 错误，且不能带附件头
// （否则浏览器会把错误 JSON 存成 .xlsx 文件）。
func TestDeviceExportErrorDropsAttachmentHeader(t *testing.T) {
	f := newScopeFixture(t)
	_, rootTok := f.app.createUser(t, "export-root-bad-date", "超级管理员")
	tok := exportToken(t, f.app, rootTok)
	rec := f.app.do(http.MethodGet, "/api/devices/export.xlsx?from=bad-date&token="+tok, "", nil)
	if rec.Code != http.StatusBadRequest {
		t.Fatalf("非法日期应 400，实际 %d: %s", rec.Code, rec.Body.String())
	}
	if cd := rec.Header().Get(echo.HeaderContentDisposition); cd != "" {
		t.Errorf("错误响应不应带附件头，实际 %q", cd)
	}
}

// TestDeviceExportConcurrencyGate：按筛选导出的并发名额用满后返回 429，释放后可再抢。
func TestDeviceExportConcurrencyGate(t *testing.T) {
	h := &Handler{deviceExportSem: make(chan struct{}, deviceExportMaxConcurrent)}
	releases := make([]func(), 0, deviceExportMaxConcurrent)
	for i := 0; i < deviceExportMaxConcurrent; i++ {
		rel, err := h.acquireDeviceExportSlot()
		if err != nil {
			t.Fatalf("第 %d 个名额应抢到: %v", i+1, err)
		}
		releases = append(releases, rel)
	}
	_, err := h.acquireDeviceExportSlot()
	he, ok := err.(*echo.HTTPError)
	if !ok || he.Code != http.StatusTooManyRequests {
		t.Fatalf("名额用满应 429，实际 %v", err)
	}
	releases[0]()
	rel, err := h.acquireDeviceExportSlot()
	if err != nil {
		t.Fatalf("释放后应能再抢到名额: %v", err)
	}
	rel()
}
