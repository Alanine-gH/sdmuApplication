import { BusinessError } from '@kit.BasicServicesKit';
import { ApiService, BizJsonResult } from './ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { ScoreCommentInfo } from '../model/ScoreModel';
import {
  ScoreInfo, YearScoreInfo, CourseScoreInfo, RemarkListBean, ScoreDetail,
  ScoreDetailRank, ScoreDetailDistribution, TimeInfo, LikeInfo
} from '../model/ScoreHistoryModel';

/**
 * 成绩档案数据层 — 1:1 抄录 APK ScoreModel（student_score/b/b.java）+ ScoreFactory（student_score/a.java）。
 *
 * ScoreFactory：a()="api" b()="grade" c()="mobileapi_ydxy"，g(path)=/mobileapi_ydxy/api/grade/<path>；
 * 全部走加密通道（e.b=GET、e.d=POST_CONTENT），参数名/大小写与 ScoreModel 源码一致：
 *   GET  schoolYears  {}                                → String[]（ScoreModel.p）
 *   GET  gradeList    {xn}                              → ScoreInfo（ScoreModel.P）
 *   GET  time         {}                                → TimeInfo（ScoreModel.u0）
 *   GET  courseInfo   {xn,xq,kcdm}                      → ScoreDetail（ScoreModel.Q）
 *   GET  comments     {xn,xq,kcdm,pageNum,pageSize}     → CommentInfo[]（ScoreModel.m）
 *   POST sendOperation{xn,xq,kcdm,targetUserId,czlx}    → LikeInfo（ScoreModel.E0）
 *   POST deleteComment{xlh}                             → "true"（ScoreModel.Z）
 *   POST setRead      {xn,xq,kcdm}                      → String（ScoreModel.g）
 * 端点常量仅本文件私有，复用 ApiService.bizJson，不改共享 Api.ets / ApiService.ets。
 */
const GRADE_BASE: string = '/mobileapi_ydxy/api/grade/';
const PATH_SCHOOL_YEARS: string = GRADE_BASE + 'schoolYears';
const PATH_GRADE_LIST: string = GRADE_BASE + 'gradeList';
const PATH_TIME: string = GRADE_BASE + 'time';
const PATH_COURSE_INFO: string = GRADE_BASE + 'courseInfo';
const PATH_COMMENTS: string = GRADE_BASE + 'comments';
const PATH_SEND_OPERATION: string = GRADE_BASE + 'sendOperation';
const PATH_DELETE_COMMENT: string = GRADE_BASE + 'deleteComment';
const PATH_SET_READ: string = GRADE_BASE + 'setRead';

export class ScoreHistoryApi {
  /** 源码 ScoreModel.p：GET schoolYears → List<String>（年度选项） */
  static async getSchoolYears(): Promise<ApiResponse<string[]>> {
    const result: BizJsonResult = await ApiService.bizJson(PATH_SCHOOL_YEARS, 'GET', {});
    if (result.code !== 0) {
      return new ApiResponse<string[]>(result.code, result.message, []);
    }
    const years: string[] = [];
    for (const one of ApiService.extractArray(result.data)) {
      if (typeof one === 'string') {
        years.push(one as string);
      } else if (typeof one === 'number') {
        years.push(String(one as number));
      }
    }
    return new ApiResponse<string[]>(0, result.message, years);
  }

  /** 源码 ScoreModel.P：GET gradeList {xn} → ScoreInfo；data 无成绩字段时返回 null（页面按源码 404 错误态） */
  static async getGradeList(xn: string): Promise<ApiResponse<ScoreInfo | null>> {
    const params: Record<string, Object> = { 'xn': xn };
    const result: BizJsonResult = await ApiService.bizJson(PATH_GRADE_LIST, 'GET', params);
    if (result.code !== 0) {
      return new ApiResponse<ScoreInfo | null>(result.code, result.message, null);
    }
    const rec: Record<string, Object> = ApiService.asRecord(result.data);
    if (!ScoreHistoryApi.hasAny(rec,
      ['XN', 'XNJD', 'BJPM', 'BJPMSJ', 'ZYPM', 'ZYPMSJ', 'XQCJLB', 'remarkList'])) {
      return new ApiResponse<ScoreInfo | null>(0, result.message, null);
    }
    return new ApiResponse<ScoreInfo | null>(0, result.message, ScoreHistoryApi.parseScoreInfo(rec));
  }

  /** 源码 ScoreModel.u0：GET time → TimeInfo{UPDDATE,NEXTTIME,ROWSUM} */
  static async getTime(): Promise<ApiResponse<TimeInfo | null>> {
    const result: BizJsonResult = await ApiService.bizJson(PATH_TIME, 'GET', {});
    if (result.code !== 0) {
      return new ApiResponse<TimeInfo | null>(result.code, result.message, null);
    }
    const rec: Record<string, Object> = ApiService.asRecord(result.data);
    if (!ScoreHistoryApi.hasAny(rec, ['UPDDATE', 'NEXTTIME', 'ROWSUM'])) {
      return new ApiResponse<TimeInfo | null>(0, result.message, null);
    }
    const info: TimeInfo = new TimeInfo();
    info.UPDDATE = ApiService.pick(rec, ['UPDDATE']);
    info.NEXTTIME = ApiService.pick(rec, ['NEXTTIME']);
    info.ROWSUM = ApiService.pick(rec, ['ROWSUM']);
    return new ApiResponse<TimeInfo | null>(0, result.message, info);
  }

  /** 源码 ScoreModel.Q：GET courseInfo {xn,xq,kcdm} → ScoreDetail */
  static async getCourseInfo(xn: string, xq: string, kcdm: string):
    Promise<ApiResponse<ScoreDetail | null>> {
    const params: Record<string, Object> = { 'xn': xn, 'xq': xq, 'kcdm': kcdm };
    const result: BizJsonResult = await ApiService.bizJson(PATH_COURSE_INFO, 'GET', params);
    if (result.code !== 0) {
      return new ApiResponse<ScoreDetail | null>(result.code, result.message, null);
    }
    const rec: Record<string, Object> = ApiService.asRecord(result.data);
    if (!ScoreHistoryApi.hasAny(rec,
      ['AVGSCORE', 'MAXSCORE', 'GKL', 'BJPM', 'CJQJ', 'TOP', 'PLSL', 'SUMNUM'])) {
      return new ApiResponse<ScoreDetail | null>(0, result.message, null);
    }
    return new ApiResponse<ScoreDetail | null>(0, result.message, ScoreHistoryApi.parseDetail(rec));
  }

  /** 源码 ScoreModel.m：GET comments {xn,xq,kcdm,pageNum,pageSize} → CommentInfo[] */
  static async getComments(xn: string, xq: string, kcdm: string, pageNum: number, pageSize: number):
    Promise<ApiResponse<ScoreCommentInfo[]>> {
    const params: Record<string, Object> = {
      'xn': xn, 'xq': xq, 'kcdm': kcdm, 'pageNum': String(pageNum), 'pageSize': String(pageSize)
    };
    const result: BizJsonResult = await ApiService.bizJson(PATH_COMMENTS, 'GET', params);
    if (result.code !== 0) {
      return new ApiResponse<ScoreCommentInfo[]>(result.code, result.message, []);
    }
    const list: ScoreCommentInfo[] = [];
    for (const one of ApiService.extractArray(result.data)) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const bean: ScoreCommentInfo = new ScoreCommentInfo();
      bean.AVATAR = ApiService.pick(rec, ['AVATAR']);
      bean.PLNR = ApiService.pick(rec, ['PLNR']);
      bean.PLSJ = ApiService.pick(rec, ['PLSJ']);
      bean.XH = ApiService.pick(rec, ['XH']);
      bean.XLH = ApiService.pick(rec, ['XLH']);
      bean.XM = ApiService.pick(rec, ['XM']);
      list.push(bean);
    }
    return new ApiResponse<ScoreCommentInfo[]>(0, result.message, list);
  }

  /** 源码 ScoreModel.E0：POST sendOperation {xn,xq,kcdm,targetUserId,czlx} → LikeInfo */
  static async sendOperation(xn: string, xq: string, kcdm: string, targetUserId: string,
    czlx: string): Promise<ApiResponse<LikeInfo | null>> {
    const params: Record<string, Object> = {
      'xn': xn, 'xq': xq, 'kcdm': kcdm, 'targetUserId': targetUserId, 'czlx': czlx
    };
    const result: BizJsonResult = await ApiService.bizJson(PATH_SEND_OPERATION, 'POST', params);
    if (result.code !== 0) {
      return new ApiResponse<LikeInfo | null>(result.code, result.message, null);
    }
    const rec: Record<string, Object> = ApiService.asRecord(result.data);
    const like: LikeInfo = new LikeInfo();
    like.LIKENUM = ApiService.pick(rec, ['LIKENUM']);
    like.STATUS = ApiService.pick(rec, ['STATUS']);
    like.TARGETUSERID = ApiService.pick(rec, ['TARGETUSERID']);
    return new ApiResponse<LikeInfo | null>(0, result.message, like);
  }

  /** 源码 ScoreModel.Z：POST deleteComment {xlh} → data "true" */
  static async deleteComment(xlh: string): Promise<ApiResponse<string>> {
    const params: Record<string, Object> = { 'xlh': xlh };
    const result: BizJsonResult = await ApiService.bizJson(PATH_DELETE_COMMENT, 'POST', params);
    return new ApiResponse<string>(result.code, result.message, ScoreHistoryApi.plainOf(result));
  }

  /** 源码 ScoreModel.g：POST setRead {xn,xq,kcdm}（刮卡完成后标记已读，成功后列表刷新） */
  static async setRead(xn: string, xq: string, kcdm: string): Promise<ApiResponse<string>> {
    const params: Record<string, Object> = { 'xn': xn, 'xq': xq, 'kcdm': kcdm };
    const result: BizJsonResult = await ApiService.bizJson(PATH_SET_READ, 'POST', params);
    return new ApiResponse<string>(result.code, result.message, ScoreHistoryApi.plainOf(result));
  }

  /** 路由 scoreInfo（JSON 字符串，字段名同 CourseScoreInfo）→ CourseScoreInfo；异常返回 null */
  static parseCourseJson(text: string): CourseScoreInfo | null {
    if (text === '') {
      return null;
    }
    try {
      const parsed: Object = JSON.parse(text) as Object;
      if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
        return null;
      }
      const rec: Record<string, Object> = parsed as Record<string, Object>;
      if (!ScoreHistoryApi.hasAny(rec, ['KCDM', 'KCMC', 'XSCJ'])) {
        return null;
      }
      return ScoreHistoryApi.parseCourseRecord(rec);
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('ScoreHistory parseCourseJson fail: ' + be.message);
      return null;
    }
  }

  /** 路由对象形态 scoreInfo → CourseScoreInfo */
  static parseCourseRecord(rec: Record<string, Object>): CourseScoreInfo {
    const course: CourseScoreInfo = new CourseScoreInfo();
    course.BJPM = ApiService.pick(rec, ['BJPM']);
    course.BKCJ = ApiService.pick(rec, ['BKCJ']);
    course.CXCJ = ApiService.pick(rec, ['CXCJ']);
    course.JD = ApiService.pick(rec, ['JD']);
    course.KCDM = ApiService.pick(rec, ['KCDM']);
    course.KCMC = ApiService.pick(rec, ['KCMC']);
    course.KCXZ = ApiService.pick(rec, ['KCXZ']);
    course.PSCJ = ApiService.pick(rec, ['PSCJ']);
    course.QMCJ = ApiService.pick(rec, ['QMCJ']);
    course.QZCJ = ApiService.pick(rec, ['QZCJ']);
    course.SFYD = ApiService.pick(rec, ['SFYD']);
    course.XF = ApiService.pick(rec, ['XF']);
    course.XSCJ = ApiService.pick(rec, ['XSCJ']);
    course.YSCJ = ApiService.pick(rec, ['YSCJ']);
    course.ZSCJ = ApiService.pick(rec, ['ZSCJ']);
    return course;
  }

  private static parseScoreInfo(rec: Record<string, Object>): ScoreInfo {
    const info: ScoreInfo = new ScoreInfo();
    info.BJPM = ApiService.pick(rec, ['BJPM']);
    info.BJPMSJ = ApiService.pick(rec, ['BJPMSJ']);
    info.XN = ApiService.pick(rec, ['XN']);
    info.XNJD = ApiService.pick(rec, ['XNJD']);
    info.ZYPM = ApiService.pick(rec, ['ZYPM']);
    info.ZYPMSJ = ApiService.pick(rec, ['ZYPMSJ']);
    info.XQCJLB = ScoreHistoryApi.parseYearList(rec['XQCJLB']);
    info.remarkList = ScoreHistoryApi.parseRemarkList(rec['remarkList']);
    return info;
  }

  private static parseYearList(value: Object): YearScoreInfo[] {
    const list: YearScoreInfo[] = [];
    if (!Array.isArray(value)) {
      return list;
    }
    for (const one of value as Object[]) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const year: YearScoreInfo = new YearScoreInfo();
      year.XN = ApiService.pick(rec, ['XN']);
      year.XQ = ApiService.pick(rec, ['XQ']);
      year.XQJD = ApiService.pick(rec, ['XQJD']);
      year.CJLB = ScoreHistoryApi.parseCourseList(rec['CJLB']);
      list.push(year);
    }
    return list;
  }

  private static parseCourseList(value: Object): CourseScoreInfo[] {
    const list: CourseScoreInfo[] = [];
    if (!Array.isArray(value)) {
      return list;
    }
    for (const one of value as Object[]) {
      list.push(ScoreHistoryApi.parseCourseRecord(ApiService.asRecord(one)));
    }
    return list;
  }

  private static parseRemarkList(value: Object): RemarkListBean[] {
    const list: RemarkListBean[] = [];
    if (!Array.isArray(value)) {
      return list;
    }
    for (const one of value as Object[]) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const bean: RemarkListBean = new RemarkListBean();
      bean.REMARK = ApiService.pick(rec, ['REMARK']);
      bean.SERIAL = ApiService.pick(rec, ['SERIAL']);
      bean.STUDENT_NUMBER = ApiService.pick(rec, ['STUDENT_NUMBER']);
      bean.TERM = ApiService.pick(rec, ['TERM']);
      bean.YEAR = ApiService.pick(rec, ['YEAR']);
      list.push(bean);
    }
    return list;
  }

  private static parseDetail(rec: Record<string, Object>): ScoreDetail {
    const detail: ScoreDetail = new ScoreDetail();
    detail.AVGSCORE = ApiService.pick(rec, ['AVGSCORE']);
    detail.BJPM = ApiService.pick(rec, ['BJPM']);
    detail.GKL = ApiService.pick(rec, ['GKL']);
    detail.MAXSCORE = ApiService.pick(rec, ['MAXSCORE']);
    detail.PLSL = ApiService.pick(rec, ['PLSL']);
    detail.SUMNUM = ApiService.pick(rec, ['SUMNUM']);
    detail.CJQJ = ScoreHistoryApi.parseDistributionList(rec['CJQJ']);
    detail.TOP = ScoreHistoryApi.parseRankList(rec['TOP']);
    return detail;
  }

  private static parseDistributionList(value: Object): ScoreDetailDistribution[] {
    const list: ScoreDetailDistribution[] = [];
    if (!Array.isArray(value)) {
      return list;
    }
    for (const one of value as Object[]) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const item: ScoreDetailDistribution = new ScoreDetailDistribution();
      item.NUM = ApiService.pick(rec, ['NUM']);
      item.QJ = ApiService.pick(rec, ['QJ']);
      list.push(item);
    }
    return list;
  }

  private static parseRankList(value: Object): ScoreDetailRank[] {
    const list: ScoreDetailRank[] = [];
    if (!Array.isArray(value)) {
      return list;
    }
    for (const one of value as Object[]) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const rank: ScoreDetailRank = new ScoreDetailRank();
      rank.BJPM = ApiService.pick(rec, ['BJPM']);
      rank.ISLIKE = ApiService.pick(rec, ['ISLIKE']);
      rank.LIKENUM = ApiService.pick(rec, ['LIKENUM']);
      rank.XH = ApiService.pick(rec, ['XH']);
      rank.XM = ApiService.pick(rec, ['XM']);
      rank.XSCJ = ApiService.pick(rec, ['XSCJ']);
      rank.ZSCJ = ApiService.pick(rec, ['ZSCJ']);
      list.push(rank);
    }
    return list;
  }

  private static hasAny(rec: Record<string, Object>, keys: string[]): boolean {
    for (const key of keys) {
      const value: Object = rec[key];
      if (value !== undefined && value !== null) {
        return true;
      }
    }
    return false;
  }

  /** 与 ApiService 写接口 plainOf 同口径：boolean/字符串/对象包裹 → 纯字符串 */
  private static plainOf(result: BizJsonResult): string {
    if (typeof result.data === 'boolean') {
      return (result.data as boolean) ? 'true' : 'false';
    }
    if (typeof result.data === 'string') {
      return result.data as string;
    }
    const rec: Record<string, Object> = ApiService.asRecord(result.data);
    return ApiService.pick(rec, ['result', 'data']);
  }
}
