/**
 * I办公（IOffice）实体 — 字段 1:1 对应 APK 反编译 Gson 模型，供 getOffice 聚合页渲染。
 *
 * 【源码证据】（temp/jadx_final/sources/com/lysoft/android/report/mobile_campus/）
 *   - module/main/entity/IOfficeList.java L9-L16：TODO / SWZX / DAIYUE / REPAIR / MESSAGE /
 *     SEEYONCOORDINATION / SEEYONNOTICE 七个分区（服务端可只下发其中若干个，缺省为 null）。
 *   - IOfficeList.TODOBean L105-L133：TODO 与 SWZX / DAIYUE 共用同一分区结构，
 *     列表字段为 TODODATA / SWZXDATA，元素 TODODATABean 继承 DataTodoBean（L129-L132 额外 lx/url）。
 *   - lyyd/oa/todo/entity/DataTodoBean.java L6-L28：addName_cn / appid / author_cn / content /
 *     currentnodename / docCreated / docNumber / draftDep_cn / hj / loseEfficacyTime / mj /
 *     nodeName / orUnid / processId / processName / startTime / subject / totalTime / type。
 *   - IOfficeList.REPAIRBean L57-L103：ADDREPAIR / LX / METHOD / OPENAPPLICATION / PARAMS /
 *     REPAIRDATA / TOTAL / URL / YYID / YYMC 等；REPAIRDATABean L80-L102 含 PROBLEMDESC /
 *     IMAGESURL / NAME / PLACE / URL / LX。
 *   - IOfficeList.MESSAGEBean L18-L48：MESSAGEDATA / TOTAL / YYID / YYMC / LX 等；
 *     MESSAGEDATABean L29-L48 含 SUBTITLE / TITLE / TYPE / URL / EXT / XLH / channelCode / isEmc /
 *     CONTENT / SENDBY / SENDTIME。
 *   - IOfficeList.OAXTBean / OATZBean L51-L55：均 extends MainList.Data2Bean；
 *     MainList.Data2Bean L374-L410：HEIGHT / IS_FLEXIBLE_PIC / NEWSLIST / STYLE；
 *     NEWSLISTBean L412-L416：PICTURE / SUBTITLE / TIME / TITLE（其余继承 AppBean）。
 *   - module/app/entity/AppBean.java + baseapp work main apps entity AppInfo.java：
 *     YYID / YYMC / URL / LX / OPENAPPLICATION / YYTB / PXH / XLH / MS + xxTitle / xxContent /
 *     xxTime / xxSender（LX=16 消息详情分支使用）。
 *   - 使用方：module/main/view/IOfficeFragment.java（Z1/f2/e2/b2/a2/d2/c2）；
 *     接口：network/IOfficeApi.ets；页面：components/IOfficeTab.ets。
 */

/** AppBean 最小字段集（module/app/entity/AppBean.java + AppInfo.java；xx* 为 LX=16 详情入参） */
export class IOfficeAppBean {
  YYID: string = '';
  YYMC: string = '';
  URL: string = '';
  LX: string = '';
  OPENAPPLICATION: string = '';
  YYTB: string = '';
  PXH: string = '';
  XLH: string = '';
  MS: string = '';
  xxTitle: string = '';
  xxContent: string = '';
  xxTime: string = '';
  xxSender: string = '';
}

/** IOfficeList.TODOBean.TODODATABean = DataTodoBean + lx/url（IOfficeList.java L129-L132） */
export class IOfficeTodoItem {
  addName_cn: string = '';
  appid: string = '';
  author_cn: string = '';
  content: string = '';
  currentnodename: string = '';
  docCreated: string = '';
  docNumber: string = '';
  draftDep_cn: string = '';
  hj: string = '';
  loseEfficacyTime: string = '';
  mj: string = '';
  nodeName: string = '';
  orUnid: string = '';
  processId: string = '';
  processName: string = '';
  startTime: string = '';
  subject: string = '';
  totalTime: string = '';
  type: string = '';
  /** TODODATABean 扩展字段 */
  lx: string = '';
  url: string = '';
}

/** IOfficeList.TODOBean（L105-L133）：TODO / SWZX / DAIYUE 共用结构 */
export class IOfficeTodoSection {
  DJCS: number = 0;
  GPS: number = 0;
  GXSJ: number = 0;
  LX: string = '';
  METHOD: string = '';
  OPENAPPLICATION: string = '';
  PXH: string = '';
  SK: string = '';
  SWZXDATA: IOfficeTodoItem[] = [];
  TODODATA: IOfficeTodoItem[] = [];
  TOTAL: number = 0;
  URL: string = '';
  XXTS: string = '';
  YYFL: string = '';
  YYID: string = '';
  YYMC: string = '';
  YYMS: string = '';
  YYTB: string = '';
  ZCKHDBB: string = '';
  ZDKHDBB: string = '';
  ZDLX: string = '';
  ZT: string = '';
}

/** IOfficeList.REPAIRBean.REPAIRDATABean（L80-L102） */
export class IOfficeRepairItem {
  ACCEPTSTATUS: string = '';
  ACCEPTSTATUSCODE: number = 0;
  APPLCANTID: string = '';
  APPLYSTATUS: string = '';
  APPLYSTATUSCODE: number = 0;
  AVATOR: string = '';
  CREATETIME: string = '';
  ID: string = '';
  IMAGESURL: string = '';
  ISACCEPTED: number = 0;
  ISCANCELED: number = 0;
  ISDELEGATED: number = 0;
  LX: string = '';
  NAME: string = '';
  PHONE: string = '';
  PLACE: string = '';
  PROBLEMDESC: string = '';
  TYPE: string = '';
  TYPEID: string = '';
  UPDATETIME: string = '';
  URL: string = '';
}

/** IOfficeList.REPAIRBean（L57-L103） */
export class IOfficeRepairSection {
  ADDREPAIR: string = '';
  DJCS: number = 0;
  GPS: number = 0;
  GXSJ: number = 0;
  LX: string = '';
  METHOD: string = '';
  OPENAPPLICATION: string = '';
  PARAMS: string = '';
  PXH: string = '';
  REPAIRDATA: IOfficeRepairItem[] = [];
  SK: string = '';
  TOTAL: number = 0;
  URL: string = '';
  YYFL: string = '';
  YYID: string = '';
  YYMC: string = '';
  YYMS: string = '';
  YYTB: string = '';
  ZCKHDBB: string = '';
  ZDLX: string = '';
  ZT: string = '';
}

/** IOfficeList.MESSAGEBean.MESSAGEDATABean（L29-L48） */
export class IOfficeMessageItem {
  BEGIN_TIME: string = '';
  BODY_UUID: string = '';
  CONTENT: string = '';
  EXT: IOfficeAppBean | null = null;
  ISREAD: number = 0;
  LX: string = '';
  SENDBY: string = '';
  SENDTIME: string = '';
  SUBTITLE: string = '';
  TITLE: string = '';
  TYPE: string = '';
  URL: string = '';
  USER_NAME: string = '';
  XLH: string = '';
  YYID: string = '';
  YYMC: string = '';
  channelCode: string = '';
  isEmc: number = 0;
}

/** IOfficeList.MESSAGEBean（L18-L48） */
export class IOfficeMessageSection {
  LX: string = '';
  MESSAGEDATA: IOfficeMessageItem[] = [];
  PXH: string = '';
  TOTAL: number = 0;
  YYDM: string = '';
  YYID: string = '';
  YYMC: string = '';
  ZCKHDBB: string = '';
  ZT: string = '';
}

/** MainList.Data2Bean.NEWSLISTBean（L412-L416）+ AppBean 公共字段 */
export class IOfficeNewsItem {
  PICTURE: string = '';
  SUBTITLE: string = '';
  TIME: string = '';
  TITLE: string = '';
  YYID: string = '';
  YYMC: string = '';
  URL: string = '';
  LX: string = '';
}

/** MainList.Data2Bean（L374-L410）：SEEYONCOORDINATION / SEEYONNOTICE 分区 */
export class IOfficeNewsSection {
  HEIGHT: number = 0;
  IS_FLEXIBLE_PIC: string = '';
  NEWSLIST: IOfficeNewsItem[] = [];
  STYLE: string = '';
  YYID: string = '';
  YYMC: string = '';
  URL: string = '';
  LX: string = '';
  OPENAPPLICATION: string = '';
}

/** IOfficeList（L9-L16）：服务端未下发的分区保持 null（APK 同样跳过渲染） */
export class IOfficeList {
  TODO: IOfficeTodoSection | null = null;
  SWZX: IOfficeTodoSection | null = null;
  DAIYUE: IOfficeTodoSection | null = null;
  REPAIR: IOfficeRepairSection | null = null;
  MESSAGE: IOfficeMessageSection | null = null;
  SEEYONCOORDINATION: IOfficeNewsSection | null = null;
  SEEYONNOTICE: IOfficeNewsSection | null = null;

  /** 是否存在任一非空分区（全部 null 时展示空态） */
  hasSection(): boolean {
    return this.TODO !== null || this.SWZX !== null || this.DAIYUE !== null ||
      this.REPAIR !== null || this.MESSAGE !== null ||
      this.SEEYONCOORDINATION !== null || this.SEEYONNOTICE !== null;
  }
}
