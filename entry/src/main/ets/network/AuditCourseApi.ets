import { BusinessError } from '@kit.BasicServicesKit';
import { HttpClient } from './HttpClient';
import { Api } from './Api';
import { ApiService } from './ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { AuditCourseFilterState, AuditCourseGroup, AuditCourseItem } from '../model/AuditCourseModel';

/**
 * 蹭课审核课程列表接口层 — 1:1 复刻 timetable 包 AddCourseActivity 链（与 schedule 包同名 Activity 不同）。
 * 源码证据（timetable/a.java AuditCourseFactory：a()="api"，b()="schedule"，g()=SCHOOL 域名 + 路径
 * → /mobileapi_ydxy/api/schedule/<name>）：
 *   - searchCollegeCourses：d/a.java（AddCourseModel）H L23-43，e.b()=GET 加密参数（netutil/e.java L20-22）
 *       pageSize = AgooConstants.ACK_REMOVE_PACKAGE = "10"（AgooConstants.java L11）
 *       pageNum=页码；xydm=学院代码；courseFilter 非空时：
 *         isCustomSearchKey → search="1" + searchKey=searchKey；否则 kcmc=searchKey
 *         timeFilter=time（"0" 全部时段 / "1" 空闲时段）
 *         major 非空 → zydm；grade 非空 → nj（CourseFilter 默认 new MajorEntity()/new GradeEntity()，
 *         默认值为 ""）
 *   - addPersonalCourse：d/a.java C L14-20，e.d()=POST_CONTENT {courseid, force:"1"/"0"}
 *   - deletePersonalCourse：d/a.java x L46-52，e.d()=POST_CONTENT {jumpFromDetail:"1"/"0", courseid}
 * 仅调用公开 HttpClient.bizRequest / Api 常量 / ApiService.logError，不改共享 Api.ets / ApiService.ets。
 */
const SEARCH_COLLEGE_COURSES: string = '/mobileapi_ydxy/api/schedule/searchCollegeCourses';
const AUDIT_PAGE_SIZE: string = '10';

export class AuditCourseApi {
  /**
   * d/a.java H L23-43：GET searchCollegeCourses。
   * 响应 data 为 JSON 数组 [{ 教师名: [课程对象...] }, ...]（e/a.java C0332a.g L45-84，k.k=JSONArray）；
   * TextUtils.isEmpty(data) → y0(null) 即空列表（L41-43）。
   */
  static async searchCollegeCourses(xydm: string, filter: AuditCourseFilterState,
    pageNum: number): Promise<ApiResponse<AuditCourseGroup[]>> {
    const params: Record<string, Object> = AuditCourseApi.buildSearchParams(xydm, filter, pageNum);
    const resp: ApiResponse<Object> = await HttpClient.bizRequest(SEARCH_COLLEGE_COURSES, 'GET', params);
    if (resp.code !== 0) {
      return new ApiResponse<AuditCourseGroup[]>(resp.code, resp.message, []);
    }
    const text: string = AuditCourseApi.rawText(resp.data);
    if (text === '') {
      return new ApiResponse<AuditCourseGroup[]>(0, resp.message, []);
    }
    return new ApiResponse<AuditCourseGroup[]>(0, resp.message, AuditCourseApi.parseGroups(text));
  }

  /** d/a.java C L14-20：POST addPersonalCourse {courseid, force}；请求体为 JSON（k.m(map)） */
  static async addPersonalCourse(courseId: string, force: boolean): Promise<ApiResponse<string>> {
    const params: Record<string, Object> = {
      'courseid': courseId,
      'force': force ? '1' : '0'
    };
    const resp: ApiResponse<Object> = await HttpClient.bizRequest(Api.SCHEDULE_ADD_PERSONAL_COURSE, 'POST', params);
    if (resp.code !== 0) {
      return new ApiResponse<string>(resp.code, resp.message, '');
    }
    return new ApiResponse<string>(0, resp.message, AuditCourseApi.rawText(resp.data));
  }

  /** d/a.java x L46-52：POST deletePersonalCourse {jumpFromDetail, courseid}；适配器删除传 z=false → "0" */
  static async deletePersonalCourse(courseId: string): Promise<ApiResponse<string>> {
    const params: Record<string, Object> = {
      'jumpFromDetail': '0',
      'courseid': courseId
    };
    const resp: ApiResponse<Object> = await HttpClient.bizRequest(Api.SCHEDULE_DELETE_PERSONAL_COURSE, 'POST', params);
    if (resp.code !== 0) {
      return new ApiResponse<string>(resp.code, resp.message, '');
    }
    return new ApiResponse<string>(0, resp.message, AuditCourseApi.rawText(resp.data));
  }

  /** d/a.java H L25-42 参数逐项对照（timeFilter 恒发；zydm/nj 仅非空发，源码默认实体值为 ""） */
  private static buildSearchParams(xydm: string, filter: AuditCourseFilterState,
    pageNum: number): Record<string, Object> {
    const params: Record<string, Object> = {
      'pageSize': AUDIT_PAGE_SIZE,
      'pageNum': String(pageNum),
      'xydm': xydm
    };
    if (filter.isCustomSearchKey) {
      params['search'] = '1';
      params['searchKey'] = filter.searchKey;
    } else {
      params['kcmc'] = filter.searchKey;
    }
    params['timeFilter'] = String(filter.time);
    if (filter.zydm !== '') {
      params['zydm'] = filter.zydm;
    }
    if (filter.nj !== '') {
      params['nj'] = filter.nj;
    }
    return params;
  }

  /** e/a.java C0332a.g L45-84：JSONArray → 单键对象（键=教师名，值=课程数组）逐组解析 */
  private static parseGroups(text: string): AuditCourseGroup[] {
    const groups: AuditCourseGroup[] = [];
    try {
      const parsed: Object = JSON.parse(text) as Object;
      if (!Array.isArray(parsed)) {
        return groups;
      }
      for (const one of parsed as Object[]) {
        const group: AuditCourseGroup | null = AuditCourseApi.parseGroup(one);
        if (group !== null) {
          groups.push(group);
        }
      }
    } catch (error) {
      // 源码外层 catch(Exception)：打印后仍以已解析的 arrayList 回调 y0(L79-83)
      const be = error as BusinessError;
      ApiService.logError('AuditCourse searchCollegeCourses parse fail: ' + be.message);
    }
    return groups;
  }

  /** 单组：k.k 的每个 map 取 keySet[0] 为教师键，k.l 解析其 JSONArray 值（L49-78） */
  private static parseGroup(one: Object): AuditCourseGroup | null {
    if (one === null || one === undefined || typeof one !== 'object') {
      return null;
    }
    const rec: Record<string, Object> = one as Record<string, Object>;
    const keys: string[] = Object.keys(rec);
    if (keys.length === 0) {
      return null;
    }
    const teacherKey: string = keys[0];
    const group: AuditCourseGroup = new AuditCourseGroup();
    group.teacherKey = teacherKey;
    const rawList: Object = rec[teacherKey];
    if (Array.isArray(rawList)) {
      for (const item of rawList as Object[]) {
        if (item !== null && item !== undefined && typeof item === 'object') {
          group.courses.push(AuditCourseItem.fromRecord(item as Record<string, Object>));
        }
      }
    }
    return group;
  }

  /** HttpClient.bizRequest 成功时 data 为解密后的原始字符串；空串/非串归一为 "" */
  private static rawText(data: Object): string {
    if (typeof data === 'string') {
      return data as string;
    }
    if (typeof data === 'number') {
      return String(data as number);
    }
    if (data === null || data === undefined) {
      return '';
    }
    return JSON.stringify(data);
  }
}
