package icon

import (
	"archive/zip"
	"bytes"
	"io"
	"testing"
)

// 替换 splash 时：同路径条目被换掉、其余图标条目保留；无原 zip 时只含新文件。
func TestReplaceInZip(t *testing.T) {
	base, err := PackZip([]GeneratedFile{
		{Path: "mipmap-hdpi/ic_launcher.png", Data: []byte("icon")},
		{Path: "drawable/splash_fullscreen.png", Data: []byte("old")},
	})
	if err != nil {
		t.Fatal(err)
	}
	out, err := ReplaceInZip(base, GeneratedFile{Path: "drawable/splash_fullscreen.png", Data: []byte("new")})
	if err != nil {
		t.Fatal(err)
	}
	got := readZip(t, out)
	if len(got) != 2 || got["mipmap-hdpi/ic_launcher.png"] != "icon" || got["drawable/splash_fullscreen.png"] != "new" {
		t.Fatalf("合并结果不符: %v", got)
	}

	out, err = ReplaceInZip(nil, GeneratedFile{Path: "drawable/splash_fullscreen.png", Data: []byte("new")})
	if err != nil {
		t.Fatal(err)
	}
	if got := readZip(t, out); len(got) != 1 || got["drawable/splash_fullscreen.png"] != "new" {
		t.Fatalf("空 base 结果不符: %v", got)
	}
}

func readZip(t *testing.T, data []byte) map[string]string {
	t.Helper()
	zr, err := zip.NewReader(bytes.NewReader(data), int64(len(data)))
	if err != nil {
		t.Fatal(err)
	}
	m := map[string]string{}
	for _, f := range zr.File {
		rc, err := f.Open()
		if err != nil {
			t.Fatal(err)
		}
		b, _ := io.ReadAll(rc)
		rc.Close()
		m[f.Name] = string(b)
	}
	return m
}
