package main

import (
	"strings"
	"testing"
)

func env(m map[string]string) func(string) string { return func(k string) string { return m[k] } }

func TestLoadLANHTTPS(t *testing.T) {
	cfg, err := load(env(map[string]string{
		"APP_URL": "https://dcubby.local/", "APP_VERSION": "0.7.0",
		"CADDY_LOCAL_CA_FINGERPRINT": "59:13:24:F9:3F:7B:95:4C:17:6F:3F:03:D8:F1:FB:0B:C9:77:7A:3E:E5:8E:A0:F6:08:AD:75:67:3E:0E:21:F5",
	}))
	if err != nil {
		t.Fatal(err)
	}
	if cfg.Host != "dcubby" || cfg.Port != 443 || cfg.Instance != "D-cubby" {
		t.Fatalf("got %+v", cfg)
	}
	if cfg.Text["url"] != "https://dcubby.local" || cfg.Text["version"] != "0.7.0" {
		t.Fatalf("text %v", cfg.Text)
	}
	if cfg.Text["ca"] != "591324f93f7b954c176f3f03d8f1fb0bc9777a3ee58ea0f608ad75673e0e21f5" {
		t.Fatalf("ca %q", cfg.Text["ca"])
	}
}

func TestLoadNameFromURLOrSetting(t *testing.T) {
	cfg, _ := load(env(map[string]string{"APP_URL": "https://studio-2.local"}))
	if cfg.Host != "studio-2" {
		t.Fatalf("host %q", cfg.Host)
	}
	cfg, _ = load(env(map[string]string{"APP_URL": "http://10.0.0.98:8080", "APP_VERSION": "latest"}))
	if cfg.Host != "dcubby" || cfg.Port != 8080 || cfg.Text["version"] != "" || cfg.Text["ca"] != "" {
		t.Fatalf("got %+v", cfg)
	}
	cfg, _ = load(env(map[string]string{"APP_URL": "https://10.0.0.98", "BONJOUR_NAME": "Media.local.", "BONJOUR_INSTANCE": "Studio"}))
	if cfg.Host != "media" || cfg.Instance != "Studio" {
		t.Fatalf("got %+v", cfg)
	}
}

func TestLoadRefuses(t *testing.T) {
	for _, tc := range []map[string]string{
		{},
		{"APP_URL": "ftp://x"},
		{"APP_URL": "https://x:99999"},
		{"APP_URL": "https://x", "BONJOUR_NAME": "dcubby.example.org"},
		{"APP_URL": "https://x", "BONJOUR_NAME": "a.b.local"},
		{"APP_URL": "https://x", "BONJOUR_NAME": "-x.local"},
		{"APP_URL": "https://x", "BONJOUR_NAME": "d_cubby.local"},
	} {
		if _, err := load(env(tc)); err == nil {
			t.Errorf("accepted %v", tc)
		}
	}
}

func TestFingerprint(t *testing.T) {
	if normalizeFingerprint("abc") != "" || normalizeFingerprint(strings.Repeat("g", 64)) != "" {
		t.Fatal("accepted a bad fingerprint")
	}
	if normalizeFingerprint(strings.Repeat("A", 64)) != strings.Repeat("a", 64) {
		t.Fatal("didn't lowercase")
	}
}

func TestVirtual(t *testing.T) {
	for _, n := range []string{"docker0", "br-1a2b", "veth12", "tailscale0"} {
		if !virtual(n) {
			t.Errorf("%s should be skipped", n)
		}
	}
	for _, n := range []string{"eth0", "enp3s0", "en0", "wlan0", "bond0"} {
		if virtual(n) {
			t.Errorf("%s should be used", n)
		}
	}
}
