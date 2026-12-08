import { common, contextConstant, StartOptions, Want } from '@kit.AbilityKit';
import { BusinessError, emitter } from '@kit.BasicServicesKit';
import { statusBarManager } from '@kit.DeskTopExtensionKit';
import { image } from '@kit.ImageKit';
import { fileIo as fs } from '@kit.CoreFileKit';

import { AppCtx } from '../common/AppCtx';
import { BUNDLE_NAME } from '../common/Constants';
import { AppBridge } from '../bridge/AppBridge';
import { Log } from '../common/Logger';

const MENU_PAGE_PREFIX: string = 'cv_tray_page:';

/**
 * 系统托盘（HarmonyOS PC / 2in1）。
 *
 * 依据：`@hms.pcService.statusBarManager`（`@kit.DeskTopExtensionKit`）
 *   addToStatusBar(context, StatusBarItem)
 *   on('statusBarIconClick' | 'rightMenuClick', Callback<emitter.EventData>)
 * 实机踩坑（来自 Remielle 验证过的实现，勿回退）：
 *   1. notifyOnly = true 时 abilityName 仍必须是合法名字，空串会弹"未知打开方式"
 *   2. 系统菜单自带"退出"，不要自己再加一个同名的
 */
export class TrayIcon {
  private static instance: TrayIcon | null = null;
  private added: boolean = false;
  private ctx: common.UIAbilityContext | null = null;
  private iconClick: ((data: emitter.EventData) => void) | null = null;
  private menuClick: ((data: emitter.EventData) => void) | null = null;
  private showHandler: (() => void) | null = null;
  private bgHeld: boolean = false;
  private trayEvent: string = 'main_window';
  /** 当前 TUN 状态（重装托盘/重新解析图标时要用） */
  private tunState: boolean = false;
  /**
   * 串行化 + 合并图标刷新。
   *
   * `refresh()` 内部要异步解码两张 PNG，连续切换 TUN 时多次调用会并发，
   * 先发起的可能后完成，最终把旧状态刷回去（「关了 TUN 图标还是紫的」）。
   * 这里只保留「最新想要的状态」，循环刷到不再变化为止。
   */
  private desiredTun: boolean | null = null;
  private refreshing: boolean = false;

  static get(): TrayIcon {
    if (TrayIcon.instance === null) {
      TrayIcon.instance = new TrayIcon();
    }
    return TrayIcon.instance;
  }

  isInstalled(): boolean {
    return this.added;
  }

  async install(ctx: common.UIAbilityContext): Promise<boolean> {
    if (this.added) {
      return true;
    }
    this.ctx = ctx;
    try {
      const icons = await this.resolveIcons(this.tunState);
      this.trayEvent = this.readTrayEvent();
      const showMenu = this.trayEvent === 'tray_menu';
      const quick: statusBarManager.QuickOperation = {
        title: 'Clash Verge',
        height: showMenu ? 880 : 1,
        // tray_menu：左键由 StatusBarViewExtensionAbility 弹自定义面板；
        // 其余模式：空串 = 点击交给 statusBarIconClick 事件处理。
        abilityName: showMenu ? 'TrayStatusBarAbility' : '',
        moduleName: 'entry',
      };
      const item: statusBarManager.StatusBarItem = {
        icons: icons,
        quickOperation: quick,
        statusBarGroupMenu: TrayIcon.buildMenu(),
        hoverTips: 'Clash Verge',
      };
      // 先注册监听再 add：部分版本要求监听在菜单生效前就存在。
      this.registerEvents();
      statusBarManager.addToStatusBar(ctx, item);
      this.added = true;
      try {
        // add 后再 update 一次，确保 notifyOnly 菜单项的事件通道被激活。
        statusBarManager.updateStatusBarMenu(ctx, TrayIcon.buildMenu());
      } catch (e) {
        Log.w('Tray', `update menu failed: ${Log.err(e as Object)}`);
      }
      Log.i('Tray', 'installed');
      // 托盘图标挂上后，必须在图标之后拉起「贴住托盘」的后台 Ability，
      // 否则 hideAbility() 会因不具备 NEW_PROCESS_ATTACH_TO_STATUS_BAR_ITEM 条件而失败。
      setTimeout((): void => {
        this.holdStatusBar();
      }, 300);
      return true;
    } catch (e) {
      const err = e as BusinessError;
      Log.w('Tray', `install failed code=${err.code} msg=${err.message}`);
      return false;
    }
  }

  private static buildMenu(): statusBarManager.StatusBarGroupMenu[] {
    // 右键只放主界面左侧导航的页面，顺序与 navigationItems 完全一致：
    // 首页 / 代理 / 订阅 / 连接 / 规则 / 日志 / 测试 / 设置。
    const pages: statusBarManager.StatusBarMenuItem[] = [
      TrayIcon.pageItem('首页', '/'),
      TrayIcon.pageItem('代理', '/proxies'),
      TrayIcon.pageItem('订阅', '/profile'),
      TrayIcon.pageItem('连接', '/connections'),
      TrayIcon.pageItem('规则', '/rules'),
      TrayIcon.pageItem('日志', '/logs'),
      TrayIcon.pageItem('测试', '/unlock'),
      TrayIcon.pageItem('设置', '/settings'),
    ];
    const groups: statusBarManager.StatusBarGroupMenu[] = [pages];
    return groups;
  }

  private static pageItem(title: string, path: string): statusBarManager.StatusBarMenuItem {
    const code = `${MENU_PAGE_PREFIX}${path}`;
    const item: statusBarManager.StatusBarMenuItem = {
      title: title,
      menuCode: code,
      menuAction: {
        abilityName: 'EntryAbility',
        moduleName: 'entry',
        notifyOnly: true,
        menuCode: code,
      },
    };
    return item;
  }

  private readTrayEvent(): string {
    const ctx = this.ctx;
    if (ctx === null) {
      return 'main_window';
    }
    try {
      const raw = ctx.filesDir + '/verge/verge.json';
      const content = fs.readTextSync(raw);
      const data = JSON.parse(content) as Record<string, Object | null>;
      const value = data['tray_event'];
      if (typeof value === 'string' && value.length > 0) {
        return value as string;
      }
    } catch (e) {
      Log.w('Tray', `read tray_event failed: ${Log.err(e as Object)}`);
    }
    return 'main_window';
  }

  /** 设置页改了 tray_event 后重新注册状态栏图标（quickOperation 不能原地更新） */
  applyTrayEvent(event: string): void {
    if (event === this.trayEvent) {
      return;
    }
    this.trayEvent = event;
    const ctx = this.ctx;
    if (!this.added || ctx === null) {
      return;
    }
    try {
      statusBarManager.removeFromStatusBar(ctx);
    } catch (e) {
      Log.w('Tray', `remove for tray_event failed: ${Log.err(e as Object)}`);
    }
    this.added = false;
    this.install(ctx).catch((e: Object) => {
      Log.w('Tray', `reinstall for tray_event failed: ${Log.err(e)}`);
    });
    Log.i('Tray', `tray_event applied: ${event}`);
  }

  /**
   * 按 TUN 状态刷新托盘图标。
   *
   * 规则（主人 2026-12-01 定）：
   *   - 不开启 TUN：用「常规托盘图标」（`common_tray_icon`，用户没设置就用包内默认白/黑图）；
   *   - 开启 TUN：用「TUN 模式托盘图标」（`tun_tray_icon`），没设置则退回常规图标。
   * 自定义图是单张 PNG/ICO，同时作为 white/black 两套（系统按壁纸深浅二选一，
   * 用户自己的图通常本身就是适配深浅的彩色图）。
   */
  async refresh(tunOn: boolean): Promise<void> {
    this.tunState = tunOn;
    this.desiredTun = tunOn;
    if (this.refreshing) {
      Log.i('Tray', `icon refresh queued tun=${tunOn}`);
      return;
    }
    this.refreshing = true;
    try {
      while (this.desiredTun !== null) {
        const target: boolean = this.desiredTun;
        this.desiredTun = null;
        await this.applyIcon(target);
      }
    } finally {
      this.refreshing = false;
    }
  }

  /** 真正更新一次状态栏图标；`1010710003 调用过于频繁` 时退避重试 */
  private async applyIcon(tunOn: boolean): Promise<void> {
    const ctx = this.ctx;
    if (!this.added || ctx === null) {
      return;
    }
    try {
      const icons = await this.resolveIcons(tunOn);
      for (let attempt = 0; attempt < 3; attempt++) {
        try {
          statusBarManager.updateStatusBarIcon(ctx, icons);
          Log.i('Tray', `icon refreshed tun=${tunOn}`);
          return;
        } catch (inner) {
          const err = inner as BusinessError;
          if (err.code === 1010710003 && attempt < 2) {
            Log.w('Tray', `icon refresh throttled, retry ${attempt + 1} in 300ms`);
            await new Promise<void>((resolve: () => void) => {
              setTimeout(() => {
                resolve();
              }, 300);
            });
            continue;
          }
          throw inner as Error;
        }
      }
    } catch (e) {
      Log.w('Tray', `refresh icon failed: ${Log.err(e as Object)}`);
    }
  }

  /** 解析当前应使用的图标：自定义图优先，否则用包内默认 white/black */
  private async resolveIcons(tunOn: boolean): Promise<statusBarManager.StatusBarIcon> {
    const custom = tunOn ? this.findCustomIcon('tun') : null;
    const fallbackCommon = custom === null ? this.findCustomIcon('common') : null;
    const chosen = custom !== null ? custom : fallbackCommon;
    if (chosen !== null) {
      const pixel = await this.loadFileIcon(chosen);
      const customIcons: statusBarManager.StatusBarIcon = { white: pixel, black: pixel };
      return customIcons;
    }
    // TUN 开启且用户没设 TUN 自定义图：用内置的**品牌色渐变填充 logo**（主人 2026-12-01 定的样式）。
    // 渐变方向：上 #F080C2（粉）→ 下 #9882FA（紫），取品牌紫粉色调；
    // 预渲染成一张 PNG，白/黑两个槽位共用（彩色图不随壁纸深浅反色）。
    // TUN 关闭时仍用原来的默认白/黑图（保持原状）。
    if (tunOn) {
      try {
        const tunWhite = await this.loadIcon('icons/tray_tun_gradient.png');
        const tunBlack = await this.loadIcon('icons/tray_tun_gradient.png');
        const tunIcons: statusBarManager.StatusBarIcon = { white: tunWhite, black: tunBlack };
        return tunIcons;
      } catch (e) {
        Log.w('Tray', `load builtin tun icon failed: ${Log.err(e as Object)}`);
      }
    }
    // TUN 关闭：保持原来的默认白/黑 logo 图（主人 2026-12-01 确认）
    const white = await this.loadIcon('icons/tray_white.png');
    const black = await this.loadIcon('icons/tray_black.png');
    const icons: statusBarManager.StatusBarIcon = { white: white, black: black };
    return icons;
  }

  /**
   * 找用户自选图：`<filesDir>/icons/<name>-<时间戳>.<ext>`（上游约定）。
   * 兼容旧版落在 `verge/icons/<name>_<时间戳>.<ext>` 的文件。取最新一份。
   */
  private findCustomIcon(name: string): string | null {
    const enabled = this.readVergeBool(name === 'tun' ? 'tun_tray_icon' : 'common_tray_icon');
    if (!enabled) {
      return null;
    }
    const dirs: string[] = [`${AppCtx.filesDir}/icons`, `${AppCtx.filesDir}/verge/icons`];
    let best = '';
    for (let d = 0; d < dirs.length; d++) {
      const dir = dirs[d];
      let names: string[] = [];
      try {
        names = fs.listFileSync(dir);
      } catch (e) {
        continue;
      }
      for (let i = 0; i < names.length; i++) {
        const file = names[i];
        if (file === 'cache') {
          continue;
        }
        const isNewStyle = file.indexOf(`${name}-`) === 0;
        const isLegacy = file.indexOf(`${name}_`) === 0;
        if (!isNewStyle && !isLegacy) {
          continue;
        }
        const dot = file.lastIndexOf('.');
        if (dot < 0) {
          continue;
        }
        const ext = file.substring(dot + 1).toLowerCase();
        if (['png', 'ico', 'jpg', 'jpeg', 'webp', 'bmp', 'svg'].indexOf(ext) < 0) {
          continue;
        }
        if (file > best) {
          best = file;
        }
      }
    }
    if (best.length === 0) {
      return null;
    }
    // 找到后按目录优先级回拼绝对路径（两个目录不重名，重新扫一次确认）
    const candidates: string[] = [`${AppCtx.filesDir}/icons/${best}`, `${AppCtx.filesDir}/verge/icons/${best}`];
    for (let i = 0; i < candidates.length; i++) {
      if (fs.accessSync(candidates[i])) {
        return candidates[i];
      }
    }
    return null;
  }

  private readVergeBool(key: string): boolean {
    try {
      const raw = fs.readTextSync(`${AppCtx.filesDir}/verge/verge.json`);
      const data = JSON.parse(raw) as Record<string, Object | null>;
      return data[key] === true;
    } catch (e) {
      return false;
    }
  }

  private async loadFileIcon(path: string): Promise<image.PixelMap> {
    const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    try {
      const stat = fs.statSync(path);
      const buffer = new ArrayBuffer(stat.size);
      fs.readSync(file.fd, buffer);
      const source = image.createImageSource(buffer);
      const options: image.DecodingOptions = {
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888,
        editable: false,
      };
      const pixelMap = await source.createPixelMap(options);
      source.release();
      return pixelMap;
    } finally {
      fs.closeSync(file);
    }
  }

  private async loadIcon(rawPath: string): Promise<image.PixelMap> {
    const ctx = this.ctx;
    if (ctx === null) {
      throw new Error('tray context not ready');
    }
    const bytes: Uint8Array = ctx.resourceManager.getRawFileContentSync(rawPath);
    const source = image.createImageSource(bytes.buffer as ArrayBuffer);
    const options: image.DecodingOptions = {
      desiredPixelFormat: image.PixelMapFormat.RGBA_8888,
      editable: false,
    };
    const pixelMap = await source.createPixelMap(options);
    source.release();
    return pixelMap;
  }

  /** 点「关闭」时由 EntryAbility 注册；托盘左键/“显示主界面”统一走这里唤回 */
  setShowHandler(handler: (() => void) | null): void {
    this.showHandler = handler;
  }

  /**
   * 把本进程贴到托盘图标上（官方 PC 托盘后台保活做法）。
   * hideAbility() 的 SDK 前置就是应用已挂到状态栏/后台 Ability 已 attach。
   */
  private holdStatusBar(): void {
    if (this.bgHeld || this.ctx === null) {
      return;
    }
    const want: Want = {
      bundleName: BUNDLE_NAME,
      moduleName: 'entry',
      abilityName: 'BackGroundAbility',
    };
    const options: StartOptions = {
      processMode: contextConstant.ProcessMode.NEW_PROCESS_ATTACH_TO_STATUS_BAR_ITEM,
      startupVisibility: contextConstant.StartupVisibility.STARTUP_HIDE,
    };
    this.ctx.startAbility(want, options).then(() => {
      this.bgHeld = true;
      Log.i('Tray', 'background ability attached to status bar');
    }).catch((e: Object) => {
      Log.w('Tray', `hold background ability failed: ${Log.err(e)}`);
    });
  }

  private registerEvents(): void {
    // 重新注册（applyTrayEvent）时先摘掉旧回调，避免一次点击触发多次
    if (this.iconClick !== null) {
      statusBarManager.off('statusBarIconClick', this.iconClick);
      this.iconClick = null;
    }
    if (this.menuClick !== null) {
      statusBarManager.off('rightMenuClick', this.menuClick);
      this.menuClick = null;
    }
    const onIcon: (data: emitter.EventData) => void = (data: emitter.EventData): void => {
      Log.i('Tray', `icon clicked tray_event=${this.trayEvent}`);
      if (this.trayEvent === 'tray_menu') {
        // 系统会打开 StatusBarViewExtensionAbility，不需要额外动作
        return;
      }
      if (this.trayEvent === 'tun_mode') {
        AppBridge.toggleTunFromTray();
        return;
      }
      if (this.trayEvent === 'disable') {
        return;
      }
      this.showMain();
    };
    const onMenu: (data: emitter.EventData) => void = (data: emitter.EventData): void => {
      let code = '';
      const payload = data.data;
      try {
        if (typeof payload === 'string') {
          const parsed = JSON.parse(payload as string) as Record<string, Object>;
          const raw = parsed['menuCode'] ?? parsed['code'];
          code = typeof raw === 'string' ? raw as string : '';
        } else if (payload !== undefined && payload !== null) {
          const map = payload as Record<string, Object>;
          const raw = map['menuCode'] ?? map['code'];
          code = typeof raw === 'string' ? raw as string : '';
        }
      } catch (e) {
        Log.w('Tray', `menu payload parse failed: ${Log.err(e as Object)}`);
      }
      Log.i('Tray', `rightMenuClick code=${code} raw=${JSON.stringify(payload)}`);
      if (code.indexOf(MENU_PAGE_PREFIX) === 0) {
        const path = code.substring(MENU_PAGE_PREFIX.length);
        this.showMain();
        // 等窗口从 hideAbility 恢复后再导航；隐藏时 WebView 仍在，但延后更稳
        setTimeout((): void => {
          AppBridge.navigateTray(path);
        }, 300);
      }
    };
    this.iconClick = onIcon;
    this.menuClick = onMenu;
    try {
      statusBarManager.on('statusBarIconClick', onIcon);
      statusBarManager.on('rightMenuClick', onMenu);
    } catch (e) {
      Log.w('Tray', `register events failed: ${Log.err(e as Object)}`);
    }
  }

  private showMain(): void {
    const ctx = this.ctx;
    if (ctx === null) {
      return;
    }
    if (this.showHandler !== null) {
      this.showHandler();
      return;
    }
    const want: Want = {
      bundleName: BUNDLE_NAME,
      abilityName: 'EntryAbility',
    };
    ctx.startAbility(want).catch((e: Object) => {
      Log.w('Tray', `startAbility failed: ${Log.err(e)}`);
    });
  }


  remove(): void {
    try {
      if (this.iconClick !== null) {
        statusBarManager.off('statusBarIconClick', this.iconClick);
        this.iconClick = null;
      }
      if (this.menuClick !== null) {
        statusBarManager.off('rightMenuClick', this.menuClick);
        this.menuClick = null;
      }
    } catch (e) {
      Log.w('Tray', `off events failed: ${Log.err(e as Object)}`);
    }
    if (this.ctx !== null && this.added) {
      try {
        statusBarManager.removeFromStatusBar(this.ctx);
      } catch (e) {
        Log.w('Tray', `remove failed: ${Log.err(e as Object)}`);
      }
    }
    this.added = false;
  }
}
