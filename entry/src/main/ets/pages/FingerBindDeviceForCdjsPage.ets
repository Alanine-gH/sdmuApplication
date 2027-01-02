import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { FingerCdjsApi } from '../network/FingerCdjsApi';
import { LoginSession } from '../network/LoginSession';
import { PreferencesUtil } from '../data/PreferencesUtil';
import { Constants } from '../data/Constants';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { UserInfo } from '../model/UserModel';
import { ApiResponse } from '../model/ResponseModel';
import {
  CasBindCredentials,
  CasUserEntity,
  FingerCdjsBindModel,
  FingerCdjsLoginResult
} from '../model/FingerCdjsBindModel';

/**
 * CDJS 指纹绑定设备页 — 1:1 复刻 FingerBindDeviceForCdjsActivity（247 行）
 * + mobile_campus_activity_setting_bind_device.xml + baseapp/b/c.java（GetVerifyCodeDialog）
 * + dialog_get_verify_code.xml。独立于通用 FingerBindDevicePage（cam/v1/bindApp），不互相污染。
 *
 * 入口：router.pushUrl({ url: 'pages/FingerBindDeviceForCdjsPage', params: { jsonStr } })
 *   y(Intent) L236-246：仅读 extra "jsonStr"（UserEntity JSON，含 cas_bind_phone/cas_bind_url/
 *   ydxy_cas_appid/ydxy_cas_secret 等字段）；缺失或非法则展示为空（M2 不赋值）。
 *
 * 展示（M2 L168-179）：账号=userId、姓名=userName、性别=sex、部门=department、身份证号=identity、
 *   手机号=cas_bind_phone（注意：非通用版的 mobileNo）、手机唯一码=K2()=Settings.System.ANDROID_ID
 *   → HAP 等价 Constants.DEVICE_ID（与通用绑定页同源，不伪造 Android ID）。
 *   标题 R$string.mobile_campus_my_bind_device="设备绑定"；tvHasQuestion XML gone → 保真省略。
 *
 * 主流程（onClick L218-234 → GetVerifyCodeDialog）：
 *   tvBindDevice → 弹出不可取消的“短信验证”弹窗（宽 80% 屏宽、圆角 16、白底）：
 *     tvPhone=cas_bind_phone；etCode 数字输入；tvGetCode 初始"获取验证码"。
 *     · 点击获取验证码（c.java L160-166：手机号非空才放行）→ c 回调 → f.e1 SendSms
 *       （schoolId=当前学校；GXMD/CDJS 带 codeNum:"6"）→ 成功 toast"发送成功" + d(1) 启动倒计时
 *       （g=60，CountDownTimer((g+1)*1000,1000)：首帧 61s，随后 60s…1s，结束恢复"重新获取"并可点；
 *        失败 toast 服务端 message）。倒计时中无法重复获取。
 *     · 点击验证（L149-158：etCode 非空才放行）→ c 回调 → f.d1 loginBySms
 *       （body=AES(LoginSumbitEntity{userId:"",passw:"",schoolId=当前学校,phoneNum,checkCode,…})）
 *       → 返回带 cas_bind_url/ydxy_cas_appid/ydxy_cas_secret/cas_bind_phone 的 UserEntity。
 *       失败 toast 服务端 message（弹窗保持）；成功 → N2(userEntity)。
 *     · 取消 → 仅关闭弹窗；重新打开时状态重置（对应 new c(...) 新建弹窗）。
 *   N2 L192-201 → f.V0：取 cas_bind_url/ydxy_cas_appid/ydxy_cas_secret/userId（源码读入口 this.u；
 *     入口字段为空时用 loginBySms 新实体补齐，见 FingerCdjsBindModel.resolveCredentials），
 *     POST cas_bind_url：头 {appid, secret=MD5(userId+secret+yyyyMMdd) 大写, userId=Base64(userId)}，
 *     体 {typeId:"1", phoneId=Constants.DEVICE_ID, phoneName=Base64(Constants.DEVICE_MODEL)}。
 *     失败 toast 服务端 message；成功 toast"绑定成功" → 新 UserEntity 落库（LoginSession+Preferences）
 *     → 清栈 finishAllActivities 等价 → /launch/logined → HAP LoginedLaunchPage。
 */
const SESSION_EXPIRED_CODE: number = 1000;
const DIALOG_TEXT_COLOR: string = '#1e2232';
const DIALOG_LINK_COLOR: string = '#1b68b7';
const DIALOG_HINT_COLOR: string = '#a1a5b7';
const DIALOG_INPUT_BG: string = '#f8f8f8';
const DIALOG_MASK_COLOR: string = '#66000000';
const DIALOG_RADIUS: number = 16;
const DIALOG_INNER_RADIUS: number = 8;

@Entry
@Component
struct FingerBindDeviceForCdjsPage {
  /** 源码 u：y(Intent) 从 jsonStr 解析的 UserEntity（M2 展示源 / N2 绑定参数源） */
  private original: CasUserEntity | null = null;
  /** 当前学校（等价 c.c.c.e().getSchoolId()；HAP 以 LoginSession.schoolId 为当前学校） */
  private schoolId: string = '';
  private alive: boolean = true;
  private countdownTimerId: number = -1;

  @State accountText: string = '';
  @State nameText: string = '';
  @State genderText: string = '';
  @State departmentText: string = '';
  @State idCardText: string = '';
  @State phoneText: string = '';
  @State androidIdText: string = '';

  /** 源码 w：GetVerifyCodeDialog 是否展示 */
  @State verifyVisible: boolean = false;
  /** 弹窗 tvPhone：构造弹窗时的 cas_bind_phone */
  @State verifyPhone: string = '';
  /** 弹窗 etCode */
  @State verifyCode: string = '';
  /** 弹窗 tvGetCode 文案与可用态 */
  @State getCodeText: string = FingerCdjsBindModel.SMS_GET_CODE_TEXT;
  @State getCodeEnabled: boolean = true;
  @State sending: boolean = false;
  @State submitting: boolean = false;
  @State binding: boolean = false;
  @StorageProp('currentBreakpoint') currentBreakpoint: string = 'sm';
  @StorageProp('avoidAreaBottomVp') avoidAreaBottomVp: number = 0;

  aboutToAppear(): void {
    this.alive = true;
    // 源码 y(Intent) → f1()/J2()：解析 jsonStr → M2() 填展示行
    this.original = this.readRouteEntity();
    this.schoolId = LoginSession.schoolId !== '' ? LoginSession.schoolId :
      (this.original !== null ? this.original.schoolId : '');
    this.bindDisplay(this.original);
  }

  aboutToDisappear(): void {
    this.alive = false;
    // 源码 GetVerifyCodeDialog.onStop：取消 CountDownTimer
    this.stopCountdown();
  }

  /** 源码 y(Intent)：params.jsonStr → UserEntity */
  private readRouteEntity(): CasUserEntity | null {
    const params: object | undefined = router.getParams() as object | undefined;
    if (params === undefined || params === null) {
      return null;
    }
    const rec: Record<string, Object> = params as Record<string, Object>;
    const raw: Object = rec['jsonStr'];
    if (typeof raw === 'string') {
      return FingerCdjsBindModel.parseEntityJson(raw as string);
    }
    // 兼容入口直接传已解析对象（APK extra 为 JSON 字符串；两者语义等价）
    return FingerCdjsBindModel.parseEntityData(raw);
  }

  /** 源码 M2() L168-179：u 非空才赋值（tvPhone=cas_bind_phone，tvAndroidId=K2()） */
  private bindDisplay(entity: CasUserEntity | null): void {
    if (entity === null) {
      return;
    }
    this.accountText = entity.userId;
    this.nameText = entity.userName;
    this.genderText = entity.sex;
    this.departmentText = entity.department;
    this.idCardText = entity.identity;
    this.phoneText = entity.casBindPhone;
    this.androidIdText = Constants.DEVICE_ID;
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg });
  }

  /** 服务端 message 优先；为空时用本地兜底文案 */
  private messageOr(msg: string, fallback: string): string {
    return msg !== '' ? msg : fallback;
  }

  /** 源码 onClick tvBindDevice L221-226：new c(K1(), u.getCas_bind_phone()) → show() */
  private openVerifyDialog(): void {
    if (this.binding || this.submitting || this.sending) {
      return;
    }
    this.stopCountdown();
    this.verifyCode = '';
    this.getCodeText = FingerCdjsBindModel.SMS_GET_CODE_TEXT;
    this.getCodeEnabled = true;
    this.verifyPhone = this.original !== null ? this.original.casBindPhone : '';
    this.verifyVisible = true;
  }

  /** 源码 onClick tvCancel L141-148 → a(c) → c.dismiss()；下次打开为全新弹窗 */
  private closeVerifyDialog(): void {
    if (this.submitting || this.binding) {
      return;
    }
    this.stopCountdown();
    this.verifyVisible = false;
    this.verifyCode = '';
    this.getCodeText = FingerCdjsBindModel.SMS_GET_CODE_TEXT;
    this.getCodeEnabled = true;
  }

  /** GetVerifyCodeDialog d(1) L125-132 + CountDownTimer b L62-81：首帧 61s → … → 重新获取 */
  private startCountdown(): void {
    this.stopCountdown();
    this.getCodeEnabled = false;
    let remain: number = FingerCdjsBindModel.SMS_COUNTDOWN_FIRST_SECONDS;
    this.getCodeText = remain + 's';
    this.countdownTimerId = setInterval(() => {
      remain--;
      if (remain <= 0) {
        this.stopCountdown();
        this.getCodeText = FingerCdjsBindModel.SMS_GET_AGAIN_TEXT;
        this.getCodeEnabled = true;
        return;
      }
      this.getCodeText = remain + 's';
    }, FingerCdjsBindModel.SMS_COUNTDOWN_TICK_MS);
  }

  private stopCountdown(): void {
    if (this.countdownTimerId !== -1) {
      clearInterval(this.countdownTimerId);
      this.countdownTimerId = -1;
    }
  }

  /** tvGetCode 点击（c.java L160-166 + 回调 b.c → f.e1 SendSms） */
  private async onGetCode(): Promise<void> {
    if (!this.getCodeEnabled || this.sending) {
      return;
    }
    const phone: string = this.verifyPhone;
    if (phone === '') {
      // 源码 TextUtils.isEmpty(tvPhone) → return
      return;
    }
    this.sending = true;
    try {
      const resp: ApiResponse<Object> = await FingerCdjsApi.sendSms(this.schoolId, phone);
      if (!this.alive) {
        return;
      }
      if (resp.code === SESSION_EXPIRED_CODE) {
        return;
      }
      if (resp.code !== 0) {
        // 源码 b.f：m(str2) toast 服务端 message
        this.toast(this.messageOr(resp.message, '验证码发送失败，请重试'));
        return;
      }
      // 源码 b.g L83-87：m("发送成功") + w.d(1) 启动倒计时
      this.toast('发送成功');
      if (this.verifyVisible) {
        this.startCountdown();
      }
    } catch (error) {
      const be = error as BusinessError;
      FingerCdjsApi.log('SendSms exception code=' + be.code);
      if (this.alive) {
        this.toast('网络请求失败，请重试');
      }
    } finally {
      this.sending = false;
    }
  }

  /** tvSubmit 点击（c.java L149-158：etCode 非空 → 回调 b.b → f.d1 loginBySms） */
  private async onSubmitCode(): Promise<void> {
    if (this.submitting || this.binding || this.verifyCode === '') {
      return;
    }
    const original: CasUserEntity | null = this.original;
    if (original === null) {
      this.toast('登录信息缺失，请重新进入');
      return;
    }
    this.submitting = true;
    try {
      const resp: ApiResponse<FingerCdjsLoginResult> = await FingerCdjsApi.loginBySms(
        this.schoolId, original.casBindPhone, this.verifyCode);
      if (!this.alive) {
        return;
      }
      if (resp.code === SESSION_EXPIRED_CODE) {
        return;
      }
      if (resp.code !== 0) {
        // 源码 C0403a.f：m(str2) toast 服务端 message（弹窗保持）
        this.toast(this.messageOr(resp.message, '验证码错误或已过期'));
        return;
      }
      await this.bindAfterLogin(original, resp.data);
    } catch (error) {
      const be = error as BusinessError;
      FingerCdjsApi.log('loginBySms exception code=' + be.code);
      if (this.alive) {
        this.toast('网络请求失败，请重试');
      }
    } finally {
      this.submitting = false;
      this.binding = false;
    }
  }

  /** 源码 a.b：loginBySms 成功 g → N2(userEntity) → f.V0 自定义 cas_bind_url 绑定 */
  private async bindAfterLogin(original: CasUserEntity, result: FingerCdjsLoginResult): Promise<void> {
    if (result.rawJson === '') {
      this.toast('登录响应解析失败');
      return;
    }
    const cred: CasBindCredentials = FingerCdjsBindModel.resolveCredentials(original, result.entity);
    this.binding = true;
    const bindResp: ApiResponse<Object> = await FingerCdjsApi.bindDevice(
      cred, Constants.DEVICE_ID, Constants.DEVICE_MODEL);
    if (!this.alive) {
      return;
    }
    if (bindResp.code !== 0) {
      // 源码 b.f：m(str2) toast 服务端 message（弹窗保持，可重新提交）
      this.toast(this.messageOr(bindResp.message, '绑定失败，请重试'));
      return;
    }
    await this.onBindSuccess(result);
  }

  /**
   * 源码 b.g L134-143：m("绑定成功") → d.a.f(userEntity) 存新登录信息 → initAtLogin →
   * finishAllActivities → g2(e.a.r=/launch/logined)。HAP 等价：新实体写入 LoginSession 并持久化
   * + 同步登录态 Preferences（同 SsoLoginPage/LoginPage）→ router.clear() 清栈 → LoginedLaunchPage。
   */
  private async onBindSuccess(result: FingerCdjsLoginResult): Promise<void> {
    try {
      await this.persistLogin(result.rawJson);
    } catch (error) {
      const be = error as BusinessError;
      FingerCdjsApi.log('persist login fail code=' + be.code);
      if (this.alive) {
        this.toast('登录状态保存失败，请重新登录');
      }
      return;
    }
    if (!this.alive) {
      return;
    }
    this.toast('绑定成功');
    this.stopCountdown();
    this.verifyVisible = false;
    try {
      router.clear();
      router.replaceUrl({ url: 'pages/LoginedLaunchPage', params: { 'jpushExtra': '' } });
    } catch (error) {
      const be = error as BusinessError;
      FingerCdjsApi.log('route logined fail code=' + be.code);
    }
  }

  /** 绑定成功落库：UserEntity JSON → LoginSession（密钥/用户字段）+ Preferences 登录态键 */
  private async persistLogin(rawJson: string): Promise<void> {
    // 源码 d.a.f(userEntity)：以新实体整体替换登录信息（parseUserEntity 覆盖全部用户字段）
    const user: UserInfo = LoginSession.parseUserEntity(rawJson);
    await LoginSession.persistSession();
    await PreferencesUtil.putBoolean(Constants.KEY_IS_LOGIN, true);
    await PreferencesUtil.putString(Constants.KEY_USER_ID, user.userId);
    await PreferencesUtil.putString(Constants.KEY_USER_NAME, user.name);
    await PreferencesUtil.putString(Constants.KEY_USER_DEPARTMENT, user.college);
    await PreferencesUtil.putString(Constants.KEY_USER_MAJOR, user.major);
    await PreferencesUtil.putString(Constants.KEY_USER_CLASS, user.className);
    await PreferencesUtil.putString(Constants.KEY_USER_GRADE, user.grade);
    await PreferencesUtil.putString(Constants.KEY_USER_PHONE, user.phone);
    await PreferencesUtil.putString(Constants.KEY_USER_TYPE,
      LoginSession.userType === '' ? '1' : LoginSession.userType);
    await PreferencesUtil.putString(Constants.KEY_TOKEN, user.token);
  }

  @Builder
  private infoRow(label: string, infoText: string) {
    Row() {
      Text(label)
        .fontSize(16)
        .fontColor('#555555')
        .width(50)
        .padding({ top: 7.5, bottom: 7.5 })

      Text(infoText)
        .fontSize(16)
        .fontColor($r('app.color.black'))
        .maxLines(2)
        .layoutWeight(1)
        .alignSelf(ItemAlign.Center)
    }
    .width('100%')
    .backgroundColor($r('app.color.white'))
    .padding({ left: 12, right: 12 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private rowDivider() {
    Row() {
      Divider()
        .color($r('app.color.common_color_5'))
        .strokeWidth(0.5)
        .width('100%')
    }
    .width('100%')
    .padding({ left: 12 })
  }

  @Builder
  private pageContent() {
    Column() {
      Row()
        .width('100%')
        .height(12)

      this.infoRow('账号', this.accountText)

      Row()
        .width('100%')
        .height(10)

      this.infoRow('姓名', this.nameText)
      this.rowDivider()
      this.infoRow('性别', this.genderText)
      this.rowDivider()
      this.infoRow('所属部门', this.departmentText)
      this.rowDivider()
      this.infoRow('身份证号', this.idCardText)
      this.rowDivider()
      this.infoRow('手机号', this.phoneText)
      this.rowDivider()
      this.infoRow('手机唯一码', this.androidIdText)

      Column() {
        Text('绑定设备')
          .fontSize(16)
          .fontColor($r('app.color.white'))
          .textAlign(TextAlign.Center)
          .width('100%')
          .padding({ top: 6, bottom: 6 })
          .borderRadius(22)
          .backgroundColor('#1790FF')
          .onClick(() => {
            this.openVerifyDialog();
          })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 10 })

      // tvHasQuestion"激活遇到问题了？"：XML visibility=gone 且源码无显示逻辑 → 保真省略
    }
    .width('100%')
    .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
    .padding({ bottom: Math.max(16, this.avoidAreaBottomVp + 12) })
  }

  /** dialog_get_verify_code.xml：标题"短信验证" + "发送到：" + tvPhone(#1b68b7) */
  @Builder
  private verifyHeader() {
    Text('短信验证')
      .fontSize(18)
      .fontWeight(FontWeight.Bold)
      .fontColor(DIALOG_TEXT_COLOR)
      .textAlign(TextAlign.Center)
      .width('100%')
      .margin({ top: 20 })
      .maxLines(1)

    Row() {
      Text('发送到：')
        .fontSize(16)
        .fontColor(DIALOG_TEXT_COLOR)
      Text(this.verifyPhone)
        .fontSize(16)
        .fontColor(DIALOG_LINK_COLOR)
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .padding({ left: 16, right: 16 })
    .margin({ top: 16 })
  }

  /** dialog_get_verify_code.xml：etCode(#f8f8f8 圆角 8) + tvGetCode */
  @Builder
  private verifyInputRow() {
    Row() {
      Row() {
        TextInput({ text: this.verifyCode, placeholder: '请输入验证码' })
          .type(InputType.Number)
          .fontSize(20)
          .fontColor(DIALOG_TEXT_COLOR)
          .placeholderColor(DIALOG_HINT_COLOR)
          .placeholderFont({ size: 20 })
          .backgroundColor(Color.Transparent)
          .padding({ left: 23, right: 4 })
          .height(44)
          .layoutWeight(1)
          .onChange((value: string) => {
            this.verifyCode = value;
          })

        Text(this.getCodeText)
          .fontSize(14)
          .fontColor(DIALOG_LINK_COLOR)
          .textAlign(TextAlign.Center)
          .padding({ left: 15, right: 15, top: 13, bottom: 13 })
          .onClick(() => {
            this.onGetCode();
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .backgroundColor(DIALOG_INPUT_BG)
      .borderRadius(DIALOG_INNER_RADIUS)
    }
    .width('100%')
    .padding({ left: 16, right: 16 })
    .margin({ top: 20 })
  }

  /** dialog_get_verify_code.xml：tvCancel 描边 + 16dp 间隔 + tvSubmit（非空 #1b68b7 / 空 #a1a5b7） */
  @Builder
  private verifyButtonRow() {
    Row() {
      Text('取消')
        .fontSize(17)
        .fontColor(DIALOG_HINT_COLOR)
        .textAlign(TextAlign.Center)
        .padding({ top: 10, bottom: 10 })
        .layoutWeight(1)
        .borderRadius(DIALOG_INNER_RADIUS)
        .border({ width: 0.5, color: DIALOG_HINT_COLOR })
        .onClick(() => {
          this.closeVerifyDialog();
        })

      Row()
        .width(16)

      Text('验证')
        .fontSize(17)
        .fontColor($r('app.color.white'))
        .textAlign(TextAlign.Center)
        .padding({ top: 10, bottom: 10 })
        .layoutWeight(1)
        .borderRadius(DIALOG_INNER_RADIUS)
        .backgroundColor(this.verifyCode !== '' ? DIALOG_LINK_COLOR : DIALOG_HINT_COLOR)
        .onClick(() => {
          this.onSubmitCode();
        })
    }
    .width('100%')
    .padding(16)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private verifyCard() {
    Column() {
      this.verifyHeader()
      this.verifyInputRow()
      this.verifyButtonRow()
    }
    .width('80%')
    .backgroundColor($r('app.color.white'))
    .borderRadius(DIALOG_RADIUS)
  }

  /** 不可取消弹窗：全屏遮罩不响应点击（对应 setCancelable(false)/setCanceledOnTouchOutside(false)） */
  @Builder
  private verifyDialog() {
    Column() {
      this.verifyCard()
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(DIALOG_MASK_COLOR)
  }

  build() {
    Stack() {
      Column() {
        // toolbar_normal：T1 标题 = "设备绑定"
        TitleBar({ title: '设备绑定', showBack: true })

        Scroll() {
          this.pageContent()
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.common_color_6'))

      if (this.verifyVisible) {
        this.verifyDialog()
      }
    }
    .width('100%')
    .height('100%')
  }
}
