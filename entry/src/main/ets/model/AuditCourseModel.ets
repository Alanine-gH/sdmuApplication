import { BusinessError } from '@kit.BasicServicesKit';

/**
 * 蹭课审核课程列表 — 实体/纯函数（源码 timetable 包，1:1；与 schedule 包同名 AddCourseActivity 不同）
 * 源码证据：
 *  - e/a.java（AddCoursePresenter）C0332a.g L47-72：searchCollegeCourses 响应 [{教师:[课程...]}] 逐字段解析
 *  - entity/CourseDetailEntity.java L12-45 + setBz L292-299：isAdded = "0".equals(bz)
 *  - entity/b.java（CoursesOfTeacher）：教师名 + 课程列表
 *  - CourseFilter.java L9-14：searchKey/isCustomSearchKey/major(zydm)/grade(nj)/time（默认 0）
 *  - adapter/a.java getChildView L305-347：课程行时间文案拼接
 *  - baselibrary util/e.java L29：h = {'日','一','二','三','四','五','六'}（7 归 0）
 *  - e/a.java$b.g L111-124：addPersonalCourse 返回码解析
 */

/** 源码 k.b(map2, field)：null/"null"/空→""，其余取字符串 */
function pickStr(rec: Record<string, Object>, key: string): string {
  const v: Object = rec[key];
  if (typeof v === 'string') {
    return v as string;
  }
  if (typeof v === 'number') {
    return String(v as number);
  }
  return '';
}

/** 源码 CourseDetailEntity（审核列表响应字段子集，字段名与 e/a.java L53-70 逐项对应） */
export class AuditCourseItem {
  skdd: string = '';
  qsjsz: string = '';
  xn: string = '';
  dsz: string = '';
  xqj: string = '';
  gh: string = '';
  skls: string = '';
  xq: string = '';
  kcmc: string = '';
  kcdm: string = '';
  courseId: string = '';
  djj: string = '';
  kcxz: string = '';
  kcfl: string = '';
  xf: string = '';
  rxnf: string = '';
  bz: string = '';
  isAdded: boolean = false;

  static fromRecord(rec: Record<string, Object>): AuditCourseItem {
    const e: AuditCourseItem = new AuditCourseItem();
    e.skdd = pickStr(rec, 'skdd');
    e.qsjsz = pickStr(rec, 'qsjsz');
    e.xn = pickStr(rec, 'xn');
    e.dsz = pickStr(rec, 'dsz');
    e.xqj = pickStr(rec, 'xqj');
    e.gh = pickStr(rec, 'gh');
    e.skls = pickStr(rec, 'skls');
    e.xq = pickStr(rec, 'xq');
    e.kcmc = pickStr(rec, 'kcmc');
    e.kcdm = pickStr(rec, 'kcdm');
    e.courseId = pickStr(rec, 'courseid');
    e.djj = pickStr(rec, 'djj');
    e.kcxz = pickStr(rec, 'kcxz');
    e.kcfl = pickStr(rec, 'kcfl');
    e.xf = pickStr(rec, 'xf');
    e.rxnf = pickStr(rec, 'rxnf');
    e.bz = pickStr(rec, 'bz');
    e.isAdded = e.bz === '0';
    return e;
  }
}

/** 源码 entity/b.java（CoursesOfTeacher）：teacherKey=响应对象唯一键；courses=该教师课程 */
export class AuditCourseGroup {
  teacherKey: string = '';
  courses: AuditCourseItem[] = [];

  /** adapter/a.java getGroup L277-283：组名取该组首门课的 skls（非 map 键），视图拼 "老师" */
  teacherName(): string {
    if (this.courses.length > 0) {
      return this.courses[0].skls;
    }
    return this.teacherKey;
  }
}

/** 源码 CourseFilter.java 的可传参形态（淘汰 Serializable 的 MajorEntity/GradeEntity 包装） */
export class AuditCourseFilterState {
  searchKey: string = '';
  isCustomSearchKey: boolean = false;
  time: number = 0;
  zydm: string = '';
  nj: string = '';
}

const WEEK_CHARS: string[] = ['日', '一', '二', '三', '四', '五', '六'];

/** adapter/a.java L317-327：xqj 纯数字→e.h[idx]（7→0）；非数字原样回显 */
export function auditWeekdayChar(xqj: string): string {
  if (xqj === '' || !/^[0-9]+$/.test(xqj)) {
    return xqj;
  }
  let idx: number = Number.parseInt(xqj, 10);
  if (idx === 7) {
    idx = 0;
  }
  if (idx >= 0 && idx < WEEK_CHARS.length) {
    return WEEK_CHARS[idx];
  }
  return xqj;
}

/** 周数文案（adapter/a.java L308-315）：qsjsz+"周"+[dsz 1→(单周)/2→(双周)] */
export function buildAuditWeekTime(item: AuditCourseItem): string {
  let text: string = item.qsjsz + '周';
  if (item.dsz === '1') {
    text += '(单周)';
  } else if (item.dsz === '2') {
    text += '(双周)';
  }
  return text;
}

/**
 * adapter/a.java getChildView L308-347 时间行（非 HNDS 分支；SDMU schoolId 非 "HNDS"）：
 * qsjsz+"周"+单双周+"   "+"周"+星期+"   "+djj+"节"
 */
export function buildAuditTimeText(item: AuditCourseItem): string {
  return buildAuditWeekTime(item) + '   ' + '周' + auditWeekdayChar(item.xqj) + '   ' +
    item.djj + '节';
}

/**
 * e/a.java$b.g L111-124：空串或非纯数字 → 1（源码 TextUtils.isEmpty||!isDigitsOnly → 1）；
 * 纯数字 → Integer.valueOf；异常 → 0。
 */
export function parseAddResult(text: string): number {
  if (text === '' || !/^[0-9]+$/.test(text)) {
    return 1;
  }
  const parsed: number = Number.parseInt(text, 10);
  if (Number.isNaN(parsed)) {
    return 0;
  }
  return parsed;
}
