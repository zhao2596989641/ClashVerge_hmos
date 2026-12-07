import { http } from '@kit.NetworkKit';

import { AppCtx } from '../common/AppCtx';
import { DIR_PROFILES } from '../common/Constants';
import { FsUtil } from '../common/FsUtil';
import { Log } from '../common/Logger';
import { HttpClient } from '../core/HttpClient';

export class ProfileItem {
  uid: string = '';
  type: string = 'local';
  name: string = '';
  desc: string = '';
  url: string = '';
  file: string = '';
  updated: number = 0;
  option: string = '{}';
}

/** 每份订阅的伴生配置（编辑规则 / 编辑节点 / 编辑代理组 / 扩展覆写配置） */
const COMPANION_KINDS: string[] = ['merge', 'rules', 'proxies', 'groups'];

/** 全局覆写配置的固定 uid（前端 `readProfileFile('Merge')` 硬编码这个名字） */
const GLOBAL_MERGE_UID: string = 'Merge';

const TPL_MERGE: string = '# Profile Enhancement Merge Template for Clash Verge\n\n';

const TPL_RULES: string = '# Profile Enhancement Rules Template for Clash Verge\n\n' +
  'prepend: []\n\nappend: []\n\ndelete: []\n';

const TPL_PROXIES: string = '# Profile Enhancement Proxies Template for Clash Verge\n\n' +
  'prepend: []\n\nappend: []\n\ndelete: []\n';

const TPL_GROUPS: string = '# Profile Enhancement Groups Template for Clash Verge\n\n' +
  'prepend: []\n\nappend: []\n\ndelete: []\n';

/**
 * 配置库（对应上游 profiles.yaml 的 items/current）。
 *
 * 落盘用 JSON（ArkTS 无 YAML 解析器），字段名与上游保持一致；
 * 每个配置的正文单独存 `verge/profiles/<uid>.yaml`，订阅原文一字不改。
 *
 * ⚠️ 除 local/remote 之外还有 4 类**伴生配置**（merge / rules / proxies / groups）：
 *   上游 `PrfItem::ensure_companion_items` 在建订阅时自动建好，并把 uid 写进
 *   `option.{merge,rules,proxies,groups}`；前端「订阅卡片 → 更多」里的
 *   编辑规则/编辑节点/编辑代理组/扩展覆写配置**就是靠 option 里有没有这几个 uid**
 *   决定可不可点。这里原先既没建伴生配置、`get_profiles` 又把 option 恒返回 null，
 *   于是那 4 项永远是灰的（2026-11-26 主人反馈的"灰色选项"）。
 */
export class ProfileStore {
  private static items: ProfileItem[] = [];
  private static currentId: string = '';
  private static loaded: boolean = false;
  /** profiles.json 损坏且无可用 .bak：本次运行不自动写盘（避免把空库覆盖上去） */
  private static parseFailed: boolean = false;
  /** 订阅「使用代理下载」要连的本机 mixed-port；由 AppBridge 在拿到配置后设置 */
  static defaultProxyPort: number = 0;

  private static indexPath(): string {
    return AppCtx.path('verge/profiles.json');
  }

  private static ensureLoaded(): void {
    if (ProfileStore.loaded) {
      return;
    }
    ProfileStore.loaded = true;
    FsUtil.ensureDir(AppCtx.path(DIR_PROFILES));
    const raw = FsUtil.readText(ProfileStore.indexPath());
    ProfileStore.items = [];
    ProfileStore.currentId = '';
    let ok = ProfileStore.parseIndex(raw);
    if (!ok && raw.length > 0) {
      // 半截 JSON（上次写盘时被杀/掉电）**绝不能**当成"没有订阅"继续跑：
      // 那样迁移逻辑会顺手把空库写回去，订阅永久丢失。先退回上一份 .bak。
      const bak = FsUtil.readTextBackup(ProfileStore.indexPath());
      if (bak.length > 0 && ProfileStore.parseIndex(bak)) {
        Log.w('Profiles', 'profiles.json corrupt, recovered from .bak');
        FsUtil.writeText(ProfileStore.indexPath(), bak);
        ok = true;
      } else {
        Log.e('Profiles', 'profiles.json corrupt and no usable .bak; keep file untouched');
        ProfileStore.parseFailed = true;
      }
    }
    if (ProfileStore.parseFailed) {
      // 坏文件原样留着（人工可救），但本次运行不自动写盘覆盖它
      return;
    }
    // 迁移：老版本落盘的条目没有伴生配置（option 里没有 merge/rules/proxies/groups），
    // 这里补齐，主人已有的订阅不需要删了重建。
    let migrated = false;
    for (let i = 0; i < ProfileStore.items.length; i++) {
      if (ProfileStore.ensureCompanions(ProfileStore.items[i])) {
        migrated = true;
      }
    }
    if (ProfileStore.ensureGlobalMerge()) {
      migrated = true;
    }
    if (migrated) {
      ProfileStore.save();
      Log.i('Profiles', `companion items provisioned for ${ProfileStore.items.length} items`);
    }
  }

  /** 解析索引文件；成功填充 items/currentId 并返回 true */
  private static parseIndex(raw: string): boolean {
    if (raw.length === 0) {
      return true;
    }
    try {
      const data = JSON.parse(raw) as Record<string, Object | null>;
      const cur = data['current'];
      ProfileStore.currentId = typeof cur === 'string' ? cur as string : '';
      const list = data['items'];
      if (list !== undefined && list !== null) {
        const arr = list as Record<string, Object | null>[];
        for (let i = 0; i < arr.length; i++) {
          ProfileStore.items.push(ProfileStore.fromRecord(arr[i]));
        }
      }
      return true;
    } catch (e) {
      ProfileStore.items = [];
      ProfileStore.currentId = '';
      Log.w('Profiles', `parse index failed: ${Log.err(e as Object)}`);
      return false;
    }
  }

  private static fromRecord(rec: Record<string, Object | null>): ProfileItem {
    const item = new ProfileItem();
    const uid = rec['uid'];
    item.uid = typeof uid === 'string' ? uid as string : '';
    const type = rec['type'];
    item.type = typeof type === 'string' ? type as string : 'local';
    const name = rec['name'];
    item.name = typeof name === 'string' ? name as string : '';
    const desc = rec['desc'];
    item.desc = typeof desc === 'string' ? desc as string : '';
    const url = rec['url'];
    item.url = typeof url === 'string' ? url as string : '';
    const file = rec['file'];
    item.file = typeof file === 'string' ? file as string : '';
    const updated = rec['updated'];
    let ts = typeof updated === 'number' ? updated as number : 0;
    // 前端按 Unix 秒处理（dayjs(updated * 1000)）；旧版本落盘的是毫秒，
    // 不迁移会直接显示成 58843 年。大于 1e11 一律视为毫秒。
    if (ts > 100000000000) {
      ts = Math.floor(ts / 1000);
    }
    item.updated = ts;
    const option = rec['option'];
    item.option = typeof option === 'string' ? option as string : '{}';
    return item;
  }

  private static toRecord(item: ProfileItem): Record<string, Object | null> {
    const rec: Record<string, Object | null> = {};
    rec['uid'] = item.uid;
    rec['type'] = item.type;
    rec['name'] = item.name;
    rec['desc'] = item.desc;
    rec['url'] = item.url;
    rec['file'] = item.file;
    rec['updated'] = item.updated;
    // ⚠️ 必须落盘：原先漏了这一个字段，重启后订阅的「自动更新间隔 / 使用代理下载 /
    // 伴生配置 uid」全部丢失（菜单项变灰、自动更新失效）。
    rec['option'] = item.option;
    return rec;
  }

  static save(): void {
    if (ProfileStore.parseFailed) {
      // 索引损坏且没有可用 .bak：内存里的是空库/半库，写下去会把原文件永久覆盖。
      // 保持原文件不动，等用户从备份恢复（恢复流程会 resetCache 解除本标记）。
      Log.e('Profiles', 'skip save: profiles.json is corrupt and has no usable backup');
      return;
    }
    const arr: Record<string, Object | null>[] = [];
    for (let i = 0; i < ProfileStore.items.length; i++) {
      arr.push(ProfileStore.toRecord(ProfileStore.items[i]));
    }
    const root: Record<string, Object | null> = {};
    root['current'] = ProfileStore.currentId;
    root['items'] = arr;
    root['chain'] = [];
    FsUtil.writeTextSafely(ProfileStore.indexPath(), JSON.stringify(root));
  }

  /** 备份恢复后让下一次访问重新读盘 */
  static resetCache(): void {
    ProfileStore.loaded = false;
    ProfileStore.items = [];
    ProfileStore.currentId = '';
    // 恢复备份后磁盘上已经是好文件，必须解除写保护；原先不清这个标记，
    // 坏库恢复后进程内仍一直读到空库、且继续拒绝写盘。
    ProfileStore.parseFailed = false;
  }

  /** 索引损坏且无可用 .bak 时为 true；调用方应向前端报错而不是假装成功。 */
  static isWriteBlocked(): boolean {
    return ProfileStore.parseFailed;
  }

  static all(): ProfileItem[] {
    ProfileStore.ensureLoaded();
    return ProfileStore.items;
  }

  static currentUid(): string {
    ProfileStore.ensureLoaded();
    return ProfileStore.currentId;
  }

  static setCurrent(uid: string): void {
    ProfileStore.ensureLoaded();
    ProfileStore.currentId = uid;
    ProfileStore.save();
  }

  static find(uid: string): ProfileItem | null {
    ProfileStore.ensureLoaded();
    for (let i = 0; i < ProfileStore.items.length; i++) {
      if (ProfileStore.items[i].uid === uid) {
        return ProfileStore.items[i];
      }
    }
    return null;
  }

  static current(): ProfileItem | null {
    const uid = ProfileStore.currentUid();
    if (uid.length === 0) {
      return null;
    }
    return ProfileStore.find(uid);
  }

  static filePath(uid: string): string {
    return AppCtx.path(`${DIR_PROFILES}/${uid}.yaml`);
  }

  static readContent(uid: string): string {
    return FsUtil.readText(ProfileStore.filePath(uid));
  }

  /**
   * 写订阅 YAML 原文。
   *
   * ⚠️ `safe` 只在**会覆盖用户手改内容**的路径上为 true：
   *   - `AppBridge.save_profile_file`（用户在 Monaco / 规则对话框里改完保存）
   *   - `ProfileStore.download`（更新订阅会整份覆盖，用户本地手改会丢）
   *
   * 其余是系统生成（createCompanion / 全局 Merge 模板 / 切换 profile 写盘），
   * 内容由我们生成、不存在"用户手改被覆盖"，加 .bak 只会堆垃圾文件。
   *
   * 为什么必须备份：订阅 YAML 是**唯一没有备份的用户数据**——
   * profiles.json / verge.json 都走 writeTextSafely，唯独最容易被改坏的 YAML 走 writeText。
   */
  static writeContent(uid: string, content: string, safe: boolean = false): void {
    const path = ProfileStore.filePath(uid);
    if (safe) {
      FsUtil.writeTextSafely(path, content);
    } else {
      FsUtil.writeText(path, content);
    }
  }

  /** 回滚到上一次 `.bak`（校验失败时用）；返回是否拿到备份 */
  static restoreContentBackup(uid: string): boolean {
    const backup = FsUtil.readTextBackup(ProfileStore.filePath(uid));
    if (backup.length === 0) {
      return false;
    }
    FsUtil.writeText(ProfileStore.filePath(uid), backup);
    return true;
  }

  // ---------------------------------------------------------------------------
  // option（前端 IProfileOption）
  // ---------------------------------------------------------------------------

  private static parseOption(item: ProfileItem): Record<string, Object | null> {
    if (item.option.length === 0) {
      return {};
    }
    try {
      const parsed = JSON.parse(item.option) as Record<string, Object | null>;
      return parsed === null ? {} : parsed;
    } catch (e) {
      return {};
    }
  }

  /** 给前端 `get_profiles` 用：返回解析后的 option 对象（不是字符串） */
  static optionOf(item: ProfileItem | null): Record<string, Object | null> {
    if (item === null) {
      return {};
    }
    return ProfileStore.parseOption(item);
  }

  /**
   * 合并写 option，对齐上游 `PrfOption::merge`：
   * 只覆盖调用方显式给出的字段，**伴生配置的 uid 不会被前端漏传的字段冲掉**。
   */
  static patchOption(item: ProfileItem, patch: Record<string, Object | null> | null): void {
    if (patch === null) {
      return;
    }
    const base = ProfileStore.parseOption(item);
    const keys = Object.keys(patch);
    for (let i = 0; i < keys.length; i++) {
      const value = patch[keys[i]];
      if (value === undefined) {
        continue;
      }
      // 显式 null = 用户清空了该字段（清空更新间隔/超时）：保留 null，读取方按"未设置"处理。
      // 原先是直接 continue —— 结果清空后旧值永远删不掉，订阅还在按旧间隔自动更新。
      base[keys[i]] = value;
    }
    item.option = JSON.stringify(base);
    ProfileStore.save();
  }

  // ---------------------------------------------------------------------------
  // 伴生配置
  // ---------------------------------------------------------------------------

  private static companionTemplate(kind: string): string {
    if (kind === 'merge') {
      return TPL_MERGE;
    }
    if (kind === 'rules') {
      return TPL_RULES;
    }
    if (kind === 'proxies') {
      return TPL_PROXIES;
    }
    return TPL_GROUPS;
  }

  private static newCompanion(kind: string, ownerName: string): ProfileItem {
    const item = new ProfileItem();
    const stamp = Date.now();
    item.uid = `${kind}-${stamp}${Math.floor(Math.random() * 1000)}`;
    item.type = kind;
    item.name = `${ownerName || 'Profile'} · ${kind}`;
    item.file = `${item.uid}.yaml`;
    item.updated = Math.floor(stamp / 1000);
    item.option = '{}';
    ProfileStore.writeContent(item.uid, ProfileStore.companionTemplate(kind));
    return item;
  }

  /** 补齐一个订阅缺少的伴生配置；返回是否改动（调用方负责 save） */
  private static ensureCompanions(item: ProfileItem): boolean {
    if (item.type !== 'local' && item.type !== 'remote') {
      return false;
    }
    const option = ProfileStore.parseOption(item);
    let changed = false;
    for (let i = 0; i < COMPANION_KINDS.length; i++) {
      const kind = COMPANION_KINDS[i];
      const uid = option[kind];
      if (typeof uid === 'string' && (uid as string).length > 0 &&
        ProfileStore.find(uid as string) !== null) {
        continue;
      }
      const companion = ProfileStore.newCompanion(kind, item.name);
      ProfileStore.items.push(companion);
      option[kind] = companion.uid;
      changed = true;
    }
    if (changed) {
      item.option = JSON.stringify(option);
    }
    return changed;
  }

  /** 全局覆写配置（订阅页底部那张 Merge 卡片；uid 固定为 Merge） */
  private static ensureGlobalMerge(): boolean {
    if (ProfileStore.find(GLOBAL_MERGE_UID) !== null) {
      return false;
    }
    const item = new ProfileItem();
    item.uid = GLOBAL_MERGE_UID;
    item.type = 'merge';
    item.name = 'Merge';
    item.file = `${GLOBAL_MERGE_UID}.yaml`;
    item.updated = Math.floor(Date.now() / 1000);
    item.option = '{}';
    ProfileStore.writeContent(GLOBAL_MERGE_UID, TPL_MERGE);
    ProfileStore.items.push(item);
    return true;
  }

  /**
   * 当前生效的「配置增强」原文，交给 Go 桥套用（见 bridge/enhance）。
   *
   * 为什么不在 ArkTS 里合并：这里没有 YAML 解析器，文本拼接会撞重复键
   * （`mapping key already defined` → 内核起不来）；Go 桥本来就链了 yaml.v3。
   */
  static enhanceJson(item: ProfileItem | null): string {
    const out: Record<string, Object | null> = {};
    const globalMerge = ProfileStore.readContent(GLOBAL_MERGE_UID);
    if (globalMerge.trim().length > 0) {
      out['merge_global'] = globalMerge;
    }
    if (item === null) {
      return JSON.stringify(out);
    }
    const option = ProfileStore.parseOption(item);
    for (let i = 0; i < COMPANION_KINDS.length; i++) {
      const kind = COMPANION_KINDS[i];
      const uid = option[kind];
      if (typeof uid !== 'string' || (uid as string).length === 0) {
        continue;
      }
      const content = ProfileStore.readContent(uid as string);
      if (content.trim().length > 0) {
        out[kind] = content;
      }
    }
    return JSON.stringify(out);
  }

  static create(type: string, name: string, desc: string, url: string, content: string): ProfileItem {
    ProfileStore.ensureLoaded();
    const item = new ProfileItem();
    item.uid = `p${Date.now()}${Math.floor(Math.random() * 1000)}`;
    item.type = type;
    item.name = name;
    item.desc = desc;
    item.url = url;
    item.file = `${item.uid}.yaml`;
    item.updated = Math.floor(Date.now() / 1000);
    ProfileStore.items.push(item);
    if (content.length > 0) {
      ProfileStore.writeContent(item.uid, content);
    }
    if (ProfileStore.currentId.length === 0) {
      ProfileStore.currentId = item.uid;
    }
    ProfileStore.ensureCompanions(item);
    ProfileStore.save();
    return item;
  }

  static remove(uid: string): boolean {
    ProfileStore.ensureLoaded();
    let index = -1;
    for (let i = 0; i < ProfileStore.items.length; i++) {
      if (ProfileStore.items[i].uid === uid) {
        index = i;
        break;
      }
    }
    if (index < 0) {
      return false;
    }
    const removed = ProfileStore.items[index];
    const option = ProfileStore.parseOption(removed);
    ProfileStore.items.splice(index, 1);
    FsUtil.remove(ProfileStore.filePath(uid));
    // 伴生配置跟着删，避免 verge/profiles 里越攒越多的孤儿文件
    for (let i = 0; i < COMPANION_KINDS.length; i++) {
      const companionUid = option[COMPANION_KINDS[i]];
      if (typeof companionUid === 'string' && (companionUid as string).length > 0) {
        ProfileStore.remove(companionUid as string);
      }
    }
    if (ProfileStore.currentId === uid) {
      // 只挑订阅本体当兜底，别把伴生配置（type=merge/rules/...）选成当前配置
      let next = '';
      for (let i = 0; i < ProfileStore.items.length; i++) {
        const t = ProfileStore.items[i].type;
        if (t === 'local' || t === 'remote') {
          next = ProfileStore.items[i].uid;
          break;
        }
      }
      ProfileStore.currentId = next;
    }
    ProfileStore.save();
    return true;
  }

  static reorder(activeId: string, overId: string): void {
    ProfileStore.ensureLoaded();
    let from = -1;
    let to = -1;
    for (let i = 0; i < ProfileStore.items.length; i++) {
      if (ProfileStore.items[i].uid === activeId) {
        from = i;
      }
      if (ProfileStore.items[i].uid === overId) {
        to = i;
      }
    }
    if (from < 0 || to < 0 || from === to) {
      return;
    }
    const moved = ProfileStore.items.splice(from, 1)[0];
    ProfileStore.items.splice(to, 0, moved);
    ProfileStore.save();
  }

  /** 订阅下载：返回空串=成功，否则为错误信息 */
  static async download(item: ProfileItem,
    override: Record<string, Object | null> | null = null): Promise<string> {
    if (item.url.length === 0) {
      return 'profile has no url';
    }
    const option = ProfileStore.parseOption(item);
    // 更新时的临时 option（with_proxy/self_proxy 等）只对本次下载生效，不落盘。
    if (override !== null) {
      const overrideKeys = Object.keys(override);
      for (let i = 0; i < overrideKeys.length; i++) {
        const value = override[overrideKeys[i]];
        if (value !== undefined) {
          option[overrideKeys[i]] = value;
        }
      }
    }
    const headers: Record<string, string> = {};
    // 上游语义：订阅可以自定义 UA / 超时 / 「使用代理下载」；原先三者全被忽略，
    // 需要私有 UA 或必须走代理才能拉的订阅永远失败。
    const userAgent = option['user_agent'];
    headers['User-Agent'] = (typeof userAgent === 'string' && (userAgent as string).length > 0)
      ? userAgent as string : 'clash-verge/v2.6.0';
    let timeoutMs = 20000;
    const timeoutSeconds = option['timeout_seconds'];
    if (typeof timeoutSeconds === 'number' && (timeoutSeconds as number) > 0) {
      timeoutMs = (timeoutSeconds as number) * 1000;
    }
    const useProxy = option['with_proxy'] === true || option['self_proxy'] === true;
    const proxyPort = useProxy ? ProfileStore.defaultProxyPort : 0;
    const result = await HttpClient.request(item.url, http.RequestMethod.GET, '', headers, timeoutMs, proxyPort);
    if (result.error.length > 0) {
      return result.error;
    }
    if (result.code !== 200) {
      return `http ${result.code}`;
    }
    if (result.body.trim().length === 0) {
      return 'empty response';
    }
    // safe=true：更新订阅会整份覆盖，用户本地手改（规则/节点）会丢 → 留一份 .bak 可回滚
    ProfileStore.writeContent(item.uid, result.body, true);
    item.updated = Math.floor(Date.now() / 1000);
    ProfileStore.save();
    return '';
  }
}