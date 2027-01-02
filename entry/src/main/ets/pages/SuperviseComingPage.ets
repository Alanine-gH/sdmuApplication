import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { SuperviseListenDetail } from '../model/SuperviseModel';
import { TitleBar } from '../components/TitleBar';
import { EmptyView } from '../components/EmptyView';
import { LoadingView } from '../components/LoadingView';

/**
 * 待督导 — 1:1 复刻 mobile_campus_supervise_activity_supervise_coming.xml
 * LectureDetailView + LectureNotifyView（buttonType=delete：删除听课，红描边按钮）
 * 底部固定"听课评价"按钮（#1B68B7 白字）跳转评课表单
 *
 * 【数据】X0 detailsListen{xlh} → DetailsListen（字段集合决定性证据：本页可见的
 *   听课时间 LISTENTIME / 日程提醒 REMIND·REMINDTIME 只存在于 DetailsListen，
 *   DetailsCourse 无这些字段，故数据源必为 detailsListen）；
 *   课程七字段填法与同构 SuperviseFinishedPage detailCard 1:1（KCMC/SKLSXM/SKLS/
 *   BMMC/QSJSZ/"周"+XQJ+" "+DJJ/SKDD）。
 * 【删除】红描边"删除听课"→ V0 deleteListen{xlh}（APK OngoingActivity 源码已不可考，
 *   按钮语义与 FinishedPage 同名按钮一致，复用同端点与成功处理 data=="true"→"删除成功"）。
 * 【回传】删除成功 → AppStorage 'supervise_finished_deleted' → MinePage onPageShow 重拉。
 * 【探针】probe_p_c_placeholder.py：detailsListen/deleteListen 假 xlh code=0001/0 data=false
 *   （端点存活）；测试账号无真实督导记录 → 真实空态。
 */
@Entry
@Component
struct SuperviseComingPage {
  /** [W21 supervise] 路由参数 xlh（MineListenFragment.b：bundle{xlh=NotListening.XLH}） */
  private xlh: string = '';
  @State detail: SuperviseListenDetail | null = null;
  @State isLoading: boolean = true;
  @State showError: boolean = false;
  /** 源码 REMIND：0=不提醒 / 1=指定时间提醒（SuperviseAddPage notifyType 同语义）；
   *  APK OngoingActivity 源码不可考，提醒切换仅本地视图状态，未擅自调用写端点 */
  @State remindOn: boolean = false;

  aboutToAppear(): void {
    const params: object | undefined = router.getParams() as object | undefined;
    if (params !== undefined && params !== null) {
      const rec: Record<string, Object> = params as Record<string, Object>;
      const xlhV: Object = rec['xlh'];
      if (typeof xlhV === 'string') {
        this.xlh = xlhV as string;
      }
    }
    this.loadDetail();
  }

  /** 源码 OngoingActivity 数据回调：X0 detailsListen{xlh} → DetailsListen */
  private loadDetail(): void {
    this.isLoading = true;
    this.showError = false;
    ApiService.getSuperviseListenDetail(this.xlh)
      .then((response: ApiResponse<SuperviseListenDetail>) => {
        this.isLoading = false;
        if (response.code !== 0 || response.data.KCMC === '') {
          this.showError = true;
          return;
        }
        this.detail = response.data;
        this.remindOn = response.data.REMIND === '1';
      })
      .catch((error: BusinessError) => {
        this.isLoading = false;
        this.showError = true;
        ApiService.logError('SuperviseComingPage detail fail: ' + error.message);
      });
  }

  /** 源码红描边"删除听课"→ V0 deleteListen{xlh}（同 SuperviseFinishedPage.remove 成功处理） */
  private deleteListen(): void {
    if (this.detail === null) { return; }
    ApiService.deleteSuperviseListen(this.detail.XLH)
      .then((response: ApiResponse<string>) => {
        if (response.code === 0 && response.data === 'true') {
          this.getUIContext().getPromptAction().showToast({ message: '删除成功' });
          AppStorage.setOrCreate<string>('supervise_listen_deleted', '1');
          router.back();
        } else {
          this.getUIContext().getPromptAction().showToast({
            message: response.message === '' ? '删除失败' : response.message
          });
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('SuperviseComingPage delete fail: ' + error.message);
        this.getUIContext().getPromptAction().showToast({ message: '删除失败' });
      });
  }

  private goEvaluate(): void {
    if (this.detail === null) { return; }
    // 源码 SuperviseLectureOngoingActivity h2(L0, bundle{xlh}, 120)：评课表单必需 xlh
    router.pushUrl({ url: 'pages/SuperviseEvaluatePage',
      params: { 'xlh': this.detail.XLH } as Record<string, string> });
  }

  build() {
    Column() {
      TitleBar({ title: '待督导', showBack: true })

      if (this.isLoading) {
        Column() { LoadingView() }
          .width('100%')
          .layoutWeight(1)
      } else if (this.showError || this.detail === null) {
        Column() { EmptyView({ tipText: '暂无听课详情' }) }
          .width('100%')
          .layoutWeight(1)
      } else {
        this.contentScroll(this.detail as SuperviseListenDetail)
      }

      // 底部固定按钮：听课评价（#1B68B7 白字 16fp，padding V10）
      Text('听课评价')
        .fontSize(16)
        .fontColor(Color.White)
        .textAlign(TextAlign.Center)
        .width('100%')
        .padding({ top: 10, bottom: 10 })
        .backgroundColor($r('app.color.mobile_campus_primary_color_default'))
        .onClick(() => {
          this.goEvaluate();
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.common_color_6'))
  }

  /** 课程信息卡 + 听课提醒卡（LectureDetailView / LectureNotifyView，字段 1:1 DetailsListen） */
  @Builder
  contentScroll(d: SuperviseListenDetail) {
    Scroll() {
      Column() {
        this.courseCard(d)
        this.notifyCard(d)
      }
      .width('100%')
    }
    .layoutWeight(1)
    .width('100%')
    .scrollBar(BarState.Off)
  }

  /** 课程信息卡（LectureDetailView 七字段，填法同 SuperviseFinishedPage.detailCard） */
  @Builder
  courseCard(d: SuperviseListenDetail) {
    Column() {
      Text(d.KCMC)
        .fontSize(16)
        .fontColor($r('app.color.mobile_campus_primary_color_default'))
        .margin({ bottom: 22 })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Row() {
        Row() {
          Text('任课教师')
            .fontSize(14)
            .fontColor($r('app.color.common_color_3'))
          Text(d.SKLSXM)
            .fontSize(14)
            .fontColor($r('app.color.common_color_1'))
        }
        .layoutWeight(1)

        Row() {
          Text('工号')
            .fontSize(14)
            .fontColor($r('app.color.common_color_3'))
          Text(d.SKLS)
            .fontSize(14)
            .fontColor($r('app.color.common_color_1'))
        }
        .layoutWeight(1)
      }
      .width('100%')

      this.detailRow('开课院系', d.BMMC, 12)

      Divider()
        .color($r('app.color.common_color_5'))
        .strokeWidth(0.5)
        .width('100%')
        .margin({ top: 17, bottom: 17 })

      this.detailRow('开课周数', d.QSJSZ)
      this.detailRow('上课节数', '周' + d.XQJ + ' ' + d.DJJ, 12)
      this.detailRow('上课地点', d.SKDD, 12)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 20, bottom: 20 })
    .backgroundColor($r('app.color.white'))
  }

  @Builder
  detailRow(label: string, value: string, top: number = 0) {
    Row() {
      Text(label)
        .fontSize(14)
        .fontColor($r('app.color.common_color_3'))
      Text(value)
        .fontSize(14)
        .fontColor($r('app.color.common_color_1'))
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .margin({ top: top })
    .alignItems(VerticalAlign.Center)
  }

  /** 听课提醒卡（LectureNotifyView，buttonType=delete）：听课时间 + 日程提醒 + 删除听课 */
  @Builder
  notifyCard(d: SuperviseListenDetail) {
    Column() {
      Column() {
        Row() {
          Image($r('app.media.mobile_campus_supervise_time'))
            .width(14)
            .height(14)
            .margin({ right: 8 })
          Text('听课时间')
            .fontSize(14)
            .fontColor($r('app.color.common_color_1'))
            .margin({ right: 21 })
          Text(d.LISTENTIME)
            .fontSize(14)
            .fontColor($r('app.color.common_color_1'))
            .layoutWeight(1)
          Image($r('app.media.mobile_campus_supervise_arrow'))
            .width(12)
            .height(12)
        }
        .width('100%')
        .height(48)
        .alignItems(VerticalAlign.Center)

        Divider()
          .color($r('app.color.common_color_5'))
          .strokeWidth(0.5)
          .width('100%')

        this.remindRow()

        // 删除听课：delete_button_bg 红描边 radius 4，字色 #E60012 → V0 deleteListen
        Column() {
          Text('删除听课')
            .fontSize(14)
            .fontColor($r('app.color.mobile_campus_supervise_edit_textcolor'))
            .textAlign(TextAlign.Center)
            .width('100%')
            .padding({ top: 10, bottom: 10 })
            .borderRadius(4)
            .border({ width: 0.5, color: $r('app.color.mobile_campus_supervise_edit_textcolor') })
            .onClick(() => {
              this.deleteListen();
            })
        }
        .width('100%')
        .padding({ left: 9, right: 9, top: 30 })
      }
      .width('100%')
      .padding({ left: 12, right: 12, bottom: 18 })
      .borderRadius(6)
      .backgroundColor($r('app.color.white'))
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 20 })
  }

  /** 日程提醒行：不提醒 / 指定时间提醒（REMIND 语义，本地视图状态） */
  @Builder
  remindRow() {
    Row() {
      Image($r('app.media.mobile_campus_supervise_notice'))
        .width(14)
        .height(14)
        .margin({ right: 8 })
      Text('日程提醒')
        .fontSize(14)
        .fontColor($r('app.color.common_color_1'))
        .margin({ right: 21 })

      Column() {
        Row() {
          Image(this.remindOn ? $r('app.media.mobile_campus_supervise_choosed') : $r('app.media.mobile_campus_supervise_choose'))
            .width(16)
            .height(16)
            .margin({ right: 8 })
          Text('不提醒')
            .fontSize(14)
            .fontColor(!this.remindOn ? $r('app.color.common_color_1') : $r('app.color.common_color_35'))
        }
        .margin({ top: 12.5 })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.remindOn = false;
        })

        Row() {
          Image(this.remindOn ? $r('app.media.mobile_campus_supervise_choosed') : $r('app.media.mobile_campus_supervise_choose'))
            .width(16)
            .height(16)
            .margin({ right: 8 })
          Text('指定时间提醒')
            .fontSize(14)
            .fontColor(this.remindOn ? $r('app.color.common_color_1') : $r('app.color.common_color_35'))
        }
        .margin({ top: 16 })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.remindOn = true;
        })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ bottom: 4 })
    .alignItems(VerticalAlign.Top)
  }
}
