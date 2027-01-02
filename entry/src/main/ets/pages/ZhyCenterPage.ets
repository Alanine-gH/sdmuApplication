import { display, router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { EmptyView } from '../components/EmptyView';
import { LoadingView } from '../components/LoadingView';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { ZhyApi } from '../network/ZhyApi';
import { ZhyBean, ZhyCenter, ZhyJumpButton, ZhyQuickApp, ZhyQuickNews } from '../model/ZhyModel';

/**
 * ZHY（迎新中心 / 智慧校园）— 源码级复刻 APK ZHYFragment（主页服务端 Tab ID=4）。
 *
 * 【源码证据】temp/jadx_final/sources/com/lysoft/android/report/mobile_campus/module/main/
 *   - view/MainFragmentV3.java L534-L545："4".equals(mainTab.ID) → ZHYFragment.W1(this)，
 *     Tab 标题取 mainTab.NAME（服务端 getHomeTab 下发），页面无 toolbar（Pure ViewPager 子页）；
 *   - view/ZHYFragment.java：
 *       L194-L198 S1() → this.n.T0(new a(ZhyBean.class))（首次加载 + 下拉刷新同入口）
 *       L56-L58  失败 f() → m(str2) 即 MultiStateView。error
 *       L42-L53  完成 b() → 停止下拉/加载，有 item 走内容态，无 item 走空态，再 g1()
 *       L179-L191 R1(bean)：先 center 胶囊宫格（T1）、再 jumpButton 四宫格（V1）、
 *                 最后逐 center 追加模块卡（U1，顺序与源码一致）
 *       L200-L206 T1 → ZhyCenterButtonAdapter（GridLayoutManager 3 列）
 *       L216-L225 V1 → ZhyFourCriterionAdapter（GridLayoutManager 4 列，仅当非空）
 *       L208-L214 U1 → CenterModuleAdapter（单模块卡）
 *   - 布局 mobile_campus_fragment_zhy.xml：PullToRefreshLayout + MultiStateView(loading/empty/error/content)
 *     + RecyclerView（background=@color/common_color_6 #F2F2F2）+ 右下回顶 ImageView(imgTop，
 *     android:visibility="gone" 且 ZHYFragment 全文件无 setVisibility → 恒隐藏，故 HAP 不渲染）；
 *   - 胶囊宫格 mobile_campus_view_main_zhy_center_button(_item).xml：
 *       RecyclerView 白底 + paddingL/R 5dp + paddingT 15dp；
 *       llRoot paddingL/R 5dp；llLayout gravity=center、paddingT/B 8dp、bl_corners_radius=30dp、
 *       bl_solid_color=#74acff（运行时被 colors[0] 覆盖）；ivIcon 20dp + marginR 8dp；
 *       tvContent 14sp bold white maxLines=1；
 *   - 四宫格 mobile_campus_view_main_zhy_four_criterion(_item).xml：白底 + paddingL/R 5dp + paddingT 15dp；
 *       tvContent 14sp #283163、gravity=center、paddingT/B 10dp、radius 8dp、solid=#19283163；
 *   - 模块卡 mobile_campus_view_main_center_module.xml（CenterModuleView）：
 *       rlBack radius12 + margin(10,10,10,-18) + paddingBottom 15，标题行 paddingL/R 12：
 *       ivTitleImage 20dp + tvTitle 16sp bold white + tvMore"更多" 16sp white + arrow_right_white；
 *       tvDescription 14sp white lineSpacingExtra 5dp paddingL/R 12；
 *       mRecyclerEnter（横向）marginT 15 marginB 8；
 *       llNewsBack radius12 + marginL/R 10 + marginBottom 10 + paddingT 23 / paddingB 10（默认色 #d5e6ff）；
 *       mRecyclerNews ≤3 条（CenterModuleView.setQuickNews L181-L184 subList(0,3)）；
 *       NewsAdapter/NewsItemAdapter：15sp 黑 maxLines1 padding(12,10)、分隔线 0.5dp color[2] marginH 10，
 *       末条 VLine INVISIBLE（NewsAdapter L72-L74 / NewsItemAdapter 不过滤末条）；
 *       QuickAppsAdapter L98-L108：item 宽 = count>3 ? (w-60)*5/17 : (w-60)/3，末项 +20dp、其余 +10dp；
 *       item 内：ivEnter 48dp marginT 16 + tvEnter 12sp bold 黑 lines2 marginT 15 marginB 5，白底 radius 12；
 *   - 点击分流 ZHYFragment L78-L140：
 *       CenterModuleClickType.MORE（tvMore）→ CenterDetailActivity，bundle{jsonStr=centerBean}；
 *       QUICK_APPS → app.util.a.f(AppBean{LX:"2",YYID:id,YYMC:name}) → LightApp springboard 免登；
 *       NEWS（quickNews 条目）→ app.util.a.k(activity,"",url) → AppBean{YYID:"xgma_yyid",LX:"4"}+h5 直载；
 *       胶囊宫格点击（L131-L138）→ CenterDetailActivity，bundle{jsonStr=centerBean}；
 *       四宫格点击（L112-L119）→ url 非空才 a.k(activity,"",url) 同上。
 *
 * 【HAP 适配说明】
 *   1. 导出 ZhyContent 组件：Index 的 ReportTab 第 4 子 Tab 直接挂载（APK 本身即 ViewPager 子页，无 toolbar）；
 *      ZhyCenterPage 作为独立路由页保留（main_pages.json 已注册），仅多包一层 TitleBar。
 *   2. rlBack 的 layout_marginBottom=-18dp（新闻区上提 18dp 叠在模块卡下缘）ArkUI 不支持负 margin，
 *      以降为 0 间距保真，其余尺寸/颜色/字号 1:1。
 *   3. GridLayoutManager 3/4 列 → Flex 换行 + 33.33%/25% 定宽（与 (w-10)/3、(w-10)/4 同口径）。
 *   4. 底部留白：本页可能在 Index 悬浮底栏下方，按 IOfficeTab 同口径叠加 avoidArea；
 *      独立页（无悬浮栏）时使用较小留白。
 */

/** 胶囊默认底色（mobile_campus_view_main_zhy_center_button_item.xml bl_solid_color） */
const DEFAULT_PILL_COLOR: string = '#74ACFF';
/** 模块卡默认底色（mobile_campus_view_main_center_module.xml rlBack） */
const DEFAULT_MODULE_COLOR: string = '#74ACFF';
/** 动态区默认底色（llNewsBack） */
const DEFAULT_NEWS_COLOR: string = '#D5E6FF';
/** 动态分隔线默认色（NewsAdapter.f16646c / NewsItemAdapter.f16654c 初始值） */
const DEFAULT_NEWS_LINE: string = '#807DEEAE';
/** 四宫格文字色 / 底色（mobile_campus_view_main_zhy_four_criterion_item.xml） */
const CHIP_TEXT_COLOR: string = '#283163';
const CHIP_BG_COLOR: string = '#19283163';
/** 合法颜色串校验（#RRGGBB / #AARRGGBB），服务端脏数据回退默认色避免渲染异常 */
const COLOR_PATTERN: RegExp = /^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/;

@Component
export struct ZhyContent {
  /** getCreditCloud 结果（ZhyBean{center,jumpButton}） */
  @State bean: ZhyBean = new ZhyBean();
  /** MultiStateView 等价状态：loading | error | empty | content */
  @State viewState: string = 'loading';
  @State refreshing: boolean = false;
  @State errorTip: string = '网络异常，请稍后重试';

  @StorageProp('currentBreakpoint') currentBreakpoint: string = 'sm';
  @StorageProp('heightBreakpoint') heightBreakpoint: string = 'lg';
  @StorageProp('isLandscape') isLandscape: boolean = false;
  @StorageProp('isCompactHeight') isCompactHeight: boolean = false;
  @StorageProp('avoidAreaBottomVp') avoidAreaBottomVp: number = 0;

  aboutToAppear(): void {
    // ZHYFragment.f1() L264-L265：初始化 presenter 后立即 S1()
    this.load();
  }

  private useSideRail(): boolean {
    return BreakpointSystem.shouldUseSideRail(this.currentBreakpoint, this.heightBreakpoint, this.isLandscape);
  }

  /** S1()：getCreditCloud → 成功入内容/空态，失败入错误态（源码 f() → m(str2)） */
  private load(): void {
    ZhyApi.getCreditCloud()
      .then((response: ApiResponse<ZhyBean>) => {
        if (response.code === 0) {
          this.bean = response.data;
          const isEmpty: boolean =
            this.bean.center.length === 0 && this.bean.jumpButton.length === 0;
          this.viewState = isEmpty ? 'empty' : 'content';
        } else {
          this.errorTip = response.message === '' ? '网络异常，请稍后重试' : response.message;
          this.viewState = 'error';
        }
        this.refreshing = false;
      })
      .catch((error: BusinessError) => {
        ApiService.logError('ZhyContent getCreditCloud fail: ' + error.message);
        this.errorTip = '网络异常，请稍后重试';
        this.viewState = 'error';
        this.refreshing = false;
      });
  }

  /** colors 逗号串取第 index 段（CenterModuleAdapter L60-L79 / CenterDetailActivity O2 L188-L192） */
  private colorAt(colors: string, index: number, fallback: string): string {
    if (colors === '') {
      return fallback;
    }
    const parts: string[] = colors.split(',');
    if (index >= parts.length) {
      return fallback;
    }
    const value: string = parts[index].trim();
    return COLOR_PATTERN.test(value) ? value : fallback;
  }

  private pillColor(item: ZhyCenter): string {
    return this.colorAt(item.colors, 0, DEFAULT_PILL_COLOR);
  }

  private moduleColor(item: ZhyCenter): string {
    return this.colorAt(item.colors, 0, DEFAULT_MODULE_COLOR);
  }

  private newsColor(item: ZhyCenter): string {
    return this.colorAt(item.colors, 1, DEFAULT_NEWS_COLOR);
  }

  private newsLineColor(item: ZhyCenter): string {
    return this.colorAt(item.colors, 2, DEFAULT_NEWS_LINE);
  }

  /** 屏宽 vp（QuickAppsAdapter.d() 同口径取 widthPixels 后换算；异常时兜底 360vp） */
  private screenWidthVp(): number {
    try {
      return this.getUIContext().px2vp(display.getDefaultDisplaySync().width);
    } catch (error) {
      const err = error as BusinessError;
      ApiService.logError('ZhyContent screenWidth fail: ' + err.message);
      return 360;
    }
  }

  /** QuickAppsAdapter L98-L105：count>3 → (w-60)*5/17；否则 (w-60)/3 */
  private quickAppWidth(count: number): number {
    const available: number = this.screenWidthVp() - 60;
    const width: number = count > 3 ? (available * 5) / 17 : available / 3;
    return width > 0 ? width : 60;
  }

  /** QuickAppsAdapter L99-L108：末项 +20dp（多出 vLine 10dp），其余 +10dp */
  private quickAppCellWidth(count: number, isLast: boolean): number {
    const base: number = this.quickAppWidth(count);
    return isLast ? base + 20 : base + 10;
  }

  /** CenterModuleView.setQuickNews L181-L184：只展示前 3 条 */
  private topQuickNews(item: ZhyCenter): ZhyQuickNews[] {
    return item.quickNews.length > 3 ? item.quickNews.slice(0, 3) : item.quickNews;
  }

  private stateBlockHeight(): number {
    return this.isCompactHeight ? 220 : 360;
  }

  /** 底部留白：悬浮底栏（Index barOverlap）下叠安全区，否则仅安全区 */
  private bottomPadding(): number {
    return this.useSideRail() ? Math.max(16, this.avoidAreaBottomVp + 16)
      : Math.max(92, this.avoidAreaBottomVp + 76);
  }

  /** 胶囊宫格点击（ZHYFragment L131-L138）：CenterDetailActivity ← jsonStr=centerBean */
  private openCenterDetail(item: ZhyCenter): void {
    const params: Record<string, string> = { 'jsonStr': JSON.stringify(item) };
    router.pushUrl({ url: 'pages/CenterDetailPage', params: params })
      .catch((error: BusinessError) => {
        ApiService.logError('ZhyContent openCenterDetail fail: ' + error.message);
      });
  }

  /** app.util.a.k：AppBean{YYID:"xgma_yyid", LX:"4"} + h5 直载（quickNews / jumpButton） */
  private openH5(url: string): void {
    if (url === '') {
      return;
    }
    const params: Record<string, string> = {
      'title': '', 'url': url, 'yyid': 'xgma_yyid', 'lx': '4', 'h5': '1'
    };
    router.pushUrl({ url: 'pages/LightAppPage', params: params })
      .catch((error: BusinessError) => {
        ApiService.logError('ZhyContent openH5 fail: ' + error.message);
      });
  }

  /**
   * a.f L191：点击应用先查原生 YYID 映射（app.util.b.e），命中则原生页、否则 LightActivity。
   * HAP 同口径 = Index.YYID_ROUTES（页面间不互相依赖，AppSearchPage 亦同法复制）。小写入参。
   */
  private nativeRoute(yyid: string): string | undefined {
    if (yyid === '') {
      return undefined;
    }
    const routes: Map<string, string> = new Map([
      ['timetable', 'pages/SchedulePage'],
      ['score', 'pages/ScoreHistoryPage'],
      ['cjcxjsb', 'pages/ScorePage'],
      ['mylibrary', 'pages/ReadingPage'],
      ['libraryreport', 'pages/BookBorrowReportPage'],
      ['campusview', 'pages/SchoolSceneryPage'],
      ['schoolintro', 'pages/SchoolSituationPage'],
      ['address_book', 'pages/ContactPage'],
      ['studyreport', 'pages/StudyReportPage'],
      ['schedule', 'pages/ScheduleMainActivity'],
      ['news', 'pages/NewsPage'],
      ['contact', 'pages/ContactPage'],
      ['meeting', 'pages/MeetingPage'],
      ['exam', 'pages/ExamPage'],
      ['attendance', 'pages/AttendancePage'],
      ['supervise', 'pages/SupervisePage'],
      ['workapply', 'pages/WorkApplyPage'],
      ['receipt', 'pages/ReceiptListPage'],
      ['market', 'pages/MarketPage'],
      ['inspection', 'pages/InspectionRecordPage'],
      ['dormitorycheck', 'pages/InspectionRecordPage'],
      ['newprojectreimbursement', 'pages/ReimburseProgramListV2Page'],
      ['ydxyuniontodo', 'pages/UnifyTodoPage']
    ]);
    return routes.get(yyid.toLowerCase());
  }

  /** 快速应用点击（ZHYFragment L94-L99）：a.f(AppBean{LX:"2",YYID:id,YYMC:name}) → 原生优先/springboard */
  private openQuickApp(app: ZhyQuickApp): void {
    const native: string | undefined = this.nativeRoute(app.id);
    if (native !== undefined) {
      router.pushUrl({ url: native })
        .catch((error: BusinessError) => {
          ApiService.logError('ZhyContent openQuickApp native fail: ' + error.message);
        });
      return;
    }
    const params: Record<string, string> = { 'title': app.name, 'yyid': app.id, 'lx': '2' };
    router.pushUrl({ url: 'pages/LightAppPage', params: params })
      .catch((error: BusinessError) => {
        ApiService.logError('ZhyContent openQuickApp fail: ' + error.message);
      });
  }

  /** 胶囊宫格单格（mobile_campus_view_main_zhy_center_button_item.xml） */
  @Builder
  centerPill(item: ZhyCenter) {
    Row() {
      Row() {
        if (ZhyApi.iconUrl(item.icon) !== '') {
          Image(ZhyApi.iconUrl(item.icon))
            .width(20)
            .height(20)
            .objectFit(ImageFit.Contain)
            .margin({ right: 8 })
        } else {
          Image($r('app.media.default_app_icon'))
            .width(20)
            .height(20)
            .objectFit(ImageFit.Contain)
            .margin({ right: 8 })
        }
        Text(item.name)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .padding({ top: 8, bottom: 8 })
      .borderRadius(30)
      .backgroundColor(this.pillColor(item))
    }
    .width('33.33%')
    .padding({ left: 5, right: 5 })
    .margin({ bottom: 8 })
    .hoverEffect(HoverEffect.Highlight)
    .onClick(() => {
      this.openCenterDetail(item);
    })
  }

  /** 四宫格单格（mobile_campus_view_main_zhy_four_criterion_item.xml） */
  @Builder
  jumpChip(item: ZhyJumpButton) {
    Row() {
      Text(item.name)
        .fontSize(14)
        .fontColor(CHIP_TEXT_COLOR)
        .textAlign(TextAlign.Center)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .padding({ top: 10, bottom: 10 })
        .borderRadius(8)
        .backgroundColor(CHIP_BG_COLOR)
    }
    .width('25%')
    .padding({ left: 5, right: 5 })
    .margin({ bottom: 8 })
    .hoverEffect(HoverEffect.Highlight)
    .onClick(() => {
      // ZHYFragment L112-L119：url 为空直接 return
      this.openH5(item.url);
    })
  }

  /** 快速应用横滑卡片（QuickAppsAdapter item） */
  @Builder
  quickAppCell(app: ZhyQuickApp, count: number, isLast: boolean) {
    Column() {
      if (ZhyApi.iconUrl(app.icon) !== '') {
        Image(ZhyApi.iconUrl(app.icon))
          .width(48)
          .height(48)
          .objectFit(ImageFit.Contain)
          .margin({ top: 16 })
      } else {
        Image($r('app.media.default_app_icon'))
          .width(48)
          .height(48)
          .objectFit(ImageFit.Contain)
          .margin({ top: 16 })
      }
      Text(app.name)
        .fontSize(12)
        .fontWeight(FontWeight.Bold)
        .fontColor(Color.Black)
        .textAlign(TextAlign.Center)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .padding({ left: 5, right: 5 })
        .margin({ top: 15, bottom: 5 })
    }
    .width(this.quickAppCellWidth(count, isLast))
    .borderRadius(12)
    .backgroundColor($r('app.color.white'))
    .hoverEffect(HoverEffect.Highlight)
    .onClick(() => {
      this.openQuickApp(app);
    })
  }

  /** mRecyclerEnter：水平滚动快速应用区 */
  @Builder
  quickAppRow(item: ZhyCenter) {
    Scroll() {
      Row() {
        Row().width(10)
        ForEach(item.quickApps, (app: ZhyQuickApp, index: number) => {
          this.quickAppCell(app, item.quickApps.length, index === item.quickApps.length - 1)
        }, (app: ZhyQuickApp, index: number) => 'qa_' + app.id + '_' + index)
      }
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .margin({ top: 15 })
    .align(Alignment.Start)
  }

  /** llNewsBack：≤3 条动态 + 分隔线（末条隐藏，同 NewsAdapter L72-L74） */
  @Builder
  newsPanel(item: ZhyCenter) {
    Column() {
      ForEach(this.topQuickNews(item), (news: ZhyQuickNews, index: number) => {
        Column() {
          Text(news.name)
            .fontSize(15)
            .fontColor(Color.Black)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .padding({ left: 12, right: 12, top: 10, bottom: 10 })
          Row()
            .width('100%')
            .height(0.5)
            .backgroundColor(this.newsLineColor(item))
            .margin({ left: 10, right: 10 })
            .visibility(index === this.topQuickNews(item).length - 1 ? Visibility.None : Visibility.Visible)
        }
        .width('100%')
        .onClick(() => {
          // ZHYFragment L91：a.k(activity, "", quickNews.url)
          this.openH5(news.url);
        })
      }, (news: ZhyQuickNews, index: number) => 'qn_' + news.name + '_' + index)
    }
    .width('100%')
    .padding({ top: 23, bottom: 10 })
    .borderRadius(12)
    .backgroundColor(this.newsColor(item))
  }

  /** 单模块卡（CenterModuleView + CenterModuleAdapter） */
  @Builder
  moduleCard(item: ZhyCenter) {
    Column() {
      Column() {
        Row() {
          if (ZhyApi.iconUrl(item.icon) !== '') {
            Image(ZhyApi.iconUrl(item.icon))
              .width(20)
              .height(20)
              .objectFit(ImageFit.Contain)
          } else {
            Image($r('app.media.default_app_icon'))
              .width(20)
              .height(20)
              .objectFit(ImageFit.Contain)
          }
          Text(item.name)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .padding({ left: 8, right: 8, top: 15, bottom: 15 })
            .layoutWeight(1)
          Row() {
            Text('更多')
              .fontSize(16)
              .fontColor(Color.White)
            Text('＞')
              .fontSize(14)
              .fontColor(Color.White)
              .margin({ left: 10 })
          }
          .alignItems(VerticalAlign.Center)
          .padding({ right: 12 })
          .hoverEffect(HoverEffect.Highlight)
          .onClick(() => {
            // CenterModuleView.b：CenterModuleClickType.MORE → CenterDetailActivity
            this.openCenterDetail(item);
          })
        }
        .width('100%')
        .padding({ left: 12 })
        .alignItems(VerticalAlign.Center)

        if (ZhyApi.plainText(item.description) !== '') {
          Text(ZhyApi.plainText(item.description))
            .fontSize(14)
            .fontColor(Color.White)
            .lineHeight(19)
            .textAlign(TextAlign.Start)
            .width('100%')
            .padding({ left: 12, right: 12 })
        }

        if (item.quickApps.length > 0) {
          this.quickAppRow(item)
        }
      }
      .width('100%')
      .borderRadius(12)
      .backgroundColor(this.moduleColor(item))
      .padding({ bottom: 8 })

      if (item.quickNews.length > 0) {
        this.newsPanel(item)
      }
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 10 })
    .backgroundColor($r('app.color.white'))
  }

  @Builder
  errorBlock() {
    Column() {
      Image($r('app.media.mobile_campus_page_error'))
        .width(150)
        .height(113)
        .objectFit(ImageFit.Contain)
      Text(this.errorTip)
        .fontSize(13)
        .fontColor('#B7B7B7')
        .textAlign(TextAlign.Center)
        .lineHeight(17)
        .margin({ top: 12 })
        .padding({ left: 15, right: 15 })
      Text('重试')
        .fontSize(15)
        .fontColor(Color.White)
        .textAlign(TextAlign.Center)
        .padding({ left: 17, right: 17, top: 3, bottom: 3 })
        .backgroundColor($r('app.color.mobile_campus_primary_color'))
        .margin({ top: 16 })
        .onClick(() => {
          this.viewState = 'loading';
          this.load();
        })
    }
    .width('100%')
    .height(this.stateBlockHeight())
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  contentColumn() {
    Column() {
      // 1) 胶囊宫格（T1）：GridLayoutManager 3 列、白底 paddingL/R 5 paddingT 15
      if (this.bean.center.length > 0) {
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
          ForEach(this.bean.center, (item: ZhyCenter, index: number) => {
            this.centerPill(item)
          }, (item: ZhyCenter, index: number) => 'pill_' + item.id + '_' + index)
        }
        .width('100%')
        .padding({ left: 5, right: 5, top: 15, bottom: 7 })
        .backgroundColor($r('app.color.white'))
      }

      // 2) 四宫格（V1）：GridLayoutManager 4 列、白底 paddingL/R 5 paddingT 15
      if (this.bean.jumpButton.length > 0) {
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
          ForEach(this.bean.jumpButton, (item: ZhyJumpButton, index: number) => {
            this.jumpChip(item)
          }, (item: ZhyJumpButton, index: number) => 'jump_' + item.name + '_' + index)
        }
        .width('100%')
        .padding({ left: 5, right: 5, top: 15, bottom: 7 })
        .backgroundColor($r('app.color.white'))
      }

      // 3) 逐个 center 追加模块卡（U1，源码顺序：宫格 → 四宫格 → 模块）
      ForEach(this.bean.center, (item: ZhyCenter, index: number) => {
        this.moduleCard(item)
      }, (item: ZhyCenter, index: number) => 'mod_' + item.id + '_' + index)
    }
    .width('100%')
  }

  build() {
    Column() {
      Refresh({ refreshing: this.refreshing }) {
        Scroll() {
          Column() {
            if (this.viewState === 'loading') {
              LoadingView({ tipText: '加载中...' })
                .width('100%')
                .height(this.stateBlockHeight())
            } else if (this.viewState === 'error') {
              this.errorBlock()
            } else if (this.viewState === 'empty') {
              EmptyView({ tipText: '暂无内容' })
                .width('100%')
                .height(this.stateBlockHeight())
            } else {
              this.contentColumn()
            }
          }
          .width('100%')
          .padding({ bottom: this.bottomPadding() })
        }
        .scrollable(ScrollDirection.Vertical)
        .scrollBar(BarState.Off)
        .width('100%')
        .height('100%')
        .align(Alignment.Top)
      }
      .onRefreshing(() => {
        // PullToRefreshLayout → ZHYFragment$e.a() L145-L148 → S1()
        this.load();
      })
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.common_color_6'))
  }
}

/**
 * 独立路由页（main_pages.json 已注册）。
 * APK 中 ZHY 是 MainFragmentV3 的 ViewPager 子页（无 toolbar）——Tab 内嵌请直接用 ZhyContent；
 * 本页仅保留给深链/调试直达，标题取服务端 MainTab.NAME（路由参 tabName），不编造文案。
 */
@Entry
@Component
struct ZhyCenterPage {
  @State tabName: string = '';

  aboutToAppear(): void {
    const params: Record<string, Object> | undefined = router.getParams() as Record<string, Object> | undefined;
    if (params !== undefined && params !== null) {
      const value: Object = params['tabName'];
      if (typeof value === 'string') {
        this.tabName = value as string;
      }
    }
  }

  build() {
    Column() {
      TitleBar({ title: this.tabName, showBack: true })
      ZhyContent()
        .width('100%')
        .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.common_color_6'))
  }
}
