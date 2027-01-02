import { BusinessError } from '@kit.BasicServicesKit';
import { ApiService, BizJsonResult } from './ApiService';
import { HttpClient } from './HttpClient';
import { LoginSession } from './LoginSession';
import { Constants } from '../data/Constants';
import { BreakfastReportWebRequest } from '../model/BreakfastReportModel';

/**
 * 早餐打卡主页面（班级排行 H5）端点与会话头 — 独立文件，不改共享 Api.ets / ApiService.ets。
 *
 * 【源码证据】
 *   1) 页面加载：BreakfastReportActvity.f1() L204-L205
 *        this.k.a(this.m.g(com.lysoft.android.lyyd.student_report.b.e), this.n, null)
 *      student_report/b.java（ReportFactory）L21：e = "rank/breakfast/getClassRank"；
 *      L40-L42：g(str)=AbstractHttpUrlFactory.d(ServerType.SCHOOL, str)；
 *      netconstant/a.java（AbstractHttpUrlFactory）L30-L32、L36-L48：d.d() + "/" + c() + "/" + a() + "/" + str；
 *      b.java L27 a()="api"、b()=null、L36-L38 c()=c.f12863a=R.string.mobile_api="mobileapi_ydxy"（strings.xml）
 *      → <校方服务地址>/mobileapi_ydxy/api/rank/breakfast/getClassRank。
 *   2) 免登头：student_report/a.java（MyWebViewSetting）L48-L73：
 *        strE = lifemanager.d.a.e(null,false)（randomBase64AESKey，HAP 即 LoginSession.aesKey）；
 *        strE 为空 → 直接 return（L50-L52）；
 *        Access-Token = c.i(4 字段明文 AT, strE)（L56、L60）；Unique-Code = d.a.d()（onlyCode，L61）；
 *        AppType = "ydxy"（L62）；map==null → 不注入 data 头（L63-L71）。
 *   3) 点赞/取消点赞 JS 桥（ybginterface）：
 *        BreakfastReportActvity 匿名类 $3$a.run L82-L84 → c.c.a.c(broder,phb) → c.b.a.a()；
 *        $3$b.run L104-L106 → c.c.a.b(broder,phb) → c.b.a.b()（c.c.a.java L65-L71、c.b.a.java L17-L30）；
 *        c/a.java（BreakfastReportFactory）L11 f14987a="rank/breakfast/praise"、L14 f14988b="rank/breakfast/cancelPraise"；
 *        c/b/a.java L17-L30：map{broder: str+"", phb: str2+""} → e.d(g(path), k.m(map)) → POST JSON 体；
 *        → /mobileapi_ydxy/api/rank/breakfast/praise 与 .../cancelPraise。
 *   4) 探针实测（本页 H5，2027-01-02）：带 AT/Unique-Code/AppType 头 GET getClassRank
 *        → HTTP 200、1036B、<title>早餐排行</title>；该账号返回服务端 H5 空态页
 *        “暂无早餐数据 / 无法输出报告”（含 /mobileapi_ydxy/static/images/breakfast.png）；
 *        裸请求 → HTTP 200 {"code":"0006","msg":"解密数据出错"}，证明免登头必需。
 *      空态由 H5 自身渲染，HAP 不伪造空态数据。
 */
export class BreakfastReportApi {
  /** 源码 b.e="rank/breakfast/getClassRank"（b.java L21）→ /mobileapi_ydxy/api/rank/breakfast/getClassRank */
  static readonly RANK_BREAKFAST_CLASS: string = '/mobileapi_ydxy/api/rank/breakfast/getClassRank';
  /** 源码 c.a.f14987a="rank/breakfast/praise"（c/a.java L11） */
  static readonly RANK_BREAKFAST_PRAISE: string = '/mobileapi_ydxy/api/rank/breakfast/praise';
  /** 源码 c.a.f14988b="rank/breakfast/cancelPraise"（c/a.java L14） */
  static readonly RANK_BREAKFAST_CANCEL_PRAISE: string = '/mobileapi_ydxy/api/rank/breakfast/cancelPraise';

  /** 源码 g(b.e)=d.d()+"/mobileapi_ydxy/api/rank/breakfast/getClassRank"；d.d()↔Constants.SOCKET_HOST */
  static classRankUrl(): string {
    return Constants.SOCKET_HOST + BreakfastReportApi.RANK_BREAKFAST_CLASS;
  }

  /**
   * 源码 MyWebViewSetting.a(url, webView, map=null)（a.java L48-L73）：组装 loadUrl 目标与请求头。
   * sessionReady=false 表示源码 L50-L52 提前 return（未调用 loadUrl）。
   */
  static buildWebRequest(): BreakfastReportWebRequest {
    const request: BreakfastReportWebRequest = new BreakfastReportWebRequest();
    request.url = BreakfastReportApi.classRankUrl();
    if (LoginSession.aesKey === '') {
      return request;
    }
    let accessToken: string = '';
    try {
      // 源码 a.java L56/L60：c.i(4 字段明文 AT, strE) = AES(sessionKey/userId/userType/xxdm)
      accessToken = HttpClient.buildWebEncryptedAccessToken();
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('BreakfastReportPage enc AT fail: ' + be.message);
    }
    if (accessToken === '') {
      return request;
    }
    request.headers.push({ headerKey: 'Access-Token', headerValue: accessToken });
    request.headers.push({
      headerKey: 'Unique-Code',
      headerValue: LoginSession.onlyCode === '' ? Constants.UNIQUE_CODE : LoginSession.onlyCode
    });
    request.headers.push({ headerKey: 'AppType', headerValue: 'ydxy' });
    request.sessionReady = true;
    return request;
  }

  /** 源码 $3$a.run → h.c → c.b.a.a()（c/b/a.java L17-L22）：POST rank/breakfast/praise {broder,phb} */
  static async praise(broder: string, phb: string): Promise<BizJsonResult> {
    return BreakfastReportApi.submit(BreakfastReportApi.RANK_BREAKFAST_PRAISE, broder, phb);
  }

  /** 源码 $3$b.run → h.b → c.b.a.b()（c/b/a.java L24-L30）：POST rank/breakfast/cancelPraise {broder,phb} */
  static async cancelPraise(broder: string, phb: string): Promise<BizJsonResult> {
    return BreakfastReportApi.submit(BreakfastReportApi.RANK_BREAKFAST_CANCEL_PRAISE, broder, phb);
  }

  /** 源码 c.b.a.java L18-L21 / L26-L29：map.put("broder", str+""); map.put("phb", str2+"") */
  private static async submit(path: string, broder: string, phb: string): Promise<BizJsonResult> {
    const params: Record<string, Object> = {
      'broder': broder + '',
      'phb': phb + ''
    };
    return ApiService.bizJson(path, 'POST', params);
  }
}
