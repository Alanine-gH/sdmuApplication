/**
 * ZHY（智慧校园/迎新中心）数据层 — 1:1 抄录 APK ZhyModel（module/main/g/i.java，注释"ZhyModel.java"）
 * 与 ZhyFactory（module/main/f.java）。独立文件，不改共享 Api.ets / ApiService.ets。
 *
 * 【接口 1：getCreditCloud】i.java L14-L16：
 *   Q0(e.d(this.a.g("getCreditCloud"), k.m(new HashMap())), cVar)
 *   → ZhyFactory（f.java）：a()="api"、b()="homepageModule"、c()=string 资源 mobile_api，
 *     g(path)=AbstractHttpUrlFactory.e(SCHOOL, c(), a(), b(), path)
 *     = 校服务器 + "/" + mobile_api + "/api/homepageModule/" + path
 *   → e.d = POST_CONTENT + 头 {Access-Token(AES), Unique-Code} + body AES 加密（无参数，空 HashMap）。
 *   HAP 等价通道 = ApiService.bizJson(HOME_BASE + 'getCreditCloud', 'POST', {})
 *   （与 Api.ets 已有 TODO_LIST/HOME_TAB/HOME_OFFICE 同一 /mobileapi_ydxy/api/homepageModule/* 家族）。
 *
 * 【接口 2：getHomeTab】MainModelV2（module/main/g/b.java）W0 L42-L46：
 *   e.d(b.g("getHomeTab"), k.m(new HashMap())) → R0(..., ArrayList<MainTab>)
 *   MainFragmentV3.d2() L434-L438 登录后请求，成功 g() L200-L210：
 *     m2() 按 SORT 升序排 → initViewPagerData() 按 ID 建 Tab（L534-L542：
 *     "1"→WMHFragment、"2"→ICampusFragment、"3"→IOfficeFragment.j2()、"4"→ZHYFragment.W1()）；
 *     失败 b() L176-L187：仅保留 WMHFragment 一个 Tab（HAP 接线方案同此降级）。
 *
 * 【接口 3：NewsActivity 数据】不请求网络：CenterDetailActivity L56-L61 把
 *   SubModuleListBean.news 整组 JSON + from(center.name) 通过 intent 传给 NewsActivity（L72-L75 解析）。
 *   故提供 parseNewsJson 静态方法供页面直解路由参（同 Gson b().e() 语义）。
 */
import { BusinessError } from '@kit.BasicServicesKit';
import { ApiService, BizJsonResult } from './ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { Constants } from '../data/Constants';
import {
  ZhyAllApp,
  ZhyBean,
  ZhyCenter,
  ZhyCourseBanner,
  ZhyHomeTab,
  ZhyJumpButton,
  ZhyNews,
  ZhyQuickApp,
  ZhyQuickNews,
  ZhyStyleBanner,
  ZhySubModule
} from '../model/ZhyModel';

/** ZhyFactory（f.java L22-L25）：g(path) = 校服务器 + "/" + mobile_api + "/api/homepageModule/" + path */
const HOME_BASE: string = '/mobileapi_ydxy/api/homepageModule/';

/** 服务端图标字段→可加载 URL（APK i.e(0, icon, imageView, ...) 对相对路径补图片域，同 HAP 其他页口径） */
const IMAGE_PATH: string = '/mobileapi_ydxy/open/image/';

export class ZhyApi {
  /** 接口 1（i.java L15）：getCreditCloud，无参 POST */
  static readonly CREDIT_CLOUD: string = HOME_BASE + 'getCreditCloud';
  /** 接口 2（g/b.java L44）：getHomeTab，无参 POST */
  static readonly HOME_TAB: string = HOME_BASE + 'getHomeTab';

  /** i.T0 → ZhyBean{center,jumpButton}；失败返回空 Bean（页面按源码 MultiStateView error/empty 展示） */
  static async getCreditCloud(): Promise<ApiResponse<ZhyBean>> {
    const result: BizJsonResult = await ApiService.bizJson(ZhyApi.CREDIT_CLOUD, 'POST', {});
    if (result.code !== 0) {
      return new ApiResponse<ZhyBean>(result.code, result.message, new ZhyBean());
    }
    return new ApiResponse<ZhyBean>(0, result.message, ZhyApi.parseBean(result.data));
  }

  /** g/b.W0 → MainTab[]；调用方需按 sortNum 升序排（MainFragmentV3.m2 L578-L580） */
  static async getHomeTabs(): Promise<ApiResponse<ZhyHomeTab[]>> {
    const result: BizJsonResult = await ApiService.bizJson(ZhyApi.HOME_TAB, 'POST', {});
    if (result.code !== 0) {
      return new ApiResponse<ZhyHomeTab[]>(result.code, result.message, []);
    }
    const tabs: ZhyHomeTab[] = [];
    for (const one of ApiService.extractArray(result.data)) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const tab: ZhyHomeTab = new ZhyHomeTab();
      tab.ID = ApiService.pick(rec, ['ID']);
      tab.NAME = ApiService.pick(rec, ['NAME']);
      tab.SORT = ApiService.pick(rec, ['SORT']);
      tab.STATUS = ApiService.pick(rec, ['STATUS']);
      tab.sortNum = ApiService.pickNumber(rec, ['SORT']);
      tabs.push(tab);
    }
    return new ApiResponse<ZhyHomeTab[]>(0, result.message, tabs);
  }

  /** ZhyBean（ZhyBean.java L7-L9）：两个顶层数组 */
  static parseBean(data: Object): ZhyBean {
    const bean: ZhyBean = new ZhyBean();
    const rec: Record<string, Object> = ApiService.asRecord(data);
    bean.center = ZhyApi.parseCenters(rec['center']);
    bean.jumpButton = ZhyApi.parseJumpButtons(rec['jumpButton']);
    return bean;
  }

  private static parseCenters(value: Object): ZhyCenter[] {
    const list: ZhyCenter[] = [];
    if (!Array.isArray(value)) {
      return list;
    }
    for (const one of value as Object[]) {
      list.push(ZhyApi.parseCenter(ApiService.asRecord(one)));
    }
    return list;
  }

  /** CenterBean（L11-L19）：colors 逗号色串 + quickApps/quickNews/subModuleList 三组子数据 */
  private static parseCenter(rec: Record<string, Object>): ZhyCenter {
    const center: ZhyCenter = new ZhyCenter();
    center.colors = ApiService.pick(rec, ['colors']);
    center.description = ApiService.pick(rec, ['description']);
    center.icon = ApiService.pick(rec, ['icon']);
    center.id = ApiService.pick(rec, ['id']);
    center.name = ApiService.pick(rec, ['name']);
    center.quickApps = ZhyApi.parseQuickApps(rec['quickApps']);
    center.quickNews = ZhyApi.parseQuickNews(rec['quickNews']);
    center.subModuleList = ZhyApi.parseSubModules(rec['subModuleList']);
    return center;
  }

  private static parseJumpButtons(value: Object): ZhyJumpButton[] {
    const list: ZhyJumpButton[] = [];
    if (!Array.isArray(value)) {
      return list;
    }
    for (const one of value as Object[]) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const item: ZhyJumpButton = new ZhyJumpButton();
      item.name = ApiService.pick(rec, ['name']);
      item.url = ApiService.pick(rec, ['url']);
      list.push(item);
    }
    return list;
  }

  private static parseQuickApps(value: Object): ZhyQuickApp[] {
    const list: ZhyQuickApp[] = [];
    if (!Array.isArray(value)) {
      return list;
    }
    for (const one of value as Object[]) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const item: ZhyQuickApp = new ZhyQuickApp();
      item.icon = ApiService.pick(rec, ['icon']);
      item.id = ApiService.pick(rec, ['id']);
      item.name = ApiService.pick(rec, ['name']);
      item.type = ApiService.pick(rec, ['type']);
      item.url = ApiService.pick(rec, ['url']);
      list.push(item);
    }
    return list;
  }

  private static parseQuickNews(value: Object): ZhyQuickNews[] {
    const list: ZhyQuickNews[] = [];
    if (!Array.isArray(value)) {
      return list;
    }
    for (const one of value as Object[]) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const item: ZhyQuickNews = new ZhyQuickNews();
      item.content = ApiService.pick(rec, ['content']);
      item.create_time = ApiService.pickNumber(rec, ['create_time']);
      item.name = ApiService.pick(rec, ['name']);
      item.source_type = ApiService.pick(rec, ['source_type']);
      item.title = ApiService.pick(rec, ['title']);
      item.url = ApiService.pick(rec, ['url']);
      list.push(item);
    }
    return list;
  }

  private static parseSubModules(value: Object): ZhySubModule[] {
    const list: ZhySubModule[] = [];
    if (!Array.isArray(value)) {
      return list;
    }
    for (const one of value as Object[]) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const sub: ZhySubModule = new ZhySubModule();
      sub.type = ApiService.pick(rec, ['type']);
      sub.id = ApiService.pick(rec, ['id']);
      sub.module_id = ApiService.pick(rec, ['module_id']);
      sub.name = ApiService.pick(rec, ['name']);
      sub.allApps = ZhyApi.parseAllApps(rec['allApps']);
      sub.courseBanner = ZhyApi.parseCourseBanners(rec['courseBanner']);
      sub.styleBanner = ZhyApi.parseStyleBanners(rec['styleBanner']);
      sub.news = ZhyApi.parseNewsList(rec['news']);
      list.push(sub);
    }
    return list;
  }

  private static parseAllApps(value: Object): ZhyAllApp[] {
    const list: ZhyAllApp[] = [];
    if (!Array.isArray(value)) {
      return list;
    }
    for (const one of value as Object[]) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const item: ZhyAllApp = new ZhyAllApp();
      item.icon = ApiService.pick(rec, ['icon']);
      item.id = ApiService.pick(rec, ['id']);
      item.name = ApiService.pick(rec, ['name']);
      item.type = ApiService.pick(rec, ['type']);
      item.url = ApiService.pick(rec, ['url']);
      list.push(item);
    }
    return list;
  }

  private static parseCourseBanners(value: Object): ZhyCourseBanner[] {
    const list: ZhyCourseBanner[] = [];
    if (!Array.isArray(value)) {
      return list;
    }
    for (const one of value as Object[]) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const item: ZhyCourseBanner = new ZhyCourseBanner();
      item.icon = ApiService.pick(rec, ['icon']);
      item.id = ApiService.pick(rec, ['id']);
      item.name = ApiService.pick(rec, ['name']);
      item.url = ApiService.pick(rec, ['url']);
      list.push(item);
    }
    return list;
  }

  private static parseStyleBanners(value: Object): ZhyStyleBanner[] {
    const list: ZhyStyleBanner[] = [];
    if (!Array.isArray(value)) {
      return list;
    }
    for (const one of value as Object[]) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const item: ZhyStyleBanner = new ZhyStyleBanner();
      item.dept_id = ApiService.pick(rec, ['dept_id']);
      item.dept_name = ApiService.pick(rec, ['dept_name']);
      item.description = ApiService.pick(rec, ['description']);
      item.icon = ApiService.pick(rec, ['icon']);
      item.id = ApiService.pick(rec, ['id']);
      item.url = ApiService.pick(rec, ['url']);
      item.user_id = ApiService.pick(rec, ['user_id']);
      item.user_name = ApiService.pick(rec, ['user_name']);
      list.push(item);
    }
    return list;
  }

  /** NewsBean 数组（SubModuleListBean.news / NewsActivity jsonStr 共用） */
  static parseNewsList(value: Object): ZhyNews[] {
    const list: ZhyNews[] = [];
    if (!Array.isArray(value)) {
      return list;
    }
    for (const one of value as Object[]) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const item: ZhyNews = new ZhyNews();
      item.create_time = ApiService.pickNumber(rec, ['create_time']);
      item.id = ApiService.pick(rec, ['id']);
      item.name = ApiService.pick(rec, ['name']);
      item.source_type = ApiService.pick(rec, ['source_type']);
      item.title = ApiService.pick(rec, ['title']);
      item.url = ApiService.pick(rec, ['url']);
      list.push(item);
    }
    return list;
  }

  /** CenterDetailActivity.y(Intent) L247：jsonStr → Gson(ZhyBean.CenterBean)；解析失败返回 null（页面空态） */
  static parseCenterJson(json: string): ZhyCenter | null {
    if (json === '') {
      return null;
    }
    try {
      const rec: Record<string, Object> = ApiService.asRecord(JSON.parse(json) as Object);
      return ZhyApi.parseCenter(rec);
    } catch (error) {
      const err = error as BusinessError;
      ApiService.logError('ZhyApi parseCenterJson fail: ' + err.message);
      return null;
    }
  }

  /** NewsActivity.y(Intent) L73-L75：jsonStr → Gson(List<NewsBean>) */
  static parseNewsJson(json: string): ZhyNews[] {
    if (json === '') {
      return [];
    }
    try {
      const parsed: Object = JSON.parse(json) as Object;
      return ZhyApi.parseNewsList(parsed);
    } catch (error) {
      const err = error as BusinessError;
      ApiService.logError('ZhyApi parseNewsJson fail: ' + err.message);
      return [];
    }
  }

  /** 图标字段→URL：已 http(s) 直用，否则补 /mobileapi_ydxy/open/image/（同 CenterDetailPage 口径） */
  static iconUrl(icon: string): string {
    if (icon === '') {
      return '';
    }
    if (icon.startsWith('http://') || icon.startsWith('https://')) {
      return icon;
    }
    return Constants.SOCKET_HOST + IMAGE_PATH + icon;
  }

  /** CenterModuleView.setDescription L146-L154：先去 <p></p> 再 Html.fromHtml → HAP 取纯文本 */
  static plainText(html: string): string {
    if (html === '') {
      return '';
    }
    let text: string = html.replace(/<[^>]*>/g, '');
    text = text.replace(/&nbsp;/g, ' ');
    text = text.replace(/&lt;/g, '<');
    text = text.replace(/&gt;/g, '>');
    text = text.replace(/&quot;/g, '"');
    text = text.replace(/&#39;/g, "'");
    text = text.replace(/&amp;/g, '&');
    return text.trim();
  }
}
