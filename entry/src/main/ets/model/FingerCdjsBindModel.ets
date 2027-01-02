import { Constants } from '../data/Constants';

/**
 * CDJS 指纹绑定设备数据模型 — 对照脱壳源码（temp/jadx_final/sources）：
 *   - com/lysoft/android/lyyd/report/baseapp/work/module/login/entity/UserEntity.java L21-71：
 *     字段名 cas_bind_phone / cas_bind_url / ydxy_cas_appid / ydxy_cas_secret / schoolId /
 *     identity / sex / department / userName / userId（Gson 默认按字段名序列化）。
 *   - com/lysoft/android/report/mobile_campus/module/my/view/FingerBindDeviceForCdjsActivity.java：
 *     L168-179 M2() 九行展示项；L192-201 N2() 组装绑定参数；
 *     L55-57 c1(str, str2) = f1(str2 + str + yyyyMMdd)；L185-191 a1(appid, secret, userId)。
 *   - com/lysoft/android/report/mobile_campus/module/main/g/f.java：
 *     L193-203 d1() loginBySms 提交实体；L206-214 e1() SendSms 请求体（GXMD/CDJS 追加 codeNum）。
 *   - baseapp/b/c.java（GetVerifyCodeDialog）：L95 g=60、L128 CountDownTimer((g+1)*1000, 1000)、
 *     L70 onFinish "重新获取"、L79 onTick (j/1000)+"s"、XML 默认 "获取验证码"。
 */

/** UserEntity 中本流程消费的字段子集（保留原始 snake_case 字段名映射） */
export class CasUserEntity {
  userId: string = '';
  userName: string = '';
  sex: string = '';
  department: string = '';
  identity: string = '';
  schoolId: string = '';
  casBindPhone: string = '';
  casBindUrl: string = '';
  ydxyCasAppid: string = '';
  ydxyCasSecret: string = '';
}

/** N2() → V0() 的四个绑定鉴权入参（cas_bind_url/appid/secret/userId） */
export class CasBindCredentials {
  url: string = '';
  appid: string = '';
  secret: string = '';
  userId: string = '';
}

/** loginBySms 成功结果：解析后的实体 + 原始 UserEntity JSON（绑定成功后交 LoginSession 落库） */
export class FingerCdjsLoginResult {
  entity: CasUserEntity;
  rawJson: string;

  constructor(entity: CasUserEntity, rawJson: string) {
    this.entity = entity;
    this.rawJson = rawJson;
  }
}

export class FingerCdjsBindModel {
  /** f.e1 L210-212：schoolId 为 GXMD 或 CDJS 时 map.put("codeNum", "6") */
  static readonly SMS_CODE_NUM: string = '6';
  static readonly CODE_NUM_SCHOOLS: string[] = ['GXMD', 'CDJS'];
  /** f.V0 L119 调用方固定传 typeId="1"（FingerBindDeviceForCdjsActivity L200） */
  static readonly BIND_TYPE_ID: string = '1';
  /** GetVerifyCodeDialog L95/L128：g=60，CountDownTimer((g+1)*1000, 1000) → 首帧 61s */
  static readonly SMS_COUNTDOWN_FIRST_SECONDS: number = 61;
  static readonly SMS_COUNTDOWN_TICK_MS: number = 1000;
  /** dialog_get_verify_code.xml L71 默认文案 / GetVerifyCodeDialog L70 onFinish 文案 */
  static readonly SMS_GET_CODE_TEXT: string = '获取验证码';
  static readonly SMS_GET_AGAIN_TEXT: string = '重新获取';

  /** f.e1 L210：仅 GXMD / CDJS 携带 codeNum:"6" */
  static needCodeNum(schoolId: string): boolean {
    return FingerCdjsBindModel.CODE_NUM_SCHOOLS.indexOf(schoolId) >= 0;
  }

  /** f.c1/f1 L55-79：new SimpleDateFormat("yyyyMMdd").format(new Date())（本地时区） */
  static todayStamp(): string {
    const now: Date = new Date();
    const monthValue: number = now.getMonth() + 1;
    const dayValue: number = now.getDate();
    const mm: string = monthValue < 10 ? '0' + monthValue : String(monthValue);
    const dd: string = dayValue < 10 ? '0' + dayValue : String(dayValue);
    return String(now.getFullYear()) + mm + dd;
  }

  /** y(Intent) L236-246：jsonStr → Gson UserEntity；空串/非法 JSON/非对象均返回 null */
  static parseEntityJson(json: string): CasUserEntity | null {
    const text: string = json.trim();
    if (text === '') {
      return null;
    }
    try {
      const parsed: Object = JSON.parse(text) as Object;
      if (parsed === null || parsed === undefined || typeof parsed !== 'object' || Array.isArray(parsed)) {
        return null;
      }
      return FingerCdjsBindModel.fromRecord(parsed as Record<string, Object>);
    } catch {
      // Gson 解析异常同态：入口信息缺失（保持 null，不编造实体）
      return null;
    }
  }

  /** loginBySms 响应 data → UserEntity；data 为 JSON 字符串或已解析对象 */
  static parseEntityData(data: Object): CasUserEntity | null {
    if (typeof data === 'string') {
      return FingerCdjsBindModel.parseEntityJson(data as string);
    }
    if (data !== null && data !== undefined && typeof data === 'object' && !Array.isArray(data)) {
      return FingerCdjsBindModel.fromRecord(data as Record<string, Object>);
    }
    return null;
  }

  private static fromRecord(rec: Record<string, Object>): CasUserEntity {
    const entity: CasUserEntity = new CasUserEntity();
    entity.userId = FingerCdjsBindModel.readString(rec, 'userId');
    entity.userName = FingerCdjsBindModel.readString(rec, 'userName');
    entity.sex = FingerCdjsBindModel.readString(rec, 'sex');
    entity.department = FingerCdjsBindModel.readString(rec, 'department');
    entity.identity = FingerCdjsBindModel.readString(rec, 'identity');
    entity.schoolId = FingerCdjsBindModel.readString(rec, 'schoolId');
    entity.casBindPhone = FingerCdjsBindModel.readString(rec, 'cas_bind_phone');
    entity.casBindUrl = FingerCdjsBindModel.readString(rec, 'cas_bind_url');
    entity.ydxyCasAppid = FingerCdjsBindModel.readString(rec, 'ydxy_cas_appid');
    entity.ydxyCasSecret = FingerCdjsBindModel.readString(rec, 'ydxy_cas_secret');
    return entity;
  }

  private static readString(rec: Record<string, Object>, key: string): string {
    const value: Object = rec[key];
    return typeof value === 'string' ? value as string : '';
  }

  /**
   * N2() L192-200 原文读取 this.u（入口 jsonStr 实体）的 cas_bind_url / ydxy_cas_appid /
   * ydxy_cas_secret / userId；loginBySms 新实体在源码中仅作为绑定成功后的落库对象（L134-143）。
   * HAP 保持同优先级：入口实体字段优先；仅当入口字段缺失（如入口仅从会话重建）时用新实体补齐，
   * 不改变源码可覆盖到的既有形态。
   */
  static resolveCredentials(original: CasUserEntity | null, loginUser: CasUserEntity | null): CasBindCredentials {
    const primary: CasUserEntity = original !== null ? original : new CasUserEntity();
    const fallback: CasUserEntity = loginUser !== null ? loginUser : new CasUserEntity();
    const cred: CasBindCredentials = new CasBindCredentials();
    cred.url = FingerCdjsBindModel.firstNonEmpty(primary.casBindUrl, fallback.casBindUrl);
    cred.appid = FingerCdjsBindModel.firstNonEmpty(primary.ydxyCasAppid, fallback.ydxyCasAppid);
    cred.secret = FingerCdjsBindModel.firstNonEmpty(primary.ydxyCasSecret, fallback.ydxyCasSecret);
    cred.userId = FingerCdjsBindModel.firstNonEmpty(primary.userId, fallback.userId);
    return cred;
  }

  private static firstNonEmpty(primary: string, fallback: string): string {
    return primary !== '' ? primary : fallback;
  }

  /**
   * f.d1 L193-203 + InitSumbitCommonEntity.initSumbitEntity：
   * LoginSumbitEntity{userId:"", passw:"", schoolId=当前学校} + phoneNum/checkCode；
   * 公共字段取值与 HAP 已实测的 ApiService.loginBySms（同为该接口）保持一致。
   */
  static buildLoginBySmsBody(schoolId: string, phoneNum: string, checkCode: string): Record<string, Object> {
    const body: Record<string, Object> = {
      'userId': '',
      'passw': '',
      'schoolId': schoolId,
      'phoneNum': phoneNum,
      'checkCode': checkCode,
      'city': '',
      'province': '',
      'clientVersion': Constants.CLIENT_VERSION,
      'serverApiVersion': Constants.CLIENT_VERSION,
      'androidClientVersionCode': '68',
      'deviceModel': Constants.DEVICE_MODEL,
      'deviceType': '1',
      'deviceVersion': '14',
      'latitude': '',
      'longitude': '',
      'imei': '',
      'deviceId': Constants.DEVICE_ID
    };
    return body;
  }
}
