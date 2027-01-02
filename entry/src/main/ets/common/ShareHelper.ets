import { systemShare, harmonyShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

/** 分享内容描述：无链接时按 PLAIN_TEXT 分享标题+摘要，有链接时按 HYPERLINK 分享 */
export interface SharePayload {
  title: string;
  summary: string;
  url: string;
}

export type SharePayloadProvider = () => SharePayload;
export type ShareFailureNotifier = () => void;

const SUMMARY_MAX_LENGTH: number = 200;
const EMPTY_SHARE_MESSAGE: string = '当前页面暂无可分享内容';

/**
 * P4：系统分享与碰一碰分享助手（Share Kit）
 */
export class ShareHelper {
  /** 拉起系统分享面板（支持碰一碰/隔空传送/系统分享） */
  public static async shareText(
    context: common.UIAbilityContext,
    title: string,
    content: string,
    url?: string
  ): Promise<boolean> {
    try {
      const shareData: systemShare.SharedData = new systemShare.SharedData({
        utd: url ? utd.UniformDataType.HYPERLINK : utd.UniformDataType.PLAIN_TEXT,
        title: title,
        content: url ? url : content,
        description: content
      });
      const controller: systemShare.ShareController = new systemShare.ShareController(shareData);
      await controller.show(context, {
        selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: systemShare.SharePreviewMode.DEFAULT
      });
      return true;
    } catch (err) {
      const be = err as BusinessError;
      return false;
    }
  }

  /** 组装 SharedData：标题+链接→HYPERLINK，仅文本→PLAIN_TEXT；内容全空返回 null */
  public static buildSharedData(payload: SharePayload): systemShare.SharedData | null {
    const title: string = payload.title.trim();
    const rawSummary: string = payload.summary.trim();
    const summary: string = rawSummary.length > SUMMARY_MAX_LENGTH
      ? rawSummary.substring(0, SUMMARY_MAX_LENGTH)
      : rawSummary;
    const url: string = payload.url.trim();
    if (title === '' && summary === '' && url === '') {
      return null;
    }
    if (url !== '') {
      return new systemShare.SharedData({
        utd: utd.UniformDataType.HYPERLINK,
        title: title !== '' ? title : '山东管理学院',
        content: url,
        description: summary !== '' ? summary : title
      });
    }
    const text: string = title !== '' && summary !== '' ? title + '\n' + summary : (title !== '' ? title : summary);
    return new systemShare.SharedData({
      utd: utd.UniformDataType.PLAIN_TEXT,
      title: title !== '' ? title : '山东管理学院',
      content: text,
      description: summary !== '' ? summary : title
    });
  }

  /** 系统分享（标题+摘要/链接）；失败返回 false 由页面提示一次，不自动重试 */
  public static async shareData(context: common.UIAbilityContext, payload: SharePayload): Promise<boolean> {
    try {
      const shareData: systemShare.SharedData | null = ShareHelper.buildSharedData(payload);
      if (shareData === null) {
        return false;
      }
      const controller: systemShare.ShareController = new systemShare.ShareController(shareData);
      await controller.show(context, {
        selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: systemShare.SharePreviewMode.DEFAULT
      });
      return true;
    } catch (err) {
      const be = err as BusinessError;
      return false;
    }
  }
}

/**
 * R5 碰一碰/隔空传送主动分享会话：页面可见时 register、不可见/销毁时 unregister。
 * 仅当系统能力 Collaboration.HarmonyShare 可用才注册；回调内同步取当前页内容并在 3 秒内 share。
 */
export class HarmonyShareSession {
  private provider: SharePayloadProvider | null = null;
  private onFailure: ShareFailureNotifier | null = null;
  private knockRegistered: boolean = false;
  private gestureRegistered: boolean = false;
  private failureNotified: boolean = false;

  private readonly knockHandler: (target: harmonyShare.SharableTarget) => void =
    (target: harmonyShare.SharableTarget): void => {
      this.dispatchShare(target, false);
    };

  private readonly gestureHandler: (target: harmonyShare.SharableTarget) => void =
    (target: harmonyShare.SharableTarget): void => {
      this.dispatchShare(target, true);
    };

  public static isSupported(): boolean {
    return typeof canIUse === 'function' && canIUse('SystemCapability.Collaboration.HarmonyShare');
  }

  /** 注册 knockShare/gesturesShare 监听；已注册时仅更新内容提供者（重复生命周期幂等） */
  public register(provider: SharePayloadProvider, onFailure?: ShareFailureNotifier): boolean {
    this.provider = provider;
    this.onFailure = onFailure ?? null;
    if (this.knockRegistered || this.gestureRegistered) {
      return true;
    }
    if (!HarmonyShareSession.isSupported()) {
      return false;
    }
    this.failureNotified = false;
    this.knockRegistered = this.tryRegisterKnock();
    this.gestureRegistered = this.tryRegisterGesture();
    return this.knockRegistered || this.gestureRegistered;
  }

  private tryRegisterKnock(): boolean {
    try {
      harmonyShare.on('knockShare', this.knockHandler);
      return true;
    } catch (err) {
      const be = err as BusinessError;
      return false;
    }
  }

  private tryRegisterGesture(): boolean {
    try {
      harmonyShare.on('gesturesShare', this.gestureHandler);
      return true;
    } catch (err) {
      const be = err as BusinessError;
      return false;
    }
  }

  /** 页面隐藏/销毁时注销监听，避免后台误触发 */
  public unregister(): void {
    if (this.knockRegistered) {
      try {
        harmonyShare.off('knockShare', this.knockHandler);
      } catch (err) {
        const be = err as BusinessError;
      }
      this.knockRegistered = false;
    }
    if (this.gestureRegistered) {
      try {
        harmonyShare.off('gesturesShare', this.gestureHandler);
      } catch (err) {
        const be = err as BusinessError;
      }
      this.gestureRegistered = false;
    }
    this.provider = null;
    this.onFailure = null;
    this.failureNotified = false;
  }

  private dispatchShare(target: harmonyShare.SharableTarget, isGesture: boolean): void {
    let data: systemShare.SharedData | null = null;
    try {
      const payload: SharePayload | null = this.provider !== null ? this.provider() : null;
      data = payload !== null ? ShareHelper.buildSharedData(payload) : null;
    } catch (err) {
      const be = err as BusinessError;
      this.notifyFailureOnce();
      return;
    }
    if (data === null) {
      this.rejectNoContent(target, isGesture);
      return;
    }
    try {
      target.share(data).catch((err: BusinessError) => {
        this.notifyFailureOnce();
      });
    } catch (err) {
      const be = err as BusinessError;
      this.notifyFailureOnce();
    }
  }

  /** 空内容：碰一碰优先 clarifyNonShare（API 22+）引导，手势/不可用回退 reject(NO_CONTENT_ERROR) */
  private rejectNoContent(target: harmonyShare.SharableTarget, isGesture: boolean): void {
    if (!isGesture && typeof target.clarifyNonShare === 'function') {
      try {
        target.clarifyNonShare({ message: EMPTY_SHARE_MESSAGE }).catch((err: BusinessError) => {
          this.rejectEmpty(target);
        });
        return;
      } catch (err) {
        const be = err as BusinessError;
      }
    }
    this.rejectEmpty(target);
  }

  private rejectEmpty(target: harmonyShare.SharableTarget): void {
    try {
      target.reject(harmonyShare.SharableErrorCode.NO_CONTENT_ERROR).catch((err: BusinessError) => {
        this.notifyFailureOnce();
      });
    } catch (err) {
      const be = err as BusinessError;
      this.notifyFailureOnce();
    }
  }

  /** 分享失败仅提示一次，不重试 */
  private notifyFailureOnce(): void {
    if (this.failureNotified) {
      return;
    }
    this.failureNotified = true;
    if (this.onFailure !== null) {
      this.onFailure();
    }
  }
}
