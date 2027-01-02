import { Api } from './Api';
import { ApiService, BizJsonResult } from './ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { OaRunProcessResult, OaWorkApplyAttach, OaWorkApplyFlowNode } from '../model/OaTodoModel';
import { TodoDetailData, TodoDetailField, TodoDetailSwitch } from '../model/TodoDetailModel';

/** 提交包（TodoDetailActivity.C3() L547-603 的 bundle 等价物） */
class TodoSubmitFileGroup {
  fdName: string = '';
  filePaths: string[] = [];
}

/**
 * 待办详情接口层 — 只调用共享 ApiService 公开能力（不改 Api.ets / ApiService.ets）：
 *   1) 详情：TodoModel.j1（oa/c/d/a.java L106-115）：GET {xlh, todo_type, currentnodeid}
 *      → 路径 api/java/todoitem/transactionDetails（TodoFactory b()="java/todoitem"，c()=SCHOOL 域名）
 *      调用方：TodoDetailActivity.E3（L618-623），xlh=orUnid、todo_type=type、currentnodeid=bean.currentnodeid
 *   2) 系统开关：GlobalInfoFactory（base/globalinfo/a.java L16 b()="systemSwitch"）+ GlobalInfoModel.U0
 *      （base/globalinfo/c/a.java L24 g("getInfo")，e.b=GET）+ AbstractHttpUrlFactory.f（L48-70 拼路径）
 *      → GET /mobileapi_ydxy/api/systemSwitch/getInfo；调用方 BaseActivityEx L276 → GlobalParamInfo.setSystemSwitch
 *      （TodoDetailActivity.L3 L821-827 只读 oa_switch.oa_circulate）
 *   3) 撤回：TodoDetailActivity.z3（L831-833）→ TodoPImpl.G → TodoModel.k1（oa/c/d/a.java L117-127）
 *      → POST api/java/todoitem/runProcess {docXml:"", actionid:"Undo", processid, docUnid,
 *        nextNodeid:"", nextUserList:"", remark:""}
 *   4) 办理提交包：TodoDetailActivity.C3() 逐分支还原（规则同 ApiService.buildTodoFormMap，
 *      但数据源是详情返回的 formFieldConfigList 而非编辑页 vms）→ AppStorage 'workapply_submit_bundle'
 */
export class TodoDetailApi {
  /** TodoFactory b()="java/todoitem" + api（共享常量已存在，直接引用不新增） */
  static readonly TRANSACTION_DETAILS: string = Api.OA_TODO_TRANSACTION_DETAILS;

  /** GlobalInfoFactory b()="systemSwitch" + GlobalInfoModel.U0 g("getInfo") */
  static readonly SYSTEM_SWITCH_INFO: string = '/mobileapi_ydxy/api/systemSwitch/getInfo';

  /** 源码 TodoModel.j1：GET transactionDetails {xlh, todo_type, currentnodeid} → TodoDetail */
  static async getDetail(xlh: string, todoType: string, currentnodeid: string): Promise<ApiResponse<TodoDetailData>> {
    const params: Record<string, Object> = {
      'xlh': xlh,
      'todo_type': todoType,
      'currentnodeid': currentnodeid
    };
    const result: BizJsonResult = await ApiService.bizJson(TodoDetailApi.TRANSACTION_DETAILS, 'GET', params);
    if (result.code !== 0) {
      return new ApiResponse<TodoDetailData>(result.code, result.message, new TodoDetailData());
    }
    const detail: TodoDetailData = new TodoDetailData();
    const rec: Record<string, Object> = ApiService.asRecord(result.data);
    for (const one of ApiService.extractArray(rec['formFieldConfigList'])) {
      const fieldRec: Record<string, Object> = ApiService.asRecord(one);
      const field: TodoDetailField = TodoDetailField.fromRecord(fieldRec);
      // TodoUtils.o 逆转义（详情原始实体未转义，与 ApiService.parseOaTodoRow 同管道）
      field.fieldValue = ApiService.unescapeHtml3(field.fieldValue);
      field.fieldScreenName = ApiService.unescapeHtml3(field.fieldScreenName);
      field.fieldRemark = ApiService.unescapeHtml3(field.fieldRemark);
      field.fieldAnotherValue = ApiService.unescapeHtml3(field.fieldAnotherValue);
      for (const fileOne of ApiService.extractArray(fieldRec['fileList'])) {
        field.fileList.push(OaWorkApplyAttach.fromRecord(ApiService.asRecord(fileOne)));
      }
      detail.formFieldConfigList.push(field);
    }
    const infoOne: Object = rec['itemBasicInfoMap'];
    if (infoOne !== null && infoOne !== undefined) {
      detail.itemBasicInfoMap = ApiService.parseOaTodoRow(infoOne);
    }
    for (const one of ApiService.parseChildArray(result.data, 'processFlowDocList')) {
      detail.processFlowDocList.push(OaWorkApplyFlowNode.fromRecord(ApiService.asRecord(one)));
    }
    for (const one of ApiService.parseChildArray(result.data, 'bpmAttachList')) {
      detail.bpmAttachList.push(OaWorkApplyAttach.fromRecord(ApiService.asRecord(one)));
    }
    return new ApiResponse<TodoDetailData>(0, result.message, detail);
  }

  /** 源码 BaseActivityEx L276 → GlobalInfoPresenter.b()：GET systemSwitch/getInfo → SystemSwitch */
  static async fetchSystemSwitch(): Promise<ApiResponse<TodoDetailSwitch>> {
    const sw: TodoDetailSwitch = new TodoDetailSwitch();
    const result: BizJsonResult = await ApiService.bizJson(TodoDetailApi.SYSTEM_SWITCH_INFO, 'GET', {});
    if (result.code !== 0) {
      return new ApiResponse<TodoDetailSwitch>(result.code, result.message, sw);
    }
    const rec: Record<string, Object> = ApiService.asRecord(result.data);
    const oaOne: Object = rec['oa_switch'];
    if (oaOne !== null && oaOne !== undefined) {
      sw.oaCirculate = ApiService.pick(ApiService.asRecord(oaOne), ['oa_circulate']);
    }
    return new ApiResponse<TodoDetailSwitch>(0, result.message, sw);
  }

  /** 源码 z3 → TodoModel.k1：POST runProcess {docXml:"", actionid:"Undo", processid, docUnid, 其余空串} */
  static async undo(processid: string, docUnid: string): Promise<ApiResponse<OaRunProcessResult>> {
    const params: Record<string, Object> = {
      'docXml': '',
      'actionid': 'Undo',
      'processid': processid,
      'docUnid': docUnid,
      'nextNodeid': '',
      'nextUserList': '',
      'remark': ''
    };
    return ApiService.runOaProcess(params);
  }

  /**
   * TodoDetailActivity.C3() L547-603 等价：详情 formFieldConfigList → 提交 bundle JSON（处理页管道）。
   *   readonly 跳过；subject→SUBJECT；picker 五类→fieldName + relevance 另一值；read 跳过；
   *   file→fieldValue 逗号拆为 selectfile 分组；其余直接 put；收尾 TodoUtils.a（oa/c/b.java）escapeHtml3。
   * 产出结构 = WorkApplyFormConfigPage → TodoProcedureOtherPage 已消费的 workapply_submit_bundle。
   */
  static buildSubmitBundle(detail: TodoDetailData, processid: string, unid: string): string {
    const map: Record<string, string> = {};
    const groups: TodoSubmitFileGroup[] = [];
    for (const field of detail.formFieldConfigList) {
      if (field.fieldReadOnly === 'true') {
        continue;
      }
      TodoDetailApi.collectField(field, map, groups);
    }
    for (const key of Object.keys(map)) {
      map[key] = ApiService.escapeHtml3(map[key]);
    }
    const files: Record<string, Object>[] = [];
    for (const group of groups) {
      const one: Record<string, Object> = { 'fdName': group.fdName, 'filePaths': group.filePaths };
      files.push(one);
    }
    const bundle: Record<string, Object> = {
      'data': map,
      'processid': processid,
      'unid': unid,
      'bmpurl': detail.itemBasicInfoMap.bpmRequestRuleUrl,
      'allSubmitFiles': files
    };
    return JSON.stringify(bundle);
  }

  /** C3 单字段分支（避免长方法）：subject / picker / read / file / 其它 */
  private static collectField(field: TodoDetailField, map: Record<string, string>,
    groups: TodoSubmitFileGroup[]): void {
    const name: string = field.fieldName;
    const t: string = field.fieldType;
    if (name.toLowerCase() === 'subject') {
      map['SUBJECT'] = field.fieldValue;
      return;
    }
    if (TodoDetailApi.isPicker(t)) {
      map[name] = field.fieldValue;
      // C3 L559-561：relevance 键（F3 L625-644 已把关联字段值填到 fieldAnotherValue）
      const rel: string = ApiService.ruleRelevance(field.fieldRule);
      if (rel !== '') {
        map[rel] = field.fieldAnotherValue;
      }
      return;
    }
    if (t.toLowerCase() === 'read') {
      return;
    }
    if (t === 'file') {
      if (field.fieldValue === '') {
        return;
      }
      const group: TodoSubmitFileGroup = new TodoSubmitFileGroup();
      group.fdName = name;
      for (const path of field.fieldValue.split(',')) {
        if (path !== '') {
          group.filePaths.push(path);
        }
      }
      if (group.filePaths.length > 0) {
        groups.push(group);
      }
      return;
    }
    map[name] = field.fieldValue;
  }

  private static isPicker(fieldType: string): boolean {
    return fieldType === 'singleUserPicker' || fieldType === 'multiUserPicker' ||
      fieldType === 'singleDeptPicker' || fieldType === 'multiDeptPicker' || fieldType === 'docNumberPicker';
  }

  /** 日志转调（保持页面不直接依赖 CryptoUtil） */
  static logError(msg: string): void {
    ApiService.logError(msg);
  }
}
