import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { OaSubDeptUser } from '../model/OaTodoModel';
import { OaDepartmentBean } from '../model/ContactModel';

/**
 * 日程推送页 — 源码级翻译（IssuePushActivity.java + IssueDepartmentSelectorView + IssueSelectorAdapter
 * + 布局逐行 → ArkTS）：
 *
 * 【标题/布局】T1 gVar.n("日程推送")；mobile_campus_oa_issue_activity_push.xml：bg #f2f2f2；
 *   toolbar 下 mt4vp 白底：IssueDepartmentSelectorView(l.setTextName("部门")) + IssueSelectorView
 *   (m.setTextName("人员"))；底部"推送"白底条 17fp #97000C 居中，paddingV 10vp。
 * 【部门块】IssueDepartmentSelectorView（view_person.xml + mobile_campus_oa_issue_item_procedure_leader）：
 *   标签"部门"宽 80 16fp #999；头像格 38vp 蓝圆 common_color_7 #18B4ED 白字 BMMC 首字 + 名称 12fp #333；
 *   点击已有格 → DepartmentAdapter.b 直接 remove(i)；末尾"添加"格（addto_white + "添加" #b2bdc9）→
 *   a 类：{mode:"multiDeptPicker"} → a.D /selector/department（HAP 既有真实页 DepartmentListPage，
 *   结果经 AppStorage 'oa_dept_result'）。onActivityResult(1565) → l.addData：
 *   addAll + removeDupliById（HashSet<DepartmentListBean> equals/hashCode 以 XLH 为键）。
 *   geDepartmentIDList()：BMDM 以 ","（ACCEPT_TIME_SEPARATOR_SP）连接。
 * 【人员块】IssueSelectorView（view_person.xml + mobile_campus_oa_item_procedure_leader）：
 *   标签"人员"；头像格蓝圆首字（TYPE=="0" 用 BMMC 否则 XM）+ 名称 + 红色减号角标（adapter.e=true 显示，
 *   item.isEditable 默认 true → 点击 remove(i)）；"添加"格 → b 类：
 *   {bmdm:"", mode:"multiUserPicker", routeName:a.L, currentSize:getDataCount()} → a.G
 *   /selector/carboncopy（HAP 既有真实页 CarbonCopyListPage，结果经 AppStorage 'oa_copy_result'）。
 *   onActivityResult(121) → m.addData（addAll + 去重）。getUserIDList()：GH 以 "," 连接。
 * 【推送】c.onClick：部门串与人员串都空 → 直接 return（无 toast）；否则 N2(deptIds, userIds) →
 *   IssuePImpl.l → IssueModel.Z0：POST runRule {byDep,byUser}（源码 map 无 rule 键）→ String；
 *   d.g：code=="0" → finish（无成功 toast）；否则 toast message；f → toast message；无客户端必填校验。
 */
@Entry
@Component
struct OaIssuePushPage {
  @State depts: OaDepartmentBean[] = [];
  @State people: OaSubDeptUser[] = [];
  @State submitting: boolean = false;
  @StorageProp('currentBreakpoint') currentBreakpoint: string = 'sm';

  onPageShow(): void {
    // 源码 onActivityResult(1565)：l.addData(getParcelableArrayListExtra("list"))
    const deptResult: string | undefined = AppStorage.get<string>('oa_dept_result');
    if (deptResult !== undefined && deptResult !== '') {
      AppStorage.setOrCreate<string>('oa_dept_result', '');
      this.appendDepts(deptResult);
    }
    // 源码 onActivityResult(121)：m.addData(getParcelableArrayListExtra("list"))
    const personResult: string | undefined = AppStorage.get<string>('oa_copy_result');
    if (personResult !== undefined && personResult !== '') {
      AppStorage.setOrCreate<string>('oa_copy_result', '');
      this.appendPeople(personResult);
    }
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  /** 源码 a 类：{mode:"multiDeptPicker"} → a.D /selector/department（HAP DepartmentListPage） */
  private openDeptPicker(): void {
    // 清空旧管道值，避免消费上次其他页遗留结果；选择页提交时再写入
    AppStorage.setOrCreate<string>('oa_dept_result', '');
    router.pushUrl({
      url: 'pages/DepartmentListPage',
      params: { 'bmdm': '', 'mode': 'multiDeptPicker' }
    });
  }

  /** 源码 b 类：{bmdm:"", mode:"multiUserPicker", routeName:a.L, currentSize} → CarbonCopyListPage */
  private openPersonPicker(): void {
    // 清空旧管道值，避免消费上次其他页遗留结果；选择页提交时再写入
    AppStorage.setOrCreate<string>('oa_copy_result', '');
    router.pushUrl({
      url: 'pages/CarbonCopyListPage',
      params: { 'bmdm': '', 'mode': 'multiUserPicker', 'currentSize': this.people.length }
    });
  }

  /** 源码 IssueDepartmentSelectorView.addData：addAll + removeDupliById（equals/hashCode 以 XLH 为键） */
  private appendDepts(result: string): void {
    try {
      const parsed: Object = JSON.parse(result) as Object;
      const added: OaDepartmentBean[] = [];
      for (const one of ApiService.extractArray(parsed)) {
        const rec: Record<string, Object> = ApiService.asRecord(one);
        const bean: OaDepartmentBean = new OaDepartmentBean();
        bean.BMDM = ApiService.pick(rec, ['BMDM']);
        bean.BMMC = ApiService.pick(rec, ['BMMC']);
        bean.BMLX = ApiService.pick(rec, ['BMLX']);
        bean.PXH = ApiService.pick(rec, ['PXH']);
        bean.SJBMDM = ApiService.pick(rec, ['SJBMDM']);
        bean.TYPE = ApiService.pick(rec, ['TYPE']);
        bean.XLH = ApiService.pick(rec, ['XLH']);
        bean.count = ApiService.pickNumber(rec, ['count']);
        bean.isChildren = ApiService.pick(rec, ['isChildren']);
        added.push(bean);
      }
      const merged: OaDepartmentBean[] = this.depts.concat(added);
      const out: OaDepartmentBean[] = [];
      const keys: string[] = [];
      for (const bean of merged) {
        const key: string = bean.XLH !== '' ? bean.XLH : bean.BMDM;
        if (keys.indexOf(key) < 0) {
          keys.push(key);
          out.push(bean);
        }
      }
      this.depts = out;
    } catch (error) {
      const err = error as BusinessError;
      ApiService.logError('OaIssuePushPage appendDepts fail: ' + err.message);
    }
  }

  /** 源码 IssueDepartmentSelectorView.DepartmentAdapter.b：点击已有部门格 → remove(index) */
  private removeDept(idx: number): void {
    if (idx < 0 || idx >= this.depts.length) {
      return;
    }
    this.depts = this.depts.slice(0, idx).concat(this.depts.slice(idx + 1));
  }

  /** 源码 IssueSelectorView.addData：addAll + removeDupliById（TYPE=="0" 按 XLH/BMDM，否则 GH/XM） */
  private appendPeople(result: string): void {
    try {
      const parsed: Object = JSON.parse(result) as Object;
      const added: OaSubDeptUser[] = [];
      for (const one of ApiService.extractArray(parsed)) {
        added.push(OaSubDeptUser.fromRecord(ApiService.asRecord(one)));
      }
      const merged: OaSubDeptUser[] = this.people.concat(added);
      const out: OaSubDeptUser[] = [];
      const keys: string[] = [];
      for (const u of merged) {
        const key: string = u.TYPE === '0' ? 'D:' + u.BMDM : 'P:' + u.GH + '|' + u.XM;
        if (keys.indexOf(key) < 0) {
          keys.push(key);
          out.push(u);
        }
      }
      this.people = out;
    } catch (error) {
      const err = error as BusinessError;
      ApiService.logError('OaIssuePushPage appendPeople fail: ' + err.message);
    }
  }

  /** 源码 IssueSelectorAdapter.b：item.isEditable（默认 true）→ remove(index) */
  private removePerson(idx: number): void {
    if (idx < 0 || idx >= this.people.length) {
      return;
    }
    this.people = this.people.slice(0, idx).concat(this.people.slice(idx + 1));
  }

  private displayName(u: OaSubDeptUser): string {
    return u.TYPE === '0' ? u.BMMC : u.XM;
  }

  private initialOf(u: OaSubDeptUser): string {
    const name: string = this.displayName(u);
    return name === '' ? '' : name.substring(0, 1);
  }

  /** 源码 geDepartmentIDList()：BMDM 以 ","（ACCEPT_TIME_SEPARATOR_SP）连接 */
  private deptIdList(): string {
    let joined: string = '';
    for (let i = 0; i < this.depts.length; i++) {
      joined += this.depts[i].BMDM;
      if (i !== this.depts.length - 1) {
        joined += ',';
      }
    }
    return joined;
  }

  /** 源码 getUserIDList()：GH 以 ","（ACCEPT_TIME_SEPARATOR_SP）连接 */
  private userIdList(): string {
    let joined: string = '';
    for (let i = 0; i < this.people.length; i++) {
      joined += this.people[i].GH;
      if (i !== this.people.length - 1) {
        joined += ',';
      }
    }
    return joined;
  }

  /** 源码 c.onClick + d 类：两串皆空直接 return；否则 N2 → IssuePImpl.l → IssueModel.Z0；code=="0" → finish */
  private submit(): void {
    const dep: string = this.deptIdList();
    const user: string = this.userIdList();
    if (dep === '' && user === '') {
      return;
    }
    if (this.submitting) {
      return;
    }
    this.submitting = true;
    ApiService.submitOaIssuePush(dep, user)
      .then((response: ApiResponse<string>) => {
        this.submitting = false;
        if (response.code === 1000) {
          return;
        }
        if (response.code === 0) {
          router.back();
        } else {
          this.toast(response.message === '' ? '推送失败' : response.message);
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('OaIssuePushPage submit fail: ' + error.message);
        this.submitting = false;
        this.toast('推送失败');
      });
  }

  build() {
    Column() {
      TitleBar({ title: '日程推送', showBack: true })
      Scroll() {
        Column() {
          this.deptBlock()
          this.personBlock()
        }
        .width('100%')
        .margin({ top: 4 })
        .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
        .alignSelf(ItemAlign.Center)
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .backgroundColor('#F2F2F2')

      // 源码 apply_submit：白底 alignParentBottom，17fp primary #97000C，padV 10vp，文案"推送"
      Row() {
        Text('推送')
          .fontSize(17)
          .fontColor($r('app.color.mobile_campus_primary_color'))
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ top: 10, bottom: 10 })
      .backgroundColor($r('app.color.white'))
      .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
      .alignSelf(ItemAlign.Center)
      .onClick(() => {
        this.submit();
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F2F2F2')
  }

  /** IssueDepartmentSelectorView（label "部门"）：已有部门格点击即移除，无减号角标（DepartmentAdapter） */
  @Builder
  deptBlock() {
    Row() {
      Text('部门')
        .fontSize(16)
        .fontColor('#999999')
        .width(80)
        .margin({ right: 12 })
      Column() {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.depts, (bean: OaDepartmentBean, idx: number) => {
            Column() {
              Stack() {
                Text(bean.BMMC === '' ? '' : bean.BMMC.substring(0, 1))
                  .fontSize(18.5)
                  .fontColor($r('app.color.white'))
              }
              .width(38)
              .height(38)
              .backgroundColor('#18B4ED')
              .borderRadius(19)

              Text(bean.BMMC)
                .fontSize(12)
                .fontColor($r('app.color.common_color_1'))
                .margin({ top: 8 })
                .maxLines(1)
            }
            .margin({ right: 10, bottom: 12 })
            .alignItems(HorizontalAlign.Center)
            .onClick(() => {
              this.removeDept(idx);
            })
          }, (bean: OaDepartmentBean, idx: number) => idx.toString() + '_' + bean.BMDM)
          this.deptAddTile()
        }
        .width('100%')
        .padding(12)

        Divider()
          .color('#E7E7E7')
          .strokeWidth(0.5)
          .margin({ top: 16 })
      }
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 12, top: 15, right: 12 })
    .alignItems(VerticalAlign.Top)
    .backgroundColor($r('app.color.white'))
  }

  /** IssueSelectorView（label "人员"）：蓝圆首字 + 减号角标（adapter.e=true，isEditable 默认 true） */
  @Builder
  personBlock() {
    Row() {
      Text('人员')
        .fontSize(16)
        .fontColor('#999999')
        .width(80)
        .margin({ right: 12 })
      Column() {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.people, (person: OaSubDeptUser, idx: number) => {
            Column() {
              Stack({ alignContent: Alignment.TopEnd }) {
                Stack() {
                  Text(this.initialOf(person))
                    .fontSize(18.5)
                    .fontColor($r('app.color.white'))
                }
                .width(38)
                .height(38)
                .backgroundColor('#18B4ED')
                .borderRadius(19)

                Text('−')
                  .fontSize(12)
                  .fontColor($r('app.color.white'))
                  .textAlign(TextAlign.Center)
                  .width(14)
                  .height(14)
                  .backgroundColor('#E60012')
                  .borderRadius(7)
              }
              .width(38)
              .height(38)

              Text(this.displayName(person))
                .fontSize(12)
                .fontColor($r('app.color.common_color_1'))
                .margin({ top: 8 })
                .maxLines(1)
            }
            .margin({ right: 10, bottom: 12 })
            .alignItems(HorizontalAlign.Center)
            .onClick(() => {
              // 源码 IssueSelectorAdapter.b：整格 rootView 点击，isEditable 默认 true → remove(index)
              this.removePerson(idx);
            })
          }, (person: OaSubDeptUser, idx: number) => idx.toString() + '_' + person.GH + '_' + person.XM)
          this.personAddTile()
        }
        .width('100%')
        .padding(12)

        Divider()
          .color('#E7E7E7')
          .strokeWidth(0.5)
          .margin({ top: 16 })
      }
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 12, top: 15, right: 12 })
    .alignItems(VerticalAlign.Top)
    .backgroundColor($r('app.color.white'))
  }

  /** 部门块末尾"添加"格：add_choose_img(38vp) + 12fp #b2bdc9 "添加" mt8 → DepartmentListPage */
  @Builder
  deptAddTile() {
    Column() {
      Image($r('app.media.mobile_campus_oa_issue_addto_white'))
        .width(38)
        .height(38)
      Text('添加')
        .fontSize(12)
        .fontColor('#B2BDC9')
        .margin({ top: 8 })
    }
    .margin({ right: 10, bottom: 12 })
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      this.openDeptPicker();
    })
  }

  /** 人员块末尾"添加"格：add_choose_img(38vp) + 12fp #b2bdc9 "添加" mt8 → CarbonCopyListPage */
  @Builder
  personAddTile() {
    Column() {
      Image($r('app.media.mobile_campus_oa_issue_addto_white'))
        .width(38)
        .height(38)
      Text('添加')
        .fontSize(12)
        .fontColor('#B2BDC9')
        .margin({ top: 8 })
    }
    .margin({ right: 10, bottom: 12 })
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      this.openPersonPicker();
    })
  }
}
