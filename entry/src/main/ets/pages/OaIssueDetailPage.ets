import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { EmptyView } from '../components/EmptyView';
import { LoadingView } from '../components/LoadingView';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { IssueDetail, IssueDetailRow } from '../model/OaIssueModel';

/**
 * 议题会议（议题详情）页 — 源码级翻译（IssueDetailActivity.java + IssueDetailFragment.java +
 * widget/IssueDetailView、IssueListDialog、adapter 布局逐行 → ArkTS）：
 *
 * 【路由入参】y()：intent.getStringExtra("id")、getBooleanExtra("isClick", false)。
 * 【标题】T1 gVar.n("议题会议")；activity_detail.xml：bg #f2f2f2；toolbar + MultiStateView(content) +
 *   StickyNavLayout（IssueDetailView 头部 + indicator"议题汇总单"13fp #999 h36 padL12 +
 *   ViewPager=Fragment 汇总单列表）。
 * 【请求】S2 → IssuePImpl.h(id) → IssueModel.V0：POST runRule {rule:R_S017_B074, wf_orunid=id}
 *   → IssueDetail；g(issueDetail==null) → q2 空态；成功：v=detail；T2(detail)；p/q setEnabled(true)；
 *   v(content)；失败 f → m(message) toast + q2。刷新 c.a → S2 + O0（停止刷新）。
 * 【头部 IssueDetailView.setData】SUBJECT 18.5fp #333 高 60 padH12 单行省略；下划线 0.5vp；
 *   pad12 六行 14fp（标签 #666，值 #333，mt8）：会议地点=HYDD、会议时间=HYSJ、审议截止=tvAbort
 *   （setData 未赋值，恒空）、议题类型=YTLX_SHOW、出席人员=CXRY、备        注=BZ；
 *   tvAdd"新增议题"（16fp #3267b1 高 40）XML gone。
 * 【汇总单行 view_detail_item.xml】白底 padH12 padV15；YTMC 17fp #333 高 60 单行省略 + 删除钮
 *   （12fp #e60012 + clean 图标 8vp，"删除"XML gone）；mt17 五/六行 14fp 标签 #666 值 #333 ml12：
 *   提出部门=TCBM、所需时间=SXSJ、汇报人     =LXRY_SHOW、排队类型=tvType（#3267b1 + 右箭头
 *   check_g_m；JZQK→标签 0=上会排队中 1=上会结束 2=上会请准备 3=上会汇报中，未知默认上会排队中；
 *   isClick=true 时才绑定点击 → IssueListDialog）、排序号：=PXH。
 * 【IssueListDialog】下拉状态列表（view_list_dialog + view_list：56vp 行白底 18fp #3a92ed 居中，
 *   序：上会排队中/上会请准备/上会汇报中/上会结束）；点击 i=0→JZQK"0"、1→"2"、2→"3"、3→"1"，
 *   先改行 JZQK 再 N0(WF_ORUNID, JZQK) → IssuePImpl.k → IssueModel.Y0 R_S017_B080 {docunid,status}；
 *   成功 → notifyDataSetChanged；失败 → toast message（源码失败不 notify，界面保持原标签，HAP 等价不回写）。
 * 【删除】E0(WF_ORUNID, i) → IssuePImpl.g → IssueModel.U0 R_S017_B081 {docunid:WF_ORUNID} → String；
 *   成功 → rows.remove(i) + notify；失败 → toast message。
 * 【底部操作栏】cbPreview(填报开关，文案 开启/关闭填报，REPORT_STATUS 0→false"开启填报" 1→true"关闭填报"；
 *   点击按翻转后的 isChecked 分支：true→text"关闭填报"+报"0"，false→text"开启填报"+报"1" →
 *   U2 → IssuePImpl.s → IssueModel.b1 R_S017_B077 {orunid:detail.WF_ORUNID, report_status}；
 *   成功无操作，失败 toast + setChecked(!isChecked) 仅回滚勾选、文案保持)；
 *   cbUpdate(显示开关，文案 开启/关闭显示，STATUS 0→false 1→true；点击 true→"关闭显示"+报"0"，
 *   false→"开启显示"+报"1" → V2("",status) → IssuePImpl.t → IssueModel.c1 R_S017_B078 {docunid,status}，
 *   docunid 源码传空串原样保真；失败同款回滚勾选)；cbPush"推送日程" → a.l1 /issue/push（OaIssuePushPage），
 *   仅 detail!=null 时可点；✅ enabled 初值 false，详情成功后才 setEnabled(true)。
 * 【新增议题】tvAdd → e 类：{processid: WF_ORUNID, title:"议题申报"} → a.i1 /issue/apply（OaIssueApplyPage）。
 * 【XML gone 保真】activity_detail.xml 的 layoutBottom(含三键)、view_detail.xml 的 tvAdd、
 *   view_detail_item.xml 的 tvDelete 均 android:visibility="gone"，且全量反编译源码无任何
 *   setVisibility(VISIBLE) 调用 → 运行时恒不显示；SHOW_XML_GONE_CONTROLS=false 保真不渲染，
 *   其处理器与数据层接口均已落盘（置 true 可恢复显示）。
 */
const QUEUE_LABELS: string[] = ['上会排队中', '上会请准备', '上会汇报中', '上会结束'];
/** XML gone 控件保真开关：false = 与源码运行时一致不显示；true = 渲染已绑定的隐藏控件 */
const SHOW_XML_GONE_CONTROLS: boolean = false;

@Entry
@Component
struct OaIssueDetailPage {
  @State issueId: string = '';
  @State isClick: boolean = false;
  @State detail: IssueDetail | null = null;
  @State rows: IssueDetailRow[] = [];
  @State isLoading: boolean = true;
  @State failed: boolean = false;
  @State errMsg: string = '';
  @State refreshing: boolean = false;
  @State reportChecked: boolean = false;
  @State displayChecked: boolean = false;
  @State reportText: string = '开启填报';
  @State displayText: string = '开启填报';
  @State statusDialogVisible: boolean = false;
  @State dialogRowIndex: number = -1;
  @StorageProp('currentBreakpoint') currentBreakpoint: string = 'sm';

  aboutToAppear(): void {
    // 源码 IssueDetailActivity.y()：getStringExtra("id") / getBooleanExtra("isClick", false)
    const params: Record<string, Object> | undefined = router.getParams() as Record<string, Object> | undefined;
    if (params !== undefined && params !== null) {
      const idVal: Object = params['id'];
      if (typeof idVal === 'string') {
        this.issueId = idVal as string;
      }
      const clickVal: Object = params['isClick'];
      if (typeof clickVal === 'boolean') {
        this.isClick = clickVal as boolean;
      }
    }
    this.loadDetail(false);
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  private stopLoading(): void {
    this.isLoading = false;
    this.refreshing = false;
  }

  /** 源码 S2（f1 首载 / Fragment.c.a 下拉刷新）：n(new a(IssueDetail.class)).h(x) → V0 wf_orunid=id */
  private loadDetail(fromRefresh: boolean): void {
    if (!fromRefresh) {
      this.isLoading = true;
    }
    this.failed = false;
    ApiService.getOaIssueDetail(this.issueId)
      .then((response: ApiResponse<IssueDetail>) => {
        if (response.code === 1000) {
          // 登录失效统一处理已在网络层触发（HttpClient.bizRequest 拦截：清会话+toast+跳登录）
          this.stopLoading();
          return;
        }
        if (response.code === 0 && this.hasDetail(response.data)) {
          this.applyDetail(response.data);
          return;
        }
        ApiService.logError('OaIssueDetailPage load fail code=' + response.code + ' msg=' + response.message);
        this.handleLoadFail(response.message);
      })
      .catch((error: BusinessError) => {
        ApiService.logError('OaIssueDetailPage load error: ' + error.message);
        this.handleLoadFail('');
      });
  }

  /** 有效详情判定（源码 issueDetail==null 或 data 缺失导致 f.rows NPE → q2 空态） */
  private hasDetail(data: IssueDetail): boolean {
    return data.WF_ORUNID !== '' || data.SUBJECT !== '' || data.data.rows.length > 0;
  }

  /** 源码 T2(issueDetail)：头部 setData + 汇总单 rows + 填报/显示开关初态（REPORT_STATUS 非空门控） */
  private applyDetail(data: IssueDetail): void {
    this.detail = data;
    this.rows = data.data.rows;
    if (data.REPORT_STATUS !== '') {
      if (data.REPORT_STATUS === '0') {
        this.reportText = '开启填报';
        this.reportChecked = false;
      } else if (data.REPORT_STATUS === '1') {
        this.reportText = '关闭填报';
        this.reportChecked = true;
      }
      // 源码 T2：STATUS 分支位于 if (TextUtils.isEmpty(REPORT_STATUS)) return; 之后 → 受 REPORT_STATUS 非空门控
      if (data.STATUS === '0') {
        this.displayText = '开启显示';
        this.displayChecked = false;
      } else if (data.STATUS === '1') {
        this.displayText = '关闭显示';
        this.displayChecked = true;
      }
    }
    this.failed = false;
    this.stopLoading();
  }

  private handleLoadFail(message: string): void {
    this.detail = null;
    this.rows = [];
    this.failed = true;
    this.errMsg = message === '' ? '加载失败，点击重试' : message;
    this.stopLoading();
  }

  /** 源码 Fragment.c.a 下拉刷新：S2() 重拉详情 */
  private onRefresh(): void {
    this.refreshing = true;
    this.loadDetail(true);
  }

  /** 源码 JZQK → tvType 文本（Fragment.f.getView 的 h 列表索引映射） */
  private queueLabel(jzqk: string): string {
    if (jzqk === '0') {
      return QUEUE_LABELS[0];
    }
    if (jzqk === '1') {
      return QUEUE_LABELS[3];
    }
    if (jzqk === '2') {
      return QUEUE_LABELS[1];
    }
    if (jzqk === '3') {
      return QUEUE_LABELS[2];
    }
    return QUEUE_LABELS[0];
  }

  /** 源码 IssueListDialog 点击下标 → JZQK（i=0→"0"、1→"2"、2→"3"、3→"1"） */
  private jzqkOfPick(pickIdx: number, current: string): string {
    if (pickIdx === 0) {
      return '0';
    }
    if (pickIdx === 1) {
      return '2';
    }
    if (pickIdx === 2) {
      return '3';
    }
    if (pickIdx === 3) {
      return '1';
    }
    return current;
  }

  /** 源码 Fragment.e.a：isClick 时才绑定的 tvType 点击 → new IssueListDialog + show */
  private openStatusDialog(idx: number): void {
    if (!this.isClick || idx < 0 || idx >= this.rows.length) {
      return;
    }
    this.dialogRowIndex = idx;
    this.statusDialogVisible = true;
  }

  /** 源码 IssueListDialog item click：设 JZQK → N0(WF_ORUNID, JZQK) → k → Y0 R_S017_B080 {docunid,status} */
  private onDialogSelect(pickIdx: number): void {
    const rowIdx: number = this.dialogRowIndex;
    this.statusDialogVisible = false;
    if (rowIdx < 0 || rowIdx >= this.rows.length) {
      return;
    }
    const target: IssueDetailRow = this.rows[rowIdx];
    const nextJzqk: string = this.jzqkOfPick(pickIdx, target.JZQK);
    ApiService.updateOaIssueQueueState(target.WF_ORUNID, nextJzqk)
      .then((response: ApiResponse<string>) => {
        if (response.code === 1000) {
          return;
        }
        if (response.code === 0) {
          // 源码 a.g 成功回调：f12111d.notifyDataSetChanged()（显示已选的 JZQK）
          this.setRowJzqk(rowIdx, nextJzqk);
        } else {
          // 源码 a.f 失败回调：f0.b(context, str2) toast；不 notify → 界面保持原标签，HAP 不回写即等价
          this.toast(response.message === '' ? '操作失败' : response.message);
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('OaIssueDetailPage queue update fail: ' + error.message);
        this.toast('操作失败');
      });
  }

  private copyRow(src: IssueDetailRow): IssueDetailRow {
    const item: IssueDetailRow = new IssueDetailRow();
    item.JZQK = src.JZQK;
    item.LXRY_SHOW = src.LXRY_SHOW;
    item.PXH = src.PXH;
    item.SXSJ = src.SXSJ;
    item.TCBM = src.TCBM;
    item.WF_ORUNID = src.WF_ORUNID;
    item.YTMC = src.YTMC;
    item.ZT = src.ZT;
    return item;
  }

  /** 源码 notifyDataSetChanged：替换指定行 JZQK（ArkTS 需换引用触发刷新） */
  private setRowJzqk(idx: number, jzqk: string): void {
    const next: IssueDetailRow[] = [];
    for (let i = 0; i < this.rows.length; i++) {
      if (i === idx) {
        const copied: IssueDetailRow = this.copyRow(this.rows[i]);
        copied.JZQK = jzqk;
        next.push(copied);
      } else {
        next.push(this.rows[i]);
      }
    }
    this.rows = next;
  }

  /** 源码 E0 → IssuePImpl.g → IssueModel.U0 R_S017_B081 {docunid}；b.g 成功 → rows.remove(index) */
  private onDeleteRow(idx: number): void {
    if (idx < 0 || idx >= this.rows.length) {
      return;
    }
    const target: IssueDetailRow = this.rows[idx];
    ApiService.deleteOaIssueItem(target.WF_ORUNID)
      .then((response: ApiResponse<string>) => {
        if (response.code === 1000) {
          return;
        }
        if (response.code === 0) {
          this.rows = this.rows.slice(0, idx).concat(this.rows.slice(idx + 1));
        } else {
          this.toast(response.message === '' ? '删除失败' : response.message);
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('OaIssueDetailPage delete fail: ' + error.message);
        this.toast('删除失败');
      });
  }

  /** 源码 b 类 cbPreview onClick：Android CheckBox 先自动翻转 checked，再按 isChecked() 分支 */
  private onReportClick(): void {
    if (this.detail === null) {
      return;
    }
    const nextChecked: boolean = !this.reportChecked;
    let status: string = '1';
    if (nextChecked) {
      this.reportText = '关闭填报';
      status = '0';
    } else {
      this.reportText = '开启填报';
      status = '1';
    }
    this.reportChecked = nextChecked;
    ApiService.updateOaIssueReportStatus(this.detail.WF_ORUNID, status)
      .then((response: ApiResponse<string>) => {
        if (response.code === 1000) {
          return;
        }
        if (response.code !== 0) {
          this.toast(response.message === '' ? '操作失败' : response.message);
          // 源码 f 类失败回调：checkBox.setChecked(!checkBox.isChecked())，仅回滚勾选、文案保持
          this.reportChecked = !this.reportChecked;
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('OaIssueDetailPage report switch fail: ' + error.message);
        this.reportChecked = !this.reportChecked;
        this.toast('操作失败');
      });
  }

  /** 源码 c 类 cbUpdate onClick：V2("", status, q) → IssueModel.c1 R_S017_B078（docunid 空串原样） */
  private onDisplayClick(): void {
    if (this.detail === null) {
      return;
    }
    const nextChecked: boolean = !this.displayChecked;
    let status: string = '1';
    if (nextChecked) {
      this.displayText = '关闭显示';
      status = '0';
    } else {
      this.displayText = '开启显示';
      status = '1';
    }
    this.displayChecked = nextChecked;
    ApiService.updateOaIssueDisplayStatus('', status)
      .then((response: ApiResponse<string>) => {
        if (response.code === 1000) {
          return;
        }
        if (response.code !== 0) {
          this.toast(response.message === '' ? '操作失败' : response.message);
          this.displayChecked = !this.displayChecked;
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('OaIssueDetailPage display switch fail: ' + error.message);
        this.displayChecked = !this.displayChecked;
        this.toast('操作失败');
      });
  }

  /** 源码 d 类 cbPush onClick：v != null → a.l1 /issue/push（OaIssuePushPage，无入参） */
  private gotoPush(): void {
    if (this.detail === null) {
      return;
    }
    router.pushUrl({ url: 'pages/OaIssuePushPage' });
  }

  /** 源码 e 类 tvAdd onClick：{processid: v.WF_ORUNID, title:"议题申报"} → a.i1 /issue/apply（request 5347） */
  private gotoApply(): void {
    if (this.detail === null) {
      return;
    }
    router.pushUrl({
      url: 'pages/OaIssueApplyPage',
      params: { 'processid': this.detail.WF_ORUNID, 'title': '议题申报' }
    });
  }

  build() {
    Stack() {
      Column() {
        TitleBar({ title: '议题会议', showBack: true })
        if (this.isLoading) {
          Column() {
            LoadingView()
          }
          .width('100%')
          .layoutWeight(1)
        } else if (this.failed || this.detail === null) {
          Column() {
            EmptyView({ tipText: this.errMsg === '' ? '暂无数据' : this.errMsg })
          }
          .width('100%')
          .layoutWeight(1)
          .onClick(() => {
            this.loadDetail(false);
          })
        } else {
          Refresh({ refreshing: this.refreshing }) {
            List() {
              ListItem() {
                this.detailHeader()
              }
              ListItem() {
                this.sectionIndicator()
              }
              ForEach(this.rows, (row: IssueDetailRow, idx: number) => {
                ListItem() {
                  this.summaryItem(row, idx)
                }
              }, (row: IssueDetailRow, idx: number) => idx.toString() + '_' + row.WF_ORUNID + '_' + row.JZQK)
            }
            .width('100%')
            .height('100%')
            .backgroundColor($r('app.color.white'))
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
          }
          .width('100%')
          .layoutWeight(1)
          .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
          .alignSelf(ItemAlign.Center)
          .onRefreshing(() => {
            this.onRefresh();
          })

          if (SHOW_XML_GONE_CONTROLS) {
            this.bottomBar()
          }
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F2F2F2')

      if (this.statusDialogVisible) {
        this.statusDialogOverlay()
      }
    }
    .width('100%')
    .height('100%')
  }

  /** mobile_campus_oa_issue_view_detail.xml：IssueDetailView.setData 六字段 + tvAbort 恒空 */
  @Builder
  detailHeader() {
    if (this.detail !== null) {
      Column() {
        Row() {
          Text(this.detail.SUBJECT)
            .fontSize(18.5)
            .fontColor('#333333')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .height(60)
        .padding({ left: 12, right: 12 })
        .alignItems(VerticalAlign.Center)

        Divider()
          .color('#E7E7E7')
          .strokeWidth(0.5)

        Column() {
          this.detailRow('会议地点  ', this.detail.HYDD, 0)
          this.detailRow('会议时间  ', this.detail.HYSJ, 8)
          this.detailRow('审议截止  ', '', 8)
          this.detailRow('议题类型  ', this.detail.YTLX_SHOW, 8)
          this.detailRow('出席人员  ', this.detail.CXRY, 8)
          this.detailRow('备        注  ', this.detail.BZ, 8)
        }
        .width('100%')
        .padding(12)

        Divider()
          .color('#E7E7E7')
          .strokeWidth(0.5)

        // 源码 tvAdd：XML gone 且无 setVisibility(VISIBLE)，默认保真不渲染
        if (SHOW_XML_GONE_CONTROLS) {
          Row() {
            Text('新增议题')
              .fontSize(16)
              .fontColor('#3267B1')
          }
          .width('100%')
          .height(40)
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            this.gotoApply();
          })
        }
      }
      .width('100%')
      .backgroundColor($r('app.color.white'))
    }
  }

  /** IssueDetailView 字段行：标签 14fp #666，值 14fp #333 maxLines1 省略 */
  @Builder
  detailRow(label: string, value: string, top: number) {
    Row() {
      Text(label)
        .fontSize(14)
        .fontColor('#666666')
        .maxLines(1)
        .flexShrink(0)
      Text(value)
        .fontSize(14)
        .fontColor('#333333')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .margin({ top: top })
    .alignItems(VerticalAlign.Center)
  }

  /** id_stickynavlayout_indicator："议题汇总单" 13fp #999999，高 36vp padL12 白底 */
  @Builder
  sectionIndicator() {
    Row() {
      Text('议题汇总单')
        .fontSize(13)
        .fontColor('#999999')
        .maxLines(1)
    }
    .width('100%')
    .height(36)
    .padding({ left: 12 })
    .backgroundColor($r('app.color.white'))
    .alignItems(VerticalAlign.Center)
  }

  /** mobile_campus_oa_issue_view_detail_item.xml：Fragment.f.getView 逐字段 */
  @Builder
  summaryItem(row: IssueDetailRow, idx: number) {
    Column() {
      Row() {
        Text(row.YTMC)
          .fontSize(17)
          .fontColor('#333333')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        // 源码 tvDelete：XML gone 且无 setVisibility(VISIBLE)，默认保真不渲染
        if (SHOW_XML_GONE_CONTROLS) {
          Row() {
            Image($r('app.media.mobile_campus_oa_issue_clean'))
              .width(12)
              .height(12)
              .margin({ right: 8 })
            Text('删除')
              .fontSize(12)
              .fontColor('#E60012')
          }
          .flexShrink(0)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.onDeleteRow(idx);
          })
        }
      }
      .width('100%')
      .height(60)
      .alignItems(VerticalAlign.Center)

      Column() {
        this.summaryRow('提出部门', row.TCBM, 0)
        this.summaryRow('所需时间', row.SXSJ, 8)
        this.summaryRow('汇报人     ', row.LXRY_SHOW, 8)

        // 排队类型：标签 #666 + 值 #3267b1 + drawableRight check_g_m；点击仅在 isClick=true 时绑定
        Row() {
          Text('排队类型')
            .fontSize(14)
            .fontColor('#666666')
            .maxLines(1)
            .flexShrink(0)
          Row() {
            Text(this.queueLabel(row.JZQK))
              .fontSize(14)
              .fontColor('#3267B1')
              .maxLines(1)
            Image($r('app.media.mobile_campus_oa_issue_check_g_m'))
              .width(16)
              .height(16)
              .margin({ left: 1 })
          }
          .margin({ left: 12 })
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.openStatusDialog(idx);
          })
        }
        .width('100%')
        .margin({ top: 8 })
        .alignItems(VerticalAlign.Center)

        this.summaryRow('排序号：', row.PXH, 8)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 15, bottom: 15 })
    .backgroundColor($r('app.color.white'))
  }

  /** view_detail_item 字段行：标签 14fp #666 + 值 14fp #333 ml12 maxLines1 省略 */
  @Builder
  summaryRow(label: string, value: string, top: number) {
    Row() {
      Text(label)
        .fontSize(14)
        .fontColor('#666666')
        .maxLines(1)
        .flexShrink(0)
      Text(value)
        .fontSize(14)
        .fontColor('#333333')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ left: 12 })
        .layoutWeight(1)
    }
    .width('100%')
    .margin({ top: top })
    .alignItems(VerticalAlign.Center)
  }

  /** 源码 layoutBottom（XML gone）：cbPreview 填报开关 + cbUpdate 显示开关 + cbPush 推送日程 */
  @Builder
  bottomBar() {
    Row() {
      Column() {
        Image(this.reportChecked ? $r('app.media.mobile_campus_oa_issue_blank') :
          $r('app.media.mobile_campus_oa_issue_display'))
          .width(26)
          .height(26)
        Text(this.reportText)
          .fontSize(12)
          .fontColor(this.reportChecked ? '#E60012' : '#3267B1')
          .margin({ top: 4 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
      .onClick(() => {
        this.onReportClick();
      })

      Divider()
        .vertical(true)
        .height(30)
        .color('#E7E7E7')

      Column() {
        Image(this.displayChecked ? $r('app.media.mobile_campus_oa_issue_prohibit_input') :
          $r('app.media.mobile_campus_oa_issue_input'))
          .width(26)
          .height(26)
        Text(this.displayText)
          .fontSize(12)
          .fontColor(this.displayChecked ? '#E60012' : '#3267B1')
          .margin({ top: 4 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
      .onClick(() => {
        this.onDisplayClick();
      })

      Divider()
        .vertical(true)
        .height(30)
        .color('#E7E7E7')

      Column() {
        Image($r('app.media.mobile_campus_oa_issue_send'))
          .width(26)
          .height(26)
        Text('推送日程')
          .fontSize(12)
          .fontColor('#3267B1')
          .margin({ top: 4 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
      .onClick(() => {
        this.gotoPush();
      })
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
    .backgroundColor($r('app.color.white'))
    .alignItems(VerticalAlign.Center)
  }

  /** IssueListDialog（view_list_dialog + view_list：白底 56vp 行 18fp #3a92ed 居中，底置弹层等价） */
  @Builder
  statusDialogOverlay() {
    Column() {
      Column() {
        ForEach(QUEUE_LABELS, (label: string, idx: number) => {
          Text(label)
            .fontSize(18)
            .fontColor('#3A92ED')
            .textAlign(TextAlign.Center)
            .width('100%')
            .height(56)
            .backgroundColor($r('app.color.white'))
            .margin({ top: idx === 0 ? 0 : 1 })
            .onClick(() => {
              this.onDialogSelect(idx);
            })
        }, (label: string, idx: number) => idx.toString() + '_' + label)
      }
      .width('100%')
      .backgroundColor('#F2F2F2')
      .onClick(() => {
        // 拦截面板内点击（源码 g() root.setOnClickListener → dismiss，列表项自行消费）
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#66000000')
    .justifyContent(FlexAlign.End)
    .onClick(() => {
      this.statusDialogVisible = false;
    })
  }
}
