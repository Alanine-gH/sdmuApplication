import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ApiService, BizJsonResult } from './ApiService';
import { HttpClient } from './HttpClient';
import { CryptoUtil } from './CryptoUtil';
import { LoginSession } from './LoginSession';
import { Constants } from '../data/Constants';
import { ApiResponse } from '../model/ResponseModel';
import {
  UnifyTodoBean,
  UnifyTodoCodeBean,
  UnifyTodoConfigBean,
  UnifyTodoSourceCodeBean,
  UnifyTodoTabBean,
  UnifyTodoTabCountBean
} from '../model/UnifyTodoModel';

/**
 * 统一待办数据层 — 源码级翻译 main/g/h.java（UnifyTodoModel.java，70 行）。独立文件，不改共享层。
 *
 * 【接口 1：配置】h.T0 L18-L23
 *   Q0(e.d(SchoolEntityUtils.getServerUrl() + "/mobileapi_ydxy/api/homepageModule/getUnifiedTodoConfig",
 *          k.m({yyid, zdlx:"1"})), c<MainList.Data16Bean>)
 *   netutil.e.d = POST_CONTENT + 头 g(){Access-Token:明文 HeadParamsEntity, Unique-Code} + 加密通道
 *   （无 userAuthType → netutil.f.s() 用协商 AES 密钥加密 body 与 Access-Token，响应 data 解密）。
 *   HAP 等价通道 = ApiService.bizJson(CONFIG_PATH, 'POST', {yyid, zdlx:'1'})。
 *
 * 【接口 2：列表】h.U0 L25-L40
 *   e.d(urlPrefix + "/ly-pd-mb/todo/api/todo/client/list", null) 后覆写：
 *     j=false（响应 data 不解密）、k=true（走 f.s() 加密分支）、l="application/json"、
 *     头 userAuthType="YDXY"、body=k.m({keyWord,page,pageSize,sourceCode,todoType})。
 *   f.s() L269-L294：头含 userAuthType 时密钥 strE 固定为 YDXY 通道常量，且 body 不再 AES 加密；
 *   Access-Token = AES(明文 HeadParamsEntity JSON, 固定密钥)；Unique-Code=d.a.d()；AppType=ydxy。
 *   响应按 netutil.b.h L28-L36：data 字符串解析为 JSON 数组 → ArrayList<UnifyTodoBean>
 *   （空 data 视为空列表；非数组为解析异常 -4010）。列表请求/响应均非 bizJson 加密通道，故本文件
 *   用同款公开能力（CryptoUtil/LoginSession/HttpClient）实现 portalPost。
 *
 * 【接口 3：角标计数】h.V0 L42-L53
 *   urlPrefix + "/ly-pd-mb/todo/api/todo/client/getTabCount"，POST 明文 JSON {sourceCode}，
 *   同列表 YDXY 头部；响应 netutil.b<UnifyTodoTabCountBean> → JSON 数组。
 *
 * 【接口 4：已读上报】h.X0 L59-L69
 *   e.e(urlPrefix + "/ly-pd-mb/todo/api/todo/client/setTodoRead") = POST_FORM（f13171d 表单字段），
 *   后覆写 j=false、k=true、头 userAuthType="YDXY"、l="application/x-www-form-urlencoded"；
 *   f.s() 仅对 GET/POST_MULTIPART 加密 f13171d，POST_FORM 表单字段 todoId/isUnreadDoc 明文提交；
 *   响应 c<String>（netutil.c.h L25：String 类型直接用 data 字符串）。
 *
 * 说明：共享 Api.ets 早期推断的 TODO_TAB_COUNT/TODO_SET_READ（/mobileapi_ydxy/api/todo/client/*）
 * 与源码路径不符，本文件按反编译源码使用 urlPrefix + /ly-pd-mb/todo/api/todo/client/* 本地常量。
 */

/** 门户/YDXY 通道原始响应（源码 netutil.f.y L401-L404：JSONObject{code,msg,data}） */
interface TodoRawResponse {
  code?: number | string;
  msg?: string;
  message?: string;
  data?: Object;
}

export class UnifyTodoApi {
  /** 接口 1：配置（h.T0；学校服务地址 + 该路径，走标准加密通道） */
  static readonly CONFIG_PATH: string = '/mobileapi_ydxy/api/homepageModule/getUnifiedTodoConfig';
  /** 接口 2：列表（h.U0；urlPrefix + 该路径） */
  static readonly TODO_LIST_PATH: string = '/ly-pd-mb/todo/api/todo/client/list';
  /** 接口 3：Tab 计数（h.V0） */
  static readonly TAB_COUNT_PATH: string = '/ly-pd-mb/todo/api/todo/client/getTabCount';
  /** 接口 4：已读上报（h.X0） */
  static readonly SET_READ_PATH: string = '/ly-pd-mb/todo/api/todo/client/setTodoRead';
  /** f.s() L269-L271：请求头含 userAuthType 时 strE 固定为该 YDXY 通道密钥（与 ApiService 门户通道同源） */
  private static readonly PORTAL_AES_KEY: string = 'VmxNbUkzTkRBdE5UWmpNaQ==';
  /** h.U0/V0/X0：f13170c.put("userAuthType", "YDXY") */
  private static readonly PORTAL_AUTH_TYPE: string = 'YDXY';
  private static readonly PARSE_FAIL_CODE: number = -4010;

  /** 接口 1：getUnifiedTodoConfig（h.T0）→ MainList.Data16Bean（TodoTabList 等原始下发值） */
  static async getConfig(yyid: string): Promise<ApiResponse<UnifyTodoConfigBean>> {
    const empty: UnifyTodoConfigBean = new UnifyTodoConfigBean();
    if (yyid === '') {
      return new ApiResponse<UnifyTodoConfigBean>(-1, '配置信息为空', empty);
    }
    const params: Record<string, Object> = { 'yyid': yyid, 'zdlx': '1' };
    const result: BizJsonResult = await ApiService.bizJson(UnifyTodoApi.CONFIG_PATH, 'POST', params);
    if (result.code !== 0) {
      return new ApiResponse<UnifyTodoConfigBean>(result.code, result.message, empty);
    }
    return new ApiResponse<UnifyTodoConfigBean>(0, result.message, UnifyTodoApi.parseConfig(result.data));
  }

  /**
   * 接口 2：待办列表（h.U0）→ UnifyTodoBean[]。
   * 参数名与源码一致：keyWord/page/pageSize/sourceCode/todoType（均字符串，page 为 String(g)）。
   */
  static async getTodoList(urlPrefix: string, keyWord: string, page: string, pageSize: string,
    sourceCode: string, todoType: string): Promise<ApiResponse<UnifyTodoBean[]>> {
    if (urlPrefix === '') {
      return new ApiResponse<UnifyTodoBean[]>(-1, '配置出错请重试！', []);
    }
    const params: Record<string, Object> = {
      'keyWord': keyWord,
      'page': page,
      'pageSize': pageSize,
      'sourceCode': sourceCode,
      'todoType': todoType
    };
    const url: string = urlPrefix + UnifyTodoApi.TODO_LIST_PATH;
    const result: BizJsonResult = await UnifyTodoApi.portalRequest(url, JSON.stringify(params), 'application/json');
    if (result.code !== 0) {
      return new ApiResponse<UnifyTodoBean[]>(result.code, result.message, []);
    }
    const arr: Object[] | null = UnifyTodoApi.parseArrayData(result.data);
    if (arr === null) {
      return new ApiResponse<UnifyTodoBean[]>(UnifyTodoApi.PARSE_FAIL_CODE, '数据解析异常', []);
    }
    const list: UnifyTodoBean[] = [];
    for (const one of arr) {
      list.push(UnifyTodoApi.parseTodoBean(ApiService.asRecord(one)));
    }
    return new ApiResponse<UnifyTodoBean[]>(0, result.message, list);
  }

  /** 接口 3：分类 Tab 未读数（h.V0）→ UnifyTodoTabCountBean[]；sourceCode=当前来源筛选代码 */
  static async getTabCount(urlPrefix: string, sourceCode: string): Promise<ApiResponse<UnifyTodoTabCountBean[]>> {
    if (urlPrefix === '') {
      return new ApiResponse<UnifyTodoTabCountBean[]>(-1, '配置出错请重试！', []);
    }
    const params: Record<string, Object> = { 'sourceCode': sourceCode };
    const url: string = urlPrefix + UnifyTodoApi.TAB_COUNT_PATH;
    const result: BizJsonResult = await UnifyTodoApi.portalRequest(url, JSON.stringify(params), 'application/json');
    if (result.code !== 0) {
      return new ApiResponse<UnifyTodoTabCountBean[]>(result.code, result.message, []);
    }
    const arr: Object[] | null = UnifyTodoApi.parseArrayData(result.data);
    if (arr === null) {
      return new ApiResponse<UnifyTodoTabCountBean[]>(UnifyTodoApi.PARSE_FAIL_CODE, '数据解析异常', []);
    }
    const list: UnifyTodoTabCountBean[] = [];
    for (const one of arr) {
      list.push(UnifyTodoApi.parseCountBean(ApiService.asRecord(one)));
    }
    return new ApiResponse<UnifyTodoTabCountBean[]>(0, result.message, list);
  }

  /** 接口 4：已读上报（h.X0；POST_FORM 表单 todoId + isUnreadDoc）→ 原始 data 字符串 */
  static async setTodoRead(urlPrefix: string, todoId: string, isUnreadDoc: string): Promise<ApiResponse<string>> {
    if (urlPrefix === '') {
      return new ApiResponse<string>(-1, '配置出错请重试！', '');
    }
    const form: string = 'todoId=' + encodeURIComponent(todoId) +
      '&isUnreadDoc=' + encodeURIComponent(isUnreadDoc);
    const url: string = urlPrefix + UnifyTodoApi.SET_READ_PATH;
    const result: BizJsonResult = await UnifyTodoApi.portalRequest(url, form, 'application/x-www-form-urlencoded');
    if (result.code !== 0) {
      return new ApiResponse<string>(result.code, result.message, '');
    }
    const data: string = typeof result.data === 'string' ? result.data as string : '';
    return new ApiResponse<string>(0, result.message, data);
  }

  // ===== YDXY 通道（源码 netutil.e.g + netutil.f.s L267-L311 / f.y L381-L423）=====

  /** f.g() L40-L52：Access-Token 明文 = HeadParamsEntity JSON（字段序同实体 L7-L13） */
  private static buildPortalPlainToken(): string {
    const token: Record<string, string> = {
      'clientVersion': Constants.CLIENT_VERSION,
      'deviceId': Constants.DEVICE_ID,
      'deviceModel': Constants.DEVICE_MODEL,
      'sessionKey': LoginSession.sessionKey === '' ? Constants.SESSION_KEY : LoginSession.sessionKey,
      'userId': LoginSession.userId === '' ? '' : LoginSession.userId,
      'userType': LoginSession.userType === '' ? '1' : LoginSession.userType,
      'xxdm': LoginSession.schoolId === '' ? 'sdmu' : LoginSession.schoolId
    };
    return JSON.stringify(token);
  }

  /** f.s()：头 = {Access-Token(AES固定密钥), Unique-Code, AppType:ydxy, userAuthType:YDXY} + l 指定 Content-Type */
  private static buildPortalHeaders(contentType: string): Record<string, string> {
    const encryptedToken: string = CryptoUtil.encryptAES(UnifyTodoApi.buildPortalPlainToken(),
      UnifyTodoApi.PORTAL_AES_KEY);
    const headers: Record<string, string> = {
      'Content-Type': contentType,
      'Access-Token': encryptedToken,
      'Unique-Code': LoginSession.onlyCode === '' ? Constants.UNIQUE_CODE : LoginSession.onlyCode,
      'AppType': Constants.APP_TYPE,
      'userAuthType': UnifyTodoApi.PORTAL_AUTH_TYPE,
      'User-Agent': 'Dalvik/2.1.0 (Linux; U; Android 14; 25060RK16C Build/UQ1A.240205.11101510)'
    };
    return headers;
  }

  /**
   * YDXY 通道 POST（h.U0/V0：application/json 明文 body；h.X0：x-www-form-urlencoded 明文表单）。
   * 依据 f.s() L292：头含 userAuthType → body 不加密；f.y L407：j=false → 响应 data 不解密。
   * fullUrl = 配置下发 urlPrefix + 子路径（跨域完整 URL，不可拼 SOCKET_HOST）。
   */
  private static async portalRequest(fullUrl: string, body: string, contentType: string): Promise<BizJsonResult> {
    const client: http.HttpRequest = http.createHttp();
    try {
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.POST,
        extraData: body,
        header: UnifyTodoApi.buildPortalHeaders(contentType),
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 10000,
        readTimeout: 10000
      };
      const response: http.HttpResponse = await client.request(fullUrl, options);
      if (response.responseCode !== 200) {
        const httpFail: BizJsonResult = {
          code: -1, message: 'HTTP ' + response.responseCode, data: new Object()
        };
        return httpFail;
      }
      const raw: TodoRawResponse = JSON.parse(response.result as string) as TodoRawResponse;
      return await UnifyTodoApi.parseRawResponse(raw);
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('UnifyTodoApi portalRequest fail code=' + be.code + ' msg=' + be.message);
      const fail: BizJsonResult = { code: -1, message: '网络请求失败: ' + be.message, data: new Object() };
      return fail;
    } finally {
      client.destroy();
    }
  }

  /** f.y L401-L417：解析 {code,msg,data}；code=1000 走统一登录失效处理；data 明文（j=false） */
  private static async parseRawResponse(raw: TodoRawResponse): Promise<BizJsonResult> {
    const code: number = raw.code === undefined ? -1 : HttpClient.normalizeCode(raw.code as Object);
    let message: string = '';
    if (raw.msg !== undefined) {
      message = raw.msg;
    } else if (raw.message !== undefined) {
      message = raw.message;
    }
    if (code === 1000) {
      await HttpClient.handleSessionExpired();
    }
    let data: Object = raw.data === undefined || raw.data === null ? '' : raw.data as Object;
    if (typeof data === 'string') {
      const text: string = (data as string).trim();
      if (text === 'null') {
        data = '';
      } else if (text.startsWith('{') || text.startsWith('[')) {
        try {
          data = JSON.parse(text) as Object;
        } catch (error) {
          const be = error as BusinessError;
          ApiService.logError('UnifyTodoApi data parse fail: ' + be.message);
        }
      }
    }
    const result: BizJsonResult = { code: code, message: message, data: data };
    return result;
  }

  // ===== 响应解析（Gson 字段 1:1） =====

  /** netutil.b.h L28-L36：空 data → 空数组；JSON 数组 → 元素列表；其余 → null（解析异常） */
  private static parseArrayData(data: Object): Object[] | null {
    if (data === undefined || data === null) {
      return [];
    }
    if (Array.isArray(data)) {
      return data as Object[];
    }
    if (typeof data === 'string' && (data as string).trim() === '') {
      return [];
    }
    return null;
  }

  private static arrayOf(rec: Record<string, Object>, key: string): Object[] {
    const value: Object = rec[key];
    if (Array.isArray(value)) {
      return value as Object[];
    }
    return [];
  }

  /** c.h L25 + MainList.Data16Bean L56-L246 */
  private static parseConfig(data: Object): UnifyTodoConfigBean {
    const cfg: UnifyTodoConfigBean = new UnifyTodoConfigBean();
    let root: Object = data;
    if (typeof root === 'string') {
      const text: string = (root as string).trim();
      if (text.startsWith('{')) {
        try {
          root = JSON.parse(text) as Object;
        } catch (error) {
          const be = error as BusinessError;
          ApiService.logError('UnifyTodoApi config parse fail: ' + be.message);
          return cfg;
        }
      }
    }
    const rec: Record<string, Object> = ApiService.asRecord(root);
    cfg.num = ApiService.pickNumber(rec, ['num']);
    cfg.urlPrefix = ApiService.pick(rec, ['urlPrefix']);
    cfg.yyid = ApiService.pick(rec, ['yyid']);
    for (const one of UnifyTodoApi.arrayOf(rec, 'todoCodeList')) {
      cfg.todoCodeList.push(UnifyTodoApi.parseCodeBean(ApiService.asRecord(one)));
    }
    for (const one of UnifyTodoApi.arrayOf(rec, 'todoTabList')) {
      cfg.todoTabList.push(UnifyTodoApi.parseTabBean(ApiService.asRecord(one)));
    }
    for (const one of UnifyTodoApi.arrayOf(rec, 'todoTypeList')) {
      cfg.todoTypeList.push(UnifyTodoApi.parseSourceBean(ApiService.asRecord(one)));
    }
    return cfg;
  }

  /** MainList.Data16Bean.TodoCodeBean L178-L197 */
  private static parseCodeBean(rec: Record<string, Object>): UnifyTodoCodeBean {
    const bean: UnifyTodoCodeBean = new UnifyTodoCodeBean();
    bean.appCode = ApiService.pick(rec, ['appCode']);
    bean.appName = ApiService.pick(rec, ['appName']);
    return bean;
  }

  /** MainList.Data16Bean.TabBean L94-L176（服务端字段；currentMode/count/isLast 由页面运行时计算） */
  private static parseTabBean(rec: Record<string, Object>): UnifyTodoTabBean {
    const bean: UnifyTodoTabBean = new UnifyTodoTabBean();
    bean.isCorner = ApiService.pick(rec, ['isCorner']);
    bean.isNotRead = ApiService.pick(rec, ['isNotRead']);
    bean.isShow = ApiService.pick(rec, ['isShow']);
    bean.tabName = ApiService.pick(rec, ['tabName']);
    bean.tabType = ApiService.pick(rec, ['tabType']);
    bean.unreadNum = ApiService.pickNumber(rec, ['unreadNum']);
    return bean;
  }

  /** MainList.Data16Bean.SourceCodeBean L64-L92 */
  private static parseSourceBean(rec: Record<string, Object>): UnifyTodoSourceCodeBean {
    const bean: UnifyTodoSourceCodeBean = new UnifyTodoSourceCodeBean();
    bean.sourceCode = ApiService.pick(rec, ['sourceCode']);
    bean.sourceName = ApiService.pick(rec, ['sourceName']);
    bean.styleId = ApiService.pick(rec, ['styleId']);
    return bean;
  }

  /** UnifyTodoBean.java L6-L155：16 字段逐项 Gson 映射 */
  private static parseTodoBean(rec: Record<string, Object>): UnifyTodoBean {
    const bean: UnifyTodoBean = new UnifyTodoBean();
    bean.applyPeopleName = ApiService.pick(rec, ['applyPeopleName']);
    bean.applyUserId = ApiService.pick(rec, ['applyUserId']);
    bean.arrivalTime = ApiService.pick(rec, ['arrivalTime']);
    bean.doneTime = ApiService.pick(rec, ['doneTime']);
    bean.isDyOrYy = ApiService.pick(rec, ['isDyOrYy']);
    bean.isUnreadDoc = ApiService.pick(rec, ['isUnreadDoc']);
    bean.nodeName = ApiService.pick(rec, ['nodeName']);
    bean.sourceCode = ApiService.pick(rec, ['sourceCode']);
    bean.sourceName = ApiService.pick(rec, ['sourceName']);
    bean.state = ApiService.pick(rec, ['state']);
    bean.time = ApiService.pick(rec, ['time']);
    bean.title = ApiService.pick(rec, ['title']);
    bean.todoId = ApiService.pick(rec, ['todoId']);
    bean.unRead = ApiService.pick(rec, ['unRead']);
    bean.undoDay = ApiService.pick(rec, ['undoDay']);
    bean.url = ApiService.pick(rec, ['url']);
    return bean;
  }

  /** UnifyTodoTabCountBean.java L6-L43 */
  private static parseCountBean(rec: Record<string, Object>): UnifyTodoTabCountBean {
    const bean: UnifyTodoTabCountBean = new UnifyTodoTabCountBean();
    bean.count = ApiService.pickNumber(rec, ['count']);
    bean.tabDesc = ApiService.pick(rec, ['tabDesc']);
    bean.tabId = ApiService.pick(rec, ['tabId']);
    bean.tabName = ApiService.pick(rec, ['tabName']);
    return bean;
  }
}
