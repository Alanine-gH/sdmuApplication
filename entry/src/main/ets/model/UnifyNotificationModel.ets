/**
 * 统一资讯（统一通知）实体 — 1:1 对应 APK 反编译 Gson 字段（temp/jadx_final/sources）：
 *  - UnifyNotificationConfigBean.java：JKDZQZ / LMS / MKID / MKMC
 *  - MainList.Data17Bean.TabBean.java：LMLX / LMMC / LMSSMKID / SFXSSY / SFXSYD / ZXLMID
 *  - UnifyNotificationBean.java：creator / date / id / isReaded / pic / title / top / type / url / website
 *  - UnifyNotificationDetailBean.java：activityTitle / creator / date / portalContent / title / website
 *  - PortalContentBean.java：content / attachmentList
 *  - AttachmentBean.java：attachmentName / attachmentUrl
 *  - UnifyNotificationReadBean.java：id / type（构造 (id, "2") 已读上报）
 * 页面：pages/UnifyNotificationPage.ets（UnifyNotificationActivity2.java）
 */

/** MainList.Data17Bean.TabBean：统一资讯栏目 Tab（LMMC 栏目名，LMLX 栏目类型，ZXLMID 当前栏目 ID） */
export class UnifyNotificationTabBean {
  LMLX: string = '';
  LMMC: string = '';
  LMSSMKID: string = '';
  SFXSSY: number = 0;
  /** 1=显示未读红点（C.d(tabBean.getSFXSYD() == 1)） */
  SFXSYD: number = 0;
  ZXLMID: string = '';
}

/** UnifyNotificationConfigBean：getInfomationMKConfig 响应（JKDZQZ=接口地址前缀，LMS=栏目列表） */
export class UnifyNotificationConfigBean {
  JKDZQZ: string = '';
  MKID: string = '';
  MKMC: string = '';
  LMS: UnifyNotificationTabBean[] = [];
}

/** UnifyNotificationBean：listFromPortal 列表行 */
export class UnifyNotificationBean {
  creator: string = '';
  date: string = '';
  id: string = '';
  /** "0"=未读 "1"=已读 */
  isReaded: string = '';
  pic: string = '';
  title: string = '';
  /** "1"=置顶（adapter 取 top 图标） */
  top: string = '';
  type: string = '';
  /** 非空且以 http 开头 → 外链 WebView，否则走 detailFromPortal 内文详情 */
  url: string = '';
  /** 来源（空则回退 creator） */
  website: string = '';
}

/** UnifyNotificationReadBean：setRead 上报项（源码 new UnifyNotificationReadBean(id, "2")） */
export class UnifyNotificationReadBean {
  id: string = '';
  type: string = '';

  constructor(id: string, type: string) {
    this.id = id;
    this.type = type;
  }
}

/** AttachmentBean：详情附件（tvName 空显示"附件"） */
export class UnifyNotificationAttachmentBean {
  attachmentName: string = '';
  attachmentUrl: string = '';
}

/** PortalContentBean：详情正文与附件 */
export class UnifyNotificationPortalContentBean {
  content: string = '';
  attachmentList: UnifyNotificationAttachmentBean[] = [];
}

/** UnifyNotificationDetailBean：detailFromPortal 响应（activityTitle 由页面写入当前 Tab LMMC） */
export class UnifyNotificationDetailBean {
  activityTitle: string = '';
  creator: string = '';
  date: string = '';
  portalContent: UnifyNotificationPortalContentBean = new UnifyNotificationPortalContentBean();
  title: string = '';
  website: string = '';
}
