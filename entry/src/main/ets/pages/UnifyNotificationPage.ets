import { router, display } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { TitleBar } from '../components/TitleBar';
import { LoadingView } from '../components/LoadingView';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { FilePreviewHelper, FilePreviewResult } from '../common/FilePreviewHelper';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { UnifyNotificationBean, UnifyNotificationConfigBean, UnifyNotificationTabBean,
  UnifyNotificationDetailBean, UnifyNotificationReadBean,
  UnifyNotificationAttachmentBean } from '../model/UnifyNotificationModel';

/**
 * 统一资讯（统一通知）页 — 源码级翻译（UnifyNotificationActivity2.java 496 行 + RefreshActivity.java +
 * main/g/g.java + 实体/adapter/widget 逐行 → ArkTS）：
 *
 * 【路由入参】源码 y(Intent)：SerializableExtra("appInfo") = AppInfo{YYID,YYMC}；
 *   HAP 兼容路由参 { appInfo: {YYID,YYMC} } 与扁平 { yyid, yymc }（禁止编造，缺省走真实失败态）。
 * 【标题】T1：appInfo.YYMC 非空用之，否则"统一资讯"。
 * 【首屏 f1】hint"输入标题进行搜索..."→ Y2(Tab 横滑 CenterLayoutManager+UnifyNotificationTabAdapter)
 *   → X2(列表 adapter+空态视图) → g.T0(YYID) POST /homepageModule/getInfomationMKConfig {mkid}（加密通道）。
 *   失败 d.f → MultiStateView error。成功 d.g：JKDZQZ 空或 LMS 空 → llBuildLayout"建设中..."可见 +
 *   toast"配置出错请重试！"；否则 a3(config)。
 * 【a3】tabs=LMS；LMS.size==1 隐藏 rlTabLayout；按 appInfo.YYID==ZXLMID 取选中下标（后者覆盖前者）→ V2。
 * 【V2】C.e(LMLX) 列表图标类型 / C.d(SFXSYD==1 未读红点开关) → g.W0(JKDZQZ) → g.U0(LMLX, 搜索词 trim,
 *   page, size=10) POST JKDZQZ+/ly-pd-mb/information/api/information/listFromPortal（门户固定密钥通道）。
 *   失败 k.f → 空态视图=错误视图（重试 → e 类 V2 当前 Tab，不重置 page）。成功 k.g → 空态视图按搜索词
 *   空/非空取"暂无数据"/"没有找到相关内容" → N2：page==1 覆盖，page>1 追加；size<10 视为无更多。
 * 【Tab】UnifyNotificationTabAdapter：选中 #1B68B7/#191B68B7，未选 #999999/#F8F8F8，4vp 圆角，
 *   首项左 15vp、末项右 45vp、其余 4vp；点击 i 类：同项忽略 → B=i、page=1、刷新。
 * 【排序/类型筛选】ivSort → widget f(UnifyNotificationTabDialog)：标题"类型筛选" 2 列网格，选中项点击无操作，
 *   换项 → j 类：B=i、刷新、关弹窗（j 类不重置 page，源码保真）。
 * 【列表项】UnifyNotificationSecondAdapter(mobile_campus_view_unify_notification_item.xml)：
 *   16vp 图标(top=="1"→top；否则 LMLX=="9"→notification：other) + 未读红点 5vp(showUnread && isReaded=="0")
 *   + 标题 16fp #333 + "来源："+(website 空取 creator) 13fp #999 mt8 + "时间："+date 13fp #999 mt4 + 0.5vp #e7e7e7。
 *   ⚠ HAP 缺 icon_unify_notification_top/other/sort/empty_with_search/detail_* 资源，用已有同族图标降级（见下）。
 * 【点击项】f 类 onItemClick → Z2 已读上报 + W2 打开：
 *   - Z2：isReaded=="0" → g.X0([{id, type:"2"}]) POST setRead；成功 → 回写 isReaded="1" 并刷新该项（源码另发
 *     EventBus 63，HAP 无订阅方）。
 *   - W2：url 非空且 startsWith("http") → app.util.a.m 打开外部 Web（HAP：pages/WebViewPage）；
 *     否则 g.V0(id,type:"2") POST detailFromPortal → activityTitle=当前 Tab.LMMC →
 *     原 WebViewWithHtmlActivity.R2(jsonStr)。HAP 无该辅助页：不编造路由，页内详情浮层还原
 *     （标题 20fp/来源/时间/正文 HTML/附件列表 + FilePreviewHelper.downloadAndPreview 下载预览附件）。
 * 【搜索】tvSearch 为只读点击框（不是 EditText）：点击 b 类 → b3(tvSearch 文本)；ivClear 可见性随文本非空
 *   （TextWatcher）→ a 类 b3("")；b3 → KeywordSearchPage {title: yymc, keyword, from:"UnifyNotification"}。
 *   回传：KeywordSearchPage 写 AppStorage 'keyword_search_result'（EventBus 64 的 HAP 约定）→ onPageShow 消费：
 *   非空回填+重查；为空且当前也空则返回，否则清空+重查（c2，L2 不重置 page，源码保真）。
 * 【刷新】RefreshActivity：m=1/n=10；下拉 M2(0)→m=1+L2；上拉 M2(1)→m++ + L2；N2 见上。
 * 【HAP 等价说明】原全局 loading 对话框 g0.h/b → @State 加载态（LoadingView / 列表"请求中..."）；
 *   MultiStateView q 的 error → 页级错误视图（重试重新 loadConfig）。
 */
@Entry
@Component
struct UnifyNotificationPage {
  @State pageTitle: string = '统一资讯';
  @State pageState: string = 'loading';
  @State configBroken: boolean = false;
  @State tabs: UnifyNotificationTabBean[] = [];
  @State selectedIndex: number = 0;
  @State showTabDialog: boolean = false;
  @State listType: string = '';
  @State showUnreadDot: boolean = true;
  @State items: UnifyNotificationBean[] = [];
  @State listLoading: boolean = true;
  @State listFailed: boolean = false;
  @State refreshing: boolean = false;
  @State loadingMore: boolean = false;
  @State loadMoreFailed: boolean = false;
  @State noMore: boolean = false;
  @State searchText: string = '';
  @State detailVisible: boolean = false;
  @State detailActivityTitle: string = '';
  @State detailTitle: string = '';
  @State detailSource: string = '';
  @State detailTime: string = '';
  @State detailContent: string = '';
  @State detailAttachments: UnifyNotificationAttachmentBean[] = [];
  @StorageProp('currentBreakpoint') currentBreakpoint: string = 'sm';

  private yyid: string = '';
  private yymc: string = '统一资讯';
  private config: UnifyNotificationConfigBean | null = null;
  /** RefreshActivity.m / n */
  private page: number = 1;
  private pageSize: number = 10;
  private requestSeq: number = 0;
  private waitingSearchResult: boolean = false;
  private tabScroller: Scroller = new Scroller();

  aboutToAppear(): void {
    const params: Record<string, Object> | undefined = router.getParams() as Record<string, Object> | undefined;
    if (params !== undefined && params !== null) {
      const appInfoObj: Object = params['appInfo'];
      if (appInfoObj !== undefined && appInfoObj !== null && typeof appInfoObj === 'object') {
        const infoRec: Record<string, Object> = appInfoObj as Record<string, Object>;
        this.yyid = UnifyNotificationPage.pickStr(infoRec, ['YYID', 'yyid']);
        const infoName: string = UnifyNotificationPage.pickStr(infoRec, ['YYMC', 'yymc']);
        if (infoName !== '') {
          this.yymc = infoName;
        }
      }
      if (this.yyid === '') {
        this.yyid = UnifyNotificationPage.pickStr(params, ['yyid', 'YYID']);
      }
      const flatName: string = UnifyNotificationPage.pickStr(params, ['yymc', 'YYMC']);
      if (flatName !== '') {
        this.yymc = flatName;
      }
    }
    // T1：yymc = appInfo.getYYMC()，空则"统一资讯"
    this.pageTitle = this.yymc;
    this.loadConfig();
  }

  /** 源码 TextUtils.isEmpty 取值：只接受 string/number 标量，不编造 */
  private static pickStr(rec: Record<string, Object>, keys: string[]): string {
    for (const key of keys) {
      const value: Object = rec[key];
      if (typeof value === 'string') {
        return value as string;
      }
      if (typeof value === 'number') {
        return String(value as number);
      }
    }
    return '';
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  /** 源码 f1 尾部 g.T0：mkid = appInfo.YYID → 配置（d 回调） */
  private loadConfig(): void {
    this.pageState = 'loading';
    this.configBroken = false;
    ApiService.getUnifyNotificationConfig(this.yyid)
      .then((resp: ApiResponse<UnifyNotificationConfigBean>) => {
        if (resp.code === 1000) {
          this.pageState = 'error';
          return;
        }
        if (resp.code !== 0) {
          ApiService.logError('UnifyNotificationPage config fail code=' + resp.code + ' msg=' + resp.message);
          this.pageState = 'error';
          return;
        }
        this.onConfigResult(resp.data);
      })
      .catch((error: BusinessError) => {
        ApiService.logError('UnifyNotificationPage config error: ' + error.message);
        this.pageState = 'error';
      });
  }

  /** 源码 d.g：JKDZQZ 空 || LMS 空 → 建设中布局 + toast"配置出错请重试！"；否则 a3 */
  private onConfigResult(cfg: UnifyNotificationConfigBean): void {
    if (cfg.JKDZQZ === '' || cfg.LMS.length <= 0) {
      this.pageState = 'ready';
      this.configBroken = true;
      this.toast('配置出错请重试！');
      return;
    }
    this.config = cfg;
    this.configBroken = false;
    this.pageState = 'ready';
    this.applyConfig(cfg);
  }

  /** 源码 a3：栏目下发、按 YYID==ZXLMID 定位选中项（遍历取最后命中）、刷新首个列表 */
  private applyConfig(cfg: UnifyNotificationConfigBean): void {
    this.tabs = cfg.LMS;
    let selected: number = 0;
    for (let i = 0; i < cfg.LMS.length; i++) {
      if (this.yyid === cfg.LMS[i].ZXLMID) {
        selected = i;
      }
    }
    this.selectedIndex = selected;
    this.scrollTabToCenter(selected);
    this.loadListForCurrentTab();
  }

  private currentTab(): UnifyNotificationTabBean | null {
    if (this.selectedIndex < 0 || this.selectedIndex >= this.tabs.length) {
      return null;
    }
    return this.tabs[this.selectedIndex];
  }

  private scrollTabToCenter(index: number): void {
    if (this.tabs.length <= 1) {
      return;
    }
    try {
      this.tabScroller.scrollToIndex(index, true, ScrollAlign.CENTER);
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('UnifyNotificationPage scrollTab fail: ' + be.message);
    }
  }

  /** 源码 b3：w.f(KeywordSearchPage, {title: yymc, keyword, from:"UnifyNotification"}) */
  private openKeywordSearch(keyword: string): void {
    this.waitingSearchResult = true;
    router.pushUrl({
      url: 'pages/KeywordSearchPage',
      params: { 'title': this.yymc, 'keyword': keyword, 'from': 'UnifyNotification' }
    }).catch((error: BusinessError) => {
      this.waitingSearchResult = false;
      ApiService.logError('UnifyNotificationPage openKeywordSearch fail: ' + error.message);
    });
  }

  /** 源码 c2(EventBusBean)：code==64 回填关键词并 L2 重查 */
  onPageShow(): void {
    if (!this.waitingSearchResult) {
      return;
    }
    this.waitingSearchResult = false;
    const stored: string | undefined = AppStorage.get<string>('keyword_search_result');
    const str: string = stored === undefined ? '' : stored;
    if (str !== '') {
      this.searchText = str;
      this.reloadByKeywordSearch();
      return;
    }
    if (this.searchText === '') {
      return;
    }
    this.searchText = '';
    this.reloadByKeywordSearch();
  }

  /** 源码 c2：g0.h + L2()（不重置 m，源码保真） */
  private reloadByKeywordSearch(): void {
    this.loadMoreFailed = false;
    this.listLoading = true;
    this.loadListForCurrentTab();
  }

  /** 源码 V2：C.e(LMLX)、C.d(SFXSYD==1)、g.W0(JKDZQZ)、g.U0(LMLX, 搜索词, m, n) */
  private loadListForCurrentTab(): void {
    const tab: UnifyNotificationTabBean | null = this.currentTab();
    const cfg: UnifyNotificationConfigBean | null = this.config;
    if (tab === null || cfg === null) {
      return;
    }
    this.listType = tab.LMLX;
    this.showUnreadDot = tab.SFXSYD === 1;
    const keyword: string = this.searchText.trim();
    this.requestSeq = this.requestSeq + 1;
    const reqId: number = this.requestSeq;
    this.listLoading = true;
    ApiService.getUnifyNotificationList(cfg.JKDZQZ, tab.LMLX, keyword, String(this.page), String(this.pageSize))
      .then((resp: ApiResponse<UnifyNotificationBean[]>) => {
        if (reqId !== this.requestSeq) {
          return;
        }
        this.refreshing = false;
        this.listLoading = false;
        if (resp.code === 1000) {
          this.loadingMore = false;
          return;
        }
        if (resp.code === 0) {
          this.applyListResult(resp.data);
          return;
        }
        this.handleListFailure(resp.message, 'code=' + resp.code);
      })
      .catch((error: BusinessError) => {
        if (reqId !== this.requestSeq) {
          return;
        }
        this.refreshing = false;
        this.listLoading = false;
        this.handleListFailure(error.message, 'catch');
      });
  }

  /** 源码 N2：m!=1 → finishLoadMore + addData；m==1 → finishRefresh + setNewData；size<n 无更多 */
  private applyListResult(list: UnifyNotificationBean[]): void {
    const isAppend: boolean = this.page !== 1;
    this.listLoading = false;
    this.loadingMore = false;
    this.loadMoreFailed = false;
    this.listFailed = false;
    if (isAppend) {
      this.items = this.items.concat(list);
    } else {
      this.items = list;
    }
    this.noMore = list.length < this.pageSize;
  }

  /** 源码 k.f：失败 f → C.setEmptyView(G) + N2(C, null)；上拉失败保留旧数据（finishLoadMore 失败态） */
  private handleListFailure(message: string, detail: string): void {
    ApiService.logError('UnifyNotificationPage list fail ' + detail + ' msg=' + message);
    if (this.page !== 1) {
      this.loadingMore = false;
      this.loadMoreFailed = true;
      return;
    }
    this.items = [];
    this.listFailed = true;
    this.noMore = true;
    this.loadingMore = false;
    this.loadMoreFailed = false;
  }

  /** RefreshActivity.M2(0)：m=1 → L2 */
  private onRefresh(): void {
    if (this.listLoading) {
      this.refreshing = false;
      return;
    }
    this.refreshing = true;
    this.page = 1;
    this.loadMoreFailed = false;
    this.loadListForCurrentTab();
  }

  /** RefreshActivity.M2(1)：m++ → L2（上拉失败后重试同页，不重复递增） */
  private onLoadMore(): void {
    if (this.listLoading || this.loadingMore || this.noMore || this.items.length === 0) {
      return;
    }
    if (!this.loadMoreFailed) {
      this.page = this.page + 1;
    }
    this.loadMoreFailed = false;
    this.loadingMore = true;
    this.loadListForCurrentTab();
  }

  /** 源码 i 类 onItemChildClick：同项忽略；B=i、z.e(i)、m=1、V2(tab) */
  private onTabRowClick(index: number): void {
    if (index === this.selectedIndex) {
      return;
    }
    this.selectedIndex = index;
    this.scrollTabToCenter(index);
    this.page = 1;
    this.loadMoreFailed = false;
    this.loadListForCurrentTab();
  }

  /** 源码 j 类 c(view,i)：同项无操作（弹窗保持）；换项 → B=i、V2、dismiss（不重置 m，源码保真） */
  private onDialogTabClick(index: number): void {
    if (index === this.selectedIndex) {
      return;
    }
    this.selectedIndex = index;
    this.showTabDialog = false;
    this.scrollTabToCenter(index);
    this.loadMoreFailed = false;
    this.loadListForCurrentTab();
  }

  /** 源码 c 类 ivSort → A.s(B)（A==null 或 isShowing 时不重复弹出） */
  private openTabDialog(): void {
    if (this.tabs.length === 0) {
      return;
    }
    this.showTabDialog = true;
  }

  /** 源码 e 类 tvReload：g0.h + V2(当前 Tab)（不重置 page） */
  private retryCurrentTab(): void {
    this.listFailed = false;
    this.loadingMore = false;
    this.listLoading = true;
    this.loadListForCurrentTab();
  }

  /** UnifyNotificationTabAdapter 首末项 padding：首项左 15vp(非首 4)、末项右 45vp、上下 8vp */
  private tabPadLeft(index: number): number {
    return index === 0 ? 15 : 4;
  }

  private tabPadRight(index: number): number {
    return index === this.tabs.length - 1 ? 45 : 4;
  }

  /** widget f.p()：minHeight=屏高/3-43；超 20 项高=屏高*7/9-51 */
  private dialogGridHeight(): number {
    const rows: number = Math.ceil(this.tabs.length / 2);
    let height: number = rows * 52 + 15;
    const screenVp: number = this.getUIContext().px2vp(display.getDefaultDisplaySync().height);
    const minHeight: number = screenVp / 3 - 43;
    if (height < minHeight) {
      height = minHeight;
    }
    if (this.tabs.length > 20) {
      const maxHeight: number = screenVp * 7 / 9 - 51;
      if (height > maxHeight) {
        height = maxHeight;
      }
    }
    return height;
  }

  /**
   * UnifyNotificationSecondAdapter.convert 图标分支：
   *   top=="1" → icon_unify_notification_top；LMLX=="9" → icon_unify_notification_notification；否则 other。
   * HAP 缺 top/other 两个 mipmap，降级为已有同族图标（不新增资源文件，见报告）。
   */
  private itemIcon(item: UnifyNotificationBean): Resource {
    if (item.top === '1') {
      return $r('app.media.icon_unify_notification_notification');
    }
    if (this.listType === '9') {
      return $r('app.media.icon_unify_notification_notification');
    }
    return $r('app.media.icon_unify_notification');
  }

  /** UnifyNotificationSecondAdapter：website 空回退 creator */
  private itemSource(item: UnifyNotificationBean): string {
    return item.website === '' ? item.creator : item.website;
  }

  private itemKey(item: UnifyNotificationBean, index: number): string {
    return index.toString() + '_' + item.id + '_' + item.isReaded + '_' + item.top + '_' +
      this.listType + '_' + (this.showUnreadDot ? '1' : '0') + '_' + item.title;
  }

  /** 源码 f 类 onItemClick：先 Z2 已读上报，再 W2 打开 */
  private onItemClick(item: UnifyNotificationBean): void {
    this.markRead(item);
    this.openDetail(item);
  }

  /** 源码 Z2：isReaded=="0" → g.W0(JKDZQZ) + g.X0([{id, type:"2"}]) */
  private markRead(item: UnifyNotificationBean): void {
    if (item.isReaded !== '0') {
      return;
    }
    const cfg: UnifyNotificationConfigBean | null = this.config;
    if (cfg === null) {
      return;
    }
    const list: UnifyNotificationReadBean[] = [new UnifyNotificationReadBean(item.id, '2')];
    ApiService.setUnifyNotificationRead(cfg.JKDZQZ, list)
      .then((resp: ApiResponse<Object>) => {
        if (resp.code !== 0) {
          ApiService.logError('UnifyNotificationPage setRead fail code=' + resp.code + ' msg=' + resp.message);
          return;
        }
        // 源码 g 回调：f.a(63, null) → getData().get(i).setIsReaded("1") + notifyItemChanged(i)
        this.applyReadState(item);
      })
      .catch((error: BusinessError) => {
        ApiService.logError('UnifyNotificationPage setRead error: ' + error.message);
      });
  }

  /** 源码 notifyItemChanged(i)：替换目标行 isReaded="1"（ArkTS 换引用触发刷新） */
  private applyReadState(target: UnifyNotificationBean): void {
    const next: UnifyNotificationBean[] = [];
    for (const one of this.items) {
      if (one === target) {
        const copy: UnifyNotificationBean = new UnifyNotificationBean();
        copy.creator = one.creator;
        copy.date = one.date;
        copy.id = one.id;
        copy.isReaded = '1';
        copy.pic = one.pic;
        copy.title = one.title;
        copy.top = one.top;
        copy.type = one.type;
        copy.url = one.url;
        copy.website = one.website;
        next.push(copy);
      } else {
        next.push(one);
      }
    }
    this.items = next;
  }

  /** 源码 W2：url 以 http 开头 → 外链；否则 g.W0(JKDZQZ)+g.V0(id) 取详情 */
  private openDetail(item: UnifyNotificationBean): void {
    const url: string = item.url;
    if (url !== '' && url.startsWith('http')) {
      // 源码 app.util.a.m：WebView 路由 {appInfo:{YYID:"xgma_yyid", URL:url, LX:"4"}, h5:true, isLoadOnly:true}
      router.pushUrl({ url: 'pages/WebViewPage', params: { 'url': url, 'title': '' } }).catch((error: BusinessError) => {
        ApiService.logError('UnifyNotificationPage open url fail: ' + error.message);
      });
      return;
    }
    const cfg: UnifyNotificationConfigBean | null = this.config;
    if (cfg === null) {
      return;
    }
    ApiService.getUnifyNotificationDetail(cfg.JKDZQZ, item.id)
      .then((resp: ApiResponse<UnifyNotificationDetailBean>) => {
        if (resp.code === 0) {
          this.showHtmlDetail(resp.data);
          return;
        }
        ApiService.logError('UnifyNotificationPage detail fail code=' + resp.code + ' msg=' + resp.message);
      })
      .catch((error: BusinessError) => {
        ApiService.logError('UnifyNotificationPage detail error: ' + error.message);
      });
  }

  /** 源码 h.g：detail.setActivityTitle(当前 Tab.LMMC) → WebViewWithHtmlActivity.R2(jsonStr) */
  private showHtmlDetail(detail: UnifyNotificationDetailBean): void {
    const tab: UnifyNotificationTabBean | null = this.currentTab();
    this.detailActivityTitle = tab !== null ? tab.LMMC : '';
    this.detailTitle = detail.title;
    this.detailSource = detail.website !== '' ? detail.website : detail.creator;
    this.detailTime = detail.date;
    this.detailContent = detail.portalContent.content;
    this.detailAttachments = detail.portalContent.attachmentList.slice();
    this.detailVisible = true;
  }

  /** WebViewWithHtmlActivity.N2：空地址 toast"下载地址无效"，空名用时间戳；下载完成打开/失败提示 */
  private openAttachment(att: UnifyNotificationAttachmentBean): void {
    if (att.attachmentUrl === '') {
      this.toast('下载地址无效');
      return;
    }
    const fileName: string = att.attachmentName === '' ? ('附件_' + Date.now()) : att.attachmentName;
    const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    FilePreviewHelper.downloadAndPreview(ctx, att.attachmentUrl, fileName, 'download')
      .then((res: FilePreviewResult) => {
        if (res.success) {
          this.toast('下载完成');
          return;
        }
        this.toast(res.message === '' ? '下载失败' : res.message);
      })
      .catch((error: BusinessError) => {
        ApiService.logError('UnifyNotificationPage attachment fail: ' + error.message);
        this.toast('下载失败');
      });
  }

  /** 返回键：详情浮层优先关闭，其次关类型筛选弹窗（对应 dialog canceledOnTouchOutside/back） */
  onBackPress(): boolean {
    if (this.detailVisible) {
      this.detailVisible = false;
      return true;
    }
    if (this.showTabDialog) {
      this.showTabDialog = false;
      return true;
    }
    return false;
  }

  build() {
    Stack() {
      Column() {
        TitleBar({ title: this.pageTitle, showBack: true })
        if (this.pageState === 'loading') {
          Column() {
            LoadingView()
          }
          .width('100%')
          .layoutWeight(1)
        } else if (this.pageState === 'error') {
          this.pageErrorView()
        } else if (this.configBroken) {
          this.buildLayoutView()
        } else {
          this.contentView()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.main_bg'))

      if (this.detailVisible) {
        this.detailOverlay()
      }
      if (this.showTabDialog) {
        this.tabDialogOverlay()
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 源码 d.f → s2(q)：MultiStateView error（error_view：mobile_campus_page_error） */
  @Builder
  pageErrorView() {
    Column() {
      Image($r('app.media.mobile_campus_page_error'))
        .width(160)
        .objectFit(ImageFit.Contain)
      Text('加载失败，点击重试')
        .fontSize(13)
        .fontColor('#b7b7b7')
        .margin({ top: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.loadConfig();
    })
  }

  /** 源码 llBuildLayout：icon_unify_todo_build 241x116 + "建设中..." 16fp #bbd2e3 */
  @Builder
  buildLayoutView() {
    Column() {
      Image($r('app.media.icon_unify_todo_build'))
        .width(241)
        .height(116)
        .objectFit(ImageFit.Cover)
        .margin({ top: 10, bottom: 10 })
      Text('建设中...')
        .fontSize(16)
        .fontColor('#bbd2e3')
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.white'))
  }

  /** 配置成功后的内容区：搜索框 + 10vp 间隔 + 栏目行(多栏目才显示) + 列表 */
  @Builder
  contentView() {
    Column() {
      this.searchRow()
      Row()
        .width('100%')
        .height(10)
        .backgroundColor('#f2f2f2')
      if (this.tabs.length > 1) {
        this.tabRow()
      }
      if (this.items.length > 0) {
        Refresh({ refreshing: this.refreshing }) {
          List() {
            ForEach(this.items, (item: UnifyNotificationBean, index: number) => {
              ListItem() {
                this.notificationItem(item, index)
              }
            }, (item: UnifyNotificationBean, index: number) => this.itemKey(item, index))
            if (this.loadingMore || this.noMore || this.loadMoreFailed) {
              ListItem() {
                this.listFooter()
              }
            }
          }
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.None)
          .onReachEnd(() => {
            this.onLoadMore();
          })
        }
        .width('100%')
        .layoutWeight(1)
        .onRefreshing(() => {
          this.onRefresh();
        })
      } else {
        this.listStateView()
      }
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor($r('app.color.white'))
    .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
    .alignSelf(ItemAlign.Center)
  }

  /** tvSearch（BLTextView 圆角3 #f2f2f2 13sp 图标 icon_unify_todo_search）+ ivClear（icon_search_history_clear） */
  @Builder
  searchRow() {
    Row() {
      Stack({ alignContent: Alignment.End }) {
        Row() {
          Image($r('app.media.icon_unify_todo_search'))
            .width(16)
            .height(16)
            .objectFit(ImageFit.Contain)
            .margin({ left: 12 })
          Text(this.searchText !== '' ? this.searchText : '输入标题进行搜索...')
            .fontSize(13)
            .fontColor(this.searchText !== '' ? '#333333' : '#999999')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
            .margin({ left: 8.5 })
        }
        .width('100%')
        .height(34)
        .borderRadius(3)
        .backgroundColor('#f2f2f2')
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          // b 类 tvSearch onClick：b3(tvSearch.getText().toString())
          this.openKeywordSearch(this.searchText);
        })
        if (this.searchText !== '') {
          Row() {
            Image($r('app.media.icon_search_history_clear'))
              .width(20)
              .height(13.5)
              .objectFit(ImageFit.None)
          }
          .padding({ left: 10, right: 12, top: 8, bottom: 8 })
          .onClick(() => {
            // a 类 ivClear onClick：b3("")
            this.openKeywordSearch('');
          })
        }
      }
      .layoutWeight(1)
      .height(34)
    }
    .width('100%')
    .padding({ left: 15, right: 15, top: 6, bottom: 6 })
    .backgroundColor($r('app.color.white'))
  }

  /** rlTabLayout：横滑栏目（CenterLayoutManager）+ ivSort（55x28，paddingRight 15） */
  @Builder
  tabRow() {
    Row() {
      List({ space: 0, scroller: this.tabScroller }) {
        ForEach(this.tabs, (tab: UnifyNotificationTabBean, index: number) => {
          ListItem() {
            Text(tab.LMMC)
              .fontSize(13)
              .fontColor(index === this.selectedIndex ? '#1B68B7' : '#999999')
              .backgroundColor(index === this.selectedIndex ? '#191B68B7' : '#F8F8F8')
              .borderRadius(4)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .onClick(() => {
                this.onTabRowClick(index);
              })
          }
          .padding({ left: this.tabPadLeft(index), right: this.tabPadRight(index), top: 8, bottom: 8 })
        }, (tab: UnifyNotificationTabBean, index: number) =>
          'tab_' + index.toString() + '_' + tab.LMMC + '_' + (index === this.selectedIndex ? '1' : '0'))
      }
      .listDirection(Axis.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.None)
      .padding({ left: 11, right: 11 })
      .height(46)
      .layoutWeight(1)

      // 源码 icon_unify_notification_sort（HAP 缺资源 → icon_unify_todo_sort 降级）
      Image($r('app.media.icon_unify_todo_sort'))
        .width(55)
        .height(28)
        .objectFit(ImageFit.Contain)
        .padding({ right: 15 })
        .onClick(() => {
          this.openTabDialog();
        })
    }
    .width('100%')
    .backgroundColor($r('app.color.white'))
    .alignItems(VerticalAlign.Center)
  }

  /** mobile_campus_view_unify_notification_item.xml 逐行 */
  @Builder
  notificationItem(item: UnifyNotificationBean, index: number) {
    Column() {
      Row() {
        Stack({ alignContent: Alignment.TopEnd }) {
          Image(this.itemIcon(item))
            .width(16)
            .height(16)
            .objectFit(ImageFit.Contain)
          if (this.showUnreadDot && item.isReaded === '0') {
            Row()
              .width(5)
              .height(5)
              .borderRadius(2.5)
              .backgroundColor($r('app.color.read_dot_bg'))
          }
        }
        .width(16)
        .height(16)
        .margin({ top: 3.5 })

        Column() {
          Text(item.title)
            .fontSize(16)
            .fontColor('#333333')
            .width('100%')
          if (this.itemSource(item) !== '') {
            Text('来源：' + this.itemSource(item))
              .fontSize(13)
              .fontColor('#999999')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .padding({ right: 15 })
              .margin({ top: 8 })
              .width('100%')
          }
          if (item.date !== '') {
            Text('时间：' + item.date)
              .fontSize(13)
              .fontColor('#999999')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: 4 })
              .width('100%')
          }
        }
        .layoutWeight(1)
        .padding({ left: 10 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ left: 15, right: 15, top: 12, bottom: 12 })
      .alignItems(VerticalAlign.Top)

      Row()
        .width('100%')
        .height(0.5)
        .backgroundColor('#e7e7e7')
    }
    .width('100%')
    .backgroundColor($r('app.color.white'))
    .onClick(() => {
      this.onItemClick(item);
    })
  }

  /** 列表空态：loading D / error G / 搜索无结果 F / 无数据 E（layouts layout_home_unify_todo_*） */
  @Builder
  listStateView() {
    if (this.listLoading) {
      Column() {
        Image($r('app.media.icon_unify_todo_loading'))
          .width(240)
          .height(105)
          .objectFit(ImageFit.Cover)
          .margin({ bottom: 10 })
        Text('请求中...')
          .fontSize(16)
          .fontColor('#bbd2e3')
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.white'))
    } else if (this.listFailed) {
      Column() {
        Image($r('app.media.icon_unify_todo_error'))
          .width(241)
          .height(116)
          .objectFit(ImageFit.Cover)
          .margin({ bottom: 10 })
        Text('请求失败，请点击重试')
          .fontSize(16)
          .fontColor('#bbd2e3')
        Text('重试')
          .fontSize(14)
          .fontColor('#1b68b7')
          .padding({ left: 30, right: 30, top: 5, bottom: 5 })
          .margin({ top: 12 })
          .borderRadius(4)
          .border({ width: 1, color: '#1b68b7' })
          .onClick(() => {
            this.retryCurrentTab();
          })
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.white'))
    } else if (this.searchText.trim() !== '') {
      Column() {
        // 源码 icon_unify_notification_empty_with_search（HAP 缺资源 → icon_unify_todo_notification_empty 降级）
        Image($r('app.media.icon_unify_todo_notification_empty'))
          .width(160)
          .height(160)
          .objectFit(ImageFit.Cover)
          .margin({ bottom: 12 })
        Text('没有找到相关内容')
          .fontSize(16)
          .fontColor('#555555')
          .margin({ bottom: 12 })
        Text('换个关键词试试吧')
          .fontSize(13)
          .fontColor('#b7b7b7')
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.white'))
    } else {
      Column() {
        Image($r('app.media.icon_unify_todo_empty'))
          .width(240)
          .height(105)
          .objectFit(ImageFit.Cover)
          .margin({ bottom: 10 })
        Text('暂无数据')
          .fontSize(16)
          .fontColor('#bbd2e3')
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.white'))
    }
  }

  /** SmartRefresh ClassicsFooter 等价：正在加载... / 没有更多数据了 / 加载失败（点击重试） */
  @Builder
  listFooter() {
    if (this.loadingMore) {
      Row() {
        LoadingProgress()
          .width(20)
          .height(20)
          .color('#999999')
        Text('正在加载...')
          .fontSize(13)
          .fontColor('#999999')
          .margin({ left: 8 })
      }
      .width('100%')
      .height(48)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
    } else if (this.loadMoreFailed) {
      Text('加载失败')
        .fontSize(13)
        .fontColor('#999999')
        .width('100%')
        .textAlign(TextAlign.Center)
        .padding(14)
        .onClick(() => {
          this.onLoadMore();
        })
    } else {
      Text('没有更多数据了')
        .fontSize(13)
        .fontColor('#999999')
        .width('100%')
        .textAlign(TextAlign.Center)
        .padding(14)
    }
  }

  /** WebViewWithHtmlActivity 等价页内浮层：toolbar(activityTitle) + 标题/来源/时间/分割线/HTML 正文/附件 */
  @Builder
  detailOverlay() {
    Column() {
      TitleBar({
        title: this.detailActivityTitle,
        showBack: true,
        onBack: () => {
          this.detailVisible = false;
        }
      })
      Scroll() {
        Column() {
          Text(this.detailTitle)
            .fontSize(20)
            .fontColor('#000000')
            .width('100%')
            .margin({ top: 12, bottom: 12 })
          Row() {
            Text('来源：')
              .fontSize(13)
              .fontColor('#999999')
            Text(this.detailSource)
              .fontSize(13)
              .fontColor('#999999')
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          Row() {
            Text('时间：')
              .fontSize(13)
              .fontColor('#999999')
            Text(this.detailTime)
              .fontSize(13)
              .fontColor('#999999')
              .layoutWeight(1)
          }
          .width('100%')
          .margin({ top: 4 })
          .alignItems(VerticalAlign.Center)

          Divider()
            .color('#e7e7e7')
            .strokeWidth(0.5)
            .width('100%')
            .margin({ top: 20, bottom: 20 })

          // 源码 tbs WebView.loadData(O2(content))：HAP 无 WebViewWithHtmlActivity，按项目惯例 RichText 渲染正文
          if (this.detailContent !== '') {
            RichText(this.detailContent)
              .width('100%')
          }
          if (this.detailAttachments.length > 0) {
            Column() {
              ForEach(this.detailAttachments, (att: UnifyNotificationAttachmentBean, index: number) => {
                Row() {
                  // 源码 icon_unify_notification_detail_attachment（HAP 缺资源 → mobile_campus_oa_document 降级）
                  Image($r('app.media.mobile_campus_oa_document'))
                    .width(48)
                    .height(48)
                    .objectFit(ImageFit.Contain)
                  Text(att.attachmentName === '' ? '附件' : att.attachmentName)
                    .fontSize(15)
                    .fontColor('#000000')
                    .padding({ left: 9, right: 15 })
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .width('100%')
                .padding(6)
                .margin({ top: 4, bottom: 4 })
                .borderRadius(12)
                .backgroundColor('#f2f2f2')
                .alignItems(VerticalAlign.Center)
                .onClick(() => {
                  this.openAttachment(att);
                })
              }, (att: UnifyNotificationAttachmentBean, index: number) =>
                index.toString() + '_' + att.attachmentName + '_' + att.attachmentUrl)
            }
            .width('100%')
            .padding({ top: 4, bottom: 20 })
            .alignItems(HorizontalAlign.Start)
          }
        }
        .width('100%')
        .padding({ left: 15, right: 15 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.white'))
  }

  /** widget f（UnifyNotificationTabDialog）等价：底部浮层"类型筛选" + 2 列网格（选中蓝底蓝字/未选灰底 #555） */
  @Builder
  tabDialogOverlay() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          // setCanceledOnTouchOutside(true)
          this.showTabDialog = false;
        })
      Column() {
        Text('类型筛选')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor('#333333')
          .textAlign(TextAlign.Center)
          .width('100%')
          .padding({ left: 20, right: 20, top: 13, bottom: 13 })
        Grid() {
          ForEach(this.tabs, (tab: UnifyNotificationTabBean, index: number) => {
            GridItem() {
              Text(tab.LMMC)
                .fontSize(15)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .textAlign(TextAlign.Center)
                .width('100%')
                .padding({ left: 15, right: 15, top: 8, bottom: 8 })
                .borderRadius(4)
                .fontColor(index === this.selectedIndex ? '#1b68b7' : '#555555')
                .backgroundColor(index === this.selectedIndex ? '#191b68b7' : '#f8f8f8')
                .onClick(() => {
                  this.onDialogTabClick(index);
                })
            }
            .padding(7.5)
          }, (tab: UnifyNotificationTabBean, index: number) =>
            'dlg_' + index.toString() + '_' + tab.LMMC + '_' + (index === this.selectedIndex ? '1' : '0'))
        }
        .columnsTemplate('1fr 1fr')
        .width('100%')
        .height(this.dialogGridHeight())
        .padding({ left: 7.5, right: 7.5, bottom: 7.5 })
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .backgroundColor($r('app.color.white'))
    }
    .width('100%')
    .height('100%')
  }
}
