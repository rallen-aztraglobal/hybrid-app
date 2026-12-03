// Package handler — 渠道设备上报 + 设备管理列表 + CSV 导出 HTTP 端点。
package handler

import (
	"fmt"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/labstack/echo/v4"

	"github.com/hybrid-app/server/internal/auth"
	"github.com/hybrid-app/server/internal/httpx"
	"github.com/hybrid-app/server/internal/service"
)

// deviceExportTokenTTL 是导出下载令牌的有效期：够用户点开下载即可，尽量短。
const deviceExportTokenTTL = 5 * time.Minute

// deviceExportMaxConcurrent 是按筛选导出（CSV/XLSX，可能是全表百万行级）的进程内并发上限，
// 超出直接 429。全表导出很重（长事务游标 + XLSX 整包进内存），不设闸门时重试/并发几次就能把
// go-api 打到 OOM（2026-12-03 事故）。勾选 id 导出最多 1000 行，不占这个名额。
const deviceExportMaxConcurrent = 2

// registerDeviceReq APK 上报设备信息请求体。
type registerDeviceReq struct {
	AppID      string `json:"appId"`
	PalCode    string `json:"palcode"`
	DeviceKey  string `json:"deviceKey"`
	DeviceName string `json:"deviceName"`
	GAID       string `json:"gaid"`
	ADID       string `json:"adid"`
	OAID       string `json:"oaid"`
}

// RegisterDevice godoc
// @Summary  APK 上报设备信息（公开端点）
// @Tags     device
// @Accept   json
// @Produce  json
// @Param    body  body      registerDeviceReq  true  "设备上报请求"
// @Success  200   {object}  httpx.Envelope
// @Router   /api/app/device/register [post]
func (h *Handler) RegisterDevice(c echo.Context) error {
	var req registerDeviceReq
	if err := c.Bind(&req); err != nil {
		return httpx.Fail(c, http.StatusBadRequest, "请求参数解析失败")
	}
	in := service.RegisterDeviceInput{
		AppID: req.AppID, PalCode: req.PalCode, DeviceKey: req.DeviceKey,
		DeviceName: req.DeviceName, GAID: req.GAID, ADID: req.ADID, OAID: req.OAID,
	}
	if err := h.svc.RegisterDevice(c.Request().Context(), in); err != nil {
		return fail(c, err)
	}
	return httpx.OK(c, map[string]any{"registered": true})
}

// deviceFilterInput 从查询参数解析设备筛选条件（不含分页），列表与两个按筛选导出端点共用。
// applicationId 支持逗号分隔多值（渠道多选）；device / packageName 为模糊关键字。
func deviceFilterInput(c echo.Context) service.ListDevicesInput {
	in := service.ListDevicesInput{
		DeviceKw:   c.QueryParam("device"),
		PackageKw:  c.QueryParam("packageName"),
		From:       c.QueryParam("from"),
		To:         c.QueryParam("to"),
		ActiveFrom: c.QueryParam("activeFrom"),
		ActiveTo:   c.QueryParam("activeTo"),
	}
	if raw := c.QueryParam("applicationId"); raw != "" {
		for _, v := range strings.Split(raw, ",") {
			if v = strings.TrimSpace(v); v != "" {
				in.ApplicationIDs = append(in.ApplicationIDs, v)
			}
		}
	}
	return in
}

// deviceListInput 从查询参数解析设备列表筛选条件（筛选 + 分页）。
func deviceListInput(c echo.Context) service.ListDevicesInput {
	in := deviceFilterInput(c)
	in.Page, _ = strconv.Atoi(c.QueryParam("page"))
	in.PageSize, _ = strconv.Atoi(c.QueryParam("pageSize"))
	return in
}

// ListDevices godoc
// @Summary  设备列表（分页/筛选，page:devices）
// @Tags     device
// @Produce  json
// @Param    applicationId  query  string  false  "按 applicationId 精确筛选，逗号分隔支持多选"
// @Param    device         query  string  false  "设备关键字（设备名/deviceKey/GAID/ADID 模糊）"
// @Param    packageName    query  string  false  "包名关键字（applicationId 模糊）"
// @Param    from           query  string  false  "起始日期 YYYY-MM-DD（含）"
// @Param    to             query  string  false  "结束日期 YYYY-MM-DD（含）"
// @Param    activeFrom     query  string  false  "最后活跃起始日期 YYYY-MM-DD（含）"
// @Param    activeTo       query  string  false  "最后活跃结束日期 YYYY-MM-DD（含）"
// @Param    page           query  int     false  "页码，默认 1"
// @Param    pageSize       query  int     false  "每页条数，默认 50，最大 200"
// @Success  200  {object}  httpx.Envelope
// @Security BearerAuth
// @Router   /api/devices [get]
func (h *Handler) ListDevices(c echo.Context) error {
	scope, err := h.callerScope(c)
	if err != nil {
		return fail(c, err)
	}
	in := deviceListInput(c)
	applyDeviceInputScope(&in, scope)
	result, err := h.svc.ListDevices(c.Request().Context(), in)
	if err != nil {
		return fail(c, err)
	}
	return httpx.OK(c, result)
}

// GetDeviceExportToken godoc
// @Summary  签发设备 CSV 导出下载令牌（device:export，5 分钟有效）
// @Tags     device
// @Produce  json
// @Success  200  {object}  httpx.Envelope
// @Security BearerAuth
// @Router   /api/devices/export-token [get]
func (h *Handler) GetDeviceExportToken(c echo.Context) error {
	// 令牌挂上签发者身份：下载端点据此重新校验权限、按其数据范围过滤并记审计。
	claims := auth.FromContext(c)
	if claims == nil || claims.UserID == 0 {
		return echo.NewHTTPError(http.StatusForbidden, "权限不足")
	}
	token, err := h.authMgr.IssueScopedToken(service.DeviceExportScope, deviceExportTokenTTL, claims.UserID, claims.Username)
	if err != nil {
		return fail(c, err)
	}
	return httpx.OK(c, map[string]any{
		"token":     token,
		"expiresIn": int(deviceExportTokenTTL.Seconds()),
	})
}

// deviceCSVHeaders 设好 CSV 流式响应的公共响应头。
func deviceCSVHeaders(c echo.Context) {
	filename := fmt.Sprintf("devices_%s.csv", time.Now().Format("20060102_150405"))
	c.Response().Header().Set(echo.HeaderContentType, "text/csv; charset=utf-8")
	c.Response().Header().Set(echo.HeaderContentDisposition, fmt.Sprintf(`attachment; filename="%s"`, filename))
}

// deviceXLSXHeaders 设好 XLSX 响应的公共响应头。
func deviceXLSXHeaders(c echo.Context) {
	filename := fmt.Sprintf("devices_%s.xlsx", time.Now().Format("20060102_150405"))
	c.Response().Header().Set(echo.HeaderContentType, "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")
	c.Response().Header().Set(echo.HeaderContentDisposition, fmt.Sprintf(`attachment; filename="%s"`, filename))
}

// acquireDeviceExportSlot 抢一个按筛选导出的并发名额，抢不到返回 429；抢到后调用方必须 defer 释放。
func (h *Handler) acquireDeviceExportSlot() (release func(), err error) {
	select {
	case h.deviceExportSem <- struct{}{}:
		return func() { <-h.deviceExportSem }, nil
	default:
		return nil, echo.NewHTTPError(http.StatusTooManyRequests, "已有导出任务在进行，请稍后再试")
	}
}

// auditDeviceExport 在开始导出前记一条审计：谁（令牌/JWT 里的账号）、从哪个 IP、什么格式、
// 什么筛选条件。写不进去就拒绝导出（fail-closed）——设备明细是敏感数据，宁可导不出也不能
// 出现「数据流出了却查不到是谁」（2026-12-03 事故正是如此：日志被清后无从追溯）。
func (h *Handler) auditDeviceExport(c echo.Context, target string, detail map[string]any) error {
	var userID uint64
	if claims := auth.FromContext(c); claims != nil {
		userID = claims.UserID
		detail["username"] = claims.Username
	}
	if ip := httpx.ClientIP(c.Request(), h.trustedProxies); ip != nil {
		detail["ip"] = ip.String()
	}
	detail["userAgent"] = c.Request().UserAgent()
	if err := h.svc.RecordAudit(c.Request().Context(), userID, service.AuditActionDeviceExport, target, detail); err != nil {
		c.Logger().Errorf("记录设备导出审计失败: %v", err)
		return echo.NewHTTPError(http.StatusInternalServerError, "审计日志写入失败，已拒绝导出")
	}
	return nil
}

// deviceExportFilterDetail 把按筛选导出的查询参数（去掉 token）整理成审计详情。
func deviceExportFilterDetail(c echo.Context) map[string]any {
	filters := map[string]string{}
	for k := range c.QueryParams() {
		if k != "token" {
			filters[k] = c.QueryParam(k)
		}
	}
	return map[string]any{"filters": filters}
}

// prepareDeviceFilterExport 是两个按筛选导出端点的公共前置：解析筛选 → 叠加调用者数据范围 →
// 抢并发名额 → 记审计。返回的 release 必须在导出结束后调用。
func (h *Handler) prepareDeviceFilterExport(c echo.Context, format string) (service.ListDevicesInput, func(), error) {
	in := deviceFilterInput(c)
	scope, err := h.callerScope(c)
	if err != nil {
		return in, nil, err
	}
	applyDeviceInputScope(&in, scope)
	release, err := h.acquireDeviceExportSlot()
	if err != nil {
		return in, nil, err
	}
	if err := h.auditDeviceExport(c, format, deviceExportFilterDetail(c)); err != nil {
		release()
		return in, nil, err
	}
	return in, release, nil
}

// failDownload 在下载响应尚未提交时返回统一 JSON 错误，并撤掉已设置的附件头——否则浏览器会把
// 错误 JSON 当成 .csv/.xlsx 文件存下来。
func failDownload(c echo.Context, err error) error {
	c.Response().Header().Del(echo.HeaderContentDisposition)
	return fail(c, err)
}

// ExportDevicesCSV godoc
// @Summary  设备 CSV 导出（按筛选条件流式下载；用 export-token 换来的令牌鉴权，不接受 access token）
//
// 鉴权链（见 routes.go）：ScopedQueryTokenMiddleware 校验 ?token= 并还原签发者 → RequirePerm
// 重新确认账号仍存在且有 device:export → 这里按该账号的数据范围过滤，并在导出前记审计。
// @Tags     device
// @Produce  text/csv
// @Param    token          query  string  true   "GET /api/devices/export-token 换来的令牌"
// @Param    applicationId  query  string  false  "按 applicationId 精确筛选，逗号分隔支持多选"
// @Param    device         query  string  false  "设备关键字（设备名/deviceKey/GAID/ADID 模糊）"
// @Param    packageName    query  string  false  "包名关键字（applicationId 模糊）"
// @Param    from           query  string  false  "起始日期 YYYY-MM-DD（含）"
// @Param    to             query  string  false  "结束日期 YYYY-MM-DD（含）"
// @Param    activeFrom     query  string  false  "最后活跃起始日期 YYYY-MM-DD（含）"
// @Param    activeTo       query  string  false  "最后活跃结束日期 YYYY-MM-DD（含）"
// @Success  200  {file}  binary
// @Router   /api/devices/export.csv [get]
func (h *Handler) ExportDevicesCSV(c echo.Context) error {
	in, release, err := h.prepareDeviceFilterExport(c, "csv")
	if err != nil {
		return err
	}
	defer release()

	// 先设响应头（尚未提交响应）；真正的首字节写入在 service 层 streamDeviceCSV 里。
	// 参数校验失败（如 from/to 格式非法）发生在任何写入之前，此时响应仍未提交，可以正常走
	// 统一 JSON 错误响应；一旦已经开始流式写出，出错只能记日志、不能再改写响应体。
	deviceCSVHeaders(c)
	flush := func() { c.Response().Flush() }
	if err := h.svc.ExportDevicesCSV(c.Request().Context(), c.Response(), in, flush); err != nil {
		if !c.Response().Committed {
			return failDownload(c, err)
		}
		c.Logger().Errorf("导出设备 CSV 失败: %v", err)
		return nil
	}
	return nil
}

// ExportDevicesXLSX godoc
// @Summary  设备 XLSX 导出（美化表头/列宽/冻结首行；按筛选条件下载，最多 100 万行；鉴权同 export.csv）
// @Tags     device
// @Produce  application/vnd.openxmlformats-officedocument.spreadsheetml.sheet
// @Param    token          query  string  true   "GET /api/devices/export-token 换来的令牌"
// @Param    applicationId  query  string  false  "按 applicationId 精确筛选，逗号分隔支持多选"
// @Param    device         query  string  false  "设备关键字（设备名/deviceKey/GAID/ADID 模糊）"
// @Param    packageName    query  string  false  "包名关键字（applicationId 模糊）"
// @Param    from           query  string  false  "起始日期 YYYY-MM-DD（含）"
// @Param    to             query  string  false  "结束日期 YYYY-MM-DD（含）"
// @Param    activeFrom     query  string  false  "最后活跃起始日期 YYYY-MM-DD（含）"
// @Param    activeTo       query  string  false  "最后活跃结束日期 YYYY-MM-DD（含）"
// @Success  200  {file}  binary
// @Router   /api/devices/export.xlsx [get]
func (h *Handler) ExportDevicesXLSX(c echo.Context) error {
	in, release, err := h.prepareDeviceFilterExport(c, "xlsx")
	if err != nil {
		return err
	}
	defer release()

	// XLSX 是 zip 容器，无法边生成边发；参数错误、超行数上限都在写响应体之前抛出，可正常走 JSON 错误。
	deviceXLSXHeaders(c)
	if err := h.svc.ExportDevicesXLSX(c.Request().Context(), c.Response(), in); err != nil {
		if !c.Response().Committed {
			return failDownload(c, err)
		}
		c.Logger().Errorf("导出设备 XLSX 失败: %v", err)
		return nil
	}
	return nil
}

// exportDevicesByIDsReq 勾选 id 导出请求体。format 可选 "xlsx"（默认，美化 Excel）或 "csv"（原始）。
type exportDevicesByIDsReq struct {
	IDs    []uint64 `json:"ids"`
	Format string   `json:"format"`
}

// ExportDevicesByIDs godoc
// @Summary  按勾选 id 导出设备 CSV（device:export，同构流式响应）
// @Tags     device
// @Accept   json
// @Produce  text/csv
// @Param    body  body  exportDevicesByIDsReq  true  "id 列表（最多 1000 个）"
// @Success  200  {file}  binary
// @Security BearerAuth
// @Router   /api/devices/export [post]
func (h *Handler) ExportDevicesByIDs(c echo.Context) error {
	var req exportDevicesByIDsReq
	if err := c.Bind(&req); err != nil {
		return httpx.Fail(c, http.StatusBadRequest, "请求参数解析失败")
	}
	// 这条走正常 JWT 鉴权（不同于 export.csv/xlsx 的 scoped token），能还原调用者身份，
	// 按数据范围过滤勾选的 id（越界的静默丢弃，见 service.filterDevicesByScope）。
	scope, err := h.callerScope(c)
	if err != nil {
		return fail(c, err)
	}
	format := "xlsx"
	if req.Format == "csv" {
		format = "csv"
	}
	if err := h.auditDeviceExport(c, "ids."+format, map[string]any{"idCount": len(req.IDs)}); err != nil {
		return err
	}
	if format == "csv" {
		deviceCSVHeaders(c)
		flush := func() { c.Response().Flush() }
		if err := h.svc.ExportDevicesCSVByIDs(c.Request().Context(), c.Response(), scope, req.IDs, flush); err != nil {
			if !c.Response().Committed {
				return failDownload(c, err)
			}
			c.Logger().Errorf("按 id 导出设备 CSV 失败: %v", err)
			return nil
		}
		return nil
	}
	deviceXLSXHeaders(c)
	if err := h.svc.ExportDevicesXLSXByIDs(c.Request().Context(), c.Response(), scope, req.IDs); err != nil {
		if !c.Response().Committed {
			return failDownload(c, err)
		}
		c.Logger().Errorf("按 id 导出设备 XLSX 失败: %v", err)
		return nil
	}
	return nil
}
