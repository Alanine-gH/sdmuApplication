import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { PreferencesUtil } from '../data/PreferencesUtil';
import { ApiService } from '../network/ApiService';
import { AuditCourseApi } from '../network/AuditCourseApi';
import { ApiResponse } from '../model/ResponseModel';
import {
  AuditCourseFilterState, AuditCourseGroup, AuditCourseItem, auditWeekdayChar,
  buildAuditTimeText, buildAuditWeekTime, parseAddResult
} from '../model/AuditCourseModel';

/**
 * 蹭课审核课程列表页 — 1:1 复刻 APK timetable/view/AddCourseActivity.java（342 行，页名 course_aduitchoose）。
 * 注意：与 schedule 包 AddCourseActivity（HAP AddCoursePage=自定义课程表单）同名不同类。
 *
 * 源码还原：
 *  1. 布局 add_course.xml = toolbar_normal + common_refresh_pinned_header_expandlv_rl：
 *     MultiStateView(loading/empty/error/content) 包 PullToRefreshLayout + PinnedHeaderExpandableListView
 *  2. Intent 参数（f1 L217-231）：academy{...}、courseFilter{searchKey,isCustomSearchKey,time,major,grade}、
 *     from_search → 标题 T1 L163-178：from_search ? "搜索结果" : academy.xymc；
 *     仅当 AuditCourseParams.isSupportTimeFilter()（ckControl 持久化键 audit_is_support_time_filter）显示"筛选"。
 *  3. 列表 y0 L313-341：Presenter e.a$C0332a 解析 [{教师:[课程...]}]；page==1 清空，否则追加；
 *     空且首页或列表空 → Page.EMPTY_SEARCH_RESULT（empty_search_result + "小奕找不到哦"）；
 *     翻页空 → hasNoMoreData + toast "没有数据了"；错误 V0 L181-198：page>1 回退页码，列表空→Page.ERROR，否则 toast。
 *  4. 分组 adapter/a.java：组头 getGroup(i)+"老师"（L277-283 取该组首课 skls）；全部展开；组点击无动作（c 类 L105-113）；
 *     吸顶（PinnedHeader）→ HAP ListItemGroup + StickyStyle.Header。
 *  5. 子项 getChildView L291-358：kcmc 17fp #333；skdd 14fp #555 + 地点图标；
 *     时间 qsjsz+"周"+单双周+"   "+"周"+星期+"   "+djj+"节" + 时间图标；
 *     右按钮 isAdded ? "删除"(红 #FF6C6C) : "添加"(蓝 #18B4ED)，14fp #E9EEF2，全圆角。
 *  6. 添加/删除：按钮点击（adapter$ViewOnClickListenerC0330a L70-82）→ Presenter e.a：
 *       未添加 → POST addPersonalCourse {courseid, force:"0"}；返回码 parseAddResult → q1 L262-287：
 *       1=toast"课程添加成功"；2=弹窗"同时段已有课程，是否继续添加"→确定 force:"1" 重发；
 *       3/其余=toast"该门课程已经添加过"；0=toast"连接不到网络，请稍后再试"；非 0 均置 isAdded=true。
 *       已添加 → 确认弹窗"确定要删除该课程？"→ POST deletePersonalCourse {jumpFromDetail:"0", courseid}；
 *       返回"1"→ r L289-297 置 isAdded=false + toast"成功删除课程"；否则 toast"连接不到网络，请稍后重试"。
 *  7. 筛选弹窗 widget/a.java AddCourseFilterPopup（popup_add_course_filter）：
 *     全屏 #7f000000 + 白面板：8vp 分隔 + "上课时段"(17fp #555) + 胶囊单选 [空闲时段→1][全部时段→0 默认]；
 *     关闭回调 a(int)（L61-71）→ C0335a.a L57-70：time 变化才 page=1 重载 + 回顶 + 复位 noMore。
 *  8. 列表项点击（adapter b 类 L99-113）→ CourseDetailActivity{xlh=courseId, fromAuditCourse=true, course}：
 *     HAP CourseDetailPage 仅支持 term/custom 模式，未实现审核模式（freeCourseParticulars {courseid}，
 *     timetable/c.java f15315c）；不在本任务写范围，故按已有 custom 基础信息模式传递列表真实字段，
 *     freeCourseParticulars 审核详情统计块列为未覆盖项（已在报告中写明）。
 *  9. onActivityResult(3364) 刷新等价：HAP 以 onPageShow（非首帧）重置 page=1 重拉；
 *     W2() 广播 UPDATE_TIMETABLE：HAP 无广播总线，课表页 onPageShow 自刷新，本页不发送。
 */
function paramStr(params: Record<string, Object> | undefined, key: string): string {
  if (params === undefined || params === null) {
    return '';
  }
  const v: Object = params[key];
  return typeof v === 'string' ? v as string : '';
}

function paramBool(params: Record<string, Object> | undefined, key: string): boolean {
  if (params === undefined || params === null) {
    return false;
  }
  const v: Object = params[key];
  return typeof v === 'boolean' ? v as boolean : false;
}

function paramNumber(params: Record<string, Object> | undefined, key: string): number {
  if (params === undefined || params === null) {
    return 0;
  }
  const v: Object = params[key];
  if (typeof v === 'number') {
    return v as number;
  }
  if (typeof v === 'string') {
    const n: number = Number(v as string);
    if (!Number.isNaN(n)) {
      return n;
    }
  }
  return 0;
}

const PREF_AUDIT_SUPPORT_TIME: string = 'audit_is_support_time_filter';
const NETWORK_ERROR_TIPS: string = '连接不到网络，请稍后再试';
const ERROR_PAGE_TIPS: string = '服务器正和程序猿闹脾气小奕正在调解中';

@Entry
@Component
struct AuditCourseListPage {
  @State groups: AuditCourseGroup[] = [];
  @State loadState: number = 1; // 0=content 1=loading 2=empty(EMPTY_SEARCH_RESULT) 3=error
  @State errorTips: string = '';
  @State refreshing: boolean = false;
  @State title: string = '';
  @State supportTimeFilter: boolean = false;
  @State filterOpen: boolean = false;
  @State pendingTime: number = 0;
  private xydm: string = '';
  private fromSearch: boolean = false;
  private filter: AuditCourseFilterState = new AuditCourseFilterState();
  private pageNum: number = 1;
  private noMore: boolean = false;
  private loading: boolean = false;
  private firstShow: boolean = true;
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.readParams();
    this.loadSupportFilter();
    this.loadPage(true);
  }

  /** f2() onResume 重拉 + onActivityResult(3364) 刷新（HAP 无 for-result，用返回页 show 等价） */
  onPageShow(): void {
    if (this.firstShow) {
      this.firstShow = false;
      return;
    }
    this.refreshing = true;
    this.loadPage(true);
  }

  /** f1 L217-231：读取 academy/courseFilter/from_search；标题规则 T1 L163-169 */
  private readParams(): void {
    const params: Record<string, Object> | undefined = router.getParams() as Record<string, Object> | undefined;
    this.xydm = paramStr(params, 'xydm');
    this.fromSearch = paramBool(params, 'from_search');
    const xymc: string = paramStr(params, 'xymc');
    this.title = this.fromSearch ? '搜索结果' : xymc;
    this.filter.searchKey = paramStr(params, 'searchKey');
    this.filter.isCustomSearchKey = paramBool(params, 'isCustomSearchKey');
    this.filter.time = paramNumber(params, 'time');
    this.filter.zydm = paramStr(params, 'zydm');
    this.filter.nj = paramStr(params, 'nj');
    this.pendingTime = this.filter.time;
  }

  /** T1 L170-177：f.c.d().isSupportTimeFilter()；HAP 由 ChooseAcademyPage 落盘同键读取 */
  private async loadSupportFilter(): Promise<void> {
    try {
      this.supportTimeFilter = await PreferencesUtil.getBoolean(PREF_AUDIT_SUPPORT_TIME, false);
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('AC readSupportTime fail: ' + be.message);
      this.supportTimeFilter = false;
    }
  }

  /** f1 L228-230 + Presenter e.a.d：n.d(xydm==null?"":xydm, courseFilter, page) */
  private async loadPage(reset: boolean): Promise<void> {
    if (reset) {
      this.pageNum = 1;
      this.noMore = false;
    }
    this.loading = true;
    const page: number = this.pageNum;
    const resp: ApiResponse<AuditCourseGroup[]> =
      await AuditCourseApi.searchCollegeCourses(this.xydm, this.filter, page);
    this.loading = false;
    this.refreshing = false;
    if (resp.code === 0) {
      this.applyGroups(resp.data, page === 1);
      return;
    }
    this.onLoadError(resp.message);
  }

  /** y0 L313-341：非空→首页覆盖/翻页追加→showContent；空→首页空态/翻页空提示 */
  private applyGroups(data: AuditCourseGroup[], firstPage: boolean): void {
    if (data.length > 0) {
      this.groups = firstPage ? data : this.groups.concat(data);
      this.loadState = 0;
      return;
    }
    if (firstPage || this.groups.length === 0) {
      this.loadState = 2;
      return;
    }
    this.noMore = true;
    this.toast('没有数据了');
  }

  /** V0 L181-198：page>1 回退一页；列表空→ERROR(str)；否则 toast(str2||网络错误) */
  private onLoadError(msg: string): void {
    if (this.pageNum > 1) {
      this.pageNum = this.pageNum - 1;
    }
    if (this.groups.length === 0) {
      this.errorTips = msg === '' ? ERROR_PAGE_TIPS : msg;
      this.loadState = 3;
      return;
    }
    this.toastOrNetwork(msg);
  }

  /** PullToRefreshLayout.a（b 类 L94-96）：page=1 重拉 */
  private onPullRefresh(): void {
    if (this.loading) {
      this.refreshing = false;
      return;
    }
    this.refreshing = true;
    this.loadPage(true);
  }

  /** PullToRefreshLayout.b（b 类 L99-102）：page++ 追加；空表由 applyGroups 置 noMore */
  private loadMore(): void {
    if (this.loading || this.noMore || this.loadState !== 0) {
      return;
    }
    this.pageNum = this.pageNum + 1;
    this.loadPage(false);
  }

  /** T1 L174-177 + a 类 L78-85：点"筛选"→文案"确认"+弹层；弹层开时再点等同关闭回调 */
  private onRightClick(): void {
    if (!this.supportTimeFilter) {
      return;
    }
    if (this.filterOpen) {
      this.dismissFilter();
      return;
    }
    this.pendingTime = this.filter.time;
    this.filterOpen = true;
  }

  /** C0335a.a L57-70：关闭回调带选中值；与当前 filter.time 不同才置 time+page=1+回顶+重拉 */
  private dismissFilter(): void {
    this.filterOpen = false;
    if (this.pendingTime === this.filter.time) {
      return;
    }
    this.filter.time = this.pendingTime;
    this.refreshing = true;
    if (this.groups.length > 0) {
      this.scroller.scrollToIndex(0);
    }
    this.loadPage(true);
  }

  /** adapter$ViewOnClickListenerC0330a.onClick L70-82：已添加→确认删除；未添加→直接加课 */
  private onActionClick(item: AuditCourseItem): void {
    if (item.isAdded) {
      this.confirmDelete(item);
      return;
    }
    this.addCourse(item, false);
  }

  private confirmDelete(item: AuditCourseItem): void {
    this.getUIContext().showAlertDialog({
      message: '确定要删除该课程？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '确定',
        action: () => {
          this.deleteCourse(item);
        }
      },
      secondaryButton: {
        value: '取消',
        action: () => {
        }
      }
    });
  }

  /** Presenter e.a.b → addPersonalCourse；网络/业务失败 m0 L239-247：toast(str||网络错误) */
  private async addCourse(item: AuditCourseItem, force: boolean): Promise<void> {
    const resp: ApiResponse<string> = await AuditCourseApi.addPersonalCourse(item.courseId, force);
    if (resp.code !== 0) {
      this.toastOrNetwork(resp.message);
      return;
    }
    this.handleAddResult(item, parseAddResult(resp.data));
  }

  /**
   * q1 L262-287：0→toast 网络错误且不改状态；1→"课程添加成功"；2→冲突弹窗（确定→force="1" 重发）；
   * 3/其余→string=null→toast"该门课程已经添加过"；非 0 均置 isAdded=true 并刷新行。
   */
  private handleAddResult(item: AuditCourseItem, result: number): void {
    if (result === 0) {
      this.toast(NETWORK_ERROR_TIPS);
      return;
    }
    let msg: string = '';
    if (result === 1) {
      msg = '课程添加成功';
    } else if (result === 2) {
      this.showConflictDialog(item);
    }
    item.isAdded = true;
    this.groups = this.groups.slice(0);
    this.toast(msg === '' ? '该门课程已经添加过' : msg);
  }

  /** q1 i==2 → dialog.g(conflict_course_tips, d)；d.a L124-129：o2()+n.b(courseDetailEntity, true) */
  private showConflictDialog(item: AuditCourseItem): void {
    this.getUIContext().showAlertDialog({
      message: '同时段已有课程，是否继续添加',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '确定',
        action: () => {
          this.addCourse(item, true);
        }
      },
      secondaryButton: {
        value: '取消',
        action: () => {
        }
      }
    });
  }

  /** Presenter e.a.c → deletePersonalCourse；返回"1"→ r L289-297，否则 b1 L206-214 固定网络文案 */
  private async deleteCourse(item: AuditCourseItem): Promise<void> {
    const resp: ApiResponse<string> = await AuditCourseApi.deletePersonalCourse(item.courseId);
    if (resp.code !== 0) {
      this.toastOrNetwork(resp.message);
      return;
    }
    if (resp.data !== '1') {
      this.toast('连接不到网络，请稍后重试');
      return;
    }
    item.isAdded = false;
    this.groups = this.groups.slice(0);
    this.toast('成功删除课程');
  }

  /** adapter b 类 L99-113：CourseDetailActivity{xlh=courseId, fromAuditCourse=true, course}；见文件头第 8 条 */
  private openCourseDetail(item: AuditCourseItem): void {
    router.pushUrl({
      url: 'pages/CourseDetailPage',
      params: {
        'mode': 'custom',
        'xlh': item.courseId,
        'courseName': item.kcmc,
        'weekTime': buildAuditWeekTime(item),
        'session': '周' + auditWeekdayChar(item.xqj) + ' ' + item.djj + '节',
        'place': item.skdd,
        'teacher': item.skls
      }
    });
  }

  private toastOrNetwork(msg: string): void {
    this.toast(msg === '' ? NETWORK_ERROR_TIPS : msg);
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg });
  }

  // ===== UI =====

  /** add_course_list_group_item：16fp common_color_3、main_bg 底、padding 12vp、1 行省略；文本=skls+"老师" */
  @Builder
  groupHeader(group: AuditCourseGroup) {
    Text(group.teacherName() + '老师')
      .fontSize(16)
      .fontColor($r('app.color.common_color_3'))
      .backgroundColor($r('app.color.main_bg'))
      .padding(12)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .width('100%')
  }

  /** add_course_list_child_item：paddingH12 V15、白底；左列课程名/地点/时间，右列添加|删除胶囊 */
  @Builder
  courseRow(item: AuditCourseItem) {
    Row() {
      Column() {
        Text(item.kcmc)
          .fontSize(17)
          .fontColor($r('app.color.common_color_1'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row() {
          // 源码 drawableLeft=audit_course_place；HAP 无该 mipmap，用已有地点图标 mobile_campus_timetable_course_place
          Image($r('app.media.mobile_campus_timetable_course_place'))
            .width(14)
            .height(14)
            .objectFit(ImageFit.Contain)
            .margin({ right: 6 })
          Text(item.skdd)
            .fontSize(14)
            .fontColor($r('app.color.common_color_2'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .margin({ top: 12 })
        .alignItems(VerticalAlign.Center)
        Row() {
          // 源码 drawableLeft=audit_course_time；HAP 无该 mipmap，用已有上课时间图标 mobile_campus_timetable_course_classtime
          Image($r('app.media.mobile_campus_timetable_course_classtime'))
            .width(14)
            .height(14)
            .objectFit(ImageFit.Contain)
            .margin({ right: 6 })
          Text(buildAuditTimeText(item))
            .fontSize(14)
            .fontColor($r('app.color.common_color_2'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .margin({ top: 10 })
        .alignItems(VerticalAlign.Center)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Text(item.isAdded ? '删除' : '添加')
        .fontSize(14)
        .fontColor('#E9EEF2')
        .padding({ left: 15, right: 15, top: 6, bottom: 6 })
        .borderRadius(100)
        .backgroundColor(item.isAdded ? $r('app.color.ybg_red') : $r('app.color.ybg_blue'))
        .margin({ left: 12 })
        .hoverEffect(HoverEffect.Highlight)
        .onClick(() => {
          this.onActionClick(item);
        })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 15, bottom: 15 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.white'))
    .hoverEffect(HoverEffect.Highlight)
    .onClick(() => {
      this.openCourseDetail(item);
    })
  }

  /** Page.EMPTY_SEARCH_RESULT：empty_search_result 图 + R.string.empty_search_result "小奕找不到哦" */
  @Builder
  emptyView() {
    Column() {
      Image($r('app.media.empty_search_result'))
        .width(220)
        .height(150)
        .objectFit(ImageFit.Contain)
        .margin({ left: 25, right: 25 })
      Text('小奕找不到哦')
        .fontSize(14)
        .fontColor($r('app.color.common_color_3'))
        .margin({ top: 10 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  /** Page.ERROR：empty_error 图 + error_page_tips_new（或 V0.extra(str) 文案） */
  @Builder
  errorView() {
    Column() {
      Image($r('app.media.empty_error'))
        .width(220)
        .height(150)
        .objectFit(ImageFit.Contain)
        .margin({ left: 25, right: 25 })
      Text(this.errorTips)
        .fontSize(12)
        .fontColor('#CECECE')
        .textAlign(TextAlign.Center)
        .padding(15)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  /** 内容态：Refresh 下拉刷新 + List 分组吸顶（PinnedHeaderExpandableListView 等价）+ 触底加载 */
  @Builder
  listView() {
    Refresh({ refreshing: this.refreshing }) {
      List({ scroller: this.scroller }) {
        ForEach(this.groups, (group: AuditCourseGroup, groupIndex: number) => {
          ListItemGroup({ header: this.groupHeader(group) }) {
            ForEach(group.courses, (item: AuditCourseItem, courseIndex: number) => {
              ListItem() {
                this.courseRow(item)
              }
            }, (item: AuditCourseItem, courseIndex: number) =>
              'ac_' + item.courseId + '_' + item.xqj + '_' + item.djj + '_' + item.qsjsz + '_' +
                courseIndex + '_' + (item.isAdded ? '1' : '0'))
          }
        }, (group: AuditCourseGroup, groupIndex: number) =>
          'ag_' + group.teacherKey + '_' + groupIndex + '_' + group.courses.length)
      }
      .width('100%')
      .height('100%')
      .sticky(StickyStyle.Header)
      .scrollBar(BarState.Off)
      .onReachEnd(() => {
        this.loadMore();
      })
    }
    .width('100%')
    .height('100%')
    .onRefreshing(() => {
      this.onPullRefresh();
    })
  }

  /** popup_add_course_filter 胶囊单选：17fp；选中 ybg_blue 底白字，未选 common_color_5 底 #999 */
  @Builder
  timePill(label: string, value: number, marginLeft: number) {
    Text(label)
      .fontSize(17)
      .fontColor(this.pendingTime === value ? $r('app.color.white') : $r('app.color.common_color_3'))
      .textAlign(TextAlign.Center)
      .maxLines(1)
      .layoutWeight(1)
      .padding({ top: 4, bottom: 4, left: 15, right: 15 })
      .borderRadius(100)
      .backgroundColor(this.pendingTime === value ? $r('app.color.ybg_blue') : $r('app.color.common_color_5'))
      .margin({ left: marginLeft })
      .hoverEffect(HoverEffect.Highlight)
      .onClick(() => {
        this.pendingTime = value;
      })
  }

  /** AddCourseFilterPopup：全屏 #7f000000 + 顶部白面板（8vp 分隔 + 上课时段标签 + 空闲时段/全部时段） */
  @Builder
  filterPopup() {
    Column() {
      Column() {
        Row()
          .width('100%')
          .height(8)
          .backgroundColor($r('app.color.common_color_6'))
        Row() {
          Text('上课时段')
            .fontSize(17)
            .fontColor($r('app.color.common_color_2'))
          Row() {
            this.timePill('空闲时段', 1, 0)
            this.timePill('全部时段', 0, 12)
          }
          .layoutWeight(1)
          .margin({ left: 12 })
        }
        .width('100%')
        .padding(12)
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .backgroundColor($r('app.color.ybg_white'))
      .onClick(() => {
        // 拦截面板内点击
      })
      // 面板下方透明区触摸 → dismiss → 回调选中值（widget/a L73-80）
      Column()
        .width('100%')
        .layoutWeight(1)
        .onClick(() => {
          this.dismissFilter();
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#7F000000')
  }

  build() {
    Stack() {
      Column() {
        TitleBar({
          title: this.title,
          showBack: true,
          rightText: this.supportTimeFilter ? (this.filterOpen ? '确认' : '筛选') : '',
          rightTextColor: this.supportTimeFilter ? '#18B4ED' : null,
          onRightClick: (): void => {
            this.onRightClick();
          }
        })
        Stack() {
          if (this.loadState === 1) {
            // loading_view.xml：72dip GIF（HAP LoadingProgress 等尺寸替代）
            LoadingProgress()
              .width(72)
              .height(72)
              .color($r('app.color.ybg_blue'))
          } else if (this.loadState === 2) {
            this.emptyView()
          } else if (this.loadState === 3) {
            this.errorView()
          } else {
            this.listView()
          }
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor($r('app.color.main_bg'))
      }
      .width('100%')
      .height('100%')
      if (this.filterOpen) {
        this.filterPopup()
      }
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }
}
