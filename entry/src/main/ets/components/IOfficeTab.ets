import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { IOfficeApi } from '../network/IOfficeApi';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { LoginSession } from '../network/LoginSession';
import { Constants } from '../data/Constants';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { LoadingView } from './LoadingView';
import {
  IOfficeAppBean,
  IOfficeList,
  IOfficeMessageItem,
  IOfficeMessageSection,
  IOfficeNewsItem,
  IOfficeNewsSection,
  IOfficeRepairItem,
  IOfficeRepairSection,
  IOfficeTodoItem,
  IOfficeTodoSection
} from '../model/IOfficeModel';

/**
 * LX=1 原生 YYID → manifest action sdgy_<yyid> 对应的 HAP 原生页。
 * 依据：AndroidManifest intent-filter（sdgy_todoitem→TodoLaunchActivity、sdgy_toreaditem→
 * TodoLaunchReadActivity、sdgy_invoice→ReceiptAssistActivity、sdgy_meetingPlan→MeetingActivity、
 * sdgy_myLibrary→MobileCampusReadingLaunchActivity、sdgy_ydxyUnionTodo→UnifyTodoActivity 等），
 * 与 Index.ets YYID_ROUTES / AppSearchPage nativeMap 同口径。
 */
const IOFFICE_NATIVE_ROUTES: Map<string, string> = new Map([
  ['timetable', 'pages/SchedulePage'],
  ['score', 'pages/ScoreHistoryPage'],
  ['cjcxjsb', 'pages/ScorePage'],
  ['mylibrary', 'pages/ReadingPage'],
  ['campusview', 'pages/SchoolSceneryPage'],
  ['schoolintro', 'pages/SchoolSituationPage'],
  ['schoolmap', 'pages/SchoolMapPage'],
  ['address_book', 'pages/ContactPage'],
  ['contact', 'pages/ContactPage'],
  ['studyreport', 'pages/StudyReportPage'],
  ['schedule', 'pages/ScheduleMainActivity'],
  ['news', 'pages/NewsPage'],
  ['meeting', 'pages/MeetingPage'],
  ['meetingplan', 'pages/MeetingPage'],
  ['exam', 'pages/ExamPage'],
  ['attendance', 'pages/AttendancePage'],
  ['supervise', 'pages/SupervisePage'],
  ['workapply', 'pages/WorkApplyPage'],
  ['receipt', 'pages/ReceiptListPage'],
  ['invoice', 'pages/ReceiptAssistPage'],
  ['market', 'pages/MarketPage'],
  ['inspection', 'pages/InspectionRecordPage'],
  ['dormitorycheck', 'pages/InspectionRecordPage'],
  ['todoitem', 'pages/TodoPage'],
  ['toreaditem', 'pages/TodoReadPage'],
  ['ydxyuniontodo', 'pages/UnifyTodoPage'],
  ['ydxyunioninfo', 'pages/UnifyNotificationPage']
]);

/**
 * I办公 Tab — 源码级翻译 module/main/view/IOfficeFragment.java（695 行）。
 *
 * 【数据】g2() L591-L597 → presenter module/main/h/a.java i() → module/main/g/b.java U0：
 *   POST /mobileapi_ydxy/api/homepageModule/getOffice（body 加密 "{}"）→ IOfficeList。
 *   2027-01-02 实测本校学生账号返回 code=0 data="{}"（七分区全 null）→ 整页空态。
 * 【渲染顺序】Z1() L423-L433：TODO → SWZX → DAIYUE → SEEYONCOORDINATION → SEEYONNOTICE →
 *   REPAIR → MESSAGE；分区为 null 即跳过（f2/e2/b2/a2/d2/c2 的 null return）。
 * 【区块】
 *   - TODO/SWZX/DAIYUE（f2/e2/b2）：CommonTitleAdapter（icon todolist + YYMC + "更多"），
 *     空列表 mobile_campus_view_todo_empty「暂无待办事务」，列表 TodoItemAdapter
 *     （subject/startTime/processName，TOTAL>=10 首条覆盖“数据多于10条，麻烦尽快处理”提示）。
 *   - SEEYONCOORDINATION/SEEYONNOTICE（a2）：标题无“更多”；NEWSLIST 空显示
 *     mobile_campus_view_main_empty；非空 MainNewsAdapter 按 STYLE 控制图/副标题/时间；
 *     末尾恒有「查看更多」MainMoreAdapter。
 *   - REPAIR（d2）：WHTL 学校特有「快 速 报 修」与 3 条截断；空列表非 WHTL 显示
 *     「无维修单，一切运转正常」；TOTAL>=3 首条覆盖“维修单多于3条，麻烦尽快处理”提示。
 *   - MESSAGE（c2）：空「暂无事务处理」；列表 MessageItemAdapter（SUBTITLE 空回退“通知”，
 *     TYPE="1" 蓝色否则红色，末条隐藏分割线）。
 * 【点击】K1 → module/app/util/a.java AppRouterUtils.f：
 *   LX=1 原生 YYID（sdgy_<yyid>）映射；LX=2/8 轻应用 springboard/单点；LX=4/6 h5 直载；
 *   LX=15 网页；LX=16 消息详情；TODO 条目另走 /todo/detail（HAP EditTodoDetailPage）。
 * 【状态】MultiStateView：content / empty（B1）/ error；下拉刷新 g2()；滚动超 1/3 屏显示回顶按钮。
 */
@Component
export struct IOfficeTab {
  /** MultiStateView：loading / content / empty / error */
  @State viewState: string = 'loading';
  @State office: IOfficeList = new IOfficeList();
  @State refreshing: boolean = false;
  /** TodoItemAdapter.f16765a（静态，关闭后本进程不再提示） */
  @State todoRemindDismissed: boolean = false;
  /** RepairItemAdapter.f16712a（同上） */
  @State repairRemindDismissed: boolean = false;
  @State showTop: boolean = false;
  @StorageProp('currentBreakpoint') currentBreakpoint: string = 'sm';
  @StorageProp('heightBreakpoint') heightBreakpoint: string = 'lg';
  @StorageProp('isLandscape') isLandscape: boolean = false;
  @StorageProp('isCompactHeight') isCompactHeight: boolean = false;
  @StorageProp('avoidAreaBottomVp') avoidAreaBottomVp: number = 0;
  @StorageProp('windowHeightVp') windowHeightVp: number = 780;
  /** 可选刷新钩子：Index.onPageShow 置位即可等价 APK onActivityResult(3417)→g2() */
  @StorageLink('ioffice_refresh_tick') @Watch('onRefreshTick') refreshTick: number = 0;
  private scroller: Scroller = new Scroller();

  private useSideRail(): boolean {
    return BreakpointSystem.shouldUseSideRail(
      this.currentBreakpoint,
      this.heightBreakpoint,
      this.isLandscape
    );
  }

  aboutToAppear(): void {
    this.loadOffice(false);
  }

  /** 返回本页时由 Index 置位的刷新钩子（不置位则不触发） */
  private onRefreshTick(): void {
    if (this.refreshTick > 0 && this.viewState === 'content') {
      this.loadOffice(true);
    }
  }

  /** g2()：getOffice；isRefresh 对应 PullToRefreshLayout.f.a() */
  private loadOffice(isRefresh: boolean): void {
    if (isRefresh) {
      this.refreshing = true;
    } else {
      this.viewState = 'loading';
    }
    IOfficeApi.getOffice()
      .then((response: ApiResponse<IOfficeList>) => {
        if (response.code === 1000) {
          // 登录失效统一层已 toast + 清会话 + 跳登录（HttpClient.bizRequest）
          this.refreshing = false;
          if (this.viewState === 'loading') {
            this.viewState = 'empty';
          }
          return;
        }
        if (response.code !== 0) {
          this.refreshing = false;
          if (this.viewState === 'content') {
            this.toast('网络异常，请稍后重试');
          } else {
            this.viewState = 'error';
          }
          return;
        }
        this.office = response.data;
        this.viewState = response.data.hasSection() ? 'content' : 'empty';
        this.refreshing = false;
        this.updateTopButton();
      })
      .catch((error: BusinessError) => {
        ApiService.logError('IOffice getOffice fail: ' + error.message);
        this.refreshing = false;
        if (this.viewState !== 'content') {
          this.viewState = 'error';
        }
      });
  }

  private bottomPadding(): number {
    return this.useSideRail() ?
      Math.max(16, this.avoidAreaBottomVp + 16) : Math.max(92, this.avoidAreaBottomVp + 76);
  }

  /** g.onScrolled：滚动超过 1/3 屏高显示 imgTop；回到顶部隐藏 */
  private updateTopButton(): void {
    const offset = this.scroller.currentOffset();
    this.showTop = this.viewState === 'content' && offset.yOffset > this.windowHeightVp / 3;
  }

  private scrollToTop(): void {
    this.scroller.scrollTo({ xOffset: 0, yOffset: 0, animation: { duration: 300, curve: Curve.EaseOut } });
    this.showTop = false;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  // ===== 点击路由（AppRouterUtils.f 分流，LX 空直接 return）=====

  private routeApp(yyid: string, lx: string, yymc: string, url: string): void {
    const bean: IOfficeAppBean = new IOfficeAppBean();
    bean.YYID = yyid;
    bean.LX = lx;
    bean.YYMC = yymc;
    bean.URL = url;
    this.routeAppBean(bean);
  }

  /** LX=1 原生 YYID → manifest action sdgy_<yyid> 对应的 HAP 原生页 */
  private nativeRoute(yyidRaw: string): string {
    let yyid: string = yyidRaw.toLowerCase();
    // AppRouterUtils.g()：带 _ydxyUnionTodo/_ydxyUnionInfo 后缀时取末段作为原生 action
    if (yyid.endsWith('_ydxyuniontodo') || yyid.endsWith('_ydxyunioninfo')) {
      yyid = yyid.substring(yyid.lastIndexOf('_') + 1);
    }
    const route: string | undefined = IOFFICE_NATIVE_ROUTES.get(yyid);
    return route === undefined ? '' : route;
  }

  /** AppRouterUtils.f()：按 LX 分流 */
  private routeAppBean(bean: IOfficeAppBean): void {
    const lx: string = bean.LX;
    if (lx === '') {
      // 源码 f()：LX 为空仅埋点后 return，不跳转
      return;
    }
    if (lx === '16') {
      const params: Record<string, Object> = {
        'channelCode': '',
        'xlh': '',
        'title': bean.xxTitle,
        'sendTime': bean.xxTime,
        'content': bean.xxContent,
        'sendBy': bean.xxSender
      };
      router.pushUrl({ url: 'pages/EmcMessageDetailPage', params: params });
      return;
    }
    if (lx === '15') {
      if (bean.URL === '') {
        this.toast('暂无访问地址');
        return;
      }
      router.pushUrl({
        url: 'pages/WebViewPage',
        params: { navigationBarTitle: bean.YYMC, url: bean.URL, isZoom: false }
      });
      return;
    }
    if (lx === '5') {
      this.toast('请先安装应用');
      return;
    }
    if (lx === '7') {
      this.toast('程序猿正在加班加点赶功能');
      return;
    }
    if (lx === '1') {
      this.routeNative(bean);
      return;
    }
    if (lx === '4' || lx === '6') {
      this.openLight(bean, true);
      return;
    }
    this.openLight(bean, false);
  }

  /** g()：原生 action sdgy_<yyid>；未映射则回退 springboard（等价 ActivityNotFound） */
  private routeNative(bean: IOfficeAppBean): void {
    const route: string = this.nativeRoute(bean.YYID);
    if (route !== '') {
      router.pushUrl({ url: route });
      return;
    }
    if (bean.YYID !== '') {
      this.openLight(bean, false);
      return;
    }
    this.toast('程序猿正在加班加点赶功能');
  }

  /** X5LightActivity：h5=true 为 j() 直载分支；否则 i()/g() springboard 或 LX=8 单点 */
  private openLight(bean: IOfficeAppBean, h5: boolean): void {
    const params: Record<string, Object> = {
      'title': bean.YYMC,
      'url': bean.URL,
      'yyid': bean.YYID,
      'lx': bean.LX
    };
    if (h5) {
      params['h5'] = '1';
    }
    router.pushUrl({ url: 'pages/LightAppPage', params: params });
  }

  /** TODO 条目：appid 必须 ydbg，否则 toast；bundle{mainBean, type:"db"} → /todo/detail */
  private openTodoDetail(item: IOfficeTodoItem): void {
    if (item.appid === '' || item.appid !== 'ydbg') {
      this.toast('移动端暂不支持该流程，请移动到电脑端进行操作');
      return;
    }
    const params: Record<string, Object> = {
      'type': 'db',
      'docUnid': item.orUnid,
      'processId': item.processId,
      'subject': item.subject,
      'hj': item.hj,
      'startTime': item.startTime,
      'addName': item.addName_cn,
      'nodeName': item.nodeName,
      'currentnodeid': '',
      'authorCn': item.author_cn
    };
    router.pushUrl({ url: 'pages/EditTodoDetailPage', params: params });
  }

  /** MESSAGE 条目：URL 非空走 AppBean；isEmc=1 或 EXT 缺 LX 走消息详情 */
  private onMessageClick(item: IOfficeMessageItem): void {
    if (item.URL !== '') {
      this.routeApp(item.YYID, item.LX, item.YYMC, item.URL);
      return;
    }
    if (item.isEmc === 1) {
      this.openEmcDetail(item, false);
      return;
    }
    if (item.EXT === null || item.EXT.LX === '') {
      this.openEmcDetail(item, true);
      return;
    }
    this.routeAppBean(item.EXT);
  }

  /** i2()：bundle{channelCode, xlh, title, SENDTIME(+CONTENT/SENDBY)} → /main/notification_detail */
  private openEmcDetail(item: IOfficeMessageItem, withContent: boolean): void {
    const params: Record<string, Object> = {
      'channelCode': item.channelCode,
      'xlh': item.XLH,
      'title': item.TITLE,
      'sendTime': item.SENDTIME
    };
    if (withContent) {
      params['content'] = item.CONTENT;
      params['sendBy'] = item.SENDBY;
    }
    router.pushUrl({ url: 'pages/EmcMessageDetailPage', params: params });
  }

  /** NEWSLIST 条目：j() 先 setYYID(分区 YYID) 再 a.f(appBean) */
  private onNewsItemClick(section: IOfficeNewsSection, item: IOfficeNewsItem): void {
    const bean: IOfficeAppBean = new IOfficeAppBean();
    bean.YYID = section.YYID;
    bean.LX = item.LX;
    bean.YYMC = item.YYMC;
    bean.URL = item.URL;
    this.routeAppBean(bean);
  }

  /** 维修「快 速 报 修」：o()/p() → appInfo{URL=ADDREPAIR} + h5=true → /app/x5light */
  private openRepairAdd(section: IOfficeRepairSection): void {
    const bean: IOfficeAppBean = new IOfficeAppBean();
    bean.YYID = section.YYID;
    bean.LX = section.LX;
    bean.YYMC = section.YYMC;
    bean.URL = section.ADDREPAIR;
    bean.OPENAPPLICATION = section.OPENAPPLICATION;
    this.openLight(bean, true);
  }

  private isWhtl(): boolean {
    return LoginSession.schoolId === 'WHTL';
  }

  /** d2()：WHTL 学校最多展示 3 条 */
  private repairShownItems(section: IOfficeRepairSection): IOfficeRepairItem[] {
    if (this.isWhtl() && section.REPAIRDATA.length > 3) {
      return section.REPAIRDATA.slice(0, 3);
    }
    return section.REPAIRDATA;
  }

  private repairIsLast(section: IOfficeRepairSection, index: number): boolean {
    return index === this.repairShownItems(section).length - 1;
  }

  private todoItems(section: IOfficeTodoSection, mode: string): IOfficeTodoItem[] {
    return mode === 'todo' ? section.TODODATA : section.SWZXDATA;
  }

  private todoReminderVisible(index: number, total: number): boolean {
    return index === 0 && total >= 10 && !this.todoRemindDismissed;
  }

  private repairReminderVisible(index: number, total: number): boolean {
    return index === 0 && total >= 3 && !this.repairRemindDismissed;
  }

  /** MainNewsView.setData STYLE 可见性矩阵（str2 恒为 "2"） */
  private newsShowImage(style: string): boolean {
    return style !== '3' && style !== '4' && style !== '7';
  }

  private newsShowSubtitle(style: string): boolean {
    return style !== '2' && style !== '7';
  }

  private newsShowTime(style: string): boolean {
    if (style === '7') {
      return true;
    }
    return style !== '1' && style !== '2' && style !== '3' && style !== '4';
  }

  /** MessageItemAdapter.g()：TYPE="1" 蓝，其余红 */
  private messageTagColor(type: string): string {
    return type === '1' ? '#337CED' : '#FF6767';
  }

  // ===== UI（CommonTitleAdapter / 各 item adapter 1:1）=====

  @Builder
  sectionHeader(icon: Resource, title: string, hasMore: boolean, onMore: () => void) {
    Row() {
      Image(icon)
        .width(18)
        .height(18)
      Text(title)
        .fontSize(16)
        .fontColor($r('app.color.common_color_1'))
        .margin({ left: 8, right: 8 })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Blank()
      if (hasMore) {
        Text('更多')
          .fontSize(14)
          .fontColor($r('app.color.common_color_3'))
          .padding({ left: 4, top: 4, bottom: 4 })
          .onClick(() => {
            onMore();
          })
      }
    }
    .width('100%')
    .padding({ left: 15, right: 16, top: 13, bottom: 13 })
    .backgroundColor($r('app.color.white'))
    .margin({ top: 9 })
  }

  /** mobile_campus_view_todo_empty / message_empty：短横线 + 16fp #8f9faf 文案 */
  @Builder
  lineEmpty(text: string) {
    Row() {
      Row()
        .width(14)
        .height(1)
        .backgroundColor('#8F9FAF')
      Text(text)
        .fontSize(16)
        .fontColor('#8F9FAF')
        .margin({ left: 15, right: 15 })
      Row()
        .width(14)
        .height(1)
        .backgroundColor('#8F9FAF')
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .padding({ top: 25, bottom: 25 })
    .backgroundColor($r('app.color.white'))
  }

  /** mobile_campus_blue_todo_remind：#5387bc，右上/左下/右下 100dp 圆角 */
  @Builder
  reminderBar(text: string, onClose: () => void) {
    Row() {
      Image($r('app.media.mobile_campus_office_notice'))
        .width(16)
        .height(16)
      Text(text)
        .fontSize(15)
        .fontColor($r('app.color.white'))
        .padding({ top: 7.5, bottom: 7.5 })
        .margin({ left: 8 })
      Image($r('app.media.mobile_campus_office_close'))
        .width(14)
        .height(14)
        .margin({ left: 15, right: 15 })
        .onClick(() => {
          onClose();
        })
    }
    .padding({ left: 15 })
    .backgroundColor('#5387BC')
    .borderRadius({ topLeft: 0, topRight: 100, bottomLeft: 100, bottomRight: 100 })
    .margin({ left: 15 })
  }

  /** f2(TODO)/e2(SWZX)/b2(DAIYUE) 共用：标题 + 空态/列表 */
  @Builder
  todoListSection(section: IOfficeTodoSection, mode: string) {
    Column() {
      this.sectionHeader($r('app.media.mobile_campus_office_icon_todolist'), section.YYMC, true, (): void => {
        if (mode === 'todo') {
          this.routeApp(section.YYID, '1', '', '');
        } else {
          this.routeApp(section.YYID, section.LX, section.YYMC, section.URL);
        }
      })
      if (this.todoItems(section, mode).length === 0) {
        this.lineEmpty('暂无待办事务')
      } else {
        ForEach(this.todoItems(section, mode), (item: IOfficeTodoItem, index: number) => {
          this.todoItemView(item, index, section, mode)
        }, (item: IOfficeTodoItem, index: number): string => {
          return mode + '_' + index + '_' + item.orUnid + '_' + item.subject;
        })
      }
    }
    .width('100%')
  }

  /** mobile_campus_view_todo_item：subject / startTime / processName / 右箭头 */
  @Builder
  todoItemView(item: IOfficeTodoItem, index: number, section: IOfficeTodoSection, mode: string) {
    Stack({ alignContent: Alignment.TopStart }) {
      this.todoItemRow(item, index, section, mode)
      if (this.todoReminderVisible(index, section.TOTAL)) {
        this.reminderBar('数据多于10条，麻烦尽快处理', (): void => {
          this.todoRemindDismissed = true;
        })
      }
    }
    .width('100%')
  }

  /** TodoItemAdapter 行内容；提醒覆盖期间 llContainer 不可点击 */
  @Builder
  todoItemRow(item: IOfficeTodoItem, index: number, section: IOfficeTodoSection, mode: string) {
    Row() {
      Column() {
        Text(item.subject)
          .fontSize(14)
          .fontColor($r('app.color.common_color_1'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row() {
          Text(item.startTime)
            .fontSize(12)
            .fontColor('#808080')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(item.processName)
            .fontSize(12)
            .fontColor('#808080')
            .margin({ left: 36 })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .margin({ top: 6 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Image($r('app.media.mobile_campus_office_arrow'))
        .width(10)
        .height(16)
        .margin({ left: 24, right: 15 })
    }
    .width('100%')
    .padding({ left: 15, top: 6, bottom: 6 })
    .backgroundColor($r('app.color.white'))
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      if (this.todoReminderVisible(index, section.TOTAL)) {
        return;
      }
      if (mode === 'todo') {
        this.openTodoDetail(item);
      } else {
        this.routeApp(section.YYID, item.lx === '' ? section.LX : item.lx,
          section.YYMC, item.url === '' ? section.URL : item.url);
      }
    })
  }

  /** d2(REPAIR)：标题 + 空态/卡片列表 */
  @Builder
  repairSection(section: IOfficeRepairSection) {
    Column() {
      this.sectionHeader($r('app.media.mobile_campus_office_icon_toolbox'), section.YYMC, true, (): void => {
        this.routeApp(section.YYID, section.LX, section.YYMC, section.URL);
      })
      if (section.REPAIRDATA.length === 0) {
        this.repairEmptyView(section)
      } else {
        ForEach(this.repairShownItems(section), (item: IOfficeRepairItem, index: number) => {
          this.repairItemView(item, index, section)
        }, (item: IOfficeRepairItem, index: number): string => {
          return 'repair_' + index + '_' + item.ID;
        })
      }
    }
    .width('100%')
  }

  /** mobile_campus_view_repaire_empty(_whtl)：#f5f7fa 圆角块 + 「无维修单，一切运转正常」 */
  @Builder
  repairEmptyView(section: IOfficeRepairSection) {
    Column() {
      Column() {
        Image($r('app.media.mobile_campus_office_icon_like'))
          .width(36)
          .height(36)
        Row() {
          Row()
            .width(14)
            .height(1)
            .backgroundColor('#8F9FAF')
          Text('无维修单，一切运转正常')
            .fontSize(16)
            .fontColor('#8F9FAF')
            .margin({ left: 15, right: 15 })
          Row()
            .width(14)
            .height(1)
            .backgroundColor('#8F9FAF')
        }
        .margin({ top: 12 })
      }
      .width('100%')
      .height(132)
      .justifyContent(FlexAlign.Center)
      .borderRadius(6)
      .backgroundColor('#F5F7FA')
      if (this.isWhtl()) {
        this.repairAddButton(section)
      }
    }
    .width('100%')
    .padding({ left: 15, right: 15, top: 12, bottom: 20 })
    .backgroundColor($r('app.color.white'))
  }

  /** 「快 速 报 修」：16sp 主色 + #f5f7fa 6dp 圆角 */
  @Builder
  repairAddButton(section: IOfficeRepairSection) {
    Text('快 速 报 修')
      .fontSize(16)
      .fontColor($r('app.color.mobile_campus_primary_color_default'))
      .textAlign(TextAlign.Center)
      .width('100%')
      .padding({ top: 10, bottom: 10 })
      .borderRadius(6)
      .backgroundColor('#F5F7FA')
      .margin({ top: 5 })
      .onClick(() => {
        this.openRepairAdd(section);
      })
  }

  /** mobile_campus_view_repair_item：问题描述 + 67dp 图 + 姓名/地点 */
  @Builder
  repairItemView(item: IOfficeRepairItem, index: number, section: IOfficeRepairSection) {
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        this.repairCard(item, index, section)
        if (this.repairReminderVisible(index, section.TOTAL)) {
          this.reminderBar('维修单多于3条，麻烦尽快处理', (): void => {
            this.repairRemindDismissed = true;
          })
        }
      }
      .width('100%')
      if (this.isWhtl() && this.repairIsLast(section, index)) {
        this.repairAddButton(section)
      }
    }
    .width('100%')
    .padding({ left: 15, right: 15, top: 12, bottom: 12 })
  }

  /** RepairItemAdapter 卡片（#f5f7fa 6dp 圆角）；提醒覆盖期间 rlContainer 不可点击 */
  @Builder
  repairCard(item: IOfficeRepairItem, index: number, section: IOfficeRepairSection) {
    Column() {
      Text(item.PROBLEMDESC)
        .fontSize(17)
        .fontColor($r('app.color.common_color_1'))
        .width('100%')
      Row() {
        this.repairImage(item)
        this.repairMeta(item)
      }
      .alignItems(VerticalAlign.Top)
      .margin({ top: 16 })
    }
    .width('100%')
    .padding({ left: 15, right: 15, top: 16, bottom: 16 })
    .borderRadius(6)
    .backgroundColor('#F5F7FA')
    .onClick(() => {
      if (this.repairReminderVisible(index, section.TOTAL)) {
        return;
      }
      this.routeApp(section.YYID, item.LX, section.YYMC, item.URL);
    })
  }

  /** RepairItemAdapter.h：netconstant.d.c() + IMAGESURL（Glide 占位 mobile_campus_office_img_default） */
  @Builder
  repairImage(item: IOfficeRepairItem) {
    if (item.IMAGESURL === '') {
      Image($r('app.media.mobile_campus_office_img_default'))
        .width(67)
        .height(67)
        .objectFit(ImageFit.Cover)
    } else {
      Image(Constants.SOCKET_HOST + item.IMAGESURL)
        .width(67)
        .height(67)
        .objectFit(ImageFit.Cover)
        .alt($r('app.media.mobile_campus_office_img_default'))
    }
  }

  /** tvName/tvLocation：用户/地点图标 + 15fp #5c5c5c */
  @Builder
  repairMeta(item: IOfficeRepairItem) {
    Column() {
      Row() {
        Image($r('app.media.mobile_campus_office_icon_user'))
          .width(15)
          .height(15)
        Text(item.NAME)
          .fontSize(15)
          .fontColor('#5C5C5C')
          .margin({ left: 8 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      Row() {
        Image($r('app.media.mobile_campus_office_icon_location'))
          .width(15)
          .height(15)
        Text(item.PLACE)
          .fontSize(15)
          .fontColor('#5C5C5C')
          .margin({ left: 8 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .margin({ top: 12 })
    }
    .alignItems(HorizontalAlign.Start)
    .margin({ left: 12 })
  }

  /** a2(SEEYONCOORDINATION/SEEYONNOTICE)：标题无“更多” + 资讯列表 + 恒显“查看更多” */
  @Builder
  newsSection(section: IOfficeNewsSection) {
    Column() {
      this.sectionHeader($r('app.media.mobile_campus_office_icon_todolist'), section.YYMC, false, (): void => {
      })
      if (section.NEWSLIST.length === 0) {
        this.newsEmptyView()
      } else {
        ForEach(section.NEWSLIST, (item: IOfficeNewsItem, index: number) => {
          this.newsItemView(section, item)
        }, (item: IOfficeNewsItem, index: number): string => {
          return 'news_' + index + '_' + item.TITLE;
        })
      }
      this.newsMoreRow(section)
    }
    .width('100%')
  }

  /** MainEmptyView：mobile_campus_page_empty 200×120dp + 空文案（XML 文案为空） */
  @Builder
  newsEmptyView() {
    Column() {
      Image($r('app.media.mobile_campus_page_empty'))
        .width(200)
        .height(120)
        .objectFit(ImageFit.Cover)
    }
    .width('100%')
    .padding({ top: 5, bottom: 5 })
    .backgroundColor($r('app.color.white'))
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    Divider()
      .strokeWidth(1)
      .color($r('app.color.common_color_6'))
  }

  /** mobile_campus_view_main_news + MainNewsView STYLE 矩阵（标题 17fp/副标题 14fp） */
  @Builder
  newsItemView(section: IOfficeNewsSection, item: IOfficeNewsItem) {
    Row() {
      if (this.newsShowImage(section.STYLE)) {
        this.newsImage(item)
      }
      this.newsTextColumn(section, item)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .backgroundColor($r('app.color.white'))
    .onClick(() => {
      this.onNewsItemClick(section, item);
    })
  }

  /** MainNewsView imgNews：72dp 方图，占位 mobile_campus_main_new_default */
  @Builder
  newsImage(item: IOfficeNewsItem) {
    if (item.PICTURE === '') {
      Image($r('app.media.mobile_campus_main_new_default'))
        .width(72)
        .height(72)
        .objectFit(ImageFit.Cover)
        .margin({ top: 8, bottom: 8, left: 12, right: 12 })
    } else {
      Image(item.PICTURE)
        .width(72)
        .height(72)
        .objectFit(ImageFit.Cover)
        .alt($r('app.media.mobile_campus_main_new_default'))
        .margin({ top: 8, bottom: 8, left: 12, right: 12 })
    }
  }

  /** tvTitle/tvSubTitle/tvTime + 底部分割线（STYLE 控制可见性） */
  @Builder
  newsTextColumn(section: IOfficeNewsSection, item: IOfficeNewsItem) {
    Column() {
      Text(item.TITLE)
        .fontSize(17)
        .fontColor($r('app.color.common_color_1'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 8, bottom: 8, right: 48 })
      if (this.newsShowSubtitle(section.STYLE)) {
        Text(item.SUBTITLE)
          .fontSize(14)
          .fontColor($r('app.color.common_color_3'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ bottom: 8, right: 48 })
      }
      if (this.newsShowTime(section.STYLE)) {
        Text(item.TIME)
          .fontSize(13)
          .fontColor($r('app.color.common_color_3'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ bottom: 8, right: 48 })
      }
      Divider()
        .strokeWidth(1)
        .color($r('app.color.common_color_6'))
    }
    .layoutWeight(1)
    .padding({ left: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  /** mobile_campus_view_main_more：「查看更多」15fp 主色 */
  @Builder
  newsMoreRow(section: IOfficeNewsSection) {
    Row() {
      Text('查看更多')
        .fontSize(15)
        .fontColor($r('app.color.mobile_campus_primary_color'))
        .width('100%')
        .height(44)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ left: 12, right: 12 })
    .backgroundColor($r('app.color.white'))
    .onClick(() => {
      this.routeApp(section.YYID, section.LX, section.YYMC, section.URL);
    })
  }

  /** c2(MESSAGE)：标题无“更多” + 空态/消息列表 */
  @Builder
  messageSection(section: IOfficeMessageSection) {
    Column() {
      this.sectionHeader($r('app.media.mobile_campus_office_icon_list'), section.YYMC, false, (): void => {
      })
      if (section.MESSAGEDATA.length === 0) {
        this.lineEmpty('暂无事务处理')
      } else {
        ForEach(section.MESSAGEDATA, (item: IOfficeMessageItem, index: number) => {
          this.messageItemView(item, index === section.MESSAGEDATA.length - 1)
        }, (item: IOfficeMessageItem, index: number): string => {
          return 'msg_' + index + '_' + item.XLH + '_' + item.TITLE;
        })
      }
    }
    .width('100%')
  }

  /** mobile_campus_view_message_item：tag(SUBTITLE/“通知”) + title + 箭头 + 分割线 */
  @Builder
  messageItemView(item: IOfficeMessageItem, isLast: boolean) {
    Column() {
      Row() {
        Text(item.SUBTITLE === '' ? '通知' : item.SUBTITLE)
          .fontSize(14)
          .fontColor(this.messageTagColor(item.TYPE))
          .width(40)
          .textAlign(TextAlign.Center)
          .border({ width: 1, color: this.messageTagColor(item.TYPE) })
          .borderRadius(3)
        Text(item.TITLE)
          .fontSize(17)
          .fontColor($r('app.color.black'))
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ left: 8 })
        Image($r('app.media.mobile_campus_office_arrow'))
          .width(10)
          .height(16)
          .margin({ left: 15, right: 15 })
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 15 })
      .alignItems(VerticalAlign.Center)
      if (!isLast) {
        Divider()
          .strokeWidth(1)
          .color($r('app.color.common_color_6'))
          .margin({ left: 15 })
      }
    }
    .width('100%')
    .height(60)
    .backgroundColor($r('app.color.white'))
    .onClick(() => {
      this.onMessageClick(item);
    })
  }

  /** Z1()：TODO → SWZX → DAIYUE → SEEYONCOORDINATION → SEEYONNOTICE → REPAIR → MESSAGE */
  @Builder
  contentView() {
    Column() {
      if (this.office.TODO !== null) {
        this.todoListSection(this.office.TODO, 'todo')
      }
      if (this.office.SWZX !== null) {
        this.todoListSection(this.office.SWZX, 'swzx')
      }
      if (this.office.DAIYUE !== null) {
        this.todoListSection(this.office.DAIYUE, 'daiyue')
      }
      if (this.office.SEEYONCOORDINATION !== null) {
        this.newsSection(this.office.SEEYONCOORDINATION)
      }
      if (this.office.SEEYONNOTICE !== null) {
        this.newsSection(this.office.SEEYONNOTICE)
      }
      if (this.office.REPAIR !== null) {
        this.repairSection(this.office.REPAIR)
      }
      if (this.office.MESSAGE !== null) {
        this.messageSection(this.office.MESSAGE)
      }
    }
    .width('100%')
    .padding({ bottom: this.bottomPadding() })
  }

  /** MultiStateView empty（CampusStateController.EMPTY：mobile_campus_page_empty） */
  @Builder
  emptyView() {
    Column() {
      Image($r('app.media.mobile_campus_page_empty'))
        .width(this.isCompactHeight ? 140 : 220)
        .height(this.isCompactHeight ? 114 : 180)
        .objectFit(ImageFit.Contain)
      Text('暂时没有内容，先去其他的吧~')
        .fontSize(this.isCompactHeight ? 15 : 18)
        .fontColor($r('app.color.menu_divider'))
        .margin({ top: this.isCompactHeight ? 12 : 24 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor($r('app.color.common_color_6'))
  }

  /** error_view：mobile_campus_page_error + 重试 */
  @Builder
  errorView() {
    Column() {
      Image($r('app.media.mobile_campus_page_error'))
        .width(160)
        .objectFit(ImageFit.Contain)
      Text('网络异常，请稍后重试')
        .fontSize(13)
        .fontColor('#B7B7B7')
        .margin({ top: 16 })
      Text('重试')
        .fontSize(14)
        .fontColor('#1B68B7')
        .padding({ left: 30, right: 30, top: 5, bottom: 5 })
        .margin({ top: 14 })
        .borderRadius(4)
        .border({ width: 1, color: '#1B68B7' })
        .onClick(() => {
          this.loadOffice(false);
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  /** MultiStateView 内容区：loading / error / empty / content；minHeight 保证空态撑满可下拉 */
  @Builder
  stateColumn() {
    Column() {
      if (this.viewState === 'loading') {
        Column() {
          LoadingView()
        }
        .width('100%')
        .height('100%')
      } else if (this.viewState === 'error') {
        Column() {
          this.errorView()
        }
        .width('100%')
        .height('100%')
      } else if (this.viewState === 'empty') {
        Column() {
          this.emptyView()
        }
        .width('100%')
        .height('100%')
      } else {
        this.contentView()
      }
    }
    .width('100%')
    .constraintSize({ minHeight: '100%' })
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Refresh({ refreshing: this.refreshing }) {
        Scroll(this.scroller) {
          this.stateColumn()
        }
        .width('100%')
        .height('100%')
        .align(Alignment.Top)
        .backgroundColor($r('app.color.common_color_6'))
        .onScroll((xOffset: number, yOffset: number) => {
          this.updateTopButton();
        })
      }
      .onRefreshing(() => {
        this.loadOffice(true);
      })
      if (this.showTop && this.viewState === 'content') {
        Image($r('app.media.mobile_campus_top'))
          .width(40)
          .height(40)
          .margin({ right: 8, bottom: this.bottomPadding() })
          .onClick(() => {
            this.scrollToTop();
          })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.common_color_6'))
  }
}
