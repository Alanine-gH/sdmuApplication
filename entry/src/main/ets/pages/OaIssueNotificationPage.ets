import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { EmptyView } from '../components/EmptyView';
import { LoadingView } from '../components/LoadingView';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { Notification, NotificationData } from '../model/OaIssueModel';

/**
 * 议题通知页 — 源码级翻译（IssueNotificationActivity.java 逐行 → ArkTS）：
 *
 * 【标题】T1：gVar.n("议题通知")；布局 mobile_campus_oa_issue_activity_notificaiton.xml：
 *   toolbar_normal + common_refresh_lv_rl（PullToRefreshLayout + ListView；setPullUpToLoadEnable(true) →
 *   下拉刷新 + 上拉加载更多）。
 * 【请求】Q2 → IssuePImpl.j(String.valueOf(q), AgooConstants.ACK_REMOVE_PACKAGE="10") → IssueModel.X0：
 *   POST runRule {rule:R_S017_B087, PageNum:页码, PageSize:"10"} → Notification{rows,total}。
 *   q 初值 1（字段 int q = 1）；首屏/下拉刷新（b.a：q=1; Q2()）/上拉加载（b.b：Q2()）。
 * 【成功】a.g：
 *   - q==1 → adapter.c(rows.get(0).data) 覆盖；否则 adapter.a(rows.get(0).data) addAll 追加；
 *   - notification.total >= q → q++（K2，源码以 total 与页码比较的分页推进，原样保留）；
 *   - adapter 空 → q2 空态，否则 v content；setRefreshing(false)、setLoading(false)。
 * 【失败】f（业务失败）→ q2 空态；e（网络层失败）且 q==1 → u2 错误态；本页无错误 toast。
 * 【行】view_notification.xml：白底 padH12 padT20 padB15.5；标题 SUBJECT 17fp #000；
 *   cbState 在通知布局 android:visibility="gone"（不渲染）；右侧箭头 check_g_m；
 *   HYDD(定位图标)/HYSJ(时间图标)/ZCY(people 图标，空则 gone) 13fp #999 mt12。
 * 【点击】c 类 onItemClick → /issue/detail {id: WF_ORUNID, isClick: false} → OaIssueDetailPage。
 */
@Entry
@Component
struct OaIssueNotificationPage {
  @State items: NotificationData[] = [];
  @State isLoading: boolean = true;
  @State failed: boolean = false;
  @State errMsg: string = '';
  @State refreshing: boolean = false;
  @State loadingMore: boolean = false;
  @State hasMore: boolean = false;
  @StorageProp('currentBreakpoint') currentBreakpoint: string = 'sm';
  /** 源码 q：页码（初值 1；成功后 total >= q 则自增） */
  private pageNum: number = 1;
  /** AgooConstants.ACK_REMOVE_PACKAGE 实值 */
  private readonly pageSize: string = '10';

  aboutToAppear(): void {
    this.loadFirstPage();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  /** 首屏：源码 f1 → Q2()（q=1） */
  private loadFirstPage(): void {
    this.pageNum = 1;
    this.isLoading = true;
    this.failed = false;
    this.items = [];
    this.requestPage(1);
  }

  /** 源码 b.a 下拉刷新：q = 1; Q2() */
  private onRefresh(): void {
    this.pageNum = 1;
    this.refreshing = true;
    this.requestPage(1);
  }

  /** 源码 b.b 上拉加载：Q2() 使用当前 q（已在成功后推进） */
  private onLoadMore(): void {
    if (this.isLoading || this.refreshing || this.loadingMore || this.failed || !this.hasMore) {
      return;
    }
    this.loadingMore = true;
    this.requestPage(this.pageNum);
  }

  /** Q2 → IssuePImpl.j → IssueModel.X0；requestedPage 即源码 g() 时读到的 q */
  private requestPage(requestedPage: number): void {
    ApiService.getOaIssueNotifications(String(requestedPage), this.pageSize)
      .then((response: ApiResponse<Notification>) => {
        if (response.code === 1000) {
          // 登录失效统一处理已在网络层触发（HttpClient.bizRequest 拦截：清会话+toast+跳登录）
          this.stopLoading();
          return;
        }
        if (response.code === 0) {
          this.applyPage(requestedPage, response.data);
          return;
        }
        ApiService.logError('OaIssueNotificationPage request fail code=' + response.code +
          ' msg=' + response.message);
        this.handleFailure(requestedPage, response.message);
      })
      .catch((error: BusinessError) => {
        ApiService.logError('OaIssueNotificationPage request error: ' + error.message);
        this.handleFailure(requestedPage, '');
      });
  }

  /** 源码 a.g：q==1 覆盖 / 否则追加；total >= q 则 q++；空列表走空态 */
  private applyPage(requestedPage: number, data: Notification): void {
    let pageData: NotificationData[] = [];
    if (data.rows.length > 0) {
      // 源码 rows.get(0).data；rows 为空时源码会抛异常走错误回调，此处按空页降级不崩溃
      pageData = data.rows[0].data;
    }
    if (requestedPage === 1) {
      this.items = pageData;
    } else if (pageData.length > 0) {
      this.items = this.items.concat(pageData);
    }
    // 源码 K2：if (notification.total >= this.q) this.q++，原样保留 total 与页码比较
    if (data.total >= requestedPage) {
      this.pageNum = requestedPage + 1;
      this.hasMore = true;
    } else {
      this.hasMore = false;
    }
    this.failed = false;
    this.stopLoading();
  }

  /** 源码 a.f（业务失败）→ q2 空态；a.e（网络层失败）且 q==1 → u2 错误态 */
  private handleFailure(requestedPage: number, message: string): void {
    if (requestedPage === 1) {
      this.items = [];
      this.failed = true;
      this.errMsg = message === '' ? '加载失败，点击重试' : message;
      this.hasMore = false;
      this.stopLoading();
      return;
    }
    this.loadingMore = false;
    this.toast(message === '' ? '加载失败' : message);
  }

  private stopLoading(): void {
    this.isLoading = false;
    this.refreshing = false;
    this.loadingMore = false;
  }

  /** 源码 c 类 onItemClick：{id: WF_ORUNID, isClick: false} → IssueDetailActivity */
  private openDetail(item: NotificationData): void {
    router.pushUrl({
      url: 'pages/OaIssueDetailPage',
      params: { 'id': item.WF_ORUNID, 'isClick': false }
    });
  }

  build() {
    Column() {
      TitleBar({ title: '议题通知', showBack: true })
      Refresh({ refreshing: this.refreshing }) {
        if (this.isLoading) {
          Column() {
            LoadingView()
          }
          .width('100%')
          .height('100%')
        } else if (this.failed) {
          Column() {
            EmptyView({ tipText: this.errMsg })
          }
          .width('100%')
          .height('100%')
          .onClick(() => {
            this.loadFirstPage();
          })
        } else if (this.items.length === 0) {
          Column() {
            EmptyView({ tipText: '暂无数据' })
          }
          .width('100%')
          .height('100%')
          .onClick(() => {
            this.loadFirstPage();
          })
        } else {
          List() {
            ForEach(this.items, (item: NotificationData, idx: number) => {
              ListItem() {
                this.notificationItem(item)
              }
            }, (item: NotificationData, idx: number) => idx.toString() + '_' + item.WF_ORUNID + '_' +
              item.SUBJECT + '_' + item.HYDD + '_' + item.HYSJ + '_' + item.ZCY)
            if (this.loadingMore) {
              ListItem() {
                Row() {
                  Text('加载中...')
                    .fontSize(13)
                    .fontColor('#999999')
                }
                .width('100%')
                .height(36)
                .justifyContent(FlexAlign.Center)
              }
            }
          }
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.white'))
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .onReachEnd(() => {
            this.onLoadMore();
          })
        }
      }
      .width('100%')
      .layoutWeight(1)
      .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
      .alignSelf(ItemAlign.Center)
      .onRefreshing(() => {
        this.onRefresh();
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.white'))
  }

  /** mobile_campus_oa_issue_view_notification.xml：cbState 为 gone，不渲染 */
  @Builder
  notificationItem(item: NotificationData) {
    Column() {
      Column() {
        Row() {
          Text(item.SUBJECT)
            .fontSize(17)
            .fontColor('#000000')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          Blank()
          Image($r('app.media.mobile_campus_oa_issue_check_g_m'))
            .width(16)
            .height(16)
            .flexShrink(0)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        this.infoLine($r('app.media.mobile_campus_oa_issue_location'), item.HYDD)
        this.infoLine($r('app.media.mobile_campus_oa_issue_time'), item.HYSJ)
        if (item.ZCY !== '') {
          this.infoLine($r('app.media.mobile_campus_oa_issue_people'), item.ZCY)
        }
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 20, bottom: 15.5 })

      Divider()
        .color('#E7E7E7')
        .strokeWidth(0.5)
        .width('100%')
        .margin({ top: 12 })
    }
    .width('100%')
    .backgroundColor($r('app.color.white'))
    .hoverEffect(HoverEffect.Highlight)
    .onClick(() => {
      this.openDetail(item);
    })
  }

  @Builder
  infoLine(icon: Resource, text: string) {
    Row() {
      Image(icon)
        .width(13)
        .height(13)
        .margin({ right: 8 })
        .flexShrink(0)
      Text(text)
        .fontSize(13)
        .fontColor('#999999')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .margin({ top: 12 })
    .alignItems(VerticalAlign.Center)
  }
}
