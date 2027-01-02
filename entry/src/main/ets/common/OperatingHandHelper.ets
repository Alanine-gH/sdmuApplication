import { motion } from '@kit.MultimodalAwarenessKit';
import { Callback, BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

export const OPERATING_HAND_UNKNOWN: number = 0;
export const OPERATING_HAND_LEFT: number = 1;
export const OPERATING_HAND_RIGHT: number = 2;
export const OPERATING_HAND_DEBOUNCE_MS: number = 300;

const OPERATING_HAND_LOG_TAG: string = 'OperatingHandHelper';

export interface OperatingActionAlignment {
  alignLeft: boolean;
  leftMarginVp: number;
  rightMarginVp: number;
  statusLabel: string;
}

/**
 * 端侧交互手识别助手（@kit.MultimodalAwarenessKit motion.OperatingHandStatus，API 15+）
 * - SDK 枚举：OperatingHandStatus.UNKNOWN_STATUS=0 / LEFT_HAND_OPERATED=1 / RIGHT_HAND_OPERATED=2
 * - 权限：ohos.permission.ACTIVITY_MOTION（15-19）或 ACTIVITY_MOTION / DETECT_GESTURE（20+），
 *   本应用已声明 DETECT_GESTURE，无需新增权限
 * - 与握持手识别（holdingHandStatus）分开：使用独立 AppStorage key 'operatingHandStatus'
 * - 页面级订阅：仅在试点页可见期间 on('operatingHandChanged')，隐藏/销毁即 off
 * - 300ms 防抖：只把稳定后的结果写入 AppStorage，避免操作手瞬时变化引起按钮抖动
 * - 仅 xs/sm 非双栏手机形态且左操作手时左停靠，其余保持右侧；按压/提交中冻结在当前位置不迁移
 */
export class OperatingHandHelper {
  public static readonly STORAGE_KEY_OPERATING_HAND: string = 'operatingHandStatus';
  private static isSubscribed: boolean = false;
  private static listener: Callback<motion.OperatingHandStatus> | null = null;
  private static debounceTimerId: number = -1;

  /** 纯函数：归一化交互手状态（未知/异常值统一为 UNKNOWN_STATUS） */
  public static normalizeOperatingHandStatus(raw: number): number {
    if (raw === OPERATING_HAND_LEFT || raw === OPERATING_HAND_RIGHT || raw === OPERATING_HAND_UNKNOWN) {
      return raw;
    }
    return OPERATING_HAND_UNKNOWN;
  }

  /** 纯函数：交互手状态中文描述（仅内部状态/单测使用，不在 UI 露出） */
  public static getOperatingHandLabel(status: number): string {
    const norm: number = OperatingHandHelper.normalizeOperatingHandStatus(status);
    if (norm === OPERATING_HAND_LEFT) {
      return '左手操作';
    }
    if (norm === OPERATING_HAND_RIGHT) {
      return '右手操作';
    }
    return '未知操作手';
  }

  /** 纯函数：是否明确识别为左手操作 */
  public static isLeftHandOperated(status: number): boolean {
    return OperatingHandHelper.normalizeOperatingHandStatus(status) === OPERATING_HAND_LEFT;
  }

  /**
   * 纯函数：底部主操作按钮是否应左停靠
   * 仅 xs/sm 非双栏且 LEFT_HAND_OPERATED 时左停靠；RIGHT/UNKNOWN/宽屏/分栏保持右侧
   */
  public static shouldAlignActionLeft(
    operatingStatus: number,
    breakpoint: string,
    isSplitTwoPane: boolean = false
  ): boolean {
    if (isSplitTwoPane) {
      return false;
    }
    const bp: string = (breakpoint || 'sm').trim().toLowerCase();
    if (bp !== 'xs' && bp !== 'sm') {
      return false;
    }
    return OperatingHandHelper.isLeftHandOperated(operatingStatus);
  }

  /**
   * 纯函数：解析当前应展示的停靠方向（按压/提交等交互中冻结在 currentAlignLeft，不迁移目标）
   */
  public static resolveActionAlignLeft(
    operatingStatus: number,
    breakpoint: string,
    isSplitTwoPane: boolean = false,
    isInteracting: boolean = false,
    currentAlignLeft: boolean = false
  ): boolean {
    if (isInteracting) {
      return currentAlignLeft;
    }
    return OperatingHandHelper.shouldAlignActionLeft(operatingStatus, breakpoint, isSplitTwoPane);
  }

  /**
   * 纯函数：计算底部主操作按钮的左右边距与对齐
   * 原始右边距为 0 时（如传阅宽按钮贴右边缘），左停靠左边距 = avoidLeft，右边距 = 原始右值 + avoidRight
   */
  public static computeActionHandAlignment(
    operatingStatus: number,
    breakpoint: string,
    originalRightMarginVp: number = 0,
    avoidLeftVp: number = 0,
    avoidRightVp: number = 0,
    isSplitTwoPane: boolean = false,
    isInteracting: boolean = false,
    currentAlignLeft: boolean = false
  ): OperatingActionAlignment {
    const safeBaseRight: number =
      Number.isFinite(originalRightMarginVp) && originalRightMarginVp > 0 ? originalRightMarginVp : 0;
    const safeAvoidLeft: number = Number.isFinite(avoidLeftVp) && avoidLeftVp > 0 ? avoidLeftVp : 0;
    const safeAvoidRight: number = Number.isFinite(avoidRightVp) && avoidRightVp > 0 ? avoidRightVp : 0;
    const alignLeft: boolean = OperatingHandHelper.resolveActionAlignLeft(
      operatingStatus,
      breakpoint,
      isSplitTwoPane,
      isInteracting,
      currentAlignLeft
    );
    return {
      alignLeft: alignLeft,
      leftMarginVp: safeBaseRight + safeAvoidLeft,
      rightMarginVp: safeBaseRight + safeAvoidRight,
      statusLabel: OperatingHandHelper.getOperatingHandLabel(operatingStatus)
    };
  }

  private static writeStableStatus(status: number): void {
    try {
      AppStorage.setOrCreate<number>(OperatingHandHelper.STORAGE_KEY_OPERATING_HAND, status);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.debug(0x0000, OPERATING_HAND_LOG_TAG, 'write status skipped code=%{public}d', err.code);
    }
  }

  private static clearPendingStatus(): void {
    if (OperatingHandHelper.debounceTimerId >= 0) {
      clearTimeout(OperatingHandHelper.debounceTimerId);
      OperatingHandHelper.debounceTimerId = -1;
    }
  }

  private static scheduleStableStatus(raw: number): void {
    const norm: number = OperatingHandHelper.normalizeOperatingHandStatus(raw);
    OperatingHandHelper.clearPendingStatus();
    OperatingHandHelper.debounceTimerId = setTimeout(() => {
      OperatingHandHelper.debounceTimerId = -1;
      OperatingHandHelper.writeStableStatus(norm);
    }, OPERATING_HAND_DEBOUNCE_MS);
  }

  /**
   * 页面级订阅：先复位为 UNKNOWN（默认右侧），能力不支持/异常时降级返回 false 且不影响布局
   */
  public static subscribeOperatingHandChanged(): boolean {
    OperatingHandHelper.clearPendingStatus();
    OperatingHandHelper.writeStableStatus(OPERATING_HAND_UNKNOWN);
    if (OperatingHandHelper.isSubscribed) {
      return true;
    }
    try {
      if (typeof canIUse === 'function' && !canIUse('SystemCapability.MultimodalAwareness.Motion')) {
        return false;
      }
      const cb: Callback<motion.OperatingHandStatus> = (status: motion.OperatingHandStatus): void => {
        OperatingHandHelper.scheduleStableStatus(Number(status));
      };
      motion.on('operatingHandChanged', cb);
      OperatingHandHelper.listener = cb;
      OperatingHandHelper.isSubscribed = true;
      return true;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.warn(0x0000, OPERATING_HAND_LOG_TAG, 'subscribe operatingHandChanged failed code=%{public}d', err.code);
      OperatingHandHelper.listener = null;
      OperatingHandHelper.isSubscribed = false;
      return false;
    }
  }

  /**
   * 取消订阅并清除未落盘的防抖定时器，状态复位为 UNKNOWN（右侧默认）
   */
  public static unsubscribeOperatingHandChanged(): void {
    OperatingHandHelper.clearPendingStatus();
    if (OperatingHandHelper.isSubscribed) {
      try {
        if (OperatingHandHelper.listener !== null) {
          motion.off('operatingHandChanged', OperatingHandHelper.listener);
        } else {
          motion.off('operatingHandChanged');
        }
      } catch (error) {
        const err: BusinessError = error as BusinessError;
        hilog.warn(0x0000, OPERATING_HAND_LOG_TAG, 'unsubscribe operatingHandChanged failed code=%{public}d', err.code);
      } finally {
        OperatingHandHelper.listener = null;
        OperatingHandHelper.isSubscribed = false;
      }
    }
    OperatingHandHelper.writeStableStatus(OPERATING_HAND_UNKNOWN);
  }
}
