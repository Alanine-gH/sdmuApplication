import { router } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';
import { connection } from '@kit.NetworkKit';
import { TitleBar } from '../components/TitleBar';
import { ApiService } from '../network/ApiService';
import { BreakfastReportApi } from '../network/BreakfastReportApi';
import {
  BreakfastReportHeader, BreakfastReportNav, BreakfastReportRoute, BreakfastReportRouteParams,
  BreakfastReportWebRequest
} from '../model/BreakfastReportModel';

/**
 * 早餐打卡主页面（班级排行 H5）— 源码级翻译 BreakfastReportActvity
 *   （com.lysoft.android.lyyd.student_report.breakfastReport.view.BreakfastReportActvity，
 *    temp/jadx_final/sources/.../breakfastReport/view/BreakfastReportActvity.java，239 行，拼写原名 Actvity）。
 *
 * 【职责考证】本页不是原生排行列表，而是早餐打卡模块的“主入口 H5 容器”：
 *   加载 ReportFactory.e="rank/breakfast/getClassRank" 的 H5 班级排行页，并通过 JS 桥
 *   ybginterface 提供“我的记录/全校排行/点赞/取消点赞”四个能力。
 *   同模块 PersonalActivity（rank/breakfast/getPersonal → HAP BreakfastPersonalPage）与
 *   TotalRankActivity（rank/breakfast/getTotalRank → HAP BreakfastRankPage）只是本页跳转的子页；
 *   两者均无 JumpTo* 桥，不能替代本页（HAP 此前缺 getClassRank 容器页）。
 *
 * 【入口】manifest L1152：exported=false + intent-filter action="sdgy_breakfast"，由应用中心/宫格
 *   携带 AppInfo(YYMC、OPENAPPLICATION) 启动；无 AppInfo 时默认标题“早餐排行”、无关闭按钮。
 *   HAP 建议入口：StudentReportHomePage 早餐打卡卡片 → 本页（见交付报告）。
 * 【布局】student_report_layout_main.xml + student_report_part_main.xml：
 *   toolbar_normal（标题=appInfo.YYMC 或“早餐排行”）+ MultiStateView(common_multi_state_view)
 *   内嵌 report_web WebView；OPENAPPLICATION=="1" 时右上显示“关闭”。
 * 【数据】f1() L194-L209：
 *   s.o(application) 无网 → t0(this.i, Page.NETWORK_ERROR)；
 *   有网 → k.a(m.g(b.e), n, null)：URL=Constants.SOCKET_HOST+/mobileapi_ydxy/api/rank/breakfast/getClassRank，
 *   头 = Access-Token(AES 4 字段 AT) + Unique-Code(onlyCode) + AppType:ydxy，map=null 无 data 头。
 *   strE(aesKey) 为空时 MyWebViewSetting.a L50-L52 直接 return（不 loadUrl）。
 *   2027-01-02 探针实测：带头 GET → HTTP 200 1036B <title>早餐排行</title>，服务端 H5 空态
 *   “暂无早餐数据 / 无法输出报告”（空态由 H5 渲染，原生不伪造）；裸请求 → code=0006。
 * 【JS 桥】SetJavascriptInterface L60-L162 addJavascriptInterface("ybginterface")：
 *   JumpToMyActivity()   → startActivityForResult(PersonalActivity{appInfo}, 1874)（$3$c.run L115-L120）
 *   JumpToTotalRank()    → startActivityForResult(TotalRankActivity{appInfo}, 1875)（$3$d.run L129-L134）
 *   praise(broder,phb)   → h.c → POST rank/breakfast/praise {broder,phb}（$3$a.run L81-L84）
 *   cancelPraise(b,p)    → h.b → POST rank/breakfast/cancelPraise {broder,phb}（$3$b.run L103-L106）
 *     （c.c.a.java L65-L71 → c.b.a.java L17-L30；回调 c.c.a$a.g L34-L36 / b.g L56-L58 仅 a(null)，无 UI 回写）
 * 【标题】WebChromeClient.onReceivedTitle L42-L47：H5 title 非空时覆盖标题栏。
 * 【关闭】$3 onClick L54-L57：appInfo 且 OPENAPPLICATION=="1" → finish()。
 * 【返回】onBackPressed L224-L232：字段 l 恒 false（L32 初始化后从未置 true）→ canGoBack 优先 goBack，
 *   否则系统返回。
 * 【HAP 未覆盖项】1) 源码 onActivityResult L211-L221：子页（Personal/TotalRank）点“关闭”setResult(-1)
 *   finish 后父页联动 finish；HAP 两子页只 router.back() 且不在本任务写权限内，无法回传结果码 → 未实现联动。
 *   2) 源码 L115 传整个 Serializable AppInfo 对象，HAP 路由摊平为 yyMC/openApplication（BreakfastRankPage 约定）。
 */
class BreakfastReportJsBridge {
  private routeParams: BreakfastReportRouteParams = new BreakfastReportRouteParams();

  /** 源码 T1 读取的 AppInfo → JS 桥跳转子页时需原样携带（Intent.putExtra("appInfo", j) L118/L132） */
  configure(params: BreakfastReportRouteParams): void {
    this.routeParams = params;
  }

  /** 源码 $3$c.run L116-L120：Intent(PersonalActivity) + appInfo + Q0(intent, 1874) */
  JumpToMyActivity(): void {
    this.openChild(BreakfastReportNav.PERSONAL);
  }

  /** 源码 $3$d.run L130-L134：Intent(TotalRankActivity) + appInfo + Q0(intent, 1875) */
  JumpToTotalRank(): void {
    this.openChild(BreakfastReportNav.TOTAL_RANK);
  }

  /** 源码 $3$a.run L82-L84 → h.c(broder,phb) → c.c.a.c → c.b.a.a：POST rank/breakfast/praise */
  praise(str: string, str2: string): void {
    BreakfastReportApi.praise(str, str2)
      .then(() => { /* 源码 c.c.a$a.g L34-L36 仅 a(null)，无 UI 回写 */ })
      .catch((error: BusinessError) => ApiService.logError('BreakfastReportPage praise fail: ' + error.message));
  }

  /** 源码 $3$b.run L104-L106 → h.b(broder,phb) → c.c.a.b → c.b.a.b：POST rank/breakfast/cancelPraise */
  cancelPraise(str: string, str2: string): void {
    BreakfastReportApi.cancelPraise(str, str2)
      .then(() => { /* 源码 c.c.a$b.g L56-L58 仅 a(null)，无 UI 回写 */ })
      .catch((error: BusinessError) => ApiService.logError('BreakfastReportPage cancelPraise fail: ' + error.message));
  }

  private openChild(url: string): void {
    router.pushUrl({ url: url, params: this.routeParams.childParams() })
      .catch((error: BusinessError) => ApiService.logError('BreakfastReportPage jump fail: ' + error.message));
  }
}

@Entry
@Component
struct BreakfastReportPage {
  private webController: webview.WebviewController = new webview.WebviewController();
  private jsBridge: BreakfastReportJsBridge = new BreakfastReportJsBridge();
  private routeParams: BreakfastReportRouteParams = new BreakfastReportRouteParams();
  private targetUrl: string = '';
  private headers: BreakfastReportHeader[] = [];
  @State loadProgress: number = 0;
  @State pageTitle: string = '早餐排行';
  @State showClose: boolean = false;
  @State netError: boolean = false;

  aboutToAppear(): void {
    const raw: Record<string, Object> = (router.getParams() ?? {}) as Record<string, Object>;
    this.routeParams = BreakfastReportRoute.parse(raw);
    this.pageTitle = this.routeParams.title(); // 源码 T1 L177：appInfo==null ? "早餐排行" : YYMC
    this.showClose = this.routeParams.showClose(); // 源码 T1 L179-L182：OPENAPPLICATION=="1"
    this.jsBridge.configure(this.routeParams);
    this.prepareWeb();
  }

  /**
   * 源码 f1() L194-L209：先做网络判断，再 MyWebViewSetting.a(g(b.e), webView, null)。
   * s.o(application)=false → MultiStateView NETWORK_ERROR；aesKey 空 → a.java L50-L52 未 loadUrl。
   * HAP 无 MultiStateView：两种不可加载情形统一用真实错误态覆盖层（同 BreakfastRankPage L98-L102）。
   */
  private prepareWeb(): void {
    if (!connection.hasDefaultNetSync()) {
      this.netError = true;
      return;
    }
    const request: BreakfastReportWebRequest = BreakfastReportApi.buildWebRequest();
    this.headers = request.headers;
    if (!request.sessionReady) {
      this.netError = true;
      return;
    }
    this.targetUrl = request.url;
  }

  /** 源码 $3 onClick L54-L57：finish() */
  private onCloseClick(): void {
    router.back();
  }

  /** 源码 WebChromeClient.onReceivedTitle L41-L47：标题非空才覆盖 */
  private onWebTitle(title: string): void {
    if (title !== '') {
      this.pageTitle = title;
    }
  }

  @Builder
  webContent() {
    Column() {
      Progress({ value: this.loadProgress, total: 100, type: ProgressType.Linear })
        .width('100%').height(3)
        .color($r('app.color.sdmu_primary'))
        .backgroundColor($r('app.color.common_color_5'))
      // 源码 student_report_part_main.xml：MultiStateView(common_multi_state_view) 内 report_web WebView
      Web({ src: '', controller: this.webController })
        .width('100%').layoutWeight(1)
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .zoomAccess(true)
        .javaScriptProxy({
          object: this.jsBridge,
          name: 'ybginterface',
          methodList: ['JumpToMyActivity', 'JumpToTotalRank', 'praise', 'cancelPraise'],
          controller: this.webController
        })
        .onControllerAttached(() => {
          if (this.targetUrl !== '') {
            this.webController.loadUrl(this.targetUrl, this.headers);
          }
        })
        .onProgressChange((event: OnProgressChangeEvent) => {
          this.loadProgress = event.newProgress;
        })
        .onTitleReceive((event: OnTitleReceiveEvent) => {
          this.onWebTitle(event.title);
        })
        .onErrorReceive((event: OnErrorReceiveEvent) => {
          ApiService.logError('BreakfastReportPage web err=' + event.error.getErrorCode() +
            ' url=' + event.request.getRequestUrl());
        })
    }
    .width('100%').height('100%').alignItems(HorizontalAlign.Start)
  }

  /** 源码 t0(this.i, Page.NETWORK_ERROR)（MultiStateView error_view）等价错误态 */
  @Builder
  errorOverlay() {
    Column() {
      Image($r('app.media.mobile_campus_page_internet'))
        .width(120).objectFit(ImageFit.Contain)
      Text('网络好像有点问题，过一会再试吧')
        .fontSize(14).fontColor($r('app.color.sdmu_text_hint')).margin({ top: 16 })
    }
    .width('100%').height('100%').justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.main_bg'))
  }

  build() {
    Column() {
      TitleBar({
        title: this.pageTitle,
        showBack: true,
        rightText: this.showClose ? '关闭' : '',
        onRightClick: this.showClose ? (): void => { this.onCloseClick(); } : null
      })
      Stack() {
        this.webContent()
        if (this.netError) {
          this.errorOverlay()
        }
      }
      .width('100%').layoutWeight(1)
    }
    .width('100%').height('100%')
    .backgroundColor($r('app.color.main_bg'))
  }

  /** 源码 onBackPressed L224-L232：l 恒 false → canGoBack 优先 goBack，否则系统返回 */
  onBackPress(): boolean {
    try {
      if (this.webController.accessBackward()) {
        this.webController.backward();
        return true;
      }
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('BreakfastReportPage back fail: ' + be.message);
    }
    return false;
  }
}
