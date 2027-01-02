import { ApiService, BizJsonResult } from './ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { TodoSearchSelect, TodoSearchUserListBean } from '../model/TodoPersonModel';

/**
 * 待办人员搜索选择网络层 — task-20，新增独立文件，不改共享 Api.ets / ApiService.ets。
 *
 * 源码证据：
 *   - TodoSearchPersonSelectedActivity.S2(keyword)（行 156-159）→ SelectPImpl.C(a).u(keyword)
 *     （oa/b/d/a.java:511-513）→ SelectModel.d1(keyword, b)（oa/b/c/a.java:73-77）：
 *       e.b(SelectFactory.g("searchSelect")); bVar.f13171d.put("keyword", str); R0(...) 列表回调。
 *   - SelectFactory（oa/b/b.java:8-26）：a()="api"、b()="select"、c()=学校服务器类型 →
 *     g("searchSelect") = /mobileapi_ydxy/api/select/searchSelect（与 Api.ets:308-317 OA_SELECT_* 同前缀）。
 *   - 响应为 Gson 列表 ArrayList<SearchSelect>：SearchSelect{bmdm,bmmc,userList:[{GH,XM,BMDM,BMMC}]}
 *     （oa/selector/entity/SearchSelect.java:7-17）。
 *   - HAP 等价通道 = ApiService.bizJson（HttpClient.bizRequest 同协议：Access-Token + AES body）；
 *     GET + query {keyword}，与共享层 getOaSubDeptList/getOaSubRoleList 同写法。
 */
export class TodoPersonApi {
  /** SelectModel.d1：GET searchSelect {keyword} */
  static readonly SEARCH_SELECT_PATH: string = '/mobileapi_ydxy/api/select/searchSelect';

  /**
   * 源码 SelectModel.d1 → 人员搜索。
   * 返回原始业务码：0 成功（data=分组列表）；-3010 网络异常；1000 登录失效（全局已处理）。
   */
  static async searchSelect(keyword: string): Promise<ApiResponse<TodoSearchSelect[]>> {
    const params: Record<string, Object> = { 'keyword': keyword };
    const result: BizJsonResult = await ApiService.bizJson(TodoPersonApi.SEARCH_SELECT_PATH, 'GET', params);
    if (result.code !== 0) {
      return new ApiResponse<TodoSearchSelect[]>(result.code, result.message, []);
    }
    return new ApiResponse<TodoSearchSelect[]>(0, result.message, TodoPersonApi.parseSelectList(result.data));
  }

  /** 顶层 ArrayList<SearchSelect> 解析（兼容数组或包裹在列表键内的响应） */
  static parseSelectList(data: Object): TodoSearchSelect[] {
    const list: TodoSearchSelect[] = [];
    for (const one of ApiService.extractArray(data)) {
      list.push(TodoPersonApi.parseSelect(one));
    }
    return list;
  }

  /** SearchSelect 分组解析（Gson 字段名 bmdm/bmmc/userList 1:1） */
  private static parseSelect(data: Object): TodoSearchSelect {
    const rec: Record<string, Object> = ApiService.asRecord(data);
    const group: TodoSearchSelect = new TodoSearchSelect();
    group.bmdm = ApiService.pick(rec, ['bmdm', 'BMDM']);
    group.bmmc = ApiService.pick(rec, ['bmmc', 'BMMC']);
    for (const one of ApiService.parseChildArray(data, 'userList')) {
      group.userList.push(TodoPersonApi.parseUser(one));
    }
    return group;
  }

  /** SearchSelect.UserListBean 解析（Gson 字段名 GH/XM/BMDM/BMMC 1:1） */
  private static parseUser(data: Object): TodoSearchUserListBean {
    const rec: Record<string, Object> = ApiService.asRecord(data);
    const user: TodoSearchUserListBean = new TodoSearchUserListBean();
    user.GH = ApiService.pick(rec, ['GH']);
    user.XM = ApiService.pick(rec, ['XM']);
    user.BMDM = ApiService.pick(rec, ['BMDM']);
    user.BMMC = ApiService.pick(rec, ['BMMC']);
    return user;
  }
}
