/**
 * 「我的签到」（SchoolLocation）实体与时段工具 — 1:1 对应 APK 反编译源码。
 *
 * 【源码证据】temp/jadx_final/sources/com/lysoft/android/lyyd/school/
 *   - entity/LocationPermission.java（11 行，implements INotProguard）：
 *       public String ZT;
 *       public String endTime = "23:59";
 *       public boolean punchCardStatus;
 *       public String setTime;
 *   - entity/LocationRecord.java（12 行，implements INotProguard）：
 *       card_time / customer_id / id / place / sign_success（全部 String，Gson 反射绑定）。
 *   - util/b.java L254-L272 `g(String setTime, String endTime)`：判断当前时间是否落在
 *     [setTime, endTime] 之间 —— 两个入参都必须非空且包含 ":"，再用
 *     e.f13232a（SimpleDateFormat("yyyy-MM-dd HH:mm")）把「当天日期 + 时段」拼成字符串解析为毫秒，
 *     仅当 now > start && now < end 返回 true（边界为严格开区间）。
 *   - util/b.java L14-L20 T0：card_time = e.e(e.f13232a) —— 即
 *     SimpleDateFormat("yyyy-MM-dd HH:mm") 的当前时间（注意不是带秒的 f13233b，签到时间粒度到分钟）。
 *   - adapter/LocationRecordAdapter.java L91-L103：sign_success == "1" → "签到成功"
 *     （首项 icon=mobile_campus_school_location_success，非首项 icon=..._past_success），
 *     否则 → "签到失败"（icon=..._fail）；place→tv_location、card_time→tv_time，空值显示空串。
 *
 * 页面：pages/SchoolLocationPage.ets；接口：network/SchoolLocationApi.ets。
 */

/** LocationPermission.java（11 行）字段 1:1：ZT=开通状态（"0" 已开通）、setTime/endTime=签到时段、punchCardStatus=今日是否已打卡 */
export class LocationPermission {
  ZT: string = '';
  endTime: string = '23:59';
  punchCardStatus: boolean = false;
  setTime: string = '';
}

/** LocationRecord.java（12 行）字段 1:1：sign_success="1" 为签到成功，place=签到地点，card_time=签到时间 */
export class LocationRecord {
  card_time: string = '';
  customer_id: string = '';
  id: string = '';
  place: string = '';
  sign_success: string = '';
}

/** 签到时段/时间工具 — 对应源码 school/util/b.java 的 g() 与 framework/util/e.java 的 f13232a 格式化 */
export class SchoolLocationTime {
  /** 源码 e.f13232a = SimpleDateFormat("yyyy-MM-dd HH:mm")：card_time 与时段比较同款格式 */
  static readonly CARD_TIME_PATTERN: string = 'yyyy-MM-dd HH:mm';

  /** 源码 util/b.T0 的 e.e(e.f13232a)：当前时间 "yyyy-MM-dd HH:mm" */
  static nowCardTime(): string {
    const now: Date = new Date();
    const date: string = String(now.getFullYear()) + '-' + String(now.getMonth() + 1).padStart(2, '0') +
      '-' + String(now.getDate()).padStart(2, '0');
    const time: string = String(now.getHours()).padStart(2, '0') + ':' +
      String(now.getMinutes()).padStart(2, '0');
    return date + ' ' + time;
  }

  /** 源码 util/b.g(setTime, endTime)：当前是否在签到时段内（严格开区间，解析失败一律 false） */
  static inRange(setTime: string, endTime: string): boolean {
    if (setTime === '' || setTime.indexOf(':') < 0) {
      return false;
    }
    if (endTime === '' || endTime.indexOf(':') < 0) {
      return false;
    }
    const start: number = SchoolLocationTime.timeOfToday(setTime);
    const end: number = SchoolLocationTime.timeOfToday(endTime);
    if (start < 0 || end < 0) {
      return false;
    }
    const now: number = Date.now();
    return now > start && now < end;
  }

  /** 把 "HH:mm" 拼到当天日期上取毫秒（源码 str4 = 当天 "yyyy-MM-dd" + " " + str 再 parse） */
  private static timeOfToday(hhmm: string): number {
    const parts: string[] = hhmm.split(':');
    if (parts.length < 2) {
      return -1;
    }
    const hour: number = Number(parts[0]);
    const minute: number = Number(parts[1]);
    if (Number.isNaN(hour) || Number.isNaN(minute)) {
      return -1;
    }
    const today: Date = new Date();
    return new Date(today.getFullYear(), today.getMonth(), today.getDate(), hour, minute, 0, 0).getTime();
  }
}
