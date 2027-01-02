import { ApiService, BizJsonResult } from './ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { OaScheduleDetail } from '../model/ScheduleOADetailModel';

/**
 * OA 日程详情网络层 — 只封装已核实端点，不改共享 Api.ets / ApiService.ets（[task-29]）。
 *
 * 源码证据：
 *   - schedule/a.java ScheduleFactory：a()="api" b()="schedule"，g(name)=super.d(ServerType.SCHOOL, name)
 *     → /mobileapi_ydxy/api/schedule/<name>（与 HAP Api.ets 已实测 getListByMonth/getDetailsSchedule 同源）。
 *   - schedule/c/a.java ScheduleModel.Z0（行 63-67）：map.put("xlh", str) 后
 *     Q0(e.d(g("getDetailsOaSchedule")), cVar) → 加密 POST getDetailsOaSchedule {xlh}。
 *   - schedule/d/a.java SchedulePImpl.m（行 517-519）→ Z0；调用方 ScheduleOADetailActivity.Q2（行 119-121）。
 *   - 回包 data 经 Gson 反序列化为 OaScheduleDetail（13 字段，见 model/ScheduleOADetailModel.ets）。
 *   - HAP 等价通道：ApiService.bizJson → HttpClient.bizRequest（Access-Token/Unique-Code 加密头 +
 *     AES 加密 body + 解密 data），与 APK netutil 加密 POST 同协议。
 */
export class ScheduleOADetailApi {
  /** ScheduleModel.Z0 行 66：g("getDetailsOaSchedule")；共享 Api.ets 未定义，按任务约束在本地新增常量 */
  static readonly OA_DETAIL_PATH: string = '/mobileapi_ydxy/api/schedule/getDetailsOaSchedule';

  /** 源码 SchedulePImpl.m 行 517-519 → ScheduleModel.Z0：加密 POST {xlh} → OaScheduleDetail */
  static async getOaScheduleDetail(xlh: string): Promise<ApiResponse<OaScheduleDetail>> {
    const params: Record<string, Object> = { 'xlh': xlh };
    const result: BizJsonResult = await ApiService.bizJson(ScheduleOADetailApi.OA_DETAIL_PATH, 'POST', params);
    if (result.code !== 0) {
      return new ApiResponse<OaScheduleDetail>(result.code, result.message, new OaScheduleDetail());
    }
    const raw: Object = result.data;
    if (raw === null || raw === undefined || typeof raw !== 'object' || Array.isArray(raw)) {
      // 源码 netutil.c.h：Gson 解析结果为 null → f("-4010", "onSuccess 解析有问题...")；
      // OA a.f → toast + EMPTY（非 -3010）。此处以 -4010 交页面走 toast + 空态。
      return new ApiResponse<OaScheduleDetail>(-4010, '数据解析异常', new OaScheduleDetail());
    }
    return new ApiResponse<OaScheduleDetail>(0, result.message, ScheduleOADetailApi.parseDetail(raw));
  }

  /** OaScheduleDetail 反序列化：13 个字段与源码 entity 逐字段对应（Gson 键名=字段名） */
  static parseDetail(data: Object): OaScheduleDetail {
    const rec: Record<string, Object> = ApiService.asRecord(data);
    const bean: OaScheduleDetail = new OaScheduleDetail();
    bean.ADDRESS = ApiService.pick(rec, ['ADDRESS']);
    bean.JSSJ = ApiService.pick(rec, ['JSSJ']);
    bean.KSSJ = ApiService.pick(rec, ['KSSJ']);
    bean.LOCATE = ApiService.pick(rec, ['LOCATE']);
    bean.SCHEDULE_COLOR = ApiService.pick(rec, ['SCHEDULE_COLOR']);
    bean.SCHEDULE_CONTENT = ApiService.pick(rec, ['SCHEDULE_CONTENT']);
    bean.SCHEDULE_ID = ApiService.pick(rec, ['SCHEDULE_ID']);
    bean.SCHEDULE_REMIND = ApiService.pick(rec, ['SCHEDULE_REMIND']);
    bean.SCHEDULE_TYPE = ApiService.pick(rec, ['SCHEDULE_TYPE']);
    bean.TASK_ID = ApiService.pick(rec, ['TASK_ID']);
    bean.TASK_TYPE = ApiService.pick(rec, ['TASK_TYPE']);
    bean.TITLE = ApiService.pick(rec, ['TITLE']);
    bean.XLH = ApiService.pick(rec, ['XLH']);
    return bean;
  }
}
