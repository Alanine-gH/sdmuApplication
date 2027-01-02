import { router } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { ApiService } from '../network/ApiService';
import { Api } from '../network/Api';
import { Constants } from '../data/Constants';
import { LoginSession } from '../network/LoginSession';
import { HttpClient } from '../network/HttpClient';

/**
 * 全校排行页 — 源码级翻译 TotalRankActivity（student_report/breakfastReport/view，162 行）：
 *
 * 【入口】学生报表主页"早餐打卡/全校排行"卡片 / 应用宫格（manifest student_report 模块）。
 * 【布局】student_report_layout_main：toolbar（标题=appInfo.YYMC，无 appInfo→"全校排行"）+
 *   MultiStateView(apppage_light_app_state) + report_web WebView 填充；OPENAPPLICATION=="1" 时右上"关闭"。
 * 【数据】f1()：k.b(context, n) 置 WebView(JS/zoom/domStorage)；k.a(m.g(b.g), n, null)：
 *   URL = ReportFactory.g("rank/breakfast/getTotalRank") = /mobileapi_ydxy/api/rank/breakfast/getTotalRank
 *   （b.g 常量；c.b.d 拼接 SOCKET_HOST）→ WebView H5（同 BreakfastPersonalPage 的 MyWebViewSetting 免登链）；
 *   头 = Access-Token(AES 4字段 AT) + Unique-Code(onlyCode) + AppType:ydxy；map=null 无 data 头。
 * 【JS 桥】SetJavascriptInterface addJavascriptInterface("ybginterface")：
 *   praise(broder,phb)→h.c→BreakfastReportModel.b→POST rank/breakfast/praise {broder,phb}；
 *   cancelPraise(broder,phb)→h.b→.a→POST rank/breakfast/cancelPraise（JSUtil.processJSRunnable 异步）。
 * 【返回】onBackPressed：canGoBack→goBack 优先，否则系统返回。
 */
interface BreakfastRankHeader {
  headerKey: string;
  headerValue: string;
}

/** ybginterface JS 桥（TotalRankActivity.SetJavascriptInterface 匿名 BreakfastReportJsInteraction） */
class BreakfastRankJsBridge {
  praise(str: string, str2: string): void {
    ApiService.breakfastRankPraise(str, str2, false)
      .then(() => { /* 源码 a.run 仅 h.c(b,c) 发写请求 */ })
      .catch((error: BusinessError) => ApiService.logError('breakfastRank praise fail: ' + error.message));
  }

  cancelPraise(str: string, str2: string): void {
    ApiService.breakfastRankPraise(str, str2, true)
      .then(() => { /* 源码 b.run 仅 h.b(b,c) 发写请求 */ })
      .catch((error: BusinessError) => ApiService.logError('breakfastRank cancelPraise fail: ' + error.message));
  }
}

@Entry
@Component
struct BreakfastRankPage {
  private webController: webview.WebviewController = new webview.WebviewController();
  private jsBridge: BreakfastRankJsBridge = new BreakfastRankJsBridge();
  @State loadProgress: number = 0;
  @State pageTitle: string = '全校排行';
  @State netError: boolean = false;
  /** 源码 T1：appInfo.OPENAPPLICATION=="1" 才有右上"关闭"（setResult(-1)+finish） */
  @State showClose: boolean = false;
  private targetUrl: string = '';
  private headers: BreakfastRankHeader[] = [];

  aboutToAppear(): void {
    this.readRouteParams();
    this.buildUrlAndHeaders();
  }

  /** 源码 y(intent)：appInfo(getSerializableExtra) → 标题 YYMC、OPENAPPLICATION=="1" 显示关闭 */
  private readRouteParams(): void {
    const params: object | undefined = router.getParams() as object | undefined;
    if (params === undefined || params === null) {
      return;
    }
    const rec: Record<string, Object> = params as Record<string, Object>;
    const yymc: Object = rec['yyMC'];
    if (typeof yymc === 'string' && (yymc as string) !== '') {
      this.pageTitle = yymc as string;
    }
    const open: Object = rec['openApplication'];
    if (typeof open === 'string' && (open as string) === '1') {
      this.showClose = true;
    }
  }

  /** 源码 f1() + MyWebViewSetting.a(url, webView, null)：免登头 + H5 地址（map=null 无 data 头） */
  private buildUrlAndHeaders(): void {
    this.targetUrl = Constants.SOCKET_HOST + Api.RANK_BREAKFAST_TOTAL;
    this.headers = [];
    let at: string = '';
    try {
      at = HttpClient.buildWebEncryptedAccessToken(); // 4字段明文 AT→AES（同 BreakfastPersonal/GradeRank）
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('BreakfastRankPage enc AT fail: ' + be.message);
    }
    if (at !== '') {
      this.headers.push({ headerKey: 'Access-Token', headerValue: at });
    }
    this.headers.push({ headerKey: 'Unique-Code',
      headerValue: LoginSession.onlyCode === '' ? Constants.UNIQUE_CODE : LoginSession.onlyCode });
    this.headers.push({ headerKey: 'AppType', headerValue: 'ydxy' });
    // 源码 a.a.a："".equals(strE) → return（AES key 缺失不加载）
    if (at === '') {
      this.netError = true;
      this.targetUrl = '';
    }
  }

  /** 源码 T1：右上"关闭"→ setResult(-1)+finish（HAP router.back） */
  private onCloseClick(): void {
    router.back();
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
        Column() {
          Progress({ value: this.loadProgress, total: 100, type: ProgressType.Linear })
            .width('100%').height(3)
            .color($r('app.color.sdmu_primary'))
            .backgroundColor($r('app.color.common_color_5'))
          Web({ src: '', controller: this.webController })
            .width('100%').layoutWeight(1)
            .javaScriptAccess(true)
            .domStorageAccess(true)
            .zoomAccess(true)
            .javaScriptProxy({
              object: this.jsBridge, name: 'ybginterface',
              methodList: ['praise', 'cancelPraise'], controller: this.webController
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
              // 源码 WebChromeClient.onReceivedTitle：非空才覆盖
              if (event.title !== '') {
                this.pageTitle = event.title;
              }
            })
            .onErrorReceive((event: OnErrorReceiveEvent) => {
              ApiService.logError('BreakfastRankPage web err=' + event.error.getErrorCode() +
                ' url=' + event.request.getRequestUrl());
            })
        }
        .width('100%').height('100%').alignItems(HorizontalAlign.Start)
        if (this.netError) {
          Column() {
            Image($r('app.media.mobile_campus_page_internet'))
              .width(120).objectFit(ImageFit.Contain)
            Text('网络好像有点问题，过一会再试吧')
              .fontSize(14).fontColor($r('app.color.sdmu_text_hint')).margin({ top: 16 })
          }
          .width('100%').height('100%').justifyContent(FlexAlign.Center)
          .backgroundColor($r('app.color.main_bg'))
        }
      }
      .width('100%').layoutWeight(1)
    }
    .width('100%').height('100%')
    .backgroundColor($r('app.color.main_bg'))
  }

  /** 源码 onBackPressed：canGoBack → goBack 优先 */
  onBackPress(): boolean {
    try {
      if (this.webController.accessBackward()) {
        this.webController.backward();
        return true;
      }
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('BreakfastRankPage back fail: ' + be.message);
    }
    return false;
  }
}
