import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { cameraPicker, camera } from '@kit.CameraKit';
import { image } from '@kit.ImageKit';
import fs from '@ohos.file.fs';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { MobileCampusUserInfo } from '../model/MobileCampusUserInfoModel';
import { TitleBar } from '../components/TitleBar';
import { LoadingView } from '../components/LoadingView';
import { LoginSession } from '../network/LoginSession';
import { PersonalDetailApi, AvatarEntity } from '../network/PersonalDetailApi';
import { PreferencesUtil } from '../data/PreferencesUtil';
import { Constants } from '../data/Constants';
import { PrivacyWindowHelper } from '../common/PrivacyWindowHelper';

/**
 * 我的资料页 — 1:1 翻译原 APK PersonalDetailNewActivity.java（568 行）：
 *
 * 【数据源】POST /mobileapi_ydxy/api/user/getUserInfo
 *   body = {targetSchoolId, targetUserId, targetUserType, type}（AES 加密，源码 c/h/b/a.R）
 *   响应解密 = MobileCampusUserInfo（37 字段）
 *
 * 【头部 X2()/a3()】avatar 非空 → {host}/mobileapi_ydxy/open/image/<avatar>（加载失败回退姓氏圆）；
 *   avatar 空 → 姓氏圆；名字 = nickname 空则 userName；学院 = department。
 *   头像点击 V2()：SystemSwitch.touxiang=="0" → toast"暂不支持修改头像"，否则"拍照/本地图片"
 *   → 裁剪(1:1, avatar_large_size=1000px) → 压缩≤150KB → 校内 updateAvatar(加密 multipart pic)
 *   ∥ syncUserInfoToLy（连乙再上传，fire-and-forget）。HAP 未持久化 SystemSwitch → null 分支。
 *
 * 【基础信息 c3(int userType)】字段顺序与源码逐行对应（U2 空值跳行）：
 *   学生：姓名 userName / 身份"学生" / 学号 userId / 学院 department /
 *         专业 professionName / 班级 className / 入学年份 grade / 公积金账号 commonAccount
 *   教师：姓名 / 身份"教师" / 工号 userId / 部门(parentDepartment/department) / 职位 position /
 *         短号 / 出生日期 / 民族 / 最高学位 / 参加工作日期 / 来校日期 / 办公地址 / 公积金账号
 *
 * 【P2 字段（task-19）】模型已补 parentDepartment/position/mobileShortNo/birthDate/nation/maxDegree/
 *   workDate/sourceDate/idePhoto/businessAddress；教师行按 c3(2) 全部真实展示，professionName 仅学生"专业"，
 *   不再误作教师"职位"；idePhoto 仅旧版 PersonalDetailActivity 使用，新版不展示。
 *
 * 【绑定信息 d3()】服务器 SystemSwitch.MySetup 开关（myqq/mywechat/myphone/myemail）控制显示，
 *   四项 = QQ/微信/手机/邮箱（可编辑行，空值也显示，点击跳绑定页）。
 *   服务器未下发开关时（mySetup == null）整区不显示 —— 与源码一致。
 */
interface InfoRow {
  key: string;
  value: string;
  editable: boolean;
}

/** 头像裁剪/压缩常量：源码 avatar_large_size=1000px；i.m(path, imageDir, 150) 压缩目标 150KB */
const AVATAR_IMAGE_MAX_SIDE: number = 2000;
const AVATAR_OUTPUT_SIZE: number = 1000;
const AVATAR_TARGET_BYTES: number = 150 * 1024;
const AVATAR_QUALITY_START: number = 90;
const AVATAR_QUALITY_MIN: number = 30;
const AVATAR_QUALITY_STEP: number = 10;

@Entry
@Component
struct PersonalDetailPage {
  @State info: MobileCampusUserInfo = new MobileCampusUserInfo();
  /** 登录会话兜底字段（首屏直出，接口回来后覆盖） */
  @State fallbackName: string = '';
  @State fallbackCollege: string = '';
  @State fallbackUserId: string = '';
  @State fallbackType: string = '1';
  @State isLoading: boolean = true;
  @State showBindSection: boolean = false;
  /** 服务器开关（SystemSwitch.MySetup）：0/1 显示，null 不显示（源码 d3） */
  @State myqq: string = '';
  @State mywechat: string = '';
  @State myphone: string = '';
  @State myemail: string = '';
  /** [W17 profile-series] 源码 T2：queryBindPhoneStatus → PhoneStatus（bindPhone/message/hasPhone），
   *  供"手机"行进入 InputPhonePage 携参（PersonalDetailNewActivity.b case"手机"） */
  @State phoneStatusBind: string = '0';
  private phoneStatusNeedSms: boolean = false;
  private phoneStatusHasPhone: boolean = false;
  /** 头像图 ID：源码 a3() 取会话 UserEntity.avatar；HAP 会话未存头像 → 取 getUserInfo.avatar，上传成功后回写 uuid */
  @State avatarUuid: string = '';
  /** 头像加载失败时回退姓氏圆（源码 Glide 错误占位 default_avatar） */
  @State avatarLoadFailed: boolean = false;
  @State isUploadingAvatar: boolean = false;
  /** onPageShow 首次跳过（aboutToAppear 已拉过），返回本页时刷新（源码 EventBus code=4 → X2 重拉） */
  private hasShownOnce: boolean = false;

  aboutToAppear(): void {
    // 首屏：登录会话真值直出（不依赖网络）
    this.fallbackName = LoginSession.sessionName;
    this.fallbackCollege = LoginSession.sessionCollege;
    this.fallbackUserId = LoginSession.userId;
    this.fallbackType = LoginSession.userType === '' ? '1' : LoginSession.userType;
    PreferencesUtil.getString(Constants.KEY_USER_NAME, '')
      .then((v: string) => { if (this.fallbackName === '') { this.fallbackName = v; } });
    PreferencesUtil.getString(Constants.KEY_USER_DEPARTMENT, '')
      .then((v: string) => { if (this.fallbackCollege === '') { this.fallbackCollege = v; } });
    this.fetchUserInfo();
  }

  /** 源码 X2()：POST getUserInfo{targetSchoolId,targetUserId,targetUserType,type}（e 加密） */
  private fetchUserInfo(): void {
    if (LoginSession.userId === '') {
      this.isLoading = false;
      return;
    }
    ApiService.getUserInfo(LoginSession.userId)
      .then((response: ApiResponse<MobileCampusUserInfo>) => {
        if (response.code === 1000) {
          // 登录失效统一处理已在网络层触发（HttpClient.bizRequest 拦截：清会话+toast+跳登录）
          return;
        }
        if (response.code === 0 && response.data.userName !== '') {
          this.info = response.data;
          if (response.data.avatar !== '') {
            this.avatarUuid = response.data.avatar;
          }
          this.avatarLoadFailed = false;
          // 源码 d3()：渲染绑定区同时 T2() 拉取 PhoneStatus
          this.fetchPhoneStatus();
        }
        this.isLoading = false;
      })
      .catch((error: BusinessError) => {
        ApiService.logError('PersonalDetail getUserInfo fail: ' + error.message);
        this.isLoading = false;
      });
  }

  /** [W17 profile-series] 源码 T2()：BindPhoneModel.T0 POST queryBindPhoneStatus
   *  {code:userId, type:userType} → PhoneStatus{bindPhone, message, hasPhone}；
   *  f.g：code=="0" 且非空才覆盖 GlobalParamInfo（失败静默）。
   */
  private fetchPhoneStatus(): void {
    ApiService.queryBindPhoneStatus()
      .then((response: ApiResponse<Object>) => {
        if (response.code !== 0) {
          return;
        }
        const raw: Object = response.data;
        if (typeof raw !== 'string') {
          return;
        }
        const rec: Record<string, Object> = JSON.parse(raw as string) as Record<string, Object>;
        const bind: Object | undefined = rec['bindPhone'];
        if (typeof bind === 'string') {
          this.phoneStatusBind = bind as string;
        }
        const msg: Object | undefined = rec['message'];
        if (typeof msg === 'boolean') {
          this.phoneStatusNeedSms = msg as boolean;
        }
        const has: Object | undefined = rec['hasPhone'];
        if (typeof has === 'boolean') {
          this.phoneStatusHasPhone = has as boolean;
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('queryBindPhoneStatus fail: ' + error.message);
      });
  }

  /** 源码 c2(EventBusBean)：code==4（昵称修改链广播）→ X2() 重拉 getUserInfo；
   *  HAP 等价 = 从编辑页返回时（onPageShow 非首显）重拉。
   */
  onPageShow(): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    PrivacyWindowHelper.enterSensitivePage('PersonalDetailPage', ctx);
    if (this.hasShownOnce) {
      this.fetchUserInfo();
    }
    this.hasShownOnce = true;
  }

  onPageHide(): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    PrivacyWindowHelper.leaveSensitivePage('PersonalDetailPage', ctx);
  }

  aboutToDisappear(): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    PrivacyWindowHelper.leaveSensitivePage('PersonalDetailPage', ctx);
  }

  private identityLabel(): string {
    const t = this.info.userType !== '' ? this.info.userType : this.fallbackType;
    return t === '2' ? '教师' : '学生';
  }

  /** 源码 c3(int)：基础信息行列表（U2 空值跳行） */
  private baseRows(): InfoRow[] {
    const rows: InfoRow[] = [];
    const name = this.info.userName !== '' ? this.info.userName : this.fallbackName;
    const uid = this.info.userId !== '' ? this.info.userId : this.fallbackUserId;
    const type = this.info.userType !== '' ? this.info.userType : this.fallbackType;
    if (type === '2') {
      this.addRow(rows, '姓名', name);
      rows.push({ key: '身份', value: '教师', editable: false });
      this.addRow(rows, '工号', uid);
      // 源码 c3(2)：部门 = parentDepartment 空 ? department : parentDepartment+" / "+department
      this.addRow(rows, '部门', this.teacherDepartment());
      // 源码 c3(2)：if (!TextUtils.isEmpty(position)) 才加"职位"；professionName 仅学生"专业"使用
      this.addRow(rows, '职位', this.info.position);
      this.addRow(rows, '短号', this.info.mobileShortNo);
      this.addRow(rows, '出生日期', this.info.birthDate);
      this.addRow(rows, '民族', this.info.nation);
      this.addRow(rows, '最高学位', this.info.maxDegree);
      this.addRow(rows, '参加工作日期', this.info.workDate);
      this.addRow(rows, '来校日期', this.info.sourceDate);
      // 源码 c3(2) 取 lifemanager.c().getBusinessAddress()；HAP 会话未存该字段 → 取 getUserInfo 同名 businessAddress
      this.addRow(rows, '办公地址', this.info.businessAddress);
      this.addRow(rows, '公积金账号', this.info.commonAccount);
    } else {
      this.addRow(rows, '姓名', name);
      rows.push({ key: '身份', value: '学生', editable: false });
      this.addRow(rows, '学号', uid);
      this.addRow(rows, '学院', this.info.department !== '' ? this.info.department : this.fallbackCollege);
      this.addRow(rows, '专业', this.info.professionName);
      this.addRow(rows, '班级', this.info.className);
      this.addRow(rows, '入学年份', this.info.grade);
      this.addRow(rows, '公积金账号', this.info.commonAccount);
    }
    return rows;
  }

  /** 源码 c3(2)：parentDepartment 非空 → parentDepartment + " / " + department；空 → department；接口未回时用会话学院兜底 */
  private teacherDepartment(): string {
    if (this.info.parentDepartment !== '') {
      return this.info.parentDepartment + ' / ' + this.info.department;
    }
    return this.info.department !== '' ? this.info.department : this.fallbackCollege;
  }

  /** 源码 U2：QQ/微信/手机/邮箱空值也显示；其余字段空值跳行 */
  private addRow(rows: InfoRow[], key: string, value: string): void {
    if (key === 'QQ' || key === '微信' || key === '手机' || key === '邮箱') {
      rows.push({ key: key, value: value, editable: true });
      return;
    }
    if (value === '') {
      return;
    }
    rows.push({ key: key, value: value, editable: false });
  }

  /** 源码 d3：绑定区显示条件 = 服务器 mySetup 任一开关为 0/1 */
  private bindVisible(): boolean {
    return this.myqq !== '' || this.mywechat !== '' || this.myphone !== '' || this.myemail !== '';
  }

  /** 绑定区行（源码 d3 顺序：QQ/微信/手机/邮箱） */
  private bindRows(): InfoRow[] {
    const rows: InfoRow[] = [];
    if (this.myqq === '0' || this.myqq === '1') {
      rows.push({ key: 'QQ', value: this.info.bindQq, editable: true });
    }
    if (this.mywechat === '0' || this.mywechat === '1') {
      rows.push({ key: '微信', value: this.info.bindWechat, editable: true });
    }
    if (this.myphone === '0' || this.myphone === '1') {
      rows.push({ key: '手机', value: this.info.bindMobile, editable: true });
    }
    if (this.myemail === '0' || this.myemail === '1') {
      rows.push({ key: '邮箱', value: this.info.email, editable: true });
    }
    return rows;
  }

  build() {
    Column() {
      TitleBar({ title: '我的资料', showBack: true })

      if (this.isLoading) {
        LoadingView()
      } else {
        Scroll() {
          Column() {
            // ===== 头部（源码 X2/a3/b3）：真实头像或姓氏圆 + 名字 + 学院 =====
            // 源码 a3()：avatar 非空 → Glide 加载 {host}/mobileapi_ydxy/open/image/<avatar>，失败回退默认头像；
            // 头像区 llAvatarLayout 点击 V2()、昵称区 llNicknameLayout 点击 d() 为两个独立热区。
            Row() {
              Stack({ alignContent: Alignment.Center }) {
                if (this.avatarUrl() !== '' && !this.avatarLoadFailed) {
                  Image(this.avatarUrl())
                    .width(60)
                    .height(60)
                    .borderRadius(30)
                    .objectFit(ImageFit.Cover)
                    .onError(() => {
                      this.avatarLoadFailed = true;
                    })
                } else {
                  Text(this.displayHeadName().substring(0, 1))
                    .fontSize(24)
                    .fontColor($r('app.color.white'))
                }
                if (this.isUploadingAvatar) {
                  Stack()
                    .width(60)
                    .height(60)
                    .borderRadius(30)
                    .backgroundColor('#66000000')
                  LoadingProgress()
                    .width(24)
                    .height(24)
                    .color($r('app.color.white'))
                }
              }
              .width(60)
              .height(60)
              .borderRadius(30)
              .backgroundColor($r('app.color.sdmu_primary'))
              .onClick(() => {
                this.onAvatarClick();
              })

              Row() {
                Column() {
                  Text(this.displayHeadName())
                    .fontSize(19)
                    .fontColor($r('app.color.common_color_1'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(this.headCollege())
                    .fontSize(15)
                    .fontColor($r('app.color.user_job_gray'))
                    .margin({ top: 6 })
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Image($r('app.media.arrow_right2'))
                  .width(16)
                  .height(16)
              }
              .layoutWeight(1)
              .margin({ left: 12 })
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.openNicknameEdit();
              })
            }
            .width('100%')
            .padding({ left: 16, right: 12, top: 14, bottom: 14 })
            .alignItems(VerticalAlign.Center)
            .backgroundColor($r('app.color.white'))
            .margin({ top: 10 })

            // ===== 基础信息（源码 c3 顺序，空值跳行） =====
            ForEach(this.baseRows(), (row: InfoRow) => {
              Column() {
                Row()
                  .height(1)
                  .backgroundColor($r('app.color.common_color_6'))
                  .margin({ left: 15 })

                Row() {
                  Text(row.key)
                    .fontSize(16)
                    .fontColor($r('app.color.common_color_1'))
                    .width(120)
                  Text(row.value)
                    .fontSize(16)
                    .fontColor($r('app.color.common_color_1'))
                    .textAlign(TextAlign.End)
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .width('100%')
                .padding(15)
                .alignItems(VerticalAlign.Center)
                .backgroundColor($r('app.color.white'))
              }
              .width('100%')
              .backgroundColor($r('app.color.white'))
            }, (row: InfoRow) => row.key + '_' + row.value)

            // ===== 绑定信息区（源码 d3：服务器开关控制） =====
            if (this.bindVisible()) {
              Column() {
                Row() {
                  Row()
                    .width(3)
                    .height(14)
                    .backgroundColor($r('app.color.sdmu_primary'))
                    .margin({ right: 8 })
                  Text('绑定信息')
                    .fontSize(15)
                    .fontColor($r('app.color.common_color_1'))
                }
                .width('100%')
                .height(38)
                .padding({ left: 12, right: 12 })
                .alignItems(VerticalAlign.Center)
              }
              .width('100%')
              .margin({ top: 10 })
              .backgroundColor($r('app.color.main_bg'))

              ForEach(this.bindRows(), (row: InfoRow) => {
                Column() {
                  Row()
                    .height(1)
                    .backgroundColor($r('app.color.common_color_6'))
                    .margin({ left: 15 })

                  Row() {
                    Text(row.key)
                      .fontSize(16)
                      .fontColor($r('app.color.common_color_1'))
                      .width(120)
                    Text(row.value === '' ? '--' : row.value)
                      .fontSize(16)
                      .fontColor($r('app.color.sdmu_primary'))
                      .textAlign(TextAlign.End)
                      .layoutWeight(1)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Image($r('app.media.arrow_right2'))
                      .width(14)
                      .height(14)
                      .margin({ left: 8 })
                  }
                  .width('100%')
                  .padding(15)
                  .alignItems(VerticalAlign.Center)
                  .backgroundColor($r('app.color.white'))
                  .onClick(() => {
                    // [W17 profile-series] 源码 b（PersonalDetail2Adapter 回调）逐行还原：
                    // 手机 → myphone!="1" → toast"暂不支持修改"，否则 h2(e.a.m=InputPhoneActivity)
                    //   bundle{bindPhoneState, needSmsVertify, hasBindPhone, currentBindPhone, source:"1"}；
                    // 邮箱 → myemail!="1" → toast"暂不支持修改"，否则 h2(e.a.n=InputEmailActivity, null)；
                    // QQ/微信 → mySetup 开关非 "1" → toast，否则 g2(e.a.p1=ChangeQqAndWechatActivity)
                    if (row.key === '手机') {
                      if (this.myphone !== '1') {
                        this.getUIContext().getPromptAction().showToast({ message: '暂不支持修改' });
                        return;
                      }
                      router.pushUrl({
                        url: 'pages/InputPhonePage',
                        params: {
                          'bindPhoneState': this.phoneStatusBind,
                          'needSmsVertify': this.phoneStatusNeedSms,
                          'hasBindPhone': this.phoneStatusHasPhone,
                          'currentBindPhone': this.info.bindMobile,
                          'source': '1'
                        } as Record<string, Object>
                      });
                    } else if (row.key === '邮箱') {
                      if (this.myemail !== '1') {
                        this.getUIContext().getPromptAction().showToast({ message: '暂不支持修改' });
                        return;
                      }
                      router.pushUrl({ url: 'pages/InputEmailPage' });
                    } else if (row.key === 'QQ') {
                      if (this.myqq !== '1') {
                        this.getUIContext().getPromptAction().showToast({ message: '暂不支持修改' });
                        return;
                      }
                      router.pushUrl({
                        url: 'pages/ChangeQqWechatPage',
                        params: { 'title': row.key, 'content': this.info.bindQq } as Record<string, string>
                      });
                    } else if (row.key === '微信') {
                      if (this.mywechat !== '1') {
                        this.getUIContext().getPromptAction().showToast({ message: '暂不支持修改' });
                        return;
                      }
                      router.pushUrl({
                        url: 'pages/ChangeQqWechatPage',
                        params: { 'title': row.key, 'content': this.info.bindWechat } as Record<string, string>
                      });
                    }
                  })
                }
                .width('100%')
                .backgroundColor($r('app.color.white'))
              }, (row: InfoRow) => 'bind_' + row.key + '_' + row.value)
            }

            // 底部留白
            Row()
              .height(20)
              .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.common_color_5'))
  }

  /** 源码 a3()：头像 URL = 服务端域名 + "/mobileapi_ydxy/open/image/" + avatar（仅 avatar 非空时加载） */
  private avatarUrl(): string {
    if (this.avatarUuid === '') {
      return '';
    }
    return Constants.SOCKET_HOST + '/mobileapi_ydxy/open/image/' + this.avatarUuid;
  }

  /**
   * 源码 V2()：SystemSwitch.touxiang=="0" → toast"暂不支持修改头像"；null/其它 → CameraOrPhotoAlbumSelectionDialog
   * （条目 {"拍照","本地图片"}，拍照走 g.b()、本地图片走 g.a()）。HAP 未持久化 SystemSwitch → null 分支。
   */
  private onAvatarClick(): void {
    if (this.isUploadingAvatar) {
      return;
    }
    const sheets: SheetInfo[] = [
      { title: '拍照', action: (): void => { this.pickAvatarByCamera(); } },
      { title: '本地图片', action: (): void => { this.pickAvatarFromAlbum(); } }
    ];
    this.getUIContext().showActionSheet({ title: '修改头像', message: '请选择头像来源', sheets: sheets });
  }

  /** 源码 d（llNicknameLayout onClick）：SystemSwitch.nickName="0" → toast"暂不支持修改昵称"；HAP 未持久化 → 直接进入 */
  private openNicknameEdit(): void {
    router.pushUrl({
      url: 'pages/ChangeNickNamePage',
      params: { 'nickname': this.info.nickname } as Record<string, string>
    });
  }

  /** 源码 g.a()：本地图片 → ACTION_PICK(59731) → 裁剪(59732) → 上传 */
  private async pickAvatarFromAlbum(): Promise<void> {
    try {
      const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
      const options: photoAccessHelper.PhotoSelectOptions = {
        MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE,
        maxSelectNumber: 1
      };
      const result: photoAccessHelper.PhotoSelectResult = await picker.select(options);
      if (result.photoUris.length > 0) {
        await this.handlePickedAvatar(result.photoUris[0]);
      }
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('PersonalDetail album fail: ' + be.message);
    }
  }

  /** 源码 g.b()：拍照 → IMAGE_CAPTURE 输出 ybg_tmp_sumbitavatar_image.jpg(59730) → 裁剪(59732) → 上传 */
  private async pickAvatarByCamera(): Promise<void> {
    try {
      const profile: cameraPicker.PickerProfile = {
        cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK
      };
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const result: cameraPicker.PickerResult = await cameraPicker.pick(
        ctx, [cameraPicker.PickerMediaType.PHOTO], profile);
      if (result.resultUri !== '') {
        await this.handlePickedAvatar(result.resultUri);
      }
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('PersonalDetail camera fail: ' + be.message);
    }
  }

  /** 源码 59732 成功 → o2() loading → f3("", A)：O0(校内 updateAvatar) ∥ e(syncUserInfoToLy→连乙) 并行 */
  private async handlePickedAvatar(sourceUri: string): Promise<void> {
    this.isUploadingAvatar = true;
    try {
      const outputPath: string = await this.buildAvatarFile(sourceUri);
      PersonalDetailApi.syncUserInfoToLy(outputPath);
      const response: ApiResponse<AvatarEntity> = await PersonalDetailApi.uploadAvatarToSchool(outputPath);
      this.applyAvatarResult(response);
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('PersonalDetail avatar upload fail: ' + be.message);
      this.toast('头像上传失败，请重试');
    } finally {
      this.isUploadingAvatar = false;
    }
  }

  /** 源码 h 回调：avatarEntity.uuid 非空 → 更新头像并刷新；失败 f 回调 → m(str2) toast 服务端消息 */
  private applyAvatarResult(response: ApiResponse<AvatarEntity>): void {
    if (response.code === 0) {
      if (response.data.uuid !== '') {
        this.avatarUuid = response.data.uuid;
        this.avatarLoadFailed = false;
      }
      return;
    }
    this.toast(response.message !== '' ? response.message : '头像上传失败');
  }

  /**
   * 源码裁剪参数：aspectX/Y=1、outputX/Y=avatar_large_size(1000px)、outputFormat=JPEG、scaleUpIfNeeded=true；
   * 压缩 i.m(path, imageDir, 150)：JPEG 压至 ≤150KB。HAP 用 ImageKit 解码 → 中心方形裁剪 → 缩放 → 降质打包。
   */
  private async buildAvatarFile(sourceUri: string): Promise<string> {
    const file: fs.File = fs.openSync(sourceUri, fs.OpenMode.READ_ONLY);
    let source: image.ImageSource | null = null;
    let pixelMap: image.PixelMap | null = null;
    let packer: image.ImagePacker | null = null;
    try {
      source = image.createImageSource(file.fd);
      const info: image.ImageInfo = await source.getImageInfo();
      const scale: number = Math.min(1, AVATAR_IMAGE_MAX_SIDE / Math.max(1, info.size.width, info.size.height));
      const wanted: image.Size = {
        width: Math.max(1, Math.round(info.size.width * scale)),
        height: Math.max(1, Math.round(info.size.height * scale))
      };
      const decodeOpts: image.DecodingOptions = { desiredSize: wanted };
      pixelMap = await source.createPixelMap(decodeOpts);
      await this.cropAvatarSquare(pixelMap);
      packer = image.createImagePacker();
      const bytes: ArrayBuffer = await this.packAvatarJpeg(packer, pixelMap);
      const outputPath: string = this.avatarOutputPath();
      this.writeAvatarFile(outputPath, bytes);
      return outputPath;
    } finally {
      if (pixelMap !== null) {
        await pixelMap.release();
      }
      if (source !== null) {
        await source.release();
      }
      if (packer !== null) {
        await packer.release();
      }
      fs.closeSync(file);
    }
  }

  /** 源码 CROP：中心方形裁剪 + 缩放到 avatar_large_size(1000px) */
  private async cropAvatarSquare(pixelMap: image.PixelMap): Promise<void> {
    const info: image.ImageInfo = await pixelMap.getImageInfo();
    const side: number = Math.min(info.size.width, info.size.height);
    const region: image.Region = {
      x: Math.floor((info.size.width - side) / 2),
      y: Math.floor((info.size.height - side) / 2),
      size: { width: side, height: side }
    };
    await pixelMap.crop(region);
    const ratio: number = AVATAR_OUTPUT_SIZE / side;
    await pixelMap.scale(ratio, ratio);
  }

  /** 源码 i.m(...,150)：JPEG 从质量 90 逐级降到 30，取首个 ≤150KB 的结果 */
  private async packAvatarJpeg(packer: image.ImagePacker, pixelMap: image.PixelMap): Promise<ArrayBuffer> {
    let bytes: ArrayBuffer = new ArrayBuffer(0);
    for (let quality: number = AVATAR_QUALITY_START; quality >= AVATAR_QUALITY_MIN;
      quality -= AVATAR_QUALITY_STEP) {
      const opts: image.PackingOption = { format: 'image/jpeg', quality: quality };
      bytes = await packer.packToData(pixelMap, opts);
      if (bytes.byteLength <= AVATAR_TARGET_BYTES) {
        return bytes;
      }
    }
    return bytes;
  }

  /** 源码输出文件 ybg_tmp_sumbitavatar_image.jpg（FileConstant.f12755b+f12756c 约定名）；HAP 写入应用 cache */
  private avatarOutputPath(): string {
    const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    return ctx.cacheDir + '/ybg_tmp_sumbitavatar_image.jpg';
  }

  private writeAvatarFile(targetPath: string, bytes: ArrayBuffer): void {
    const out: fs.File = fs.openSync(targetPath,
      fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(out.fd, bytes);
    } finally {
      fs.closeSync(out);
    }
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  /** 头部名字：源码 q.setText(nickname) 空 → userName；再空 → 登录会话名 */
  private displayHeadName(): string {
    if (this.info.nickname !== '') {
      return this.info.nickname;
    }
    if (this.info.userName !== '') {
      return this.info.userName;
    }
    return this.fallbackName;
  }

  private headCollege(): string {
    if (this.info.department !== '') {
      return this.info.department;
    }
    return this.fallbackCollege;
  }
}
