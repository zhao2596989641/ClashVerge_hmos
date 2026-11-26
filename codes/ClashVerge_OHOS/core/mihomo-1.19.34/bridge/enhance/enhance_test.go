package enhance

import (
	"fmt"
	"os"
	"path/filepath"
	"testing"

	yaml "go.yaml.in/yaml/v3"
)

func parse(t *testing.T, text string) map[string]interface{} {
	t.Helper()
	var root map[string]interface{}
	if err := yaml.Unmarshal([]byte(text), &root); err != nil {
		t.Fatalf("yaml: %v", err)
	}
	return root
}

func assertYAML(t *testing.T, root map[string]interface{}, want string) {
	t.Helper()
	got, err := yaml.Marshal(root)
	if err != nil {
		t.Fatalf("marshal: %v", err)
	}
	var gotAny, wantAny interface{}
	if err := yaml.Unmarshal(got, &gotAny); err != nil {
		t.Fatalf("remarshal got: %v", err)
	}
	if err := yaml.Unmarshal([]byte(want), &wantAny); err != nil {
		t.Fatalf("parse want: %v", err)
	}
	gotBack, _ := yaml.Marshal(gotAny)
	wantBack, _ := yaml.Marshal(wantAny)
	if string(gotBack) != string(wantBack) {
		t.Fatalf("mismatch\n got:\n%s\nwant:\n%s", gotBack, wantBack)
	}
}

const baseConfig = `
proxies:
- name: "proxy1"
  type: "ss"
- name: "proxy2"
  type: "vmess"
proxy-groups:
- name: "group1"
  type: "select"
  proxies:
    - "proxy1"
    - "proxy2"
- name: "group2"
  type: "select"
  proxies:
    - "proxy1"
rules:
- "MATCH,group1"
`

func TestSeqDeleteProxyRemovesFromGroups(t *testing.T) {
	root := parse(t, baseConfig)
	ApplySeq(root, Bundle{Proxies: "prepend: []\nappend: []\ndelete:\n- proxy1\n"})
	assertYAML(t, root, `
proxies:
- name: "proxy2"
  type: "vmess"
proxy-groups:
- name: "group1"
  type: "select"
  proxies: ["proxy2"]
- name: "group2"
  type: "select"
  proxies: []
rules:
- "MATCH,group1"
`)
}

func TestSeqAddProxiesToFirstSelector(t *testing.T) {
	root := parse(t, baseConfig)
	ApplySeq(root, Bundle{Proxies: `
prepend:
- name: "proxy3"
  type: "ss"
append:
- name: "proxy4"
  type: "vmess"
delete: []
`})
	assertYAML(t, root, `
proxies:
- name: "proxy3"
  type: "ss"
- name: "proxy1"
  type: "ss"
- name: "proxy2"
  type: "vmess"
- name: "proxy4"
  type: "vmess"
proxy-groups:
- name: "group1"
  type: "select"
  proxies: ["proxy3", "proxy4", "proxy1", "proxy2"]
- name: "group2"
  type: "select"
  proxies: ["proxy1"]
rules:
- "MATCH,group1"
`)
}

func TestSeqRulesPrependAppend(t *testing.T) {
	root := parse(t, baseConfig)
	ApplySeq(root, Bundle{Rules: "prepend:\n- DOMAIN,a.com,DIRECT\nappend:\n- MATCH,DIRECT\ndelete:\n- MATCH,group1\n"})
	assertYAML(t, root, `
proxies:
- name: "proxy1"
  type: "ss"
- name: "proxy2"
  type: "vmess"
proxy-groups:
- name: "group1"
  type: "select"
  proxies: ["proxy1", "proxy2"]
- name: "group2"
  type: "select"
  proxies: ["proxy1"]
rules:
- DOMAIN,a.com,DIRECT
- MATCH,DIRECT
`)
}

func TestMergeOverridesAndDeepMerge(t *testing.T) {
	root := parse(t, `
rules:
- aaaaa
tun:
  mtu: 1500
dns:
  nameserver: [9.9.9.9]
  fallback-filter:
    geoip: true
    domain: [old.example]
hosts:
  old.example: 192.0.2.1
`)
	ApplyMerge(root, Bundle{Merge: `
tun:
  enable: true
dns:
  enable: true
  fallback-filter:
    geoip: false
hosts:
  new.example: 192.0.2.2
mixed-port: 7890
`})
	assertYAML(t, root, `
rules:
- aaaaa
tun:
  mtu: 1500
  enable: true
dns:
  enable: true
  nameserver: ["9.9.9.9"]
  # dns 段是顶层键浅合并：merge 里出现的子键整体替换（上游行为，nameserver-policy/fallback-filter 同理）
  fallback-filter:
    geoip: false
hosts:
  new.example: 192.0.2.2
mixed-port: 7890
`)
}

func TestGlobalMergeRunsBeforeProfileMerge(t *testing.T) {
	root := parse(t, "log-level: info\n")
	ApplyMerge(root, Bundle{
		MergeGlobal: "log-level: warning\nmode: direct\n",
		Merge:       "mode: global\n",
	})
	assertYAML(t, root, "log-level: warning\nmode: global\n")
}

func TestEmptyBundleIsNoop(t *testing.T) {
	root := parse(t, baseConfig)
	before, _ := yaml.Marshal(root)
	ApplySeq(root, Bundle{})
	ApplyMerge(root, Bundle{})
	after, _ := yaml.Marshal(root)
	if string(before) != string(after) {
		t.Fatalf("empty bundle changed config:\n%s\n%s", before, after)
	}
}
func TestLoadFromVergeDir(t *testing.T) {
	dir := t.TempDir()
	cfg := filepath.Join(dir, "clash-verge.yaml")
	if err := os.WriteFile(cfg, []byte(baseConfig), 0o600); err != nil {
		t.Fatal(err)
	}
	// 没有 enhance.json：全部字段应为空（老版本落盘后的第一次启动就是这样）
	if b := Load(cfg); b.Merge != "" || b.Rules != "" || b.Proxies != "" || b.Groups != "" {
		t.Fatalf("expected empty bundle, got %+v", b)
	}
	payload := `{"merge":"log-level: debug\n","merge_global":"mode: direct\n","rules":"prepend:\n- DOMAIN,b.com,DIRECT\n","proxies":"","groups":""}`
	if err := os.WriteFile(filepath.Join(dir, FileName), []byte(payload), 0o600); err != nil {
		t.Fatal(err)
	}
	b := Load(cfg)
	if b.Merge == "" || b.MergeGlobal == "" || b.Rules == "" || b.Proxies != "" {
		t.Fatalf("unexpected bundle: %+v", b)
	}
	var root map[string]interface{}
	if err := yaml.Unmarshal([]byte(baseConfig), &root); err != nil {
		t.Fatal(err)
	}
	ApplySeq(root, b)
	ApplyMerge(root, b)
	if got := fmt.Sprint(root["log-level"]); got != "debug" {
		t.Fatalf("merge not applied: %v", got)
	}
	if got := fmt.Sprint(root["mode"]); got != "direct" {
		t.Fatalf("global merge not applied: %v", got)
	}
	rules, _ := root["rules"].([]interface{})
	if len(rules) != 2 || fmt.Sprint(rules[0]) != "DOMAIN,b.com,DIRECT" {
		t.Fatalf("rules prepend not applied: %v", rules)
	}
}
