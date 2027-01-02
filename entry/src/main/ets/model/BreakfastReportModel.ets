/**
 * 早餐打卡主页面（班级排行 H5）路由/视图模型 — 源码 1:1。
 *
 * 【源码证据】temp/jadx_final/sources/com/lysoft/android/lyyd/student_report/breakfastReport/view/BreakfastReportActvity.java
 *   - L26-L35：h=MainActivityPresenter(c.c.a)、i=MultiStateView、j=AppInfo、n=report_web WebView、o=标题 TextView。
 *   - L164-L167：H0()="breakfast_rank"（基类页面 key，无 UI 行为，仅登记以对照源码）。
 *   - L169-L172：J1()=R.layout.student_report_layout_main（toolbar_normal + student_report_part_main：
 *       MultiStateView(id=common_multi_state_view) 内嵌 report_web WebView，见 res/layout/student_report_layout_main.xml）。
 *   - L174-L183：T1(g)：标题 = appInfo==null ? "早餐排行" : appInfo.getYYMC()；
 *       appInfo!=null && !TextUtils.isEmpty(OPENAPPLICATION) && "1".equals(OPENAPPLICATION) → 右上"关闭"。
 *   - L116-L120 / L130-L134：JS 桥跳转 PersonalActivity(1874) / TotalRankActivity(1875)，均 putExtra("appInfo", j)。
 *   - L211-L221：onActivityResult(1874|1875, RESULT_OK=-1) → finish()。
 * HAP 路由约定（现有 BreakfastRankPage.readRouteParams L64-L79）：appInfo 字段摊平为 yyMC/openApplication。
 */

/** 路由参数键（沿用 HAP 既有摊平键，对齐 BreakfastRankPage L71/L75 读取的键名） */
export class BreakfastReportRouteKey {
  static readonly YY_MC: string = 'yyMC';
  static readonly OPEN_APPLICATION: string = 'openApplication';
  /** 源码 T1 L177：appInfo==null 时的默认标题 */
  static readonly DEFAULT_TITLE: string = '早餐排行';
  /** 源码 T1 L179："1".equals(appInfo.getOPENAPPLICATION()) 才显示关闭 */
  static readonly OPEN_VALUE: string = '1';
}

/** 解析后的 AppInfo 相关入参（源码 T1 L174-L183；子页 Intent.putExtra("appInfo") L118、L132） */
export class BreakfastReportRouteParams {
  yyMC: string = '';
  openApplication: string = '';

  /** 源码 L177：appInfo==null ? "早餐排行" : appInfo.getYYMC()（HAP 无对象入参，以 yyMC 非空等价） */
  title(): string {
    return this.yyMC === '' ? BreakfastReportRouteKey.DEFAULT_TITLE : this.yyMC;
  }

  /** 源码 L179-L182：OPENAPPLICATION=="1" 才有右上"关闭" */
  showClose(): boolean {
    return this.openApplication === BreakfastReportRouteKey.OPEN_VALUE;
  }

  /** 源码 L118/L132：Intent.putExtra("appInfo", j) → 子页读摊平键（BreakfastRankPage L64-L79） */
  childParams(): Record<string, Object> {
    const params: Record<string, Object> = {};
    params[BreakfastReportRouteKey.YY_MC] = this.yyMC;
    params[BreakfastReportRouteKey.OPEN_APPLICATION] = this.openApplication;
    return params;
  }
}

/** 路由入参读取：源码 L198 getIntent().getSerializableExtra("appInfo")；宫格入口无此对象 → 默认值 */
export class BreakfastReportRoute {
  static parse(params: Record<string, Object> | undefined): BreakfastReportRouteParams {
    const result: BreakfastReportRouteParams = new BreakfastReportRouteParams();
    if (params === undefined || params === null) {
      return result;
    }
    const yymc: Object | undefined = params[BreakfastReportRouteKey.YY_MC];
    if (typeof yymc === 'string' && (yymc as string) !== '') {
      result.yyMC = yymc as string;
    }
    const open: Object | undefined = params[BreakfastReportRouteKey.OPEN_APPLICATION];
    if (typeof open === 'string' && (open as string) === BreakfastReportRouteKey.OPEN_VALUE) {
      result.openApplication = BreakfastReportRouteKey.OPEN_VALUE;
    }
    return result;
  }
}

/** HAP 页面路由目标（源码 PersonalActivity.class / TotalRankActivity.class，L117/L131） */
export class BreakfastReportNav {
  static readonly PERSONAL: string = 'pages/BreakfastPersonalPage';
  static readonly TOTAL_RANK: string = 'pages/BreakfastRankPage';
}

/** WebView loadUrl 请求头（源码 MyWebViewSetting.a L60-L71 注入的 headerKey/headerValue） */
export interface BreakfastReportHeader {
  headerKey: string;
  headerValue: string;
}

/** loadUrl 目标 + 免登头 + 会话是否就绪（源码 student_report/a.java L48-L73） */
export class BreakfastReportWebRequest {
  url: string = '';
  headers: BreakfastReportHeader[] = [];
  /** false = 源码 a.java L50-L52 strE 为空提前 return，未调用 loadUrl */
  sessionReady: boolean = false;
}
