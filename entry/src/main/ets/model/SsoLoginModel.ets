import { Constants } from '../data/Constants';

/**
 * SSO 数据模型 — 1:1 翻译脱壳源码（temp/jadx_final/sources）：
 *   - SSOEntity: com/lysoft/android/report/mobile_campus/module/launch/entity/SSOEntity.java
 *   - SsoLoginParams: module/b/i/b.java MobileCampusCommonSSOImpl.c(Intent)
 *   - SsoLoginSubmit: CommonLoginBySSOSumbitEntity + SumbitCommonEntity
 *     + InitSumbitCommonEntity.initSumbitEntity（Gson 默认不序列化 null 字段）
 */

/** Android InitSumbitCommonEntity 公共字段的 HAP 等价常量（与 LoginSession.login 请求体同值） */
const ANDROID_CLIENT_VERSION_CODE: string = '68';
const DEVICE_TYPE_ANDROID: string = '1';
const DEVICE_VERSION: string = '14';

/** AndroidManifest.xml line 456-477：VIEW + DEFAULT + BROWSABLE，scheme=sdgy host=mobile.campus.sso */
const SSO_URI_PREFIX: string = 'sdgy://mobile.campus.sso';

/**
 * SSO 实体 — 1:1 对应 SSOEntity.java（appId/signature/timestamp/token/userId）。
 * 由 MobileCampusSSOPImpl.d(userId) → singleYbg 接口返回，用于跳转奕报告（AppFragment/AppRouterUtils）。
 */
export class SSOEntity {
  appId: string = '';
  signature: string = '';
  timestamp: number = 0;
  token: string = '';
  userId: string = '';
}

/**
 * SSO 入口四参数 — MobileCampusCommonSSOImpl.c(Intent line 54-72)：
 * Intent.getData() 的 query 优先（userId/appId/token/signature），否则读同名 extras；
 * 任一为空即参数校验失败（module.b.i.a 返回 -10）。
 */
export class SsoLoginParams {
  userId: string = '';
  appId: string = '';
  token: string = '';
  signature: string = '';

  hasRequiredFields(): boolean {
    return this.userId !== '' && this.appId !== '' && this.token !== '' && this.signature !== '';
  }
}

/**
 * 登录提交实体 — CommonLoginBySSOSumbitEntity extends SumbitCommonEntity：
 *   - 子类字段：userId/appId/token/signature（MobileCampusCommonSSOImpl.a line 40-45）
 *   - 父类字段由 InitSumbitCommonEntity.initSumbitEntity 填充：
 *     city/province 空串、clientVersion=serverApiVersion=版本、androidClientVersionCode=版本号、
 *     deviceModel/deviceType/deviceVersion、latitude/longitude（无定位时 ""）、imei、deviceId。
 *   - checkCode/phoneNum 未赋值（null）→ Gson 默认配置省略，不写入请求体。
 */
export class SsoLoginSubmit {
  static build(params: SsoLoginParams): Record<string, Object> {
    const body: Record<string, Object> = {
      'userId': params.userId,
      'appId': params.appId,
      'token': params.token,
      'signature': params.signature,
      'city': '',
      'province': '',
      'clientVersion': Constants.CLIENT_VERSION,
      'serverApiVersion': Constants.CLIENT_VERSION,
      'androidClientVersionCode': ANDROID_CLIENT_VERSION_CODE,
      'deviceModel': Constants.DEVICE_MODEL,
      'deviceType': DEVICE_TYPE_ANDROID,
      'deviceVersion': DEVICE_VERSION,
      'latitude': '',
      'longitude': '',
      'imei': '',
      'deviceId': Constants.DEVICE_ID
    };
    return body;
  }
}

/** SSO 参数与响应解析（纯函数，无网络/无持久化副作用） */
export class SsoLoginModel {
  private static readString(rec: Record<string, Object>, key: string): string {
    const v: Object = rec[key];
    return typeof v === 'string' ? v as string : '';
  }

  /** 直接参数（Intent extras 等价）：仅字符串类型视为有效值 */
  static parseExtras(rec: Record<string, Object>): SsoLoginParams {
    const params: SsoLoginParams = new SsoLoginParams();
    params.userId = SsoLoginModel.readString(rec, 'userId');
    params.appId = SsoLoginModel.readString(rec, 'appId');
    params.token = SsoLoginModel.readString(rec, 'token');
    params.signature = SsoLoginModel.readString(rec, 'signature');
    return params;
  }

  /** 读取路由参数里的深链字符串（Intent.getData 等价）；支持 uri 或 data 键 */
  static pickUri(rec: Record<string, Object>): string {
    const uri: string = SsoLoginModel.readString(rec, 'uri');
    if (uri !== '') {
      return uri;
    }
    return SsoLoginModel.readString(rec, 'data');
  }

  /**
   * 解析 sdgy://mobile.campus.sso?userId=&appId=&token=&signature= 深链。
   * 非该 scheme/host 返回 null；同 key 多次出现取首个值（Android Uri.getQueryParameter 语义）。
   */
  static parseUri(raw: string): SsoLoginParams | null {
    const uri: string = raw.trim();
    if (!uri.startsWith(SSO_URI_PREFIX)) {
      return null;
    }
    const rest: string = uri.substring(SSO_URI_PREFIX.length);
    if (rest !== '' && rest.charAt(0) !== '?' && rest.charAt(0) !== '/' && rest.charAt(0) !== '#') {
      return null;
    }
    const params: SsoLoginParams = new SsoLoginParams();
    const qIndex: number = uri.indexOf('?');
    if (qIndex < 0) {
      return params;
    }
    let query: string = uri.substring(qIndex + 1);
    const hashIndex: number = query.indexOf('#');
    if (hashIndex >= 0) {
      query = query.substring(0, hashIndex);
    }
    const seen: string[] = [];
    const pairs: string[] = query.split('&');
    for (const pair of pairs) {
      SsoLoginModel.applyQueryPair(params, seen, pair);
    }
    return params;
  }

  private static applyQueryPair(params: SsoLoginParams, seen: string[], pair: string): void {
    if (pair === '') {
      return;
    }
    const eq: number = pair.indexOf('=');
    const key: string = SsoLoginModel.decodeQuery(eq >= 0 ? pair.substring(0, eq) : pair);
    const value: string = SsoLoginModel.decodeQuery(eq >= 0 ? pair.substring(eq + 1) : '');
    if (seen.indexOf(key) >= 0) {
      return;
    }
    if (key === 'userId') {
      params.userId = value;
      seen.push(key);
    } else if (key === 'appId') {
      params.appId = value;
      seen.push(key);
    } else if (key === 'token') {
      params.token = value;
      seen.push(key);
    } else if (key === 'signature') {
      params.signature = value;
      seen.push(key);
    }
  }

  private static decodeQuery(raw: string): string {
    try {
      return decodeURIComponent(raw);
    } catch {
      // 非法百分号转义保留原值，由参数完整性校验判定失败
      return raw;
    }
  }

  /**
   * singleYbg 响应 data → SSOEntity（等价 netutil.c.h 的 Gson 解析）：
   * data 可能是 JSON 字符串（明文通道原样返回）或已解析对象；空/非对象/非法 JSON 返回 null。
   */
  static parseSsoEntity(data: Object): SSOEntity | null {
    let rec: Record<string, Object> | null = null;
    if (typeof data === 'string') {
      const text: string = (data as string).trim();
      if (text === '') {
        return null;
      }
      try {
        const parsed: Object = JSON.parse(text) as Object;
        if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
          return null;
        }
        rec = parsed as Record<string, Object>;
      } catch {
        return null;
      }
    } else if (data !== null && data !== undefined && typeof data === 'object' && !Array.isArray(data)) {
      rec = data as Record<string, Object>;
    }
    if (rec === null) {
      return null;
    }
    const entity: SSOEntity = new SSOEntity();
    entity.appId = SsoLoginModel.readString(rec, 'appId');
    entity.signature = SsoLoginModel.readString(rec, 'signature');
    entity.token = SsoLoginModel.readString(rec, 'token');
    entity.userId = SsoLoginModel.readString(rec, 'userId');
    entity.timestamp = SsoLoginModel.readNumber(rec, 'timestamp');
    return entity;
  }

  private static readNumber(rec: Record<string, Object>, key: string): number {
    const v: Object = rec[key];
    if (typeof v === 'number') {
      return v as number;
    }
    if (typeof v === 'string') {
      const n: number = Number(v as string);
      if (!Number.isNaN(n)) {
        return n;
      }
    }
    return 0;
  }
}
