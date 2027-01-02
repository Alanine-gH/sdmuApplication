import { ApiService, BizJsonResult } from './ApiService';
import { ApiResponse } from '../model/ResponseModel';
import {
  ReimbursementV2Bean,
  ReimbursedV2Bean,
  ProjectDetailV2Bean,
  ReimburseV2ParamItem
} from '../model/ReimburseV2Model';

/**
 * 报销 V2 数据层 — 源码级翻译 ReimbursePV2 / ReimburseModelV2 / ReimburseFactoryV2。
 * 独立文件：仅调用既有 ApiService.bizJson 加密通道，不改共享 Api.ets / ApiService.ets。
 *
 * 【路径考证】reimburse/c.java（编译注释 ReimburseFactoryV2.java）L10-L38：
 *   a()="api"、b()="newProject"、g(str)=d(ServerType.SCHOOL, str)；
 *   detail="detail"、unreimbursed="unreimbursed"、reimbursed="reimbursed"、reimbursement="reimbursement"。
 *   按 HAP 现有 V1 同通道常量口径（network/Api.ets L178/L345/L346/L691：
 *   /mobileapi_ydxy/api/project/...），V2 落为 /mobileapi_ydxy/api/newProject/...。
 *
 * 【请求方法与参数】reimburse/d/c.java（编译注释 ReimburseModelV2.java）：
 *   - T0 L14-L18：e.d(..., k.m(map{PROJECT_ID:str})) → POST_CONTENT 加密 JSON
 *     → api/newProject/detail，响应 DetailV2（h 回调：e() 错误态 / f() 空态 / g() 内容）。
 *   - U0 L20-L24：POST_CONTENT api/newProject/reimbursed，body {PROJECT_ID} → ReimbursedV2[]。
 *   - V0 L26-L28：e.b(无参 GET) api/newProject/reimbursement → ReimbursementV2[]。
 *   - W0 L30-L34：POST_CONTENT api/newProject/unreimbursed，body {PROJECT_ID} → ReimbursedV2[]。
 *   调用方 reimburse/e/c.java L170-L199：d(str)→T0、e(str)→U0、f()→V0、j(str)→W0。
 *   HAP 通道对照：加密 POST 对应 ApiService.bizJson(path,'POST',params)；无参 GET 对应
 *   ApiService.bizJson(path,'GET',{})；解密后的 data 解析规则与 V1 同源（extractArray / asRecord）。
 *
 * 【参数键注意】请求体键是 PROJECT_ID（不是 V1 的 PROJECT_NUMBER）；路由参数键才是
 *   PROJECT_NUMBER，由页面读取后传给本层，勿混。
 *
 * 【解析口径】Gson 按实体字段名反射绑定：字段缺失/为 null 视为空串；PARAM_LIST 缺失/非数组
 *   视为空列表；列表接口 data 按 JSON 数组逐项解析（extractArray 兼容数组/包装对象）。
 *   REIMBURSEMENT_MONEY / DEPT_ID 在源码用 String.valueOf 展示，pick 对 number 也转字符串。
 */
export class ReimburseV2Api {
  /** ReimburseFactoryV2.f12641a：GET，无参 */
  static readonly REIMBURSEMENT_PATH: string = '/mobileapi_ydxy/api/newProject/reimbursement';
  /** ReimburseFactoryV2.f12643c：POST {PROJECT_ID} */
  static readonly REIMBURSED_PATH: string = '/mobileapi_ydxy/api/newProject/reimbursed';
  /** ReimburseFactoryV2.f12642b：POST {PROJECT_ID} */
  static readonly UNREIMBURSED_PATH: string = '/mobileapi_ydxy/api/newProject/unreimbursed';
  /** ReimburseFactoryV2.f12644d：POST {PROJECT_ID} */
  static readonly DETAIL_PATH: string = '/mobileapi_ydxy/api/newProject/detail';

  /**
   * V0：科研项目列表（ProgramListActivityV2.O2 L109-L111 → p.i(...).f() → e/c.f → V0）。
   * 源码 e.b 无参 GET；HAP 与 V1 getReimbursementList 同口径使用 'GET' + {}。
   */
  static async getReimbursementListV2(): Promise<ApiResponse<ReimbursementV2Bean[]>> {
    const result: BizJsonResult = await ApiService.bizJson(ReimburseV2Api.REIMBURSEMENT_PATH, 'GET', {});
    if (result.code !== 0) {
      return new ApiResponse<ReimbursementV2Bean[]>(result.code, result.message, []);
    }
    const list: ReimbursementV2Bean[] = [];
    for (const one of ApiService.extractArray(result.data)) {
      list.push(ReimburseV2Api.parseReimbursement(one));
    }
    return new ApiResponse<ReimbursementV2Bean[]>(0, result.message, list);
  }

  /**
   * U0：已报销单据（源码 ExpenseFragmentV2.Q1 → e/c.e → U0；POST {PROJECT_ID}）。
   * 页面 ReceiptListActivityV2 将其放在页签 0（标题“未报销单据”）—源码顺序保真。
   */
  static async getReimbursedListV2(projectId: string): Promise<ApiResponse<ReimbursedV2Bean[]>> {
    const params: Record<string, Object> = { 'PROJECT_ID': projectId };
    const result: BizJsonResult = await ApiService.bizJson(ReimburseV2Api.REIMBURSED_PATH, 'POST', params);
    if (result.code !== 0) {
      return new ApiResponse<ReimbursedV2Bean[]>(result.code, result.message, []);
    }
    return new ApiResponse<ReimbursedV2Bean[]>(0, result.message, ReimburseV2Api.parseReimbursedList(result.data));
  }

  /**
   * W0：未报销单据（源码 UnExpenseFragmentV2.Q1 L104-L106 → e/c.j → W0；POST {PROJECT_ID}）。
   * 页面 ReceiptListActivityV2 将其放在页签 1（标题“已报销单据”）—源码顺序保真。
   */
  static async getUnreimbursedListV2(projectId: string): Promise<ApiResponse<ReimbursedV2Bean[]>> {
    const params: Record<string, Object> = { 'PROJECT_ID': projectId };
    const result: BizJsonResult = await ApiService.bizJson(ReimburseV2Api.UNREIMBURSED_PATH, 'POST', params);
    if (result.code !== 0) {
      return new ApiResponse<ReimbursedV2Bean[]>(result.code, result.message, []);
    }
    return new ApiResponse<ReimbursedV2Bean[]>(0, result.message, ReimburseV2Api.parseReimbursedList(result.data));
  }

  /**
   * T0：项目详情（ProjectDetailActivityV2.L2 L69-L71 → l.g(...).d(this.o) → e/c.d → T0；
   * POST {PROJECT_ID} → DetailV2）。o 来自 intent 的 PROJECT_NUMBER（L115）。
   */
  static async getProjectDetailV2(projectId: string): Promise<ApiResponse<ProjectDetailV2Bean>> {
    const params: Record<string, Object> = { 'PROJECT_ID': projectId };
    const result: BizJsonResult = await ApiService.bizJson(ReimburseV2Api.DETAIL_PATH, 'POST', params);
    if (result.code !== 0) {
      return new ApiResponse<ProjectDetailV2Bean>(result.code, result.message, new ProjectDetailV2Bean());
    }
    return new ApiResponse<ProjectDetailV2Bean>(0, result.message, ReimburseV2Api.parseDetail(result.data));
  }

  /** ReimbursedV2[] 逐项 Gson 映射（ReimbursedV2.java L7-L28） */
  private static parseReimbursedList(data: Object): ReimbursedV2Bean[] {
    const list: ReimbursedV2Bean[] = [];
    for (const one of ApiService.extractArray(data)) {
      list.push(ReimburseV2Api.parseReimbursed(one));
    }
    return list;
  }

  /** ReimbursementV2（ReimbursementV2.java L9-L22） */
  private static parseReimbursement(one: Object): ReimbursementV2Bean {
    const rec: Record<string, Object> = ApiService.asRecord(one);
    const bean: ReimbursementV2Bean = new ReimbursementV2Bean();
    bean.BUSINESS_NUMBER = ApiService.pick(rec, ['BUSINESS_NUMBER']);
    bean.COLUMN_NAME1 = ApiService.pick(rec, ['COLUMN_NAME1']);
    bean.COLUMN_NAME2 = ApiService.pick(rec, ['COLUMN_NAME2']);
    bean.COLUMN_NAME3 = ApiService.pick(rec, ['COLUMN_NAME3']);
    bean.COLUMN_VALUE1 = ApiService.pick(rec, ['COLUMN_VALUE1']);
    bean.COLUMN_VALUE2 = ApiService.pick(rec, ['COLUMN_VALUE2']);
    bean.COLUMN_VALUE3 = ApiService.pick(rec, ['COLUMN_VALUE3']);
    bean.PROJECT_NAME = ApiService.pick(rec, ['PROJECT_NAME']);
    bean.PROJECT_ID = ApiService.pick(rec, ['PROJECT_ID']);
    bean.TEACHER_ID = ApiService.pick(rec, ['TEACHER_ID']);
    bean.DEPT_ID = ApiService.pick(rec, ['DEPT_ID']);
    bean.PARAM_LIST = ReimburseV2Api.parseParamList(rec['PARAM_LIST']);
    return bean;
  }

  /** ReimbursedV2（ReimbursedV2.java L7-L21） */
  private static parseReimbursed(one: Object): ReimbursedV2Bean {
    const rec: Record<string, Object> = ApiService.asRecord(one);
    const bean: ReimbursedV2Bean = new ReimbursedV2Bean();
    bean.COLUMN_NAME1 = ApiService.pick(rec, ['COLUMN_NAME1']);
    bean.COLUMN_NAME2 = ApiService.pick(rec, ['COLUMN_NAME2']);
    bean.COLUMN_NAME3 = ApiService.pick(rec, ['COLUMN_NAME3']);
    bean.COLUMN_VALUE1 = ApiService.pick(rec, ['COLUMN_VALUE1']);
    bean.COLUMN_VALUE2 = ApiService.pick(rec, ['COLUMN_VALUE2']);
    bean.COLUMN_VALUE3 = ApiService.pick(rec, ['COLUMN_VALUE3']);
    bean.PROJECT_ID = ApiService.pick(rec, ['PROJECT_ID']);
    bean.PROOF_ID = ApiService.pick(rec, ['PROOF_ID']);
    bean.PROOF_NUMBER = ApiService.pick(rec, ['PROOF_NUMBER']);
    bean.REIMBURSEMENT_DATE = ApiService.pick(rec, ['REIMBURSEMENT_DATE']);
    bean.REIMBURSEMENT_MONEY = ApiService.pick(rec, ['REIMBURSEMENT_MONEY']);
    bean.REIMBURSEMENT_STATE = ApiService.pick(rec, ['REIMBURSEMENT_STATE']);
    bean.TEACHER_ID = ApiService.pick(rec, ['TEACHER_ID']);
    bean.PARAM_LIST = ReimburseV2Api.parseParamList(rec['PARAM_LIST']);
    return bean;
  }

  /** DetailV2（DetailV2.java L7-L15）：仅 PARAM_LIST */
  private static parseDetail(data: Object): ProjectDetailV2Bean {
    const rec: Record<string, Object> = ApiService.asRecord(data);
    const bean: ProjectDetailV2Bean = new ProjectDetailV2Bean();
    bean.PARAM_LIST = ReimburseV2Api.parseParamList(rec['PARAM_LIST']);
    return bean;
  }

  /** PARAM_LIST 动态项：COLUMN_NAME / COLUMN_NO / COLUMN_VALUE（三实体内部类同构） */
  private static parseParamList(value: Object): ReimburseV2ParamItem[] {
    const items: ReimburseV2ParamItem[] = [];
    if (!Array.isArray(value)) {
      return items;
    }
    const arr: Object[] = value as Object[];
    for (const element of arr) {
      const rec: Record<string, Object> = ApiService.asRecord(element);
      const item: ReimburseV2ParamItem = new ReimburseV2ParamItem();
      item.COLUMN_NAME = ApiService.pick(rec, ['COLUMN_NAME']);
      item.COLUMN_NO = ApiService.pick(rec, ['COLUMN_NO']);
      item.COLUMN_VALUE = ApiService.pick(rec, ['COLUMN_VALUE']);
      items.push(item);
    }
    return items;
  }
}
