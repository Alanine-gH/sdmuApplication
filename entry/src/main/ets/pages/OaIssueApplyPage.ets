import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { TitleBar } from '../components/TitleBar';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { AdaptiveLayoutHelper } from '../common/AdaptiveLayoutHelper';
import { ImmersiveLightHelper } from '../common/ImmersiveLightHelper';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { OaSubDeptUser } from '../model/OaTodoModel';

/**
 * 议题申请页 — 源码级翻译（IssueApplyActivity.java + widget/IssueSingleTextView/IssueSelectorView
 * + ChooseTimeDialog(weiget/c.java) 逐行 → ArkTS）：
 *
 * 【标题/布局】T1 gVar.n("议题申请")；mobile_campus_oa_issue_activity_apply.xml：
 *   bg #f2f2f2；toolbar 下 mt4vp 白底 Column：5 个 IssueSingleTextView + IssueSelectorView（列席人员）+
 *   底部"保存"白底条（17fp #97000C 居中，paddingV 10vp，alignParentBottom）。
 * 【IssueSingleTextView】widget_singletext.xml：padL12 padT15；标签宽 80vp 右距 12vp、16fp #999；
 *   内容区 16fp #333：EditText(hint, 单行) 或 TextView(show, 单行省略)；下划线 0.5vp #E7E7E7 mt16。
 *   f1 初始化：标题"请输入标题"/申报单位"请输入申报单位"/申报时间 show"请输入申报时间"/
 *   所需时间"请输入所需时间"/汇报人"请输入汇报人"；文案与 hint 逐字照抄。
 * 【申报时间】n.setShowTextViewOnClickListener → U2 → new weiget.c(context,
 *   TextUtils.isEmpty(t.get("showTime")) ? e.e(fmt) : t.get("showTime"), a).show()（ChooseTimeDialog）：
 *   三滚轮（MMDDWheelAdapter 日 + 24 时 + 60 分cyclic），标题 tv_setexamtimetitle 19fp #333 pad12；
 *   右上"完成" 17fp #97000C pad10；t.a(showText, setExamTime)：t.put("showTime",showText)、
 *   t.put("setExamTime",setExamTime)、n.setShowTextViewContent(showText)。
 *   showText = "yyyy-MM-dd 周X HH:mm"（标题文本）；setExamTime = "yyyy-MM-dd HH:mm"（SimpleDateFormat i）。
 *   日轮：index 0="今天"，其后"MM-dd 周X"，仅今起未来；初始日偏移 = l 的日期部分 - 今天；
 *   时/分 = i.parse(l)（l 带"周X"则解析失败回退当前时刻）。HAP 用 bindSheet+TextPicker 等价（未来 366 天）。
 * 【人员选择】IssueSelectorView（view_person.xml）：标签"列席人员"；头像格 38vp 蓝圆 common_color_7
 *   #18B4ED 白字首字（TYPE=="0" 用 BMMC，否则 XM）+ 名称 12fp #333 mt8 + 红色减号角标（isEditable
 *   默认 true → 点击移除）；末尾"添加"格（addto_white 图标 + 12fp #b2bdc9）；下划线 0.5vp #E7E7E7。
 *   d.a 添加 → {bmdm:"", mode:"multiUserPicker", routeName:a.L, currentSize:getDataCount()} →
 *   a.G /selector/carboncopy（HAP 既有真实页 CarbonCopyListPage，结果经 AppStorage 'oa_copy_result'）。
 *   onActivityResult(121) → q.addData：f(list) addAll → removeDupliById（HashSet，TYPE=="0" 按
 *   XLH/BMDM、否则 GH/XM 去重）。
 * 【保存】e.onClick → V2(T2(), title, dept, t.get("setExamTime"), costTime, leader, q.getUserNameList(), "")：
 *   T2() = UUID 去横线 32 位；q.getUserIDList/getUserNameList = GH/XM 以 "," 连接；
 *   IssuePImpl.r → IssueModel.a1 R_S017_B082 {ytid,Subject,SBDW,SBSJ,SXSJ,HBR,LXRY,SM} → String；
 *   b.g：code=="0" → toast"保存成功"+finish；否则 toast message；f → toast message。源码无客户端必填校验。
 */
const WEEK_CN: string[] = ['日', '一', '二', '三', '四', '五', '六'];
/** 源码 MMDDWheelAdapter a()=Integer.MAX_VALUE（无限未来）；HAP TextPicker 需有限区间 → 今起 366 天 */
const DAY_RANGE_COUNT: number = 366;

function pad2(n: number): string {
  return n.toString().padStart(2, '0');
}

function makeDayLabels(): string[] {
  const labels: string[] = [];
  const base: Date = new Date();
  for (let i = 0; i < DAY_RANGE_COUNT; i++) {
    if (i === 0) {
      labels.push('今天');
      continue;
    }
    const d: Date = new Date(base.getFullYear(), base.getMonth(), base.getDate() + i);
    labels.push(pad2(d.getMonth() + 1) + '-' + pad2(d.getDate()) + ' 周' + WEEK_CN[d.getDay()]);
  }
  return labels;
}

function makeHourLabels(): string[] {
  const labels: string[] = [];
  for (let i = 0; i < 24; i++) {
    labels.push(i + '时');
  }
  return labels;
}

function makeMinuteLabels(): string[] {
  const labels: string[] = [];
  for (let i = 0; i < 60; i++) {
    labels.push(i + '分');
  }
  return labels;
}

@Entry
@Component
struct OaIssueApplyPage {
  @State title: string = '';
  @State sbdw: string = '';
  @State sxsj: string = '';
  @State hbr: string = '';
  /** 源码 t.get("showTime")：ChooseTimeDialog 标题文本，回显于申报时间 */
  @State showTime: string = '';
  /** 源码 t.get("setExamTime")：提交 SBSJ */
  @State examTime: string = '';
  @State people: OaSubDeptUser[] = [];
  @State submitting: boolean = false;
  @State timeSheetVisible: boolean = false;
  @State pickDay: number = 0;
  @State pickHour: number = 0;
  @State pickMinute: number = 0;
  @StorageProp('currentBreakpoint') currentBreakpoint: string = 'sm';
  @StorageProp('isCompactHeight') isCompactHeight: boolean = false;
  private readonly hourLabels: string[] = makeHourLabels();
  private readonly minuteLabels: string[] = makeMinuteLabels();
  private dayLabels: string[] = [];

  aboutToAppear(): void {
    this.dayLabels = makeDayLabels();
  }

  onPageShow(): void {
    // 源码 onActivityResult(121, RESULT_OK)：q.addData(intent.getParcelableArrayListExtra("list"))
    const result: string | undefined = AppStorage.get<string>('oa_copy_result');
    if (result !== undefined && result !== '') {
      AppStorage.setOrCreate<string>('oa_copy_result', '');
      this.appendPeople(result);
    }
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  /** 源码 IssueSingleTextView.text_editcontent.onChange（getInputText 提交时 trim） */
  private setInput(field: string, value: string): void {
    if (field === 'title') {
      this.title = value;
    } else if (field === 'sbdw') {
      this.sbdw = value;
    } else if (field === 'sxsj') {
      this.sxsj = value;
    } else if (field === 'hbr') {
      this.hbr = value;
    }
  }

  private digitAt(raw: string, idx: number): boolean {
    if (idx < 0 || idx >= raw.length) {
      return false;
    }
    const code: number = raw.charCodeAt(idx);
    return code >= 48 && code <= 57;
  }

  /** 源码 e.j(fmtDate, l)：SimpleDateFormat("yyyy-MM-dd").parse 前缀可解析（容忍尾部" 周X HH:mm"） */
  private parseDatePrefix(raw: string): Date | null {
    if (raw.length < 10 || raw.charAt(4) !== '-' || raw.charAt(7) !== '-') {
      return null;
    }
    const digitIdx: number[] = [0, 1, 2, 3, 5, 6, 8, 9];
    for (const idx of digitIdx) {
      if (!this.digitAt(raw, idx)) {
        return null;
      }
    }
    return new Date(Number(raw.substring(0, 4)), Number(raw.substring(5, 7)) - 1,
      Number(raw.substring(8, 10)));
  }

  /** 源码 this.i.parse(l)：SimpleDateFormat("yyyy-MM-dd HH:mm")；带"周X"尾部时解析失败 */
  private parseDateTimePrefix(raw: string): Date | null {
    if (raw.length < 16 || raw.charAt(10) !== ' ' || raw.charAt(13) !== ':') {
      return null;
    }
    const datePart: Date | null = this.parseDatePrefix(raw);
    if (datePart === null) {
      return null;
    }
    const digitIdx: number[] = [11, 12, 14, 15];
    for (const idx of digitIdx) {
      if (!this.digitAt(raw, idx)) {
        return null;
      }
    }
    return new Date(datePart.getFullYear(), datePart.getMonth(), datePart.getDate(),
      Number(raw.substring(11, 13)), Number(raw.substring(14, 16)));
  }

  private formatNow(): string {
    const now: Date = new Date();
    return now.getFullYear().toString() + '-' + pad2(now.getMonth() + 1) + '-' + pad2(now.getDate()) +
      ' ' + pad2(now.getHours()) + ':' + pad2(now.getMinutes());
  }

  /** 源码 U2：new ChooseTimeDialog(context, 空→e.e(fmt) 否则 showTime, a).show() */
  private openTimePicker(): void {
    const base: Date = new Date();
    const raw: string = this.showTime === '' ? this.formatNow() : this.showTime;
    // 源码 q()：n.setTime(this.i.parse(l))，ParseException 时回退当前时刻（date 已取 e.e(fmt)）
    const parsed: Date | null = this.parseDateTimePrefix(raw);
    this.pickHour = parsed === null ? base.getHours() : parsed.getHours();
    this.pickMinute = parsed === null ? base.getMinutes() : parsed.getMinutes();
    // 源码 t()：iB = e.b(parse(fmtDate, l), today)，异常 → 0
    let offset: number = 0;
    const dayPart: Date | null = this.parseDatePrefix(raw);
    if (dayPart !== null) {
      const today: Date = new Date(base.getFullYear(), base.getMonth(), base.getDate());
      offset = Math.round((dayPart.getTime() - today.getTime()) / 86400000);
    }
    if (offset < 0) {
      offset = 0;
    } else if (offset >= DAY_RANGE_COUNT) {
      offset = DAY_RANGE_COUNT - 1;
    }
    this.pickDay = offset;
    this.timeSheetVisible = true;
  }

  private pickedDate(): Date {
    const base: Date = new Date();
    return new Date(base.getFullYear(), base.getMonth(), base.getDate() + this.pickDay);
  }

  /** 源码 u()：tv_setexamtimetitle = "yyyy-MM-dd 周X HH:mm" */
  private pickerTitle(): string {
    const d: Date = this.pickedDate();
    return d.getFullYear().toString() + '-' + pad2(d.getMonth() + 1) + '-' + pad2(d.getDate()) +
      ' 周' + WEEK_CN[d.getDay()] + ' ' + pad2(this.pickHour) + ':' + pad2(this.pickMinute);
  }

  /** 源码 this.i.format(n)：提交用 "yyyy-MM-dd HH:mm" */
  private examTimeText(): string {
    const d: Date = this.pickedDate();
    return d.getFullYear().toString() + '-' + pad2(d.getMonth() + 1) + '-' + pad2(d.getDate()) +
      ' ' + pad2(this.pickHour) + ':' + pad2(this.pickMinute);
  }

  /** 源码 ChooseTimeDialog.onClick done：a.a(title.getText(), examTime)；dismiss */
  private confirmTime(): void {
    this.showTime = this.pickerTitle();
    this.examTime = this.examTimeText();
    this.timeSheetVisible = false;
  }

  private displayName(u: OaSubDeptUser): string {
    return u.TYPE === '0' ? u.BMMC : u.XM;
  }

  private initialOf(u: OaSubDeptUser): string {
    const name: string = this.displayName(u);
    return name === '' ? '' : name.substring(0, 1);
  }

  /** 源码 IssueSelectorView.getDataCount() = adapter.getItemCount() - 1 = size */
  private openPersonPicker(): void {
    // 清空旧管道值，避免消费上次其他页遗留结果；选择页提交时再写入
    AppStorage.setOrCreate<string>('oa_copy_result', '');
    router.pushUrl({
      url: 'pages/CarbonCopyListPage',
      params: { 'bmdm': '', 'mode': 'multiUserPicker', 'currentSize': this.people.length }
    });
  }

  /** 源码 IssueSelectorView.addData：adapter addAll + removeDupliById(HashSet<ResultDataBean>) */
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
        // SubDepartment.ResultDataBean.equals/hashCode：TYPE=="0" 按 XLH+BMDM，否则 GH+XM
        const key: string = u.TYPE === '0' ? 'D:' + u.BMDM : 'P:' + u.GH + '|' + u.XM;
        if (keys.indexOf(key) < 0) {
          keys.push(key);
          out.push(u);
        }
      }
      this.people = out;
    } catch (error) {
      const err = error as BusinessError;
      ApiService.logError('OaIssueApplyPage appendPeople fail: ' + err.message);
    }
  }

  /** 源码 IssueSelectorAdapter.b：item.isEditable（默认 true）→ remove(index) */
  private removePerson(idx: number): void {
    if (idx < 0 || idx >= this.people.length) {
      return;
    }
    this.people = this.people.slice(0, idx).concat(this.people.slice(idx + 1));
  }

  /** 源码 IssueApplyActivity.T2()：UUID 去横线（substring 拼接 32 位） */
  private makeYtid(): string {
    const uuid: string = util.generateRandomUUID(true);
    return uuid.substring(0, 8) + uuid.substring(9, 13) + uuid.substring(14, 18) + uuid.substring(19, 23) +
      uuid.substring(24);
  }

  /** 源码 IssueSelectorView.getUserNameList()：XM 以 ","（ACCEPT_TIME_SEPARATOR_SP）连接 */
  private userNameList(): string {
    let joined: string = '';
    for (let i = 0; i < this.people.length; i++) {
      joined += this.people[i].XM;
      if (i !== this.people.length - 1) {
        joined += ',';
      }
    }
    return joined;
  }

  /** 源码 e 类提交 → V2 → IssuePImpl.r → IssueModel.a1；b.g：code=="0"→"保存成功"+finish 否则 toast msg */
  private submit(): void {
    if (this.submitting) {
      return;
    }
    this.submitting = true;
    ApiService.submitOaIssueApply(this.makeYtid(), this.title.trim(), this.sbdw.trim(), this.examTime,
      this.sxsj.trim(), this.hbr.trim(), this.userNameList(), '')
      .then((response: ApiResponse<string>) => {
        this.submitting = false;
        if (response.code === 1000) {
          return;
        }
        if (response.code === 0) {
          this.toast('保存成功');
          router.back();
        } else {
          this.toast(response.message === '' ? '保存失败' : response.message);
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('OaIssueApplyPage submit fail: ' + error.message);
        this.submitting = false;
        this.toast('保存失败');
      });
  }

  build() {
    Column() {
      TitleBar({ title: '议题申请', showBack: true })
      Scroll() {
        Column() {
          this.inputRow('标题', '请输入标题', 'title')
          this.inputRow('申报单位', '请输入申报单位', 'sbdw')
          this.showTimeRow()
          this.inputRow('所需时间', '请输入所需时间', 'sxsj')
          this.inputRow('汇报人', '请输入汇报人', 'hbr')
          this.personSelector()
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

      // 源码 apply_submit：match_parent 白底 alignParentBottom，textSize 17sp primary #97000C，padV 10vp
      Row() {
        Text('保存')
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
    .bindSheet($$this.timeSheetVisible, this.timeSheetBuilder(), {
      height: 300,
      preferType: AdaptiveLayoutHelper.getSheetPreferType(this.currentBreakpoint, this.isCompactHeight),
      dragBar: false,
      showClose: false,
      backgroundColor: $r('app.color.ybg_white'),
      systemMaterial: ImmersiveLightHelper.sheetMaterial()
    } as SheetOptions)
  }

  /** mobile_campus_oa_issue_widget_singletext.xml（input 形态）：16fp #999 标签宽 80 + EditText + 下划线 */
  @Builder
  inputRow(label: string, placeholder: string, field: string) {
    Row() {
      Text(label)
        .fontSize(16)
        .fontColor('#999999')
        .width(80)
        .margin({ right: 12 })
      Column() {
        TextInput({ placeholder: placeholder })
          .fontSize(16)
          .fontColor($r('app.color.common_color_1'))
          .placeholderColor('#B5B5B5')
          .placeholderFont({ size: 16 })
          .backgroundColor(Color.Transparent)
          .padding(0)
          .width('100%')
          .height(24)
          .onChange((value: string) => {
            this.setInput(field, value);
          })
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

  /** mobile_campus_oa_issue_widget_singletext.xml（show 形态）：申报时间，点击弹 ChooseTimeDialog */
  @Builder
  showTimeRow() {
    Row() {
      Text('申报时间')
        .fontSize(16)
        .fontColor('#999999')
        .width(80)
        .margin({ right: 12 })
      Column() {
        Text(this.showTime === '' ? '请输入申报时间' : this.showTime)
          .fontSize(16)
          .fontColor(this.showTime === '' ? '#B5B5B5' : $r('app.color.common_color_1'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .height(24)
        Divider()
          .color('#E7E7E7')
          .strokeWidth(0.5)
          .margin({ top: 16 })
      }
      .layoutWeight(1)
      .onClick(() => {
        this.openTimePicker();
      })
    }
    .width('100%')
    .padding({ left: 12, top: 15, right: 12 })
    .alignItems(VerticalAlign.Top)
    .backgroundColor($r('app.color.white'))
  }

  /** mobile_campus_oa_issue_view_person.xml：标签"列席人员" + IssueSelectorView 头像格 + 添加 */
  @Builder
  personSelector() {
    Row() {
      Text('列席人员')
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

                // 源码 imgMinus（仅视觉角标；整格 rootView 点击在下方 Column 统一绑定）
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
          // 源码 IssueSelectorAdapter 末尾"添加"格：add_choose_img + tv "添加" #b2bdc9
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

  /** 源码 ChooseTimeDialog choose_course_exam.xml：19fp #333 标题居中 + 右"完成" 17fp #97000C + 三轮 */
  @Builder
  timeSheetBuilder() {
    Column() {
      Stack({ alignContent: Alignment.Center }) {
        Text(this.pickerTitle())
          .fontSize(19)
          .fontColor($r('app.color.common_color_1'))
          .padding(12)
          .maxLines(1)
        Row() {
          Text('完成')
            .fontSize(17)
            .fontColor($r('app.color.mobile_campus_primary_color'))
            .padding(10)
            .hoverEffect(HoverEffect.Highlight)
            .onClick(() => {
              this.confirmTime();
            })
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
      }
      .width('100%')

      Row() {
        TextPicker({ range: this.dayLabels, selected: this.pickDay })
          .layoutWeight(1)
          .onChange((value: string | string[], index: number | number[]) => {
            this.pickDay = Array.isArray(index) ? Number((index as number[])[0]) : Number(index);
          })
        TextPicker({ range: this.hourLabels, selected: this.pickHour })
          .layoutWeight(1)
          .onChange((value: string | string[], index: number | number[]) => {
            this.pickHour = Array.isArray(index) ? Number((index as number[])[0]) : Number(index);
          })
        TextPicker({ range: this.minuteLabels, selected: this.pickMinute })
          .layoutWeight(1)
          .onChange((value: string | string[], index: number | number[]) => {
            this.pickMinute = Array.isArray(index) ? Number((index as number[])[0]) : Number(index);
          })
      }
      .width('100%')
      .height(200)
    }
    .width('100%')
    .backgroundColor($r('app.color.white'))
  }
}
