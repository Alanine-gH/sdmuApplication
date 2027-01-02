import { describe, it, expect } from '@ohos/hypium';
import {
  VisionEnhancementHelper,
  DEFAULT_VISION_SEARCH_SCOPE,
  VisionSearchMatchItem,
  VisionCaptionCandidate
} from '../main/ets/common/VisionEnhancementHelper';
import {
  PerformanceSchedulerHelper,
  FAST_SCENE_APP_LAUNCH,
  FAST_SCENE_PAGE_LOAD,
  FAST_STATE_BEGIN,
  FAST_STATE_END,
  FAST_DURATION_SHORT,
  FAST_DURATION_MEDIUM,
  FAST_DURATION_LONG
} from '../main/ets/common/PerformanceSchedulerHelper';
import {
  HoldingHandHelper,
  HOLDING_HAND_NOT_HELD,
  HOLDING_HAND_LEFT,
  HOLDING_HAND_RIGHT,
  HOLDING_HAND_BOTH,
  HOLDING_HAND_UNKNOWN
} from '../main/ets/common/HoldingHandHelper';
import {
  OperatingHandHelper,
  OPERATING_HAND_UNKNOWN,
  OPERATING_HAND_LEFT,
  OPERATING_HAND_RIGHT
} from '../main/ets/common/OperatingHandHelper';
import { WidgetDataHelper } from '../main/ets/common/WidgetDataHelper';
import { ImmersiveLightHelper } from '../main/ets/common/ImmersiveLightHelper';

export default function m4HelpersTest() {
  describe('m4HelpersTest', () => {
    it('visionEnhancementHelperPureChecks', 0, async () => {
      // Scope sanitization (1..32 alphanumeric)
      expect(VisionEnhancementHelper.sanitizeSearchScope('')).assertEqual(DEFAULT_VISION_SEARCH_SCOPE);
      expect(VisionEnhancementHelper.sanitizeSearchScope('---')).assertEqual(DEFAULT_VISION_SEARCH_SCOPE);
      expect(VisionEnhancementHelper.sanitizeSearchScope('campus_2026!@#')).assertEqual('campus2026');
      const longScope = 'a'.repeat(50);
      expect(VisionEnhancementHelper.sanitizeSearchScope(longScope).length).assertEqual(32);

      // Query sanitization (1..100)
      expect(VisionEnhancementHelper.sanitizeSearchQuery('   ')).assertEqual('');
      expect(VisionEnhancementHelper.sanitizeSearchQuery('  图书馆晚霞  ')).assertEqual('图书馆晚霞');
      expect(VisionEnhancementHelper.sanitizeSearchQuery('x'.repeat(120)).length).assertEqual(100);

      // Image path validation (1..128)
      expect(VisionEnhancementHelper.isValidImagePathForIndex('')).assertFalse();
      expect(VisionEnhancementHelper.isValidImagePathForIndex('/data/storage/el2/base/cache/a.jpg')).assertTrue();
      expect(VisionEnhancementHelper.isValidImagePathForIndex('p'.repeat(129))).assertFalse();

      // Super-resolution eligibility
      expect(VisionEnhancementHelper.isEligibleForSuperResolution(32, 32)).assertFalse();
      expect(VisionEnhancementHelper.isEligibleForSuperResolution(800, 600)).assertTrue();
      expect(VisionEnhancementHelper.isEligibleForSuperResolution(5000, 3000)).assertFalse();

      // DocumentScanner originalUris size constraints
      expect(VisionEnhancementHelper.validateDocScanOriginalUriSize(200, 500)).assertFalse();
      expect(VisionEnhancementHelper.validateDocScanOriginalUriSize(1200, 1600)).assertTrue();
      expect(VisionEnhancementHelper.validateDocScanOriginalUriSize(1000, 3500)).assertFalse();

      // Filter and rank search results
      const rawItems: VisionSearchMatchItem[] = [
        { imagePath: '/cache/img1.jpg', scope: 'sdmu', similarity: 0.42 },
        { imagePath: '/cache/img2.jpg', scope: 'sdmu', similarity: 0.88 },
        { imagePath: '/cache/img1.jpg', scope: 'sdmu', similarity: 0.91 },
        { imagePath: '/cache/img3.jpg', scope: 'sdmu', similarity: 0.01 }
      ];
      const ranked = VisionEnhancementHelper.filterAndRankSearchResults(rawItems, 0.1, 10);
      expect(ranked.length).assertEqual(2);
      expect(ranked[0].imagePath).assertEqual('/cache/img2.jpg');
      expect(ranked[1].imagePath).assertEqual('/cache/img1.jpg');

      // Caption fallback matching
      const candidates: VisionCaptionCandidate[] = [
        { id: '101', title: '秋日图书馆', imagePath: '/a.jpg' },
        { id: '102', title: '教学楼晨光', imagePath: '/b.jpg' }
      ];
      const matched = VisionEnhancementHelper.matchCaptionsFallback('图书馆', candidates);
      expect(matched.length).assertEqual(1);
      expect(matched[0]).assertEqual('101');

      // Error formatting & null super-res safety
      expect(VisionEnhancementHelper.formatVisionError(1018700001).includes('超分')).assertTrue();
      expect(VisionEnhancementHelper.formatVisionError(1013100002).includes('文搜图')).assertTrue();
      const nullSr = await VisionEnhancementHelper.enhancePixelMapSuperResolution(null);
      expect(nullSr.success).assertFalse();
      expect(nullSr.pixelMap === null).assertTrue();
    });

    it('performanceSchedulerHelperPureChecks', 0, () => {
      expect(PerformanceSchedulerHelper.getMinIntervalMs(FAST_DURATION_SHORT)).assertEqual(3100);
      expect(PerformanceSchedulerHelper.getMinIntervalMs(FAST_DURATION_MEDIUM)).assertEqual(30500);
      expect(PerformanceSchedulerHelper.getMinIntervalMs(FAST_DURATION_LONG)).assertEqual(180500);

      // Thread ID sanitization (positive integers, unique, max 16)
      const tids = PerformanceSchedulerHelper.sanitizeThreadIds([
        -5, 0, NaN, 101, 102, 101, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115, 116, 117, 118
      ]);
      expect(tids.length).assertEqual(16);
      expect(tids[0]).assertEqual(101);
      expect(tids[15]).assertEqual(116);

      // Throttle state check
      const recordMap = new Map<string, number>();
      expect(
        PerformanceSchedulerHelper.canReportPerfHint(FAST_SCENE_APP_LAUNCH, FAST_DURATION_SHORT, 1000, recordMap)
      ).assertTrue();
      expect(
        PerformanceSchedulerHelper.canReportPerfHint(FAST_SCENE_APP_LAUNCH, FAST_DURATION_SHORT, 2500, recordMap)
      ).assertFalse();
      expect(
        PerformanceSchedulerHelper.canReportPerfHint(FAST_SCENE_APP_LAUNCH, FAST_DURATION_SHORT, 4200, recordMap)
      ).assertTrue();

      const payload = PerformanceSchedulerHelper.buildPerfHintPayload(
        FAST_SCENE_PAGE_LOAD,
        FAST_STATE_BEGIN,
        FAST_DURATION_SHORT,
        [2001]
      );
      expect(payload.sceneType).assertEqual(FAST_SCENE_PAGE_LOAD);
      expect(payload.sceneState).assertEqual(FAST_STATE_BEGIN);
      expect(payload.tids.length).assertEqual(1);

      const endPayload = PerformanceSchedulerHelper.buildPerfHintPayload(999, FAST_STATE_END, 99);
      expect(endPayload.sceneType).assertEqual(FAST_SCENE_PAGE_LOAD);
      expect(endPayload.sceneState).assertEqual(FAST_STATE_END);
      expect(endPayload.durationType).assertEqual(FAST_DURATION_SHORT);

      expect(PerformanceSchedulerHelper.formatPerfHintError(1027700005).includes('节流')).assertTrue();
      expect(PerformanceSchedulerHelper.showHdsOrFallbackSnackBar(null, '测试标题')).assertFalse();
    });

    it('holdingHandHelperPureChecks', 0, () => {
      expect(HoldingHandHelper.normalizeHoldingHandStatus(HOLDING_HAND_LEFT)).assertEqual(HOLDING_HAND_LEFT);
      expect(HoldingHandHelper.normalizeHoldingHandStatus(HOLDING_HAND_RIGHT)).assertEqual(HOLDING_HAND_RIGHT);
      expect(HoldingHandHelper.normalizeHoldingHandStatus(HOLDING_HAND_BOTH)).assertEqual(HOLDING_HAND_BOTH);
      expect(HoldingHandHelper.normalizeHoldingHandStatus(HOLDING_HAND_NOT_HELD)).assertEqual(HOLDING_HAND_NOT_HELD);
      expect(HoldingHandHelper.normalizeHoldingHandStatus(99)).assertEqual(HOLDING_HAND_UNKNOWN);

      expect(HoldingHandHelper.getHoldingHandLabel(HOLDING_HAND_LEFT)).assertEqual('左手握持');
      expect(HoldingHandHelper.getHoldingHandLabel(HOLDING_HAND_RIGHT)).assertEqual('右手握持');

      // Left-hand FAB alignment only on single-pane xs/sm
      expect(HoldingHandHelper.shouldAlignFabLeft(HOLDING_HAND_LEFT, 'sm', false)).assertTrue();
      expect(HoldingHandHelper.shouldAlignFabLeft(HOLDING_HAND_LEFT, 'xs', false)).assertTrue();
      expect(HoldingHandHelper.shouldAlignFabLeft(HOLDING_HAND_LEFT, 'md', false)).assertFalse();
      expect(HoldingHandHelper.shouldAlignFabLeft(HOLDING_HAND_LEFT, 'lg', false)).assertFalse();
      expect(HoldingHandHelper.shouldAlignFabLeft(HOLDING_HAND_LEFT, 'sm', true)).assertFalse();
      expect(HoldingHandHelper.shouldAlignFabLeft(HOLDING_HAND_RIGHT, 'sm', false)).assertFalse();

      const leftAlign = HoldingHandHelper.computeFabHandAlignment(HOLDING_HAND_LEFT, 'sm', 0, 0, 50, false);
      expect(leftAlign.alignLeft).assertTrue();
      expect(leftAlign.leftMarginVp).assertEqual(62);

      const rightAlign = HoldingHandHelper.computeFabHandAlignment(HOLDING_HAND_RIGHT, 'sm', 0, 4, 50, false);
      expect(rightAlign.alignLeft).assertFalse();
      expect(rightAlign.rightMarginVp).assertEqual(14);
    });

    it('holdingHandFabPagesLeftAlignmentChecks', 0, () => {
      // MarketPage：原 market_post right 15 / bottom 15 → 左手单手握持左停靠，水平边距对称 15/15
      const market = HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, 'sm', 15, 0, 0, false);
      expect(market.alignLeft).assertTrue();
      expect(market.leftMarginVp).assertEqual(15);
      expect(market.rightMarginVp).assertEqual(15);
      const marketXs = HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, 'xs', 15, 0, 0, false);
      expect(marketXs.alignLeft).assertTrue();
      expect(marketXs.leftMarginVp).assertEqual(15);

      // ReadingPage：原 reading_btn_library right 15 / bottom 15
      const reading = HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, 'sm', 15, 0, 0, false);
      expect(reading.alignLeft).assertTrue();
      expect(reading.leftMarginVp).assertEqual(15);
      expect(reading.rightMarginVp).assertEqual(15);

      // MeetingPage：原 meeting_add margin 16 → right 16 / bottom 16
      const meeting = HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, 'sm', 16, 0, 0, false);
      expect(meeting.alignLeft).assertTrue();
      expect(meeting.leftMarginVp).assertEqual(16);
      expect(meeting.rightMarginVp).assertEqual(16);

      // SupervisePage：原 supervise_supervisor right 12+avoidRight / bottom 12+avoidBottom
      // 含安全区对称：left = 12+avoidLeft，right = 12+avoidRight（avoidLeft=avoidRight=4 → 16/16）
      const supervise = HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, 'sm', 12, 4, 4, false);
      expect(supervise.alignLeft).assertTrue();
      expect(supervise.leftMarginVp).assertEqual(16);
      expect(supervise.rightMarginVp).assertEqual(16);
      const superviseSafe = HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, 'sm', 12, 3, 7, false);
      expect(superviseSafe.leftMarginVp).assertEqual(15);
      expect(superviseSafe.rightMarginVp).assertEqual(19);

      // SchoolCircleEntryPage：原 market_publish right 15+avoidRight / bottom 20+avoidBottom
      // 含安全区对称：left = 15+avoidLeft，right = 15+avoidRight（avoidLeft=avoidRight=4 → 19/19）
      const schoolCircle =
        HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, 'sm', 15, 4, 4, false);
      expect(schoolCircle.alignLeft).assertTrue();
      expect(schoolCircle.leftMarginVp).assertEqual(19);
      expect(schoolCircle.rightMarginVp).assertEqual(19);
      const schoolCircleSafe =
        HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, 'xs', 15, 3, 7, false);
      expect(schoolCircleSafe.leftMarginVp).assertEqual(18);
      expect(schoolCircleSafe.rightMarginVp).assertEqual(22);

      // 新页面默认 leftAxisOffsetVp=0：不叠加课表 50vp 节次轴偏移
      const noAxis = HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, 'sm', 15, 2, 2, false);
      expect(noAxis.leftMarginVp).assertEqual(17);
      expect(noAxis.rightMarginVp).assertEqual(17);
    });

    it('holdingHandFabPagesRightFallbackChecks', 0, () => {
      const rightStatuses: number[] = [
        HOLDING_HAND_RIGHT, HOLDING_HAND_BOTH, HOLDING_HAND_UNKNOWN, HOLDING_HAND_NOT_HELD
      ];
      for (const status of rightStatuses) {
        // 5 页右侧原值：Market/Reading 15、Meeting 16、Supervise 12+avoidRight、SchoolCircle 15+avoidRight
        const market = HoldingHandHelper.computeFabHandAlignmentForPage(status, 'sm', 15, 0, 0, false);
        expect(market.alignLeft).assertFalse();
        expect(market.rightMarginVp).assertEqual(15);
        const reading = HoldingHandHelper.computeFabHandAlignmentForPage(status, 'sm', 15, 0, 0, false);
        expect(reading.alignLeft).assertFalse();
        expect(reading.rightMarginVp).assertEqual(15);
        const meeting = HoldingHandHelper.computeFabHandAlignmentForPage(status, 'sm', 16, 0, 0, false);
        expect(meeting.alignLeft).assertFalse();
        expect(meeting.rightMarginVp).assertEqual(16);
        const supervise = HoldingHandHelper.computeFabHandAlignmentForPage(status, 'sm', 12, 4, 6, false);
        expect(supervise.alignLeft).assertFalse();
        expect(supervise.rightMarginVp).assertEqual(18);
        const schoolCircle = HoldingHandHelper.computeFabHandAlignmentForPage(status, 'sm', 15, 4, 6, false);
        expect(schoolCircle.alignLeft).assertFalse();
        expect(schoolCircle.rightMarginVp).assertEqual(21);
      }

      // md/lg/xl 宽屏：即使左手握持也保持右侧原值
      const wideBreakpoints: string[] = ['md', 'lg', 'xl'];
      for (const bp of wideBreakpoints) {
        const market = HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, bp, 15, 0, 0, false);
        expect(market.alignLeft).assertFalse();
        expect(market.rightMarginVp).assertEqual(15);
        const reading = HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, bp, 15, 0, 0, false);
        expect(reading.alignLeft).assertFalse();
        expect(reading.rightMarginVp).assertEqual(15);
        const meeting = HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, bp, 16, 0, 0, false);
        expect(meeting.alignLeft).assertFalse();
        expect(meeting.rightMarginVp).assertEqual(16);
        const supervise = HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, bp, 12, 4, 6, false);
        expect(supervise.alignLeft).assertFalse();
        expect(supervise.rightMarginVp).assertEqual(18);
        const schoolCircle = HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, bp, 15, 4, 6, false);
        expect(schoolCircle.alignLeft).assertFalse();
        expect(schoolCircle.rightMarginVp).assertEqual(21);
      }

      // 双栏分屏：xs/sm 下左手握持也保持右侧原值
      const splitMarket = HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, 'sm', 15, 0, 0, true);
      expect(splitMarket.alignLeft).assertFalse();
      expect(splitMarket.rightMarginVp).assertEqual(15);
      const splitReading = HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, 'sm', 15, 0, 0, true);
      expect(splitReading.alignLeft).assertFalse();
      expect(splitReading.rightMarginVp).assertEqual(15);
      const splitMeeting = HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, 'sm', 16, 0, 0, true);
      expect(splitMeeting.alignLeft).assertFalse();
      expect(splitMeeting.rightMarginVp).assertEqual(16);
      const splitSupervise = HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, 'sm', 12, 4, 6, true);
      expect(splitSupervise.alignLeft).assertFalse();
      expect(splitSupervise.rightMarginVp).assertEqual(18);
      const splitSchool =
        HoldingHandHelper.computeFabHandAlignmentForPage(HOLDING_HAND_LEFT, 'sm', 15, 4, 6, true);
      expect(splitSchool.alignLeft).assertFalse();
      expect(splitSchool.rightMarginVp).assertEqual(21);
    });

    it('operatingHandHelperPureChecks', 0, () => {
      expect(OperatingHandHelper.normalizeOperatingHandStatus(0)).assertEqual(OPERATING_HAND_UNKNOWN);
      expect(OperatingHandHelper.normalizeOperatingHandStatus(1)).assertEqual(OPERATING_HAND_LEFT);
      expect(OperatingHandHelper.normalizeOperatingHandStatus(2)).assertEqual(OPERATING_HAND_RIGHT);
      expect(OperatingHandHelper.normalizeOperatingHandStatus(3)).assertEqual(OPERATING_HAND_UNKNOWN);
      expect(OperatingHandHelper.normalizeOperatingHandStatus(99)).assertEqual(OPERATING_HAND_UNKNOWN);
      expect(OperatingHandHelper.isLeftHandOperated(OPERATING_HAND_LEFT)).assertTrue();
      expect(OperatingHandHelper.isLeftHandOperated(OPERATING_HAND_RIGHT)).assertFalse();
      expect(OperatingHandHelper.isLeftHandOperated(OPERATING_HAND_UNKNOWN)).assertFalse();

      expect(OperatingHandHelper.shouldAlignActionLeft(OPERATING_HAND_LEFT, 'sm', false)).assertTrue();
      expect(OperatingHandHelper.shouldAlignActionLeft(OPERATING_HAND_LEFT, 'xs', false)).assertTrue();
      expect(OperatingHandHelper.shouldAlignActionLeft(OPERATING_HAND_LEFT, 'md', false)).assertFalse();
      expect(OperatingHandHelper.shouldAlignActionLeft(OPERATING_HAND_LEFT, 'lg', false)).assertFalse();
      expect(OperatingHandHelper.shouldAlignActionLeft(OPERATING_HAND_LEFT, 'sm', true)).assertFalse();
      expect(OperatingHandHelper.shouldAlignActionLeft(OPERATING_HAND_RIGHT, 'sm', false)).assertFalse();
      expect(OperatingHandHelper.shouldAlignActionLeft(OPERATING_HAND_UNKNOWN, 'sm', false)).assertFalse();

      // 传阅宽按钮：原始 right 0 / bottom avoidAreaBottomVp；左手操作 → 左边距 = avoidLeft，右侧保持原值
      const leftConfig =
        OperatingHandHelper.computeActionHandAlignment(OPERATING_HAND_LEFT, 'sm', 0, 6, 0, false, false, false);
      expect(leftConfig.alignLeft).assertTrue();
      expect(leftConfig.leftMarginVp).assertEqual(6);
      expect(leftConfig.rightMarginVp).assertEqual(0);
      const rightConfig =
        OperatingHandHelper.computeActionHandAlignment(OPERATING_HAND_RIGHT, 'sm', 0, 6, 0, false, false, false);
      expect(rightConfig.alignLeft).assertFalse();
      expect(rightConfig.rightMarginVp).assertEqual(0);
      const unknownConfig =
        OperatingHandHelper.computeActionHandAlignment(OPERATING_HAND_UNKNOWN, 'sm', 0, 6, 0, false, false, false);
      expect(unknownConfig.alignLeft).assertFalse();
      const wideConfig =
        OperatingHandHelper.computeActionHandAlignment(OPERATING_HAND_LEFT, 'md', 0, 6, 0, false, false, false);
      expect(wideConfig.alignLeft).assertFalse();
      const splitConfig =
        OperatingHandHelper.computeActionHandAlignment(OPERATING_HAND_LEFT, 'sm', 0, 6, 0, true, false, false);
      expect(splitConfig.alignLeft).assertFalse();

      // 按压/提交中冻结当前停靠侧：状态变化不迁移用户正操作的目标
      const frozenRight =
        OperatingHandHelper.computeActionHandAlignment(OPERATING_HAND_LEFT, 'sm', 0, 6, 0, false, true, false);
      expect(frozenRight.alignLeft).assertFalse();
      const frozenLeft =
        OperatingHandHelper.computeActionHandAlignment(OPERATING_HAND_RIGHT, 'sm', 0, 6, 0, false, true, true);
      expect(frozenLeft.alignLeft).assertTrue();
      expect(frozenLeft.leftMarginVp).assertEqual(6);

      // 水平边距对称（含安全区）
      const symmetric =
        OperatingHandHelper.computeActionHandAlignment(OPERATING_HAND_LEFT, 'sm', 10, 4, 4, false, false, false);
      expect(symmetric.leftMarginVp).assertEqual(14);
      expect(symmetric.rightMarginVp).assertEqual(14);
    });

    it('multiDimensionWidgetPureChecks', 0, () => {
      expect(WidgetDataHelper.DIMENSION_2_2).assertEqual(2);
      expect(WidgetDataHelper.DIMENSION_2_4).assertEqual(3);
      expect(WidgetDataHelper.DIMENSION_4_4).assertEqual(4);

      const schedWant = WidgetDataHelper.buildScheduleWidgetWant();
      expect(schedWant.parameters?.['ohos.extra.param.key.form_name']).assertEqual('schedule_widget');
      expect(schedWant.parameters?.['ohos.extra.param.key.form_dimension']).assertEqual(4);

      const quick22Want = WidgetDataHelper.buildQuickEntryWidgetWant();
      expect(quick22Want.parameters?.['ohos.extra.param.key.form_name']).assertEqual('quick_entry_widget');
      expect(quick22Want.parameters?.['ohos.extra.param.key.form_dimension']).assertEqual(2);

      const quick24Want = WidgetDataHelper.buildQuickEntryWideWidgetWant();
      expect(quick24Want.parameters?.['ohos.extra.param.key.form_name']).assertEqual('quick_entry_widget');
      expect(quick24Want.parameters?.['ohos.extra.param.key.form_dimension']).assertEqual(3);

      // ImmersiveLightHelper fallbackBg must never return transparent and hide primary buttons
      expect(ImmersiveLightHelper.fallbackBg('#97000C')).assertEqual('#97000C');
    });
  });
}
