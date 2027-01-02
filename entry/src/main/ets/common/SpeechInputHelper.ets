import { speechRecognizer } from '@kit.CoreSpeechKit';
import { abilityAccessCtrl, common, PermissionRequestResult, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

/** 语音输入回调：partial 回填输入框，final 触发既有搜索；不落盘、不打印识别文本 */
export interface SpeechInputCallbacks {
  onListeningChange: (listening: boolean) => void;
  onPartialResult: (text: string) => void;
  onFinalResult: (text: string) => void;
  onError: (message: string) => void;
  onUnavailable: () => void;
}

const SPEECH_SESSION_PREFIX: string = 'sdmu_';
const MAX_AUDIO_DURATION_MS: number = 30000;
const VAD_BEGIN_MS: number = 2000;
const VAD_END_MS: number = 3000;
const ERR_ENGINE_BUSY: number = 1002200002;

/**
 * R4 离线中文语音输入助手（CoreSpeechKit speechRecognizer，在线模式固定 offline=1）。
 * 能力判断 + 引擎创建失败（无离线模型/不支持）时 available=false，由页面隐藏语音按钮回退键盘输入。
 */
export class SpeechInputHelper {
  private engine: speechRecognizer.SpeechRecognitionEngine | null = null;
  private callbacks: SpeechInputCallbacks | null = null;
  private initTask: Promise<boolean> | null = null;
  private sessionId: string = '';
  private active: boolean = false;
  private starting: boolean = false;
  private finishing: boolean = false;
  private released: boolean = false;
  private cancelRequested: boolean = false;
  private finalDelivered: boolean = false;
  private lastText: string = '';
  private available: boolean = false;

  public setCallbacks(callbacks: SpeechInputCallbacks): void {
    this.callbacks = callbacks;
  }

  public isAvailable(): boolean {
    return this.available && this.engine !== null;
  }

  public isBusy(): boolean {
    return this.active || this.starting || this.finishing;
  }

  /** 设备是否具备语音识别系统能力（无则直接降级隐藏按钮） */
  public static isDeviceSupported(): boolean {
    return typeof canIUse === 'function' && canIUse('SystemCapability.AI.SpeechRecognizer');
  }

  /** 懒创建离线引擎；并发调用复用同一任务，创建失败标记不可用 */
  public async init(): Promise<boolean> {
    if (this.engine !== null) {
      this.available = true;
      return true;
    }
    if (this.initTask !== null) {
      return this.initTask;
    }
    this.initTask = this.createEngineTask();
    const ok: boolean = await this.initTask;
    this.initTask = null;
    return ok;
  }

  private async createEngineTask(): Promise<boolean> {
    if (!SpeechInputHelper.isDeviceSupported()) {
      this.available = false;
      return false;
    }
    this.released = false;
    try {
      const params: speechRecognizer.CreateEngineParams = {
        language: 'zh-CN',
        online: 1,
        extraParams: { 'locate': 'CN', 'recognizerMode': 'short' }
      };
      const created: speechRecognizer.SpeechRecognitionEngine = await speechRecognizer.createEngine(params);
      if (this.released) {
        this.shutdownEngine(created);
        this.available = false;
        return false;
      }
      this.engine = created;
      created.setListener(this.buildListener());
      this.available = true;
      return true;
    } catch (err) {
      const be = err as BusinessError;
      this.engine = null;
      this.available = false;
      return false;
    }
  }

  private buildListener(): speechRecognizer.RecognitionListener {
    return {
      onStart: (sessionId: string, eventMessage: string): void => {
        this.handleStart(sessionId);
      },
      onEvent: (sessionId: string, eventCode: number, eventMessage: string): void => {
        // VAD 起止事件仅由系统内部驱动，界面无需额外状态
      },
      onResult: (sessionId: string, result: speechRecognizer.SpeechRecognitionResult): void => {
        this.handleResult(sessionId, result);
      },
      onComplete: (sessionId: string, eventMessage: string): void => {
        this.handleComplete(sessionId);
      },
      onError: (sessionId: string, errorCode: number, errorMessage: string): void => {
        this.handleError(sessionId, errorCode);
      }
    };
  }

  private buildStartParams(sessionId: string): speechRecognizer.StartParams {
    return {
      sessionId: sessionId,
      audioInfo: {
        audioType: 'pcm',
        sampleRate: 16000,
        soundChannel: 1,
        sampleBit: 16
      },
      extraParams: {
        'recognitionMode': 0,
        'maxAudioDuration': MAX_AUDIO_DURATION_MS,
        'vadBegin': VAD_BEGIN_MS,
        'vadEnd': VAD_END_MS
      }
    };
  }

  /** 用户主动触发：防重复 start，先申请 MICROPHONE 运行时权限，再启动识别 */
  public async start(context: common.UIAbilityContext): Promise<void> {
    if (this.isBusy()) {
      return;
    }
    this.starting = true;
    const granted: boolean = await this.ensureMicPermission(context);
    if (!granted) {
      this.starting = false;
      this.emitError('未授予麦克风权限，请使用键盘输入');
      return;
    }
    if (this.released) {
      this.starting = false;
      return;
    }
    const ready: boolean = await this.init();
    const engine: speechRecognizer.SpeechRecognitionEngine | null = this.engine;
    if (!ready || engine === null) {
      this.starting = false;
      if (!this.released) {
        this.emitUnavailable();
      }
      return;
    }
    if (this.released) {
      this.starting = false;
      return;
    }
    this.sessionId = SPEECH_SESSION_PREFIX + Date.now();
    this.cancelRequested = false;
    this.finalDelivered = false;
    this.finishing = false;
    this.lastText = '';
    try {
      engine.startListening(this.buildStartParams(this.sessionId));
      this.active = true;
      this.starting = false;
      this.notifyListening(true);
    } catch (err) {
      const be = err as BusinessError;
      this.resetSession();
      this.emitError(be.code === ERR_ENGINE_BUSY ? '语音识别正忙，请稍后再试' : '语音识别暂不可用，请使用键盘输入');
    }
  }

  private async ensureMicPermission(context: common.UIAbilityContext): Promise<boolean> {
    if (!context) {
      return false;
    }
    try {
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const permissions: Permissions[] = ['ohos.permission.MICROPHONE'];
      const result: PermissionRequestResult = await atManager.requestPermissionsFromUser(context, permissions);
      return result.authResults.length > 0 && result.authResults[0] === 0;
    } catch (err) {
      const be = err as BusinessError;
      return false;
    }
  }

  private handleStart(sessionId: string): void {
    if (sessionId === '' || sessionId !== this.sessionId || this.cancelRequested) {
      return;
    }
    this.starting = false;
    this.active = true;
    this.notifyListening(true);
  }

  private handleResult(sessionId: string, result: speechRecognizer.SpeechRecognitionResult): void {
    if (sessionId === '' || sessionId !== this.sessionId || this.cancelRequested) {
      return;
    }
    const text: string = result.result.trim();
    if (text === '') {
      return;
    }
    this.lastText = text;
    if (result.isFinal) {
      this.finalDelivered = true;
      this.emitFinal(text);
      return;
    }
    this.emitPartial(text);
  }

  private handleComplete(sessionId: string): void {
    if (sessionId === '' || sessionId !== this.sessionId) {
      return;
    }
    const cancelled: boolean = this.cancelRequested;
    const fallback: string = this.lastText;
    const delivered: boolean = this.finalDelivered;
    this.resetSession();
    this.notifyListening(false);
    if (cancelled) {
      return;
    }
    if (!delivered) {
      if (fallback !== '') {
        this.emitFinal(fallback);
      } else {
        this.emitError('未识别到内容，请重试或使用键盘输入');
      }
    }
  }

  private handleError(sessionId: string, errorCode: number): void {
    if (sessionId !== '' && sessionId !== this.sessionId) {
      return;
    }
    this.resetSession();
    this.notifyListening(false);
    if (this.cancelRequested) {
      return;
    }
    if (errorCode === ERR_ENGINE_BUSY) {
      this.emitError('语音识别正忙，请稍后再试');
      return;
    }
    this.emitError('语音识别失败，请重试或使用键盘输入');
  }

  /** 用户再次点击语音按钮：结束收音并等待最终结果 */
  public finish(): void {
    if (!this.active || this.finishing || this.cancelRequested) {
      return;
    }
    this.finishing = true;
    const engine: speechRecognizer.SpeechRecognitionEngine | null = this.engine;
    if (engine === null || this.sessionId === '') {
      this.resetSession();
      this.notifyListening(false);
      return;
    }
    try {
      engine.finish(this.sessionId);
    } catch (err) {
      const be = err as BusinessError;
      this.resetSession();
      this.notifyListening(false);
      this.emitError('结束语音识别失败，请重试或使用键盘输入');
    }
  }

  /** 页面隐藏/退出：取消当前会话并回到空闲态（引擎保留，供下次进入快速复用） */
  public cancel(): void {
    this.cancelRequested = true;
    const wasBusy: boolean = this.isBusy();
    const engine: speechRecognizer.SpeechRecognitionEngine | null = this.engine;
    if (engine !== null && this.sessionId !== '') {
      try {
        engine.cancel(this.sessionId);
      } catch (err) {
        const be = err as BusinessError;
      }
    }
    this.resetSession();
    if (wasBusy) {
      this.notifyListening(false);
    }
  }

  /** 页面销毁/隐藏：取消会话并释放引擎资源 */
  public shutdown(): void {
    this.released = true;
    this.cancel();
    const engine: speechRecognizer.SpeechRecognitionEngine | null = this.engine;
    this.engine = null;
    this.available = false;
    if (engine !== null) {
      this.shutdownEngine(engine);
    }
  }

  private shutdownEngine(engine: speechRecognizer.SpeechRecognitionEngine): void {
    try {
      engine.shutdown();
    } catch (err) {
      const be = err as BusinessError;
    }
  }

  private resetSession(): void {
    this.sessionId = '';
    this.active = false;
    this.starting = false;
    this.finishing = false;
    this.lastText = '';
    this.finalDelivered = false;
  }

  private notifyListening(listening: boolean): void {
    if (this.callbacks !== null) {
      this.callbacks.onListeningChange(listening);
    }
  }

  private emitPartial(text: string): void {
    if (this.callbacks !== null) {
      this.callbacks.onPartialResult(text);
    }
  }

  private emitFinal(text: string): void {
    if (this.callbacks !== null) {
      this.callbacks.onFinalResult(text);
    }
  }

  private emitError(message: string): void {
    if (this.callbacks !== null) {
      this.callbacks.onError(message);
    }
  }

  private emitUnavailable(): void {
    this.available = false;
    if (this.callbacks !== null) {
      this.callbacks.onUnavailable();
    }
  }
}
