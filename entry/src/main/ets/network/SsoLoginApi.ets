import { hilog } from '@kit.PerformanceAnalysisKit';
import { ApiService, BizJsonResult } from './ApiService';
import { HttpClient } from './HttpClient';
import { LoginSession } from './LoginSession';
import { ApiResponse } from '../model/ResponseModel';
import { SSOEntity, SsoLoginModel, SsoLoginParams, SsoLoginSubmit } from '../model/SsoLoginModel';

const TAG = 0x0000;
const DOMAIN = 'SDMU';

/**
 * SSO 网络层 — 仅封装已核实端点，不改共享 Api.ets / ApiService.ets / HttpClient.ets。
 *
 * 1) 登录提交（MobileCampusSSOPImpl.b → MobileCampusCommonSSOImpl.a → SSOModel.v0 →
 *    BaseModel.Q0 → netutil.e.d(url, k.m(entity))）：
 *      URL = SchoolEntityUtils.a().getServerUrl() + "/" + "mobileapi_ydxy"
 *            + "/open/appsso/login"   （Constant.java f12909b；netconstant.d.c()=学校服务地址）
 *      POST，加密通道：Access-Token/body 均以协商 AES key 加密（netutil.f.s），响应 data 解密（f.y）。
 *      HAP 等价通道 = ApiService.bizJson(path, 'POST', params)（HttpClient.bizRequest 同协议）。
 *      源码依据：sso/impl/common/a.java、netconstant/c.java、netconstant/d.java。
 *
 * 2) singleYbg（MobileCampusSSOPImpl.d(userId) → module.b.g.h.T0 → module.b.d.g("singleYbg")）：
 *      URL = 学校服务地址 + "/mobileapi_ydxy/open/appsso/singleYbg" + "?userId="
 *      netutil.e.b(path).m(true) 后被 h.T0 强制 bVar.j=false → 明文 GET 通道：
 *      Access-Token=明文 HeadParamsEntity、Unique-Code=onlyCode、响应 data 不 AES 解密。
 *      HAP 等价通道 = HttpClient.plainBizGet(path, {userId})（既有公开能力，不改共享层）。
 *      该接口供 AppFragment/AppRouterUtils 拉起奕报告 SSOLoginActivity，不是 SSOActivity 入口流程。
 */
export class SsoLoginApi {
  static readonly LOGIN_PATH: string = '/mobileapi_ydxy/open/appsso/login';
  static readonly SINGLE_YBG_PATH: string = '/mobileapi_ydxy/open/appsso/singleYbg';

  /** SSO 日志：只输出状态/错误码，绝不输出 userId/token/signature/密码等票据值 */
  static log(msg: string): void {
    hilog.info(TAG, DOMAIN, 'sso %{public}s', msg);
  }

  /**
   * SSO 登录：CommonLoginBySSOSumbitEntity（InitSumbitCommonEntity 初始化）加密 POST。
   * APK 启动时 GetKeyUtil 已完成协商（randomBase64AESKey/onlyCode 落 Hawk）；
   * HAP 为懒协商，先 ensureNegotiated() 复用/补齐 aesKey+onlyCode+deviceCode，再发业务请求。
   */
  static async loginBySso(params: SsoLoginParams): Promise<BizJsonResult> {
    const negotiated: boolean = await LoginSession.ensureNegotiated();
    if (!negotiated) {
      const fail: BizJsonResult = { code: -1, message: '加密通道协商失败', data: new Object() };
      return fail;
    }
    const body: Record<string, Object> = SsoLoginSubmit.build(params);
    return await ApiService.bizJson(SsoLoginApi.LOGIN_PATH, 'POST', body);
  }

  /**
   * 查询当前用户对外单点实体（MobileCampusSSOPImpl.d）。
   * 成功后按 Gson 语义解析为 SSOEntity；空 userId / 失败 / 解析为空均返回真实失败码，不伪造实体。
   */
  static async fetchSsoEntity(userId: string): Promise<ApiResponse<SSOEntity>> {
    if (userId === '') {
      return new ApiResponse<SSOEntity>(-1, 'userId 为空', new SSOEntity());
    }
    const response: ApiResponse<Object> = await HttpClient.plainBizGet(
      SsoLoginApi.SINGLE_YBG_PATH, { 'userId': userId });
    if (response.code !== 0) {
      return new ApiResponse<SSOEntity>(response.code, response.message, new SSOEntity());
    }
    const entity: SSOEntity | null = SsoLoginModel.parseSsoEntity(response.data);
    if (entity === null) {
      // 等价 netutil.c.h Gson 解析为 null → onFailed("-4010")；
      // 若 HttpClient 把对象包装进 data 字段（如 {data:{...}}）亦视为解析失败，保持真实。
      return new ApiResponse<SSOEntity>(-4010, 'onSuccess 解析有问题，解析结果为null', new SSOEntity());
    }
    return new ApiResponse<SSOEntity>(0, response.message, entity);
  }
}
