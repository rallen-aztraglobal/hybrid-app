package domainutil

import (
	"strings"
	"testing"
)

func TestValidateChannelURLs(t *testing.T) {
	for _, tt := range []struct {
		name, input, want string
	}{
		{"落地页路径", "https://www.bingoplus.com/gc/strategy-user", "https://www.bingoplus.com/gc/strategy-user"},
		{"host小写且路径大小写不变", " https://WWW.BingoPlus.com:8443/GC/Strategy-User/ ", "https://www.bingoplus.com:8443/GC/Strategy-User/"},
		{"保留转义路径", "https://example.com/gc/user%2Fvip", "https://example.com/gc/user%2Fvip"},
		{"保留query和fragment", "https://example.com/gc/user?source=app#guide", "https://example.com/gc/user?source=app#guide"},
		{"纯域名兼容旧格式", "https://EXAMPLE.com/", "https://example.com"},
	} {
		t.Run(tt.name, func(t *testing.T) {
			got, err := ValidateChannelURLs([]DomainInput{{Position: 0, URL: tt.input, Enabled: true}})
			if err != nil {
				t.Fatal(err)
			}
			if got[0].URL != tt.want {
				t.Fatalf("URL = %q，期望 %q", got[0].URL, tt.want)
			}
		})
	}

	for _, inputs := range [][]DomainInput{
		nil,
		{{Position: 0, URL: "http://example.com/path", Enabled: true}},
		{{Position: 0, URL: "https://nodot/path", Enabled: true}},
		{{Position: 1, URL: "https://example.com/path", Enabled: true}},
		{{Position: 0, URL: "https://example.com/" + strings.Repeat("x", 255), Enabled: true}},
		{
			{Position: 0, URL: "https://example.com/main", Enabled: true},
			{Position: 1, URL: "https://EXAMPLE.com/backup", Enabled: true},
		},
	} {
		if _, err := ValidateChannelURLs(inputs); err == nil {
			t.Errorf("无效配置应被拒绝: %+v", inputs)
		}
	}

	// 共享域名工具的其它调用者仍沿用纯域名语义。
	got, err := Validate([]DomainInput{{Position: 0, URL: "https://EXAMPLE.com/gc/user?source=app#guide", Enabled: true}})
	if err != nil || got[0].URL != "https://example.com" {
		t.Fatalf("品牌域名语义发生变化: %+v, %v", got, err)
	}
}

func TestValidate(t *testing.T) {
	tests := []struct {
		name     string
		inputs   []DomainInput
		wantErr  bool
		wantURLs []string // 期望规范化后的（按 position）URL，仅在 !wantErr 时校验
	}{
		{
			name: "正常主+2备用",
			inputs: []DomainInput{
				{Position: 0, URL: "https://arenaplus.ph", Enabled: true},
				{Position: 1, URL: "https://arenaplus-cdn.com/", Enabled: true},
				{Position: 2, URL: "https://AP-Backup.net", Enabled: true},
			},
			wantURLs: []string{"https://arenaplus.ph", "https://arenaplus-cdn.com", "https://ap-backup.net"},
		},
		{
			name:    "空清单被拒",
			inputs:  nil,
			wantErr: true,
		},
		{
			name: "缺主域名被拒",
			inputs: []DomainInput{
				{Position: 1, URL: "https://a.com", Enabled: true},
			},
			wantErr: true,
		},
		{
			name: "非 https 被拒",
			inputs: []DomainInput{
				{Position: 0, URL: "http://insecure.com", Enabled: true},
			},
			wantErr: true,
		},
		{
			name: "超过4个被拒",
			inputs: []DomainInput{
				{Position: 0, URL: "https://a.com", Enabled: true},
				{Position: 1, URL: "https://b.com", Enabled: true},
				{Position: 2, URL: "https://c.com", Enabled: true},
				{Position: 3, URL: "https://d.com", Enabled: true},
				{Position: 4, URL: "https://e.com", Enabled: true},
			},
			wantErr: true,
		},
		{
			name: "重复域名被拒",
			inputs: []DomainInput{
				{Position: 0, URL: "https://same.com", Enabled: true},
				{Position: 1, URL: "https://SAME.com", Enabled: true},
			},
			wantErr: true,
		},
		{
			name: "重复position被拒",
			inputs: []DomainInput{
				{Position: 0, URL: "https://a.com", Enabled: true},
				{Position: 0, URL: "https://b.com", Enabled: true},
			},
			wantErr: true,
		},
		{
			name: "无效host被拒",
			inputs: []DomainInput{
				{Position: 0, URL: "https://nodot", Enabled: true},
			},
			wantErr: true,
		},
		{
			name: "合法IP主域名通过",
			inputs: []DomainInput{
				{Position: 0, URL: "https://203.0.113.5", Enabled: true},
			},
			wantURLs: []string{"https://203.0.113.5"},
		},
		{
			name: "带端口规范化保留",
			inputs: []DomainInput{
				{Position: 0, URL: "https://Example.com:8443", Enabled: true},
			},
			wantURLs: []string{"https://example.com:8443"},
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got, err := Validate(tt.inputs)
			if tt.wantErr {
				if err == nil {
					t.Fatalf("期望出错，但通过了: %+v", got)
				}
				return
			}
			if err != nil {
				t.Fatalf("不应出错: %v", err)
			}
			urls := URLs(got)
			if len(urls) != len(tt.wantURLs) {
				t.Fatalf("URL 数量 = %d，期望 %d (%v)", len(urls), len(tt.wantURLs), urls)
			}
			for i := range urls {
				if urls[i] != tt.wantURLs[i] {
					t.Errorf("URL[%d] = %q，期望 %q", i, urls[i], tt.wantURLs[i])
				}
			}
		})
	}
}

func TestValidateDisabledExcludedFromURLs(t *testing.T) {
	got, err := Validate([]DomainInput{
		{Position: 0, URL: "https://main.com", Enabled: true},
		{Position: 1, URL: "https://backup.com", Enabled: false},
	})
	if err != nil {
		t.Fatalf("不应出错: %v", err)
	}
	urls := URLs(got)
	if len(urls) != 1 || urls[0] != "https://main.com" {
		t.Fatalf("disabled 域名应被 URLs 过滤，得到 %v", urls)
	}
}
