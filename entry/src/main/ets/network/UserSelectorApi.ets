import { ApiService, BizJsonResult } from './ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { StaffTagBean, FastSelectTag, SelectorUser, SelectorDepartment } from '../model/UserSelectorModel';

/**
 * 通用人员选择器网络层 — 仅封装源码已核实的 6 个端点，不改共享 Api.ets / ApiService.ets。
 *
 * 源码证据（temp/jadx_final）：
 *   - base/i/b.java UserSelectorFactory：a()="api"、b()="staff"、c()=mobile_api="mobileapi_ydxy"，
 *     g(name)=AbstractHttpUrlFactory.d(ServerType.SCHOOL, name)，拼接顺序 base + a() + b() + name
 *     （normalconstant/netconstant/a.java:40-70）→ /mobileapi_ydxy/api/staff/<name>。
 *   - base/i/c/a.java UserSelectorModel（extends netutil.a，加密通道）：
 *       X0 行 32-34：e.b(g("getStaffTag"))            GET  → ArrayList<StaffTagBean>
 *       T0 行 14-18：e.d(g("getAllDepartment"), null)  POST {contextYYID} → SelectorDepartment
 *       U0 行 20-22：e.d(g("getFastSelect2"), null)    POST → ArrayList<FastSelectTag>
 *       V0 行 24-26：e.b(g("getOaGroupsInfo"))         GET  → SelectorDepartment
 *       W0 行 28-30：e.b(g("getOaRolesInfo"))          GET  → SelectorDepartment
 *     （netutil/e.java:20-31：e.b=GET+加密响应；e.d=POST_CONTENT+加密响应）
 *   - oa/c/a.java TodoFactory（b()="java/todoitem"）+ oa/c/d/a.java m1 行 133-135：runRule。
 *   - HAP 等价通道 = ApiService.bizJson（HttpClient.bizRequest 同协议：Access-Token + AES body）。
 */
export class UserSelectorApi {
  /** UserSelectorModel.X0 */
  static readonly STAFF_TAG_PATH: string = '/mobileapi_ydxy/api/staff/getStaffTag';
  /** UserSelectorModel.T0 */
  static readonly ALL_DEPARTMENT_PATH: string = '/mobileapi_ydxy/api/staff/getAllDepartment';
  /** UserSelectorModel.U0 */
  static readonly FAST_SELECT_PATH: string = '/mobileapi_ydxy/api/staff/getFastSelect2';
  /** UserSelectorModel.V0 */
  static readonly OA_GROUPS_PATH: string = '/mobileapi_ydxy/api/staff/getOaGroupsInfo';
  /** UserSelectorModel.W0 */
  static readonly OA_ROLES_PATH: string = '/mobileapi_ydxy/api/staff/getOaRolesInfo';
  /** TodoModel.m1（TodoProcedureActivity D3）：阅办等规则提交 */
  static readonly RUN_RULE_PATH: string = '/mobileapi_ydxy/api/java/todoitem/runRule';

  /** UserSelectorModel.X0：GET getStaffTag → 服务端下发的标签页（TAG_CODE/TAG_NAME） */
  static async getStaffTags(): Promise<ApiResponse<StaffTagBean[]>> {
    const result: BizJsonResult = await ApiService.bizJson(UserSelectorApi.STAFF_TAG_PATH, 'GET', {});
    const list: StaffTagBean[] = [];
    if (result.code !== 0) {
      return new ApiResponse<StaffTagBean[]>(result.code, result.message, list);
    }
    for (const one of ApiService.extractArray(result.data)) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const tag: StaffTagBean = new StaffTagBean(ApiService.pick(rec, ['TAG_CODE']),
        ApiService.pick(rec, ['TAG_NAME']));
      if (tag.TAG_CODE !== '') {
        list.push(tag);
      }
    }
    return new ApiResponse<StaffTagBean[]>(0, result.message, list);
  }

  /** UserSelectorModel.T0：POST getAllDepartment {contextYYID} → 组织架构树（TAG_CODE=base） */
  static async getDepartments(contextYyid: string): Promise<ApiResponse<SelectorDepartment>> {
    const params: Record<string, Object> = { 'contextYYID': contextYyid };
    return UserSelectorApi.fetchDept(UserSelectorApi.ALL_DEPARTMENT_PATH, 'POST', params);
  }

  /** UserSelectorModel.V0：GET getOaGroupsInfo → 人员分组树（TAG_CODE=oaGroup） */
  static async getOaGroups(): Promise<ApiResponse<SelectorDepartment>> {
    return UserSelectorApi.fetchDept(UserSelectorApi.OA_GROUPS_PATH, 'GET', {});
  }

  /** UserSelectorModel.W0：GET getOaRolesInfo → 角色树（TAG_CODE=oaRoles） */
  static async getOaRoles(): Promise<ApiResponse<SelectorDepartment>> {
    return UserSelectorApi.fetchDept(UserSelectorApi.OA_ROLES_PATH, 'GET', {});
  }

  /** UserSelectorModel.U0：POST getFastSelect2 → 快捷选择标签（code/name，idSet 由本地最近选择回填） */
  static async getFastSelectTags(): Promise<ApiResponse<FastSelectTag[]>> {
    const result: BizJsonResult = await ApiService.bizJson(UserSelectorApi.FAST_SELECT_PATH, 'POST', {});
    const list: FastSelectTag[] = [];
    if (result.code !== 0) {
      return new ApiResponse<FastSelectTag[]>(result.code, result.message, list);
    }
    for (const one of ApiService.extractArray(result.data)) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const tag: FastSelectTag = new FastSelectTag(ApiService.pick(rec, ['code']),
        ApiService.pick(rec, ['name']));
      tag.idSet = ApiService.pick(rec, ['idSet']);
      if (tag.code !== '') {
        list.push(tag);
      }
    }
    return new ApiResponse<FastSelectTag[]>(0, result.message, list);
  }

  /** TodoModel.m1：POST runRule → RunRule{msg,status}（阅办 R_S017_B075 等） */
  static async runRule(params: Record<string, Object>): Promise<ApiResponse<string>> {
    const result: BizJsonResult = await ApiService.bizJson(UserSelectorApi.RUN_RULE_PATH, 'POST', params);
    if (result.code !== 0) {
      return new ApiResponse<string>(result.code, result.message, '');
    }
    const rec: Record<string, Object> = ApiService.asRecord(result.data);
    return new ApiResponse<string>(0, result.message, ApiService.pick(rec, ['msg']));
  }

  /** 三个树形数据源共用：请求 → 反序列化 SelectorDepartment（失败返回空树，页面走错误态） */
  private static async fetchDept(path: string, method: string,
    params: Record<string, Object>): Promise<ApiResponse<SelectorDepartment>> {
    const result: BizJsonResult = await ApiService.bizJson(path, method, params);
    if (result.code !== 0) {
      return new ApiResponse<SelectorDepartment>(result.code, result.message, new SelectorDepartment('', '', ''));
    }
    return new ApiResponse<SelectorDepartment>(0, result.message, UserSelectorApi.parseDept(result.data));
  }

  /** SelectorDepartment 反序列化（Gson 字段名 1:1：BMDM/BMMC/TYPE/STAFF/CHILD） */
  private static parseDept(data: Object): SelectorDepartment {
    const rec: Record<string, Object> = ApiService.asRecord(data);
    const dept: SelectorDepartment = new SelectorDepartment(ApiService.pick(rec, ['BMDM']),
      ApiService.pick(rec, ['BMMC']), ApiService.pick(rec, ['TYPE']));
    for (const one of ApiService.extractArray(rec['STAFF'])) {
      dept.STAFF.push(UserSelectorApi.parseUser(one));
    }
    for (const one of ApiService.extractArray(rec['CHILD'])) {
      dept.CHILD.push(UserSelectorApi.parseDept(one));
    }
    return dept;
  }

  /** SelectorUser 反序列化（USERID/USERNAME；id 由选择树按遍历序回填） */
  private static parseUser(data: Object): SelectorUser {
    const rec: Record<string, Object> = ApiService.asRecord(data);
    return new SelectorUser(ApiService.pick(rec, ['USERID']), ApiService.pick(rec, ['USERNAME']));
  }
}
