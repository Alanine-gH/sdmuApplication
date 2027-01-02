import { ApiService, BizJsonResult } from './ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { AchievementDetailBean } from '../model/AchievementDetailModel';

/**
 * 科研“我的成果”接口（独立文件，不改共享 Api.ets / ApiService.ets）。
 *
 * 【端点考证】GET /mobileapi_ydxy/api/achievement/list（无参，明文 GET）
 *   AchievementListActivity.f1() L200 → this.p = reimburse.e.a；L2() L166-L168 →
 *     this.p.c(new a(AchievementList.class)).b() → reimburse.e.a.b() L53-L55 → reimburse.d.a.T0
 *   reimburse.d.a（AchievementModel.java，编译注释 L5）L12-L14：
 *     R0(e.b(this.f12645a.g("list")), bVar)；f12645a = reimburse.a（AchievementFactory.java）
 *   reimburse.a L9-L25：a()="api"、b()="achievement"、g(str)=d(ServerType.SCHOOL, str)
 *   netconstant.a.d L30-L32 → f(prefix, c="", a()="api", b()="achievement", str="list")
 *     L48-L70 逐段加 "/" → <校方服务地址>/api/achievement/list
 *   netutil.e.b = 无参 GET（Api.ets L27 同族注释：e.b=GET 参数进加密 data=；本请求无参）；
 *   netutil.b.h L28-L35：成功串用 Gson 逐项解析为 ArrayList<AchievementList> → 回调 g()。
 *   HAP 通道对照：同族 ReimburseModel.V0（e.b(g("reimbursement"))，a()="api" b()="project"）
 *     在 Api.ets L176-L178 落为 /mobileapi_ydxy/api/project/reimbursement；
 *     故本端点落为 /mobileapi_ydxy/api/achievement/list。
 *
 * 【说明】AchievementDetailDialog 本身不发请求，只展示调用方传入的 ACHIEVEMENTS_MEMBER；
 *   本文件供页面“我的成果”列表入口（AchievementListActivity 语义）真实取数。
 */
export class AchievementDetailApi {
  static readonly ACHIEVEMENT_LIST: string = '/mobileapi_ydxy/api/achievement/list';

  /** 源码 AchievementModel.T0：e.b(GET) 无参 → AchievementList[] */
  static async getAchievementList(): Promise<ApiResponse<AchievementDetailBean[]>> {
    const result: BizJsonResult = await ApiService.bizJson(AchievementDetailApi.ACHIEVEMENT_LIST, 'GET', {});
    if (result.code !== 0) {
      return new ApiResponse<AchievementDetailBean[]>(result.code, result.message, []);
    }
    const list: AchievementDetailBean[] = [];
    for (const one of ApiService.extractArray(result.data)) {
      list.push(AchievementDetailApi.parseBean(one));
    }
    return new ApiResponse<AchievementDetailBean[]>(0, result.message, list);
  }

  /** Gson 字段 1:1 映射（AchievementList.java L7-L12），不做同义字段猜测 */
  private static parseBean(one: Object): AchievementDetailBean {
    const rec: Record<string, Object> = ApiService.asRecord(one);
    const bean: AchievementDetailBean = new AchievementDetailBean();
    bean.ACHIEVEMENTS_DATA = ApiService.pickNumber(rec, ['ACHIEVEMENTS_DATA']);
    bean.ACHIEVEMENTS_MEMBER = ApiService.pick(rec, ['ACHIEVEMENTS_MEMBER']);
    bean.ACHIEVEMENTS_NAME = ApiService.pick(rec, ['ACHIEVEMENTS_NAME']);
    bean.ACHIEVEMENTS_NUMBER = ApiService.pick(rec, ['ACHIEVEMENTS_NUMBER']);
    bean.ACHIEVEMENTS_TYPE = ApiService.pick(rec, ['ACHIEVEMENTS_TYPE']);
    bean.STATUS = ApiService.pick(rec, ['STATUS']);
    return bean;
  }
}
