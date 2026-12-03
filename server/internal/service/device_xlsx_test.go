package service

import (
	"bytes"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"testing"
	"time"
)

// countingDeviceSource 生成 n 行假设备数据；failAt>0 时在第 failAt 行之后让游标报错
// （模拟客户端断开 / ctx 取消导致的游标中断）。
type countingDeviceSource struct {
	n, failAt, i int
}

func (s *countingDeviceSource) Next() bool {
	if s.failAt > 0 && s.i >= s.failAt {
		return false
	}
	if s.i >= s.n {
		return false
	}
	s.i++
	return true
}

func (s *countingDeviceSource) Scan() (deviceCSVRow, error) {
	return deviceCSVRow{
		DeviceName:    fmt.Sprintf("device-%08d-padding-padding-padding", s.i),
		GAID:          fmt.Sprintf("00000000-0000-4000-8000-%012d", s.i),
		ADID:          fmt.Sprintf("adid%028d", s.i),
		AppName:       "Test App Name For Size",
		PalCode:       "PAL001",
		ApplicationID: "com.arenaplus.ap00001",
		BrandCode:     "ap",
		CreatedAt:     time.Unix(1700000000, 0),
		UpdatedAt:     time.Unix(1700000000, 0),
	}, nil
}

func (s *countingDeviceSource) Err() error {
	if s.failAt > 0 && s.i >= s.failAt {
		return errors.New("模拟游标中断")
	}
	return nil
}

func (s *countingDeviceSource) Close() error { return nil }

func excelizeTempFiles(t *testing.T, dir string) []string {
	t.Helper()
	m, err := filepath.Glob(filepath.Join(dir, "excelize-*"))
	if err != nil {
		t.Fatalf("glob 失败: %v", err)
	}
	return m
}

// TestStreamDeviceXLSXCleansTempFilesOnError：行数据超过 16MB 时 excelize 会落临时文件；导出中途
// 失败（客户端断开/游标出错）后临时文件必须被删掉（2026-12-03 泄漏 74 个、51G 撑满磁盘）。
func TestStreamDeviceXLSXCleansTempFilesOnError(t *testing.T) {
	tmp := t.TempDir()
	t.Setenv("TMPDIR", tmp)
	if os.TempDir() != tmp {
		t.Skipf("当前平台 os.TempDir 不读 TMPDIR（%s），跳过", os.TempDir())
	}

	// 约 6 万行 ≈ 30MB+ 行 XML，确保越过 excelize 16MB 内存缓冲阈值、真实落盘。
	src := &countingDeviceSource{n: 100_000, failAt: 60_000}
	var buf bytes.Buffer
	if err := streamDeviceXLSX(&buf, src); err == nil {
		t.Fatalf("游标中断应返回错误")
	}
	if left := excelizeTempFiles(t, tmp); len(left) != 0 {
		t.Fatalf("导出失败后不应残留 excelize 临时文件，实际残留 %d 个: %v", len(left), left)
	}
	if buf.Len() != 0 {
		t.Errorf("失败的 XLSX 导出不应写出任何字节，实际 %d", buf.Len())
	}
}

// TestStreamDeviceXLSXRowCap：超过 XLSX 行数上限直接拒绝（引导改用 CSV），且同样不残留临时文件。
func TestStreamDeviceXLSXRowCap(t *testing.T) {
	tmp := t.TempDir()
	t.Setenv("TMPDIR", tmp)

	old := deviceXLSXMaxRows
	deviceXLSXMaxRows = 100
	t.Cleanup(func() { deviceXLSXMaxRows = old })

	var buf bytes.Buffer
	if err := streamDeviceXLSX(&buf, &countingDeviceSource{n: 100}); err != nil {
		t.Fatalf("恰好等于上限应成功: %v", err)
	}
	if buf.Len() == 0 {
		t.Fatalf("成功导出应写出 XLSX 内容")
	}

	buf.Reset()
	err := streamDeviceXLSX(&buf, &countingDeviceSource{n: 101})
	if err == nil {
		t.Fatalf("超过上限应被拒绝")
	}
	if e := AsError(err); e.Code != 400 {
		t.Errorf("超上限应是 400 业务错误，实际 %d: %s", e.Code, e.Message)
	}
	if buf.Len() != 0 {
		t.Errorf("被拒绝的导出不应写出任何字节，实际 %d", buf.Len())
	}
	if left := excelizeTempFiles(t, tmp); len(left) != 0 {
		t.Errorf("不应残留 excelize 临时文件: %v", left)
	}
}
