/**
 * 统一待办（UnifyTodo）实体与每 Tab 列表状态 — 字段 1:1 对应 APK 反编译 Gson 模型。
 *
 * 【源码证据】（temp/jadx_final/sources/com/lysoft/android/report/mobile_campus/module/main/）
 *   - entity/UnifyTodoBean.java L6-L155：applyPeopleName / applyUserId / arrivalTime / doneTime /
 *     isDyOrYy / isUnreadDoc / nodeName / sourceCode / sourceName / state / time / title /
 *     todoId / unRead / undoDay / url（16 字段，Gson 反射绑定）。
 *   - entity/UnifyTodoTabCountBean.java L6-L43：count / tabDesc / tabId / tabName。
 *   - entity/UnifyTodoSortBean.java L6-L30：sourceName / sourceCode（构造 (sourceName, sourceCode)）。
 *   - entity/MainList.java L56-L246 Data16Bean：num / todoCodeList / todoTabList / todoTypeList /
 *     urlPrefix / yyid；
 *       · TodoCodeBean L178-L197：appCode / appName；
 *       · TabBean L94-L176：isCorner / isNotRead / isShow / tabName / tabType / unreadNum（服务端字段）
 *         + currentMode(默认 -1) / count(默认 0) / isLast(默认 false)（客户端运行时字段）；
 *       · SourceCodeBean L64-L92：sourceCode / sourceName / styleId。
 *   - 使用方：main/g/h.java（UnifyTodoModel.java）T0/U0/V0/X0 回调泛型；
 *     main/view/UnifyTodoFragment.java L234-L251；main/adapter/UnifyTodoItemAdapter2.java L161-L249。
 *   - UnifyTodoTabState 为 HAP 页面级每 Tab 列表状态（对应 UnifyTodoFragment 实例字段
 *     g=page / h=pageSize=10 / t=搜索词 / u=排序 Bean / r=adapter 数据），非服务端实体。
 * 页面：pages/UnifyTodoPage.ets；接口：network/UnifyTodoApi.ets。
 */

/** UnifyTodoSortBean：来源筛选 Bean（sourceName 展示于 tvSort / 排序弹窗，sourceCode 进列表请求） */
export class UnifyTodoSortBean {
  sourceName: string = '';
  sourceCode: string = '';

  constructor(sourceName: string, sourceCode: string) {
    this.sourceName = sourceName;
    this.sourceCode = sourceCode;
  }
}

/** UnifyTodoTabCountBean：POST todo/client/getTabCount 响应项（tabId 与 TabBean.tabType 匹配） */
export class UnifyTodoTabCountBean {
  count: number = 0;
  tabDesc: string = '';
  tabId: string = '';
  tabName: string = '';
}

/** MainList.Data16Bean.SourceCodeBean：待办来源样式（styleId 决定列表 tvTag 配色，sourceName 覆盖显示名） */
export class UnifyTodoSourceCodeBean {
  sourceCode: string = '';
  sourceName: string = '';
  styleId: string = '';
}

/** MainList.Data16Bean.TodoCodeBean：来源筛选项（appCode→sourceCode，appName→sourceName） */
export class UnifyTodoCodeBean {
  appCode: string = '';
  appName: string = '';
}

/** MainList.Data16Bean.TabBean：待办分类 Tab（tabType 进列表请求 todoType；isNotRead=="1" 才显示未读红点） */
export class UnifyTodoTabBean {
  isCorner: string = '';
  isNotRead: string = '';
  isShow: string = '';
  tabName: string = '';
  tabType: string = '';
  unreadNum: number = 0;
  /** 运行时：L2/O2 计算后的角标模式，0=不显示；-1/1/2/3 为源码原值 */
  currentMode: number = -1;
  /** 运行时：getTabCount 匹配到的 count */
  count: number = 0;
  /** 运行时：S2 标记是否最后一个 Tab */
  isLast: boolean = false;

  copy(): UnifyTodoTabBean {
    const next: UnifyTodoTabBean = new UnifyTodoTabBean();
    next.isCorner = this.isCorner;
    next.isNotRead = this.isNotRead;
    next.isShow = this.isShow;
    next.tabName = this.tabName;
    next.tabType = this.tabType;
    next.unreadNum = this.unreadNum;
    next.currentMode = this.currentMode;
    next.count = this.count;
    next.isLast = this.isLast;
    return next;
  }
}

/** MainList.Data16Bean：getUnifiedTodoConfig 响应（R2 过滤 todoTabList 后使用） */
export class UnifyTodoConfigBean {
  num: number = 0;
  todoCodeList: UnifyTodoCodeBean[] = [];
  todoTabList: UnifyTodoTabBean[] = [];
  todoTypeList: UnifyTodoSourceCodeBean[] = [];
  urlPrefix: string = '';
  yyid: string = '';
}

/** UnifyTodoBean：POST todo/client/list 列表项 */
export class UnifyTodoBean {
  applyPeopleName: string = '';
  applyUserId: string = '';
  arrivalTime: string = '';
  doneTime: string = '';
  /** "0"=待阅（标题内追加"待阅"文字标签，UnifyTodoItemAdapter2 L179-L183） */
  isDyOrYy: string = '';
  /** isUnreadDoc：setTodoRead 表单字段 */
  isUnreadDoc: string = '';
  nodeName: string = '';
  sourceCode: string = '';
  sourceName: string = '';
  state: string = '';
  time: string = '';
  title: string = '';
  todoId: string = '';
  /** "0"=未读（tab.isNotRead=="1" 时显示 4vp 红点；点击成功上报后置 "1"） */
  unRead: string = '';
  undoDay: string = '';
  url: string = '';

  copy(): UnifyTodoBean {
    const next: UnifyTodoBean = new UnifyTodoBean();
    next.applyPeopleName = this.applyPeopleName;
    next.applyUserId = this.applyUserId;
    next.arrivalTime = this.arrivalTime;
    next.doneTime = this.doneTime;
    next.isDyOrYy = this.isDyOrYy;
    next.isUnreadDoc = this.isUnreadDoc;
    next.nodeName = this.nodeName;
    next.sourceCode = this.sourceCode;
    next.sourceName = this.sourceName;
    next.state = this.state;
    next.time = this.time;
    next.title = this.title;
    next.todoId = this.todoId;
    next.unRead = this.unRead;
    next.undoDay = this.undoDay;
    next.url = this.url;
    return next;
  }
}

/**
 * 每 Tab 列表状态 — 对应 UnifyTodoFragment 实例（RefreshFragment L17-L19：g=page 默认 1、h=pageSize 10）
 * 与 UnifyTodoItemAdapter2 数据源；各 Tab 独立分页/搜索词/排序/加载态（ViewPager2 每页一个 Fragment）。
 */
export class UnifyTodoTabState {
  tabType: string = '';
  isNotRead: string = '';
  /** 列表数据（UnifyTodoItemAdapter2.getData） */
  items: UnifyTodoBean[] = [];
  /** RefreshFragment.g（页码，默认 1） */
  page: number = 1;
  /** 首屏/重载请求进行中（源码 g0.h 全局 loading + SmartRefresh 刷新态） */
  loading: boolean = false;
  /** 首屏/重载失败且无数据 → 列表错误视图（adapter.setEmptyView(layout_home_unify_todo_error)） */
  failed: boolean = false;
  /** 首次请求是否已返回（成功或失败） */
  loaded: boolean = false;
  refreshing: boolean = false;
  loadingMore: boolean = false;
  noMore: boolean = false;
  loadMoreFailed: boolean = false;
  /** 请求序号：页面级防过期响应（源码无，HAP 并发保护） */
  requestSeq: number = 0;
  /** 片段字段 t：当前生效搜索词（EventBus 25 生效值，不等同输入框实时文本） */
  searchStr: string = '';
  /** 片段字段 u：当前生效来源筛选名（T0 以 sourceName 判重） */
  sortName: string = '';
  /** 片段字段 u.sourceCode：列表请求 sourceCode */
  sortCode: string = '';

  copy(): UnifyTodoTabState {
    const next: UnifyTodoTabState = new UnifyTodoTabState();
    next.tabType = this.tabType;
    next.isNotRead = this.isNotRead;
    const copiedItems: UnifyTodoBean[] = [];
    for (const item of this.items) {
      copiedItems.push(item.copy());
    }
    next.items = copiedItems;
    next.page = this.page;
    next.loading = this.loading;
    next.failed = this.failed;
    next.loaded = this.loaded;
    next.refreshing = this.refreshing;
    next.loadingMore = this.loadingMore;
    next.noMore = this.noMore;
    next.loadMoreFailed = this.loadMoreFailed;
    next.requestSeq = this.requestSeq;
    next.searchStr = this.searchStr;
    next.sortName = this.sortName;
    next.sortCode = this.sortCode;
    return next;
  }
}
