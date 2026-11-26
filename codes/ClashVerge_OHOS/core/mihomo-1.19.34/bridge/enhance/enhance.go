// Package enhance 把「配置增强」落到运行时配置上。
//
// 上游（Clash Verge Rev `src-tauri/src/enhance`）在 Rust 侧做同样的事：
//   - 每个订阅带 4 份伴生配置：rules / proxies / groups（各含 prepend/append/delete）
//     以及 merge（整段覆写）；
//   - 生成运行时配置的顺序是：seq(rules, proxies, groups) → GUI 设置 → dns/tun
//     → 全局 merge → 订阅自己的 merge。
//
// 鸿蒙侧 ArkTS 没有 YAML 解析器（也不想再拼字符串——拼出重复键内核直接起不来），
// 所以由 ArkTS 把 4 份原文写进 `verge/enhance.json`，这里（Go 桥，已链 yaml.v3）
// 解析并套用，语义逐条对齐上游 seq.rs / merge.rs。
package enhance

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"

	yaml "go.yaml.in/yaml/v3"
)

// FileName 由 ArkTS 侧 RuntimeConfig.write 写在 clash-verge.yaml 同目录。
const FileName = "enhance.json"

// Bundle 是 enhance.json 的形状：每种增强的 YAML 原文。
type Bundle struct {
	Merge       string `json:"merge"`
	MergeGlobal string `json:"merge_global"`
	Rules       string `json:"rules"`
	Proxies     string `json:"proxies"`
	Groups      string `json:"groups"`
}

// Load 读同目录的 enhance.json；缺失/损坏都当作"没有增强"。
func Load(cfgPath string) Bundle {
	var b Bundle
	raw, err := os.ReadFile(filepath.Join(filepath.Dir(cfgPath), FileName))
	if err != nil {
		return b
	}
	if err := json.Unmarshal(raw, &b); err != nil {
		return Bundle{}
	}
	return b
}

// ApplySeq 依次应用 rules / proxies / proxy-groups 的 prepend/append/delete。
// 返回需要落到日志里的提示（配置本身永远不因为增强文件写错而失败）。
func ApplySeq(root map[string]interface{}, b Bundle) []string {
	var notes []string
	notes = append(notes, applySeq(root, "rules", b.Rules)...)
	notes = append(notes, applySeq(root, "proxies", b.Proxies)...)
	notes = append(notes, applySeq(root, "proxy-groups", b.Groups)...)
	return notes
}

// ApplyMerge 先全局 merge 再订阅自己的 merge（与上游 process_override_items 顺序一致）。
func ApplyMerge(root map[string]interface{}, b Bundle) []string {
	var notes []string
	notes = append(notes, applyMerge(root, b.MergeGlobal)...)
	notes = append(notes, applyMerge(root, b.Merge)...)
	return notes
}

type seqMap struct {
	Prepend []interface{} `yaml:"prepend"`
	Append  []interface{} `yaml:"append"`
	Delete  []interface{} `yaml:"delete"`
}

func applySeq(root map[string]interface{}, field, text string) []string {
	if strings.TrimSpace(text) == "" {
		return nil
	}
	var seq seqMap
	if err := yaml.Unmarshal([]byte(text), &seq); err != nil {
		return []string{fmt.Sprintf("%s: parse failed: %s", field, err.Error())}
	}
	deleteSet := map[string]bool{}
	for _, d := range seq.Delete {
		switch v := d.(type) {
		case string:
			deleteSet[v] = true
		case map[string]interface{}:
			// 分组编辑器的 delete 偶尔会写成 {name: xxx}
			if name, ok := v["name"].(string); ok {
				deleteSet[name] = true
			}
		}
	}

	existing, _ := root[field].([]interface{})
	items := make([]interface{}, 0, len(seq.Prepend)+len(seq.Append)+len(existing))
	items = append(items, seq.Prepend...)
	for _, it := range existing {
		if name, ok := itemName(it); ok && deleteSet[name] {
			continue
		}
		items = append(items, it)
	}
	items = append(items, seq.Append...)
	root[field] = items

	if field == "proxies" {
		updateGroupsWithProxies(root, proxyNames(seq.Prepend, seq.Append), deleteSet)
	}
	return nil
}

func itemName(v interface{}) (string, bool) {
	switch m := v.(type) {
	case map[string]interface{}:
		name, ok := m["name"].(string)
		return name, ok
	case string:
		return m, true
	}
	return "", false
}

// proxyNames 收集新增节点名（去重，保持顺序）。
func proxyNames(lists ...[]interface{}) []string {
	seen := map[string]bool{}
	var out []string
	for _, list := range lists {
		for _, it := range list {
			if name, ok := itemName(it); ok && !seen[name] {
				seen[name] = true
				out = append(out, name)
			}
		}
	}
	return out
}

// updateGroupsWithProxies 对齐上游 use_seq：删除的节点要从所有分组的 proxies 里剔除；
// 新增的节点插到**第一个 select 分组**的最前面（否则新节点进了配置却选不到）。
func updateGroupsWithProxies(root map[string]interface{}, added []string, deleteSet map[string]bool) {
	groups, ok := root["proxy-groups"].([]interface{})
	if !ok {
		return
	}
	appended := false
	for _, g := range groups {
		group, ok := g.(map[string]interface{})
		if !ok {
			continue
		}
		original, hasProxies := group["proxies"]
		seq, isSeq := original.([]interface{})
		var filtered []interface{}
		if hasProxies && isSeq {
			for _, p := range seq {
				if name, ok := p.(string); ok && deleteSet[name] {
					continue
				}
				filtered = append(filtered, p)
			}
		}
		if !appended && len(added) > 0 && isSelectorGroup(group) {
			seen := map[string]bool{}
			merged := make([]interface{}, 0, len(added)+len(filtered))
			for _, name := range added {
				if !seen[name] {
					seen[name] = true
					merged = append(merged, name)
				}
			}
			for _, v := range filtered {
				if name, ok := v.(string); ok {
					if seen[name] {
						continue
					}
					seen[name] = true
				}
				merged = append(merged, v)
			}
			filtered = merged
			isSeq = true
			appended = true
		}
		if isSeq {
			group["proxies"] = filtered
		}
	}
}

func isSelectorGroup(group map[string]interface{}) bool {
	typ, ok := group["type"].(string)
	if !ok {
		return false
	}
	typ = strings.ToLower(typ)
	return typ == "select" || typ == "selector"
}

func applyMerge(root map[string]interface{}, text string) []string {
	if strings.TrimSpace(text) == "" {
		return nil
	}
	var overlay map[string]interface{}
	if err := yaml.Unmarshal([]byte(text), &overlay); err != nil {
		return []string{fmt.Sprintf("merge: parse failed: %s", err.Error())}
	}
	for k, v := range overlay {
		key := strings.ToLower(k)
		if key == "hosts" {
			// 上游对 hosts 是整体替换，不是逐条合并
			root[key] = v
			continue
		}
		existing, ok := root[key]
		if !ok {
			root[key] = v
			continue
		}
		if key == "dns" {
			// dns 段按顶层键浅合并（nameserver 之类整体替换）
			dst, okDst := existing.(map[string]interface{})
			src, okSrc := v.(map[string]interface{})
			if okDst && okSrc {
				for dk, dv := range src {
					dst[dk] = dv
				}
				continue
			}
		}
		root[key] = deepMerge(existing, v)
	}
	return nil
}

// deepMerge 映射递归、其余整体替换（对齐上游 merge.rs 的 deep_merge）。
func deepMerge(dst, src interface{}) interface{} {
	dstMap, okDst := dst.(map[string]interface{})
	srcMap, okSrc := src.(map[string]interface{})
	if !okDst || !okSrc {
		return src
	}
	for k, v := range srcMap {
		if old, has := dstMap[k]; has {
			dstMap[k] = deepMerge(old, v)
			continue
		}
		dstMap[k] = v
	}
	return dstMap
}