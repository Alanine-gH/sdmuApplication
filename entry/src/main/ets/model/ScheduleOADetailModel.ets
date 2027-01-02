/**
 * OA 日程详情数据模型 — 源码 1:1 对应（[task-29]）：
 *   - com.lysoft.android.lyyd.schedule.entity.OaScheduleDetail（13 个 public String 字段，行 6-20）
 *   - com.lysoft.android.lyyd.schedule.entity.ScheduleDetail（R2 映射目标，行 6-19）
 *   - ScheduleOADetailActivity.R2（行 124-138）：OaScheduleDetail → ScheduleDetail 字段映射
 *   - ScheduleOADetailActivity.S2/T2/U2（行 141-200）：提醒/重要程度/头部标签展示判定
 * 仅承载纯数据与纯函数；页状态在 pages/ScheduleOADetailPage.ets，请求在 network/ScheduleOADetailApi.ets。
 */

/** 源码 OaScheduleDetail.java 行 6-20：字段名与类型逐个保留（Gson 键名即字段名） */
export class OaScheduleDetail {
  ADDRESS: string = '';
  JSSJ: string = '';
  KSSJ: string = '';
  LOCATE: string = '';
  SCHEDULE_COLOR: string = '';
  SCHEDULE_CONTENT: string = '';
  SCHEDULE_ID: string = '';
  SCHEDULE_REMIND: string = '';
  SCHEDULE_TYPE: string = '';
  TASK_ID: string = '';
  TASK_TYPE: string = '';
  TITLE: string = '';
  XLH: string = '';
}

/**
 * 源码 ScheduleDetail.java 行 6-19（OaScheduleDetail 经 R2 转换后的页面视图数据）。
 * Java 中 SCHEDULE_TYPE / TASK_ID 为 Object，OA 来源 OaScheduleDetail 均为 String，此处收敛为 string。
 */
export class ScheduleDetail {
  END_TIME: string = '';
  KSRQ: string = '';
  LOCATE: string = '';
  /** R2 未拷贝 OaScheduleDetail 的任何提醒时间字段 → 恒为 ''（源码行 124-138 未赋值） */
  REMIND_TIME: string = '';
  SCHEDULE_COLOR: string = '';
  SCHEDULE_CONTENT: string = '';
  SCHEDULE_ID: string = '';
  SCHEDULE_REMIND: string = '';
  SCHEDULE_TYPE: string = '';
  TASK_ID: string = '';
  TASK_TYPE: string = '';
  TITLE: string = '';
}

/** 源码 R.array.mobile_campus_schedule_notify_arrays（values/arrays.xml）：0 不提醒 / 1 当天提醒 / 2 指定时间提醒 */
export const OA_NOTIFY_ITEMS: string[] = ['不提醒', '当天提醒', '指定时间提醒'];
/** 源码 R.array.mobile_campus_schedule_importance_arrays：0 紧急 / 1 重要 / 2 一般 */
export const OA_IMPORTANCE_ITEMS: string[] = ['紧急', '重要', '一般'];

/**
 * 源码 ScheduleOADetailActivity.R2（行 124-138）：逐字段 1:1 转换。
 * R2 未赋值 ADDRESS/XLH（OaScheduleDetail 独有字段）与 REMIND_TIME；KSRQ 取 KSSJ、END_TIME 取 JSSJ；
 * SCHEDULE_ID/TITLE/SCHEDULE_CONTENT/SCHEDULE_COLOR/TASK_TYPE/SCHEDULE_REMIND/SCHEDULE_TYPE/TASK_ID/LOCATE 原样透传。
 */
export function toScheduleDetail(oa: OaScheduleDetail): ScheduleDetail {
  const detail: ScheduleDetail = new ScheduleDetail();
  detail.SCHEDULE_ID = oa.SCHEDULE_ID;
  detail.TITLE = oa.TITLE;
  detail.SCHEDULE_CONTENT = oa.SCHEDULE_CONTENT;
  detail.SCHEDULE_COLOR = oa.SCHEDULE_COLOR;
  detail.TASK_TYPE = oa.TASK_TYPE;
  detail.SCHEDULE_REMIND = oa.SCHEDULE_REMIND;
  detail.SCHEDULE_TYPE = oa.SCHEDULE_TYPE;
  detail.TASK_ID = oa.TASK_ID;
  detail.LOCATE = oa.LOCATE;
  detail.KSRQ = oa.KSSJ;
  detail.END_TIME = oa.JSSJ;
  return detail;
}

/** 等价 Java TextUtils.isDigitsOnly（非空纯数字；源码调用前均先判空，见 S2 行 144/153） */
export function isDigitsOnly(value: string): boolean {
  return /^[0-9]+$/.test(value);
}

/**
 * 源码 S2 行 144-152：SCHEDULE_REMIND 为空或非数字 → n.setTag(0)；否则 parseInt 作为提醒索引。
 * 行 149-151 只有 i==2 且 REMIND_TIME 非空才 setTime；OA 的 R2 不拷贝 REMIND_TIME，故恒不设置。
 */
export function resolveNotifyIndex(remind: string): number {
  if (remind === '' || !isDigitsOnly(remind)) {
    return 0;
  }
  return Number(remind);
}

/**
 * 源码 S2 行 153-159：SCHEDULE_COLOR 为空或非数字 → A="2"（T2(false) 映射为"重要"）；否则 A=原始 color。
 * 注意源码保留原始字符串（如 "01" 时 A="01"），T2(false) 行 181-190 以此判标签，故此处不做归一化。
 */
export function resolveImportanceValue(color: string): string {
  if (color === '' || !isDigitsOnly(color)) {
    return '2';
  }
  return color;
}

/** 源码 T2(false) 行 181-190：importanceValue=="1"→"紧急"、"2"→"重要"、其余隐藏（返回 ''） */
export function resolveTagText(importanceValue: string): string {
  if (importanceValue === '1') {
    return '紧急';
  }
  if (importanceValue === '2') {
    return '重要';
  }
  return '';
}

/**
 * 源码 AddScheduleSelectView.showData 行 171-181（OA U2(false) 调用）：
 * tag!=2 → mItems.get(tag)；tag==2 → getTime()（setTime 写入的 REMIND_TIME，未设置则为空串）。
 * 越界索引在源码会抛 IndexOutOfBounds 并被 netutil.c.h 捕获转入失败回调，HAP 防御性返回 '' 避免崩溃。
 */
export function resolveNotifyDisplay(index: number, remindTime: string): string {
  if (index === 2) {
    return remindTime;
  }
  if (index >= 0 && index < OA_NOTIFY_ITEMS.length) {
    return OA_NOTIFY_ITEMS[index];
  }
  return '';
}

/**
 * 源码 ScheduleDetailView.setData 行 156-179 + c0.k：内容与去标签/去实体后的文本不同时走
 * WebView.loadData(text/html, utf-8)，否则走 EditText 纯文本；HAP 用 RichText（HTML 分支）/ Text（纯文本分支）。
 */
export function looksLikeHtml(content: string): boolean {
  if (content === '') {
    return false;
  }
  return /<[^>]+>/.test(content) || /&[a-zA-Z]{1,10};/.test(content);
}
