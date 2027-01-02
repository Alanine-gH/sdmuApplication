import { liveViewManager } from '@kit.LiveViewKit';
import { Want, wantAgent } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { CourseItem } from '../model/CourseModel';

export interface LiveViewOpResult {
  ok: boolean;
  message: string;
}

export interface CourseTimeSlot {
  startMin: number;
  endMin: number;
  startText: string;
  endText: string;
}

export interface PickedCourseInfo {
  course: CourseItem;
  statusLabel: string;
  timeRange: string;
  keepMinutes: number;
}

const SECTION_TIMES: CourseTimeSlot[] = [
  { startMin: 8 * 60, endMin: 8 * 60 + 45, startText: '08:00', endText: '08:45' },
  { startMin: 8 * 60 + 55, endMin: 9 * 60 + 40, startText: '08:55', endText: '09:40' },
  { startMin: 10 * 60, endMin: 10 * 60 + 45, startText: '10:00', endText: '10:45' },
  { startMin: 10 * 60 + 55, endMin: 11 * 60 + 40, startText: '10:55', endText: '11:40' },
  { startMin: 14 * 60, endMin: 14 * 60 + 45, startText: '14:00', endText: '14:45' },
  { startMin: 14 * 60 + 55, endMin: 15 * 60 + 40, startText: '14:55', endText: '15:40' },
  { startMin: 16 * 60, endMin: 16 * 60 + 45, startText: '16:00', endText: '16:45' },
  { startMin: 16 * 60 + 55, endMin: 17 * 60 + 40, startText: '16:55', endText: '17:40' },
  { startMin: 19 * 60, endMin: 19 * 60 + 45, startText: '19:00', endText: '19:45' },
  { startMin: 19 * 60 + 55, endMin: 20 * 60 + 40, startText: '19:55', endText: '20:40' },
  { startMin: 20 * 60 + 50, endMin: 21 * 60 + 35, startText: '20:50', endText: '21:35' },
  { startMin: 21 * 60 + 45, endMin: 22 * 60 + 30, startText: '21:45', endText: '22:30' }
];

/**
 * 实况窗总开关（go/no-go 常量）：默认 false，v3.6.0 发布面不启用。
 * 依据 docs/harmony_features_audit_v36.md §2.3/§3.6/R1 与 SDK
 * @hms.core.liveview.liveViewManager.d.ts：
 * 1. LiveView.event 合法值仅 TAXI/DELIVERY/FLIGHT/TRAIN/QUEUE/PICK_UP/SCORE/RENT/
 *    TIMER/WORKOUT/NAVIGATION/CHECK_IN/EXPRESS/PROGRESS/TRADE，不存在 SCHEDULE；
 * 2. 课表/会议提醒不在实况窗场景准入清单内，且 1003500005 需在 AGC 申请正式权益，
 *    开启前还必须完成场景合规与真机验收；
 * 3. 关闭时 helper 内部与页面入口均不调用任何 LiveViewKit 接口，主流程零影响。
 * 仅当权益、场景准入和真机联调全部通过后，才允许把本常量改为 true 做实验验证。
 */
export const LIVE_VIEW_ENABLED: boolean = false;
export const COURSE_LIVE_VIEW_ID: number = 90101;
export const MEETING_LIVE_VIEW_ID: number = 1001;
/** 实验路径仅使用 SDK 合法且语义为“计时”的场景，不再使用 SCHEDULE/QUEUE */
const LIVE_VIEW_EVENT_TIMER: string = 'TIMER';
const ERR_LIVE_VIEW_PARAM: number = 401;
const ERR_LIVE_VIEW_DISABLED: number = 1003500004;
const ERR_LIVE_VIEW_NO_RIGHT: number = 1003500005;
const ERR_LIVE_VIEW_EXISTS: number = 1003500006;
const ERR_LIVE_VIEW_FREQUENT: number = 1003500008;
const LIVE_VIEW_SWITCH_OFF_MESSAGE: string = '请前往系统设置 > 应用和元服务 > 实况窗开启开关';

/**
 * 本地实况窗助手（LiveViewKit：课表实况胶囊 + 会议倒计时胶囊，实验路径默认关闭）
 */
export class LiveViewIntentHelper {
  private static seqCounter: number = 1;
  private static courseActive: boolean = false;

  /** 页面入口统一读取该开关：false 时不渲染实况窗入口、不自动同步、不调用 start/stop */
  public static isFeatureEnabled(): boolean {
    return LIVE_VIEW_ENABLED;
  }

  public static sectionRangeText(sectionStart: number, sectionEnd: number): string {
    const sIdx: number = Math.max(0, Math.min(SECTION_TIMES.length - 1, sectionStart - 1));
    const eIdx: number = Math.max(sIdx, Math.min(SECTION_TIMES.length - 1, sectionEnd - 1));
    return SECTION_TIMES[sIdx].startText + '-' + SECTION_TIMES[eIdx].endText;
  }

  public static pickCurrentOrNextCourse(
    courses: CourseItem[],
    todayWeek: number,
    now: Date = new Date()
  ): PickedCourseInfo | null {
    const jsDay: number = now.getDay();
    const todayWeekday: number = jsDay === 0 ? 7 : jsDay;
    const nowMin: number = now.getHours() * 60 + now.getMinutes();

    const todayList: CourseItem[] = courses.filter((c: CourseItem) => {
      if (c.dayOfWeek !== todayWeekday) {
        return false;
      }
      if (c.djz > 0 && todayWeek > 0) {
        return c.djz === todayWeek;
      }
      return true;
    });
    todayList.sort((a: CourseItem, b: CourseItem) => a.sectionStart - b.sectionStart);

    for (const c of todayList) {
      const sIdx: number = Math.max(0, Math.min(SECTION_TIMES.length - 1, c.sectionStart - 1));
      const eIdx: number = Math.max(sIdx, Math.min(SECTION_TIMES.length - 1, c.sectionEnd - 1));
      const startMin: number = SECTION_TIMES[sIdx].startMin;
      const endMin: number = SECTION_TIMES[eIdx].endMin;
      const range: string = SECTION_TIMES[sIdx].startText + '-' + SECTION_TIMES[eIdx].endText;

      if (nowMin >= startMin && nowMin <= endMin) {
        return {
          course: c,
          statusLabel: '上课中',
          timeRange: range,
          keepMinutes: Math.max(15, endMin - nowMin + 5)
        };
      }
      if (startMin > nowMin) {
        const diff: number = startMin - nowMin;
        return {
          course: c,
          statusLabel: diff <= 30 ? '即将上课' : SECTION_TIMES[sIdx].startText,
          timeRange: range,
          keepMinutes: Math.min(180, Math.max(30, endMin - nowMin + 5))
        };
      }
    }
    return null;
  }

  private static async buildScheduleWantAgent(): Promise<Object | undefined> {
    try {
      const wantAgentInfo: wantAgent.WantAgentInfo = {
        wants: [
          {
            bundleName: 'com.sdmu.sdmuapplication',
            abilityName: 'EntryAbility',
            parameters: { targetPage: 'pages/SchedulePage' }
          } as Want
        ],
        actionType: wantAgent.OperationType.START_ABILITIES,
        requestCode: 90101,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      };
      const agent = await wantAgent.getWantAgent(wantAgentInfo);
      return agent;
    } catch {
      return undefined;
    }
  }

  /** 启动或更新课表实况窗胶囊（状态栏 + 锁屏展示课程时间与教室；实验路径默认关闭） */
  public static async startCourseLiveView(
    course: CourseItem,
    statusLabel: string = ''
  ): Promise<LiveViewOpResult> {
    if (!LIVE_VIEW_ENABLED) {
      return { ok: false, message: '实况窗功能未启用' };
    }
    const view: liveViewManager.LiveView = await LiveViewIntentHelper.buildCourseLiveView(course, statusLabel);
    const result: LiveViewOpResult =
      await LiveViewIntentHelper.startOrUpdateLiveView(view, '已开启课表实况窗胶囊', '已更新课表实况窗胶囊');
    if (result.ok) {
      LiveViewIntentHelper.courseActive = true;
    }
    return result;
  }

  private static async buildCourseLiveView(
    course: CourseItem,
    statusLabel: string
  ): Promise<liveViewManager.LiveView> {
    const timeRange: string = LiveViewIntentHelper.sectionRangeText(course.sectionStart, course.sectionEnd);
    const sIdx: number = Math.max(0, Math.min(SECTION_TIMES.length - 1, course.sectionStart - 1));
    const label: string = statusLabel !== '' ? statusLabel : SECTION_TIMES[sIdx].startText;
    const place: string = course.location !== '' ? course.location : '教室待定';
    const clickAction: Object | undefined = await LiveViewIntentHelper.buildScheduleWantAgent();
    return {
      id: COURSE_LIVE_VIEW_ID,
      event: LIVE_VIEW_EVENT_TIMER,
      sequence: LiveViewIntentHelper.nextSequence(),
      isMute: false,
      liveViewData: {
        primary: {
          title: course.name,
          content: [
            { text: timeRange + ' 第' + course.sectionStart + '-' + course.sectionEnd + '节' },
            { text: ' · ' + place, textColor: '#FF97000C' }
          ],
          keepTime: 60,
          clickAction: clickAction
        },
        capsule: {
          type: liveViewManager.CapsuleType.CAPSULE_TYPE_TEXT,
          status: 1,
          icon: 'mobile_campus_schedule.png',
          title: label,
          content: course.name + ' · ' + place,
          backgroundColor: '#FF97000C'
        }
      }
    };
  }

  /** 统一 start/update 入口：先查系统开关，1003500006 转为更新，其余错误按权益/参数码提示 */
  private static async startOrUpdateLiveView(
    view: liveViewManager.LiveView,
    startMessage: string,
    updateMessage: string
  ): Promise<LiveViewOpResult> {
    try {
      const enabled: boolean = await liveViewManager.isLiveViewEnabled();
      if (!enabled) {
        return { ok: false, message: LIVE_VIEW_SWITCH_OFF_MESSAGE };
      }
      try {
        await liveViewManager.startLiveView(view);
        return { ok: true, message: startMessage };
      } catch (startErr) {
        const be = startErr as BusinessError;
        if (be.code === ERR_LIVE_VIEW_EXISTS) {
          await liveViewManager.updateLiveView(view);
          return { ok: true, message: updateMessage };
        }
        return { ok: false, message: LiveViewIntentHelper.toErrorMessage(be.code, '实况窗启动失败，请稍后重试') };
      }
    } catch (error) {
      const be = error as BusinessError;
      return { ok: false, message: LiveViewIntentHelper.toErrorMessage(be.code, '实况窗服务暂不可用，请稍后重试') };
    }
  }

  /** 进入课表页时自动同步今日正在上/下一节课程到实况窗（关闭时直接返回，零调用） */
  public static async syncTodayCourseLiveView(courses: CourseItem[], todayWeek: number): Promise<void> {
    if (!LIVE_VIEW_ENABLED) {
      return;
    }
    const picked: PickedCourseInfo | null = LiveViewIntentHelper.pickCurrentOrNextCourse(courses, todayWeek);
    if (picked === null) {
      return;
    }
    await LiveViewIntentHelper.startCourseLiveView(picked.course, picked.statusLabel);
  }

  /** 启动本地实况窗（如会议倒计时；实验路径默认关闭，错误信息按 SDK 错误码区分） */
  public static async startLocalLiveView(
    id: number,
    title: string,
    contentText: string
  ): Promise<LiveViewOpResult> {
    if (!LIVE_VIEW_ENABLED) {
      return { ok: false, message: '实况窗功能未启用' };
    }
    const view: liveViewManager.LiveView = {
      id: id,
      event: LIVE_VIEW_EVENT_TIMER,
      sequence: LiveViewIntentHelper.nextSequence(),
      liveViewData: {
        primary: {
          title: title,
          content: [{ text: contentText }],
          keepTime: 15
        }
      }
    };
    return LiveViewIntentHelper.startOrUpdateLiveView(view, '已开启实况窗', '已更新实况窗');
  }

  /** 结束本地实况窗：与 start 使用同一合法场景和递增 sequence，页面隐藏/结束时调用配对 */
  public static async stopLocalLiveView(id: number): Promise<boolean> {
    if (!LIVE_VIEW_ENABLED) {
      return false;
    }
    const view: liveViewManager.LiveView = {
      id: id,
      event: LIVE_VIEW_EVENT_TIMER,
      sequence: LiveViewIntentHelper.nextSequence(),
      liveViewData: {
        primary: {
          keepTime: 0
        }
      }
    };
    try {
      await liveViewManager.stopLiveView(view);
      return true;
    } catch {
      return false;
    }
  }

  /** 课表页隐藏/销毁时停止本页开启的课表实况窗，保证 start/stop 配对 */
  public static async stopCourseLiveView(): Promise<boolean> {
    if (!LIVE_VIEW_ENABLED || !LiveViewIntentHelper.courseActive) {
      return false;
    }
    LiveViewIntentHelper.courseActive = false;
    return LiveViewIntentHelper.stopLocalLiveView(COURSE_LIVE_VIEW_ID);
  }

  private static nextSequence(): number {
    const seq: number = LiveViewIntentHelper.seqCounter;
    LiveViewIntentHelper.seqCounter = seq + 1;
    return seq;
  }

  private static toErrorMessage(code: number, fallback: string): string {
    if (code === ERR_LIVE_VIEW_DISABLED) {
      return LIVE_VIEW_SWITCH_OFF_MESSAGE;
    }
    if (code === ERR_LIVE_VIEW_NO_RIGHT) {
      return '当前应用尚未获得实况窗服务权益，暂无法使用';
    }
    if (code === ERR_LIVE_VIEW_PARAM) {
      return '实况窗参数校验失败，请稍后重试';
    }
    if (code === ERR_LIVE_VIEW_FREQUENT) {
      return '实况窗操作过于频繁，请稍后再试';
    }
    return fallback;
  }
}
