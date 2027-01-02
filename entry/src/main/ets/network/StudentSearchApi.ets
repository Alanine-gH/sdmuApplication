import { ApiService, BizJsonResult } from './ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { StudentEntity } from '../model/ScoreModel';

/**
 * 学生搜索网络层 — 仅封装已核实端点，不改共享 Api.ets / ApiService.ets。
 *
 * 源码证据（temp/jadx_final）：
 *   - score/a.java ScoreFactory：a()="api"、b()="avgCheck" → 路径 /mobileapi_ydxy/api/avgCheck/<name>。
 *   - score/c/b.java U0（20-25 行）StudentSearchModel.searchStudent：
 *       map.put("studentName", str); map.put("params", str2);
 *       R0(e.d(factory.g("searchStudent"), k.m(map)), bVar);
 *     netutil/e.java d() = POST_CONTENT（请求体为加密 JSON，m(true)=带公共头）。
 *   - 调用方 score/view/StudentSearchActivity.java R2（116-119 行）：
 *       this.p.m(new d(StudentEntity.class)).i(输入文本, PARAMS)。
 *   - 响应 List<StudentEntity>：entity/StudentEntity.java 仅 {xh,xm}；
 *     StudentAdapter.getView 只展示 xm，点击取 xm+xh 进成绩单页。
 *   - HAP 等价通道 = ApiService.bizJson（HttpClient.bizRequest 同协议：Access-Token + AES body）。
 */
export class StudentSearchApi {
  /** StudentSearchModel.U0：POST api/avgCheck/searchStudent {studentName, params} */
  static readonly SEARCH_STUDENT_PATH: string = '/mobileapi_ydxy/api/avgCheck/searchStudent';

  /** 源码 StudentSearchModel.U0 → score/view/StudentSearchActivity.R2：按姓名搜索学生（params 透传入参 PARAMS） */
  static async searchStudent(studentName: string,
    params: string): Promise<ApiResponse<StudentEntity[]>> {
    const body: Record<string, Object> = { 'studentName': studentName, 'params': params };
    const result: BizJsonResult = await ApiService.bizJson(StudentSearchApi.SEARCH_STUDENT_PATH, 'POST', body);
    if (result.code !== 0) {
      return new ApiResponse<StudentEntity[]>(result.code, result.message, []);
    }
    const list: StudentEntity[] = [];
    for (const one of ApiService.extractArray(result.data)) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const bean: StudentEntity = new StudentEntity();
      bean.xh = ApiService.pick(rec, ['xh']);
      bean.xm = ApiService.pick(rec, ['xm']);
      list.push(bean);
    }
    return new ApiResponse<StudentEntity[]>(0, result.message, list);
  }
}
