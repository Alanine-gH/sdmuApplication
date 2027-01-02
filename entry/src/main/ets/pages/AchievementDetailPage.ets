import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { EmptyView } from '../components/EmptyView';
import { LoadingView } from '../components/LoadingView';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { AchievementDetailBean, AchievementRouteKey } from '../model/AchievementDetailModel';
import { AchievementDetailApi } from '../network/AchievementDetailApi';

/**
 * 科研“我的成果”列表 + “成果成员”弹窗页面化 — 报销模块源码级翻译。
 *
 * 【考证结论：APK 无独立 AchievementDetailActivity】
 *   1) APK manifest 只有 AchievementListActivity（exported=false，路由 /reimburse/achievement，
 *      ARouter$$Group$$reimburse.java L17），无 “AchievementDetailActivity”。
 *   2) AchievementDetailDialog 是 com.lysoft.android.lyyd.reimburse.widget.AchievementDetailDialog
 *      （AchievementDetailDialog.java L13-L41，继承 AbstractBaseDialog，宽 0.8f）：
 *        - 布局 mobile_campus_reimburse_dialog_detail_achievement.xml：
 *          tvTitle="成果成员"（#1b68b7 37px→18.5fp，高 118px→59vp）；
 *          ScrollView 内 tvPeople（28px→14fp，common_color_1，左距 24px→12vp）显示成员文本；
 *          tvConfirm="确定"（320×80px→160×40vp，白字 #1b68b7 底），点击 dismiss；
 *          底部 ImageView=mipmap/mobile_campus_reimburse_ticketfoot。
 *        - 唯一业务方法 o(String str) L39-L41 → tvPeople.setText(str)，无网络请求、无其它字段。
 *   3) 唯一调用方 AchievementListActivity：
 *        - 标题 T1 L181-L184："我的成果"；布局 mobile_campus_reimburse_activity_program_list.xml；
 *        - BaseAchievementBTActivity L12-L15：F2="#f2f2f2"、G2="科研数据以科研单位提供为准"，
 *          BaseActivityEx.setContentView L288-L309 把 G2 作为列表底部声明 TextView（#888888, padL20 v5）；
 *        - 取数 L166-L168/L199-L201 → AchievementModel.T0 GET achievement/list（详见 AchievementDetailApi.ets）；
 *        - 列表项 mobile_campus_reimburse_item_achievement.xml + adapter L153-L161：
 *          编号 ACHIEVEMENTS_NUMBER（17fp #1B68B7）、成果名称 ACHIEVEMENTS_NAME + 右箭头、
 *          成果类型 ACHIEVEMENTS_TYPE、日期 ACHIEVEMENTS_DATA>0→yyyy-MM-dd 否则 "——"；
 *          “成果成员”行在 XML L67 visibility="gone" 且 adapter 未赋值 → 保真省略；
 *        - 行点击 b.onItemClick L77-L80：q.o(item.ACHIEVEMENTS_MEMBER); q.show()。
 *   4) 原 HAP 占位页“成果成员”无任何引用（仅 main_pages.json L55 注册），不可达且无数据。
 *
 * 【本页语义】
 *   - 无参进入（列表入口，等价 AchievementListActivity）：GET achievement/list → 我的成果列表
 *     （loading/错误/空态/列表 + 底部科研数据声明）；点击行 → 带 ACHIEVEMENTS_MEMBER 打开本页详情。
 *   - 携带路由参数 ACHIEVEMENTS_MEMBER 进入（弹窗页面化，等价 AchievementDetailDialog）：
 *     标题“成果成员”、卡片内可滚动成员文本、底部“确定”按钮 → router.back() 返回（即 dismiss）；
 *     成员为空串时显示“暂无成果成员信息”空态（真实空值，不编造成员）。
 *   - 未新增任何源码之外的字段或交互；弹窗自有内容仅 tvTitle/tvPeople/tvConfirm/ticketfoot。
 */

@Entry
@Component
struct AchievementDetailPage {
  @State list: AchievementDetailBean[] = [];
  @State isLoading: boolean = true;
  @State showError: boolean = false;
  /** 页面化弹窗模式：路由传入 ACHIEVEMENTS_MEMBER 时成立（AchievementDetailDialog.o） */
  @State memberMode: boolean = false;
  @State memberText: string = '';
  @StorageProp('currentBreakpoint') currentBreakpoint: string = 'sm';
  @StorageProp('windowWidthVp') windowWidthVp: number = 360;

  aboutToAppear(): void {
    const params: object | undefined = router.getParams() as object | undefined;
    if (params !== undefined && params !== null) {
      const rec: Record<string, Object> = params as Record<string, Object>;
      const v: Object = rec[AchievementRouteKey.MEMBER];
      if (typeof v === 'string') {
        this.memberMode = true;
        this.memberText = v as string;
        this.isLoading = false;
        return;
      }
    }
    this.loadList();
  }

  /** 列表入口：AchievementListActivity.L2 L166-L168 → AchievementModel.T0 GET achievement/list */
  private loadList(): void {
    this.isLoading = true;
    this.showError = false;
    AchievementDetailApi.getAchievementList()
      .then((response: ApiResponse<AchievementDetailBean[]>) => {
        this.onListResponse(response);
      })
      .catch((error: BusinessError) => {
        this.isLoading = false;
        this.showError = true;
        ApiService.logError('AchievementDetailPage load fail: ' + error.message);
      });
  }

  private onListResponse(response: ApiResponse<AchievementDetailBean[]>): void {
    this.isLoading = false;
    if (response.code === 1000) {
      // 登录失效统一拦截层已处理（同 ProgramListPage 既有约定）
      return;
    }
    if (response.code !== 0) {
      // 源码回调 f() → toast(message)；页面进入错误态
      const msg: string = response.message === '' ? '服务器繁忙，请稍后再试' : response.message;
      this.getUIContext().getPromptAction().showToast({ message: msg });
      this.showError = true;
      return;
    }
    // 源码 g() → adapter.b(arrayList)；b()：count>0 → content，否则 EMPTY
    this.list = response.data;
  }

  /** 源码 AchievementListActivity.b.onItemClick L77-L80：q.o(item.ACHIEVEMENTS_MEMBER); q.show() */
  private openMember(bean: AchievementDetailBean): void {
    const params: Record<string, string> = {};
    params[AchievementRouteKey.MEMBER] = bean.ACHIEVEMENTS_MEMBER;
    router.pushUrl({ url: 'pages/AchievementDetailPage', params: params });
  }

  /** 源码 AchievementDetailDialog.a.onClick L23-L25：tvConfirm → dismiss；页面化后返回上一页 */
  private closeMember(): void {
    router.back();
  }

  /** 源码 c.getView L157-L161：>0 按 yyyy-MM-dd，否则 "——" */
  private formatDate(ms: number): string {
    if (ms <= 0) {
      return '——';
    }
    const date: Date = new Date(ms);
    const y: string = String(date.getFullYear());
    const m: string = String(date.getMonth() + 1).padStart(2, '0');
    const d: string = String(date.getDate()).padStart(2, '0');
    return y + '-' + m + '-' + d;
  }

  build() {
    Column() {
      TitleBar({ title: this.memberMode ? '成果成员' : '我的成果', showBack: true })
      if (this.memberMode) {
        Column() {
          this.memberDialogCard()
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        this.listBody()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F2F2F2')
  }

  /** 成果列表（源码 mobile_campus_reimburse_activity_program_list + BaseActivityEx 底部 G2 声明） */
  @Builder
  listBody() {
    if (this.isLoading) {
      Column() {
        LoadingView()
      }
      .width('100%')
      .layoutWeight(1)
    } else if (this.showError) {
      Column() {
        EmptyView({ tipText: '加载失败，请检查网络后重试' })
      }
      .width('100%')
      .layoutWeight(1)
    } else if (this.list.length === 0) {
      Column() {
        EmptyView({ tipText: '暂无成果数据' })
      }
      .width('100%')
      .layoutWeight(1)
    } else {
      List() {
        ForEach(this.list, (bean: AchievementDetailBean) => {
          ListItem() {
            this.achievementRow(bean)
          }
        }, (bean: AchievementDetailBean, index: number) => bean.ACHIEVEMENTS_NUMBER + '_' + index)
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ top: 12 })
      .backgroundColor($r('app.color.white'))
      .scrollBar(BarState.Off)
    }
    // BaseActivityEx.setContentView L299-L308：G2() 底部声明 #888888（-7829368）padL20 v5
    Text('科研数据以科研单位提供为准')
      .fontSize(14)
      .fontColor('#888888')
      .width('100%')
      .padding({ left: 20, right: 16, top: 5, bottom: 5 })
      .backgroundColor('#F2F2F2')
  }

  /** 列表行：mobile_campus_reimburse_item_achievement.xml + AchievementListActivity.c L136-L162 */
  @Builder
  achievementRow(bean: AchievementDetailBean) {
    Column() {
      this.numberLine(bean.ACHIEVEMENTS_NUMBER)
      this.textRow('成果名称', bean.ACHIEVEMENTS_NAME, 15, true)
      // 成果成员行：XML L67 visibility="gone"，adapter 未赋值 → 保真省略，点击后弹窗展示
      this.textRow('成果类型', bean.ACHIEVEMENTS_TYPE, 15, false)
      this.textRow('日期', this.formatDate(bean.ACHIEVEMENTS_DATA), 15, false)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 15, bottom: 15 })
    .border({ width: { bottom: 0.5 }, color: $r('app.color.common_color_5') })
    .onClick(() => {
      this.openMember(bean);
    })
  }

  /** 编号行：label 15fp common_color_3 宽 64dp；值 17fp #1B68B7 ml12（34px→17fp） */
  @Builder
  numberLine(value: string) {
    Row() {
      Text('编号')
        .fontSize(15)
        .fontColor($r('app.color.common_color_3'))
        .width(64)
      Text(value)
        .fontSize(17)
        .fontColor('#1B68B7')
        .margin({ left: 12 })
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  /** 普通信息行：label 15fp（30px）；值 14fp（28px）common_color_1 ml12；mt15（30px） */
  @Builder
  textRow(label: string, value: string, top: number, showArrow: boolean) {
    Row() {
      Text(label)
        .fontSize(15)
        .fontColor($r('app.color.common_color_3'))
        .width(64)
      Text(value)
        .fontSize(14)
        .fontColor($r('app.color.common_color_1'))
        .margin({ left: 12 })
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (showArrow) {
        Image($r('app.media.mobile_campus_reimburse_arrow_right'))
          .width(14)
          .height(14)
          .objectFit(ImageFit.Contain)
      }
    }
    .width('100%')
    .margin({ top: top })
    .alignItems(VerticalAlign.Center)
  }

  /** 成员文本区：tvPeople 在 ScrollView 中滚动（14fp common_color_1 ml12），空串走真实空态 */
  @Builder
  memberContentView() {
    if (this.memberText === '') {
      Column() {
        EmptyView({ tipText: '暂无成果成员信息' })
      }
      .width('100%')
      .layoutWeight(1)
    } else {
      Scroll() {
        Text(this.memberText)
          .fontSize(14)
          .fontColor($r('app.color.common_color_1'))
          .width('100%')
          .padding({ left: 12, right: 12 })
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.TopStart)
      .scrollBar(BarState.Off)
    }
  }

  /** 弹窗页面化：mobile_campus_reimburse_dialog_detail_achievement.xml，宽 0.8 屏（AbstractBaseDialog.l） */
  @Builder
  memberDialogCard() {
    Column() {
      Column() {
        Text('成果成员')
          .fontSize(18.5)
          .fontColor('#1B68B7')
          .width('100%')
          .height(59)
          .textAlign(TextAlign.Center)
        this.memberContentView()
        Text('确定')
          .fontSize(16)
          .fontColor($r('app.color.white'))
          .backgroundColor('#1B68B7')
          .width(160)
          .height(40)
          .textAlign(TextAlign.Center)
          .margin({ top: 24, bottom: 24 })
          .hoverEffect(HoverEffect.Highlight)
          .onClick(() => {
            this.closeMember();
          })
      }
      .width('100%')
      .height(300)
      .backgroundColor($r('app.color.white'))
      .borderRadius(8)

      Image($r('app.media.mobile_campus_reimburse_ticketfoot'))
        .width('100%')
        .height(40)
        .objectFit(ImageFit.Cover)
        .margin({ top: -8 })
    }
    .width('80%')
    .constraintSize({ maxWidth: BreakpointSystem.getDialogMaxWidth(this.currentBreakpoint, this.windowWidthVp) })
  }
}
