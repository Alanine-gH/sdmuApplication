import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { common } from '@kit.AbilityKit';
import { notificationManager } from '@kit.NotificationKit';
import { EmptyView } from '../components/EmptyView';
import { LoadingView } from '../components/LoadingView';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { LoginSession } from '../network/LoginSession';
import { ScheduleTermParams } from '../model/CourseModel';
import { ScoreCommentInfo } from '../model/ScoreModel';
import { Constants } from '../data/Constants';
import { ScoreHistoryApi } from '../network/ScoreHistoryApi';
import {
  ScoreInfo, YearScoreInfo, CourseScoreInfo, ScoreDetail, ScoreDetailRank,
  ScoreDetailDistribution, TimeInfo, LikeInfo
} from '../model/ScoreHistoryModel';

/** 单科成绩网格单元（ScoreDetailScoreAdapter 的 Map{point,name}） */
class ScoreCellItem {
  point: string = '';
  name: string = '';
}

/**
 * 成绩档案页（列表 + 单科详情双模式） — 源码级翻译 APK：
 *   - ScoreListActivity.java（468 行）+ ScoreItemAdapter + ScoreListPresenter(c/c.java)
 *   - ScoreDetailActivity.java（293 行）+ ScoreDetailAdapter + ScoreDetailScoreAdapter
 *     + ScoreDetailPresenter(c/b.java) + ScoreScratchCardDialog(widget/a.java) + ScratchCard
 *
 * 【入口考证】APK manifest：ScoreListActivity 仅声明 action=sdgy_score（exported=false，无源码显式
 *   startActivity 调用方，疑由外部分发/快捷入口调起）；ScoreDetailActivity 仅由 ScoreItemAdapter
 *   （SFYD=="0"）与 ScoreScratchCardDialog（刮卡完成点击）启动，extra = {scoreInfo, xn, xq}。
 *   HAP main_pages 已有 pages/ScoreHistoryPage，但全工程暂无业务入口引用（已报告 lead）。
 *   本页以路由参数承载两模式：
 *     列表模式：无参；详情模式：{scoreInfo: JSON.stringify(CourseScoreInfo), xn, xq}
 *     （从列表点击课程时 pushUrl 同一页面并带参，等价原两个 Activity 的返回栈；缺参安全空态）。
 *
 * 【列表数据（ScoreListPresenter）】
 *   GET schoolYears（无参）→ String[]；空列表回退本地学期参数（源码 a.d().t("","")），显示 EMPTY_SCORE；
 *   GET gradeList {xn} → ScoreInfo；-7010 → 空态，其他失败 → 网络错误态（404）；
 *   GET time（无参）→ TimeInfo{UPDDATE,NEXTTIME}；
 *   头部：XNJD/BJPM/ZYPMSJ/ZYPM/ZYPMSJ 差值（Java Integer.parseInt 语义：解析失败 INVISIBLE）；
 *   学期块：XN+"学年 第"+XQ+"学期"、XQJD（nbu=积点，其余=绩点，R2 补前导 0）；点击学期绩点/头部 →
 *     GradeRankPage（源码 action sdgy_gradeReport；extra xn/xq 同源）；
 *   课程行：SFYD=="0" → 成绩文案前缀（重修/补考/期中/综合，前5字符灰 #999999、其余蓝 #18B4ED）+
 *     点击进详情（JXGY/HBMZ 屏蔽）；SFYD!="0" → 显示 student_score_new 并弹刮卡弹窗；
 *   留言：remarkList[].REMARK → 底部 Swiper 班主任评语（关闭图标切回右侧悬浮留言图标）。
 *   刷新：POST setRead {xn,xq,kcdm}（刮卡完成）→ 重新 GET gradeList；通知关闭时弹权限引导（源码 Q2）。
 *
 * 【详情数据（ScoreDetailPresenter）】
 *   GET courseInfo {xn,xq,kcdm} → ScoreDetail；GET comments {xn,xq,kcdm,pageNum=1,pageSize=3}；
 *   POST sendOperation {xn,xq,kcdm,targetUserId,czlx} → LikeInfo（STATUS -1 toast 点赞失败；
 *     11/10→ISLIKE=1，01/00→ISLIKE=0；STATUS=10 弹“马上安利”弹窗）；POST deleteComment {xlh} → "true" 重载留言。
 *   留言栏“查看全部N条留言”→ ScoreCommentPage；底部“给同学留言”→ ScoreCommentPostPage；
 *   返回本页 onPageShow 重新拉取 courseInfo + comments（等价 onActivityResult 8914/8915 刷新）。
 */
@Entry
@Component
struct ScoreHistoryPage {
  @StorageProp('avoidAreaBottomVp') avoidAreaBottomVp: number = 0;

  // ===== 模式 / 路由参数 =====
  @State isDetailMode: boolean = false;
  private xn: string = '';
  private xq: string = '';
  private kcdm: string = '';
  private firstShow: boolean = true;

  // ===== 列表模式 =====
  @State listState: string = 'loading'; // loading | content | empty | emptyScore | error
  @State listError: string = '';
  @State years: string[] = [];
  @State headerTitle: string = '-- --';
  @State currentYear: string = '';
  @State yearExpanded: boolean = false;
  @State refreshing: boolean = false;
  @State timeUpdate: string = '';
  @State timeNext: string = '';
  @State scoreInfo: ScoreInfo = new ScoreInfo();
  @State hasScore: boolean = false;
  @State remarks: string[] = [];
  @State showRemarks: boolean = false;

  // ===== 刮卡弹窗（ScoreScratchCardDialog + ScratchCard） =====
  @State scratchVisible: boolean = false;
  @State scratchCourseName: string = '';
  @State scratchScore: string = '';
  @State scratchSub: string = '';
  @State scratchClean: boolean = false;
  private scratchCourse: CourseScoreInfo = new CourseScoreInfo();
  private scratchXn: string = '';
  private scratchXq: string = '';
  private scratchSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private scratchCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.scratchSettings);
  private scratchCanvasW: number = 300;
  private scratchCanvasH: number = 150;
  private scratchGrid: boolean[] = [];
  private scratchMarkedCount: number = 0;
  private scratchLastX: number = -1;
  private scratchLastY: number = -1;
  private readonly scratchGridCols: number = 20;
  private readonly scratchGridRows: number = 10;
  /** 源码 ScratchCard.cleanPercentage = 20.0f */
  private readonly scratchCleanPercentage: number = 20;

  // ===== 详情模式 =====
  @State detailState: string = 'loading'; // loading | content | error | empty
  @State detailError: string = '';
  @State course: CourseScoreInfo = new CourseScoreInfo();
  @State detail: ScoreDetail = new ScoreDetail();
  @State rankList: ScoreDetailRank[] = [];
  @State distributionList: ScoreDetailDistribution[] = [];
  @State commentList: ScoreCommentInfo[] = [];
  @State scoreCells: ScoreCellItem[] = [];
  @State showShareDialog: boolean = false;

  aboutToAppear(): void {
    const raw: Record<string, Object> | undefined = router.getParams() as Record<string, Object> | undefined;
    const params: Record<string, Object> = raw === undefined || raw === null ? ({} as Record<string, Object>) : raw;
    this.isDetailMode = params['scoreInfo'] !== undefined || this.pickParam(params, 'mode') === 'detail';
    if (this.isDetailMode) {
      this.setupDetail(params);
    } else {
      // 源码 f1：y.c()=schoolYears、y.e()=time；Q2()=通知权限提示
      this.loadSchoolYears();
      this.loadTime();
    }
  }

  onPageShow(): void {
    if (this.firstShow) {
      this.firstShow = false;
      if (!this.isDetailMode) {
        // 源码 Q2()：首屏可见后检查通知权限（页面渲染完成，AlertDialog 可安全弹出）
        this.checkNotificationTips();
      }
      return;
    }
    if (this.isDetailMode) {
      if (this.detailState === 'content') {
        this.refreshDetailAfterReturn();
      }
      return;
    }
    // 源码 f2()：u2(w) + y.c() + y.e()（从详情/其它页返回重拉学年与统计时间）
    this.loadSchoolYears();
    this.loadTime();
  }

  onBackPress(): boolean {
    if (this.scratchVisible) {
      this.scratchVisible = false;
      return true;
    }
    if (this.showShareDialog) {
      this.showShareDialog = false;
      return true;
    }
    if (this.yearExpanded) {
      this.yearExpanded = false;
      return true;
    }
    return false;
  }

  private pickParam(params: Record<string, Object>, key: string): string {
    const value: Object = params[key];
    return typeof value === 'string' ? value as string : '';
  }

  private setupDetail(params: Record<string, Object>): void {
    const raw: Object = params['scoreInfo'];
    let course: CourseScoreInfo | null = null;
    if (typeof raw === 'string') {
      course = ScoreHistoryApi.parseCourseJson(raw as string);
    } else if (raw !== undefined && raw !== null && typeof raw === 'object') {
      course = ScoreHistoryApi.parseCourseRecord(raw as Record<string, Object>);
    }
    if (course === null || (course.KCDM === '' && course.KCMC === '')) {
      this.detailState = 'empty';
      this.detailError = '课程信息缺失';
      return;
    }
    this.course = course;
    this.kcdm = course.KCDM;
    this.xn = this.pickParam(params, 'xn');
    this.xq = this.pickParam(params, 'xq');
    this.loadDetail(true);
  }

  // ===================== 列表模式逻辑 =====================

  private toast(message: string): void {
    if (message === '') {
      return;
    }
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
  }

  private schoolId(): string {
    return LoginSession.schoolId;
  }

  private finishRefresh(): void {
    this.refreshing = false;
  }

  /** 源码 f1：if (!SDGY && !WFYXY) t.setOnClickListener(gradeReport)；通知权限关闭时弹窗引导 */
  private checkNotificationTips(): void {
    try {
      const enabled: boolean = notificationManager.isNotificationEnabledSync();
      if (enabled) {
        return;
      }
      this.getUIContext().showAlertDialog({
        title: '提示',
        message: '请打开系统推送权限以免错过成绩提醒等重要提示哦',
        primaryButton: {
          value: '设置',
          action: () => {
            this.openNotificationSettings();
          }
        },
        secondaryButton: {
          value: '好',
          action: () => {
          }
        },
        cancel: () => {
        }
      });
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('ScoreHistory notification check fail: ' + be.code + ' ' + be.message);
    }
  }

  /** 源码 widget/b 弹窗“设置”→ IntentUtil.a() 打开应用设置；HAP 打开通知设置页 */
  private openNotificationSettings(): void {
    try {
      const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
      notificationManager.openNotificationSettings(context).catch((error: BusinessError) => {
        ApiService.logError('ScoreHistory openNotificationSettings fail: ' + error.code + ' ' + error.message);
        this.toast('请前往系统设置开启通知权限');
      });
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('ScoreHistory openNotificationSettings exception: ' + be.message);
      this.toast('请前往系统设置开启通知权限');
    }
  }

  /** 源码 ScoreListPresenter.c → ScoreModel.p：GET schoolYears；回调 n1(list,i) */
  private loadSchoolYears(): void {
    this.listState = 'loading';
    this.listError = '';
    ScoreHistoryApi.getSchoolYears()
      .then((response: ApiResponse<string[]>) => {
        if (response.code === 1000) {
          this.finishRefresh();
          return;
        }
        if (response.code === 0) {
          this.years = response.data;
          if (response.data.length > 0) {
            this.currentYear = response.data[0];
            this.headerTitle = response.data[0];
            this.yearExpanded = false;
            this.loadGradeList(this.currentYear, false);
          } else {
            this.handleNoYears();
          }
          return;
        }
        this.finishRefresh();
        if (response.code === -7010) {
          this.listState = 'empty';
        } else {
          this.listState = 'error';
          this.listError = '网络异常，请稍后重试';
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('ScoreHistory schoolYears fail: ' + error.message);
        this.listState = 'error';
        this.listError = '网络异常，请稍后重试';
        this.finishRefresh();
      });
  }

  /** 源码 n1 空列表分支：a.d().t("", "") 取本地学期参数 → 有 xn 显示 xn 否则 "- -"，状态 EMPTY_SCORE */
  private handleNoYears(): void {
    this.yearExpanded = false;
    ApiService.getScheduleTermParams()
      .then((response: ApiResponse<ScheduleTermParams>) => {
        const term: ScheduleTermParams | null = response.data as ScheduleTermParams | null;
        if (response.code === 0 && term !== null && term.xn !== '') {
          this.headerTitle = term.xn;
        } else {
          this.headerTitle = '- -';
        }
        this.listState = 'emptyScore';
        this.finishRefresh();
      })
      .catch((error: BusinessError) => {
        ApiService.logError('ScoreHistory term fallback fail: ' + error.message);
        this.headerTitle = '- -';
        this.listState = 'emptyScore';
        this.finishRefresh();
      });
  }

  /** 源码 ScoreListPresenter.d → ScoreModel.P：GET gradeList {xn}；回调 x0(scoreInfo,i) */
  private loadGradeList(xn: string, silent: boolean): void {
    ScoreHistoryApi.getGradeList(xn)
      .then((response: ApiResponse<ScoreInfo | null>) => {
        if (response.code === 1000) {
          if (!silent) {
            this.finishRefresh();
          }
          return;
        }
        if (response.code === 0 && response.data !== null) {
          this.applyScoreInfo(response.data);
          this.listState = 'content';
        } else if (!silent) {
          if (response.code === -7010) {
            this.listState = 'empty';
          } else {
            this.listState = 'error';
            this.listError = '网络异常，请稍后重试';
          }
        }
        if (!silent) {
          this.finishRefresh();
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('ScoreHistory gradeList fail: ' + error.message);
        if (!silent) {
          this.listState = 'error';
          this.listError = '网络异常，请稍后重试';
          this.finishRefresh();
        }
      });
  }

  /** 源码 x0：U2()+S2()+T2()+v(w)——用新对象整体替换状态以驱动 ArkUI 刷新 */
  private applyScoreInfo(info: ScoreInfo): void {
    this.scoreInfo = info;
    this.hasScore = true;
    const list: string[] = [];
    for (const remark of info.remarkList) {
      list.push(remark.REMARK);
    }
    this.remarks = list;
    this.showRemarks = false;
  }

  /** 源码 y.e → ScoreModel.u0：GET time；成功 U(timeInfo) 写入上次统计/距下次更新文本 */
  private loadTime(): void {
    ScoreHistoryApi.getTime()
      .then((response: ApiResponse<TimeInfo | null>) => {
        if (response.code === 1000) {
          return;
        }
        if (response.code === 0 && response.data !== null) {
          const info: TimeInfo = response.data as TimeInfo;
          this.timeUpdate = info.UPDDATE;
          this.timeNext = info.NEXTTIME;
        } else if (response.code !== 0) {
          // 源码 C0325c.f：view.m(str2) toast 错误信息（保留旧文本）
          this.toast(response.message);
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('ScoreHistory time fail: ' + error.message);
      });
  }

  /** 源码 g.a onClick / h.a onClick：刷新按钮禁用旋转，o2() 后按 B 是否为空选接口 */
  private onRefreshClick(): void {
    if (this.refreshing) {
      return;
    }
    this.refreshing = true;
    this.listState = 'loading';
    this.listError = '';
    this.yearExpanded = false;
    if (this.years.length <= 0) {
      this.loadSchoolYears();
    } else {
      this.loadGradeList(this.currentYear, false);
      this.loadTime();
    }
  }

  private toggleYearPicker(): void {
    if (this.years.length <= 0) {
      return;
    }
    this.yearExpanded = !this.yearExpanded;
  }

  /** 源码 g.a.onClick(a)：选中年份 → G 文本更新 → o2() → y.d(C) + y.e() */
  private selectYear(year: string): void {
    this.currentYear = year;
    this.headerTitle = year;
    this.yearExpanded = false;
    this.listState = 'loading';
    this.loadGradeList(year, false);
    this.loadTime();
  }

  private openGradeReport(xn: string, xq: string): void {
    // 源码 c/d：Intent(action=customappname+"gradeReport") extra xn/xq → GradeReportActvity（HAP GradeRankPage）
    router.pushUrl({
      url: 'pages/GradeRankPage',
      params: { 'xn': xn, 'xq': xq } as Record<string, Object>
    });
  }

  private pushDetail(course: CourseScoreInfo, xn: string, xq: string): void {
    router.pushUrl({
      url: 'pages/ScoreHistoryPage',
      params: {
        'scoreInfo': JSON.stringify(course),
        'xn': xn,
        'xq': xq,
        'kcdm': course.KCDM
      } as Record<string, Object>
    });
  }

  /** 源码 ScoreItemAdapter.a.onClick：SFYD!="0" 弹刮卡；否则 JXGY/HBMZ 屏蔽，其余进详情 */
  private openCourseDetail(course: CourseScoreInfo, year: YearScoreInfo): void {
    if (course.SFYD !== '0') {
      this.openScratch(course, year);
      return;
    }
    const sid = this.schoolId();
    if (sid === 'JXGY' || sid === 'HBMZ') {
      return;
    }
    this.pushDetail(course, year.XN, year.XQ);
  }

  /** 源码 widget/a + ScoreScratchCardDialog：覆盖成绩 h 依次取 CXCJ/BKCJ/XSCJ/QZCJ */
  private openScratch(course: CourseScoreInfo, year: YearScoreInfo): void {
    this.scratchCourse = course;
    this.scratchCourseName = course.KCMC;
    this.scratchScore = this.coveredScore(course);
    const sid = this.schoolId();
    if (course.BJPM !== '' && sid !== 'JXGY' && sid !== 'HNSY') {
      this.scratchSub = '班级排名 ' + course.BJPM;
    } else {
      this.scratchSub = '';
    }
    this.scratchXn = year.XN;
    this.scratchXq = year.XQ;
    this.scratchClean = false;
    this.scratchVisible = true;
  }

  private coveredScore(course: CourseScoreInfo): string {
    if (course.CXCJ !== '') {
      return course.CXCJ;
    }
    if (course.BKCJ !== '') {
      return course.BKCJ;
    }
    if (course.XSCJ === '') {
      return course.QZCJ;
    }
    return course.XSCJ;
  }

  /** 源码 ScoreItemAdapter：SFYD=="0" 时成绩前缀（重修/补考/期中/综合） */
  private courseScorePrefix(course: CourseScoreInfo): string {
    if (course.CXCJ !== '') {
      return '重修成绩：';
    }
    if (course.BKCJ !== '') {
      return '补考成绩：';
    }
    if (course.XSCJ === '') {
      return '期中成绩：';
    }
    return '综合成绩：';
  }

  private courseScoreValue(course: CourseScoreInfo): string {
    if (course.CXCJ !== '') {
      return course.CXCJ;
    }
    if (course.BKCJ !== '') {
      return course.BKCJ;
    }
    if (course.XSCJ === '') {
      return course.QZCJ;
    }
    return course.XSCJ;
  }

  /** 源码 Integer.parseInt：非严格整数或溢出均 NaN（UI 按 INVISIBLE 处理） */
  private strictInt(value: string): number {
    if (!/^[+-]?[0-9]+$/.test(value)) {
      return Number.NaN;
    }
    const parsed: number = Number(value);
    if (!Number.isFinite(parsed)) {
      return Number.NaN;
    }
    return parsed;
  }

  private deltaValid(raw: string): boolean {
    return !Number.isNaN(this.strictInt(raw));
  }

  private deltaNegative(raw: string): boolean {
    return this.strictInt(raw) < 0;
  }

  private deltaText(raw: string): string {
    const value: number = this.strictInt(raw);
    return Number.isNaN(value) ? '' : String(Math.abs(value));
  }

  private headerVisible(): boolean {
    const sid = this.schoolId();
    return sid !== 'JXGY' && sid !== 'HBMZ' && sid !== 'HNSY';
  }

  private showPointColumn(): boolean {
    const sid = this.schoolId();
    return sid !== 'SDGY' && sid !== 'WFYXY';
  }

  private headerClickable(): boolean {
    const sid = this.schoolId();
    return sid !== 'SDGY' && sid !== 'WFYXY';
  }

  private scorePointLabel(): string {
    return this.schoolId() === 'nbu' ? '学年积点' : '学年绩点';
  }

  private showSemesterPoint(): boolean {
    const sid = this.schoolId();
    return sid !== 'JXGY' && sid !== 'HBMZ' && sid !== 'SDGY' && sid !== 'WFYXY' && sid !== 'HNSY';
  }

  /** 源码 R2：空串→""；以 "." 开头补前导 "0"；其余原样 */
  private padScorePoint(value: string): string {
    if (value === '') {
      return '';
    }
    if (value.startsWith('.')) {
      return '0' + value;
    }
    return value;
  }

  private semesterPointText(year: YearScoreInfo): string {
    if (this.schoolId() === 'nbu') {
      return '学期积点：' + year.XQJD;
    }
    return '学期绩点：' + this.padScorePoint(year.XQJD);
  }

  // ===================== 刮卡（ScratchCard）逻辑 =====================

  private closeScratch(): void {
    this.scratchVisible = false;
  }

  private resetScratchCoverage(): void {
    const total: number = this.scratchGridCols * this.scratchGridRows;
    const grid: boolean[] = [];
    for (let i = 0; i < total; i++) {
      grid.push(false);
    }
    this.scratchGrid = grid;
    this.scratchMarkedCount = 0;
  }

  /** 源码 ScratchCard.onSizeChanged/onDraw：灰底 #c0c0c0 覆盖，圆角描边，overlay 图省略 */
  private initScratchCanvas(): void {
    const width: number = this.scratchCtx.width > 0 ? this.scratchCtx.width : 300;
    const height: number = this.scratchCtx.height > 0 ? this.scratchCtx.height : 150;
    this.scratchCanvasW = width;
    this.scratchCanvasH = height;
    this.scratchCtx.globalCompositeOperation = 'source-over';
    this.scratchCtx.fillStyle = '#c0c0c0';
    this.scratchCtx.fillRect(0, 0, width, height);
    this.scratchCtx.globalCompositeOperation = 'destination-out';
    this.scratchCtx.lineWidth = 20;
    this.scratchCtx.lineCap = 'round';
    this.scratchCtx.lineJoin = 'round';
    this.scratchCtx.strokeStyle = '#000000';
    this.resetScratchCoverage();
  }

  private scratchDrawPath(fromX: number, fromY: number, toX: number, toY: number): void {
    this.scratchCtx.beginPath();
    this.scratchCtx.moveTo(fromX, fromY);
    this.scratchCtx.lineTo(toX, toY);
    this.scratchCtx.stroke();
  }

  /** 源码 ScratchCard.onTouchEvent：ACTION_DOWN/MOVE 沿路径擦除，ACTION_UP 校验清除比例 > 20% */
  private onScratchTouch(event: TouchEvent): void {
    if (this.scratchClean || event.touches.length === 0) {
      return;
    }
    const x: number = event.touches[0].x;
    const y: number = event.touches[0].y;
    if (event.type === TouchType.Down) {
      this.scratchLastX = x;
      this.scratchLastY = y;
      this.scratchDrawPath(x, y, x + 0.1, y + 0.1);
      this.markScratchAt(x, y);
    } else if (event.type === TouchType.Move) {
      this.scratchDrawPath(this.scratchLastX, this.scratchLastY, x, y);
      this.markScratchAt(x, y);
      this.scratchLastX = x;
      this.scratchLastY = y;
    } else if (event.type === TouchType.Up) {
      this.evaluateScratch();
    }
  }

  /** 以栅格近似源码 getPixels 统计透明像素比例（20 列 × 10 行，笔刷半径 1 格） */
  private markScratchAt(x: number, y: number): void {
    const width: number = this.scratchCanvasW > 0 ? this.scratchCanvasW : 300;
    const height: number = this.scratchCanvasH > 0 ? this.scratchCanvasH : 150;
    const col: number = Math.floor(x / width * this.scratchGridCols);
    const row: number = Math.floor(y / height * this.scratchGridRows);
    for (let dRow = -1; dRow <= 1; dRow++) {
      for (let dCol = -1; dCol <= 1; dCol++) {
        const c: number = col + dCol;
        const r: number = row + dRow;
        if (c < 0 || c >= this.scratchGridCols || r < 0 || r >= this.scratchGridRows) {
          continue;
        }
        const index: number = r * this.scratchGridCols + c;
        if (!this.scratchGrid[index]) {
          this.scratchGrid[index] = true;
          this.scratchMarkedCount++;
        }
      }
    }
  }

  private evaluateScratch(): void {
    const total: number = this.scratchGridCols * this.scratchGridRows;
    if (total <= 0) {
      return;
    }
    const percent: number = this.scratchMarkedCount * 100 / total;
    if (percent > this.scratchCleanPercentage) {
      this.completeScratch();
    }
  }

  /** 源码 ScratchCard.b.a()：g 按钮变“查看详情”+ right3；JXGY/HBMZ 置 INVISIBLE；触发 setRead */
  private completeScratch(): void {
    if (this.scratchClean) {
      return;
    }
    this.scratchClean = true;
    ScoreHistoryApi.setRead(this.scratchXn, this.scratchXq, this.scratchCourse.KCDM)
      .then((response: ApiResponse<string>) => {
        if (response.code === 1000) {
          return;
        }
        if (response.code !== 0) {
          this.toast(response.message);
        }
        // 源码 d0(str) → y.d(C)：重新拉取当前学年成绩（静默刷新，不打断刮卡弹窗）
        this.loadGradeList(this.currentYear, true);
      })
      .catch((error: BusinessError) => {
        ApiService.logError('ScoreHistory setRead fail: ' + error.message);
        this.loadGradeList(this.currentYear, true);
      });
  }

  /** 源码 widget/a.c.onClick：isCardClean() && h 非空才进详情（Q0 result 8915）并 dismiss */
  private openDetailFromScratch(): void {
    if (!this.scratchClean || this.scratchScore === '') {
      return;
    }
    const course: CourseScoreInfo = this.scratchCourse;
    const xn: string = this.scratchXn;
    const xq: string = this.scratchXq;
    this.scratchVisible = false;
    this.pushDetail(course, xn, xq);
  }

  // ===================== 详情模式逻辑 =====================

  /** 源码 ScoreDetailPresenter.e → ScoreModel.Q：GET courseInfo；成功后 t.b 拉留言 */
  private loadDetail(initial: boolean): void {
    ScoreHistoryApi.getCourseInfo(this.xn, this.xq, this.kcdm)
      .then((response: ApiResponse<ScoreDetail | null>) => {
        if (response.code === 1000) {
          return;
        }
        if (response.code === 0 && response.data !== null) {
          this.applyDetail(response.data);
          this.loadComments(initial);
          return;
        }
        if (initial) {
          // 源码 D(scoreDetail,i)：i==-1 → ERROR("-1")；其余 → NETWORK_ERROR
          if (response.code === -7010) {
            this.detailError = '加载失败（-1）';
          } else {
            this.detailError = '网络异常，请稍后重试';
          }
          this.detailState = 'error';
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('ScoreHistory courseInfo fail: ' + error.message);
        if (initial) {
          this.detailError = '网络异常，请稍后重试';
          this.detailState = 'error';
        }
      });
  }

  private applyDetail(detail: ScoreDetail): void {
    this.detail = detail;
    this.rankList = detail.TOP.slice();
    this.distributionList = detail.CJQJ.slice();
    this.scoreCells = this.buildScoreCells();
  }

  /** 源码 ScoreDetailPresenter.b → ScoreModel.m：GET comments {xn,xq,kcdm,pageNum=1,pageSize=3} */
  private loadComments(initial: boolean): void {
    ScoreHistoryApi.getComments(this.xn, this.xq, this.kcdm, 1, 3)
      .then((response: ApiResponse<ScoreCommentInfo[]>) => {
        if (response.code === 1000) {
          return;
        }
        if (response.code !== 0) {
          if (initial) {
            // 源码 u1(null,i)：-7010 → ERROR("-1")，其余 → ERROR("0")
            this.detailError = '加载失败（' + (response.code === -7010 ? '-1' : '0') + '）';
            this.detailState = 'error';
          }
          return;
        }
        this.commentList = response.data;
        if (initial) {
          this.detailState = 'content';
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('ScoreHistory comments fail: ' + error.message);
        if (initial) {
          this.detailError = '加载失败（0）';
          this.detailState = 'error';
        }
      });
  }

  /** 从留言列表/发布页返回：重拉 courseInfo（刷新 PLSL 等）与首页 3 条留言（源码 8914/8915 回调） */
  private refreshDetailAfterReturn(): void {
    ScoreHistoryApi.getCourseInfo(this.xn, this.xq, this.kcdm)
      .then((response: ApiResponse<ScoreDetail | null>) => {
        if (response.code === 1000) {
          return;
        }
        if (response.code === 0 && response.data !== null) {
          this.applyDetail(response.data);
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('ScoreHistory refresh courseInfo fail: ' + error.message);
      });
    this.loadComments(false);
  }

  /** 源码 ScoreDetailAdapter.b.onClick：ISLIKE=="0" → czlx="1" 点赞，否则 czlx="0" 取消 */
  private onLikeClick(rank: ScoreDetailRank): void {
    const czlx: string = rank.ISLIKE === '0' ? '1' : '0';
    ScoreHistoryApi.sendOperation(this.xn, this.xq, this.kcdm, rank.XH, czlx)
      .then((response: ApiResponse<LikeInfo | null>) => {
        this.handleLikeResponse(response);
      })
      .catch((error: BusinessError) => {
        ApiService.logError('ScoreHistory sendOperation fail: ' + error.message);
        this.toast('点赞失败');
      });
  }

  /** 源码 ScoreDetailActivity.B(LikeInfo)：-1 失败；11/10→已赞，01/00→取消赞；10 弹“马上安利” */
  private handleLikeResponse(response: ApiResponse<LikeInfo | null>): void {
    if (response.code === 1000) {
      return;
    }
    const data: LikeInfo | null = response.data;
    if (response.code !== 0 || data === null || data.STATUS === '-1') {
      this.toast('点赞失败');
      return;
    }
    const like: LikeInfo = data;
    let matched: boolean = false;
    let showShare: boolean = false;
    const updated: ScoreDetailRank[] = this.rankList.map((rank: ScoreDetailRank): ScoreDetailRank => {
      if (matched || rank.XH !== like.TARGETUSERID) {
        return rank;
      }
      matched = true;
      const next: ScoreDetailRank = this.copyRank(rank);
      next.LIKENUM = like.LIKENUM;
      if (like.STATUS === '11' || like.STATUS === '10') {
        next.ISLIKE = '1';
      }
      if (like.STATUS === '10') {
        showShare = true;
      }
      if (like.STATUS === '01' || like.STATUS === '00') {
        next.ISLIKE = '0';
      }
      return next;
    });
    if (!matched) {
      return;
    }
    this.rankList = updated;
    if (showShare) {
      this.showShareDialog = true;
    }
  }

  private copyRank(rank: ScoreDetailRank): ScoreDetailRank {
    const copy: ScoreDetailRank = new ScoreDetailRank();
    copy.BJPM = rank.BJPM;
    copy.ISLIKE = rank.ISLIKE;
    copy.LIKENUM = rank.LIKENUM;
    copy.XH = rank.XH;
    copy.XM = rank.XM;
    copy.XSCJ = rank.XSCJ;
    copy.ZSCJ = rank.ZSCJ;
    return copy;
  }

  /** 源码 ScoreDetailActivity.e.onMenuItemClick → t.c(xlh) → ScoreModel.Z deleteComment；"true" → 重载留言 */
  private onDeleteComment(comment: ScoreCommentInfo): void {
    ScoreHistoryApi.deleteComment(comment.XLH)
      .then((response: ApiResponse<string>) => {
        if (response.code === 1000) {
          return;
        }
        if (response.code !== 0) {
          this.toast(response.message);
          return;
        }
        if (response.data === 'true') {
          this.loadComments(false);
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('ScoreHistory deleteComment fail: ' + error.message);
      });
  }

  private openCommentList(): void {
    router.pushUrl({
      url: 'pages/ScoreCommentPage',
      params: { 'xn': this.xn, 'xq': this.xq, 'kcdm': this.kcdm } as Record<string, Object>
    });
  }

  private openCommentPost(): void {
    router.pushUrl({
      url: 'pages/ScoreCommentPostPage',
      params: { 'xn': this.xn, 'xq': this.xq, 'kcdm': this.kcdm } as Record<string, Object>
    });
  }

  private pushCell(cells: ScoreCellItem[], point: string, name: string): void {
    if (point === '') {
      return;
    }
    const cell: ScoreCellItem = new ScoreCellItem();
    cell.point = point;
    cell.name = name;
    cells.push(cell);
  }

  /** 源码 ScoreDetailAdapter.setPersonalScoreViews：按 XF/JD/PSCJ/QZCJ/QMCJ/BKCJ/CXCJ/YSCJ 顺序 */
  private buildScoreCells(): ScoreCellItem[] {
    const cells: ScoreCellItem[] = [];
    const sid = this.schoolId();
    this.pushCell(cells, this.course.XF, '学分');
    if (sid !== 'HBMZ' && sid !== 'WFYXY' && this.course.JD !== '') {
      this.pushCell(cells, this.course.JD, sid === 'nbu' ? '积点' : '绩点');
    }
    this.pushCell(cells, this.course.PSCJ, '平时成绩');
    this.pushCell(cells, this.course.QZCJ, '期中成绩');
    this.pushCell(cells, this.course.QMCJ, '期末成绩');
    this.pushCell(cells, this.course.BKCJ, '补考成绩');
    this.pushCell(cells, this.course.CXCJ, '重修成绩');
    this.pushCell(cells, this.course.YSCJ, '原始成绩');
    return cells;
  }

  /** 源码 handleAverageScire：Double.parseDouble 后 String.format("%.2f")，异常 "-" */
  private handleAverageScore(value: string): string {
    if (value.trim() === '') {
      return '-';
    }
    const d: number = Number(value);
    if (!Number.isFinite(d)) {
      return '-';
    }
    return d.toFixed(2);
  }

  /** 源码 handleGKL：去掉最后一位转 double；>=1 原样；<1 ×100 保留 2 位加 "%"；异常 "-" */
  private handleGkl(value: string): string {
    try {
      if (value.length === 0) {
        return '-';
      }
      const d: number = Number(value.substring(0, value.length - 1));
      if (!Number.isFinite(d)) {
        return '-';
      }
      if (d >= 1.0) {
        return value;
      }
      return (d * 100).toFixed(2) + '%';
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('ScoreHistory handleGkl fail: ' + be.message);
      return '-';
    }
  }

  /** 源码 handleTopRankScore：空→""；纯数字→"N 分"；否则 parseDouble 后加 " 分"；异常原样 */
  private handleTopRankScore(value: string): string {
    if (value === '') {
      return '';
    }
    try {
      if (/^[0-9]+$/.test(value)) {
        return value + ' 分';
      }
      const d: number = Number(value);
      if (!Number.isFinite(d)) {
        return value;
      }
      return String(d) + ' 分';
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('ScoreHistory handleTopRankScore fail: ' + be.message);
      return value;
    }
  }

  private rankScorePrefix(rank: ScoreDetailRank): string {
    const formatted: string = this.handleTopRankScore(rank.XSCJ);
    const len: number = Math.min(rank.XSCJ.length, formatted.length);
    return formatted.substring(0, len);
  }

  private rankScoreSuffix(rank: ScoreDetailRank): string {
    const formatted: string = this.handleTopRankScore(rank.XSCJ);
    const len: number = Math.min(rank.XSCJ.length, formatted.length);
    return formatted.substring(len);
  }

  private rankBadgeColor(rank: ScoreDetailRank): string {
    if (rank.BJPM === '2') {
      return '#FFD11F';
    }
    if (rank.BJPM === '3') {
      return '#88D9FF';
    }
    return '#FF6161';
  }

  private rankBadgeText(rank: ScoreDetailRank): string {
    if (rank.BJPM === '1' || rank.BJPM === '2' || rank.BJPM === '3') {
      return rank.BJPM;
    }
    return '';
  }

  private distributionNum(value: string): number {
    const parsed: number = this.strictInt(value);
    if (Number.isNaN(parsed) || parsed < 0) {
      return 0;
    }
    return parsed;
  }

  private distributionMax(): number {
    const parsed: number = this.strictInt(this.detail.SUMNUM);
    if (Number.isNaN(parsed) || parsed <= 0) {
      return 100;
    }
    return parsed;
  }

  private avatarSrc(item: ScoreCommentInfo): ResourceStr {
    if (item.AVATAR === '') {
      return $r('app.media.default_avatar');
    }
    return item.AVATAR.startsWith('http') ? item.AVATAR : Constants.SOCKET_HOST + '/' + item.AVATAR;
  }

  /** 源码 framework.util.e.i(PLSJ,"") 相对时间（与 ScoreCommentPage 已考证实现同口径） */
  private formatTime(plsj: string): string {
    const m: RegExpMatchArray | null = plsj.match(/^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2}):(\d{2})/);
    if (m === null) {
      return '';
    }
    const d: Date = new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5]), Number(m[6]));
    const now: Date = new Date();
    if (now.getTime() < d.getTime()) {
      return '';
    }
    if (now.getFullYear() !== d.getFullYear() || now.getMonth() !== d.getMonth() || now.getDate() !== d.getDate()) {
      return m[1] + '-' + m[2] + '-' + m[3];
    }
    const mins: number = Math.floor((now.getTime() - d.getTime()) / 60000);
    if (mins === 0) {
      return String(Math.floor((now.getTime() - d.getTime()) / 1000) % 60) + '秒前';
    }
    if (mins > 0 && mins <= 60) {
      return String(mins) + '分钟前';
    }
    if (mins <= 60 || mins > 120) {
      return m[4] + ':' + m[5];
    }
    return '1小时前';
  }

  // ===================== 列表模式 UI =====================

  @Builder
  listToolbar() {
    Column() {
      Row() {
        Text('＜')
          .fontSize(20)
          .fontColor($r('app.color.common_color_1'))
          .width(34)
          .height(34)
          .textAlign(TextAlign.Center)
          .margin({ left: 15 })
          .onClick(() => {
            router.back();
          })
        Row() {
          Text(this.headerTitle)
            .fontSize(17)
            .fontColor($r('app.color.common_color_1'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 220 })
          if (this.years.length > 0) {
            Image($r('app.media.schedule_down_btn'))
              .width(12)
              .height(12)
              .objectFit(ImageFit.Contain)
              .margin({ left: 5 })
              .rotate({ angle: this.yearExpanded ? 180 : 0 })
          }
        }
        .layoutWeight(1)
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.toggleYearPicker();
        })
        if (this.refreshing) {
          LoadingProgress()
            .width(22)
            .height(22)
            .color($r('app.color.common_color_1'))
            .margin({ right: 14 })
        } else {
          Image($r('app.media.student_score_refresh_icon'))
            .width(22)
            .height(22)
            .objectFit(ImageFit.Contain)
            .margin({ right: 14 })
            .onClick(() => {
              this.onRefreshClick();
            })
        }
      }
      .width('100%')
      .height(45)
      .alignItems(VerticalAlign.Center)
      .backgroundColor($r('app.color.main_bg'))
    }
    .width('100%')
    .backgroundColor($r('app.color.main_bg'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
  }

  /** 源码 g：PopupWindow 年份列表 score3_choose_year_item（居中 padding 15、灰色 #999999） */
  @Builder
  yearDropdown() {
    Column() {
      ForEach(this.years, (year: string, idx: number) => {
        Text(year)
          .fontSize(15)
          .fontColor($r('app.color.common_color_3'))
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding(15)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .onClick(() => {
            this.selectYear(year);
          })
      }, (year: string, idx: number) => year + '_' + idx)
    }
    .width(190)
    .backgroundColor($r('app.color.white'))
    .borderRadius(4)
    .shadow({ radius: 8, color: '#33000000', offsetX: 0, offsetY: 2 })
    .margin({ top: 4 })
    .zIndex(10)
  }

  /** 源码 student_score_list_head：三列大字（XNJD / BJPM / ZYPM）+ 班级/专业排名差值 */
  @Builder
  listHeader() {
    Row() {
      if (this.showPointColumn()) {
        Column() {
          Text(this.scoreInfo.XNJD)
            .fontSize(32)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ybg_white'))
            .textAlign(TextAlign.Center)
            .width('100%')
          Row()
            .height(16)
            .margin({ top: 2 })
          Text(this.scorePointLabel())
            .fontSize(16)
            .fontColor($r('app.color.ybg_white'))
            .textAlign(TextAlign.Center)
            .width('100%')
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
      }
      Column() {
        Text(this.scoreInfo.BJPM)
          .fontSize(32)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ybg_white'))
          .textAlign(TextAlign.Center)
          .width('100%')
        Row() {
          Image(this.deltaNegative(this.scoreInfo.BJPMSJ) ? $r('app.media.student_score_rise')
            : $r('app.media.student_score_down'))
            .width(12)
            .height(12)
            .objectFit(ImageFit.Contain)
          Text(this.deltaText(this.scoreInfo.BJPMSJ))
            .fontSize(14)
            .fontColor(this.deltaNegative(this.scoreInfo.BJPMSJ) ? '#95FF58' : $r('app.color.score_rank_red'))
            .margin({ left: 5 })
        }
        .visibility(this.deltaValid(this.scoreInfo.BJPMSJ) ? Visibility.Visible : Visibility.Hidden)
        .alignItems(VerticalAlign.Center)
        .margin({ top: 2 })
        Text('班级排名')
          .fontSize(16)
          .fontColor($r('app.color.ybg_white'))
          .textAlign(TextAlign.Center)
          .width('100%')
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
      Column() {
        Text(this.scoreInfo.ZYPM)
          .fontSize(32)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ybg_white'))
          .textAlign(TextAlign.Center)
          .width('100%')
        Row() {
          Image(this.deltaNegative(this.scoreInfo.ZYPMSJ) ? $r('app.media.student_score_rise')
            : $r('app.media.student_score_down'))
            .width(12)
            .height(12)
            .objectFit(ImageFit.Contain)
          Text(this.deltaText(this.scoreInfo.ZYPMSJ))
            .fontSize(14)
            .fontColor(this.deltaNegative(this.scoreInfo.ZYPMSJ) ? '#95FF58' : $r('app.color.score_rank_red'))
            .margin({ left: 5 })
        }
        .visibility(this.deltaValid(this.scoreInfo.ZYPMSJ) ? Visibility.Visible : Visibility.Hidden)
        .alignItems(VerticalAlign.Center)
        .margin({ top: 2 })
        Text('专业排名')
          .fontSize(16)
          .fontColor($r('app.color.ybg_white'))
          .textAlign(TextAlign.Center)
          .width('100%')
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .padding(15)
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.ybg_blue'))
    .onClick(() => {
      if (this.headerClickable()) {
        this.openGradeReport(this.currentYear, '');
      }
    })
  }

  /** 源码 S2：学期头（student_score_item_head）+ 课程列表（student_score_item）白色圆角卡片 */
  @Builder
  semesterBlock(year: YearScoreInfo) {
    Column() {
      Column() {
        Text(year.XN + '学年 第' + year.XQ + '学期')
          .fontSize(14)
          .fontColor($r('app.color.common_color_1'))
          .textAlign(TextAlign.Center)
          .width('100%')
          .margin({ bottom: 8 })
        if (this.showSemesterPoint()) {
          Row() {
            Text(this.semesterPointText(year))
              .fontSize(13)
              .fontColor($r('app.color.ybg_white'))
            Image($r('app.media.student_score_right2'))
              .width(12)
              .height(12)
              .objectFit(ImageFit.Contain)
              .margin({ left: 5 })
          }
          .padding({ left: 10, right: 10, top: 3, bottom: 3 })
          .backgroundColor($r('app.color.ybg_blue'))
          .borderRadius(6)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.openGradeReport(year.XN, year.XQ);
          })
        }
      }
      .width('100%')
      .padding(15)
      .alignItems(HorizontalAlign.Center)
      Column() {
        ForEach(year.CJLB, (course: CourseScoreInfo, cIdx: number) => {
          this.courseRow(course, year)
          if (cIdx < year.CJLB.length - 1) {
            Divider()
              .color($r('app.color.common_color_5'))
              .strokeWidth(0.5)
              .width('100%')
          }
        }, (course: CourseScoreInfo, cIdx: number) => year.XN + '_' + year.XQ + '_' + cIdx)
      }
      .width('100%')
    }
    .width('100%')
    .backgroundColor($r('app.color.white'))
    .borderRadius(12)
    .clip(true)
    .margin({ bottom: 8 })
  }

  @Builder
  courseRow(course: CourseScoreInfo, year: YearScoreInfo) {
    Row() {
      Text(course.KCMC)
        .fontSize(15)
        .fontColor($r('app.color.common_color_1'))
        .layoutWeight(1)
      if (course.SFYD === '0') {
        Text() {
          Span(this.courseScorePrefix(course)).fontColor($r('app.color.common_color_3'))
          Span(this.courseScoreValue(course)).fontColor($r('app.color.common_color_7'))
        }
        .fontSize(14)
        .margin({ left: 10 })
      } else {
        Image($r('app.media.student_score_new'))
          .width(20)
          .height(20)
          .objectFit(ImageFit.Contain)
          .margin({ left: 10 })
      }
    }
    .width('100%')
    .padding(15)
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.white'))
    .onClick(() => {
      this.openCourseDetail(course, year);
    })
  }

  @Builder
  listBody() {
    Scroll() {
      Column() {
        if (this.hasScore) {
          if (this.headerVisible()) {
            this.listHeader()
          }
          Column() {
            ForEach(this.scoreInfo.XQCJLB, (year: YearScoreInfo, yIdx: number) => {
              this.semesterBlock(year)
            }, (year: YearScoreInfo, yIdx: number) => year.XN + '_' + year.XQ + '_' + yIdx)
          }
          .width('100%')
          .padding({ left: 10, right: 10, top: 10, bottom: 10 })
        }
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .backgroundColor($r('app.color.ybg_blue'))
  }

  /** 源码 setContentView student_score_list 底部：background student_score_list_bg + ViewPager 评语 + 提示/时间 */
  @Builder
  listFooter() {
    Column() {
      if (this.showRemarks && this.remarks.length > 0) {
        this.remarkSwiper()
      }
      Text('此数据仅供参考，以教务系统为准。')
        .fontSize(12)
        .fontColor($r('app.color.ybg_white'))
        .width('100%')
      Text('上次统计时间：' + this.timeUpdate)
        .fontSize(12)
        .fontColor($r('app.color.ybg_white'))
        .width('100%')
      Text('距离下次统计更新时间还有：' + this.timeNext)
        .fontSize(12)
        .fontColor($r('app.color.ybg_white'))
        .width('100%')
    }
    .width('100%')
    .padding({ left: 15, right: 15, top: 33, bottom: 5 + this.avoidAreaBottomVp })
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('app.color.ybg_blue'))
    .backgroundImage($r('app.media.student_score_list_bg'))
    .backgroundImageSize(ImageSize.Cover)
  }

  /** 源码 fragment_score_comment_list：圆角 8vp #4B4B4B，标题“班主任评语：”+关闭图标，内容白字 14fp */
  @Builder
  remarkSwiper() {
    Swiper() {
      ForEach(this.remarks, (remark: string, idx: number) => {
        Column() {
          Row() {
            Text('班主任评语：')
              .fontSize(17)
              .fontColor($r('app.color.ybg_white'))
            Image($r('app.media.code_close'))
              .width(18)
              .height(18)
              .objectFit(ImageFit.Contain)
              .onClick(() => {
                this.showRemarks = false;
              })
          }
          .width('100%')
          .justifyContent(FlexAlign.SpaceBetween)
          .alignItems(VerticalAlign.Top)
          Scroll() {
            Text(remark)
              .fontSize(14)
              .fontColor($r('app.color.ybg_white'))
              .lineHeight(22)
              .width('100%')
          }
          .layoutWeight(1)
          .width('100%')
          .margin({ top: 6 })
          .scrollBar(BarState.Off)
          .align(Alignment.TopStart)
        }
        .width('100%')
        .height('100%')
        .padding(6)
        .backgroundColor('#4B4B4B')
        .borderRadius(8)
      }, (remark: string, idx: number) => 'remark_' + idx)
    }
    .width('100%')
    .height(120)
    .margin({ bottom: 12 })
    .indicator(false)
    .loop(false)
  }

  @Builder
  listRoot() {
    Column() {
      this.listToolbar()
      Stack({ alignContent: Alignment.Top }) {
        if (this.listState === 'content' && this.hasScore) {
          Column() {
            Stack({ alignContent: Alignment.TopEnd }) {
              this.listBody()
              if (this.remarks.length > 0 && !this.showRemarks) {
                Image($r('app.media.student_score_message'))
                  .width(40)
                  .height(40)
                  .objectFit(ImageFit.Contain)
                  .margin({ top: 150, right: 16 })
                  .onClick(() => {
                    this.showRemarks = true;
                  })
              }
            }
            .width('100%')
            .layoutWeight(1)
            this.listFooter()
          }
          .width('100%')
          .height('100%')
        } else if (this.listState === 'loading') {
          Column() {
            LoadingView()
          }
          .width('100%')
          .height('100%')
        } else if (this.listState === 'empty' || this.listState === 'emptyScore') {
          Column() {
            EmptyView({ tipText: this.listState === 'emptyScore' ? '当前学期暂无成绩' : '暂无成绩数据' })
          }
          .width('100%')
          .height('100%')
        } else {
          Column() {
            EmptyView({ tipText: '网络异常，请稍后重试' })
          }
          .width('100%')
          .height('100%')
        }
        if (this.yearExpanded) {
          this.yearDropdown()
        }
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.main_bg'))
  }

  // ===================== 详情模式 UI =====================

  /** 源码 T1：toolbar_normal 改蓝底 ybg_blue、标题“单科成绩详情”白字、返回白色图标 */
  @Builder
  detailToolbar() {
    Column() {
      Row() {
        Image($r('app.media.nav_back_btn_white'))
          .width(24)
          .height(24)
          .objectFit(ImageFit.Contain)
          .margin({ left: 15 })
          .onClick(() => {
            router.back();
          })
        Text('单科成绩详情')
          .fontSize(17)
          .fontColor($r('app.color.ybg_white'))
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
        Row()
          .width(24)
          .height(24)
          .margin({ right: 15 })
      }
      .width('100%')
      .height(45)
      .alignItems(VerticalAlign.Center)
      .backgroundColor($r('app.color.ybg_blue'))
    }
    .width('100%')
    .backgroundColor($r('app.color.ybg_blue'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
  }

  @Builder
  sectionTitle(title: string) {
    Column() {
      Divider()
        .color($r('app.color.common_color_5'))
        .strokeWidth(0.5)
        .width('100%')
      Text(title)
        .fontSize(14)
        .fontColor($r('app.color.common_color_1'))
        .width('100%')
        .padding(15)
    }
    .width('100%')
    .backgroundColor($r('app.color.main_bg'))
  }

  /** 源码 student_score_detail_item_1：课程蓝色头 + 成绩网格 + 整体统计 */
  @Builder
  personalCard() {
    Column() {
      if (this.schoolId() === 'HBMZ') {
        Text('*此数据仅供参考')
          .fontSize(13)
          .fontColor('#666666')
          .width('100%')
          .padding({ left: 15, right: 15, top: 4, bottom: 4 })
          .backgroundColor($r('app.color.ybg_blue'))
      }
      Row() {
        Text('课程')
          .fontSize(14)
          .fontColor($r('app.color.ybg_white'))
        Text('综合成绩')
          .fontSize(14)
          .fontColor($r('app.color.ybg_white'))
          .layoutWeight(1)
          .textAlign(TextAlign.End)
          .margin({ right: 20 })
      }
      .width('100%')
      .padding({ left: 15, right: 15, top: 26 })
      .backgroundColor($r('app.color.ybg_blue'))
      .alignItems(VerticalAlign.Center)
      Row() {
        Text(this.course.KCMC)
          .fontSize(18)
          .fontColor($r('app.color.ybg_white'))
          .layoutWeight(1)
        Text(this.course.XSCJ === '' ? '-' : this.course.XSCJ)
          .fontSize(49)
          .fontColor($r('app.color.ybg_white'))
          .padding({ left: 20, right: 20 })
      }
      .width('100%')
      .padding({ left: 15, right: 15, bottom: 15 })
      .backgroundColor($r('app.color.ybg_blue'))
      .alignItems(VerticalAlign.Center)
      Column()
        .width('100%')
        .height(15)
        .backgroundColor($r('app.color.main_bg'))
      if (this.scoreCells.length > 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.scoreCells, (cell: ScoreCellItem, index: number) => {
            Row() {
              Column() {
                Text(cell.point)
                  .fontSize(18)
                  .fontColor($r('app.color.common_color_1'))
                  .textAlign(TextAlign.Center)
                  .width('100%')
                Text(cell.name)
                  .fontSize(14)
                  .fontColor($r('app.color.common_color_3'))
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .margin({ top: 2 })
              }
              .layoutWeight(1)
              .padding({ bottom: 15 })
              .alignItems(HorizontalAlign.Center)
              if (index % 4 !== 3) {
                Divider()
                  .vertical(true)
                  .height(44)
                  .strokeWidth(0.5)
                  .color($r('app.color.divider_grey'))
              }
            }
            .width('25%')
            .alignItems(VerticalAlign.Top)
            .backgroundColor($r('app.color.main_bg'))
          }, (cell: ScoreCellItem, index: number) => cell.name + '_' + index)
        }
        .width('100%')
        .backgroundColor($r('app.color.main_bg'))
      }
      Column() {
        Divider()
          .color($r('app.color.common_color_5'))
          .strokeWidth(0.5)
          .width('100%')
        Text('该科成绩整体统计(本班级)')
          .fontSize(14)
          .fontColor($r('app.color.common_color_1'))
          .width('100%')
          .padding(15)
        Divider()
          .color($r('app.color.common_color_5'))
          .strokeWidth(0.5)
          .width('100%')
        this.statsSection()
      }
      .width('100%')
      .backgroundColor($r('app.color.main_bg'))
    }
    .width('100%')
  }

  /** 源码 student_score_detail_whole：平均分/最高分/挂科率/本人排名（HNSY 隐藏本人排名列） */
  @Builder
  statsSection() {
    Column() {
      Row() {
        Row() {
          Text('平均分')
            .fontSize(15)
            .fontColor($r('app.color.common_color_3'))
          Text(this.detail.AVGSCORE === '' ? '-' : this.handleAverageScore(this.detail.AVGSCORE))
            .fontSize(15)
            .fontColor($r('app.color.common_color_7'))
            .margin({ left: 20 })
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)
        Row() {
          Text('最高分')
            .fontSize(15)
            .fontColor($r('app.color.common_color_3'))
          Text(this.detail.MAXSCORE === '' ? '-' : this.detail.MAXSCORE)
            .fontSize(15)
            .fontColor($r('app.color.common_color_7'))
            .margin({ left: 20 })
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding({ top: 15, bottom: 15 })
      Divider()
        .color($r('app.color.common_color_5'))
        .strokeWidth(0.5)
        .width('100%')
      Row() {
        Row() {
          Text('挂科率')
            .fontSize(15)
            .fontColor($r('app.color.common_color_3'))
          Text(this.detail.GKL === '' ? '-' : this.handleGkl(this.detail.GKL))
            .fontSize(15)
            .fontColor($r('app.color.common_color_7'))
            .margin({ left: 20 })
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)
        Row() {
          Text('本人排名')
            .fontSize(15)
            .fontColor($r('app.color.common_color_3'))
          Text(this.detail.BJPM === '' ? '-' : this.detail.BJPM)
            .fontSize(15)
            .fontColor($r('app.color.common_color_7'))
            .margin({ left: 20 })
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)
        .visibility(this.schoolId() === 'HNSY' ? Visibility.Hidden : Visibility.Visible)
      }
      .width('100%')
      .padding({ top: 15, bottom: 15 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 15, right: 15 })
    .backgroundColor($r('app.color.ybg_white'))
  }

  /** 源码 student_score_detail_rank_item：名次徽章（1红 2黄 3蓝）+ 姓名/匿名图 + 分数 + 点赞 */
  @Builder
  rankRow(rank: ScoreDetailRank) {
    Row() {
      Row() {
        Text(this.rankBadgeText(rank))
          .fontSize(14)
          .fontColor($r('app.color.ybg_white'))
          .textAlign(TextAlign.Center)
      }
      .width(24)
      .height(24)
      .borderRadius(8)
      .backgroundColor(this.rankBadgeColor(rank))
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      Row() {
        if (rank.XM === '***') {
          Image($r('app.media.student_score_no_name'))
            .width(24)
            .height(24)
            .objectFit(ImageFit.Contain)
        } else {
          Text(rank.XM)
            .fontSize(15)
            .fontColor($r('app.color.common_color_1'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Center)
        }
      }
      .width(80)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      Text() {
        Span(this.rankScorePrefix(rank)).fontColor($r('app.color.ybg_blue'))
        Span(this.rankScoreSuffix(rank)).fontColor($r('app.color.common_color_3'))
      }
      .fontSize(15)
      .layoutWeight(1)
      .padding({ left: 15, right: 15 })
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      Row() {
        Image(rank.ISLIKE === '0' ? $r('app.media.student_score_no_like') : $r('app.media.student_score_like'))
          .width(20)
          .height(20)
          .objectFit(ImageFit.Contain)
        Text(rank.LIKENUM)
          .fontSize(10)
          .fontColor(rank.ISLIKE === '0' ? $r('app.color.common_color_3') : $r('app.color.ybg_blue'))
          .maxLines(1)
          .margin({ left: 2 })
      }
      .width(35)
      .height(35)
      .justifyContent(FlexAlign.End)
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.onLikeClick(rank);
      })
    }
    .width('100%')
    .padding(15)
    .backgroundColor($r('app.color.ybg_white'))
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  distributionSection() {
    Column() {
      this.sectionTitle('该科成绩分布(本班级)')
      ForEach(this.distributionList, (item: ScoreDetailDistribution, idx: number) => {
        Column() {
          this.distributionRow(item)
        }
        .width('100%')
        .padding({ left: 15, right: 15, top: 7, bottom: 7 })
      }, (item: ScoreDetailDistribution, idx: number) => item.QJ + '_' + idx)
    }
    .width('100%')
    .backgroundColor($r('app.color.ybg_white'))
  }

  /** 源码 student_score_detail_distribution_item：QJ + 进度条 + NUM */
  @Builder
  distributionRow(item: ScoreDetailDistribution) {
    Row() {
      Text(item.QJ)
        .fontSize(14)
        .fontColor($r('app.color.common_color_1'))
        .width(70)
      Progress({ value: this.distributionNum(item.NUM), total: this.distributionMax(), type: ProgressType.Linear })
        .layoutWeight(1)
        .height(6)
        .color($r('app.color.ybg_blue'))
        .backgroundColor($r('app.color.common_color_5'))
      Text(item.NUM)
        .fontSize(15)
        .fontColor($r('app.color.common_color_7'))
        .width(20)
        .margin({ left: 15 })
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding(15)
    .backgroundColor($r('app.color.ybg_white'))
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  commentsHeader() {
    Row() {
      Text('留言栏')
        .fontSize(14)
        .fontColor($r('app.color.common_color_1'))
        .layoutWeight(1)
      Row() {
        Text('查看全部' + this.detail.PLSL + '条留言')
          .fontSize(14)
          .fontColor($r('app.color.common_color_3'))
        Image($r('app.media.student_score_right'))
          .width(12)
          .height(12)
          .objectFit(ImageFit.Contain)
          .margin({ left: 5 })
      }
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.openCommentList();
      })
    }
    .width('100%')
    .padding(15)
    .backgroundColor($r('app.color.main_bg'))
    .alignItems(VerticalAlign.Center)
  }

  /** 源码 student_score_detail_comment_item：头像 34vp + 姓名/相对时间 + 正文 */
  @Builder
  commentRow(comment: ScoreCommentInfo) {
    Row() {
      Image(this.avatarSrc(comment))
        .width(34)
        .height(34)
        .borderRadius(17)
        .objectFit(ImageFit.Cover)
        .alt($r('app.media.default_avatar'))
      Column() {
        Row() {
          Text(comment.XM)
            .fontSize(17)
            .fontColor($r('app.color.common_color_1'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Text(this.formatTime(comment.PLSJ))
            .fontSize(12)
            .fontColor($r('app.color.common_color_4'))
            .maxLines(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        Text(comment.PLNR)
          .fontSize(14)
          .fontColor($r('app.color.common_color_2'))
          .lineHeight(21)
          .width('100%')
          .margin({ top: 3 })
      }
      .layoutWeight(1)
      .margin({ left: 15 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(15)
    .backgroundColor($r('app.color.ybg_white'))
    .alignItems(VerticalAlign.Top)
  }

  /** 源码 SwipeMenuItem：ybg_red 背景、宽 90、白色 18sp “删除” */
  @Builder
  deleteSwipeButton(comment: ScoreCommentInfo) {
    Row() {
      Text('删除')
        .fontSize(18)
        .fontColor($r('app.color.ybg_white'))
    }
    .width(90)
    .height('100%')
    .backgroundColor($r('app.color.ybg_red'))
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.onDeleteComment(comment);
    })
  }

  @Builder
  commentEmpty() {
    Column() {
      Image($r('app.media.student_score_comment_bg'))
        .width(180)
        .objectFit(ImageFit.Contain)
        .margin(25)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.main_bg'))
  }

  /** 源码 student_score_detail_foot：高 60 居中“给同学留言”+ message 图标 */
  @Builder
  replyFooter() {
    Row() {
      Image($r('app.media.student_score_message'))
        .width(18)
        .height(18)
        .objectFit(ImageFit.Contain)
      Text('给同学留言')
        .fontSize(17)
        .fontColor($r('app.color.common_color_7'))
        .margin({ left: 10 })
    }
    .width('100%')
    .height(60)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.main_bg'))
    .onClick(() => {
      this.openCommentPost();
    })
  }

  @Builder
  detailRoot() {
    Column() {
      this.detailToolbar()
      if (this.detailState === 'loading') {
        Column() {
          LoadingView()
        }
        .width('100%')
        .layoutWeight(1)
      } else if (this.detailState === 'error') {
        Column() {
          EmptyView({ tipText: this.detailError })
        }
        .width('100%')
        .layoutWeight(1)
      } else if (this.detailState === 'empty') {
        Column() {
          EmptyView({ tipText: this.detailError === '' ? '课程信息缺失' : this.detailError })
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        List() {
          ListItem() {
            this.personalCard()
          }
          if (this.schoolId() !== 'HNSY') {
            ListItem() {
              this.sectionTitle('成绩排名TOP3(本班级)')
            }
            ForEach(this.rankList, (rank: ScoreDetailRank, rIdx: number) => {
              ListItem() {
                this.rankRow(rank)
              }
            }, (rank: ScoreDetailRank, rIdx: number) => rank.XH + '_' + rIdx)
          }
          ListItem() {
            this.distributionSection()
          }
          ListItem() {
            this.commentsHeader()
          }
          if (this.commentList.length === 0) {
            ListItem() {
              this.commentEmpty()
            }
          } else {
            ForEach(this.commentList, (comment: ScoreCommentInfo, cIdx: number) => {
              ListItem() {
                this.commentRow(comment)
              }
              .swipeAction({
                end: {
                  builder: () => {
                    this.deleteSwipeButton(comment)
                  },
                  actionAreaDistance: 90
                }
              })
            }, (comment: ScoreCommentInfo, cIdx: number) => comment.XLH + '_' + cIdx)
          }
          ListItem() {
            this.replyFooter()
          }
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .backgroundColor($r('app.color.main_bg'))
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.main_bg'))
  }

  // ===================== 弹窗 UI =====================

  /** 源码 student_score_scratch_card + ScratchCard：底层文字 #97D0F2，Canvas 灰层 #c0c0c0 可刮 */
  @Builder
  scratchDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Stack({ alignContent: Alignment.Top }) {
        Image($r('app.media.student_score_card'))
          .width(110)
          .objectFit(ImageFit.Contain)
        Column() {
          Row() {
            Image($r('app.media.student_score_cancel'))
              .width(22)
              .height(22)
              .objectFit(ImageFit.Contain)
              .onClick(() => {
                this.closeScratch();
              })
          }
          .width('100%')
          .justifyContent(FlexAlign.End)
          .padding({ top: 8, right: 8 })
          Text(this.scratchCourseName)
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.common_color_7'))
            .textAlign(TextAlign.Center)
            .width('100%')
            .margin({ top: 6 })
          Column() {
            Stack() {
              Column() {
                Text(this.scratchScore)
                  .fontSize(this.scratchSub === '' ? 25 : 45)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#97D0F2')
                  .textAlign(TextAlign.Center)
                  .width('100%')
                if (this.scratchSub !== '') {
                  Text(this.scratchSub)
                    .fontSize(15)
                    .fontColor('#97D0F2')
                    .textAlign(TextAlign.Center)
                    .width('100%')
                    .margin({ top: 8 })
                }
              }
              .width('100%')
              .height('100%')
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center)
              .backgroundColor('#F2F2F2')
              Canvas(this.scratchCtx)
                .width('100%')
                .height('100%')
                .backgroundColor(Color.Transparent)
                .onReady(() => {
                  this.initScratchCanvas();
                })
                .onTouch((event: TouchEvent) => {
                  this.onScratchTouch(event);
                })
                .visibility(this.scratchClean ? Visibility.Hidden : Visibility.Visible)
            }
            .width('100%')
            .height(150)
            .clip(true)
            .borderRadius(8)
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 12, bottom: 4 })
          .backgroundColor($r('app.color.white'))
          Row() {
            Text(this.scratchClean ? '查看详情' : '请先刮卡')
              .fontSize(15)
              .fontColor($r('app.color.common_color_3'))
            if (this.scratchClean) {
              Image($r('app.media.student_score_right3'))
                .width(14)
                .height(14)
                .objectFit(ImageFit.Contain)
                .margin({ left: 6 })
            }
          }
          .width('100%')
          .height(55)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .visibility(this.scratchClean && (this.schoolId() === 'JXGY' || this.schoolId() === 'HBMZ')
            ? Visibility.Hidden : Visibility.Visible)
          .onClick(() => {
            this.openDetailFromScratch();
          })
        }
        .width('100%')
        .margin({ top: 35 })
        .backgroundColor($r('app.color.white'))
        .borderRadius(8)
        .padding({ bottom: 4 })
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#99000000')
  }

  /** 源码 student_score_share：点赞 STATUS=10 时弹“马上安利 / 拒绝”（原实现两按钮仅埋点+关闭） */
  @Builder
  shareDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        Stack({ alignContent: Alignment.Top }) {
          Image($r('app.media.student_score_title'))
            .width(200)
            .objectFit(ImageFit.Contain)
          Row() {
            Image($r('app.media.student_score_cancel'))
              .width(22)
              .height(22)
              .objectFit(ImageFit.Contain)
              .onClick(() => {
                this.showShareDialog = false;
              })
          }
          .width('100%')
          .justifyContent(FlexAlign.End)
          .padding({ right: 8, top: 8 })
          .zIndex(1)
          Column() {
            Text('这么方便查成绩的小奕')
              .fontSize(16)
              .fontColor($r('app.color.common_color_1'))
              .textAlign(TextAlign.Center)
              .margin({ top: 140 })
            Text('推荐给同学使用呗~')
              .fontSize(16)
              .fontColor($r('app.color.common_color_1'))
              .textAlign(TextAlign.Center)
              .margin({ top: 8 })
            Row() {
              Row() {
                Text('马上安利')
                  .fontSize(16)
                  .fontColor($r('app.color.ybg_white'))
              }
              .layoutWeight(1)
              .height(40)
              .justifyContent(FlexAlign.Center)
              .alignItems(VerticalAlign.Center)
              .backgroundColor($r('app.color.ybg_blue'))
              .borderRadius(4)
              .onClick(() => {
                this.showShareDialog = false;
              })
              Row() {
                Text('拒绝')
                  .fontSize(16)
                  .fontColor($r('app.color.common_color_3'))
              }
              .layoutWeight(1)
              .height(40)
              .justifyContent(FlexAlign.Center)
              .alignItems(VerticalAlign.Center)
              .backgroundColor($r('app.color.common_color_6'))
              .borderRadius(4)
              .margin({ left: 10 })
              .onClick(() => {
                this.showShareDialog = false;
              })
            }
            .width('100%')
            .padding({ left: 15, right: 15, bottom: 15 })
            .margin({ top: 24 })
          }
          .width('100%')
        }
        .width('100%')
        .backgroundColor($r('app.color.white'))
        .borderRadius(8)
        .clip(true)
      }
      .width('88%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#99000000')
  }

  build() {
    Stack() {
      if (this.isDetailMode) {
        this.detailRoot()
      } else {
        this.listRoot()
      }
      if (this.scratchVisible) {
        this.scratchDialog()
      }
      if (this.showShareDialog) {
        this.shareDialog()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.main_bg'))
  }
}
