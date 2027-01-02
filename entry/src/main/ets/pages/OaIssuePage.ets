import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { EmptyView } from '../components/EmptyView';
import { LoadingView } from '../components/LoadingView';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { IssueList, IssueListRow, IssueListData, ChangeState } from '../model/OaIssueModel';

/**
 * 议题审议页 — 源码级翻译（IssueMainActivity.java + oa/issue/adapter/a.java + 布局逐行 → ArkTS）：
 *
 * 【标题】IssueMainActivity.T1：gVar.n("议题审议")；布局 mobile_campus_oa_issue_activity.xml：
 *   toolbar_normal + MultiStateView（loading/empty/error/content；PullToRefresh l.setEnabled(false) →
 *   禁下拉，仅首屏一次加载）。
 * 【请求】f1 → IssuePImpl.i("0") → IssueModel.W0：POST runRule {rule:R_S017_B073,PageSize:"10",PageNum:"0"}
 *   → IssueList{rows,total}；成功 g → adapter.d(rows)；组数==0 → q2 空态；失败 e → u2 错误态、
 *   f → m(str2) toast。
 * 【列表】ExpandableListView：adapter.a.getGroupView 每次 expandGroup(i) → 全部展开；
 *   组头 view_group.xml：高 36vp(#fff1f1f1) padH12，name 13fp #a9a9a9；getChildrenCount==0 时
 *   layoutContainer.setVisibility(8) → 整个组头隐藏（不渲染空组）。
 *   子项 view_child.xml：白底 padH12 padT20 padB15.5；标题 SUBJECT 17fp #000；
 *   cbState 复选框背景 selector_state：选中(ISOPEN=="1")→close 图标(红)，未选→open 图标(蓝)；
 *   右侧箭头 check_g_m；HYDD(定位图标)/HYSJ(时间图标) 13fp #999 mt12 iconPad8；
 *   ZCY 空 → tvPeople 隐藏(gone)，否则显示(people 图标)；底部 divider 0.5vp #E7E7E7 mt12。
 * 【点击】子项（b 类 onChildClick）→ /issue/detail {id: WF_ORUNID, isClick: true} → OaIssueDetailPage。
 * 【展开/收起】cbState 点击（c 类）→ N2：isopen = ISOPEN=="0" ? "1" : "0"，WF_ORUNID →
 *   IssueModel.T0 R_S017_B088 {isopen,orunid} → ChangeState；成功且 success==ITagManager.STATUS_TRUE("true")
 *   → 回写子项 ISOPEN=str 并 notifyDataSetChanged；错误 f → toast message。
 */
@Entry
@Component
struct OaIssuePage {
  @State groups: IssueListRow[] = [];
  @State isLoading: boolean = true;
  @State failed: boolean = false;
  @State errMsg: string = '';
  @StorageProp('currentBreakpoint') currentBreakpoint: string = 'sm';

  aboutToAppear(): void {
    this.loadList();
  }

  /** 源码 f1：aVar.o(new a(IssueList.class)).i("0") → IssuePImpl.i → IssueModel.W0（PageNum 初值 "0"） */
  private loadList(): void {
    this.isLoading = true;
    this.failed = false;
    ApiService.getOaIssueList('0')
      .then((response: ApiResponse<IssueList>) => {
        if (response.code === 1000) {
          // 登录失效统一处理已在网络层触发（HttpClient.bizRequest 拦截：清会话+toast+跳登录）
          this.isLoading = false;
          return;
        }
        if (response.code === 0) {
          this.groups = response.data.rows;
          this.isLoading = false;
          return;
        }
        ApiService.logError('OaIssuePage loadList fail code=' + response.code + ' msg=' + response.message);
        this.isLoading = false;
        this.failed = true;
        this.errMsg = response.message === '' ? '加载失败，点击重试' : response.message;
        this.toast(this.errMsg);
      })
      .catch((error: BusinessError) => {
        ApiService.logError('OaIssuePage loadList error: ' + error.message);
        this.isLoading = false;
        this.failed = true;
        this.errMsg = '加载失败，点击重试';
      });
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  /** 源码 b 类 onChildClick：{id: getChild(i,i2).WF_ORUNID, isClick: true} → IssueDetailActivity */
  private openDetail(child: IssueListData): void {
    router.pushUrl({
      url: 'pages/OaIssueDetailPage',
      params: { 'id': child.WF_ORUNID, 'isClick': true }
    });
  }

  /** 源码 c 类 cbState onClick → N2(child.ISOPEN.equals("0") ? "1" : "0", WF_ORUNID, i, i2) */
  private onToggleOpen(child: IssueListData): void {
    const next: string = child.ISOPEN === '0' ? '1' : '0';
    ApiService.toggleOaIssueOpen(next, child.WF_ORUNID)
      .then((response: ApiResponse<ChangeState>) => {
        if (response.code === 1000) {
          return;
        }
        if (response.code === 0) {
          // 源码 d 类 g()：changeState.success.equals(ITagManager.STATUS_TRUE) 才回写 ISOPEN；随后 notifyDataSetChanged
          if (response.data.success === 'true') {
            this.applyOpen(child, next);
          }
          return;
        }
        this.toast(response.message === '' ? '操作失败' : response.message);
      })
      .catch((error: BusinessError) => {
        ApiService.logError('OaIssuePage toggleOpen fail: ' + error.message);
        this.toast('操作失败');
      });
  }

  /** 源码 notifyDataSetChanged：仅替换目标子项 ISOPEN，保持分组/顺序（ArkTS 需换引用触发刷新） */
  private applyOpen(target: IssueListData, next: string): void {
    const nextGroups: IssueListRow[] = [];
    for (const group of this.groups) {
      const copiedGroup: IssueListRow = new IssueListRow();
      copiedGroup.name = group.name;
      copiedGroup.type = group.type;
      for (const child of group.data) {
        if (child === target) {
          const copied: IssueListData = this.copyChild(child);
          copied.ISOPEN = next;
          copiedGroup.data.push(copied);
        } else {
          copiedGroup.data.push(child);
        }
      }
      nextGroups.push(copiedGroup);
    }
    this.groups = nextGroups;
  }

  private copyChild(src: IssueListData): IssueListData {
    const item: IssueListData = new IssueListData();
    item.CXRY_SHOW = src.CXRY_SHOW;
    item.HYDD = src.HYDD;
    item.HYSJ = src.HYSJ;
    item.ISOPEN = src.ISOPEN;
    item.REPORT_STATUS = src.REPORT_STATUS;
    item.STATUS = src.STATUS;
    item.SUBJECT = src.SUBJECT;
    item.WF_ORUNID = src.WF_ORUNID;
    item.YTLX_SHOW = src.YTLX_SHOW;
    item.ZCY = src.ZCY;
    return item;
  }

  /** ForEach 键：含子项 WF_ORUNID + ISOPEN（复选框状态回写后键变化才能驱动重建） */
  private groupKey(row: IssueListRow, idx: number): string {
    let key: string = idx.toString() + '_' + row.name + '_' + row.type + '_' + row.data.length.toString();
    for (const child of row.data) {
      key += '|' + child.WF_ORUNID + ':' + child.ISOPEN + ':' + child.SUBJECT;
    }
    return key;
  }

  build() {
    Column() {
      TitleBar({ title: '议题审议', showBack: true })
      if (this.isLoading) {
        Column() {
          LoadingView()
        }
        .width('100%')
        .layoutWeight(1)
      } else if (this.failed) {
        Column() {
          EmptyView({ tipText: this.errMsg })
        }
        .width('100%')
        .layoutWeight(1)
        .onClick(() => {
          this.loadList();
        })
      } else if (this.groups.length === 0) {
        Column() {
          EmptyView({ tipText: '暂无数据' })
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        List() {
          ForEach(this.groups, (row: IssueListRow) => {
            // 源码 getGroupView：getChildrenCount(i)==0 → layoutContainer.setVisibility(8)（组头整体隐藏）
            if (row.data.length > 0) {
              ListItem() {
                this.groupHeader(row)
              }
            }
            ForEach(row.data, (child: IssueListData) => {
              ListItem() {
                this.childItem(child)
              }
            }, (child: IssueListData, idx: number) => idx.toString() + '_' + child.WF_ORUNID)
          }, (row: IssueListRow, idx: number) => this.groupKey(row, idx))
        }
        .width('100%')
        .layoutWeight(1)
        .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
        .alignSelf(ItemAlign.Center)
        .backgroundColor($r('app.color.white'))
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.white'))
  }

  /** mobile_campus_oa_issue_view_group.xml：36vp #fff1f1f1 padH12，组名 13fp #a9a9a9 垂直居中 */
  @Builder
  groupHeader(row: IssueListRow) {
    Row() {
      Text(row.name)
        .fontSize(13)
        .fontColor('#A9A9A9')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .height(36)
    .padding({ left: 12, right: 12 })
    .backgroundColor('#FFF1F1F1')
    .alignItems(VerticalAlign.Center)
  }

  /** mobile_campus_oa_issue_view_child.xml 逐行：adapter.a.getChildView */
  @Builder
  childItem(child: IssueListData) {
    Column() {
      Column() {
        Row() {
          Text(child.SUBJECT)
            .fontSize(17)
            .fontColor('#000000')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          // cbState：背景 selector_state，选中(ISOPEN=="1")→close，否则 open（button=@null）
          Image(child.ISOPEN === '1' ? $r('app.media.mobile_campus_oa_issue_close') :
            $r('app.media.mobile_campus_oa_issue_open'))
            .width(26)
            .height(26)
            .margin({ left: 4 })
            .flexShrink(0)
            .onClick(() => {
              this.onToggleOpen(child);
            })
          Blank()
          Image($r('app.media.mobile_campus_oa_issue_check_g_m'))
            .width(16)
            .height(16)
            .flexShrink(0)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        this.infoLine($r('app.media.mobile_campus_oa_issue_location'), child.HYDD)
        this.infoLine($r('app.media.mobile_campus_oa_issue_time'), child.HYSJ)
        // 源码：TextUtils.isEmpty(ZCY) → tvPeople.setVisibility(8)，否则 setText(ZCY)
        if (child.ZCY !== '') {
          this.infoLine($r('app.media.mobile_campus_oa_issue_people'), child.ZCY)
        }
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 20, bottom: 15.5 })
      .onClick(() => {
        this.openDetail(child);
      })

      Divider()
        .color('#E7E7E7')
        .strokeWidth(0.5)
        .width('100%')
        .margin({ top: 12 })
    }
    .width('100%')
    .backgroundColor($r('app.color.white'))
  }

  /** tvLocation/tvTime/tvPeople：13fp #999 mt12，左侧图标 + drawablePadding 8vp */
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
