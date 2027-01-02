import { router } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { connection } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { LoadingView } from '../components/LoadingView';
import { EmptyView } from '../components/EmptyView';
import { ApiService } from '../network/ApiService';
import { SocialReadApi } from '../network/SocialReadApi';
import { SocialReadDetailParams, SocialReadRoute } from '../model/SocialReadModel';
import { ApiResponse } from '../model/ResponseModel';
import { UrlSecurityHelper } from '../common/UrlSecurityHelper';

/**
 * 校园动态「阅读」文章详情页 — 源码级翻译 ReadDetailActivity（social/social/view/ReadDetailActivity.java，209 行）。
 * 注意：本页只承载 WebView 文章正文，源码无 TTS/评论/收藏/分享/划词/字体设置，均不添加。
 *
 * 【布局 social_read_detail.xml】toolbar_normal（标题初始 R.string.scoial_read="阅读"，onReceivedTitle 更新；
 *   返回箭头 finish）+ MultiStateView（loading/error/content）+ WebView(social_read_detail_wv)。
 *   底栏 social_read_detail_comment1 默认 visibility="gone"；ReadDetailActivity 仅给
 *   social_read_detail_comment 绑定空 OnClickListener（:80-87, :157），social_read_detail_pinglun 从未绑定（:165），
 *   Presenter 回调 p0(String) 空实现（:201-203）→ 无可用的评论入口，HAP 不渲染隐藏底栏。
 * 【入参】:168 getStringExtra("url")；:183 getStringExtra("id")；:182 的 "is_commetn" 未被读取。
 * 【初始化 :162-188】setJavaScriptEnabled(true)；h0.b(webView) 安全项（savePassword=false、移除 3 个 JS 桥）；
 *   setCacheMode(2)=LOAD_NO_CACHE；YBGWebViewClient（onPageStarted→loading、onPageFinished→content、
 *   onReceivedError 首次自动 reload 一次）；WebChromeClient.onReceivedTitle→非空网页标题；自定义蓝色返回箭头。
 *   url 非空 → 先 L2(url) 写 Cookie → 有网络才 loadUrl(url)，否则 Page.NETWORK_ERROR；url 为空 → 不加载。
 * 【Cookie L2 :110-132】详见 network/SocialReadApi.ets buildWebCookies：aesKey 为空不写；
 *   accessToken=AES(4 字段 Access-Token, aesKey)，uniqueCode=onlyCode；只写受信任域（HAP 安全边界）。
 *   源码 loadUrl 不附加自定义请求头，因此本页只写 Cookie，不调 loadUrl(url, headers)。
 * 【浏览数 :183-187】id 非空 → p.b(id) → SocialModel.K0 → POST addviewnum {xlh}（回调 p0 空实现）。
 * 【返回 :195-199】finish() 里 setResult(100)；HAP 用路由器返回，家长页无 result 消费（见交付报告）。
 */
@Entry
@Component
struct SocialReadDetailPage {
  @State pageTitle: string = SocialReadRoute.TITLE_READ;
  @State pageState: string = 'loading';
  private targetUrl: string = '';
  private articleId: string = '';
  private controller: webview.WebviewController = new webview.WebviewController();
  private webAttached: boolean = false;
  private wantLoad: boolean = false;
  private pageFailed: boolean = false;
  private autoRetried: boolean = false;

  aboutToAppear(): void {
    const rawParams: Record<string, Object> | undefined =
      router.getParams() as Record<string, Object> | undefined;
    const params: SocialReadDetailParams = SocialReadDetailParams.parse(rawParams);
    this.articleId = params.id;
    this.requestAddViewNum();
    if (params.url === '') {
      this.pageState = 'empty';
      return;
    }
    if (!UrlSecurityHelper.isSafeHttpUrl(params.url)) {
      ApiService.logError('SocialReadDetail reject non-http url');
      this.pageState = 'empty';
      return;
    }
    this.targetUrl = params.url;
    // 源码 :176 L2(this.o) 在 loadUrl 之前注入 Cookie
    this.seedCookies();
    if (!connection.hasDefaultNetSync()) {
      // 源码 :177-181 无网络 → Page.NETWORK_ERROR，不 loadUrl
      this.pageState = 'error';
      return;
    }
    this.pageState = 'loading';
    this.wantLoad = true;
  }

  /** 源码 :183-187：id 非空 → ReadPresenter.b(id) → SocialModel.K0（失败静默，仅日志） */
  private requestAddViewNum(): void {
    if (this.articleId === '') {
      return;
    }
    SocialReadApi.addViewNum(this.articleId)
      .then((response: ApiResponse<Object>) => {
        if (!ApiService.isSuccess(response)) {
          ApiService.logError('addviewnum code=' + response.code);
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('addviewnum fail: ' + error.message);
      });
  }

  /** 源码 L2(url) :122-131：CookieManager.setCookie(url, "accessToken=..."), setCookie(url, "uniqueCode=...") */
  private seedCookies(): void {
    const cookies: string[] = SocialReadApi.buildWebCookies(this.targetUrl);
    for (const cookie of cookies) {
      try {
        webview.WebCookieManager.configCookieSync(this.targetUrl, cookie);
      } catch (error) {
        const be = error as BusinessError;
        ApiService.logError('SocialReadDetail cookie fail: ' + be.message);
      }
    }
  }

  /** 源码 f1() 尾部 loadUrl(url) / Web 组件挂载完成后才可 loadUrl */
  private onWebAttached(): void {
    this.webAttached = true;
    if (this.wantLoad && this.targetUrl !== '') {
      this.wantLoad = false;
      this.controller.loadUrl(this.targetUrl);
    }
  }

  /** 错误态"重试"：源码 f2() :191-193 重新 loadUrl；HAP 先复核网络（无网保持真实错误态） */
  private retryLoad(): void {
    if (this.targetUrl === '') {
      this.pageState = 'empty';
      return;
    }
    if (!connection.hasDefaultNetSync()) {
      this.pageState = 'error';
      return;
    }
    this.pageFailed = false;
    this.pageState = 'loading';
    if (this.webAttached) {
      this.controller.loadUrl(this.targetUrl);
    } else {
      this.wantLoad = true;
    }
  }

  /** 源码 a.onPageStarted :54-59 → u2(q) 加载态 */
  private handlePageBegin(): void {
    this.pageFailed = false;
    if (this.pageState !== 'empty') {
      this.pageState = 'loading';
    }
  }

  /** 源码 a.onPageFinished :47-52 → v(q) 内容态（出错后不被 end 回调覆盖） */
  private handlePageEnd(): void {
    if (!this.pageFailed && this.pageState !== 'empty') {
      this.pageState = 'content';
    }
  }

  /** 源码 b.onReceivedTitle :71-77：非空标题才替换（初始"阅读"） */
  private handleTitle(title: string): void {
    if (title !== '') {
      this.pageTitle = title;
    }
  }

  /**
   * 源码 a.onReceivedError :61-64 → YBGWebViewClient.onReceivedError（:39-47）：
   * 首次错误 f13171d true→false 并 webView.reload()，之后错误交父类（内容态失败）。
   * 仅主文档错误处理；子资源错误不触发整页错误态。
   */
  private handleWebError(event: OnErrorReceiveEvent): void {
    if (!event.request.isMainFrame()) {
      return;
    }
    const code: number = event.error.getErrorCode();
    ApiService.logError('SocialReadDetail web error code=' + code);
    this.pageFailed = true;
    if (!this.autoRetried) {
      this.autoRetried = true;
      try {
        this.controller.refresh();
        return;
      } catch (error) {
        const be = error as BusinessError;
        ApiService.logError('SocialReadDetail refresh fail: ' + be.message);
      }
    }
    this.pageState = 'error';
  }

  /** 源码布局 toolbar_normal + WebView；标题单行居中省略（ArkUI 无原生 MIDDLE 省略，用尾部省略替代） */
  @Builder
  webLayer() {
    Web({ src: '', controller: this.controller })
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.white'))
      .javaScriptAccess(true)                 // :169 setJavaScriptEnabled(true)
      .cacheMode(CacheMode.Online)            // :172 setCacheMode(2)=LOAD_NO_CACHE
      .fileAccess(false)                      // HAP 安全加固（与 WebViewPage/NewsPage 一致）
      .zoomAccess(false)                      // 与 HAP WebViewPage 默认一致
      .onControllerAttached(() => {
        this.onWebAttached();
      })
      .onPageBegin(() => {
        this.handlePageBegin();
      })
      .onPageEnd(() => {
        this.handlePageEnd();
      })
      .onTitleReceive((event: OnTitleReceiveEvent) => {
        this.handleTitle(event.title);
      })
      .onErrorReceive((event: OnErrorReceiveEvent) => {
        this.handleWebError(event);
      })
  }

  /** 加载态：MultiStateView loading */
  @Builder
  loadingOverlay() {
    Column() {
      LoadingView()
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.main_bg'))
  }

  /** 空态：url 为空或非 http(s) 时不加载（源码 :175 url 为空直接不加载 → 空白内容态） */
  @Builder
  emptyOverlay() {
    Column() {
      EmptyView({ tipText: '暂无内容' })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.main_bg'))
  }

  /** 错误态：MultiStateView error_view（NETWORK_ERROR/加载失败，点击重试=f2 重载） */
  @Builder
  errorOverlay() {
    Column() {
      Image($r('app.media.mobile_campus_page_internet'))
        .width(120)
        .objectFit(ImageFit.Contain)
      Text('网络好像有点问题，过一会再试吧')
        .fontSize(14)
        .fontColor($r('app.color.sdmu_text_hint'))
        .margin({ top: 16 })
      Text('重试')
        .fontSize(15)
        .fontColor($r('app.color.white'))
        .padding({ left: 17, right: 17, top: 4, bottom: 4 })
        .backgroundColor($r('app.color.blue_default'))
        .margin({ top: 16 })
        .hoverEffect(HoverEffect.Highlight)
        .onClick(() => {
          this.retryLoad();
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.main_bg'))
  }

  build() {
    Column() {
      TitleBar({ title: this.pageTitle, showBack: true })
      Stack() {
        this.webLayer()
        if (this.pageState === 'loading') {
          this.loadingOverlay()
        } else if (this.pageState === 'empty') {
          this.emptyOverlay()
        } else if (this.pageState === 'error') {
          this.errorOverlay()
        }
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.main_bg'))
  }
}
