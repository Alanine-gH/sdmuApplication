import { router, display } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { LoadingView } from '../components/LoadingView';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { PreferencesUtil } from '../data/PreferencesUtil';
import { UnifyTodoApi } from '../network/UnifyTodoApi';
import {
  UnifyTodoBean,
  UnifyTodoConfigBean,
  UnifyTodoSortBean,
  UnifyTodoSourceCodeBean,
  UnifyTodoTabBean,
  UnifyTodoTabCountBean,
  UnifyTodoTabState
} from '../model/UnifyTodoModel';

/**
 * 统一待办页 — 源码级翻译 UnifyTodoActivity.java（531 行）+ UnifyTodoFragment.java（270 行）
 * + UnifyTodoItemAdapter2.java（260 行）+ widget/g.java（UnifyTodoSortDialog）+ widget/h.java（UnifyTodoTabDialog）
 * + UnifyTodoSortAdapter / UnifyTodoDialogTabAdapter + main/g/h.java（UnifyTodoModel）。
 *
 * 【定位】HAP 既有 TodoPage.ets = OA 待办 TodoMainActivity.java（源码注释自述），与本页无关；
 *   本页是微门户首页「待办事项」模块（UnifyTodoView）右上「更多」打开的独立列表页（ARouter
 *   /main/UnifyTodoActivity，manifest L417），数据来自统一待办中台，不是 OA 待办。
 *
 * 【路由入参】Activity.y(Intent) L525-L529：SerializableExtra("appInfo") = AppInfo{YYID,YYMC}
 *   - 标题 T1 L450-L463：appInfo.YYMC 非空用之，否则"待办事项"。
 *   - 配置请求 T0 用 appInfo.YYID。HAP 兼容 {appInfo:{YYID,YYMC}} 与扁平 {yyid,yymc,title}；
 *     不做任何 YYID 猜测/兜底，缺 YYID 走真实失败态（配置接口不伪造请求）。
 *
 * 【页面结构】mobile_campus_activity_unify_todo.xml：
 *   toolbar_normal（TitleBar 17fp）→ 白底内容 llLayout（初始 GONE）：
 *     · 搜索行（pt/pb 6dp）：圆角 3dp #f2f2f2 搜索框 ml15（icon_unify_todo_search + TextInput 13fp，
 *       hint"输入标题进行搜索..."，imeOptions=actionSearch）+ tvSort（宽 120dp，15fp #1b68b7，
 *       文本=当前来源名，右 icon_unify_todo_sort，paddingL10/R15）
 *     · vLine 12dp #f2f2f2
 *     · 分类栏：MagicIndicator 高 40dp（16fp，选中 #1B68B7 / 未选 #999999，无加粗；首项 padL25、
 *       末项 padR30、其余 padR38；指示线 24×2dp 圆角 2dp #1B68B7）+ 角标（simple_count_badge_layout：
 *       10fp 白字、#ec544d 底、圆角 20dp、左右 pad 5dp；count>99 显示"99+"；T2 L349-L351：
 *       仅 1 个 Tab 且 isCorner=="0" 时隐藏分类栏与两条分割线）
 *     · ivSort（仅 Tabs>=2 显示，55×40dp，右 padding 15dp，打开"类型"Tab 弹窗）
 *     · vLine1 0.5dp #f2f2f2 → ViewPager2（userInputEnabled=false，每 Tab 一个 UnifyTodoFragment）
 *   mRootView=MultiStateView：loading（g0.h 全局加载框）→ error（error_view，加载失败点击重试）→ content。
 *
 * 【数据流】
 *   1. f1 L503-L517 → g0.h + UnifyTodoModel.T0(YYID, b) → 配置（见 UnifyTodoApi.getConfig）。
 *      b.f 失败 → MultiStateView error；b.g 成功 L94-L101：urlPrefix 空 / todoTypeList 空 /
 *      todoTabList 空 → toast"配置出错请重试！"；否则 w=R2（仅保留 tabType ∈
 *      {1,2,3,4,6,3_1}）→ X2。
 *   2. X2 L387-L424：s.W0(urlPrefix) → Q2 取当前来源 Tab 计数（V0，初始 sourceCode ""）→
 *      排序列表 A = ["全部"(code "")] + todoCodeList.map(appName,appCode) → V2(0) tvSort="全部" →
 *      m.setVisibility(0) → T2 建 Tab/ViewPager（offscreenPageLimit=size → 所有 Tab 立即创建并各自 S1(false) 首屏加载）
 *      → 读取本地缓存 unifyTodoUnreadDatas（x.d）预置角标 → g0.b 收尾。
 *   3. UnifyTodoFragment.f1 L230-L253：每个 Tab 独立保存 page(RefreshFragment.g=1)/pageSize(h=10)/
 *      搜索词 t/排序 Bean u/加载态；S1 L146-L151 → U0(t, g, h, u.sourceCode, tab.tabType)。
 *      列表 PNG 见 UnifyTodoApi.getTodoList；成功 c.g → setEmptyView(empty) + P1 分页；失败 c.f →
 *      有数据 toast 错误，无数据 → setEmptyView(error) 重试。
 *   4. 下拉刷新 RefreshFragment.a → O1(0) g=1 → N1：g==1 时发 EventBus 55（Q2 刷新角标）+ S1(false)。
 *      上拉 O1(1) g++ → S1(false)；P1 L85-L101：g!=1 追加，返回 size<h → 无更多；g==1 覆盖，
 *      size<h → 停用上拉。
 *   5. 搜索提交 a 类 L61-L74（IME actionId==3）：g0.e 收键盘 + U2 L375-L384 → EventBus 25
 *      {searchStr, sortBean=A[B], refreshPage} + EventBus 55。Fragment.T0 L180-L196 收到 25：
 *      searchStr 与 u.sourceName 均未变 → 忽略；否则更新 t/u、g=1、S1(true)。55 由 Activity.c2
 *      L493-L500 接收 → Q2 刷新角标。
 *   6. 来源筛选（widget/g UnifyTodoSortDialog）：tvSort → j 类 L274-L287 r.r(B)（回显当前项）；
 *      弹窗标题"系统来源"，项选中 #1b68b7 字 + icon_unify_todo_sort_select + #1a1b68b7 底 /
 *      未选 #333333；"取消"关闭；"确定" → c.b L115-L119：V2(r.o()) → U2()（发 25+55）→ 关闭。
 *   7. Tab 切换：分类标题点击 f 类 a L157-L165 → q.setCurrentItem(i)（不重新请求，保留各 Fragment 状态）；
 *      ivSort 打开 widget/h UnifyTodoTabDialog（标题"类型"，2 列网格，选中 #191b68b7 底 #1b68b7 字 /
 *      未选 #f8f8f8 底 #555555，点击不同项 → h.c → q.setCurrentItem(i)+dismiss；相同项无动作；
 *      点外部/返回关闭；最小高 屏高/3-43dp，>20 项 屏高*7/9-51dp）。
 *   8. 列表项点击 b 类 L92-L111：v=true；构造 AppBean{YYID:"unifyTodo",YYMC:"",URL:item.url,LX:"2"} +
 *      h5=true → w.g(e.a.v=X5LightActivity)（HAP：pages/LightAppPage {url,url,lx:'2',h5:'1'}，
 *      与 CenterDetailPage L181 同款映射）；若 item.unRead=="0" 且 tabType ∈ {1,3} →
 *      X0(todoId,isUnreadDoc) 上报成功 → 该项 unRead="1" 并刷新（隐藏红点，a 类 L83-L85）。
 *   9. 返回本页 Fragment.onResume L255-L263：若 v → f.a(57, tabType) + f.a(55)：T0 L197-L215
 *      仅当当前 tabType=="1"（刷新 1/2 两组 Tab）或 =="3"（刷新 3/3_1）时才重载列表；同时 Q2 刷新角标。
 *      HAP 用 onPageShow + returnedFromWeb 标志还原。
 *  10. 列表项 UnifyTodoItemAdapter2：mobile_campus_item_unify_todo_detail2.xml —
 *      首行：4dp 红点 #ff0000（unRead=="0" 且 tab.isNotRead=="1"）/标题 16fp #333333（isDyOrYy=="0"
 *      追加"待阅"蓝底白字 12fp 圆角文字标签，com.view.text.b.d 文本标签语义）；
 *      次行：左侧三行 13fp #999999（icon 14dp + 文案），右侧来源角标 13fp 圆角 6dp
 *      （源码名 >6 字符截断为前 5 字符+"..."；按 styleId 映射 8 组配色，未知走 default）；
 *      底部 0.5dp #e7e7e7。各 tabType 三行文案/图标见 firstLine/secondLine/thirdLine/firstIcon/thirdIcon。
 *
 * 【HAP 等价说明】
 *   - 全局 loading 对话框 g0.h/g0.b → 页级 pageState 'loading' / 每 Tab loading（LoadingView）。
 *   - SmartRefreshLayout + RecyclerView → Refresh + List + 底部 footer（正在加载/加载失败/没有更多数据了）。
 *   - 首个 Tab 首屏空白（无 loading emptyView）→ HAP 补同族 layout_home_unify_todo_loading 视图；
 *     仅布局等价，不改变请求/状态机。
 *   - 缓存键 unifyTodoUnreadDatas 存 PreferencesUtil（x.f/x.d 同款 JSON 数组）。
 *   - ivSort 源码图标 icon_unify_notification_sort 在 HAP 无资源（详见报告）→ 降级 icon_unify_todo_sort。
 *   - com.view.text.b.d("待阅") 文字标签为三方 Spannable 库，HAP 以 Text 标签还原可见语义；
 *     vUnRead 定位/角标像素偏移按 vp 近似。
 */
const PAGE_SIZE: number = 10;
const CACHE_KEY: string = 'unifyTodoUnreadDatas';
const STYLE_PINK: string = 'pink_FFE5E3';
const STYLE_PURPLE: string = 'purple_FBDFFF';
const STYLE_BLUE_OTHER: string = 'blue_E3F1FF';
const STYLE_BLUE_OA: string = 'blue_E8F3FF';
const STYLE_ORANGE: string = 'orange_FFF4E7';
const STYLE_GREEN_ZC: string = 'green_DEE8D5';
const STYLE_GREEN_BS: string = 'green_E7F2E8';

function pickStr(rec: Record<string, Object>, keys: string[]): string {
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

/** UnifyTodoItemAdapter2.f L78-L109：styleId → 角标底色（R$color.color_unify_todo_*_back） */
function tagBg(styleId: string): string {
  if (styleId === STYLE_PINK) {
    return '#ffe5e3';
  }
  if (styleId === STYLE_PURPLE) {
    return '#fbdfff';
  }
  if (styleId === STYLE_BLUE_OTHER) {
    return '#e3f1ff';
  }
  if (styleId === STYLE_BLUE_OA) {
    return '#e8f3ff';
  }
  if (styleId === STYLE_ORANGE) {
    return '#fff4e7';
  }
  if (styleId === STYLE_GREEN_ZC) {
    return '#dee8d5';
  }
  if (styleId === STYLE_GREEN_BS) {
    return '#e7f2e8';
  }
  return '#f2f2f2';
}

/** UnifyTodoItemAdapter2.h L125-L156：styleId → 角标字色（R$color.color_unify_todo_*_text） */
function tagFg(styleId: string): string {
  if (styleId === STYLE_PINK) {
    return '#ff8c83';
  }
  if (styleId === STYLE_PURPLE) {
    return '#c894cf';
  }
  if (styleId === STYLE_BLUE_OTHER) {
    return '#45a1ff';
  }
  if (styleId === STYLE_BLUE_OA) {
    return '#5290d0';
  }
  if (styleId === STYLE_ORANGE) {
    return '#ffc077';
  }
  if (styleId === STYLE_GREEN_ZC) {
    return '#9fc67c';
  }
  if (styleId === STYLE_GREEN_BS) {
    return '#98c399';
  }
  return '#b9b9b9';
}

@Entry
@Component
struct UnifyTodoPage {
  @State pageTitle: string = '待办事项';
  @State pageState: string = 'loading';
  @State pageErrMsg: string = '';
  @State tabs: UnifyTodoTabBean[] = [];
  @State sortList: UnifyTodoSortBean[] = [];
  @State sortIndex: number = 0;
  @State sortName: string = '全部';
  @State searchText: string = '';
  @State currentTab: number = 0;
  @State tabStates: UnifyTodoTabState[] = [];
  @State showTabBar: boolean = true;
  @State showSortDialog: boolean = false;
  @State dialogSortIndex: number = 0;
  @State showTabDialog: boolean = false;
  @StorageProp('currentBreakpoint') currentBreakpoint: string = 'sm';
  private yyid: string = '';
  private config: UnifyTodoConfigBean | null = null;
  private sources: UnifyTodoSourceCodeBean[] = [];
  private sortCode: string = '';
  private countSeq: number = 0;
  private freshCountsApplied: boolean = false;
  private returnedFromWeb: boolean = false;
  private tabScroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.readRouteParams();
    this.loadConfig();
  }

  /** 对应 Fragment.onResume L255-L263（v 标志由列表项点击置 true） */
  onPageShow(): void {
    if (!this.returnedFromWeb) {
      return;
    }
    this.returnedFromWeb = false;
    this.handleReturnFromWeb();
  }

  /** 源码 Dialog 自带返回关闭；HAP 自绘浮层按返回优先关弹窗 */
  onBackPress(): boolean {
    if (this.showSortDialog) {
      this.showSortDialog = false;
      return true;
    }
    if (this.showTabDialog) {
      this.showTabDialog = false;
      return true;
    }
    return false;
  }

  /** Action.y L525-L529 + T1 L450-L463：appInfo{YYID,YYMC}；标题空回退"待办事项" */
  private readRouteParams(): void {
    const params = router.getParams() as Record<string, Object> | undefined;
    if (params === undefined || params === null) {
      return;
    }
    const info: Object = params['appInfo'];
    if (info !== undefined && info !== null && typeof info === 'object') {
      const rec: Record<string, Object> = info as Record<string, Object>;
      this.yyid = pickStr(rec, ['YYID', 'yyid']);
      const name: string = pickStr(rec, ['YYMC', 'yymc']);
      if (name !== '') {
        this.pageTitle = name;
      }
      return;
    }
    this.yyid = pickStr(params, ['yyid', 'YYID']);
    const title: string = pickStr(params, ['yymc', 'YYMC', 'title']);
    if (title !== '') {
      this.pageTitle = title;
    }
  }

  private toast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('UnifyTodoPage toast fail: ' + be.message);
    }
  }

  /** 源码 f1 尾部 s.T0(C.getYYID(), b(Data16Bean.class))；失败 b.f → s2(l) error */
  private loadConfig(): void {
    this.pageState = 'loading';
    this.pageErrMsg = '';
    UnifyTodoApi.getConfig(this.yyid)
      .then((resp: ApiResponse<UnifyTodoConfigBean>) => {
        this.onConfigResponse(resp);
      })
      .catch((error: BusinessError) => {
        ApiService.logError('UnifyTodoPage config error: ' + error.message);
        this.pageErrMsg = '加载失败，点击重试';
        this.pageState = 'error';
      });
  }

  private onConfigResponse(resp: ApiResponse<UnifyTodoConfigBean>): void {
    if (resp.code !== 0) {
      ApiService.logError('UnifyTodoPage config fail code=' + resp.code + ' msg=' + resp.message);
      this.pageErrMsg = resp.code === 1000 ? '登录已失效' : '加载失败，点击重试';
      this.pageState = 'error';
      return;
    }
    this.applyConfig(resp.data);
  }

  /** 源码 b.g L94-L101 + X2 L387-L412 */
  private applyConfig(cfg: UnifyTodoConfigBean): void {
    if (cfg.urlPrefix === '' || cfg.todoTypeList.length <= 0 || cfg.todoTabList.length <= 0) {
      this.toast('配置出错请重试！');
      this.pageErrMsg = '配置出错请重试！';
      this.pageState = 'error';
      return;
    }
    this.config = cfg;
    this.sources = cfg.todoTypeList;
    this.tabs = UnifyTodoPage.filterTabs(cfg.todoTabList);
    this.sortList = UnifyTodoPage.buildSortList(cfg);
    this.sortIndex = 0;
    this.sortName = this.sortList[0].sourceName;
    this.sortCode = this.sortList[0].sourceCode;
    this.searchText = '';
    this.currentTab = 0;
    this.freshCountsApplied = false;
    this.showTabBar = !(this.tabs.length === 0 ||
      (this.tabs.length === 1 && this.tabs[0].isCorner === '0'));
    this.tabStates = UnifyTodoPage.buildStates(this.tabs, '', this.sortName, this.sortCode);
    this.pageState = 'ready';
    this.startInitialLoads();
  }

  /** R2 L317-L329：仅保留 tabType ∈ {1,2,3,4,6,3_1} */
  private static filterTabs(list: UnifyTodoTabBean[]): UnifyTodoTabBean[] {
    const out: UnifyTodoTabBean[] = [];
    for (const tab of list) {
      const type: string = tab.tabType;
      if (type === '1' || type === '2' || type === '3' || type === '4' ||
        type === '6' || type === '3_1') {
        out.push(tab);
      }
    }
    return out;
  }

  /** X2 L392-L404：todoCodeList → UnifyTodoSortBean(appName,appCode)，首项固定"全部"/"" */
  private static buildSortList(cfg: UnifyTodoConfigBean): UnifyTodoSortBean[] {
    const out: UnifyTodoSortBean[] = [];
    out.push(new UnifyTodoSortBean('全部', ''));
    for (const code of cfg.todoCodeList) {
      out.push(new UnifyTodoSortBean(code.appName, code.appCode));
    }
    return out;
  }

  private static buildStates(tabs: UnifyTodoTabBean[], keyword: string, sortName: string,
    sortCode: string): UnifyTodoTabState[] {
    const out: UnifyTodoTabState[] = [];
    for (const tab of tabs) {
      const st: UnifyTodoTabState = new UnifyTodoTabState();
      st.tabType = tab.tabType;
      st.isNotRead = tab.isNotRead;
      st.loading = true;
      st.searchStr = keyword;
      st.sortName = sortName;
      st.sortCode = sortCode;
      out.push(st);
    }
    return out;
  }

  /** X2 尾：缓存预置角标 → Q2 计数 → 所有 Tab（offscreenPageLimit=size）并行首屏 S1(false) */
  private startInitialLoads(): void {
    this.applyCachedCounts();
    this.fetchTabCounts();
    for (let i = 0; i < this.tabs.length; i++) {
      this.loadTab(i, 'init', 1);
    }
  }

  /** X2 L411-L422：预读 unifyTodoUnreadDatas 缓存；若网络计数已先到则不覆盖（并发保护） */
  private applyCachedCounts(): void {
    PreferencesUtil.getString(CACHE_KEY, '')
      .then((text: string) => {
        if (text === '' || this.freshCountsApplied) {
          return;
        }
        const list: UnifyTodoTabCountBean[] = UnifyTodoPage.parseCachedCounts(text);
        if (list.length > 0) {
          this.applyCounts(list);
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('UnifyTodoPage cache read fail: ' + error.message);
      });
  }

  private static parseCachedCounts(text: string): UnifyTodoTabCountBean[] {
    const out: UnifyTodoTabCountBean[] = [];
    try {
      const parsed: Object = JSON.parse(text) as Object;
      if (!Array.isArray(parsed)) {
        return out;
      }
      for (const one of parsed as Object[]) {
        const rec: Record<string, Object> = ApiService.asRecord(one);
        const bean: UnifyTodoTabCountBean = new UnifyTodoTabCountBean();
        bean.count = ApiService.pickNumber(rec, ['count']);
        bean.tabDesc = ApiService.pick(rec, ['tabDesc']);
        bean.tabId = ApiService.pick(rec, ['tabId']);
        bean.tabName = ApiService.pick(rec, ['tabName']);
        out.push(bean);
      }
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('UnifyTodoPage cache parse fail: ' + be.message);
    }
    return out;
  }

  /** Q2 L311-L314：V0(当前来源 sourceCode, e(UnifyTodoTabCountBean.class)) */
  private fetchTabCounts(): void {
    const cfg: UnifyTodoConfigBean | null = this.config;
    if (cfg === null) {
      return;
    }
    this.countSeq = this.countSeq + 1;
    const seq: number = this.countSeq;
    UnifyTodoApi.getTabCount(cfg.urlPrefix, this.sortCode)
      .then((resp: ApiResponse<UnifyTodoTabCountBean[]>) => {
        if (seq !== this.countSeq) {
          return;
        }
        this.onTabCounts(resp);
      })
      .catch((error: BusinessError) => {
        ApiService.logError('UnifyTodoPage tabCount error: ' + error.message);
      });
  }

  /** 源码 e 类 L140-L144：成功先 x.f 缓存 JSON，再 W2 更新角标；失败回调为空（仅记日志） */
  private onTabCounts(resp: ApiResponse<UnifyTodoTabCountBean[]>): void {
    if (resp.code !== 0) {
      ApiService.logError('UnifyTodoPage tabCount fail code=' + resp.code + ' msg=' + resp.message);
      return;
    }
    this.freshCountsApplied = true;
    PreferencesUtil.putString(CACHE_KEY, JSON.stringify(resp.data))
      .catch((error: BusinessError) => {
        ApiService.logError('UnifyTodoPage cache write fail: ' + error.message);
      });
    this.applyCounts(resp.data);
  }

  /** S2 L331-L344 + W2 L470-L484：按 tabType==tabId 取 count；currentMode!=0 显示角标 */
  private applyCounts(list: UnifyTodoTabCountBean[]): void {
    if (list.length === 0) {
      return;
    }
    const next: UnifyTodoTabBean[] = [];
    for (let i = 0; i < this.tabs.length; i++) {
      const tab: UnifyTodoTabBean = this.tabs[i].copy();
      let count: number = 0;
      let mode: number = 0;
      for (const bean of list) {
        if (tab.tabType === bean.tabId) {
          count = bean.count;
          mode = UnifyTodoPage.badgeMode(tab, count);
          break;
        }
      }
      tab.count = count;
      tab.currentMode = mode;
      tab.isLast = i === this.tabs.length - 1;
      next.push(tab);
    }
    this.tabs = next;
  }

  /** O2 L298-L309：isCorner!="1" 或 0 → 0；1-9→1；10-99→2；>99→3；其余 -1 */
  private static badgeMode(tab: UnifyTodoTabBean, count: number): number {
    if (tab.isCorner !== '1' || count === 0) {
      return 0;
    }
    if (count > 0 && count <= 9) {
      return 1;
    }
    if (count >= 10 && count <= 99) {
      return 2;
    }
    return count > 99 ? 3 : -1;
  }

  /** 源码 S1 L146-L151：U0(t, g, h, u.sourceCode, p.tabType)；mode: init/reload/refresh/more */
  private loadTab(index: number, mode: string, targetPage: number): void {
    const cfg: UnifyTodoConfigBean | null = this.config;
    const st: UnifyTodoTabState | null = this.stateOf(index);
    if (cfg === null || st === null) {
      return;
    }
    const seq: number = st.requestSeq + 1;
    st.requestSeq = seq;
    if (mode === 'init' || mode === 'reload') {
      st.loading = true;
      st.failed = false;
    }
    this.syncStates();
    UnifyTodoApi.getTodoList(cfg.urlPrefix, st.searchStr, targetPage.toString(),
      PAGE_SIZE.toString(), st.sortCode, st.tabType)
      .then((resp: ApiResponse<UnifyTodoBean[]>) => {
        this.onListResponse(index, seq, mode, targetPage, resp);
      })
      .catch((error: BusinessError) => {
        this.onListFailure(index, seq, mode, error.message, -1);
      });
  }

  /** 源码 c.g L137-L142 + P1（RefreshFragment L85-L102）：page==1 覆盖，否则追加；size<10 无更多 */
  private onListResponse(index: number, seq: number, mode: string, targetPage: number,
    resp: ApiResponse<UnifyTodoBean[]>): void {
    const st: UnifyTodoTabState | null = this.stateOf(index);
    if (st === null || st.requestSeq !== seq) {
      return;
    }
    if (resp.code !== 0) {
      this.onListFailure(index, seq, mode, resp.message, resp.code);
      return;
    }
    st.loading = false;
    st.refreshing = false;
    st.loadingMore = false;
    st.loadMoreFailed = false;
    st.failed = false;
    st.loaded = true;
    if (mode === 'more') {
      st.page = targetPage;
      st.items = st.items.concat(resp.data);
    } else {
      st.page = 1;
      st.items = resp.data;
    }
    st.noMore = resp.data.length < PAGE_SIZE;
    this.syncStates();
  }

  /** 源码 c.f L125-L134 / b: 有数据 toast 错误；无数据 → 错误空态；加载更多失败 → footer 重试 */
  private onListFailure(index: number, seq: number, mode: string, message: string,
    code: number): void {
    const st: UnifyTodoTabState | null = this.stateOf(index);
    if (st === null || st.requestSeq !== seq) {
      return;
    }
    st.loading = false;
    st.refreshing = false;
    st.loadingMore = false;
    if (mode === 'more') {
      st.loadMoreFailed = true;
      this.syncStates();
      return;
    }
    st.loaded = true;
    if (code === 1000) {
      // 登录失效由 HttpClient 统一清会话+跳登录页，页面只复位加载态
      this.syncStates();
      return;
    }
    if (st.items.length > 0) {
      st.failed = false;
      this.syncStates();
      this.toast(message !== '' ? message : '获取数据失败,请重试');
      return;
    }
    st.items = [];
    st.failed = true;
    st.noMore = false;
    st.loadMoreFailed = false;
    this.syncStates();
  }

  /** 重新赋值深拷贝数组，保证 V1 @State 观察到每 Tab 状态与列表项变化 */
  private syncStates(): void {
    const next: UnifyTodoTabState[] = [];
    for (const st of this.tabStates) {
      next.push(st.copy());
    }
    this.tabStates = next;
  }

  private stateOf(index: number): UnifyTodoTabState | null {
    if (index < 0 || index >= this.tabStates.length) {
      return null;
    }
    return this.tabStates[index];
  }

  private currentTabBean(): UnifyTodoTabBean | null {
    if (this.currentTab < 0 || this.currentTab >= this.tabs.length) {
      return null;
    }
    return this.tabs[this.currentTab];
  }

  private scrollTabToCenter(index: number): void {
    if (this.tabs.length <= 1) {
      return;
    }
    try {
      this.tabScroller.scrollToIndex(index, true, ScrollAlign.CENTER);
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('UnifyTodoPage scrollTab fail: ' + be.message);
    }
  }

  /** f 类 a L157-L165：分类标题点击 → q.setCurrentItem(i)，不重置 Fragment 状态、不重新请求 */
  private onTabClick(index: number): void {
    if (index === this.currentTab) {
      return;
    }
    this.currentTab = index;
    this.scrollTabToCenter(index);
  }

  /** i 类 L263-L271：tvSort → r.r(B)（仅未显示时弹出，回显当前 sortIndex） */
  private openSortDialog(): void {
    if (this.sortList.length === 0 || this.showSortDialog) {
      return;
    }
    this.dialogSortIndex = this.sortIndex;
    this.showSortDialog = true;
  }

  /** g 类 c L67-L73：点击弹窗项仅更新选中（相同项忽略），点"确定"才生效 */
  private onSortOptionClick(index: number): void {
    if (index === this.dialogSortIndex) {
      return;
    }
    this.dialogSortIndex = index;
  }

  /** 源码 g 类 a L40-L44：取消 → dismiss */
  private closeSortDialog(): void {
    this.showSortDialog = false;
  }

  /** 源码 c.b L115-L119：V2(r.o()) → U2() → dismiss */
  private confirmSort(): void {
    this.showSortDialog = false;
    if (this.dialogSortIndex >= 0 && this.dialogSortIndex < this.sortList.length) {
      this.sortIndex = this.dialogSortIndex;
      this.sortName = this.sortList[this.sortIndex].sourceName;
      this.sortCode = this.sortList[this.sortIndex].sourceCode;
    }
    this.submitSearch();
  }

  /** U2 L375-L384：广播 EventBus 25（搜索词+排序+当前页）+ 55（刷新角标） */
  private submitSearch(): void {
    const keyword: string = this.searchText.trim();
    const sortNm: string = this.sortName;
    const sortCd: string = this.sortCode;
    for (let i = 0; i < this.tabStates.length; i++) {
      const st: UnifyTodoTabState = this.tabStates[i];
      if (st.searchStr === keyword && st.sortName === sortNm) {
        continue;
      }
      st.searchStr = keyword;
      st.sortName = sortNm;
      st.sortCode = sortCd;
      st.page = 1;
      st.noMore = false;
      st.loadMoreFailed = false;
      this.loadTab(i, 'reload', 1);
    }
    this.fetchTabCounts();
  }

  /** 源码 ivSort i 类 → x.v(z)：仅 tabs>=2 可见 */
  private openTabDialog(): void {
    if (this.tabs.length === 0) {
      return;
    }
    this.showTabDialog = true;
  }

  /** h 类 c L79-L91：点击不同项立即切页并关弹窗；当前项无动作（弹窗保持） */
  private onDialogTabClick(index: number): void {
    if (index === this.currentTab) {
      return;
    }
    this.showTabDialog = false;
    this.currentTab = index;
    this.scrollTabToCenter(index);
  }

  /** RefreshFragment.a.f L26-L28 → O1(0)：g=1 → N1（g==1 发 55 + S1(false)） */
  private onRefresh(): void {
    const idx: number = this.currentTab;
    const st: UnifyTodoTabState | null = this.stateOf(idx);
    if (st === null) {
      return;
    }
    if (st.loading || st.loadingMore) {
      st.refreshing = false;
      this.syncStates();
      return;
    }
    st.refreshing = true;
    st.loadMoreFailed = false;
    st.page = 1;
    this.loadTab(idx, 'refresh', 1);
    this.fetchTabCounts();
  }

  /** RefreshFragment.a.i L31-L33 → O1(1)：g++ → N1 → S1(false)；失败回退页码不重复递增 */
  private onLoadMore(): void {
    const idx: number = this.currentTab;
    const st: UnifyTodoTabState | null = this.stateOf(idx);
    if (st === null) {
      return;
    }
    if (st.loading || st.refreshing || st.loadingMore || st.noMore || st.items.length === 0) {
      return;
    }
    const targetPage: number = st.page + 1;
    st.loadingMore = true;
    st.loadMoreFailed = false;
    this.loadTab(idx, 'more', targetPage);
  }

  /** a 类 L47-L58：g0.h → g=1 → S1(true)（不清旧数据，成功覆盖/失败保留旧数据） */
  private retryTab(index: number): void {
    const st: UnifyTodoTabState | null = this.stateOf(index);
    if (st === null) {
      return;
    }
    st.page = 1;
    st.failed = false;
    st.noMore = false;
    st.loadMoreFailed = false;
    this.loadTab(index, 'reload', 1);
  }

  /** Fragment.onResume：v → f.a(57, p.tabType) + f.a(55)；T0 L197-L215 仅 "1"→1/2、"3"→3/3_1 重载 */
  private handleReturnFromWeb(): void {
    const tab: UnifyTodoTabBean | null = this.currentTabBean();
    if (tab !== null) {
      if (tab.tabType === '1') {
        this.reloadTabsByType(['1', '2']);
      } else if (tab.tabType === '3') {
        this.reloadTabsByType(['3', '3_1']);
      }
    }
    this.fetchTabCounts();
  }

  private reloadTabsByType(types: string[]): void {
    for (let i = 0; i < this.tabStates.length; i++) {
      const st: UnifyTodoTabState = this.tabStates[i];
      if (types.indexOf(st.tabType) < 0) {
        continue;
      }
      st.page = 1;
      st.noMore = false;
      st.loadMoreFailed = false;
      this.loadTab(i, 'reload', 1);
    }
  }

  /** 列表项点击 b 类 L92-L111：v=true → (tabType 1/3 且未读) X0 已读上报 → 打开 URL */
  private onItemClick(index: number): void {
    const idx: number = this.currentTab;
    const st: UnifyTodoTabState | null = this.stateOf(idx);
    const tab: UnifyTodoTabBean | null = this.currentTabBean();
    if (st === null || tab === null || index < 0 || index >= st.items.length) {
      return;
    }
    const item: UnifyTodoBean = st.items[index];
    this.returnedFromWeb = true;
    if (item.unRead === '0' && (tab.tabType === '1' || tab.tabType === '3')) {
      this.reportRead(idx, item.todoId, item.isUnreadDoc);
    }
    this.openTodoUrl(item);
  }

  /** X0 L59-L69：setTodoRead{todoId, isUnreadDoc}；成功 a 类 L83-L85 → setUnRead("1")+刷新该项 */
  private reportRead(tabIndex: number, todoId: string, isUnreadDoc: string): void {
    const cfg: UnifyTodoConfigBean | null = this.config;
    if (cfg === null) {
      return;
    }
    UnifyTodoApi.setTodoRead(cfg.urlPrefix, todoId, isUnreadDoc)
      .then((resp: ApiResponse<string>) => {
        if (resp.code !== 0) {
          ApiService.logError('UnifyTodoPage setTodoRead fail code=' + resp.code + ' msg=' + resp.message);
          return;
        }
        this.markRead(tabIndex, todoId);
      })
      .catch((error: BusinessError) => {
        ApiService.logError('UnifyTodoPage setTodoRead error: ' + error.message);
      });
  }

  private markRead(tabIndex: number, todoId: string): void {
    const st: UnifyTodoTabState | null = this.stateOf(tabIndex);
    if (st === null) {
      return;
    }
    let hit: boolean = false;
    for (const item of st.items) {
      if (item.todoId === todoId) {
        item.unRead = '1';
        hit = true;
      }
    }
    if (hit) {
      this.syncStates();
    }
  }

  /** w.g(e.a.v, bundle{appInfo{YYID:"unifyTodo",YYMC:"",URL:item.url,LX:"2"}, h5:true}) */
  private openTodoUrl(item: UnifyTodoBean): void {
    router.pushUrl({
      url: 'pages/LightAppPage',
      params: { 'title': '', 'url': item.url, 'yyid': '', 'lx': '2', 'h5': '1' }
    }).catch((error: BusinessError) => {
      this.returnedFromWeb = false;
      ApiService.logError('UnifyTodoPage open url fail: ' + error.message);
    });
  }

  // ===== 列表项文案/图标（UnifyTodoItemAdapter2.convert L161-L249 + e() L251-L259） =====

  /** e() L251-L259：姓名空→""；工号空→姓名；否则 姓名 + " (" + 工号 + ")"（ad.s=")"） */
  private static joinPeople(name: string, userId: string): string {
    if (name === '') {
      return '';
    }
    if (userId === '') {
      return name;
    }
    return name + ' (' + userId + ')';
  }

  private firstIcon(tabType: string): Resource {
    if (tabType === '4') {
      return $r('app.media.icon_unify_todo_apply_time');
    }
    return $r('app.media.icon_unify_todo_apply_people');
  }

  private thirdIcon(tabType: string): Resource {
    if (tabType === '1' || tabType === '6') {
      return $r('app.media.icon_unify_todo_apply_time');
    }
    return $r('app.media.icon_unify_todo_current_node');
  }

  private firstLine(item: UnifyTodoBean, tabType: string): string {
    const people: string = UnifyTodoPage.joinPeople(item.applyPeopleName, item.applyUserId);
    if (tabType === '1' || tabType === '2' || tabType === '3' || tabType === '3_1') {
      return '申请人：' + people;
    }
    if (tabType === '4') {
      return '总耗时：' + item.undoDay + ' 天';
    }
    if (tabType === '6') {
      return '创建人：' + people;
    }
    return '';
  }

  private secondLine(item: UnifyTodoBean, tabType: string): string {
    if (tabType === '1') {
      return '申请时间：' + item.time;
    }
    if (tabType === '2') {
      return '办理时间：' + item.doneTime;
    }
    if (tabType === '3' || tabType === '3_1') {
      return '到达时间：' + item.arrivalTime;
    }
    if (tabType === '4' || tabType === '6') {
      return (tabType === '6' ? '创建时间：' : '申请时间：') + item.time;
    }
    return '';
  }

  private thirdLine(item: UnifyTodoBean, tabType: string): string {
    if (tabType === '1') {
      return '到达时间：' + item.arrivalTime;
    }
    if (tabType === '2' || tabType === '3' || tabType === '4' || tabType === '3_1') {
      return '当前节点：' + item.nodeName;
    }
    if (tabType === '6') {
      return '停留时间：' + item.undoDay + ' 天';
    }
    return '';
  }

  /** g() L111-L123：todoTypeList 中 sourceCode 相同则用配置 sourceName 覆盖（遍历取末次命中） */
  private tagSourceName(item: UnifyTodoBean): string {
    let name: string = item.sourceName;
    for (const src of this.sources) {
      if (item.sourceCode === src.sourceCode) {
        name = src.sourceName;
      }
    }
    return name;
  }

  /** convert L165-L168：非空且 length>6 → substring(0,5)+"..." */
  private tagText(item: UnifyTodoBean): string {
    const name: string = this.tagSourceName(item);
    if (name !== '' && name.length > 6) {
      return name.substring(0, 5) + '...';
    }
    return name;
  }

  /** d() L66-L76：首个匹配 sourceCode 的 styleId；无匹配 "" → default 配色 */
  private tagStyleId(item: UnifyTodoBean): string {
    for (const src of this.sources) {
      if (item.sourceCode === src.sourceCode) {
        return src.styleId;
      }
    }
    return '';
  }

  // ===== 弹窗高度（widget/g.p L95-L100；widget/h.s L166-L171） =====

  /** 屏高 vp（display.getDefaultDisplaySync 可能抛异常 → 兜底 800vp，仅用于弹窗高度约束） */
  private screenHeightVp(): number {
    try {
      return this.getUIContext().px2vp(display.getDefaultDisplaySync().height);
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('UnifyTodoPage display fail: ' + be.message);
      return 800;
    }
  }

  private sortListHeight(): number {
    const screenVp: number = this.screenHeightVp();
    const minHeight: number = screenVp / 3 - 43;
    let height: number = this.sortList.length * 45;
    if (height < minHeight) {
      height = minHeight;
    }
    if (this.sortList.length > 13) {
      const maxHeight: number = screenVp * 7 / 9 - 43;
      if (height > maxHeight) {
        height = maxHeight;
      }
    }
    return height;
  }

  private tabDialogHeight(): number {
    const rows: number = Math.ceil(this.tabs.length / 2);
    const screenVp: number = this.screenHeightVp();
    const minHeight: number = screenVp / 3 - 43;
    let height: number = rows * 52 + 15;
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

  // ===== UI =====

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
        } else {
          this.contentView()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.main_bg'))

      if (this.showSortDialog) {
        this.sortDialogOverlay()
      }
      if (this.showTabDialog) {
        this.tabDialogOverlay()
      }
    }
    .width('100%')
    .height('100%')
  }

  /** MultiStateView error（error_view：mobile_campus_page_error）：点击重试 loadConfig */
  @Builder
  pageErrorView() {
    Column() {
      Image($r('app.media.mobile_campus_page_error'))
        .width(160)
        .objectFit(ImageFit.Contain)
      Text(this.pageErrMsg !== '' ? this.pageErrMsg : '加载失败，点击重试')
        .fontSize(13)
        .fontColor('#b7b7b7')
        .margin({ top: 16 })
      Text('重试')
        .fontSize(14)
        .fontColor('#1b68b7')
        .padding({ left: 30, right: 30, top: 5, bottom: 5 })
        .margin({ top: 14 })
        .borderRadius(4)
        .border({ width: 1, color: '#1b68b7' })
        .onClick(() => {
          this.loadConfig();
        })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  /** llLayout（白底）：搜索行 → vLine 12dp → 分类栏 → vLine1 0.5dp → ViewPager 区 */
  @Builder
  contentView() {
    Column() {
      this.searchRow()
      if (this.showTabBar) {
        Row()
          .width('100%')
          .height(12)
          .backgroundColor('#f2f2f2')
        this.tabRow()
        Row()
          .width('100%')
          .height(0.5)
          .backgroundColor('#f2f2f2')
      }
      this.tabBody()
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor($r('app.color.white'))
    .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
    .alignSelf(ItemAlign.Center)
  }

  /** etContent（圆角3 #f2f2f2，13fp，hint，imeOptions=actionSearch）+ tvSort（120dp，15fp #1b68b7） */
  @Builder
  searchRow() {
    Row() {
      Row() {
        Image($r('app.media.icon_unify_todo_search'))
          .width(16)
          .height(16)
          .objectFit(ImageFit.Contain)
        TextInput({ text: this.searchText, placeholder: '输入标题进行搜索...' })
          .fontSize(13)
          .fontColor('#333333')
          .placeholderColor('#999999')
          .placeholderFont({ size: 13 })
          .backgroundColor(Color.Transparent)
          .border({ width: 0 })
          .padding({ left: 8.5, right: 6, top: 0, bottom: 0 })
          .layoutWeight(1)
          .height(34)
          .enterKeyType(EnterKeyType.Search)
          .onChange((value: string) => {
            this.searchText = value;
          })
          .onSubmit(() => {
            // 源码 a 类 L66-L73：actionId==3 → g0.e 收键盘 + U2()
            this.submitSearch();
          })
      }
      .layoutWeight(1)
      .height(34)
      .padding({ left: 12, right: 4 })
      .borderRadius(3)
      .backgroundColor('#f2f2f2')
      .margin({ left: 15 })
      .alignItems(VerticalAlign.Center)

      Row() {
        Text(this.sortName)
          .fontSize(15)
          .fontColor('#1b68b7')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Image($r('app.media.icon_unify_todo_sort'))
          .width(14)
          .height(14)
          .objectFit(ImageFit.Contain)
          .margin({ left: 8.5 })
      }
      .width(120)
      .height(34)
      .padding({ left: 10, right: 15 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.openSortDialog();
      })
    }
    .width('100%')
    .padding({ top: 6, bottom: 6 })
    .backgroundColor($r('app.color.white'))
    .alignItems(VerticalAlign.Center)
  }

  /** MagicIndicator 分类栏（40dp）+ ivSort（tabs>=2） */
  @Builder
  tabRow() {
    Row() {
      List({ space: 0, scroller: this.tabScroller }) {
        ForEach(this.tabs, (tab: UnifyTodoTabBean, index: number) => {
          ListItem() {
            this.tabTitle(tab, index)
          }
        }, (tab: UnifyTodoTabBean, index: number) =>
          'tab_' + index.toString() + '_' + tab.tabName + '_' + tab.count.toString() + '_' +
            tab.currentMode.toString() + '_' + (index === this.currentTab ? '1' : '0'))
      }
      .listDirection(Axis.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.None)
      .height(40)
      .layoutWeight(1)

      if (this.tabs.length >= 2) {
        // 源码 ivSort：icon_unify_notification_sort（HAP 无该资源 → icon_unify_todo_sort 降级）
        Image($r('app.media.icon_unify_todo_sort'))
          .width(55)
          .height(40)
          .objectFit(ImageFit.Contain)
          .padding({ right: 15 })
          .onClick(() => {
            this.openTabDialog();
          })
      }
    }
    .width('100%')
    .height(40)
    .backgroundColor($r('app.color.white'))
    .alignItems(VerticalAlign.Center)
  }

  /** 单个分类标题：16fp，#999999/#1B68B7，指示线 24×2dp；角标 #ec544d 10fp 白字 */
  @Builder
  tabTitle(tab: UnifyTodoTabBean, index: number) {
    Row() {
      Stack({ alignContent: Alignment.TopEnd }) {
        Column() {
          Text(tab.tabName)
            .fontSize(16)
            .fontColor(index === this.currentTab ? '#1B68B7' : '#999999')
            .fontWeight(FontWeight.Normal)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Row()
            .width(24)
            .height(2)
            .borderRadius(2)
            .backgroundColor(index === this.currentTab ? '#1B68B7' : Color.Transparent)
            .margin({ top: 4 })
        }
        .alignItems(HorizontalAlign.Center)

        if (tab.currentMode > 0) {
          Text(tab.count > 99 ? '99+' : tab.count.toString())
            .fontSize(10)
            .fontColor('#ffffff')
            .backgroundColor('#ec544d')
            .borderRadius(20)
            .padding({ left: 5, right: 5, top: 1, bottom: 1 })
            .offset({ x: 6, y: -5 })
        }
      }
      .padding({ left: index === 0 ? 25 : 0, right: index === this.tabs.length - 1 ? 30 : 38 })
    }
    .height(40)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.onTabClick(index);
    })
  }

  /** ViewPager 当前页：仅渲染当前 Tab（其余 Tab 请求/状态在后台保留，切回即恢复） */
  @Builder
  tabBody() {
    Column() {
      if (this.tabStates.length === 0) {
        this.emptyStateView()
      } else {
        this.tabListView(this.tabStates[this.currentTab])
      }
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor('#f2f2f2')
  }

  /** UnifyTodoFragment：loading / error(重试) / 空态 / Refresh+List(分页 footer) */
  @Builder
  tabListView(state: UnifyTodoTabState) {
    if (state.loading && state.items.length === 0) {
      this.loadingView()
    } else if (state.failed && state.items.length === 0) {
      this.errorView()
    } else if (state.items.length === 0) {
      this.emptyStateView()
    } else {
      Refresh({ refreshing: state.refreshing }) {
        List() {
          ForEach(state.items, (item: UnifyTodoBean, index: number) => {
            ListItem() {
              this.todoRow(item, state.tabType, state.isNotRead, index)
            }
          }, (item: UnifyTodoBean, index: number) =>
            index.toString() + '_' + item.todoId + '_' + item.unRead + '_' + item.title)
          if (state.loadingMore || state.noMore || state.loadMoreFailed) {
            ListItem() {
              this.listFooter(state)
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
    }
  }

  /** layout_home_unify_todo_loading：icon_unify_todo_loading + "请求中..." */
  @Builder
  loadingView() {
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
  }

  /** layout_home_unify_todo_error：icon_unify_todo_error + "请求失败，请点击重试" + tvReload 重试 */
  @Builder
  errorView() {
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
          this.retryTab(this.currentTab);
        })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.white'))
  }

  /** layout_home_unify_todo_empty：icon_unify_todo_empty + "暂无数据" */
  @Builder
  emptyStateView() {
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

  /** SmartRefresh ClassicsFooter 等价：正在加载... / 加载失败（点击重试）/ 没有更多数据了 */
  @Builder
  listFooter(state: UnifyTodoTabState) {
    if (state.loadingMore) {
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
    } else if (state.loadMoreFailed) {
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

  /** mobile_campus_item_unify_todo_detail2.xml：首行 + 信息行 + 0.5dp 分隔线 */
  @Builder
  todoRow(item: UnifyTodoBean, tabType: string, isNotRead: string, index: number) {
    Column() {
      this.todoTopRow(item, isNotRead)
      this.todoInfoRow(item, tabType)
      Row()
        .width('100%')
        .height(0.5)
        .backgroundColor('#e7e7e7')
    }
    .width('100%')
    .backgroundColor($r('app.color.white'))
    .onClick(() => {
      this.onItemClick(index);
    })
  }

  /** 首行：红点 4dp（unRead=="0" 且 tab.isNotRead=="1"）+ 标题 16fp #333 + "待阅"标签 */
  @Builder
  todoTopRow(item: UnifyTodoBean, isNotRead: string) {
    Row() {
      if (item.unRead === '0' && isNotRead === '1') {
        Row()
          .width(4)
          .height(4)
          .borderRadius(2)
          .backgroundColor('#ff0000')
          .margin({ left: 5, right: 5, top: 5 })
      }
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
        Text(item.title)
          .fontSize(16)
          .fontColor('#333333')
        if (item.isDyOrYy === '0') {
          Text('待阅')
            .fontSize(12)
            .fontColor('#ffffff')
            .backgroundColor('#1b68b7')
            .borderRadius(5)
            .padding({ left: 5, right: 5, top: 1, bottom: 1 })
            .margin({ left: 5 })
        }
      }
      .layoutWeight(1)
      .padding({ right: 15 })
    }
    .width('100%')
    .padding({ top: 12, bottom: 5 })
    .alignItems(VerticalAlign.Top)
  }

  /** 次行：左三行信息（13fp #999999）+ 右来源角标 tvTag（13fp，圆角 6dp，marginRight 13dp） */
  @Builder
  todoInfoRow(item: UnifyTodoBean, tabType: string) {
    Row() {
      Column() {
        this.infoLine(this.firstLine(item, tabType), this.firstIcon(tabType), 0)
        this.infoLine(this.secondLine(item, tabType), $r('app.media.icon_unify_todo_apply_time'), 4)
        this.infoLine(this.thirdLine(item, tabType), this.thirdIcon(tabType), 4)
      }
      .layoutWeight(1)
      .padding({ left: 14, right: 14, bottom: 5 })
      .alignItems(HorizontalAlign.Start)

      Text(this.tagText(item))
        .fontSize(13)
        .fontColor(tagFg(this.tagStyleId(item)))
        .backgroundColor(tagBg(this.tagStyleId(item)))
        .padding({ left: 8, right: 8, top: 7, bottom: 7 })
        .borderRadius(6)
        .margin({ right: 13 })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  /** tvFirst/tvSecond/tvThird：icon 14dp + 6dp 间距 + 13fp #999999 单行省略 */
  @Builder
  infoLine(text: string, icon: Resource, marginTop: number) {
    Row() {
      Image(icon)
        .width(14)
        .height(14)
        .objectFit(ImageFit.Contain)
      Text(text)
        .fontSize(13)
        .fontColor('#999999')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ left: 6 })
        .layoutWeight(1)
    }
    .width('100%')
    .margin({ top: marginTop })
    .alignItems(VerticalAlign.Center)
  }

  /** widget/g UnifyTodoSortDialog：标题"系统来源"，取消/确定，单选列表（选中蓝字+勾+浅蓝底） */
  @Builder
  sortDialogOverlay() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.closeSortDialog();
        })
      Column() {
        Row() {
          Text('取消')
            .fontSize(16)
            .fontColor('#999999')
            .padding({ left: 20, right: 20, top: 13, bottom: 13 })
            .onClick(() => {
              this.closeSortDialog();
            })
          Text('系统来源')
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor('#333333')
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
          Text('确定')
            .fontSize(16)
            .fontColor('#1b68b7')
            .padding({ left: 20, right: 20, top: 13, bottom: 13 })
            .onClick(() => {
              this.confirmSort();
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        List() {
          ForEach(this.sortList, (bean: UnifyTodoSortBean, index: number) => {
            ListItem() {
              Row() {
                Text(bean.sourceName)
                  .fontSize(16)
                  .fontColor(index === this.dialogSortIndex ? '#1b68b7' : '#333333')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                if (index === this.dialogSortIndex) {
                  Image($r('app.media.icon_unify_todo_sort_select'))
                    .width(20)
                    .height(20)
                    .objectFit(ImageFit.Contain)
                    .margin({ left: 8 })
                }
              }
              .width('100%')
              .padding({ left: 20, right: 20, top: 12, bottom: 12 })
              .backgroundColor(index === this.dialogSortIndex ? '#1a1b68b7' : '#ffffff')
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.onSortOptionClick(index);
              })
            }
          }, (bean: UnifyTodoSortBean, index: number) =>
            'sort_' + index.toString() + '_' + bean.sourceName + '_' +
              (index === this.dialogSortIndex ? '1' : '0'))
        }
        .width('100%')
        .height(this.sortListHeight())
        .scrollBar(BarState.Off)
        .backgroundColor('#ffffff')
      }
      .width('100%')
      .backgroundColor('#ffffff')
    }
    .width('100%')
    .height('100%')
  }

  /** widget/h UnifyTodoTabDialog：标题"类型"，2 列网格（选中 #191b68b7 底 #1b68b7 字） */
  @Builder
  tabDialogOverlay() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.showTabDialog = false;
        })
      Column() {
        Text('类型')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor('#333333')
          .textAlign(TextAlign.Center)
          .width('100%')
          .padding({ left: 20, right: 20, top: 13, bottom: 13 })
        Grid() {
          ForEach(this.tabs, (tab: UnifyTodoTabBean, index: number) => {
            GridItem() {
              Text(tab.tabName)
                .fontSize(15)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .textAlign(TextAlign.Center)
                .width('100%')
                .padding({ left: 15, right: 15, top: 8, bottom: 8 })
                .borderRadius(4)
                .fontColor(index === this.currentTab ? '#1b68b7' : '#555555')
                .backgroundColor(index === this.currentTab ? '#191b68b7' : '#f8f8f8')
                .onClick(() => {
                  this.onDialogTabClick(index);
                })
            }
            .padding(7.5)
          }, (tab: UnifyTodoTabBean, index: number) =>
            'tdlg_' + index.toString() + '_' + tab.tabName + '_' +
              (index === this.currentTab ? '1' : '0'))
        }
        .columnsTemplate('1fr 1fr')
        .width('100%')
        .height(this.tabDialogHeight())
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
