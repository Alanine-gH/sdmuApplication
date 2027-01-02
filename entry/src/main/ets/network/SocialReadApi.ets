import { BusinessError } from '@kit.BasicServicesKit';
import { ApiService, BizJsonResult } from './ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { HttpClient } from './HttpClient';
import { LoginSession } from './LoginSession';
import { Constants } from '../data/Constants';
import { UrlSecurityHelper } from '../common/UrlSecurityHelper';
import { SocialReadRoute } from '../model/SocialReadModel';

/**
 * 校园动态「阅读」网络层 — 独立文件，不改共享 Api.ets / ApiService.ets。
 *
 * 【源码证据】
 *   1) SocialFactory（social/d/a.java:15-24, 47-64）：
 *        a()="api"、b()="circle"、c()=c.f12863a(mobileapi_ydxy)；
 *        i="freshpapers"、j="addviewnum"。
 *   2) SocialModel.o（social/d/b/b.java:245-253，ReadActivity 列表）：
 *        e.b(d(ServerType.LIANYI, "freshpapers"))；
 *        f13171d.put("pageNum", i+"") / put("pageSize", i2+"")；
 *        f13170c.put("xxdm", b.f12860a)（登录学校代码）。
 *      → GET https://www.yibaogao.com/mobileapi_ydxy/api/circle/freshpapers（LIANYI/push 域，加密 data= 参数）。
 *      HAP 同通道：HttpClient.pushBizGet（含 xxdm 头/lianyi 主机 Api.PUSH_HOST）+ ApiService.parsePushBizResult；
 *      与既有 ApiService.pushGetFreshPapers(2239-2244) 完全等价，本文件仅为不动共享层而自持端点常量。
 *   3) SocialModel.K0（social/d/b/b.java:123-131，ReadDetailActivity 浏览计数）：
 *        e.d(d(ServerType.SCHOOL, "addviewnum"))；map.put("xlh", str)；f13170c.put("xxdm", ...)。
 *      → POST <校方直连>/mobileapi_ydxy/api/circle/addviewnum，加密 body {xlh}；
 *      HAP 同通道：HttpClient.bizRequest(path,'POST',{xlh})（SOCKET_HOST + path；与 ApiService.addViewNum 2388-2390 等价）。
 *   4) ReadDetailActivity.L2(url)（:110-132）Cookie：
 *        strE = lifemanager.d.a.e(null,false) = Hawk "randomBase64AESKey" → HAP LoginSession.aesKey；
 *        strE=="" → 直接 return（不写 accessToken、不写 uniqueCode）；
 *        K2()：HeadParamsEntity 仅 userId/userType/sessionKey/xxdm 四字段 → "Access-Token" 明文；
 *        c.i(Access-Token, strE) = AES→Base64 → 写 Cookie "accessToken=<密文>"；
 *        d.a.d() = Hawk "onlyCode" → 写 Cookie "uniqueCode=<onlyCode>"。
 *        HAP 等价：HttpClient.buildWebEncryptedAccessToken()（4 字段 AES，WebViewPage/LightAppPage 同款）。
 *        HAP 安全加固：凭据 Cookie 只写 UrlSecurityHelper.isTrustedAuthHost(url) 的受信任校园/合作域，不泄露给第三方文章域。
 */
export class SocialReadApi {
  /** Api.PUSH_HOST（lianyi_url_release，Api.ets:382）；不在共享 Api.ets 增删常量 */
  static readonly PUSH_HOST: string = 'https://www.yibaogao.com';
  /** SocialFactory i="freshpapers" + api/circle/mobileapi_ydxy */
  static readonly FRESH_PAPERS_PATH: string = '/mobileapi_ydxy/api/circle/freshpapers';
  /** SocialFactory j="addviewnum" + api/circle/mobileapi_ydxy */
  static readonly ADD_VIEW_NUM_PATH: string = '/mobileapi_ydxy/api/circle/addviewnum';

  /**
   * 源码 SocialModel.o：GET freshpapers {pageNum, pageSize}（LIANYI 加密 GET）。
   * push 域当前不可达时 HttpClient.pushBizGet 返回真实网络错误码，页面显示真实错误态（绝不 mock）。
   */
  static async getFreshPapers(pageNum: number,
    pageSize: number = SocialReadRoute.PAGE_SIZE): Promise<BizJsonResult> {
    const params: Record<string, Object> = {
      'pageNum': String(pageNum),
      'pageSize': String(pageSize)
    };
    const response: ApiResponse<Object> = await HttpClient.pushBizGet(
      SocialReadApi.PUSH_HOST + SocialReadApi.FRESH_PAPERS_PATH, params);
    return ApiService.parsePushBizResult(response);
  }

  /**
   * 源码 SocialModel.K0：POST addviewnum {xlh}（SCHOOL 校方直连加密 POST）。
   * 对应 ReadDetailActivity.java:183-187：id 非空才调用；Presenter 回调 p0(String) 为空实现（:201-203）。
   */
  static async addViewNum(xlh: string): Promise<ApiResponse<Object>> {
    return HttpClient.bizRequest(SocialReadApi.ADD_VIEW_NUM_PATH, 'POST', { 'xlh': xlh });
  }

  /**
   * 源码 ReadDetailActivity.L2(url)（:110-132）Cookie 注入清单。
   * 返回 ["accessToken=<AES>", "uniqueCode=<onlyCode>"]；aesKey 为空或非受信任域返回空数组。
   */
  static buildWebCookies(url: string): string[] {
    const cookies: string[] = [];
    // 源码 :112-115：strE(randomBase64AESKey) 为空直接 return，两个 Cookie 都不写
    if (LoginSession.aesKey === '') {
      return cookies;
    }
    // HAP 既有安全边界（WebViewPage/LightAppPage/UrlSecurityHelper）：凭据只发受信任域名
    if (!UrlSecurityHelper.isTrustedAuthHost(url)) {
      return cookies;
    }
    let accessToken: string = '';
    try {
      // 源码 K2()+c.i：4 字段明文 AT → AES(strE) → Base64
      accessToken = HttpClient.buildWebEncryptedAccessToken();
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('SocialReadDetail enc AT fail: ' + be.message);
    }
    if (accessToken !== '') {
      cookies.push('accessToken=' + accessToken);
    }
    // 源码 :128-129：uniqueCode = d.a.d()（仅登录会话 onlyCode）；空值回退常量，与 WebViewPage.seedCookies 一致
    const uniqueCode: string = LoginSession.onlyCode === '' ? Constants.UNIQUE_CODE : LoginSession.onlyCode;
    cookies.push('uniqueCode=' + uniqueCode);
    return cookies;
  }
}
