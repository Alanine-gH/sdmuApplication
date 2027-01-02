import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { LoginSession } from '../network/LoginSession';
import { SsoLoginApi } from '../network/SsoLoginApi';
import { BizJsonResult } from '../network/ApiService';
import { SsoLoginModel, SsoLoginParams } from '../model/SsoLoginModel';
import { PreferencesUtil } from '../data/PreferencesUtil';
import { Constants } from '../data/Constants';
import { UserInfo } from '../model/UserModel';

/**
 * SSO 登录页 — 1:1 翻译脱壳源码：
 *   MobileCampusSSOActivity.java（78 行，launch/view）
 *     y(Intent) → L2(intent) → new module.b.h.c().b(this, intent, new a())
 *     a.a(i, str)：显示不可取消 SSODialog（标题 login_fail/内容 str/按钮 sso_btn），
 *       点击按钮 C0378a.a() → BaseApplication.logout(context, "", true)
 *   布局 activity_mobile_campus_sso.xml：全屏 ImageView @mipmap/mobile_campus_launch（无点击事件）。
 *   SSODialog：login_dialog_sso.xml + baseapp/c/a/b/a/a.java（SSODialog，宽 93%，不可取消）。
 *   流程 MobileCampusSSOPImpl.b → MobileCampusSSOUtil.a → MobileCampusCommonSSOHandlerImpl.a
 *     → MobileCampusCommonSSOImpl（参数/登录态判定/提交登录）→ SSOModel POST /open/appsso/login。
 *   Manifest：exported，VIEW + DEFAULT + BROWSABLE，sdgy://mobile.campus.sso。
 *
 * HAP 接线约定（路由已注册 pages/SsoLoginPage；EntryAbility/module.json5 接线属于范围外）：
 *   - router.pushUrl({ url: 'pages/SsoLoginPage', params: { userId, appId, token, signature } })
 *     或 params: { uri: 'sdgy://mobile.campus.sso?userId=..&appId=..&token=..&signature=..' }
 *   - 直接路由参数等价于 Android Intent extras；uri 等价于 Intent.getData()（数据存在时 query 优先）。
 */
const SSO_DIALOG_TITLE: string = '登录失败';
const SSO_DIALOG_BUTTON: string = '知道了';
/** MobileCampusSSOPImpl$a.a / MobileCampusSSOPImpl$b.f：失败统一改写文案（源码原文含"登陆"） */
const SSO_FAIL_IDENTITY: string = '身份信息校验失败，无法正常登陆';
/** MobileCampusSSOPImpl$b.a（onCancelled）：超时/取消文案 */
const SSO_FAIL_TIMEOUT: string = '服务器连接超时，请稍后再试';
/** NetUtils.f：1000 登录失效由共享 HttpClient.bizRequest 统一清会话并跳登录页 */
const SESSION_EXPIRED_CODE: number = 1000;

@Entry
@Component
struct SsoLoginPage {
  @State dialogVisible: boolean = false;
  @State dialogMessage: string = '';
  private alive: boolean = true;
  private submitting: boolean = false;
  private loggingOut: boolean = false;

  aboutToAppear(): void {
    this.alive = true;
    this.beginFlow();
  }

  aboutToDisappear(): void {
    // 源码 onDestroy：SSODialog 显示中则 dismiss；页面销毁后不再更新弹窗/路由
    this.alive = false;
  }

  /** 源码 Activity.y(Intent) → L2 → MobileCampusSSOPImpl.b */
  private async beginFlow(): Promise<void> {
    try {
      const params: SsoLoginParams | null = this.readParams();
      if (params === null || !params.hasRequiredFields()) {
        // module.b.i.a：参数校验失败 → MobileCampusSSOPImpl$a 改写为统一身份校验失败文案
        this.showFailure(SSO_FAIL_IDENTITY);
        return;
      }
      // APK CurrentConstant.c() 读取已持久化当前用户；HAP 先恢复会话（UC/aesKey/sessionKey/用户字段）
      await LoginSession.restoreSession();
      if (!this.alive) {
        return;
      }
      // MobileCampusCommonSSOImpl.b()：session_key 非空 = 已登录
      const loggedIn: boolean = LoginSession.sessionKey !== '';
      if (loggedIn && params.userId === LoginSession.userId) {
        this.handleSameUserLoggedIn();
        return;
      }
      await this.submitLogin(params);
    } catch (error) {
      const be = error as BusinessError;
      SsoLoginApi.log('beginFlow exception code=' + be.code);
      this.showFailure(SSO_FAIL_IDENTITY);
    }
  }

  /** 读取路由参数：存在非空 uri/data 时按 Intent.getData() 语义仅取 query，否则取四字段 extras */
  private readParams(): SsoLoginParams | null {
    const raw: Object | undefined = router.getParams() as Object | undefined;
    if (raw === undefined || raw === null || typeof raw !== 'object') {
      return null;
    }
    const rec: Record<string, Object> = raw as Record<string, Object>;
    const uri: string = SsoLoginModel.pickUri(rec);
    if (uri !== '') {
      return SsoLoginModel.parseUri(uri);
    }
    return SsoLoginModel.parseExtras(rec);
  }

  /**
   * 源码 module.b.i.a.a 已登录同用户分支（d&&b&&e / !d&&b&&e）：
   *   栈内已有其他页面（getActivitiesNum()>1）→ finish() + movecurtasktofrontactivity → HAP router.back()
   *   仅当前页 → g2(e.a.r=/launch/logined) → HAP LoginedLaunchPage（后续由它进 Index）
   */
  private handleSameUserLoggedIn(): void {
    try {
      if (this.hasPreviousPage()) {
        router.back();
      } else {
        router.replaceUrl({ url: 'pages/LoginedLaunchPage', params: { 'jpushExtra': '' } });
      }
    } catch (error) {
      const be = error as BusinessError;
      SsoLoginApi.log('sameUser route fail code=' + be.code);
      this.showFailure(SSO_FAIL_IDENTITY);
    }
  }

  private hasPreviousPage(): boolean {
    try {
      const count: number = Number(router.getLength());
      return !Number.isNaN(count) && count > 1;
    } catch (error) {
      const be = error as BusinessError;
      SsoLoginApi.log('getLength fail code=' + be.code);
      return false;
    }
  }

  /** 源码 MobileCampusCommonSSOImpl.a(cVar) → SSOModel.v0 POST /open/appsso/login */
  private async submitLogin(params: SsoLoginParams): Promise<void> {
    if (this.submitting) {
      return;
    }
    this.submitting = true;
    try {
      const result: BizJsonResult = await SsoLoginApi.loginBySso(params);
      SsoLoginApi.log('loginBySso code=' + result.code);
      if (!this.alive) {
        return;
      }
      if (result.code === SESSION_EXPIRED_CODE) {
        // NetUtils.f 1000：共享层已清会话+跳登录页，不再叠加 SSODialog
        return;
      }
      if (result.code === 0) {
        await this.onLoginSuccess(result.data);
        return;
      }
      this.showFailure(this.failureMessage(result));
    } catch (error) {
      const be = error as BusinessError;
      SsoLoginApi.log('loginBySso exception code=' + be.code);
      if (this.alive) {
        this.showFailure(SSO_FAIL_IDENTITY);
      }
    } finally {
      this.submitting = false;
    }
  }

  /** MobileCampusSSOPImpl$b.f onFailed → 身份校验失败；$b.a onCancelled → 服务器连接超时 */
  private failureMessage(result: BizJsonResult): string {
    if (result.code === -1 && result.message.indexOf('网络请求失败') === 0) {
      return SSO_FAIL_TIMEOUT;
    }
    return SSO_FAIL_IDENTITY;
  }

  /**
   * 源码 MobileCampusSSOPImpl$b.g 成功回调：
   *   d.a.f(new UserEntity()) 清当前用户 → d.a.f(userEntity) 写入响应实体
   *   → finishAllActivities() → g2(e.a.r=/launch/logined)。
   * HAP 等价：清会话 → parseUserEntity 写入新用户并持久化 → 同步登录态 Preferences（同 LoginPage）
   *   → 清栈后进入 LoginedLaunchPage（其 1.5s 后 replaceUrl Index，Index 读 KEY_IS_LOGIN）。
   */
  private async onLoginSuccess(data: Object): Promise<void> {
    if (!this.isUserEntityPayload(data)) {
      // netutil.c.h：Gson 解析 data 为空/非对象 → onSuccess 解析失败 → 身份校验失败
      this.showFailure(SSO_FAIL_IDENTITY);
      return;
    }
    try {
      await LoginSession.clearSession();
      const user: UserInfo = LoginSession.parseUserEntity(JSON.stringify(data));
      await LoginSession.persistSession();
      await this.syncLoginPrefs(user);
      if (!this.alive) {
        return;
      }
      this.dialogVisible = false;
      router.clear();
      router.replaceUrl({ url: 'pages/LoginedLaunchPage', params: { 'jpushExtra': '' } });
    } catch (error) {
      const be = error as BusinessError;
      SsoLoginApi.log('applyUser fail code=' + be.code);
      this.showFailure(SSO_FAIL_IDENTITY);
    }
  }

  private isUserEntityPayload(data: Object): boolean {
    return data !== null && data !== undefined && typeof data === 'object' && !Array.isArray(data);
  }

  /** 与 LoginPage.doLogin 相同落盘键：保证 Index 启动判定与个人资料真数据源一致 */
  private async syncLoginPrefs(user: UserInfo): Promise<void> {
    await PreferencesUtil.putBoolean(Constants.KEY_IS_LOGIN, true);
    await PreferencesUtil.putString(Constants.KEY_USER_ID, user.userId);
    await PreferencesUtil.putString(Constants.KEY_USER_NAME, user.name);
    await PreferencesUtil.putString(Constants.KEY_USER_DEPARTMENT, user.college);
    await PreferencesUtil.putString(Constants.KEY_USER_MAJOR, user.major);
    await PreferencesUtil.putString(Constants.KEY_USER_CLASS, user.className);
    await PreferencesUtil.putString(Constants.KEY_USER_GRADE, user.grade);
    await PreferencesUtil.putString(Constants.KEY_USER_PHONE, user.phone);
    await PreferencesUtil.putString(Constants.KEY_USER_TYPE, LoginSession.userType === '' ? '1' : LoginSession.userType);
    await PreferencesUtil.putString(Constants.KEY_TOKEN, user.token);
  }

  private showFailure(message: string): void {
    if (!this.alive) {
      return;
    }
    this.dialogMessage = message;
    this.dialogVisible = true;
  }

  /**
   * SSODialog「知道了」→ Activity$a$C0378a.a() → BaseApplication.logout(context, "", true)
   * → YBGLogout.b：重置 UserEntity + 清缓存 + finishAllActivities → e.a.u=/launch/newlogin。
   * HAP 等价：清 LoginSession 与 KEY_IS_LOGIN（保留设备协商产物，重登免协商）→ 清栈 → LoginPage。
   */
  private async onKnowLogout(): Promise<void> {
    if (this.loggingOut) {
      return;
    }
    this.loggingOut = true;
    this.dialogVisible = false;
    try {
      await LoginSession.clearSession();
      await PreferencesUtil.putBoolean(Constants.KEY_IS_LOGIN, false);
      router.clear();
      router.replaceUrl({ url: 'pages/LoginPage' });
    } catch (error) {
      const be = error as BusinessError;
      SsoLoginApi.log('logout fail code=' + be.code);
      this.loggingOut = false;
    }
  }

  /** 源码 SSODialog.setCancelable(false)：弹窗显示期间消费返回键 */
  onBackPress(): boolean {
    return this.dialogVisible;
  }

  /** login_dialog_sso.xml：标题 17sp common_color_7 / 内容 15sp common_color_1 / 按钮 17sp 白字蓝底圆角 2vp */
  @Builder
  ssoDialog() {
    Column() {
      Text(SSO_DIALOG_TITLE)
        .fontSize(17)
        .fontColor($r('app.color.common_color_7'))
        .margin({ top: 20 })

      Text(this.dialogMessage)
        .fontSize(15)
        .fontColor($r('app.color.common_color_1'))
        .textAlign(TextAlign.Center)
        .padding({ left: 10, right: 10 })
        .margin({ top: 20 })

      Text(SSO_DIALOG_BUTTON)
        .fontSize(17)
        .fontColor($r('app.color.ybg_white'))
        .textAlign(TextAlign.Center)
        .width('100%')
        .padding({ top: 10, bottom: 10 })
        .backgroundColor($r('app.color.auto_link_text_color'))
        .borderRadius(2)
        .margin({ top: 20 })
        .onClick(() => {
          this.onKnowLogout();
        })
    }
    .width('93%')
    .padding({ left: 20, right: 20, bottom: 20 })
    .backgroundColor($r('app.color.ybg_white'))
    .alignItems(HorizontalAlign.Center)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // activity_mobile_campus_sso.xml：RelativeLayout match_parent > ImageView(launch_iv_launch_cover)
      Image($r('app.media.mobile_campus_launch'))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
        .draggable(false)
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      // SSODialog（BaseDialog 背景变暗 + 居中，宽 93%，内容自适应高度）
      if (this.dialogVisible) {
        Column() {
          this.ssoDialog()
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor('#99000000')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.white'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
