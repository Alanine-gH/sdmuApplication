import { ApiService, BizJsonResult } from './ApiService';
import { ApiResponse } from '../model/ResponseModel';
import {
  IOfficeAppBean,
  IOfficeList,
  IOfficeMessageItem,
  IOfficeMessageSection,
  IOfficeNewsItem,
  IOfficeNewsSection,
  IOfficeRepairItem,
  IOfficeRepairSection,
  IOfficeTodoItem,
  IOfficeTodoSection
} from '../model/IOfficeModel';

/**
 * I办公数据层 — 源码级翻译 module/main/g/b.java（MainModelV2.java）U0 + module/main/b.java（MainFactoryV2）。
 *
 * 【接口】U0 L23-L27：
 *   netutil.e.d(f16887a.g("getOffice"), k.m(new HashMap())) → POST_CONTENT；
 *   MainFactoryV2（module/main/b.java）a()="api"、b()="homepageModule"、c()="mobileapi_ydxy"，
 *   d(ServerType.SCHOOL, "getOffice") = /mobileapi_ydxy/api/homepageModule/getOffice；
 *   k.m(new HashMap()) 为 Gson 序列化的空对象 "{}"，经 f.s() AES 加密后作为 POST body。
 *   HAP 等价通道 = ApiService.bizJson(GET_OFFICE_PATH, 'POST', {})。
 * 【回调】module/main/h/a.java i()：U0(c<IOfficeList>) → 响应 data 解密后按 Gson 反射绑定 IOfficeList；
 *   七个分区缺省即 null（Z1 逐块 null 判断，L423-L433）。
 * 【实测】2027-01-02 用只读探针（temp/probe_ioffice.py，登录框架同 probe_w28_final_b.py）
 *   POST /api/homepageModule/getOffice body="{}" → HTTP 200 code=0 data="{}"：
 *   TODO/SWZX/DAIYUE/REPAIR/MESSAGE/SEEYONCOORDINATION/SEEYONNOTICE 全部 null → 整页空态。
 * 【空数据兼容】HttpClient.bizRequest 在服务端 data 为空串时返回 code=0 + 空数据，
 *   ApiService.bizJson 归一为 code=-1 / message="响应数据为空"；该形态与 code=0 + "{}" 同义，
 *   此处转为成功空 IOfficeList（不进入错误态），其余非 0 码原样透传给页面错误态。
 */
export class IOfficeApi {
  /** MainFactoryV2.g("getOffice") → /mobileapi_ydxy/api/homepageModule/getOffice */
  static readonly GET_OFFICE_PATH: string = '/mobileapi_ydxy/api/homepageModule/getOffice';
  /** ApiService.bizJson 对成功但空 data 的归一提示（ApiService.ets L223-L225） */
  private static readonly EMPTY_DATA_MESSAGE: string = '响应数据为空';

  /** module/main/g/b.java U0：POST getOffice（body = 加密 "{}"）→ IOfficeList */
  static async getOffice(): Promise<ApiResponse<IOfficeList>> {
    const params: Record<string, Object> = {};
    const result: BizJsonResult = await ApiService.bizJson(IOfficeApi.GET_OFFICE_PATH, 'POST', params);
    if (result.code === -1 && result.message === IOfficeApi.EMPTY_DATA_MESSAGE) {
      return new ApiResponse<IOfficeList>(0, '', new IOfficeList());
    }
    if (result.code !== 0) {
      return new ApiResponse<IOfficeList>(result.code, result.message, new IOfficeList());
    }
    return new ApiResponse<IOfficeList>(0, result.message, IOfficeApi.parseOfficeList(result.data));
  }

  // ===== 响应解析（Gson 字段 1:1） =====

  /** 非对象（含 null/undefined/字符串）视为缺省分区；空对象 {} 仍渲染（与 APK TODO != null 一致） */
  private static recordOrNull(value: Object): Record<string, Object> | null {
    if (value === null || value === undefined || typeof value !== 'object') {
      return null;
    }
    return value as Record<string, Object>;
  }

  private static arrayOf(rec: Record<string, Object>, key: string): Object[] {
    const value: Object = rec[key];
    if (value === null || value === undefined || !Array.isArray(value)) {
      return [];
    }
    return value as Object[];
  }

  /** IOfficeList.java L9-L16 */
  static parseOfficeList(data: Object): IOfficeList {
    const rec: Record<string, Object> = ApiService.asRecord(data);
    const list: IOfficeList = new IOfficeList();
    list.TODO = IOfficeApi.parseTodoSection(rec['TODO']);
    list.SWZX = IOfficeApi.parseTodoSection(rec['SWZX']);
    list.DAIYUE = IOfficeApi.parseTodoSection(rec['DAIYUE']);
    list.REPAIR = IOfficeApi.parseRepairSection(rec['REPAIR']);
    list.MESSAGE = IOfficeApi.parseMessageSection(rec['MESSAGE']);
    list.SEEYONCOORDINATION = IOfficeApi.parseNewsSection(rec['SEEYONCOORDINATION']);
    list.SEEYONNOTICE = IOfficeApi.parseNewsSection(rec['SEEYONNOTICE']);
    return list;
  }

  /** IOfficeList.TODOBean L105-L133 */
  private static parseTodoSection(value: Object): IOfficeTodoSection | null {
    const rec: Record<string, Object> | null = IOfficeApi.recordOrNull(value);
    if (rec === null) {
      return null;
    }
    const bean: IOfficeTodoSection = new IOfficeTodoSection();
    bean.DJCS = ApiService.pickNumber(rec, ['DJCS']);
    bean.GPS = ApiService.pickNumber(rec, ['GPS']);
    bean.GXSJ = ApiService.pickNumber(rec, ['GXSJ']);
    bean.LX = ApiService.pick(rec, ['LX']);
    bean.METHOD = ApiService.pick(rec, ['METHOD']);
    bean.OPENAPPLICATION = ApiService.pick(rec, ['OPENAPPLICATION']);
    bean.PXH = ApiService.pick(rec, ['PXH']);
    bean.SK = ApiService.pick(rec, ['SK']);
    bean.TOTAL = ApiService.pickNumber(rec, ['TOTAL']);
    bean.URL = ApiService.pick(rec, ['URL']);
    bean.XXTS = ApiService.pick(rec, ['XXTS']);
    bean.YYFL = ApiService.pick(rec, ['YYFL']);
    bean.YYID = ApiService.pick(rec, ['YYID']);
    bean.YYMC = ApiService.pick(rec, ['YYMC']);
    bean.YYMS = ApiService.pick(rec, ['YYMS']);
    bean.YYTB = ApiService.pick(rec, ['YYTB']);
    bean.ZCKHDBB = ApiService.pick(rec, ['ZCKHDBB']);
    bean.ZDKHDBB = ApiService.pick(rec, ['ZDKHDBB']);
    bean.ZDLX = ApiService.pick(rec, ['ZDLX']);
    bean.ZT = ApiService.pick(rec, ['ZT']);
    for (const one of IOfficeApi.arrayOf(rec, 'TODODATA')) {
      bean.TODODATA.push(IOfficeApi.parseTodoItem(ApiService.asRecord(one)));
    }
    for (const one of IOfficeApi.arrayOf(rec, 'SWZXDATA')) {
      bean.SWZXDATA.push(IOfficeApi.parseTodoItem(ApiService.asRecord(one)));
    }
    return bean;
  }

  /** DataTodoBean.java L6-L28 + TODODATABean lx/url（IOfficeList.java L129-L132） */
  private static parseTodoItem(rec: Record<string, Object>): IOfficeTodoItem {
    const item: IOfficeTodoItem = new IOfficeTodoItem();
    item.addName_cn = ApiService.pick(rec, ['addName_cn']);
    item.appid = ApiService.pick(rec, ['appid']);
    item.author_cn = ApiService.pick(rec, ['author_cn']);
    item.content = ApiService.pick(rec, ['content']);
    item.currentnodename = ApiService.pick(rec, ['currentnodename']);
    item.docCreated = ApiService.pick(rec, ['docCreated']);
    item.docNumber = ApiService.pick(rec, ['docNumber']);
    item.draftDep_cn = ApiService.pick(rec, ['draftDep_cn']);
    item.hj = ApiService.pick(rec, ['hj']);
    item.loseEfficacyTime = ApiService.pick(rec, ['loseEfficacyTime']);
    item.mj = ApiService.pick(rec, ['mj']);
    item.nodeName = ApiService.pick(rec, ['nodeName']);
    item.orUnid = ApiService.pick(rec, ['orUnid']);
    item.processId = ApiService.pick(rec, ['processId']);
    item.processName = ApiService.pick(rec, ['processName']);
    item.startTime = ApiService.pick(rec, ['startTime']);
    item.subject = ApiService.pick(rec, ['subject']);
    item.totalTime = ApiService.pick(rec, ['totalTime']);
    item.type = ApiService.pick(rec, ['type']);
    item.lx = ApiService.pick(rec, ['lx']);
    item.url = ApiService.pick(rec, ['url']);
    return item;
  }

  /** IOfficeList.REPAIRBean L57-L103 */
  private static parseRepairSection(value: Object): IOfficeRepairSection | null {
    const rec: Record<string, Object> | null = IOfficeApi.recordOrNull(value);
    if (rec === null) {
      return null;
    }
    const bean: IOfficeRepairSection = new IOfficeRepairSection();
    bean.ADDREPAIR = ApiService.pick(rec, ['ADDREPAIR']);
    bean.DJCS = ApiService.pickNumber(rec, ['DJCS']);
    bean.GPS = ApiService.pickNumber(rec, ['GPS']);
    bean.GXSJ = ApiService.pickNumber(rec, ['GXSJ']);
    bean.LX = ApiService.pick(rec, ['LX']);
    bean.METHOD = ApiService.pick(rec, ['METHOD']);
    bean.OPENAPPLICATION = ApiService.pick(rec, ['OPENAPPLICATION']);
    bean.PARAMS = ApiService.pick(rec, ['PARAMS']);
    bean.PXH = ApiService.pick(rec, ['PXH']);
    bean.SK = ApiService.pick(rec, ['SK']);
    bean.TOTAL = ApiService.pickNumber(rec, ['TOTAL']);
    bean.URL = ApiService.pick(rec, ['URL']);
    bean.YYFL = ApiService.pick(rec, ['YYFL']);
    bean.YYID = ApiService.pick(rec, ['YYID']);
    bean.YYMC = ApiService.pick(rec, ['YYMC']);
    bean.YYMS = ApiService.pick(rec, ['YYMS']);
    bean.YYTB = ApiService.pick(rec, ['YYTB']);
    bean.ZCKHDBB = ApiService.pick(rec, ['ZCKHDBB']);
    bean.ZDLX = ApiService.pick(rec, ['ZDLX']);
    bean.ZT = ApiService.pick(rec, ['ZT']);
    for (const one of IOfficeApi.arrayOf(rec, 'REPAIRDATA')) {
      bean.REPAIRDATA.push(IOfficeApi.parseRepairItem(ApiService.asRecord(one)));
    }
    return bean;
  }

  /** IOfficeList.REPAIRBean.REPAIRDATABean L80-L102 */
  private static parseRepairItem(rec: Record<string, Object>): IOfficeRepairItem {
    const item: IOfficeRepairItem = new IOfficeRepairItem();
    item.ACCEPTSTATUS = ApiService.pick(rec, ['ACCEPTSTATUS']);
    item.ACCEPTSTATUSCODE = ApiService.pickNumber(rec, ['ACCEPTSTATUSCODE']);
    item.APPLCANTID = ApiService.pick(rec, ['APPLCANTID']);
    item.APPLYSTATUS = ApiService.pick(rec, ['APPLYSTATUS']);
    item.APPLYSTATUSCODE = ApiService.pickNumber(rec, ['APPLYSTATUSCODE']);
    item.AVATOR = ApiService.pick(rec, ['AVATOR']);
    item.CREATETIME = ApiService.pick(rec, ['CREATETIME']);
    item.ID = ApiService.pick(rec, ['ID']);
    item.IMAGESURL = ApiService.pick(rec, ['IMAGESURL']);
    item.ISACCEPTED = ApiService.pickNumber(rec, ['ISACCEPTED']);
    item.ISCANCELED = ApiService.pickNumber(rec, ['ISCANCELED']);
    item.ISDELEGATED = ApiService.pickNumber(rec, ['ISDELEGATED']);
    item.LX = ApiService.pick(rec, ['LX']);
    item.NAME = ApiService.pick(rec, ['NAME']);
    item.PHONE = ApiService.pick(rec, ['PHONE']);
    item.PLACE = ApiService.pick(rec, ['PLACE']);
    item.PROBLEMDESC = ApiService.pick(rec, ['PROBLEMDESC']);
    item.TYPE = ApiService.pick(rec, ['TYPE']);
    item.TYPEID = ApiService.pick(rec, ['TYPEID']);
    item.UPDATETIME = ApiService.pick(rec, ['UPDATETIME']);
    item.URL = ApiService.pick(rec, ['URL']);
    return item;
  }

  /** IOfficeList.MESSAGEBean L18-L48 */
  private static parseMessageSection(value: Object): IOfficeMessageSection | null {
    const rec: Record<string, Object> | null = IOfficeApi.recordOrNull(value);
    if (rec === null) {
      return null;
    }
    const bean: IOfficeMessageSection = new IOfficeMessageSection();
    bean.LX = ApiService.pick(rec, ['LX']);
    bean.PXH = ApiService.pick(rec, ['PXH']);
    bean.TOTAL = ApiService.pickNumber(rec, ['TOTAL']);
    bean.YYDM = ApiService.pick(rec, ['YYDM']);
    bean.YYID = ApiService.pick(rec, ['YYID']);
    bean.YYMC = ApiService.pick(rec, ['YYMC']);
    bean.ZCKHDBB = ApiService.pick(rec, ['ZCKHDBB']);
    bean.ZT = ApiService.pick(rec, ['ZT']);
    for (const one of IOfficeApi.arrayOf(rec, 'MESSAGEDATA')) {
      bean.MESSAGEDATA.push(IOfficeApi.parseMessageItem(ApiService.asRecord(one)));
    }
    return bean;
  }

  /** IOfficeList.MESSAGEBean.MESSAGEDATABean L29-L48 */
  private static parseMessageItem(rec: Record<string, Object>): IOfficeMessageItem {
    const item: IOfficeMessageItem = new IOfficeMessageItem();
    item.BEGIN_TIME = ApiService.pick(rec, ['BEGIN_TIME']);
    item.BODY_UUID = ApiService.pick(rec, ['BODY_UUID']);
    item.CONTENT = ApiService.pick(rec, ['CONTENT']);
    item.EXT = IOfficeApi.parseAppBean(rec['EXT']);
    item.ISREAD = ApiService.pickNumber(rec, ['ISREAD']);
    item.LX = ApiService.pick(rec, ['LX']);
    item.SENDBY = ApiService.pick(rec, ['SENDBY']);
    item.SENDTIME = ApiService.pick(rec, ['SENDTIME']);
    item.SUBTITLE = ApiService.pick(rec, ['SUBTITLE']);
    item.TITLE = ApiService.pick(rec, ['TITLE']);
    item.TYPE = ApiService.pick(rec, ['TYPE']);
    item.URL = ApiService.pick(rec, ['URL']);
    item.USER_NAME = ApiService.pick(rec, ['USER_NAME']);
    item.XLH = ApiService.pick(rec, ['XLH']);
    item.YYID = ApiService.pick(rec, ['YYID']);
    item.YYMC = ApiService.pick(rec, ['YYMC']);
    item.channelCode = ApiService.pick(rec, ['channelCode']);
    item.isEmc = ApiService.pickNumber(rec, ['isEmc']);
    return item;
  }

  /** AppBean.java + AppInfo.java 最小字段（EXT/NEWSLIST 点击路由用） */
  private static parseAppBean(value: Object): IOfficeAppBean | null {
    const rec: Record<string, Object> | null = IOfficeApi.recordOrNull(value);
    if (rec === null) {
      return null;
    }
    const bean: IOfficeAppBean = new IOfficeAppBean();
    bean.YYID = ApiService.pick(rec, ['YYID']);
    bean.YYMC = ApiService.pick(rec, ['YYMC']);
    bean.URL = ApiService.pick(rec, ['URL']);
    bean.LX = ApiService.pick(rec, ['LX']);
    bean.OPENAPPLICATION = ApiService.pick(rec, ['OPENAPPLICATION']);
    bean.YYTB = ApiService.pick(rec, ['YYTB']);
    bean.PXH = ApiService.pick(rec, ['PXH']);
    bean.XLH = ApiService.pick(rec, ['XLH']);
    bean.MS = ApiService.pick(rec, ['MS']);
    bean.xxTitle = ApiService.pick(rec, ['xxTitle']);
    bean.xxContent = ApiService.pick(rec, ['xxContent']);
    bean.xxTime = ApiService.pick(rec, ['xxTime']);
    bean.xxSender = ApiService.pick(rec, ['xxSender']);
    return bean;
  }

  /** MainList.Data2Bean L374-L410（SEEYONCOORDINATION / SEEYONNOTICE 共用） */
  private static parseNewsSection(value: Object): IOfficeNewsSection | null {
    const rec: Record<string, Object> | null = IOfficeApi.recordOrNull(value);
    if (rec === null) {
      return null;
    }
    const bean: IOfficeNewsSection = new IOfficeNewsSection();
    bean.HEIGHT = ApiService.pickNumber(rec, ['HEIGHT']);
    bean.IS_FLEXIBLE_PIC = ApiService.pick(rec, ['IS_FLEXIBLE_PIC']);
    bean.STYLE = ApiService.pick(rec, ['STYLE']);
    bean.YYID = ApiService.pick(rec, ['YYID']);
    bean.YYMC = ApiService.pick(rec, ['YYMC']);
    bean.URL = ApiService.pick(rec, ['URL']);
    bean.LX = ApiService.pick(rec, ['LX']);
    bean.OPENAPPLICATION = ApiService.pick(rec, ['OPENAPPLICATION']);
    for (const one of IOfficeApi.arrayOf(rec, 'NEWSLIST')) {
      bean.NEWSLIST.push(IOfficeApi.parseNewsItem(ApiService.asRecord(one)));
    }
    return bean;
  }

  /** MainList.Data2Bean.NEWSLISTBean L412-L416 + AppBean 字段 */
  private static parseNewsItem(rec: Record<string, Object>): IOfficeNewsItem {
    const item: IOfficeNewsItem = new IOfficeNewsItem();
    item.PICTURE = ApiService.pick(rec, ['PICTURE']);
    item.SUBTITLE = ApiService.pick(rec, ['SUBTITLE']);
    item.TIME = ApiService.pick(rec, ['TIME']);
    item.TITLE = ApiService.pick(rec, ['TITLE']);
    item.YYID = ApiService.pick(rec, ['YYID']);
    item.YYMC = ApiService.pick(rec, ['YYMC']);
    item.URL = ApiService.pick(rec, ['URL']);
    item.LX = ApiService.pick(rec, ['LX']);
    return item;
  }
}
