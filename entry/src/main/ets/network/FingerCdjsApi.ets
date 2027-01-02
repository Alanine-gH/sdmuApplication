import { hilog } from '@kit.PerformanceAnalysisKit';
import { ApiService, BizJsonResult } from './ApiService';
import { HttpClient } from './HttpClient';
import { LoginSession } from './LoginSession';
import { CryptoUtil } from './CryptoUtil';
import { ApiResponse } from '../model/ResponseModel';
import {
  CasBindCredentials,
  CasUserEntity,
  FingerCdjsBindModel,
  FingerCdjsLoginResult
} from '../model/FingerCdjsBindModel';

const TAG = 0x0000;
const DOMAIN = 'SDMU';
const NEGOTIATE_FAIL: string = '安全通道协商失败，请稍后重试';
const LOGIN_PARSE_FAIL: string = '登录响应解析失败';
const BIND_URL_MISSING: string = '绑定失败：缺少绑定地址';
const BIND_SIGN_FAIL: string = '绑定校验失败，请稍后重试';

/**
 * CDJS 指纹绑定设备网络层 — 仅封装源码已核实的三个端点，不改共享 Api/ApiService/HttpClient。
 *
 * 1) SendSms：f.e1 L206-214
 *      POST {server}/mobileapi_ydxy/open/auth/SendSms
 *      body = {phoneNum}；schoolId 为 GXMD|CDJS 时追加 codeNum:"6"（字符串）。
 *      加密业务通道（j 默认走 s() AES 管道）→ HAP HttpClient.bizRequest（同 ApiService.sendSms 管道，
 *      成功 data 为空，故以 code===0 为准，不经 bizJson 的空 data 包装）。
 * 2) loginBySms：f.d1 L193-203
 *      POST {server}/mobileapi_ydxy/open/auth/loginBySms
 *      body = InitSumbitCommonEntity + LoginSumbitEntity{userId:"", passw:"", schoolId=当前学校}
 *             + phoneNum + checkCode；响应 data 为 UserEntity（含 cas_bind_* / ydxy_cas_*）。
 *      源码 netutil.c 仅把 UserEntity 交给回调，不在此处落库；落库发生在外层绑定成功回调 L136，
 *      故本方法不调用 LoginSession.parseUserEntity/persistSession（避免绑定失败已污染登录态）。
 * 3) 自定义 CAS 绑定：f.V0 L116-131 + a1 L185-191 + c1/f1 L55-79 + Y0 L41-49
 *      POST {cas_bind_url}（完整 URL，取服务端下发值，不拼校园域）
 *      header = {appid: ydxy_cas_appid, secret: MD5(userId + ydxy_cas_secret + yyyyMMdd) 大写,
 *                userId: Base64(UTF-8 userId)}；除 Content-Type 外无其他业务头（bVarD.f13170c=mapA1）
 *      body = {typeId:"1", phoneId, phoneName: Base64(UTF-8 Build.MODEL)}，application/json 明文
 *      响应经 PolymerizationDatasAdapter：{meta:{success,message}} → code 0/1（HttpClient.polyPostJson）。
 */
export class FingerCdjsApi {
  static readonly SEND_SMS_PATH: string = '/mobileapi_ydxy/open/auth/SendSms';
  static readonly LOGIN_BY_SMS_PATH: string = '/mobileapi_ydxy/open/auth/loginBySms';

  /** 仅输出状态/错误码，绝不输出手机号、验证码、userId、secret 等敏感值 */
  static log(msg: string): void {
    hilog.info(TAG, DOMAIN, 'fingerCdjs %{public}s', msg);
  }

  /** f.e1：发送短信验证码（GXMD/CDJS 带 codeNum:"6"） */
  static async sendSms(schoolId: string, phoneNum: string): Promise<ApiResponse<Object>> {
    const negotiated: boolean = await LoginSession.ensureNegotiated();
    if (!negotiated) {
      return new ApiResponse<Object>(-1, NEGOTIATE_FAIL, new Object());
    }
    const params: Record<string, Object> = { 'phoneNum': phoneNum };
    if (FingerCdjsBindModel.needCodeNum(schoolId)) {
      params['codeNum'] = FingerCdjsBindModel.SMS_CODE_NUM;
    }
    const response: ApiResponse<Object> = await HttpClient.bizRequest(
      FingerCdjsApi.SEND_SMS_PATH, 'POST', params);
    FingerCdjsApi.log('SendSms code=' + response.code);
    return new ApiResponse<Object>(response.code, response.message, response.data);
  }

  /** f.d1：短信验证码登录（schoolId=实际当前学校），只返回实体与原始 JSON，不提前写会话 */
  static async loginBySms(schoolId: string, phoneNum: string,
    checkCode: string): Promise<ApiResponse<FingerCdjsLoginResult>> {
    const empty: FingerCdjsLoginResult = new FingerCdjsLoginResult(new CasUserEntity(), '');
    const negotiated: boolean = await LoginSession.ensureNegotiated();
    if (!negotiated) {
      return new ApiResponse<FingerCdjsLoginResult>(-1, NEGOTIATE_FAIL, empty);
    }
    const body: Record<string, Object> =
      FingerCdjsBindModel.buildLoginBySmsBody(schoolId, phoneNum, checkCode);
    const result: BizJsonResult = await ApiService.bizJson(FingerCdjsApi.LOGIN_BY_SMS_PATH, 'POST', body);
    FingerCdjsApi.log('loginBySms code=' + result.code);
    if (result.code !== 0) {
      return new ApiResponse<FingerCdjsLoginResult>(result.code, result.message, empty);
    }
    const entity: CasUserEntity | null = FingerCdjsBindModel.parseEntityData(result.data);
    if (entity === null || entity.userId === '') {
      // 等价 netutil.c.h：Gson 解析为空 → 失败回调（不落库、不伪造实体）
      return new ApiResponse<FingerCdjsLoginResult>(-1, LOGIN_PARSE_FAIL, empty);
    }
    const rawJson: string = FingerCdjsApi.stringifyData(result.data);
    return new ApiResponse<FingerCdjsLoginResult>(0, result.message, new FingerCdjsLoginResult(entity, rawJson));
  }

  /** f.V0 + a1：向 cas_bind_url POST 绑定请求（appid/secret/userId 头 + typeId/phoneId/phoneName 体） */
  static async bindDevice(credentials: CasBindCredentials, phoneId: string,
    deviceModel: string): Promise<ApiResponse<Object>> {
    const url: string = credentials.url.trim();
    if (url === '') {
      return new ApiResponse<Object>(-1, BIND_URL_MISSING, new Object());
    }
    // c1(str=secret, str2=userId) = f1(userId + secret + yyyyMMdd)，大写十六进制
    const dateStamp: string = FingerCdjsBindModel.todayStamp();
    const secretDigest: string = await CryptoUtil.md5HexUpper(credentials.userId + credentials.secret + dateStamp);
    if (secretDigest === '') {
      return new ApiResponse<Object>(-1, BIND_SIGN_FAIL, new Object());
    }
    const headers: Record<string, string> = {
      'appid': credentials.appid,
      'secret': secretDigest,
      'userId': CryptoUtil.bytesToBase64(CryptoUtil.stringToBytes(credentials.userId))
    };
    const body: Record<string, Object> = {
      'typeId': FingerCdjsBindModel.BIND_TYPE_ID,
      'phoneId': phoneId,
      'phoneName': CryptoUtil.bytesToBase64(CryptoUtil.stringToBytes(deviceModel))
    };
    const response: ApiResponse<Object> = await HttpClient.polyPostJson(url, headers, body);
    FingerCdjsApi.log('cas bind code=' + response.code);
    return new ApiResponse<Object>(response.code, response.message, response.data);
  }

  /** 保留 loginBySms 解密后的完整 UserEntity JSON，供绑定成功后 LoginSession 落库 */
  private static stringifyData(data: Object): string {
    if (typeof data === 'string') {
      return data as string;
    }
    try {
      return JSON.stringify(data);
    } catch {
      return '';
    }
  }
}
