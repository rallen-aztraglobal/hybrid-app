package service

import (
	"context"
	"encoding/json"
	"fmt"

	"github.com/hybrid-app/server/internal/model"
)

// AuditActionDeviceExport 是设备导出（按筛选 CSV/XLSX、按勾选 id）的审计动作名。
const AuditActionDeviceExport = "device.export"

// RecordAudit 写一条审计日志，detail 序列化为 JSON 存入 audit_log.detail。
// 失败返回 error，由调用方决定是否阻断主流程（敏感数据导出应 fail-closed：记不上就不导）。
func (s *Service) RecordAudit(ctx context.Context, userID uint64, action, target string, detail any) error {
	b, err := json.Marshal(detail)
	if err != nil {
		return fmt.Errorf("序列化审计详情失败: %w", err)
	}
	return s.repo.CreateAuditLog(ctx, &model.AuditLog{
		UserID: userID,
		Action: action,
		Target: target,
		Detail: string(b),
	})
}
