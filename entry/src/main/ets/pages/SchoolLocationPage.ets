import { common, abilityAccessCtrl, PermissionRequestResult } from '@kit.AbilityKit';
import { geoLocationManager } from '@kit.LocationKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { LoadingView } from '../components/LoadingView';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { ApiService } from '../network/ApiService';
import { LoginSession } from '../network/LoginSession';
import { ApiResponse } from '../model/ResponseModel';
import { LocationPermission, LocationRecord, SchoolLocationTime } from '../model/SchoolLocationModel';
import { SchoolLocationApi, PunchCardResult } from '../network/SchoolLocationApi';

/**
 * 「我的签到」— 1:1 翻译 APK SchoolLocationActivity（259 行）。
 *
 * 【源码依据】temp/jadx_final/sources/com/lysoft/android/lyyd/school/view/SchoolLocationActivity.java
 *   - L219-L221 J1 = mobile_campus_school_activity_location.xml（toolbar_normal + common_refresh_lv_rl）；
 *     L224-L227 T1 → 标题 "我的签到"。
 *   - L236-L247 f1()：common_refresh_lv / common_refresh_layout / common_multi_state_view，
 *     setPullUpToLoadEnable(false)（仅下拉刷新）、setDivider(null)、
 *     adapter=LocationRecordAdapter、header=LocationHeaderView、model=school.g.b，最后 W2()。
 *   - L193-L195 W2() → g.b.U0 → POST userplace/findOpenPermission（无参）。
 *   - 权限回调 a.g L50-L71：code!="0" 或 ZT!="0" → q2(m) 空态；否则 v(m) 内容态、
 *     持久化 setTime/endTime；punchCardStatus 为 true 或当前不在 [setTime,endTime]（util.b.g L254-L272）
 *     或 userType=="2" → 不加 Header，否则 addHeaderView(p)（手动签到）；随后 X2()。
 *   - L197-L200 X2() → g.b.V0 → POST userplace/findPunchCardRecord {customerId=userId}；
 *     回调 b.g L94-L103：code=="0" 且 list!=null 时，o==1 先清空再 addAll；
 *     b.b L79-L87（请求结束）：无 Header 且无数据 → q2(m) 空态；b.f L89-L92 失败 toast(str2)。
 *   - L139-L143 Header 点击 → b2(权限回调) → 授权后 Y2() L202-L206（高德定位）；
 *     e.a L149-L153 定位成功 → Z2(addr)，e.b L155-L159 失败 toast "定位失败!"。
 *   - L208-L211 Z2(addr) → g.b.T0 → POST userplace/addPunchCardRecord
 *     {card_time: e.e(e.f13232a)="yyyy-MM-dd HH:mm" 当前时间, place: addr}；
 *     f.g L174-L184：code=="0" 移除 Header；locationRecord 非空则 add(0, record)；
 *     f.f L166-L172 失败 toast(str2) + X2() 重载。
 *   - L106-L122 下拉刷新 c.a：o=1 后 X2()（上拉加载已在 f1 禁用，故 c.b 不可达）。
 *
 * 【布局 1:1】temp/jadx_res/resources/res/layout/
 *   - mobile_campus_school_location_header.xml：外层 #F2F2F2 上下 12dp；内层白底上下 24dp；
 *     tv_location "手动签到" 168×36dp、16sp 白字、#1b68b7 圆角 3dp；
 *     提示 "签到前请开启手机定位，并保持网络状态良好" 13sp #333333 上距 16dp 居中。
 *   - mobile_campus_school_location_record_item.xml：横向白底、上距 16dp、左右 13dp；
 *     左列 iv_icon 16×16dp + 竖向虚线（1.5dp、#666666、3dp 实/3dp 空）；
 *     右列 marginStart 12dp / marginBottom 40dp；tv_text 16sp 黑（weight 1）+ tv_time 13sp #666666；
 *     tv_location 13sp #666666 上距 12dp。
 *   - LocationRecordAdapter L83-L104：i==0 → paddingTop 16dp 否则 0；sign_success=="1" →
 *     "签到成功"（首项 mobile_campus_school_location_success / 非首项 ..._past_success），
 *     否则 "签到失败"（..._fail）；place / card_time 空值显示空串。
 *
 * 【HAP 等价与降级】
 *   1) 定位：源码用高德 SDK 封装（baseapp.c.b.b.c.b.a + LocationEntity.getAddr）；HAP 无高德 SDK，
 *      改用 @kit.LocationKit geoLocationManager.getCurrentLocation + getAddressesFromLocation 逆地理
 *      取 place（LOCATION/APPROXIMATELY_LOCATION 已在 module.json5 声明，此处运行时申请）。
 *      逆地理不可用或失败时以坐标文本（"纬度 x，经度 y"）作为 place —— 真实降级，不编造具体地址。
 *   2) 首屏 loading：源码 MultiStateView 默认 viewState=content（无 loading 帧），HAP 在
 *      findOpenPermission 请求在途期间展示 LoadingView，请求返回后与源码同款判定内容态/空态。
 *   3) 空态：源码 q2(m) = showEmptyView(Page.EMPTY)（no_report 图 + R.string.empty 空串），
 *      本页按同款渲染，不额外添加源码之外的提示文案。
 *   4) 后台自动签到/闹钟提醒（school/util/b.java 的 f/h/i/j + LocationCollectAlarmReceiver）
 *      属二期，本页不实现。
 */

/** MultiStateView 三态：LOADING（HAP 请求在途）/ CONTENT（v(m)）/ EMPTY（q2(m)） */
enum SchoolLocationPageState {
  LOADING = 0,
  CONTENT = 1,
  EMPTY = 2
}

/** 精确或模糊定位任一授权即可取点（APPROXIMATELY_LOCATION 单独授权仍能返回坐标） */
function hasLocationGrant(result: PermissionRequestResult): boolean {
  if (result.authResults.length === 0) {
    return false;
  }
  if (result.authResults[0] === 0) {
    return true;
  }
  return result.authResults.length > 1 && result.authResults[1] === 0;
}

@Entry
@Component
struct SchoolLocationPage {
  @State pageState: SchoolLocationPageState = SchoolLocationPageState.LOADING;
  @State records: LocationRecord[] = [];
  /** 源码 n.getHeaderViewsCount() 语义："手动签到" Header 是否在列表中 */
  @State showHeader: boolean = false;
  @State signing: boolean = false;
  @State refreshing: boolean = false;
  @StorageProp('currentBreakpoint') currentBreakpoint: string = 'sm';

  aboutToAppear(): void {
    this.loadPermission();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  // ===== 接口链（源码 W2 / X2 / Z2）=====

  /** 源码 f1 L246 → W2 L193-L195：POST userplace/findOpenPermission（无参） */
  private loadPermission(): void {
    this.pageState = SchoolLocationPageState.LOADING;
    SchoolLocationApi.findOpenPermission()
      .then((response: ApiResponse<LocationPermission>) => {
        this.onPermissionResponse(response);
      })
      .catch((error: BusinessError) => {
        ApiService.logError('SchoolLocationPage findOpenPermission fail: ' + error.message);
        this.pageState = SchoolLocationPageState.EMPTY;
      });
  }

  /** 源码 a.g L50-L71：code!="0" 或 ZT!="0" → 空态；否则内容态 + Header 判定 + X2() */
  private onPermissionResponse(response: ApiResponse<LocationPermission>): void {
    if (response.code === 1000) {
      // 登录失效已由 HttpClient 统一拦截（清会话 + 跳登录），此处不再改状态
      return;
    }
    if (response.code !== 0 || response.data.ZT !== '0') {
      this.pageState = SchoolLocationPageState.EMPTY;
      return;
    }
    this.showHeader = this.computeShowHeader(response.data);
    this.pageState = SchoolLocationPageState.CONTENT;
    this.loadRecords();
  }

  /**
   * 源码 a.g L65-L69：punchCardStatus==true || !util.b.g(setTime,endTime) || "2".equals(userType)
   * → removeHeaderView，否则 addHeaderView。
   */
  private computeShowHeader(permission: LocationPermission): boolean {
    if (permission.punchCardStatus) {
      return false;
    }
    if (!SchoolLocationTime.inRange(permission.setTime, permission.endTime)) {
      return false;
    }
    return LoginSession.userType !== '2';
  }

  /** 源码 X2 L197-L200：POST userplace/findPunchCardRecord {customerId=userId} */
  private loadRecords(): void {
    SchoolLocationApi.findPunchCardRecord()
      .then((response: ApiResponse<LocationRecord[]>) => {
        this.onRecordsResponse(response);
      })
      .catch((error: BusinessError) => {
        this.refreshing = false;
        ApiService.logError('SchoolLocationPage findPunchCardRecord fail: ' + error.message);
        this.applyRecordState();
      });
  }

  /** 源码 b.g L94-L103 + b.b L79-L87：成功按页 1 覆盖；结束态无 Header 且无数据 → 空态 */
  private onRecordsResponse(response: ApiResponse<LocationRecord[]>): void {
    this.refreshing = false;
    if (response.code === 1000) {
      return;
    }
    if (response.code !== 0) {
      // 源码 b.f L89-L92：失败 toast(str2)（数据保持原样，由结束态决定是否空态）
      const msg: string = response.message === '' ? '加载失败，请稍后重试' : response.message;
      this.toast(msg);
    } else {
      // 源码 o==1（下拉刷新/首屏）→ clearData() 后 addData(list)
      this.records = response.data;
    }
    this.applyRecordState();
  }

  /** 源码 b.b L83-L86：无 Header 且列表为空 → q2(m)；否则 v(m) */
  private applyRecordState(): void {
    if (!this.showHeader && this.records.length === 0) {
      this.pageState = SchoolLocationPageState.EMPTY;
      return;
    }
    this.pageState = SchoolLocationPageState.CONTENT;
  }

  /** 源码 c.a L110-L115：下拉刷新 o=1 → X2()（上拉加载在 f1 已禁用，无分页） */
  private onRefresh(): void {
    this.refreshing = true;
    this.loadRecords();
  }

  // ===== 手动签到链（源码 Header 点击 → b2 权限 → Y2 定位 → Z2 上报）=====

  private onSignClick(): void {
    if (this.signing) {
      return;
    }
    this.signing = true;
    this.requestLocationPermission();
  }

  /** 源码 L141 b2(权限回调)：授权通过才继续 Y2()，未授权不发起定位 */
  private requestLocationPermission(): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (ctx === undefined || ctx === null) {
      this.signing = false;
      this.toast('未获得定位权限，无法签到');
      return;
    }
    const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
    atManager.requestPermissionsFromUser(ctx,
      ['ohos.permission.LOCATION', 'ohos.permission.APPROXIMATELY_LOCATION'])
      .then((result: PermissionRequestResult) => {
        if (hasLocationGrant(result)) {
          this.locate();
        } else {
          this.signing = false;
          this.toast('未获得定位权限，无法签到');
        }
      })
      .catch((error: BusinessError) => {
        this.signing = false;
        ApiService.logError('SchoolLocationPage permission request fail: ' + error.message);
        this.toast('未获得定位权限，无法签到');
      });
  }

  /** 源码 Y2 L202-L206：定位；e.b L155-L159 失败 toast "定位失败!" */
  private locate(): void {
    const req: geoLocationManager.CurrentLocationRequest = {
      priority: geoLocationManager.LocationRequestPriority.FIRST_FIX,
      scenario: geoLocationManager.LocationRequestScenario.UNSET,
      maxAccuracy: 0
    };
    geoLocationManager.getCurrentLocation(req)
      .then((location: geoLocationManager.Location) => {
        this.resolvePlace(location.latitude, location.longitude);
      })
      .catch((error: BusinessError) => {
        this.signing = false;
        ApiService.logError('SchoolLocationPage locate fail code=' + error.code + ' msg=' + error.message);
        this.toast('定位失败!');
      });
  }

  /** 逆地理取 place（替代源码高德 LocationEntity.getAddr），不可用/失败按坐标真实降级 */
  private resolvePlace(lat: number, lng: number): void {
    if (!this.isGeocoderReady()) {
      this.submitSign(this.coordText(lat, lng));
      return;
    }
    const req: geoLocationManager.ReverseGeoCodeRequest = { latitude: lat, longitude: lng, maxItems: 1 };
    geoLocationManager.getAddressesFromLocation(req)
      .then((addrs: Array<geoLocationManager.GeoAddress>) => {
        this.submitSign(this.pickAddress(addrs, lat, lng));
      })
      .catch((error: BusinessError) => {
        ApiService.logError('SchoolLocationPage geocode fail: ' + error.message);
        this.submitSign(this.coordText(lat, lng));
      });
  }

  private isGeocoderReady(): boolean {
    try {
      return geoLocationManager.isGeocoderAvailable();
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('SchoolLocationPage isGeocoderAvailable fail: ' + be.message);
      return false;
    }
  }

  /** GeoAddress → place：placeName 优先，其次 descriptions[0]，均空则坐标降级（不编造地址） */
  private pickAddress(addrs: Array<geoLocationManager.GeoAddress>, lat: number, lng: number): string {
    if (addrs.length > 0) {
      const first: geoLocationManager.GeoAddress = addrs[0];
      if (first.placeName !== undefined && first.placeName !== '') {
        return first.placeName as string;
      }
      if (first.descriptions !== undefined && first.descriptions.length > 0) {
        const desc: string = first.descriptions[0];
        if (desc !== '') {
          return desc;
        }
      }
    }
    return this.coordText(lat, lng);
  }

  private coordText(lat: number, lng: number): string {
    return '纬度 ' + lat.toFixed(6) + '，经度 ' + lng.toFixed(6);
  }

  /** 源码 Z2 L208-L211：POST userplace/addPunchCardRecord {card_time, place} */
  private submitSign(place: string): void {
    const cardTime: string = SchoolLocationTime.nowCardTime();
    SchoolLocationApi.addPunchCardRecord(cardTime, place)
      .then((response: ApiResponse<PunchCardResult>) => {
        this.onSignResponse(response);
      })
      .catch((error: BusinessError) => {
        this.signing = false;
        ApiService.logError('SchoolLocationPage addPunchCardRecord fail: ' + error.message);
        this.toast('签到失败');
        this.loadRecords();
      });
  }

  /** 源码 f.g L174-L184 + f.f L166-L172 */
  private onSignResponse(response: ApiResponse<PunchCardResult>): void {
    this.signing = false;
    if (response.code === 1000) {
      return;
    }
    if (response.code === 0) {
      // f.g L177-L179：code=="0" → removeHeaderView
      this.showHeader = false;
    } else {
      // f.f：失败 toast(str2) 后重新 X2()
      const msg: string = response.message === '' ? '签到失败' : response.message;
      this.toast(msg);
      this.loadRecords();
    }
    // f.g L180-L183：locationRecord 非空 → 插入列表首项并刷新
    if (response.data.hasRecord) {
      const next: LocationRecord[] = [response.data.record];
      for (const one of this.records) {
        next.push(one);
      }
      this.records = next;
    }
    this.applyRecordState();
  }

  // ===== UI =====

  build() {
    Column() {
      TitleBar({ title: '我的签到', showBack: true })
      if (this.pageState === SchoolLocationPageState.LOADING) {
        Column() {
          LoadingView()
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor($r('app.color.white'))
      } else if (this.pageState === SchoolLocationPageState.EMPTY) {
        this.emptyBody()
      } else {
        this.contentBody()
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .backgroundColor('#F2F2F2')
  }

  /** 源码 q2(m) = showEmptyView(Page.EMPTY)：no_report 图 + R.string.empty（空串） */
  @Builder
  emptyBody() {
    Column() {
      Image($r('app.media.no_report'))
        .width(220)
        .height(150)
        .objectFit(ImageFit.Contain)
        .margin({ left: 25, right: 25 })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.white'))
  }

  /** common_refresh_lv_rl：MultiStateView(content) 内 PullToRefreshLayout + ListView */
  @Builder
  contentBody() {
    Refresh({ refreshing: this.refreshing }) {
      List() {
        if (this.showHeader) {
          ListItem() {
            this.signHeader()
          }
        }
        ForEach(this.records, (item: LocationRecord, index: number) => {
          ListItem() {
            this.recordRow(item, index)
          }
        }, (item: LocationRecord, index: number) => String(index) + '_' + item.id + '_' + item.card_time)
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.None)
    }
    .width('100%')
    .layoutWeight(1)
    .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
    .alignSelf(ItemAlign.Center)
    .onRefreshing(() => {
      this.onRefresh();
    })
  }

  /** mobile_campus_school_location_header.xml：手动签到按钮 + 定位提示 */
  @Builder
  signHeader() {
    Column() {
      Column() {
        Text('手动签到')
          .fontSize(16)
          .fontColor($r('app.color.white'))
          .width(168)
          .height(36)
          .textAlign(TextAlign.Center)
          .borderRadius(3)
          .backgroundColor('#1B68B7')
          .hoverEffect(HoverEffect.Highlight)
          .onClick(() => {
            this.onSignClick();
          })
        Text('签到前请开启手机定位，并保持网络状态良好')
          .fontSize(13)
          .fontColor('#333333')
          .textAlign(TextAlign.Center)
          .margin({ top: 16 })
      }
      .width('100%')
      .padding({ top: 24, bottom: 24 })
      .backgroundColor($r('app.color.white'))
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .padding({ top: 12, bottom: 12 })
    .backgroundColor('#F2F2F2')
  }

  /** mobile_campus_school_location_record_item.xml + LocationRecordAdapter L83-L104 */
  @Builder
  recordRow(item: LocationRecord, index: number) {
    Row() {
      Column() {
        Image(this.statusIcon(item, index))
          .width(16)
          .height(16)
          .objectFit(ImageFit.Contain)
        Column()
          .width(1.5)
          .layoutWeight(1)
          .margin({ top: 4 })
          .border({ width: { left: 1 }, color: '#666666', style: BorderStyle.Dashed })
      }
      .width(16)
      .alignSelf(ItemAlign.Stretch)
      .alignItems(HorizontalAlign.Center)

      Column() {
        Row() {
          Text(item.sign_success === '1' ? '签到成功' : '签到失败')
            .fontSize(16)
            .fontColor($r('app.color.black'))
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(item.card_time === '' ? '' : item.card_time)
            .fontSize(13)
            .fontColor('#666666')
            .maxLines(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(item.place === '' ? '' : item.place)
          .fontSize(13)
          .fontColor('#666666')
          .width('100%')
          .margin({ top: 12 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 12, bottom: 40 })
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 13, right: 13, top: index === 0 ? 16 : 0 })
    .backgroundColor($r('app.color.white'))
  }

  /** 源码 adapter L91-L101：sign_success=="1" 首项 success / 非首项 past_success，否则 fail */
  private statusIcon(item: LocationRecord, index: number): Resource {
    if (item.sign_success === '1') {
      return index === 0
        ? $r('app.media.mobile_campus_school_location_success')
        : $r('app.media.mobile_campus_school_location_past_success');
    }
    return $r('app.media.mobile_campus_school_location_fail');
  }
}
