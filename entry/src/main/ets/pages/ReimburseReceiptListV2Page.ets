import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { EmptyView } from '../components/EmptyView';
import { LoadingView } from '../components/LoadingView';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { ReimburseV2Api } from '../network/ReimburseV2Api';
import {
  ReimbursedV2Bean,
  ReimburseV2ParamItem,
  ReimburseV2Route,
  ReimburseV2TabTitle,
  ReimburseV2LoadStatus
} from '../model/ReimburseV2Model';

/** 弹窗尺寸口径（mobile_campus_reimburse_dialog_detailv2.xml / ReimburseDetailDialogV2.java L47-L57） */
const DIALOG_WIDTH_RATIO: number = 0.8;
const DIALOG_HEIGHT_RATIO: number = 0.7;
const FALLBACK_WINDOW_WIDTH_VP: number = 360;
const FALLBACK_WINDOW_HEIGHT_VP: number = 640;
const DIALOG_CONFIRM_WIDTH_VP: number = 160;
const DIALOG_CONFIRM_HEIGHT_VP: number = 40;
const DIALOG_CONFIRM_TOP_VP: number = 24;
const DIALOG_BOTTOM_PADDING_VP: number = 8;
const DIALOG_MIN_LIST_HEIGHT_VP: number = 80;
const DIALOG_DIVIDER_VP: number = 0.5;
const TICKET_FOOT_HEIGHT_VP: number = 40;

/**
 * 报销单据列表 V2 — 源码级翻译 ReceiptListActivityV2（108 行）+ ExpenseFragmentV2（144 行）
 * + UnExpenseFragmentV2（144 行）+ ReimburseDetailDialogV2（87 行）+ ReimburseDetailDialogAdapter（70 行）。
 *
 * 【源码证据】temp/jadx_final/sources/com/lysoft/android/lyyd/reimburse/view/
 *   - ReceiptListActivityV2：
 *     · L61-L64 static l = {"未报销单据","已报销单据"}；L77-L80 T1 标题仍为“科研项目”；
 *     · L87-L101 f1()：TabLayout(tabGravity=center, indicator/selected=primary) + ViewPager；
 *       L90 先 add(ExpenseFragmentV2.P1(q))，L91 再 add(UnExpenseFragmentV2.P1(q))；
 *       L97-L100 相邻页签 rightMargin=48dp；
 *     · L103-L107 y(Intent)：读取 "PROJECT_NUMBER"（实际收到的是 V2 列表传入的 PROJECT_ID）。
 *   - ExpenseFragmentV2（已报销取数）：L99-L101 Q1 → k.h(...).e(l) → e/c.e L174-L176 → d/c.U0：
 *       POST api/newProject/reimbursed，body {PROJECT_ID} → ReimbursedV2[]；
 *     · L35-L45 回调：count>0 → content，否则 empty；e() → error；f() → toast(str2)。
 *   - UnExpenseFragmentV2（未报销取数）：L104-L106 Q1(str) → j.h(...).j(str) → e/c.j L197-L199
 *       → d/c.W0：POST api/newProject/unreimbursed，body {PROJECT_ID} → ReimbursedV2[]；回调同构。
 *   - 【页签/数据源错位·源码保真】ViewPager 第 0 页（标题“未报销单据”）挂 ExpenseFragmentV2，
 *     实际请求 reimbursed（已报销数据）；第 1 页（标题“已报销单据”）挂 UnExpenseFragmentV2，
 *     实际请求 unreimbursed（未报销数据）。与 V1 ReceiptListPage 同源，不在翻译层纠偏。
 *   - 行点击 L70-L73：ReimburseDetailDialogV2.p(item)+show()；弹窗仅展示 item.PARAM_LIST。
 *   - 下拉刷新：各 Fragment 自己 PullToRefreshLayout → 重新 Q1。
 *
 * 【单据行】mobile_campus_reimburse_item_expensev2.xml + ExpenseAdapterV2 L63-L66：
 *   白底、padH12 V15；标签宽 64vp、15fp common_color_3；值色 #1b68b7、ml12：
 *   ① 单据编号 + PROOF_NUMBER 14fp + 右箭头 mobile_campus_reimburse_arrow_right；
 *   ② mt15 金额 + String.valueOf(REIMBURSEMENT_MONEY) 17fp；
 *   ③ mt15 单据日期 + REIMBURSEMENT_DATE 原样字符串 14fp（源码无日期格式化）。
 *   列表项之间 0.8vp divider_grey（common_single_lv.xml）。
 *
 * 【明细弹窗 ReimburseDetailDialogV2】宽 0.8×屏宽；内容区 ll_content 白色顶圆角 4dp、
 *   paddingBottom 8dp、高度上限 0.7×屏高（L47-L57 onLayoutChange）；tvTitle visibility=gone
 *   → 无标题。RecyclerView padH12 padB15，条目 project_detail_item：mt15，tv_key 宽 80vp
 *   15fp common_color_3，tv_value 15fp #1b68b7，两列 trim 后显示（Adapter L40-L48，空值先转 ""）。
 *   内容区与“确定”间 0.5vp 竖分隔（ll_content showDividers=middle + shape_vertical_divider）。
 *   “确定”：白字 #1b68b7 底、160×40vp、mt24、水平居中，点击 dismiss；底部
 *   mobile_campus_reimburse_ticketfoot 底图（centerCrop）。
 *
 * 【禁 mock】两页签各自真实请求；路由无 PROJECT_NUMBER 时按源码仍以空串请求，
 *   由服务端真实返回（业务失败→toast+错误态；网络异常→错误态），不伪造数据。
 */
@Entry
@Component
struct ReimburseReceiptListV2Page {
  /** 页签索引：0=未报销单据（源码 ExpenseFragmentV2 → reimbursed），1=已报销单据（unreimbursed） */
  @State pageTab: number = 0;
  @State expenseRows: ReimbursedV2Bean[] = [];
  @State expenseState: string = ReimburseV2LoadStatus.LOADING;
  @State expenseRefreshing: boolean = false;
  @State unexpenseRows: ReimbursedV2Bean[] = [];
  @State unexpenseState: string = ReimburseV2LoadStatus.LOADING;
  @State unexpenseRefreshing: boolean = false;
  @State showDetail: boolean = false;
  @State detailParams: ReimburseV2ParamItem[] = [];
  @StorageProp('windowWidthVp') windowWidthVp: number = FALLBACK_WINDOW_WIDTH_VP;
  @StorageProp('windowHeightVp') windowHeightVp: number = FALLBACK_WINDOW_HEIGHT_VP;
  /** 源码 ReceiptListActivityV2.q：intent.getStringExtra("PROJECT_NUMBER")，值即 PROJECT_ID */
  private projectId: string = '';

  aboutToAppear(): void {
    this.projectId = this.readProjectId();
    // 源码 FragmentPagerAdapter 默认同时创建/启动两个 Fragment，各自 f1() 立即 Q1
    this.loadExpense(false);
    this.loadUnexpense(false);
  }

  /** 源码 ReceiptListActivityV2.y(Intent) L104-L107：读取路由参数 PROJECT_NUMBER */
  private readProjectId(): string {
    const raw: Record<string, Object> | undefined = router.getParams() as Record<string, Object> | undefined;
    if (raw === undefined || raw === null) {
      return '';
    }
    const value: Object = raw[ReimburseV2Route.PROJECT_ID_PARAM];
    return typeof value === 'string' ? value as string : '';
  }

  /**
   * 源码 ExpenseFragmentV2.Q1 L99-L101：POST api/newProject/reimbursed {PROJECT_ID}
   * （页签 0“未报销单据”标题下的数据源）。
   */
  private loadExpense(isRefresh: boolean): void {
    if (isRefresh) {
      this.expenseRefreshing = true;
    } else {
      this.expenseState = ReimburseV2LoadStatus.LOADING;
    }
    ReimburseV2Api.getReimbursedListV2(this.projectId)
      .then((response: ApiResponse<ReimbursedV2Bean[]>) => {
        this.expenseRefreshing = false;
        if (response.code === 1000) {
          return;
        }
        if (response.code !== 0) {
          ApiService.logError('ReimburseReceiptListV2Page reimbursed fail: ' + response.message);
          this.expenseRows = [];
          this.expenseState = ReimburseV2LoadStatus.ERROR;
          this.showFailToast(response.message);
          return;
        }
        this.expenseRows = response.data;
        this.expenseState = this.expenseRows.length > 0 ? ReimburseV2LoadStatus.CONTENT : ReimburseV2LoadStatus.EMPTY;
      })
      .catch((error: BusinessError) => {
        ApiService.logError('ReimburseReceiptListV2Page reimbursed error: ' + error.message);
        this.expenseRefreshing = false;
        this.expenseRows = [];
        this.expenseState = ReimburseV2LoadStatus.ERROR;
      });
  }

  /**
   * 源码 UnExpenseFragmentV2.Q1 L104-L106：POST api/newProject/unreimbursed {PROJECT_ID}
   * （页签 1“已报销单据”标题下的数据源）。
   */
  private loadUnexpense(isRefresh: boolean): void {
    if (isRefresh) {
      this.unexpenseRefreshing = true;
    } else {
      this.unexpenseState = ReimburseV2LoadStatus.LOADING;
    }
    ReimburseV2Api.getUnreimbursedListV2(this.projectId)
      .then((response: ApiResponse<ReimbursedV2Bean[]>) => {
        this.unexpenseRefreshing = false;
        if (response.code === 1000) {
          return;
        }
        if (response.code !== 0) {
          ApiService.logError('ReimburseReceiptListV2Page unreimbursed fail: ' + response.message);
          this.unexpenseRows = [];
          this.unexpenseState = ReimburseV2LoadStatus.ERROR;
          this.showFailToast(response.message);
          return;
        }
        this.unexpenseRows = response.data;
        this.unexpenseState =
          this.unexpenseRows.length > 0 ? ReimburseV2LoadStatus.CONTENT : ReimburseV2LoadStatus.EMPTY;
      })
      .catch((error: BusinessError) => {
        ApiService.logError('ReimburseReceiptListV2Page unreimbursed error: ' + error.message);
        this.unexpenseRefreshing = false;
        this.unexpenseRows = [];
        this.unexpenseState = ReimburseV2LoadStatus.ERROR;
      });
  }

  /** 源码回调 f()：toast(str2) */
  private showFailToast(message: string): void {
    const tip: string = message === '' ? '加载失败，请稍后重试' : message;
    this.getUIContext().getPromptAction().showToast({ message: tip });
  }

  /** 源码 b 类 L70-L73：点击单据行 → ReimburseDetailDialogV2.p(item) + show() */
  private openDetail(row: ReimbursedV2Bean): void {
    this.detailParams = row.PARAM_LIST;
    this.showDetail = true;
  }

  /** 源码 a 类（tvConfirm）+ AbstractBaseDialog：关闭明细弹窗 */
  private closeDetail(): void {
    this.showDetail = false;
  }

  /** 源码 onLayoutChange L47-L57：内容区高度上限 = 屏高 × 0.7 */
  private dialogContentMaxHeightVp(): number {
    const safeHeight: number = this.windowHeightVp > 0 ? this.windowHeightVp : FALLBACK_WINDOW_HEIGHT_VP;
    return Math.round(safeHeight * DIALOG_HEIGHT_RATIO);
  }

  /** 源码 AbstractBaseDialog(context, BaseDialog, 0.8f)：弹窗宽 = 屏宽 × 0.8 */
  private dialogWidthVp(): number {
    const safeWidth: number = this.windowWidthVp > 0 ? this.windowWidthVp : FALLBACK_WINDOW_WIDTH_VP;
    return Math.round(safeWidth * DIALOG_WIDTH_RATIO);
  }

  /** 内容区上限扣除底部 padding、分隔线、确定按钮 mt24 与 40vp 高后留给列表的滚动高度 */
  private dialogListMaxHeightVp(): number {
    const reserved: number = DIALOG_BOTTOM_PADDING_VP + DIALOG_DIVIDER_VP +
      DIALOG_CONFIRM_TOP_VP + DIALOG_CONFIRM_HEIGHT_VP;
    return Math.max(DIALOG_MIN_LIST_HEIGHT_VP, Math.round(this.dialogContentMaxHeightVp() - reserved));
  }

  build() {
    Stack() {
      Column() {
        TitleBar({ title: '科研项目', showBack: true })
        this.tabBar()

        if (this.pageTab === 0) {
          this.expenseTab()
        } else {
          this.unexpenseTab()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.main_bg'))

      if (this.showDetail) {
        this.detailDialog()
      }
    }
    .width('100%')
    .height('100%')
  }

  /** TabLayout：title 0=未报销单据，1=已报销单据；tabGravity=center、相邻 rightMargin 48 */
  @Builder
  tabBar() {
    Row() {
      this.tabItem(ReimburseV2TabTitle.UNREIMBURSED, 0)
      this.tabItem(ReimburseV2TabTitle.REIMBURSED, 1)
    }
    .width('100%')
    .height(44)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.white'))
  }

  @Builder
  tabItem(label: string, index: number) {
    Column() {
      Text(label)
        .fontSize(16)
        .fontColor(this.pageTab === index ? $r('app.color.mobile_campus_primary_color_default')
          : $r('app.color.common_color_1'))
      Column()
        .width(24)
        .height(2)
        .backgroundColor(this.pageTab === index ? $r('app.color.mobile_campus_primary_color_default')
          : Color.Transparent)
        .margin({ top: 4 })
    }
    .alignItems(HorizontalAlign.Center)
    .margin({ right: index === 0 ? 48 : 0 })
    .onClick(() => {
      this.pageTab = index;
    })
  }

  /** ViewPager 第 0 页：标题“未报销单据”，Fragment=ExpenseFragmentV2 → reimbursed */
  @Builder
  expenseTab() {
    Refresh({ refreshing: this.expenseRefreshing }) {
      this.receiptList(this.expenseRows, this.expenseState)
    }
    .width('100%')
    .layoutWeight(1)
    .onRefreshing(() => {
      this.loadExpense(true);
    })
  }

  /** ViewPager 第 1 页：标题“已报销单据”，Fragment=UnExpenseFragmentV2 → unreimbursed */
  @Builder
  unexpenseTab() {
    Refresh({ refreshing: this.unexpenseRefreshing }) {
      this.receiptList(this.unexpenseRows, this.unexpenseState)
    }
    .width('100%')
    .layoutWeight(1)
    .onRefreshing(() => {
      this.loadUnexpense(true);
    })
  }

  /** MultiStateView：loading / error / empty / content（ListView 0.8vp 分隔线） */
  @Builder
  receiptList(rows: ReimbursedV2Bean[], state: string) {
    if (state === ReimburseV2LoadStatus.LOADING) {
      Column() {
        LoadingView()
      }
      .width('100%')
      .height('100%')
    } else if (state === ReimburseV2LoadStatus.ERROR) {
      Column() {
        EmptyView({ tipText: '获取数据失败，请下拉重试' })
      }
      .width('100%')
      .height('100%')
    } else if (rows.length === 0) {
      Column() {
        EmptyView({ tipText: '暂无单据' })
      }
      .width('100%')
      .height('100%')
    } else {
      List() {
        ForEach(rows, (row: ReimbursedV2Bean, index: number) => {
          ListItem() {
            this.receiptItem(row)
          }
        }, (row: ReimbursedV2Bean, index: number) => row.PROOF_ID + '_' + row.PROOF_NUMBER + '_' + String(index))
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .divider({ strokeWidth: 0.8, color: $r('app.color.common_color_5') })
      .backgroundColor($r('app.color.white'))
    }
  }

  /** mobile_campus_reimburse_item_expensev2.xml：单据编号 / 金额 / 单据日期 三行 */
  @Builder
  receiptItem(row: ReimbursedV2Bean) {
    Column() {
      Row() {
        Text('单据编号')
          .fontSize(15)
          .fontColor($r('app.color.common_color_3'))
          .width(64)
        Text(row.PROOF_NUMBER)
          .fontSize(14)
          .fontColor('#1B68B7')
          .margin({ left: 12 })
          .layoutWeight(1)
        Image($r('app.media.mobile_campus_reimburse_arrow_right'))
          .width(14)
          .height(14)
          .objectFit(ImageFit.Contain)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row() {
        Text('金额')
          .fontSize(15)
          .fontColor($r('app.color.common_color_3'))
          .width(64)
        Text(row.REIMBURSEMENT_MONEY)
          .fontSize(17)
          .fontColor('#1B68B7')
          .margin({ left: 12 })
      }
      .width('100%')
      .margin({ top: 15 })
      .alignItems(VerticalAlign.Center)

      Row() {
        Text('单据日期')
          .fontSize(15)
          .fontColor($r('app.color.common_color_3'))
          .width(64)
        Text(row.REIMBURSEMENT_DATE)
          .fontSize(14)
          .fontColor('#1B68B7')
          .margin({ left: 12 })
          .layoutWeight(1)
      }
      .width('100%')
      .margin({ top: 15 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 15, bottom: 15 })
    .alignItems(HorizontalAlign.Start)
    .onClick(() => {
      this.openDetail(row);
    })
  }

  /** ReimburseDetailDialogV2：0.8 宽白色内容区（最高 0.7 屏高）+ 确定 + ticketfoot 底图 */
  @Builder
  detailDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.closeDetail();
        })

      Column() {
        Column() {
          this.dialogParamList()
          Divider()
            .color($r('app.color.common_color_5'))
            .strokeWidth(DIALOG_DIVIDER_VP)
            .width('100%')
          Text('确定')
            .fontSize(16)
            .fontColor($r('app.color.white'))
            .textAlign(TextAlign.Center)
            .width(DIALOG_CONFIRM_WIDTH_VP)
            .height(DIALOG_CONFIRM_HEIGHT_VP)
            .backgroundColor('#1B68B7')
            .margin({ top: DIALOG_CONFIRM_TOP_VP })
            .onClick(() => {
              this.closeDetail();
            })
        }
        .width('100%')
        .padding({ bottom: DIALOG_BOTTOM_PADDING_VP })
        .backgroundColor($r('app.color.white'))
        .borderRadius({ topLeft: 4, topRight: 4 })
        .constraintSize({ maxHeight: this.dialogContentMaxHeightVp() })

        Image($r('app.media.mobile_campus_reimburse_ticketfoot'))
          .width('100%')
          .height(TICKET_FOOT_HEIGHT_VP)
          .objectFit(ImageFit.Cover)
      }
      .width(this.dialogWidthVp())
      .onClick(() => {
        // 拦截弹窗内点击，避免冒泡到遮罩关闭
      })
    }
    .width('100%')
    .height('100%')
  }

  /** rv_container：RecyclerView padH12 padB15，逐项渲染 ReimbursedV2.PARAM_LIST */
  @Builder
  dialogParamList() {
    Scroll() {
      Column() {
        ForEach(this.detailParams, (item: ReimburseV2ParamItem, index: number) => {
          Row() {
            Text(item.COLUMN_NAME.trim())
              .fontSize(15)
              .fontColor($r('app.color.common_color_3'))
              .width(80)
            Text(item.COLUMN_VALUE.trim())
              .fontSize(15)
              .fontColor('#1B68B7')
              .layoutWeight(1)
          }
          .width('100%')
          .margin({ top: 15 })
          .alignItems(VerticalAlign.Top)
        }, (item: ReimburseV2ParamItem, index: number) => String(index) + '_' + item.COLUMN_NAME)
      }
      .width('100%')
      .padding({ left: 12, right: 12, bottom: 15 })
    }
    .width('100%')
    .scrollBar(BarState.Off)
    .constraintSize({ maxHeight: this.dialogListMaxHeightVp() })
  }
}
