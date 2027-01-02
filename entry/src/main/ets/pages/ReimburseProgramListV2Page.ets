import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { EmptyView } from '../components/EmptyView';
import { LoadingView } from '../components/LoadingView';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { ReimburseV2Api } from '../network/ReimburseV2Api';
import {
  ReimbursementV2Bean,
  ReimburseV2ParamItem,
  ReimburseV2Route,
  ReimburseV2LoadStatus
} from '../model/ReimburseV2Model';

/**
 * 科研项目列表 V2 — 源码级翻译 ProgramListActivityV2（153 行，HAP 原仅有 V1 ProgramListPage）。
 *
 * 【源码证据】temp/jadx_final/sources/com/lysoft/android/lyyd/reimburse/view/ProgramListActivityV2.java
 *   布局 mobile_campus_reimburse_activity_program_listv2.xml：根 LinearLayout 竖向、bg #f2f2f2，
 *   toolbar_normal（T1 L124-L127 标题“科研项目”）+ common_refresh_lv_rl（MultiStateView 包
 *   PullToRefreshLayout+ListView）。
 *   - f1() L137-L147：ListView padTop 12vp、divider=mobile_campus_reimburse_divider（12vp #f2f2f2），
 *     adapter=ProgramAdapterV2，首次 O2()。
 *   - O2() L109-L111 → p.i(...).f() → e/c.f → d/c.V0：GET api/newProject/reimbursement
 *     → ReimbursementV2[]；下拉刷新 c 类 a() L86-L88 再走 O2()。
 *   - 回调 L36-L65：成功先收刷新动画；条目>0 → content，否则 EMPTY；网络异常 e() → ERROR；
 *     业务失败 f() → m(str2) toast。
 *   - 行点击 b 类 L68-L79 / L129-L134：bundle{PROJECT_NUMBER = item.PROJECT_ID} → Y0
 *     (/new_reimburse/receiptList) → pages/ReimburseReceiptListV2Page。
 *   - “查看项目详情” d 类 L95-L106：bundle{PROJECT_NUMBER = item.PROJECT_ID} → Z0
 *     (/new_reimburse/detail) → pages/ReimburseProjectDetailV2Page。
 *   注意路由参数键为 PROJECT_NUMBER，但值是 PROJECT_ID（L75/L102），与 V1 参数语义不同。
 *
 * 【条目布局】adapter/ProgramAdapterV2.java + mobile_campus_reimburse_item_program_v2.xml：
 *   根白底，三段由 shape_vertical_divider（0.5vp common_color_5）分隔：
 *   ① padH12 T17 B18：行1 “项目名称”14fp common_color_3 + PROJECT_NAME 16fp #1b68b7 ml12；
 *      行2 mt17 “部门编号” + String.valueOf(DEPT_ID) 14fp #1b68b7 ml12 + 右箭头；
 *      行3 mt8 “项目编码” + PROJECT_ID 14fp #1b68b7 ml12（tvState=gone 源码未赋值，保真省略）。
 *   ② ll_content 横向 padH12 T17 B18：PARAM_LIST 逐项（addKeyValue L62-L73：COLUMN_NAME 为空跳过，
 *      COLUMN_VALUE null→""），列间 shape_horizontal_divider（1vp）：
 *      tv_value（#1b68b7，XML 未设字号按默认 14fp）在上、tv_key 13fp common_color_3 mt8 在下，
 *      两列均居中，文本 trim 后显示。
 *   ③ “查看项目详情” 16fp #1b68b7 高44vp 宽满、文字居中，独立点击进项目详情。
 *
 * 【禁 mock】全部数据来自真实 GET 接口；加载/空/错/下拉刷新均真实状态。
 */
@Entry
@Component
struct ReimburseProgramListV2Page {
  @State rows: ReimbursementV2Bean[] = [];
  @State loadState: string = ReimburseV2LoadStatus.LOADING;
  @State isRefreshing: boolean = false;

  aboutToAppear(): void {
    this.loadPrograms(false);
  }

  /** 源码 O2()：GET api/newProject/reimbursement（下拉刷新复用，isRefresh 仅控制转圈态） */
  private loadPrograms(isRefresh: boolean): void {
    if (isRefresh) {
      this.isRefreshing = true;
    } else {
      this.loadState = ReimburseV2LoadStatus.LOADING;
    }
    ReimburseV2Api.getReimbursementListV2()
      .then((response: ApiResponse<ReimbursementV2Bean[]>) => {
        this.isRefreshing = false;
        if (response.code === 1000) {
          // 登录失效：HttpClient 统一层已清会话并跳登录，此处不覆盖页面状态
          return;
        }
        if (response.code !== 0) {
          this.onLoadFail(response.message);
          return;
        }
        this.rows = response.data;
        this.loadState = this.rows.length > 0 ? ReimburseV2LoadStatus.CONTENT : ReimburseV2LoadStatus.EMPTY;
      })
      .catch((error: BusinessError) => {
        // 源码回调 e()：网络/解析异常 → u2(ERROR)，无数据
        ApiService.logError('ReimburseProgramListV2Page load error: ' + error.message);
        this.isRefreshing = false;
        this.rows = [];
        this.loadState = ReimburseV2LoadStatus.ERROR;
      });
  }

  /** 源码回调 f()：业务失败 toast(str2) 并切错误态（错误态仍可下拉重试） */
  private onLoadFail(message: string): void {
    ApiService.logError('ReimburseProgramListV2Page fail: ' + message);
    this.rows = [];
    this.loadState = ReimburseV2LoadStatus.ERROR;
    const tip: string = message === '' ? '加载失败，请稍后重试' : message;
    this.getUIContext().getPromptAction().showToast({ message: tip });
  }

  /** 源码 b 类 L73-L78：行点击 → /new_reimburse/receiptList {PROJECT_NUMBER: PROJECT_ID} */
  private openReceiptList(bean: ReimbursementV2Bean): void {
    const params: Record<string, string> = { 'PROJECT_NUMBER': bean.PROJECT_ID };
    router.pushUrl({ url: ReimburseV2Route.PAGE_RECEIPT_LIST, params: params })
      .catch((error: BusinessError) => {
        ApiService.logError('ReimburseProgramListV2Page open receipt fail: ' + error.message);
      });
  }

  /** 源码 d 类 L100-L105：查看项目详情 → /new_reimburse/detail {PROJECT_NUMBER: PROJECT_ID} */
  private openProjectDetail(bean: ReimbursementV2Bean): void {
    const params: Record<string, string> = { 'PROJECT_NUMBER': bean.PROJECT_ID };
    router.pushUrl({ url: ReimburseV2Route.PAGE_PROJECT_DETAIL, params: params })
      .catch((error: BusinessError) => {
        ApiService.logError('ReimburseProgramListV2Page open detail fail: ' + error.message);
      });
  }

  /** addKeyValue L62-L64：COLUMN_NAME 为空串直接跳过（不做 trim 后再判空） */
  private visibleParams(list: ReimburseV2ParamItem[]): ReimburseV2ParamItem[] {
    const visible: ReimburseV2ParamItem[] = [];
    for (const item of list) {
      if (item.COLUMN_NAME !== '') {
        visible.push(item);
      }
    }
    return visible;
  }

  build() {
    Column() {
      TitleBar({ title: '科研项目', showBack: true })

      Refresh({ refreshing: this.isRefreshing }) {
        this.listContent()
      }
      .width('100%')
      .layoutWeight(1)
      .onRefreshing(() => {
        // 源码 PullToRefreshLayout c 类 a()：下拉重新 O2()
        this.loadPrograms(true);
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F2F2F2')
  }

  /** common_refresh_lv_rl 内 MultiStateView：loading / content / empty / error */
  @Builder
  listContent() {
    if (this.loadState === ReimburseV2LoadStatus.LOADING) {
      Column() {
        LoadingView()
      }
      .width('100%')
      .height('100%')
    } else if (this.loadState === ReimburseV2LoadStatus.ERROR) {
      Column() {
        EmptyView({ tipText: '获取数据失败，请下拉重试' })
      }
      .width('100%')
      .height('100%')
    } else if (this.rows.length === 0) {
      Column() {
        EmptyView({ tipText: '暂无数据' })
      }
      .width('100%')
      .height('100%')
    } else {
      List() {
        ForEach(this.rows, (bean: ReimbursementV2Bean, index: number) => {
          ListItem() {
            this.programCard(bean)
          }
          .margin({ bottom: 12 })
        }, (bean: ReimbursementV2Bean, index: number) => bean.PROJECT_ID + '_' + String(index))
      }
      .width('100%')
      .height('100%')
      .padding({ top: 12 })
      .scrollBar(BarState.Off)
    }
  }

  /** mobile_campus_reimburse_item_program_v2.xml：块1 + 块2 + 查看项目详情 */
  @Builder
  programCard(bean: ReimbursementV2Bean) {
    Column() {
      this.programHeader(bean)
      Divider()
        .color($r('app.color.common_color_5'))
        .strokeWidth(0.5)
        .width('100%')
      this.programParams(bean.PARAM_LIST)
      Divider()
        .color($r('app.color.common_color_5'))
        .strokeWidth(0.5)
        .width('100%')
      Text('查看项目详情')
        .fontSize(16)
        .fontColor('#1B68B7')
        .width('100%')
        .height(44)
        .textAlign(TextAlign.Center)
        .onClick(() => {
          this.openProjectDetail(bean);
        })
    }
    .width('100%')
    .backgroundColor($r('app.color.white'))
    .onClick(() => {
      this.openReceiptList(bean);
    })
  }

  /** 块1：项目名称 16fp #1b68b7 / 部门编号 + 右箭头 / 项目编码，均 14fp 标签 common_color_3 */
  @Builder
  programHeader(bean: ReimbursementV2Bean) {
    Column() {
      Row() {
        Text('项目名称')
          .fontSize(14)
          .fontColor($r('app.color.common_color_3'))
        Text(bean.PROJECT_NAME)
          .fontSize(16)
          .fontColor('#1B68B7')
          .margin({ left: 12 })
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Row() {
        Text('部门编号')
          .fontSize(14)
          .fontColor($r('app.color.common_color_3'))
        Text(bean.DEPT_ID)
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
      .margin({ top: 17 })
      .alignItems(VerticalAlign.Center)

      Row() {
        Text('项目编码')
          .fontSize(14)
          .fontColor($r('app.color.common_color_3'))
        Text(bean.PROJECT_ID)
          .fontSize(14)
          .fontColor('#1B68B7')
          .margin({ left: 12 })
          .layoutWeight(1)
      }
      .width('100%')
      .margin({ top: 8 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 17, bottom: 18 })
    .alignItems(HorizontalAlign.Start)
  }

  /** 块2：PARAM_LIST 动态等宽列（item_content_item.xml：value 上、key 下，列间竖分隔线） */
  @Builder
  programParams(list: ReimburseV2ParamItem[]) {
    Row() {
      ForEach(this.visibleParams(list), (item: ReimburseV2ParamItem, index: number) => {
        Column() {
          Text(item.COLUMN_VALUE.trim())
            .fontSize(14)
            .fontColor('#1B68B7')
            .textAlign(TextAlign.Center)
          Text(item.COLUMN_NAME.trim())
            .fontSize(13)
            .fontColor($r('app.color.common_color_3'))
            .margin({ top: 8 })
            .textAlign(TextAlign.Center)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
        .border({
          width: { left: index > 0 ? 1 : 0 },
          color: $r('app.color.common_color_5')
        })
      }, (item: ReimburseV2ParamItem, index: number) => String(index) + '_' + item.COLUMN_NAME)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 17, bottom: 18 })
    .alignItems(VerticalAlign.Center)
  }
}
