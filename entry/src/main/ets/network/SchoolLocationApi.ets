import { BusinessError } from '@kit.BasicServicesKit';
import { ApiService } from './ApiService';
import { HttpClient } from './HttpClient';
import { LoginSession } from './LoginSession';
import { ApiResponse } from '../model/ResponseModel';
import { LocationPermission, LocationRecord } from '../model/SchoolLocationModel';

/**
 * 「我的签到」（userplace 三端点）数据层 — 独立文件，不改共享 Api.ets / ApiService.ets。
 *
 * 【端点考证】temp/jadx_final/sources/com/lysoft/android/lyyd/school/
 *   - c.java（SchoolLocationFactory.java，26 行）L9-L25：a()="api"、b()="userplace"、
 *     g(str) = d(ServerType.SCHOOL, str) → <校方服务地址>/mobileapi_ydxy/api/userplace/<str>
 *     （与 Api.ets L79 已实测常量 USER_PLACE_PERMISSION 同族：/mobileapi_ydxy/api/userplace/findOpenPermission）。
 *   - g/b.java（SchoolLocationModel.java，31 行）：
 *       L22-L24 U0：e.d(g("findOpenPermission"), null) —— POST_CONTENT、body 为 null（无参）；
 *       L26-L30 V0：e.d(g("findPunchCardRecord"), k.m({customerId}))，customerId = d.a.c().getUserId()；
 *       L14-L20 T0：e.d(g("addPunchCardRecord"), k.m({card_time, place}))，
 *                    card_time = e.e(e.f13232a)（"yyyy-MM-dd HH:mm" 当前时间）。
 *   - netutil/e.java d(String,String)：HttpRequestType.POST_CONTENT + 头 g()（Access-Token/Unique-Code）
 *     + body AES 加密 → HAP 等价通道 = HttpClient.bizRequest(path, 'POST', params)。
 *   - 回调泛型：U0/T0 为 netutil.c<LocationPermission>/c<LocationRecord>（data 解密后 Gson 解析单对象）；
 *     V0 为 netutil.b<LocationRecord>（b.h L28-L36：data 字符串按 JSON 数组逐项解析 → ArrayList）。
 *
 * 【为何不用 ApiService.bizJson】bizJson 在 code=0 且 data 为空串时返回 -1（“响应数据为空”），
 *   而源码判定只看 code（"0".equals(str)）；addPunchCardRecord 成功时服务端可能不回记录体，
 *   沿用 ApiService.sendSms L4229-L4237 的既有先例：直接走 HttpClient.bizRequest 以 code=0 为准，
 *   再由本文件按源码 Gson 语义解析 data。
 *
 * 页面：pages/SchoolLocationPage.ets；实体：model/SchoolLocationModel.ets。
 */

/** addPunchCardRecord 回调载荷：源码 f.g 的 LocationRecord 可能为 null（仅当非空才插到列表首项） */
export class PunchCardResult {
  hasRecord: boolean = false;
  record: LocationRecord = new LocationRecord();
}

export class SchoolLocationApi {
  /** g/b.java U0：POST 无参 → LocationPermission{ZT,setTime,endTime,punchCardStatus} */
  static readonly FIND_OPEN_PERMISSION: string = '/mobileapi_ydxy/api/userplace/findOpenPermission';
  /** g/b.java V0：POST {customerId} → LocationRecord[] */
  static readonly FIND_PUNCH_CARD_RECORD: string = '/mobileapi_ydxy/api/userplace/findPunchCardRecord';
  /** g/b.java T0：POST {card_time,place} → LocationRecord（可能为空） */
  static readonly ADD_PUNCH_CARD_RECORD: string = '/mobileapi_ydxy/api/userplace/addPunchCardRecord';

  /** 源码 SchoolLocationActivity.W2 L193-L195 → g.b.U0：查询定点签到开通状态与签到时段 */
  static async findOpenPermission(): Promise<ApiResponse<LocationPermission>> {
    const empty: LocationPermission = new LocationPermission();
    const response: ApiResponse<Object> =
      await HttpClient.bizRequest(SchoolLocationApi.FIND_OPEN_PERMISSION, 'POST', {});
    if (response.code !== 0) {
      return new ApiResponse<LocationPermission>(response.code, response.message, empty);
    }
    const rec: Record<string, Object> = SchoolLocationApi.parseObject(response.data);
    const out: LocationPermission = new LocationPermission();
    out.ZT = ApiService.pick(rec, ['ZT']);
    out.setTime = ApiService.pick(rec, ['setTime']);
    const endTime: string = ApiService.pick(rec, ['endTime']);
    // 源码实体字段默认值 endTime = "23:59"，服务端缺省时保持同款默认
    out.endTime = endTime === '' ? '23:59' : endTime;
    out.punchCardStatus = SchoolLocationApi.pickBool(rec, ['punchCardStatus']);
    return new ApiResponse<LocationPermission>(0, response.message, out);
  }

  /** 源码 SchoolLocationActivity.X2 L197-L200 → g.b.V0：customerId 取登录会话 userId */
  static async findPunchCardRecord(): Promise<ApiResponse<LocationRecord[]>> {
    const params: Record<string, Object> = { 'customerId': LoginSession.userId };
    const response: ApiResponse<Object> =
      await HttpClient.bizRequest(SchoolLocationApi.FIND_PUNCH_CARD_RECORD, 'POST', params);
    if (response.code !== 0) {
      return new ApiResponse<LocationRecord[]>(response.code, response.message, []);
    }
    const list: LocationRecord[] = [];
    for (const one of SchoolLocationApi.parseArray(response.data)) {
      list.push(SchoolLocationApi.parseRecord(ApiService.asRecord(one)));
    }
    return new ApiResponse<LocationRecord[]>(0, response.message, list);
  }

  /** 源码 SchoolLocationActivity.Z2 L208-L211 → g.b.T0：body {card_time: 当前时间, place: 定位地址} */
  static async addPunchCardRecord(cardTime: string, place: string): Promise<ApiResponse<PunchCardResult>> {
    const params: Record<string, Object> = { 'card_time': cardTime, 'place': place };
    const response: ApiResponse<Object> =
      await HttpClient.bizRequest(SchoolLocationApi.ADD_PUNCH_CARD_RECORD, 'POST', params);
    const out: PunchCardResult = new PunchCardResult();
    if (response.code !== 0) {
      return new ApiResponse<PunchCardResult>(response.code, response.message, out);
    }
    const rec: Record<string, Object> = SchoolLocationApi.parseObject(response.data);
    const bean: LocationRecord = SchoolLocationApi.parseRecord(rec);
    // 源码 f.g L180-L183：locationRecord != null 才 add(0, record)；空响应体视为无记录返回
    if (bean.id !== '' || bean.card_time !== '' || bean.place !== '' || bean.sign_success !== '') {
      out.hasRecord = true;
      out.record = bean;
    }
    return new ApiResponse<PunchCardResult>(0, response.message, out);
  }

  /** LocationRecord.java 12 行字段 1:1（不做同义字段猜测） */
  private static parseRecord(rec: Record<string, Object>): LocationRecord {
    const bean: LocationRecord = new LocationRecord();
    bean.card_time = ApiService.pick(rec, ['card_time']);
    bean.customer_id = ApiService.pick(rec, ['customer_id']);
    bean.id = ApiService.pick(rec, ['id']);
    bean.place = ApiService.pick(rec, ['place']);
    bean.sign_success = ApiService.pick(rec, ['sign_success']);
    return bean;
  }

  /** Gson 布尔绑定：服务端可能下发 true/"true"/"1"；缺失一律 false（源码 boolean 默认值） */
  private static pickBool(rec: Record<string, Object>, keys: string[]): boolean {
    for (const key of keys) {
      const value: Object = rec[key];
      if (typeof value === 'boolean') {
        return value as boolean;
      }
      if (typeof value === 'number') {
        return (value as number) !== 0;
      }
      if (typeof value === 'string') {
        const text: string = (value as string).toLowerCase();
        if (text === 'true' || text === '1') {
          return true;
        }
        if (text === 'false' || text === '0' || text === '') {
          return false;
        }
      }
    }
    return false;
  }

  /** 解密后的 data 为 JSON 字符串（bizRequest 返回明文串）；空/null 视为无字段 */
  private static parseObject(data: Object): Record<string, Object> {
    let root: Object = data;
    if (typeof root === 'string') {
      const text: string = (root as string).trim();
      if (text === '' || text === 'null') {
        return {} as Record<string, Object>;
      }
      if (text.startsWith('{')) {
        try {
          root = JSON.parse(text) as Object;
        } catch (error) {
          const be = error as BusinessError;
          ApiService.logError('SchoolLocationApi parseObject fail: ' + be.message);
          return {} as Record<string, Object>;
        }
      } else {
        return {} as Record<string, Object>;
      }
    }
    return ApiService.asRecord(root);
  }

  /** netutil/b.h L28-L36：data 字符串按 JSON 数组逐项解析；空串 → 空数组 */
  private static parseArray(data: Object): Object[] {
    let root: Object = data;
    if (typeof root === 'string') {
      const text: string = (root as string).trim();
      if (text === '' || text === 'null') {
        return [];
      }
      if (text.startsWith('[')) {
        try {
          root = JSON.parse(text) as Object;
        } catch (error) {
          const be = error as BusinessError;
          ApiService.logError('SchoolLocationApi parseArray fail: ' + be.message);
          return [];
        }
      } else {
        return [];
      }
    }
    if (Array.isArray(root)) {
      return root as Object[];
    }
    // 兼容服务端以对象包裹数组的形态（与 ApiService.extractArray 同口径）
    return ApiService.extractArray(root);
  }
}
