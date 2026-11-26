import { AppCtx } from '../common/AppCtx';
import { FsUtil } from '../common/FsUtil';
import { Log } from '../common/Logger';
import { VergeConfig } from '../config/VergeConfig';
import { BackupService } from './BackupService';

/**
 * 自动备份（对应上游 `src-tauri/src/core/auto_backup.rs`）。
 *
 * 配置项（设置 → 自动备份）：
 *   enable_auto_backup_schedule  定时备份开关
 *   auto_backup_interval_hours   间隔小时数
 *   auto_backup_on_change        配置变更后也备份（防抖）
 *
 * 之前这三个键只有默认值、没有任何调度（默认 `auto_backup_on_change=true` 却一次都不备份），
 * 2026-11-26 审计发现后补上：一个 60s 定时器，按"到点"和"有变更且已防抖"两个条件触发。
 */
export class BackupScheduler {
  private static timer: number = -1;
  private static verge: VergeConfig | null = null;
  private static busy: boolean = false;
  private static lastChangeAt: number = 0;
  /** 变更触发的备份最多每 15 分钟一次，避免频繁写 zip */
  private static readonly CHANGE_DEBOUNCE_MS: number = 15 * 60 * 1000;

  private static statePath(): string {
    return AppCtx.path('verge/backup-state.json');
  }

  private static readState(): Record<string, Object | null> {
    const raw = FsUtil.readText(BackupScheduler.statePath());
    if (raw.length === 0) {
      return {};
    }
    try {
      return JSON.parse(raw) as Record<string, Object | null>;
    } catch (e) {
      return {};
    }
  }

  private static writeState(lastAt: number, lastReason: string): void {
    const state: Record<string, Object | null> = {};
    state['lastAt'] = lastAt;
    state['lastReason'] = lastReason;
    FsUtil.writeTextSafely(BackupScheduler.statePath(), JSON.stringify(state));
  }

  static start(verge: VergeConfig): void {
    BackupScheduler.verge = verge;
    if (BackupScheduler.timer >= 0) {
      return;
    }
    BackupScheduler.timer = setInterval(() => {
      BackupScheduler.tick().catch((e: Object) => {
        Log.w('Backup', `auto backup tick failed: ${Log.err(e)}`);
      });
    }, 60000);
    Log.i('Backup', 'auto backup scheduler started (60s tick)');
  }

  static stop(): void {
    if (BackupScheduler.timer >= 0) {
      clearInterval(BackupScheduler.timer);
      BackupScheduler.timer = -1;
    }
  }

  /** 任意"会改变配置"的操作都调一下；真正是否备份由 tick 判断（防抖 + 开关） */
  static noteChange(): void {
    BackupScheduler.lastChangeAt = Date.now();
  }

  private static async tick(): Promise<void> {
    const cfg = BackupScheduler.verge;
    if (cfg === null || BackupScheduler.busy) {
      return;
    }
    const now = Date.now();
    const state = BackupScheduler.readState();
    const rawLast = state['lastAt'];
    const lastAt = typeof rawLast === 'number' ? rawLast as number : 0;

    // 1) 定时备份
    if (cfg.getBool('enable_auto_backup_schedule', false)) {
      const hours = cfg.getNumber('auto_backup_interval_hours', 24);
      const intervalMs = Math.max(1, hours) * 3600 * 1000;
      if (now - lastAt >= intervalMs) {
        await BackupScheduler.run('schedule', now);
        return;
      }
    }

    // 2) 变更备份（防抖：变更后至少等 15 分钟，且距离上次备份也够久）
    if (cfg.getBool('auto_backup_on_change', true) &&
      BackupScheduler.lastChangeAt > lastAt &&
      now - BackupScheduler.lastChangeAt >= BackupScheduler.CHANGE_DEBOUNCE_MS) {
      await BackupScheduler.run('change', now);
    }
  }

  private static async run(reason: string, now: number): Promise<void> {
    BackupScheduler.busy = true;
    try {
      const filename = await BackupService.create();
      BackupScheduler.writeState(now, reason);
      BackupScheduler.lastChangeAt = 0;
      Log.i('Backup', `auto backup (${reason}) -> ${filename}`);
    } catch (e) {
      Log.w('Backup', `auto backup (${reason}) failed: ${Log.err(e as Object)}`);
    } finally {
      BackupScheduler.busy = false;
    }
  }
}