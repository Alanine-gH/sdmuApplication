import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { LoginSession } from '../network/LoginSession';
import { LoadingView } from '../components/LoadingView';
import { EmptyView } from '../components/EmptyView';
import { FilePreviewHelper } from '../common/FilePreviewHelper';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { TodoDetailApi } from '../network/TodoDetailApi';
import { TodoDetailData, TodoDetailField, TodoDetailFileItem, TodoDetailSwitch, TodoFlowRow,
  TodoDetailView, TodoDetailNavParams } from '../model/TodoDetailModel';
import { OaRunProcessResult, OaWorkApplyAttach } from '../model/OaTodoModel';

/**
 * 待办详情页 — 1:1 翻译 APK com.lysoft.android.lyyd.oa.todo.view.TodoDetailActivity（949 行）
 * 布局：temp/jadx_res/resources/res/layout/mobile_campus_oa_activity_todoitem_detail.xml
 *
 * 【布局逐段】coordinator 竖排：
 *   1) 顶栏 44vp（px_to_dip_88）左右 padding 10vp（px_to_dip_20）：back_icon（nav_back_btn pad5）
 *      + toolBar_title（18.5fp bold common_color_1，XML visibility=invisible，源码 k 类 L442-454
 *        滚动超过标题底部才显示）+ tool_layout[todo_detail_recovery"撤回"(gone) /
 *        todo_detail_edit"编辑"(gone)]，两者均 16fp（px_to_sp_32）色 mobile_campus_schedule_color6
 *        （#3A3A3A）+ 图标 pad10dip(5vp) marginEnd 16dip(8vp)（L37-69）。
 *   2) FrameLayout：NestedScrollView(scroller, bg common_color_6) → edit_container（白底
 *      paddingBottom 40dp=20vp）：include mobile_campus_oa_todoitem_detail_header
 *      + divider_horizontal_grey_normal（dimens divider_super_thick_size=8dp）+ 动态表单/附件/流程。
 *      底部叠层：12dp 渐变条（drawable mobile_campus_oa_process）
 *      + mobile_campus_handle_process"处理流程"（17fp #1b68b7 居中 padV10 白底，gone）
 *      + tvCirculation"传阅"（同款，gone）。
 *
 * 【数据流源码还原】
 *   y(Intent) L914-948：bean(RowsBean)/mainBean(DataTodoBean)/appInfo(AppInfo) → K=orUnid、
 *     J=processId、E=subject、F=nodeName、H=startTime、I=hj、N=type；三者皆空 return false。
 *     HAP 入口参数等价扁平化（TodoDetailNavParams）。
 *   f1 L856-880：Q=is_hide_callback（strings.xml L523="false" → n 可见）；K3() 先按入参回填头部；
 *     E3(K) L618-623 → TodoModel.j1 GET transactionDetails {xlh, todo_type, currentnodeid}。
 *   d.g L313-333：N=itemBasicInfoMap.type（覆盖入参 type）、J=processId、E/F/H/I 取详情；
 *     K3() 头部 + L3() 按钮可见性 + db/dy 先表单后流程、其余先流程后表单。
 *   K3 L797-803：header_title/顶栏标题=subject、header_node=nodeName、header_date=startTime、
 *     J3(hj) 紧急程度底色/文案。
 *   L3 L806-828：db→编辑+处理流程；yb→撤回（Q?gone:visible）；
 *     SystemSwitch.oa_switch.oa_circulate=="1" 且 type∈{dy,yy} → 传阅。
 *   G3 L647-720：formFieldConfigList 逐字段建控件（d(t) 只读展示模式）；字段全只读→隐藏编辑；
 *     附件 bpmAttachList → widget/b.java 条；H3 L723-740：processFlowDocList → ProcedureLayout
 *     （jb=END 末节点强制"结束"，否则 FLOWING；末节点 nextNodeName 空→header_node 空取"审核"）。
 *   按钮：编辑 j L432-439（bundle{bean,mainBean,data} → /todo/edit 1563 → I3 回填）；
 *     处理流程 i L407-414（A3 必填校验 → C3 bundle → /todo/procedure 1567 → finish）；
 *     撤回 h L386-389 → z3 runProcess Undo → "撤回成功"+500ms finish / "撤回失败"；
 *     传阅 f L362-368（bundle{processId,docUnid} → CirculateReadActivity e.a.M）；
 *     back g L377 / onBackPressed → finish。
 *   C3 L547-603：只读跳过、subject→SUBJECT、picker 五类→fieldName+relevance、read 跳过、
 *     file→selectfile 分组、其余直 put，收尾 escapeHtml3；HAP 经 TodoDetailApi.buildSubmitBundle
 *     写入 AppStorage 'workapply_submit_bundle' 交 TodoProcedureOtherPage（同 C3 语义）。
 *
 * 【保真降级】
 *   1. 编辑按钮回填：源码 1563 回传 TodoDetail 后 I3 局部刷新；HAP EditTodoDetailPage 无回传
 *      结构，改为返回本页后重新拉取详情（同一 E3 管道，数据一致）。
 *   2. 下拉刷新：源码 NestedScrollView 无下拉刷新；HAP 用 Refresh 包裹同一 Scroll，触发同一
 *      E3 重新拉取，不新增任何数据语义。
 *   3. textarea 源码 Html.fromHtml 渲染富文本，HAP 以纯文本展示（无富文本解析依赖）。
 *   4. 附件：源码下载后 FileProvider 预览；HAP 走 FilePreviewHelper（系统预览/PDF），
 *      R_convertPDF_B011 仍按源码进 WebView。
 * 【禁 mock】详情/撤回/系统开关全部真实接口，空态错误态真实。
 */

/** 紧急程度底色（drawable mobile_campus_oa_shape_todo_*.xml + J3 L757-794） */
const HJ_NAMES: string[] = ['加急', '平急', '急件', '特急', '特提'];
const HJ_BG: string[] = ['#FFC231', '#82DC4B', '#1B68B7', '#ED874A', '#FF6C6C'];
/** checkbox 六色（widget/d.java L100-111：red/yellow/green/blue/darkblue/purple） */
const CHECK_COLORS: string[] = ['#FF6C6C', '#FFCC31', '#82DC4B', '#31B4FF', '#1B68B7', '#9261C4'];
/** 源码 k 类 L442-454：滚动超过标题底部才显示顶栏标题（HAP 以头部高度近似） */
const TITLE_SCROLL_THRESHOLD: number = 56;

@Entry
@Component
struct TodoDetailPage {
  @State loading: boolean = true;
  @State failed: boolean = false;
  @State loadErrMsg: string = '';
  @State refreshing: boolean = false;
  @State submitting: boolean = false;
  @State detail: TodoDetailData = new TodoDetailData();
  @State fields: TodoDetailField[] = [];
  @State flowRows: TodoFlowRow[] = [];
  @State attaches: OaWorkApplyAttach[] = [];
  @State subject: string = '';
  @State nodeName: string = '';
  @State startTime: string = '';
  @State hj: string = '';
  @State todoType: string = '';
  @State processId: string = '';
  @State editVisible: boolean = false;
  @State handleVisible: boolean = false;
  @State undoVisible: boolean = false;
  @State circulateVisible: boolean = false;
  @State titleVisible: boolean = false;
  @StorageProp('currentBreakpoint') currentBreakpoint: string = 'sm';
  @StorageProp('avoidAreaBottomVp') avoidAreaBottomVp: number = 0;
  /** 源码 K=E3 的 xlh：orUnid（详情返回不覆盖，见 y() L928 与 d.g L313-333） */
  private docUnid: string = '';
  /** 源码 y() 的 bean.currentnodeid（E3 第三个参数，空传 ""） */
  private currentnodeid: string = '';
  /** 源码 Q：is_hide_callback="false" → 撤回按钮可见（strings.xml L523） */
  private hideCallback: boolean = false;
  /** 系统开关 oa_circulate（GlobalParamInfo.getSystemSwitch().oa_switch） */
  private oaCirculate: string = '';
  /** 自编辑页返回后需重拉详情（降级 1） */
  private pendingRefresh: boolean = false;
  private appearedOnce: boolean = false;
  private scrollAccum: number = 0;

  aboutToAppear(): void {
    this.parseNav();
    if (this.docUnid === '') {
      this.loading = false;
      this.failed = true;
      this.loadErrMsg = '缺少待办标识，无法打开详情';
      return;
    }
    // 源码 f1 L874-876：Q=is_hide_callback；n 可见性由 L3 按 type 再定
    this.hideCallback = false;
    this.loadSwitch();
    // 源码 f1 L878：E3(this.K)
    this.fetchDetail();
  }

  onPageShow(): void {
    if (!this.appearedOnce) {
      this.appearedOnce = true;
      return;
    }
    // 源码 onActivityResult 1567 → setResult(-1)+finish：处理页提交成功后关闭本页
    const done: string | undefined = AppStorage.get<string>('procedure_result');
    if (done !== undefined && done === '1') {
      AppStorage.setOrCreate<string>('procedure_result', '');
      router.back();
      return;
    }
    if (this.pendingRefresh) {
      this.pendingRefresh = false;
      this.fetchDetail();
    }
  }

  private parseNav(): void {
    const params: Record<string, Object> | undefined = router.getParams() as Record<string, Object> | undefined;
    if (params === undefined || params === null) {
      return;
    }
    this.todoType = this.strOf(params, 'type');
    this.docUnid = this.strOf(params, 'docUnid');
    this.processId = this.strOf(params, 'processId');
    this.subject = this.strOf(params, 'subject');
    this.nodeName = this.strOf(params, 'nodeName');
    this.startTime = this.strOf(params, 'startTime');
    this.hj = this.strOf(params, 'hj');
    this.currentnodeid = this.strOf(params, 'currentnodeid');
  }

  private strOf(rec: Record<string, Object>, key: string): string {
    const v: Object = rec[key];
    if (typeof v === 'string') {
      return v as string;
    }
    if (typeof v === 'number') {
      return String(v as number);
    }
    return '';
  }

  /** 源码 BaseActivityEx L276 → GET systemSwitch/getInfo（oa_switch.oa_circulate 驱动传阅按钮） */
  private loadSwitch(): void {
    TodoDetailApi.fetchSystemSwitch()
      .then((response: ApiResponse<TodoDetailSwitch>) => {
        if (response.code === 0) {
          this.oaCirculate = response.data.oaCirculate;
          this.refreshButtonVisible();
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('TodoDetail systemSwitch fail: ' + error.message);
      });
  }

  /** 源码 E3 L618-623：GET transactionDetails {xlh, todo_type, currentnodeid} */
  private fetchDetail(): void {
    this.loading = true;
    this.failed = false;
    TodoDetailApi.getDetail(this.docUnid, this.todoType, this.currentnodeid)
      .then((response: ApiResponse<TodoDetailData>) => {
        if (response.code === 1000) {
          this.loading = false;
          return;
        }
        if (response.code === 0) {
          this.applyDetail(response.data);
        } else {
          this.loading = false;
          this.failed = true;
          this.loadErrMsg = response.message === '' ? '获取待办详情失败' : response.message;
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('TodoDetail fetch fail: ' + error.message);
        this.loading = false;
        this.failed = true;
        this.loadErrMsg = '网络异常，请稍后重试';
      });
  }

  /** 源码 d.g L313-333 成功回调：头部/按钮/表单/流程渲染 */
  private applyDetail(data: TodoDetailData): void {
    this.detail = data;
    const info = data.itemBasicInfoMap;
    this.processId = info.processId;
    this.subject = info.subject;
    this.nodeName = info.nodeName;
    this.startTime = info.startTime;
    this.hj = info.hj;
    // 源码 N = itemBasicInfoMap.type（覆盖入参 type）；空则按钮全隐（同源码）
    this.todoType = info.type;
    this.fields = data.formFieldConfigList;
    this.attaches = data.bpmAttachList;
    this.flowRows = TodoDetailView.flowRows(data.processFlowDocList, info.type === 'jb',
      this.nodeName, LoginSession.sessionName);
    this.refreshButtonVisible();
    this.loading = false;
    this.refreshing = false;
  }

  /** 源码 L3 L806-828 + G3 L708-710：三个底部/顶栏按钮可见性 */
  private refreshButtonVisible(): void {
    this.editVisible = TodoDetailView.editVisible(this.todoType, this.fields);
    this.handleVisible = TodoDetailView.handleVisible(this.todoType);
    this.undoVisible = TodoDetailView.undoVisible(this.todoType) && !this.hideCallback;
    this.circulateVisible = TodoDetailView.circulateVisible(this.todoType, this.oaCirculate);
  }

  private refresh(): void {
    if (this.refreshing) {
      return;
    }
    this.refreshing = true;
    this.fetchDetail();
  }

  /** 源码 A3 L521-534：未渲染控件不参与校验（G3 else 分支只记日志） */
  private validateAll(): boolean {
    for (const field of this.fields) {
      if (!TodoDetailView.isRenderable(field.fieldType)) {
        continue;
      }
      const msg: string = TodoDetailView.validateMessage(field);
      if (msg !== '') {
        this.toast(msg);
        return false;
      }
    }
    return true;
  }

  /** 源码 i.onClick L407-414 + C3 L547-603 → /todo/procedure（1567 结果关闭本页） */
  private openProcedure(): void {
    if (this.submitting || this.loading || this.failed) {
      return;
    }
    if (!this.validateAll()) {
      return;
    }
    this.submitting = true;
    AppStorage.setOrCreate<string>('workapply_submit_bundle',
      TodoDetailApi.buildSubmitBundle(this.detail, this.processId, this.docUnid));
    router.pushUrl({ url: 'pages/TodoProcedureOtherPage' })
      .then(() => {
        this.submitting = false;
      })
      .catch((error: BusinessError) => {
        this.submitting = false;
        ApiService.logError('TodoDetail openProcedure fail: ' + error.message);
      });
  }

  /** 源码 j.onClick L432-439：bundle{bean,mainBean,data} → /todo/edit；返回后重拉（降级 1） */
  private openEdit(): void {
    this.pendingRefresh = true;
    const params: TodoDetailNavParams = {
      type: this.todoType,
      docUnid: this.docUnid,
      processId: this.processId,
      subject: this.subject,
      hj: this.hj,
      startTime: this.startTime,
      addName: this.detail.itemBasicInfoMap.addName_cn,
      nodeName: this.nodeName,
      currentnodeid: this.detail.itemBasicInfoMap.currentnodeid === '' ? this.currentnodeid
        : this.detail.itemBasicInfoMap.currentnodeid,
      authorCn: this.detail.itemBasicInfoMap.author_cn
    };
    router.pushUrl({ url: 'pages/EditTodoDetailPage', params: params });
  }

  /** 源码 h.onClick L386-389 → z3 L831-833 runProcess Undo（l 回调 L456-486） */
  private undo(): void {
    if (this.submitting) {
      return;
    }
    this.submitting = true;
    TodoDetailApi.undo(this.processId, this.docUnid)
      .then((response: ApiResponse<OaRunProcessResult>) => {
        if (response.code === 1000) {
          this.submitting = false;
          return;
        }
        if (response.code === 0) {
          this.toast('撤回成功');
          // 源码 u.postDelayed(finish, 500)
          setTimeout(() => {
            this.submitting = false;
            router.back();
          }, 500);
        } else {
          this.submitting = false;
          this.toast('撤回失败');
        }
      })
      .catch((error: BusinessError) => {
        this.submitting = false;
        ApiService.logError('TodoDetail undo fail: ' + error.message);
        this.toast('撤回失败');
      });
  }

  /** 源码 f.onClick L362-368：bundle{processId, docUnid} → CirculateReadPage */
  private openCirculate(): void {
    const nav: Record<string, string> = {
      'processId': this.processId,
      'docUnid': this.docUnid
    };
    AppStorage.setOrCreate<string>('circulate_nav', JSON.stringify(nav));
    router.pushUrl({ url: 'pages/CirculateReadPage', params: nav });
  }

  /** 源码 b 类回调 L173-251 + C0200a：PDF 转换链走 WebView，其余下载预览 */
  private openAttach(attach: OaWorkApplyAttach): void {
    if (attach.realFileName === '' || attach.downloadUrl === '') {
      this.toast('文件名或下载地址为空~');
      return;
    }
    if (attach.downloadUrl.includes('wf_num=R_convertPDF_B011')) {
      router.pushUrl({
        url: 'pages/WebViewPage',
        params: { 'navigationBarTitle': attach.realFileName, 'url': attach.downloadUrl } as Record<string, string>
      });
      return;
    }
    this.previewAttach(attach);
  }

  private async previewAttach(attach: OaWorkApplyAttach): Promise<void> {
    try {
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const res = await FilePreviewHelper.downloadAndPreview(ctx, attach.downloadUrl, attach.realFileName, 'todo');
      if (!res.success) {
        this.toast(res.message === '' ? '文件不支持预览' : res.message);
      }
    } catch (error) {
      const err = error as BusinessError;
      ApiService.logError('TodoDetail previewAttach fail: ' + err.message);
      this.toast('文件不支持预览');
    }
  }

  private trackScroll(yOffset: number): void {
    const next: number = this.scrollAccum + yOffset;
    this.scrollAccum = next < 0 ? 0 : next;
    const show: boolean = this.scrollAccum > TITLE_SCROLL_THRESHOLD;
    if (show !== this.titleVisible) {
      this.titleVisible = show;
    }
  }

  private toast(message: string): void {
    if (message === '') {
      return;
    }
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  private isEmpty(): boolean {
    return this.fields.length === 0 && this.flowRows.length === 0 && this.attaches.length === 0;
  }

  private formFirst(): boolean {
    return this.todoType === 'db' || this.todoType === 'dy';
  }

  private hjVisible(): boolean {
    for (const name of HJ_NAMES) {
      if (name === this.hj) {
        return true;
      }
    }
    return false;
  }

  private hjColor(): string {
    for (let i = 0; i < HJ_NAMES.length; i++) {
      if (HJ_NAMES[i] === this.hj) {
        return HJ_BG[i];
      }
    }
    return '#FF6C6C';
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.topBar()
        if (this.loading) {
          LoadingView()
        } else if (this.failed) {
          this.errorState()
        } else if (this.isEmpty()) {
          this.emptyState()
        } else {
          this.contentArea()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.white'))
      if (!this.loading && !this.failed && !this.isEmpty()) {
        this.bottomBar()
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 顶栏：back + 滚动联动标题 + 撤回/编辑（mobile_campus_oa_activity_todoitem_detail.xml L8-70） */
  @Builder
  topBar() {
    Row() {
      Image($r('app.media.nav_back_btn'))
        .width(28)
        .height(28)
        .padding(5)
        .hoverEffect(HoverEffect.Highlight)
        .onClick(() => {
          router.back();
        })
      Text(this.subject)
        .fontSize(18.5)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.common_color_1'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ left: 10, right: 10 })
        .layoutWeight(1)
        .opacity(this.titleVisible ? 1 : 0)
      Row() {
        if (this.undoVisible) {
          Row() {
            Image($r('app.media.mobile_campus_meeting_recovery'))
              .width(16)
              .height(16)
              .margin({ right: 4 })
            Text('撤回')
              .fontSize(16)
              .fontColor($r('app.color.mobile_campus_schedule_color6'))
          }
          .padding(5)
          .margin({ right: 8 })
          .hoverEffect(HoverEffect.Highlight)
          .onClick(() => {
            this.undo();
          })
        }
        if (this.editVisible) {
          Row() {
            Image($r('app.media.mobile_campus_oa_edit'))
              .width(16)
              .height(16)
              .margin({ right: 4 })
            Text('编辑')
              .fontSize(16)
              .fontColor($r('app.color.mobile_campus_schedule_color6'))
          }
          .padding(5)
          .hoverEffect(HoverEffect.Highlight)
          .onClick(() => {
            this.openEdit();
          })
        }
      }
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(44)
    .padding({ left: 10, right: 10 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.white'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
  }

  /** NestedScrollView（scroller）+ Refresh（HAP 等价重拉，见降级 2） */
  @Builder
  contentArea() {
    Refresh({ refreshing: this.refreshing }) {
      Scroll() {
        Column() {
          this.headerBlock()
          Row()
            .width('100%')
            .height(8)
            .backgroundColor($r('app.color.common_color_6'))
          if (this.formFirst()) {
            this.formSection()
            this.flowSection()
          } else {
            this.flowSection()
            this.formSection()
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
        .padding({ bottom: 80 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
      .backgroundColor($r('app.color.common_color_6'))
      .onScroll((xOffset: number, yOffset: number) => {
        this.trackScroll(yOffset);
      })
    }
    .width('100%')
    .layoutWeight(1)
    .onRefreshing(() => {
      this.refresh();
    })
  }

  /**
   * mobile_campus_oa_todoitem_detail_header.xml（L1-115）：
   *   tag 容器（emergency 10fp 白字 padV3 padH5 marginR8；wei/cuiban 源码不赋值恒 gone）
   *   + header_title 18.5fp bold maxLines2 marginT12 marginB16
   *   + "到达时间"(label 90vp 16fp common_color_3) + header_date（marginB8）
   *   + "当前节点" + header_node。
   * 容器 padding L/R 12vp top 12vp bottom 16vp（px_to_dip_24/32）。
   */
  @Builder
  headerBlock() {
    Column() {
      if (this.hjVisible()) {
        Text(this.hj)
          .fontSize(10)
          .fontColor($r('app.color.white'))
          .padding({ left: 5, right: 5, top: 3, bottom: 3 })
          .backgroundColor(this.hjColor())
          .margin({ right: 8 })
      }
      Text(this.subject)
        .fontSize(18.5)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.common_color_1'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .margin({ top: 12, bottom: 16 })
      Row() {
        Text('到达时间')
          .fontSize(16)
          .fontColor($r('app.color.common_color_3'))
          .width(90)
          .margin({ right: 12 })
          .maxLines(1)
        Text(this.startTime === '' ? '-' : this.startTime)
          .fontSize(16)
          .fontColor($r('app.color.common_color_1'))
          .layoutWeight(1)
      }
      .width('100%')
      .margin({ bottom: 8 })
      .alignItems(VerticalAlign.Top)
      Row() {
        Text('当前节点')
          .fontSize(16)
          .fontColor($r('app.color.common_color_3'))
          .width(90)
          .margin({ right: 12 })
          .maxLines(1)
        Text(this.nodeName === '' ? '-' : this.nodeName)
          .fontSize(16)
          .fontColor($r('app.color.common_color_1'))
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 12, bottom: 16 })
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('app.color.white'))
  }

  /** G3 L647-720：动态表单 + 附件列表（两者都有时各自后跟 8vp 灰条） */
  @Builder
  formSection() {
    Column() {
      if (this.fields.length > 0) {
        ForEach(this.fields, (field: TodoDetailField, index: number) => {
          this.fieldRow(field)
        }, (field: TodoDetailField, index: number) => index.toString() + '_' + field.fieldNumber.toString())
        Row()
          .width('100%')
          .height(8)
          .backgroundColor($r('app.color.common_color_6'))
      }
      if (this.attaches.length > 0) {
        this.attachSection()
        Row()
          .width('100%')
          .height(8)
          .backgroundColor($r('app.color.common_color_6'))
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('app.color.white'))
  }

  /** 单字段只读行：label 容器 80vp + marginR12 + 控件 d(t) 展示态 + 0.5 分隔线（marginT16） */
  @Builder
  fieldRow(field: TodoDetailField) {
    Column() {
      Row() {
        Row() {
          if (!TodoDetailView.isTrue(field.fieldNullable)) {
            Text('*')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.ybg_red'))
              .margin({ right: 4 })
          }
          Text(field.fieldScreenName)
            .fontSize(16)
            .fontColor($r('app.color.common_color_3'))
            .layoutWeight(1)
        }
        .width(80)
        .margin({ right: 12 })
        .alignItems(VerticalAlign.Top)
        Column() {
          this.fieldValueView(field)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      Divider()
        .color($r('app.color.common_color_5'))
        .strokeWidth(0.5)
        .width('100%')
        .margin({ top: 16 })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 15 })
    .alignItems(HorizontalAlign.Start)
  }

  /** 控件展示态分发（widget p/c/o/d/RadioBox/f/q/j 的 m(T) 逐分支） */
  @Builder
  fieldValueView(field: TodoDetailField) {
    if (field.fieldType === 'file') {
      this.fileView(field)
    } else if (field.fieldType === 'checkbox') {
      this.checkboxView(field)
    } else if (field.fieldType === 'radio') {
      Text(TodoDetailView.radioText(field))
        .fontSize(16)
        .fontColor($r('app.color.common_color_1'))
    } else if (field.fieldType === 'date') {
      Text(TodoDetailView.dateText(field))
        .fontSize(16)
        .fontColor($r('app.color.common_color_1'))
    } else if (TodoDetailView.isPicker(field.fieldType)) {
      this.pickerView(field)
    } else if (field.fieldType === 'select') {
      Text(TodoDetailView.selectText(field))
        .fontSize(16)
        .fontColor($r('app.color.common_color_1'))
    } else {
      Text(field.fieldValue === '' ? '---' : field.fieldValue)
        .fontSize(16)
        .fontColor($r('app.color.common_color_1'))
    }
  }

  /** widget/c.java m() L142-173：fileList + fieldValue 本地路径，空 → "---" */
  @Builder
  fileView(field: TodoDetailField) {
    if (TodoDetailView.fileItems(field).length === 0) {
      Text('---')
        .fontSize(16)
        .fontColor($r('app.color.common_color_1'))
    } else {
      Column() {
        ForEach(TodoDetailView.fileItems(field), (item: TodoDetailFileItem, index: number) => {
          Row() {
            Image(this.fileIcon(item.name))
              .width(16)
              .height(16)
              .margin({ right: 4 })
            Text(item.name + (item.size === '' ? '' : ' ' + item.size))
              .fontSize(16)
              .fontColor($r('app.color.mobile_campus_primary_color_default'))
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .margin({ bottom: 8 })
          .alignItems(VerticalAlign.Center)
        }, (item: TodoDetailFileItem, index: number) => index.toString() + item.name)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  /** widget/d.java m() L209-235：选中项 chips（六色循环），空 → "---" */
  @Builder
  checkboxView(field: TodoDetailField) {
    if (TodoDetailView.checkboxTexts(field).length === 0) {
      Text('---')
        .fontSize(16)
        .fontColor($r('app.color.common_color_1'))
    } else {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(TodoDetailView.checkboxTexts(field), (text: string, index: number) => {
          Text(text)
            .fontSize(12)
            .fontColor($r('app.color.white'))
            .padding({ left: 6, right: 6, top: 3, bottom: 3 })
            .borderRadius(3)
            .backgroundColor(CHECK_COLORS[index % CHECK_COLORS.length])
            .margin({ right: 6, bottom: 6 })
        }, (text: string, index: number) => index.toString() + text)
      }
      .width('100%')
    }
  }

  /** widget/j.java m() L191-197：SelectorLayout 只读 chips（fieldAnotherValue） */
  @Builder
  pickerView(field: TodoDetailField) {
    if (TodoDetailView.pickerTexts(field).length === 0) {
      Text('---')
        .fontSize(16)
        .fontColor($r('app.color.common_color_1'))
    } else {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(TodoDetailView.pickerTexts(field), (text: string, index: number) => {
          Text(text)
            .fontSize(14)
            .fontColor($r('app.color.common_color_1'))
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .borderRadius(3)
            .border({ width: 0.5, color: $r('app.color.common_color_5') })
            .margin({ right: 6, bottom: 6 })
        }, (text: string, index: number) => index.toString() + text)
      }
      .width('100%')
    }
  }

  /** widget/b.java n() L123-133：附件列表（"附件"标签 80vp + 文件名/大小） */
  @Builder
  attachSection() {
    Row() {
      Text('附件')
        .fontSize(16)
        .fontColor($r('app.color.common_color_3'))
        .width(80)
        .margin({ right: 12 })
      Column() {
        ForEach(this.attaches, (attach: OaWorkApplyAttach, index: number) => {
          Row() {
            Image(this.fileIcon(attach.realFileName))
              .width(16)
              .height(16)
              .margin({ right: 4 })
            Text(attach.realFileName + (attach.fileSize === '' ? '' : ' ' + attach.fileSize))
              .fontSize(16)
              .fontColor($r('app.color.mobile_campus_primary_color_default'))
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .margin({ bottom: 8 })
          .alignItems(VerticalAlign.Center)
          .hoverEffect(HoverEffect.Highlight)
          .onClick(() => {
            this.openAttach(attach);
          })
        }, (attach: OaWorkApplyAttach, index: number) => index.toString() + attach.wfOrUnid + attach.downloadUrl)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 15, bottom: 3 })
    .alignItems(VerticalAlign.Top)
    .backgroundColor($r('app.color.white'))
  }

  /** ProcedureLayout（H3 L723-740）：无节点不渲染 */
  @Builder
  flowSection() {
    if (this.flowRows.length > 0) {
      Column() {
        ForEach(this.flowRows, (row: TodoFlowRow, index: number) => {
          this.flowRow(row)
        }, (row: TodoFlowRow, index: number) => index.toString() + row.nodeName + row.userName)
        Row()
          .width('100%')
          .height(8)
          .backgroundColor($r('app.color.common_color_6'))
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .backgroundColor($r('app.color.white'))
    }
  }

  /** TimelineLayout 节点行（同 WorkApplyDetailPage.flowRow 的源码等价实现） */
  @Builder
  flowRow(row: TodoFlowRow) {
    Row() {
      Image(row.current ? $r('app.media.mobile_campus_oa_circle_green')
        : $r('app.media.mobile_campus_oa_circle_grey'))
        .width(15)
        .height(15)
        .margin({ left: 15, right: 6 })
      Column() {
        Row() {
          Text(row.nodeName)
            .fontSize(10)
            .fontColor($r('app.color.white'))
            .padding({ left: 13, right: 9, top: 2, bottom: 2 })
            .backgroundImage(row.current ? $r('app.media.mobile_campus_oa_greenbox_9')
              : $r('app.media.mobile_campus_oa_greybox'))
            .backgroundImageSize(ImageSize.Cover)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Blank()
          if (row.date !== '') {
            Text(row.date)
              .fontSize(12)
              .fontColor($r('app.color.common_color_3'))
              .margin({ left: 8 })
          }
        }
        .width('100%')
        .margin({ top: 6 })
        if (row.userName !== '') {
          Text(row.userName)
            .fontSize(15)
            .fontColor($r('app.color.common_color_1'))
            .margin({ top: 2 })
        }
        if (row.career !== '') {
          Text(row.career)
            .fontSize(15)
            .fontColor($r('app.color.common_color_3'))
            .margin({ top: 2 })
        }
        if (row.remark !== '') {
          Text(row.remark)
            .fontSize(15)
            .fontColor($r('app.color.mobile_campus_primary_color_default'))
            .margin({ top: 2 })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ right: 12 })
    }
    .width('100%')
    .padding({ top: 8, bottom: 12 })
    .alignItems(VerticalAlign.Top)
  }

  /** 底部叠层（XML L162-195）：12dp 渐变条 + 处理流程 + 传阅 */
  @Builder
  bottomBar() {
    Column() {
      Row()
        .width('100%')
        .height(12)
        .linearGradient({ angle: 90, colors: [['#1a000000', 0.0], ['#0dffffff', 1.0]] })
      if (this.handleVisible) {
        Text('处理流程')
          .fontSize(17)
          .fontColor('#1b68b7')
          .textAlign(TextAlign.Center)
          .width('100%')
          .padding({ top: 10, bottom: 10 })
          .backgroundColor($r('app.color.white'))
          .hoverEffect(HoverEffect.Highlight)
          .onClick(() => {
            this.openProcedure();
          })
      }
      if (this.circulateVisible) {
        Text('传阅')
          .fontSize(17)
          .fontColor('#1b68b7')
          .textAlign(TextAlign.Center)
          .width('100%')
          .padding({ top: 10, bottom: 10 })
          .backgroundColor($r('app.color.white'))
          .hoverEffect(HoverEffect.Highlight)
          .onClick(() => {
            this.openCirculate();
          })
      }
    }
    .width('100%')
    .padding({ bottom: this.avoidAreaBottomVp })
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('app.color.white'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  @Builder
  errorState() {
    Column() {
      EmptyView({ tipText: this.loadErrMsg === '' ? '加载失败，点击重试' : this.loadErrMsg })
    }
    .width('100%')
    .layoutWeight(1)
    .onClick(() => {
      this.fetchDetail();
    })
  }

  @Builder
  emptyState() {
    Column() {
      EmptyView({ tipText: '暂无数据' })
    }
    .width('100%')
    .layoutWeight(1)
    .onClick(() => {
      this.fetchDetail();
    })
  }

  /** widget/c.java q() L179-206：按扩展名映射已有 mipmap 资源 */
  private fileIcon(name: string): Resource {
    const lower: string = name.toLowerCase();
    if (lower.endsWith('.doc') || lower.endsWith('.docx')) {
      return $r('app.media.mobile_campus_oa_word');
    }
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.bmp') ||
      lower.endsWith('.gif') || lower.endsWith('.png')) {
      return $r('app.media.mobile_campus_oa_pic');
    }
    if (lower.endsWith('.ppt') || lower.endsWith('.pptx')) {
      return $r('app.media.mobile_campus_oa_ppt');
    }
    if (lower.endsWith('.pdf')) {
      return $r('app.media.mobile_campus_oa_pdf');
    }
    if (lower.endsWith('.mp3')) {
      return $r('app.media.mobile_campus_oa_music');
    }
    if (lower.endsWith('.zip') || lower.endsWith('.rar')) {
      return $r('app.media.mobile_campus_oa_zip');
    }
    if (lower.endsWith('.txt')) {
      return $r('app.media.mobile_campus_oa_text');
    }
    if (lower.endsWith('.xls') || lower.endsWith('.xlsx')) {
      return $r('app.media.mobile_campus_oa_excel');
    }
    return $r('app.media.mobile_campus_oa_moren');
  }
}
