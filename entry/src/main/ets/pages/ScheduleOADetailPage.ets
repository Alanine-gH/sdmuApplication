import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { EmptyView } from '../components/EmptyView';
import { LoadingView } from '../components/LoadingView';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { ScheduleOADetailApi } from '../network/ScheduleOADetailApi';
import {
  OaScheduleDetail,
  ScheduleDetail,
  toScheduleDetail,
  resolveNotifyIndex,
  resolveImportanceValue,
  resolveTagText,
  resolveNotifyDisplay,
  looksLikeHtml
} from '../model/ScheduleOADetailModel';

/**
 * OA 日程详情页 — 源码级翻译（ScheduleOADetailActivity.java 266 行 + AddScheduleInputView +
 * AddScheduleSelectView + ScheduleDetailView；[task-29]）：
 *
 * 【布局】mobile_campus_schedule_activity_schedule_detail.xml：RelativeLayout #F2F2F2 + toolbar_normal
 *   （T1 行 213-216：标题"日程详情"）+ MultiStateView（loading/empty/error/content）：ScrollView →
 *   白底头部行：schedule_item_tag（14fp #FF5151 描边，重要程度 1 紧急/2 重要）+ tvTitle（17fp bold
 *   minHeight 48vp paddingH 12vp）；AddScheduleInputView：日程地点行（icon+"日程地点"+只读值）+
 *   日程时间（"开始"/"结束"灰标签 + 起止时间 + arrow_right）+ ScheduleDetailView（"日程详情"+只读正文）；
 *   AddScheduleSelectView(selectNotifyView)："日程提醒"+只读文案。
 *   tvSubmit"删除日程"在 f1 行 234 被 setVisibility(8)、d 类行 110-117 onClick 为空；
 *   selectImportanceView 在 T2(false) 行 191 隐藏；m/n/o 均 setEditeable(false)（行 164-166）→
 *   源码本页为纯只读详情，无任何操作按钮/跳转（T1 未挂右上按钮）。
 * 【入参】y(Intent) 行 255-265：xlh = getStringExtra("xlh")，appInfo 非空时取 AppInfo.getXLH() 覆盖；
 *   HAP 入口 ScheduleListNewFragment.a 行 57-67 仅传 bundle "xlh" → 读路由参数 xlh。
 * 【数据】f1 行 242-243 → Q2 行 119-121 → SchedulePImpl.m（schedule/d/a.java 行 517-519）→
 *   ScheduleModel.Z0（schedule/c/a.java 行 63-67）：加密 POST api/schedule/getDetailsOaSchedule {xlh}
 *   （Factory schedule/a.java：a()="api" b()="schedule"）→ OaScheduleDetail（13 字段）。
 * 【状态】a 类行 43-79：onWaiting e() 行 49-52 → u2 加载态；成功 g() 行 68-78：null → q2 空态，
 *   非 null → v 内容态 + S2(R2(bean))；失败 f() 行 55-64：toast(str2)，code "-3010" → ERROR_NETWORK，
 *   其余 → EMPTY。
 * 【渲染】R2 行 124-138 字段映射；S2 行 141-167：提醒/重要程度解析 + U2(false) showData + T2(false)
 *   头部标签 + m.setEdTitleVisible(8)（标题行隐藏，"开始"/"结束"标签显示）+ setData + 只读；
 *   ScheduleDetailView.setData 行 156-179：含 HTML → WebView(text/html)，否则 EditText 纯文本。
 * 【差异记录】
 *   1) 布局残留 systemSchedule（AddScheduleSelectView）在 OA 的 f1/Y0/S2 中均未被引用（个人版
 *      ScheduleDetailActivity 才绑定"日程同步"），无数据无行为，HAP 不渲染该未绑定视图。
 *   2) R2 未拷贝 REMIND_TIME → 提醒索引 2 时 showData 取 getTime() 为空串，源码即展示空白，HAP 保持。
 *   3) HTML 正文源码用 WebView 自适应高度，HAP 以 RichText 渲染（项目惯例，如 UnifyNotificationPage）。
 *   4) 网络失败映射：HAP HttpClient 以 -1（及保留 -3010）表示网络失败 → ERROR_NETWORK 重试态；
 *      其余业务 code → toast + 空态（同源码 f()）。1000 登录失效由 HttpClient 统一处理。
 *   5) appInfo 覆盖 xlh 的调用来自应用宫格 Serializable 路径，HAP 当前无该路由入边，仅支持 xlh。
 */
@Entry
@Component
struct ScheduleOADetailPage {
  @State isLoading: boolean = true;
  @State showError: boolean = false;
  @State showEmpty: boolean = false;
  /** 源码 z：R2 转换后的 ScheduleDetail */
  @State detail: ScheduleDetail = new ScheduleDetail();
  /** 源码 A：重要程度值（"1"/"2"/其它），T2(false) 判定头部标签 */
  @State importanceValue: string = '2';
  /** 源码 y：schedule_item_tag 文案（'' 等同 visibility gone） */
  @State tagText: string = '';
  /** 源码 n.getTag()：日程提醒索引 */
  @State notifyIndex: number = 0;
  /** 源码 n.time tag：REMIND_TIME（R2 未映射 → ''） */
  @State notifyTime: string = '';
  /** 源码 n.showData() 后 tvShow 文案 */
  @State notifyText: string = '';
  /** 源码 v：xlh（appInfo 覆盖路径未接入，见头注释与报告） */
  private xlh: string = '';
  /** 请求序号：aboutToDisappear 后丢弃过期回调（等价 onDestroy q.p() 清回调） */
  private requestSeq: number = 0;

  aboutToAppear(): void {
    this.readXlh();
    this.loadDetail();
  }

  aboutToDisappear(): void {
    this.requestSeq++;
  }

  /** 源码 y(Intent) 行 255-265：读取 intent extra "xlh" */
  private readXlh(): void {
    const params: Record<string, Object> | undefined = router.getParams() as Record<string, Object> | undefined;
    if (params === undefined || params === null) {
      return;
    }
    const value: Object = params['xlh'];
    if (typeof value === 'string') {
      this.xlh = value as string;
    }
  }

  /**
   * 源码 Q2 行 119-121 → SchedulePImpl.m → ScheduleModel.Z0：POST getDetailsOaSchedule {xlh}。
   * 与源码 a 类一致：发起即 loading（u2），成功/失败回到 handleResponse；onDestroy(q.p) 后丢弃回调。
   */
  private loadDetail(): void {
    this.requestSeq++;
    const seq: number = this.requestSeq;
    this.isLoading = true;
    this.showError = false;
    this.showEmpty = false;
    ScheduleOADetailApi.getOaScheduleDetail(this.xlh)
      .then((response: ApiResponse<OaScheduleDetail>) => {
        if (seq !== this.requestSeq) {
          return;
        }
        this.handleResponse(response);
      })
      .catch((error: BusinessError) => {
        if (seq !== this.requestSeq) {
          return;
        }
        this.handleFailure(-1, error.message);
      });
  }

  /** 源码 a.g / a.f 行 55-78 状态分流 */
  private handleResponse(response: ApiResponse<OaScheduleDetail>): void {
    this.isLoading = false;
    if (response.code === 1000) {
      // 登录失效由 HttpClient.bizRequest 统一处理（清会话+toast+跳登录），此处只透传不重复提示
      return;
    }
    if (response.code !== 0) {
      this.handleFailure(response.code, response.message);
      return;
    }
    // 源码 a.g 行 73-76：非 null → v(CONTENT) + S2(R2(oaScheduleDetail))
    this.applyDetail(response.data);
  }

  /** 源码 a.f 行 55-64：toast(str2)；str="-3010" → ERROR_NETWORK，其余 → EMPTY */
  private handleFailure(code: number, message: string): void {
    const networkError: boolean = code === -3010 || code === -1;
    if (networkError) {
      ApiService.logError('ScheduleOADetailPage network fail code=' + code + ' msg=' + message);
      // netutil.f 行 351 -3010 默认文案
      this.toast('网络好像有点问题，过一会再试吧');
      this.showError = true;
      return;
    }
    ApiService.logError('ScheduleOADetailPage load fail code=' + code + ' msg=' + message);
    this.toast(message === '' ? '服务器繁忙，请稍后再试' : message);
    this.showEmpty = true;
  }

  /** 源码 S2(R2(bean)) 行 141-167：填充只读详情 + U2(false) + T2(false) */
  private applyDetail(oa: OaScheduleDetail): void {
    const detail: ScheduleDetail = toScheduleDetail(oa);
    this.detail = detail;
    // 源码行 144-152：n.setTag；i==2 且 REMIND_TIME 非空 → setTime（OA 映射恒空）
    this.notifyIndex = resolveNotifyIndex(detail.SCHEDULE_REMIND);
    this.notifyTime = detail.REMIND_TIME;
    // 源码行 153-159：o.setTag / A
    this.importanceValue = resolveImportanceValue(detail.SCHEDULE_COLOR);
    // 源码 T2(false) 行 181-190：头部 y 标签
    this.tagText = resolveTagText(this.importanceValue);
    // 源码 U2(false) → n.showData() 行 171-181：tvShow 文案
    this.notifyText = resolveNotifyDisplay(this.notifyIndex, this.notifyTime);
    this.showError = false;
    this.showEmpty = false;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  build() {
    Column() {
      // 源码 T1 行 213-216：gVar.n("日程详情")（无右侧按钮）
      TitleBar({ title: '日程详情', showBack: true })
      if (this.isLoading) {
        Column() {
          LoadingView()
        }
        .width('100%')
        .layoutWeight(1)
      } else if (this.showError) {
        this.errorState()
      } else if (this.showEmpty) {
        Column() {
          EmptyView({ tipText: '暂无数据' })
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        Scroll() {
          Column() {
            this.titleHeader()
            this.inputBlock()
            this.detailBlock()
            this.notifyBlock()
          }
          .width('100%')
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F2F2F2')
  }

  /** 源码 MultiStateView ERROR_NETWORK（error_view.xml：提示 + 重试按钮） */
  @Builder
  errorState() {
    Column({ space: 8 }) {
      Text('加载失败，请检查网络后重试')
        .fontSize(14)
        .fontColor('#999999')
      Text('重试')
        .fontSize(14)
        .fontColor($r('app.color.sdmu_primary'))
        .padding({ left: 20, right: 20, top: 8, bottom: 8 })
        .hoverEffect(HoverEffect.Highlight)
        .onClick(() => {
          this.loadDetail();
        })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  /** 头部：schedule_item_tag（y）+ tvTitle（x.setText） */
  @Builder
  titleHeader() {
    Row() {
      if (this.tagText !== '') {
        // drawable mobile_campus_schedule_itemtag_bgorange：1vp #FF5151 描边 + padding 3/2vp
        Text(this.tagText)
          .fontSize(14)
          .fontColor('#FF5151')
          .border({ width: 1, color: '#FF5151' })
          .padding({ left: 3, right: 3, top: 2, bottom: 2 })
          .margin({ left: 12 })
      }
      Text(this.detail.TITLE)
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.common_color_1'))
        .padding({ left: 12, right: 12 })
        .constraintSize({ minHeight: 48 })
        .layoutWeight(1)
    }
    .width('100%')
    .backgroundColor($r('app.color.white'))
    .alignItems(VerticalAlign.Center)
  }

  /** AddScheduleInputView（mobile_campus_schedule_view_add_schedule_input.xml）：标题行已隐藏，地点/时间只读 */
  @Builder
  inputBlock() {
    Column() {
      // 日程地点行（高 48vp）：icon + "日程地点" + edLocation（空显示 hint #B8C0C9）
      Row() {
        Image($r('app.media.mobile_campus_schedule_local'))
          .width(16)
          .height(16)
        Text('日程地点')
          .fontSize(16)
          .fontColor($r('app.color.common_color_1'))
          .margin({ left: 12 })
        Text(this.detail.LOCATE === '' ? '请输入日程地点' : this.detail.LOCATE)
          .fontSize(16)
          .fontColor(this.detail.LOCATE === '' ? '#B8C0C9' : $r('app.color.common_color_1'))
          .margin({ left: 12, right: 12 })
          .layoutWeight(1)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .height(48)
      .alignItems(VerticalAlign.Center)

      this.timeBlock()
    }
    .width('100%')
    .padding({ left: 12 })
    .backgroundColor($r('app.color.white'))
  }

  /** 日程时间：setEdTitleVisible(8) 后 tvStart/tvEnd "开始"/"结束" 可见；KSRQ=KSSJ END_TIME=JSSJ；只读但 arrow_right 保留 */
  @Builder
  timeBlock() {
    Row() {
      Image($r('app.media.mobile_campus_schedule_time'))
        .width(16)
        .height(16)
        .margin({ top: 12 })
      Text('日程时间')
        .fontSize(16)
        .fontColor($r('app.color.common_color_1'))
        .margin({ left: 12, top: 12 })
      Column() {
        this.timeRow('开始', this.detail.KSRQ, '请输入日程开始时间')
        Divider()
          .color($r('app.color.common_color_5'))
          .strokeWidth(0.5)
          .width('100%')
        this.timeRow('结束', this.detail.END_TIME, '请输入日程结束时间')
      }
      .layoutWeight(1)
      .margin({ left: 12, right: 12 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  /** AddScheduleInputView.tvStartTime/tvEndTime：48vp 高，空值显示 textColorHint #b8c0c9，右侧 arrow_right */
  @Builder
  timeRow(label: string, value: string, hint: string) {
    Row() {
      Text(label)
        .fontSize(14)
        .fontColor('#B8C0C9')
        .margin({ right: 12.5 })
      Text(value === '' ? hint : value)
        .fontSize(16)
        .fontColor(value === '' ? '#B8C0C9' : $r('app.color.common_color_1'))
        .layoutWeight(1)
        .height(48)
        .maxLines(1)
      Image($r('app.media.arrow_right'))
        .width(14)
        .height(14)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  /** ScheduleDetailView（mobile_campus_schedule_view_schedule_detail.xml）：白底 mt12 + "日程详情" + 只读正文 */
  @Builder
  detailBlock() {
    Row() {
      Image($r('app.media.mobile_campus_schedule_details'))
        .width(16)
        .height(16)
      Text('日程详情')
        .fontSize(16)
        .fontColor($r('app.color.common_color_1'))
        .margin({ left: 12 })
      if (this.detail.SCHEDULE_CONTENT === '') {
        // EditText 空文本时仍显示 hint "请输入日程详情"（et_detail textColorHint #b8c0c9）
        Text('请输入日程详情')
          .fontSize(16)
          .fontColor('#B8C0C9')
          .layoutWeight(1)
          .margin({ left: 12, right: 12 })
      } else if (looksLikeHtml(this.detail.SCHEDULE_CONTENT)) {
        // 源码 setData 行 160-170：含标签/实体 → WebView.loadData(text/html,utf-8)；HAP → RichText
        RichText(this.detail.SCHEDULE_CONTENT)
          .layoutWeight(1)
          .margin({ left: 12, right: 12 })
      } else {
        Text(this.detail.SCHEDULE_CONTENT)
          .fontSize(16)
          .fontColor($r('app.color.common_color_1'))
          .layoutWeight(1)
          .margin({ left: 12, right: 12 })
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 12, right: 12, top: 12, bottom: 12 })
    .margin({ top: 12 })
    .backgroundColor($r('app.color.white'))
  }

  /** AddScheduleSelectView(selectNotifyView) showData：白底图标+"日程提醒"+只读文案；重要程度视图隐藏 */
  @Builder
  notifyBlock() {
    Row() {
      Image($r('app.media.mobile_campus_schedule_time'))
        .width(16)
        .height(16)
        .margin({ top: 6 })
      Text('日程提醒')
        .fontSize(16)
        .fontColor($r('app.color.common_color_1'))
        .margin({ left: 12, top: 6 })
      Text(this.notifyText)
        .fontSize(16)
        .fontColor($r('app.color.common_color_1'))
        .layoutWeight(1)
        .margin({ left: 12, top: 6, right: 12 })
        .maxLines(2)
    }
    .width('100%')
    .backgroundColor($r('app.color.white'))
    .padding({ left: 12, top: 12, bottom: 12, right: 12 })
    .margin({ top: 12 })
    .alignItems(VerticalAlign.Top)
  }
}
