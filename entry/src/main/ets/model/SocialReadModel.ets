import { ApiService } from '../network/ApiService';

/**
 * 校园动态「阅读」模型 — 源码 1:1（非 OA 待阅/传阅，非图书馆借阅）。
 *
 * 【源码证据】
 *   - 列表实体 NewInfo：temp/jadx_final/sources/com/lysoft/android/lyyd/social/social/entity/NewInfo.java:7-16
 *     字段 TITLE/COVER/PUBLISHTIME/SERVERSTIMES/VIEWNUM(默认 "0")/URL/XLH/COMMENTABLE/COMMENTNUM/ROWNUM。
 *   - 列表适配器 ReadAdapter.java:80-85：TITLE / e.h(PUBLISHTIME, SERVERSTIMES, "") / VIEWNUM+"  阅读" /
 *     COVER（110dp×60dp，fitXY）。
 *   - 列表点击 ReadActivity.java:59-72：本地 VIEWNUM 自增 1 刷新，Intent extra url=URL、id=XLH。
 *   - 详情入口 ReadDetailActivity.java:168-188：getStringExtra("url")、getStringExtra("id")；
 *     L182 的 "is_commetn" 仅由调用方写入，ReadDetailActivity 从未读取。
 *   - 相对时间 e.h：temp/jadx_final/sources/com/lysoft/android/lyyd/report/baselibrary/framework/util/e.java:119-152。
 */

/** 阅读文章实体（对应 NewInfo，JSON 键为全大写字段名） */
export class SocialReadArticle {
  TITLE: string = '';
  COVER: string = '';
  PUBLISHTIME: string = '';
  SERVERSTIMES: string = '';
  VIEWNUM: string = '0';
  URL: string = '';
  XLH: string = '';
  COMMENTABLE: string = '';
  COMMENTNUM: string = '';
  ROWNUM: string = '';

  /** Gson 反序列化 NewInfo：缺失的 VIEWNUM 保留字段默认值 "0"（NewInfo.java:15） */
  static fromRecord(data: Object): SocialReadArticle {
    const rec: Record<string, Object> = ApiService.asRecord(data);
    const article: SocialReadArticle = new SocialReadArticle();
    article.TITLE = ApiService.pick(rec, ['TITLE']);
    article.COVER = ApiService.pick(rec, ['COVER']);
    article.PUBLISHTIME = ApiService.pick(rec, ['PUBLISHTIME']);
    article.SERVERSTIMES = ApiService.pick(rec, ['SERVERSTIMES']);
    const viewNumValue: Object = rec['VIEWNUM'];
    const hasViewNum: boolean = typeof viewNumValue === 'string' || typeof viewNumValue === 'number';
    article.VIEWNUM = hasViewNum ? ApiService.pick(rec, ['VIEWNUM']) : '0';
    article.URL = ApiService.pick(rec, ['URL']);
    article.XLH = ApiService.pick(rec, ['XLH']);
    article.COMMENTABLE = ApiService.pick(rec, ['COMMENTABLE']);
    article.COMMENTNUM = ApiService.pick(rec, ['COMMENTNUM']);
    article.ROWNUM = ApiService.pick(rec, ['ROWNUM']);
    return article;
  }

  /** 响应数组逐项映射（SocialModel.o Gson 解析 NewInfo[] 的回调） */
  static listFrom(rows: Object[]): SocialReadArticle[] {
    const list: SocialReadArticle[] = [];
    for (const row of rows) {
      list.push(SocialReadArticle.fromRecord(row));
    }
    return list;
  }

  /**
   * ReadActivity.java:66：newInfo.setVIEWNUM((Integer.parseInt(VIEWNUM) + 1) + "")
   * 随后 notifyDataSetChanged() 刷新该行。源码对非数字 VIEWNUM 无保护；HAP 不崩溃，保持原值并打开详情。
   */
  bumpedViewNum(): SocialReadArticle {
    const parsed: number = Number(this.VIEWNUM);
    if (this.VIEWNUM === '' || Number.isNaN(parsed)) {
      return this.cloneWithViewNum(this.VIEWNUM);
    }
    return this.cloneWithViewNum(String(Math.trunc(parsed) + 1));
  }

  /** 生成新实例供 @State 数组替换刷新（ForEach 键含 VIEWNUM，避免原地改对象不重绘） */
  cloneWithViewNum(nextViewNum: string): SocialReadArticle {
    const copy: SocialReadArticle = new SocialReadArticle();
    copy.TITLE = this.TITLE;
    copy.COVER = this.COVER;
    copy.PUBLISHTIME = this.PUBLISHTIME;
    copy.SERVERSTIMES = this.SERVERSTIMES;
    copy.VIEWNUM = nextViewNum;
    copy.URL = this.URL;
    copy.XLH = this.XLH;
    copy.COMMENTABLE = this.COMMENTABLE;
    copy.COMMENTNUM = this.COMMENTNUM;
    copy.ROWNUM = this.ROWNUM;
    return copy;
  }
}

/** 相对时间格式化 — 1:1 还原 e.h(str, str2, "")（e.java:119-152） */
export class SocialReadTime {
  /**
   * e.h(publishTime, serverTime, "")：
   *   serverTime 为空取当前时间；serverTime < publishTime → ""；
   *   同日：0 分钟 → "N秒前"；1..60 分钟 → "N分钟前"；61..120 分钟 → "1小时前"；其余 → "HH:mm"；
   *   跨日：昨天 → "昨天"；同年 → "MM-dd"；跨年 → "yyyy-MM-dd"。
   */
  static relative(publishTime: string, serverTime: string): string {
    if (publishTime === '') {
      return '';
    }
    const date: Date = SocialReadTime.parseDateTime(publishTime);
    const ref: Date = serverTime === '' ? new Date() : SocialReadTime.parseDateTime(serverTime);
    if (Number.isNaN(date.getTime()) || Number.isNaN(ref.getTime())) {
      return '';
    }
    if (ref.getTime() < date.getTime()) {
      return '';
    }
    const diffSec: number = Math.floor((ref.getTime() - date.getTime()) / 1000);
    const diffMin: number = Math.floor(diffSec / 60);
    if (!SocialReadTime.sameDay(ref, date)) {
      return SocialReadTime.crossDay(ref, date);
    }
    if (diffMin === 0) {
      return String(diffSec % 60) + '秒前';
    }
    if (diffMin > 0 && diffMin <= 60) {
      return String(diffMin) + '分钟前';
    }
    if (diffMin <= 60 || diffMin > 120) {
      return SocialReadTime.hhmm(date);
    }
    return '1小时前';
  }

  /** 跨日分支（e.java:131-136）：昨天 / 同年 MM-dd / 跨年 yyyy-MM-dd */
  private static crossDay(ref: Date, date: Date): string {
    const sameYear: boolean = ref.getFullYear() === date.getFullYear();
    if (sameYear && ref.getMonth() === date.getMonth() && ref.getDate() === date.getDate() + 1) {
      return '昨天';
    }
    if (sameYear) {
      return SocialReadTime.mmdd(date);
    }
    return SocialReadTime.ymd(date);
  }

  /** SimpleDateFormat("yyyy-MM-dd HH:mm:ss")，Java 为本地时区；HAP 用 '/' 兼容解析 */
  private static parseDateTime(text: string): Date {
    return new Date(text.replace(/-/g, '/'));
  }

  private static sameDay(a: Date, b: Date): boolean {
    return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
  }

  private static pad2(value: number): string {
    return value < 10 ? '0' + String(value) : String(value);
  }

  private static hhmm(date: Date): string {
    return SocialReadTime.pad2(date.getHours()) + ':' + SocialReadTime.pad2(date.getMinutes());
  }

  private static mmdd(date: Date): string {
    return SocialReadTime.pad2(date.getMonth() + 1) + '-' + SocialReadTime.pad2(date.getDate());
  }

  private static ymd(date: Date): string {
    return String(date.getFullYear()) + '-' + SocialReadTime.mmdd(date);
  }
}

/** 页面路由与 intent 参数键（ReadActivity.java:67-70、ReadDetailActivity.java:168/183） */
export class SocialReadRoute {
  static readonly LIST_PAGE: string = 'pages/SocialReadListPage';
  static readonly DETAIL_PAGE: string = 'pages/SocialReadDetailPage';
  static readonly KEY_URL: string = 'url';
  static readonly KEY_ID: string = 'id';
  /** 调用方 NewNewsActivity.java:182 / Ex:172 会写入，但 ReadDetailActivity 未读取；仅文档化保留键名 */
  static readonly KEY_IS_COMMENT: string = 'is_commetn';
  /** R.string.scoial_read="阅读"（ReadActivity.java:96 / ReadDetailActivity.java:146 初始标题） */
  static readonly TITLE_READ: string = '阅读';
  /** ReadActivity.java:29：每页 10 条（m=10） */
  static readonly PAGE_SIZE: number = 10;
}

/** ReadDetailActivity intent extras：url / id（is_commetn 不读取） */
export class SocialReadDetailParams {
  url: string = '';
  id: string = '';

  static parse(params: Record<string, Object> | undefined): SocialReadDetailParams {
    const result: SocialReadDetailParams = new SocialReadDetailParams();
    if (params === undefined || params === null) {
      return result;
    }
    const rawUrl: Object = params[SocialReadRoute.KEY_URL];
    if (typeof rawUrl === 'string') {
      result.url = rawUrl as string;
    }
    const rawId: Object = params[SocialReadRoute.KEY_ID];
    if (typeof rawId === 'string') {
      result.id = rawId as string;
    }
    return result;
  }
}
