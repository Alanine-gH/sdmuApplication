import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window, UIContext, uiObserver } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { PreferencesUtil } from '../data/PreferencesUtil';
import { LoginSession } from '../network/LoginSession';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { PrivacyWindowHelper } from '../common/PrivacyWindowHelper';
import {
  PerformanceSchedulerHelper,
  FAST_SCENE_APP_LAUNCH,
  FAST_DURATION_SHORT
} from '../common/PerformanceSchedulerHelper';
import { HoldingHandHelper } from '../common/HoldingHandHelper';

const DOMAIN = 0x0000;
/** 与 module.json5 中 EntryAbility 的 viewData/browsable skill 保持一致 */
const SSO_URI_PREFIX = 'sdgy://mobile.campus.sso';
const PENDING_SSO_URI_KEY = 'pendingSsoUri';
/** [v3.6.0 复核整改] APK 隐式 action（manifest sdgy_location_sign_in）→ HAP 页面；
 *  与 Index/AppSearch YYID_ROUTES 的 location_sign_in 同口径，保证签到页真实可达 */
const ACTION_ROUTE_MAP: Map<string, string> = new Map([
  ['sdgy_location_sign_in', 'pages/SchoolLocationPage'],
  ['sdgy_newProjectReimbursement', 'pages/ReimburseProgramListV2Page']
]);

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | null = null;
  private mainUIContext: UIContext | null = null;
  private contentLoaded: boolean = false;
  private windowSizeCb: ((size: window.Size) => void) | null = null;
  private avoidAreaCb: ((options: window.AvoidAreaOptions) => void) | null = null;
  private keyboardHeightCb: ((heightPx: number) => void) | null = null;
  private layoutBreakpointCb: ((info: uiObserver.WindowSizeLayoutBreakpointInfo) => void) | null = null;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
    PerformanceSchedulerHelper.reportSceneBegin(FAST_SCENE_APP_LAUNCH, FAST_DURATION_SHORT);
    // 注入UIAbility上下文供会话持久化使用
    LoginSession.uiContext = this.context;
    this.handleWidgetWant(want);
    this.handleSsoWantColdStart(want);
    this.handleActionWant(want, false);
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    this.handleWidgetWant(want);
    const ssoUri: string = this.extractSsoUri(want);
    if (ssoUri !== '') {
      this.handleSsoWantHotStart(ssoUri);
    }
    this.handleActionWant(want, true);
  }

  /**
   * APK 隐式 action 入口（sdgy_*）：冷启动写入 pendingWidgetPage（Index 就绪后 pushUrl）；
   * 热启动内容已加载时直接 pushUrl。action 不在映射表则忽略（不影响默认启动）。
   */
  private handleActionWant(want: Want, hotStart: boolean): void {
    const action: string | undefined = want.action;
    if (typeof action !== 'string' || action === '') {
      return;
    }
    const route: string | undefined = ACTION_ROUTE_MAP.get(action);
    if (route === undefined || route === '') {
      return;
    }
    if (hotStart && this.contentLoaded && this.mainUIContext !== null) {
      this.mainUIContext.getRouter().pushUrl({ url: route }).catch((error: BusinessError) => {
        hilog.error(DOMAIN, 'testTag', 'action route failed: %{public}s', error.message);
      });
      return;
    }
    AppStorage.setOrCreate<string>('pendingWidgetPage', route);
    AppStorage.setOrCreate<string>('pendingWidgetYyid', '');
    AppStorage.setOrCreate<string>('pendingWidgetTitle', '');
  }

  /** 提取 sdgy://mobile.campus.sso 深链；scheme/host 不匹配或仅有前缀粘连时返回空串 */
  private extractSsoUri(want: Want): string {
    const raw: string | undefined = want.uri;
    if (typeof raw !== 'string') {
      return '';
    }
    const uri: string = raw.trim();
    if (!uri.startsWith(SSO_URI_PREFIX)) {
      return '';
    }
    const rest: string = uri.substring(SSO_URI_PREFIX.length);
    if (rest !== '' && rest.charAt(0) !== '?' && rest.charAt(0) !== '/' && rest.charAt(0) !== '#') {
      return '';
    }
    return uri;
  }

  /** 冷启动：暂存深链，由 CampusFirstPage 在登录态分流前优先 replaceUrl 到 SsoLoginPage */
  private handleSsoWantColdStart(want: Want): void {
    const ssoUri: string = this.extractSsoUri(want);
    if (ssoUri !== '') {
      AppStorage.setOrCreate<string>(PENDING_SSO_URI_KEY, ssoUri);
    }
  }

  /**
   * 热启动：内容已就绪时直接 push SsoLoginPage（params: { uri }）；未就绪则写入待处理键，
   * 由 CampusFirstPage 启动分流消费。SDK UIAbility 无 onWant 生命周期，统一在 onNewWant 处理。
   */
  private handleSsoWantHotStart(uri: string): void {
    if (!this.contentLoaded || this.mainUIContext === null) {
      AppStorage.setOrCreate<string>(PENDING_SSO_URI_KEY, uri);
      return;
    }
    AppStorage.setOrCreate<string>(PENDING_SSO_URI_KEY, '');
    this.mainUIContext.getRouter().pushUrl({
      url: 'pages/SsoLoginPage',
      params: { uri: uri }
    }).catch((error: BusinessError) => {
      hilog.error(DOMAIN, 'testTag', 'SSO deep link route failed: %{public}s', error.message);
    });
  }

  /** 接收桌面服务卡片 postCardAction 路由参数 */
  private handleWidgetWant(want: Want): void {
    if (!want.parameters) {
      return;
    }
    const targetPage = want.parameters['targetPage'];
    if (typeof targetPage === 'string' && targetPage !== '') {
      AppStorage.setOrCreate<string>('pendingWidgetPage', targetPage);
      const yyid = want.parameters['yyid'];
      const title = want.parameters['title'];
      AppStorage.setOrCreate<string>('pendingWidgetYyid', typeof yyid === 'string' ? yyid : '');
      AppStorage.setOrCreate<string>('pendingWidgetTitle', typeof title === 'string' ? title : '');
    }
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  private registerWindowListeners(win: window.Window): void {
    this.mainWindow = win;
    PrivacyWindowHelper.attachMainWindow(win);

    try {
      const rect = win.getWindowProperties().windowRect;
      BreakpointSystem.updateFromPx(rect.width, rect.height, this.mainUIContext ?? undefined);
      BreakpointSystem.updateAvoidAreas(win, this.mainUIContext ?? undefined);
      BreakpointSystem.registerFoldListener();
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Initial window metrics failed: %{public}s', JSON.stringify(err));
    }

    if (this.windowSizeCb === null) {
      this.windowSizeCb = (size: window.Size): void => {
        BreakpointSystem.updateFromPx(size.width, size.height, this.mainUIContext ?? undefined);
        if (this.mainWindow !== null) {
          BreakpointSystem.updateAvoidAreas(this.mainWindow, this.mainUIContext ?? undefined);
        }
      };
      try {
        win.on('windowSizeChange', this.windowSizeCb);
      } catch {
        this.windowSizeCb = null;
      }
    }

    if (this.avoidAreaCb === null) {
      this.avoidAreaCb = (_options: window.AvoidAreaOptions): void => {
        if (this.mainWindow !== null) {
          BreakpointSystem.updateAvoidAreas(this.mainWindow, this.mainUIContext ?? undefined);
        }
      };
      try {
        win.on('avoidAreaChange', this.avoidAreaCb);
      } catch {
        this.avoidAreaCb = null;
      }
    }

    if (this.keyboardHeightCb === null) {
      this.keyboardHeightCb = (heightPx: number): void => {
        BreakpointSystem.updateKeyboardHeightPx(heightPx, this.mainUIContext ?? undefined);
      };
      try {
        win.on('keyboardHeightChange', this.keyboardHeightCb);
      } catch {
        this.keyboardHeightCb = null;
      }
    }
  }

  private registerLayoutBreakpointObserver(win: window.Window): void {
    try {
      const uiCtx: UIContext = win.getUIContext();
      this.mainUIContext = uiCtx;
      const rect = win.getWindowProperties().windowRect;
      BreakpointSystem.updateFromPx(rect.width, rect.height, uiCtx);
      BreakpointSystem.updateAvoidAreas(win, uiCtx);

      if (this.layoutBreakpointCb === null) {
        this.layoutBreakpointCb = (info: uiObserver.WindowSizeLayoutBreakpointInfo): void => {
          BreakpointSystem.updateFromLayoutBreakpoint(info.widthBreakpoint, info.heightBreakpoint);
        };
        uiCtx.getUIObserver().on('windowSizeLayoutBreakpointChange', this.layoutBreakpointCb);
      }
    } catch (err) {
      hilog.info(DOMAIN, 'testTag', 'registerLayoutBreakpointObserver fallback: %{public}s', JSON.stringify(err));
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');

    PreferencesUtil.init(this.context)
      .then(() => {
        PrivacyWindowHelper.isEnabled(this.context);
      })
      .catch((error: BusinessError) => {
        hilog.error(DOMAIN, 'testTag', 'Preferences init failed: %{public}s', JSON.stringify(error));
      });

    // [tablet-adapt] 注册窗口尺寸/避让区/键盘/折叠态监听
    windowStage.getMainWindow((err: BusinessError, win: window.Window) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'getMainWindow failed: %{public}s', JSON.stringify(err));
        return;
      }
      this.registerWindowListeners(win);
    });

    // [W22 launch-chain] APK 启动链：LAUNCHER=DispatchActivity（SchoolEntity 初始化 + 清缓存）
    //   → CampusFirstActivity（登录态分流：已登录 → LoginedLaunchActivity；未登录 →
    //   CommonLaunchActivity）→ LoginPage / MainActivity(Index)。
    // HAP 等价：PreferencesUtil.init 承载 Dispatch 初始化，首页载入 CampusFirstPage
    // （DispatchActivity→CampusFirstActivity 链首），分流与跳转链在启动链三页内完成。
    windowStage.loadContent('pages/CampusFirstPage', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      this.contentLoaded = true;
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
      PerformanceSchedulerHelper.reportSceneEnd(FAST_SCENE_APP_LAUNCH, FAST_DURATION_SHORT);
      HoldingHandHelper.subscribeHoldingHandChanged();
      if (this.mainWindow !== null) {
        this.registerLayoutBreakpointObserver(this.mainWindow);
      } else {
        try {
          const syncWin: window.Window = windowStage.getMainWindowSync();
          this.registerWindowListeners(syncWin);
          this.registerLayoutBreakpointObserver(syncWin);
        } catch {
          // 忽略获取主窗异常
        }
      }
    });

    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
  }

  onWindowStageDestroy(): void {
    // Main window is destroyed, release UI related resources
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
    this.contentLoaded = false;
    if (this.mainWindow !== null) {
      try {
        if (this.windowSizeCb !== null) {
          this.mainWindow.off('windowSizeChange', this.windowSizeCb);
        }
        if (this.avoidAreaCb !== null) {
          this.mainWindow.off('avoidAreaChange', this.avoidAreaCb);
        }
        if (this.keyboardHeightCb !== null) {
          this.mainWindow.off('keyboardHeightChange', this.keyboardHeightCb);
        }
      } catch {
        // 忽略窗口已销毁时注销异常
      }
    }
    if (this.mainUIContext !== null && this.layoutBreakpointCb !== null) {
      try {
        this.mainUIContext.getUIObserver().off('windowSizeLayoutBreakpointChange', this.layoutBreakpointCb);
      } catch {
        // 忽略 UIContext 销毁异常
      }
    }
    this.windowSizeCb = null;
    this.avoidAreaCb = null;
    this.keyboardHeightCb = null;
    this.layoutBreakpointCb = null;
    this.mainUIContext = null;
    this.mainWindow = null;
    BreakpointSystem.unregisterFoldListener();
    HoldingHandHelper.unsubscribeHoldingHandChanged();
    PrivacyWindowHelper.detachMainWindow();
  }

  onForeground(): void {
    // Ability has brought to foreground
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    // Ability has back to background
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }
}
