/**
 * ScoreHistory 实体 — 1:1 抄录 APK student_score/entity（Gson 字段名原样保留）。
 * 源码依据：
 *   - ScoreInfo.java（BJPM/BJPMSJ/XN/XNJD/XQCJLB/ZYPM/ZYPMSJ/remarkList + 内部类 RemarkListBean）
 *   - YearScoreInfo.java（CJLB/XN/XQ/XQJD）
 *   - CourseScoreInfo.java（BJPM/BKCJ/CXCJ/JD/KCDM/KCMC/KCXZ/PSCJ/QMCJ/QZCJ/SFYD/XF/XSCJ/YSCJ/ZSCJ）
 *   - ScoreDetail.java（AVGSCORE/BJPM/CJQJ/GKL/MAXSCORE/PLSL/SUMNUM/TOP）
 *   - ScoreDetailRank.java（BJPM/ISLIKE/LIKENUM/XH/XM/XSCJ/ZSCJ）
 *   - ScoreDetailDistribution.java（NUM/QJ）
 *   - TimeInfo.java（NEXTTIME/ROWSUM/UPDDATE）
 *   - LikeInfo.java（LIKENUM/STATUS/TARGETUSERID）
 */
export class RemarkListBean {
  REMARK: string = '';
  SERIAL: string = '';
  STUDENT_NUMBER: string = '';
  TERM: string = '';
  YEAR: string = '';
}

export class CourseScoreInfo {
  BJPM: string = '';
  BKCJ: string = '';
  CXCJ: string = '';
  JD: string = '';
  KCDM: string = '';
  KCMC: string = '';
  KCXZ: string = '';
  PSCJ: string = '';
  QMCJ: string = '';
  QZCJ: string = '';
  SFYD: string = '';
  XF: string = '';
  XSCJ: string = '';
  YSCJ: string = '';
  ZSCJ: string = '';
}

export class YearScoreInfo {
  CJLB: CourseScoreInfo[] = [];
  XN: string = '';
  XQ: string = '';
  XQJD: string = '';
}

export class ScoreInfo {
  BJPM: string = '';
  BJPMSJ: string = '';
  XN: string = '';
  XNJD: string = '';
  XQCJLB: YearScoreInfo[] = [];
  ZYPM: string = '';
  ZYPMSJ: string = '';
  remarkList: RemarkListBean[] = [];
}

export class ScoreDetailDistribution {
  NUM: string = '';
  QJ: string = '';
}

export class ScoreDetailRank {
  BJPM: string = '';
  ISLIKE: string = '';
  LIKENUM: string = '';
  XH: string = '';
  XM: string = '';
  XSCJ: string = '';
  ZSCJ: string = '';
}

export class ScoreDetail {
  AVGSCORE: string = '';
  BJPM: string = '';
  CJQJ: ScoreDetailDistribution[] = [];
  GKL: string = '';
  MAXSCORE: string = '';
  PLSL: string = '';
  SUMNUM: string = '';
  TOP: ScoreDetailRank[] = [];
}

export class TimeInfo {
  NEXTTIME: string = '';
  ROWSUM: string = '';
  UPDDATE: string = '';
}

export class LikeInfo {
  LIKENUM: string = '';
  STATUS: string = '';
  TARGETUSERID: string = '';
}
