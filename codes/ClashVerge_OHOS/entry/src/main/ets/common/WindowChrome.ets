import { window } from '@kit.ArkUI';

import { FsUtil } from './FsUtil';
import { Log } from './Logger';

/**
 * 窗口标题栏模式（对应前端设置「优先使用系统标题栏」）。
 *
 * 两种模式（主人 2026-12-01 定的语义）：
 *   关闭（默认，现状）= 隐藏原生标题栏，但保留系统三键（右上角）；页面 header 右侧
 *                      留 150px 避让，见 `webapp/src/ohos/shim.ts` 的 `installTitlebarAvoidance`。
 *   打开              = 显示系统原生标题栏，不再避让。
 *
 * 数据源：`verge.json` 的 `prefer_system_titlebar`（默认 false）。
 * 这里只在启动时**读**它（EntryAbility 早于 AppBridge/VergeConfig），
 * 写盘由 `AppBridge.patch_verge_config` 走 VergeConfig，避免两个写入方互相覆盖。
 */
export class WindowChrome {
  static readonly KEY: string = 'prefer_system_titlebar';

  private static main: window.Window | null = null;
  private static preferSystem: boolean = false;
  /** 系统默认标题栏高度（首次 attach 时读取，切换回系统标题栏时还原） */
  private static defaultDecorHeight: number = 0;

  /** onWindowStageCreate 的 loadContent 回调里调用（该 API 必须在 loadContent 之后才生效） */
  static attach(main: window.Window, filesDir: string): void {
    WindowChrome.main = main;
    WindowChrome.preferSystem = WindowChrome.readPreference(filesDir);
    // 先记下系统默认标题栏高度：沉浸式会把 DecorHeight 改成 67vp，
    // 之后切回「系统标题栏」必须还原默认值，否则会留着一个偏高的标题栏（主人反馈“太宽”）。
    try {
      const height = main.getWindowDecorHeight();
      if (height > 0) {
        WindowChrome.defaultDecorHeight = height;
      }
    } catch (e) {
      Log.w('WindowChrome', `read default decor height failed: ${Log.err(e as Object)}`);
    }
    Log.i('WindowChrome', `default decor height=${WindowChrome.defaultDecorHeight}`);
    WindowChrome.apply();
  }

  /** 设置页改开关时调用（AppBridge.patch_verge_config 转发；落盘由 VergeConfig 负责） */
  static setPreferSystem(value: boolean): void {
    WindowChrome.preferSystem = value;
    WindowChrome.apply();
  }

  static isPreferSystem(): boolean {
    return WindowChrome.preferSystem;
  }

  /** 把前端 header 的避让样式切到当前模式（页面就绪/模式切换时调用） */
  static pushToPage(runJs: (script: string) => void): void {
    const immersive = WindowChrome.preferSystem ? '0' : '1';
    runJs(`window.__cgTitlebarMode && window.__cgTitlebarMode('${immersive}');`);
  }

  private static apply(): void {
    const main = WindowChrome.main;
    if (main === null) {
      Log.w('WindowChrome', 'main window not attached yet');
      return;
    }
    try {
      if (WindowChrome.preferSystem) {
        // 显示系统标题栏：装饰可见；三键/悬停标题栏交回系统默认；
        // 高度必须还原系统默认（沉浸式写过 67vp，不还原就是“太宽”）
        main.setWindowDecorVisible(true);
        if (WindowChrome.defaultDecorHeight > 0) {
          main.setWindowDecorHeight(WindowChrome.defaultDecorHeight);
        }
        main.setWindowTitleButtonVisible(true, true, true);
        main.setTitleAndDockHoverShown(true, true);
      } else {
        // 沉浸式（现状）：隐藏标题栏，保留三键，关掉悬停浮出的标题栏
        main.setWindowDecorVisible(false);
        main.setWindowDecorHeight(67);
        main.setWindowTitleButtonVisible(true, true, true);
        main.setTitleAndDockHoverShown(false, true);
      }
      Log.i('WindowChrome', `titlebar mode=${WindowChrome.preferSystem ? 'system' : 'immersive'}`);
    } catch (e) {
      Log.w('WindowChrome', `apply titlebar failed: ${Log.err(e as Object)}`);
    }
  }

  private static readPreference(filesDir: string): boolean {
    const raw = FsUtil.readText(`${filesDir}/verge/verge.json`);
    if (raw.length === 0) {
      return false;
    }
    try {
      const data = JSON.parse(raw) as Record<string, Object | null>;
      return data[WindowChrome.KEY] === true;
    } catch (e) {
      Log.w('WindowChrome', `read verge.json failed: ${Log.err(e as Object)}`);
      return false;
    }
  }
}