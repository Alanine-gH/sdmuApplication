/**
 * OA 议题（oa/issue）模块模型 — [oa-issue-worker]
 * 源码 com.lysoft.android.lyyd.oa.issue.entity.* Gson 字段 1:1，嵌套按项目惯例拍平为顶层类：
 *   IssueList.java   {rows: List<RowsBean>, total: int}
 *     RowsBean       {data: List<DataBean>, name: String, type: String}
 *     DataBean       {CXRY_SHOW, HYDD, HYSJ, ISOPEN, REPORT_STATUS, STATUS, SUBJECT, WF_ORUNID, YTLX_SHOW, ZCY}
 *   IssueDetail.java {BZ, CXRY, HYDD, HYSJ, REPORT_STATUS, SPJZSJ, STATUS, SUBJECT, WF_ORUNID, YTLX_SHOW,
 *                     data: DataBean}
 *     DataBean       {rows: List<RowsBean>, total: int}
 *     RowsBean       {JZQK, LXRY_SHOW, PXH, SXSJ, TCBM, WF_ORUNID, YTMC, ZT}
 *   Notification.java {rows: List<RowsBean>, total: int}
 *     RowsBean       {data: List<DataBean>, type: String}
 *     DataBean       {CXRY_SHOW, HYDD, HYSJ, ISOPEN, JSSJ, LXRY, REPORT_STATUS, STATUS, SUBJECT, WF_ORUNID,
 *                     YTLX_SHOW, ZCY}
 *   ChangeState.java {success: String}
 * 服务端 null 字段按 Gson 默认落空串/空数组（页面按空串渲染，不编造默认值）。
 */

/** 源码 IssueList.RowsBean.DataBean（议题列表子项：adapter/a.java getChildView 逐字段绑定） */
export class IssueListData {
  CXRY_SHOW: string = '';
  HYDD: string = '';
  HYSJ: string = '';
  ISOPEN: string = '';
  REPORT_STATUS: string = '';
  STATUS: string = '';
  SUBJECT: string = '';
  WF_ORUNID: string = '';
  YTLX_SHOW: string = '';
  ZCY: string = '';
}

/** 源码 IssueList.RowsBean（议题分组：ExpandableListView 组头 name + 子项 data） */
export class IssueListRow {
  data: IssueListData[] = [];
  name: string = '';
  type: string = '';
}

/** 源码 IssueList（R_S017_B073 → {rows, total}） */
export class IssueList {
  rows: IssueListRow[] = [];
  total: number = 0;
}

/** 源码 IssueDetail.DataBean.RowsBean（议题汇总单行：Fragment f.getView 逐字段绑定） */
export class IssueDetailRow {
  JZQK: string = '';
  LXRY_SHOW: string = '';
  PXH: string = '';
  SXSJ: string = '';
  TCBM: string = '';
  WF_ORUNID: string = '';
  YTMC: string = '';
  ZT: string = '';
}

/** 源码 IssueDetail.DataBean（rows + total） */
export class IssueDetailData {
  rows: IssueDetailRow[] = [];
  total: number = 0;
}

/** 源码 IssueDetail（R_S017_B074 → 详情头 + data.rows 汇总单） */
export class IssueDetail {
  BZ: string = '';
  CXRY: string = '';
  HYDD: string = '';
  HYSJ: string = '';
  REPORT_STATUS: string = '';
  SPJZSJ: string = '';
  STATUS: string = '';
  SUBJECT: string = '';
  WF_ORUNID: string = '';
  YTLX_SHOW: string = '';
  data: IssueDetailData = new IssueDetailData();
}

/** 源码 Notification.RowsBean.DataBean（议题通知行：IssueNotificationActivity.d.getView 绑定字段） */
export class NotificationData {
  CXRY_SHOW: string = '';
  HYDD: string = '';
  HYSJ: string = '';
  ISOPEN: string = '';
  JSSJ: string = '';
  LXRY: string = '';
  REPORT_STATUS: string = '';
  STATUS: string = '';
  SUBJECT: string = '';
  WF_ORUNID: string = '';
  YTLX_SHOW: string = '';
  ZCY: string = '';
}

/** 源码 Notification.RowsBean（分页响应仅取 rows[0].data） */
export class NotificationRow {
  data: NotificationData[] = [];
  type: string = '';
}

/** 源码 Notification（R_S017_B087 → {rows, total}） */
export class Notification {
  rows: NotificationRow[] = [];
  total: number = 0;
}

/** 源码 ChangeState（R_S017_B088 → {success:"true"}，IssueMainActivity 用 ITagManager.STATUS_TRUE 比对） */
export class ChangeState {
  success: string = '';
}
