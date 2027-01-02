import { router } from '@kit.ArkUI';
import { common, Want } from '@kit.AbilityKit';
import { call } from '@kit.TelephonyKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { EmptyView } from '../components/EmptyView';
import { LoadingView } from '../components/LoadingView';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { ContactDepartmentApi } from '../network/ContactDepartmentApi';
import { ContactDepartmentAddressBook, ContactDepartmentGroup, ContactDepartmentPerson,
  ContactDepartmentDept, contactDepartmentPhoneOf, contactDepartmentGenderColor } from '../model/ContactDepartmentModel';
import { Constants } from '../data/Constants';

interface DeptLetterGroup {
  letter: string;
  persons: ContactDepartmentPerson[];
}

/**
 * 部门通讯录页 — 源码级翻译（ContactDepartmentActivity.java 424 行 + adapter/c.java + adapter/f.java +
 * adapter/g.java + ContactIndicatorAdapter.java + widget/ContactListDialog.java → ArkTS）。
 *
 * 【入口】APK 唯一启动方 ContactSubFragment.m.onChildClick（行 405-412，organizationList 子项）：
 *   bundle{bmdm, bmmc, which=ContactSubFragment.w} → ARouter "/contact/department"
 *   （ARouter$$Group$$contact.java；ContactSearchActivity i.onGroupClick 行 323-335 仅带 {bmdm,bmmc}，
 *   which 缺省 0）。ContactDepartmentActivity.y() 行 419-423：which = getIntExtra("which", 0)。
 *   - which==0（教师）：Y2 行 260-268 → ContactModel.V0 getAddressBook {bmdm}
 *   - which!=0（学生）：Y2 行 269-275 → ContactModel.W0 getStudentAddressBook {bmdm}
 *   本页接线：ContactPage.onChildClick organizationList 分支、ContactSearchPage.onGroupClick 传入
 *   {bmdm, bmmc, which}（main_pages.json 由 lead 追加 pages/ContactDepartmentPage）。
 *
 * 【布局】mobile_campus_contact_activity_department.xml：bg#f2f2f2 垂直 LinearLayout =
 *   toolbar_normal（toolBar_title 粗体 + 右"退出"文字按钮 ybg_blue）+ rv_navigation（白底 pad 11dp 面包屑）
 *   + MultiStateView(empty_view/error_view/loading_view/content)。
 * 【面包屑】ContactIndicatorAdapter（mobile_campus_base_indicator.xml）：Rx 文本 16sp，px_to_dip_32=16dp；
 *   非末项 #1B68B7 + 后缀 mobile_campus_base_next(16x26px@xhdpi=8x13dp)，末项 #333333 无箭头；
 *   drawablePadding 8dp + item marginStart 8dp；文本=bmmc 空则"未知"；点击 → f 类 → W2(book, i)；
 *   追加（t.g）后 scrollToPosition 末项。
 * 【状态】适配器回调：请求开始 e() → u2 loading；业务失败 f() → m(str2) toast + s2 ERROR；
 *   成功 g()：toolbar 标题=response.title（行 72/113），response.bmmc=入参 bmmc，面包屑入栈，
 *   dataList 空 → q2 EMPTY，否则 content。
 * 【列表】adapter/c.java ContactIndexDepartmentAdapter（IndexableLayout + 拼音首字母分组 + 字母索引条）：
 *   - zhiding 组（IndexableHeaderAdapter，real adapter 置顶）→ 人员行；
 *   - addressBookList 组（主列表按 XM 拼音排序，首字母分组头 = mobile_campus_contact_item_class_title
 *     40dp bg#f2f2f2 11sp common_color_1 padH12）；
 *   - departmentList 组（DepartmentFooterAdapter 页脚，位于主列表之后）：先渲染分组标题
 *     （mobile_campus_contact_item_class_title 同一视图；RealAdapter 行 213-219 itemType 2147483646 →
 *     主适配器 m()/k()）：which==0 固定"部门"（adapter/c.java x() 行 187-199），which!=0 为响应 subTitle
 *     （y() 行 194-199；subTitle 为 null 时 indexablerv/a.java:27-29 不追加标题行）；再列部门行
 *     （mobile_campus_contact_view_department_group.xml：白底 padL12，17sp common_color_1 高 48dp，
 *     paddingRight 12dp；有索引条时 paddingRight 改 39dp；arrow_right；底部 1dp 分隔线）。
 *   - 索引条显隐：addressBookList 或 zhiding 任一非空（z）；文本 11fp ybg_blue 间隔 4dp。
 * 【人员行】mobile_campus_contact_view_department_child.xml（adapter/c.java j() 行 224-267）：
 *   外层 padTop 7.5dp、白底 padL12；头像 36dp：TX 非空 → 网络图 host+TX，否则首字 XM[0] 18.5sp 白字 +
 *   XB 性别底色；tvName XM 17sp common_color_1；tvCareer ZW 14sp #999999 marginStart 11dp；
 *   tvSub 电话（BDSJH 空→SJHM）14sp mobile_campus_contact mt5，空则隐藏；
 *   右侧 imgPhone(call)、imgMsg(msn) marginLeft 15dp，电话空则均隐藏；右 margin 23dp；
 *   底部 1dp common_color_5 分隔线（右侧列内 mt7.5）。
 * 【点击】人员行 → d.a：源码 SystemSwitch.address_book_show_detail == "0" 时不进详情；HAP 与
 *   ContactPage/MessageSystemSwitch 同等现状：未持久化 SystemSwitch（恒 null）→ 始终进详情，
 *   bundle{gh:GH} → "/contact/personaldetail"（HAP ContactPersonalDetailPage，附 phone 兜底沿用班级页先例）。
 * 【电话】adapter/c.java e/f 类 → d.b(i, phone, GH)：imgPhone i=1、imgMsg i=0。
 *   空号 toast"暂无该联系人电话号码"；phone.replace("/", ",")（mipush ACCEPT_TIME_SEPARATOR_SP=","）split：
 *   多号 → ContactListDialog（HAP 用既有 showActionSheet 等价，同 ContactPage/班级页）；选号 e 类 →
 *   a3(项数, i, 号码, GH)。a3 行 282-297：i==0 → d0.c 短信（smsto: → HAP sms: want）；
 *   i!=1 忽略；i==1 且项数<=1 → d3 确认框"拨打电话"，确认 c 类：d0.a 拨号 + o.j(GH,"0")
 *   （ContactModel.T0 addTopContact{scyhid:GH,type:"0"}）+ setResult(-1)；
 *   i==1 且项数>1 → d0.a 拨号 + addTopContact + setResult(-1)（无确认框）。
 * 【返回】onBackPressed 行 390-398：面包屑数-2<=0 → X2（super.onBackPressed 关闭）；
 *   否则 W2(上一项, count-2)：t.h(i) 截断链表至 0..i（不发请求，复用缓存的 AddressBook），
 *   若截断后仅剩根且 bmmc=="通讯录" → X2；否则 w!=0 → b3(subTitle,dataList)（不回写标题，源码如此）；
 *   w==0 → p.setText(title) + c3(dataList)。toolbar 返回走同一逻辑，右"退出"直接 X2。
 * 【适配说明】- TitleBar 无粗体属性（同 ContactYellowPage 先例）；
 *   - 系统返回键用 onBackPress 消费多级面包屑；- ContactListDialog 用 showActionSheet 等价。
 */
@Entry
@Component
struct ContactDepartmentPage {
  /** 源码 p(toolBar_title)：首屏响应前为空，成功回调置 response.title */
  @State toolbarTitle: string = '';
  /** 源码 t(ContactIndicatorAdapter) 的 LinkedList<AddressBook>，只保留 0..i 即出栈 */
  @State crumbs: ContactDepartmentAddressBook[] = [];
  @State pinned: ContactDepartmentPerson[] = [];
  @State groups: DeptLetterGroup[] = [];
  @State departments: ContactDepartmentDept[] = [];
  @State showDeptTitle: boolean = false;
  @State deptTitle: string = '';
  @State showIndexBar: boolean = false;
  @State isLoading: boolean = true;
  @State showError: boolean = false;
  @State showEmpty: boolean = false;
  /** 源码 w：intent "which"（0=教师 getAddressBook；非 0=学生 getStudentAddressBook） */
  private which: number = 0;
  private requestSeq: number = 0;
  private scroller: Scroller = new Scroller();
  /** 每个字母组头在扁平 List 中的下标（索引条跳转用） */
  private groupStartIndex: number[] = [];

  aboutToAppear(): void {
    const params: Record<string, Object> | undefined = router.getParams() as Record<string, Object> | undefined;
    let bmmc: string = '';
    let bmdm: string = '';
    if (params !== undefined && params !== null) {
      bmmc = this.strOf(params, 'bmmc');
      bmdm = this.strOf(params, 'bmdm');
      this.which = this.intOf(params, 'which');
    }
    // 源码 f1() 行 367-375：预置根面包屑 AddressBook{bmmc:"通讯录"}，再 Y2(intent.bmmc, intent.bmdm)
    const root: ContactDepartmentAddressBook = new ContactDepartmentAddressBook();
    root.bmmc = '通讯录';
    this.crumbs = [root];
    this.loadDepartment(bmmc, bmdm);
  }

  private strOf(params: Record<string, Object>, key: string): string {
    const v: Object = params[key];
    return typeof v === 'string' ? v as string : '';
  }

  private intOf(params: Record<string, Object>, key: string): number {
    const v: Object = params[key];
    if (typeof v === 'number') {
      return v as number;
    }
    if (typeof v === 'string') {
      const n: number = Number(v as string);
      return Number.isNaN(n) ? 0 : n;
    }
    return 0;
  }

  /** 源码 onBackPressed：还有上级面包屑则出栈，否则交还系统默认关闭 */
  onBackPress(): boolean {
    if (this.crumbs.length - 2 > 0) {
      this.selectCrumb(this.crumbs.length - 2);
      return true;
    }
    return false;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  /** 源码 X2()：super.onBackPressed() → finish 关闭整页 */
  private closePage(): void {
    router.back();
  }

  /** 源码 toolbar 返回（h 类）→ onBackPressed；右"退出"（g 类）→ X2 */
  private handleBack(): void {
    if (this.crumbs.length - 2 <= 0) {
      this.closePage();
      return;
    }
    this.selectCrumb(this.crumbs.length - 2);
  }

  /** 源码 Y2(bmmc, bmdm)：which 分流 V0/W0；bmdm 空直接 return（不请求、不入栈） */
  private loadDepartment(bmmc: string, bmdm: string): void {
    if (bmdm === '') {
      return;
    }
    this.requestSeq += 1;
    const seq: number = this.requestSeq;
    this.isLoading = true;
    this.showError = false;
    this.showEmpty = false;
    const request: Promise<ApiResponse<ContactDepartmentAddressBook>> = this.which === 0
      ? ContactDepartmentApi.getAddressBook(bmdm) : ContactDepartmentApi.getStudentAddressBook(bmdm);
    request
      .then((response: ApiResponse<ContactDepartmentAddressBook>) => {
        this.onBookLoaded(seq, bmmc, response);
      })
      .catch((error: BusinessError) => {
        this.onBookFailed(seq, error.message);
      });
  }

  /** 源码 a/b 类成功回调 g()（行 71-82 / 110-123） */
  private onBookLoaded(seq: number, bmmc: string, response: ApiResponse<ContactDepartmentAddressBook>): void {
    if (seq !== this.requestSeq) {
      return;
    }
    this.isLoading = false;
    if (response.code === 1000) {
      // 登录失效统一处理已在网络层触发（HttpClient.bizRequest 拦截：清会话+toast+跳登录）
      return;
    }
    if (response.code !== 0) {
      this.onBookFailed(seq, response.message);
      return;
    }
    const book: ContactDepartmentAddressBook = response.data;
    this.toolbarTitle = book.title;
    book.bmmc = bmmc;
    this.crumbs = this.crumbs.concat([book]);
    this.applyListMode(book);
  }

  /** 源码 f() 回调：m(str2) toast + s2(n) ERROR 态；HAP 网络异常同走 ERROR */
  private onBookFailed(seq: number, message: string): void {
    if (seq !== this.requestSeq) {
      return;
    }
    this.isLoading = false;
    this.showEmpty = false;
    this.showError = true;
    this.toast(message === '' ? '服务器繁忙，请稍后再试' : message);
    ApiService.logError('ContactDepartmentPage load fail: ' + message);
  }

  /** 成功回调尾段：which==0 → c3(dataList)；which!=0 → b3(subTitle, dataList) */
  private applyListMode(book: ContactDepartmentAddressBook): void {
    if (this.which === 0) {
      this.applyData(book.dataList, true, '部门');
    } else {
      this.applyData(book.dataList, book.hasSubTitle, book.subTitle);
    }
  }

  /** 源码 c3/b3：dataList 空 → q2 EMPTY；否则 adapter.w/v 填 置顶/字母分组/部门页脚 */
  private applyData(dataList: ContactDepartmentGroup[], hasDeptTitle: boolean, deptTitle: string): void {
    if (dataList.length === 0) {
      this.pinned = [];
      this.groups = [];
      this.departments = [];
      this.showDeptTitle = false;
      this.showIndexBar = false;
      this.showEmpty = true;
      return;
    }
    const pinned: ContactDepartmentPerson[] = [];
    const indexed: ContactDepartmentPerson[] = [];
    let indexBarVisible: boolean = false;
    for (const group of dataList) {
      if (group.type === 'addressBookList' && group.addressBookList.length > 0) {
        for (let i = 0; i < group.addressBookList.length; i++) {
          group.addressBookList[i].index = i;
          indexed.push(group.addressBookList[i]);
        }
        indexBarVisible = true;
      } else if (group.type === 'zhiding' && group.zhiding.length > 0) {
        for (let i = 0; i < group.zhiding.length; i++) {
          group.zhiding[i].index = i;
          pinned.push(group.zhiding[i]);
        }
        indexBarVisible = true;
      }
    }
    const depts: ContactDepartmentDept[] = [];
    for (const group of dataList) {
      if (group.type === 'departmentList' && group.departmentList.length > 0) {
        for (const dept of group.departmentList) {
          depts.push(dept);
        }
      }
    }
    this.pinned = pinned;
    this.groups = this.buildGroups(indexed, pinned.length);
    this.departments = depts;
    this.showDeptTitle = depts.length > 0 && hasDeptTitle;
    this.deptTitle = deptTitle;
    this.showIndexBar = indexBarVisible && this.groups.length > 0;
    this.showEmpty = false;
  }

  /** IndexableAdapter 等价：XM 按 zh-Hans-CN 拼音序 + 首字母分组；记录组头扁平下标 */
  private buildGroups(list: ContactDepartmentPerson[], pinnedCount: number): DeptLetterGroup[] {
    const sorted: ContactDepartmentPerson[] = list.slice()
      .sort((a: ContactDepartmentPerson, b: ContactDepartmentPerson) =>
        a.XM.localeCompare(b.XM, 'zh-Hans-CN'));
    const result: DeptLetterGroup[] = [];
    this.groupStartIndex = [];
    let flatIndex: number = pinnedCount;
    for (const bean of sorted) {
      const letter: string = this.pinyinFirstLetter(bean.XM);
      if (result.length === 0 || result[result.length - 1].letter !== letter) {
        this.groupStartIndex.push(flatIndex);
        const group: DeptLetterGroup = { letter: letter, persons: [bean] };
        result.push(group);
        flatIndex += 2;
      } else {
        result[result.length - 1].persons.push(bean);
        flatIndex += 1;
      }
    }
    return result;
  }

  /** 拼音首字母判定（与 ContactClassAddressBookPage 同一 IndexableLayout 等价实现） */
  private pinyinFirstLetter(name: string): string {
    if (name === '') {
      return '#';
    }
    const ch: string = name.substring(0, 1);
    if (!/[\u4e00-\u9fff]/.test(ch)) {
      const upper: string = ch.toUpperCase();
      return upper >= 'A' && upper <= 'Z' ? upper : '#';
    }
    const refs: string[] = ['阿', '八', '擦', '搭', '蛾', '发', '嘎', '哈', '机', '咔', '垃', '妈',
      '拿', '哦', '趴', '七', '然', '撒', '塌', '挖', '希', '压', '匝'];
    const letters: string = 'ABCDEFGHJKLMNOPQRSTWXYZ';
    for (let i = 0; i < refs.length; i++) {
      if (ch.localeCompare(refs[i], 'zh-Hans-CN') < 0) {
        return i === 0 ? 'A' : letters.charAt(i - 1);
      }
    }
    return 'Z';
  }

  private scrollToLetter(letter: string): void {
    for (let i = 0; i < this.groups.length; i++) {
      if (this.groups[i].letter === letter) {
        this.scroller.scrollToIndex(this.groupStartIndex[i]);
        return;
      }
    }
  }

  /** 源码 f 类 → W2(addressBook, i)；W2 行 238-241：总项数 <= 1 → X2 关闭 */
  private onCrumbTap(index: number): void {
    if (this.crumbs.length <= 1) {
      this.closePage();
      return;
    }
    this.selectCrumb(index);
  }

  /** 源码 W2：t.h(i) 截断面包屑 + 复用缓存 AddressBook 重渲染（不再请求） */
  private selectCrumb(index: number): void {
    this.crumbs = this.crumbs.slice(0, index + 1);
    const book: ContactDepartmentAddressBook = this.crumbs[index];
    if (book.bmmc === '通讯录' && this.crumbs.length === 1) {
      this.closePage();
      return;
    }
    this.isLoading = false;
    this.showError = false;
    if (this.which !== 0) {
      // 源码 245-246：w!=0 → b3(addressBook.subTitle, dataList)，不回写 toolbar 标题（源码如此）
      this.applyData(book.dataList, book.hasSubTitle, book.subTitle);
      return;
    }
    // 源码 248-249：w==0 → p.setText(addressBook.title) + c3(dataList)
    this.toolbarTitle = book.title;
    this.applyData(book.dataList, true, '部门');
  }

  /** 源码 d.a（adapter.c h.a）→ 人员行点击：SystemSwitch.address_book_show_detail=="0" 时不进详情；
   *  HAP 未持久化 SystemSwitch（恒 null，同 ContactPage/MessageSystemSwitch.current()）→ 始终进详情。 */
  private openDetail(bean: ContactDepartmentPerson): void {
    router.pushUrl({
      url: 'pages/ContactPersonalDetailPage',
      params: { 'gh': bean.GH, 'phone': contactDepartmentPhoneOf(bean) } as Record<string, string>
    });
  }

  /** 源码 c 类行 187-189：下级部门行 → Y2(BMMC, BMDM) */
  private onDeptClick(dept: ContactDepartmentDept): void {
    this.loadDepartment(dept.BMMC, dept.BMDM);
  }

  /** 源码 d.b(i, phone, GH)：空号提示；多号弹 ContactListDialog 选号；单号直入 a3 */
  private onPhoneTap(bean: ContactDepartmentPerson, tapType: number): void {
    const phone: string = contactDepartmentPhoneOf(bean);
    if (phone === '') {
      this.toast('暂无该联系人电话号码');
      return;
    }
    const normalized: string = phone.replace('/', ',');
    const numbers: string[] = normalized.split(',');
    if (numbers.length <= 1) {
      this.handlePhoneChoice(numbers.length, tapType, normalized, bean.GH);
      return;
    }
    const sheets: SheetInfo[] = [];
    for (const num of numbers) {
      const trimmed: string = num.trim();
      sheets.push({
        title: trimmed,
        action: (): void => {
          // 源码 e 类 onItemClick：a3(adapter.getCount(), q.p(), item, q.o())
          this.handlePhoneChoice(numbers.length, tapType, trimmed, bean.GH);
        }
      });
    }
    this.getUIContext().showActionSheet({
      title: '选择号码',
      message: tapType === 0 ? '请选择要发送短信的号码' : '请选择要拨打的号码',
      sheets: sheets
    });
  }

  /** 源码 a3(count, i2, 号码, gh) 行 282-297 */
  private handlePhoneChoice(count: number, tapType: number, phone: string, gh: string): void {
    if (tapType === 0) {
      this.sendSms(phone);
      return;
    }
    if (tapType !== 1) {
      return;
    }
    if (count <= 1) {
      this.showCallConfirm(phone, gh);
      return;
    }
    this.makeCall(phone);
    this.recordTopContact(gh);
  }

  /** 源码 d3 + c 类：确认框"拨打电话"；确认 → d0.a 拨号 + o.j(gh,"0") + setResult(-1) */
  private showCallConfirm(phone: string, gh: string): void {
    AlertDialog.show({
      title: '拨打电话',
      message: phone,
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: { value: '取消', action: () => {
      } },
      secondaryButton: { value: '确定', action: () => {
        this.makeCall(phone);
        this.recordTopContact(gh);
      } }
    });
  }

  /** 源码 d0.a：权限回调后 ACTION_CALL 拨号（同 ContactPage/班级页：call.makeCall） */
  private makeCall(phone: string): void {
    try {
      call.makeCall(phone, () => {
      });
    } catch (error) {
      const be: BusinessError = error as BusinessError;
      ApiService.logError('ContactDepartmentPage makeCall fail: ' + be.message);
    }
  }

  /** 源码 d0.c：ACTION_SENDTO smsto: → HAP 拉起系统短信（同 ContactPage.sendSms） */
  private sendSms(phone: string): void {
    const num: string = phone.trim();
    if (num === '') {
      return;
    }
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const want: Want = { action: 'ohos.want.action.sendToData', uri: 'sms:' + num };
      ctx.startAbility(want).catch((error: BusinessError) => {
        ApiService.logError('ContactDepartmentPage sendSms fail: ' + error.message);
        this.toast('当前设备暂不支持短信功能');
      });
    } catch (error) {
      const be: BusinessError = error as BusinessError;
      ApiService.logError('ContactDepartmentPage sendSms error: ' + be.message);
      this.toast('当前设备暂不支持短信功能');
    }
  }

  /** 源码 c 类 a()：o.j(gh, "0") → ContactModel.T0 addTopContact{scyhid:gh, type:"0"}（回调无后处理） */
  private recordTopContact(gh: string): void {
    ContactDepartmentApi.addTopContact(gh, '0')
      .then((response: ApiResponse<boolean>) => {
        if (response.code !== 0) {
          ApiService.logError('ContactDepartmentPage addTopContact fail code=' + response.code);
        }
      })
      .catch((error: BusinessError) => {
        ApiService.logError('ContactDepartmentPage addTopContact error: ' + error.message);
      });
  }

  build() {
    Column() {
      TitleBar({
        title: this.toolbarTitle,
        showBack: true,
        rightText: '退出',
        rightTextColor: '#18B4ED',
        onBack: (): void => {
          this.handleBack();
        },
        onRightClick: (): void => {
          this.closePage();
        }
      })
      this.breadcrumbBar()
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
      } else if (this.showEmpty) {
        Column() {
          EmptyView({ tipText: '暂无数据' })
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        this.directoryList()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F2F2F2')
  }

  /** rv_navigation：白底 pad 11dp，水平滚动面包屑 */
  @Builder
  breadcrumbBar() {
    Scroll() {
      Row() {
        ForEach(this.crumbs, (crumb: ContactDepartmentAddressBook, idx: number) => {
          Row() {
            Text(crumb.bmmc === '' ? '未知' : crumb.bmmc)
              .fontSize(16)
              .fontColor(idx === this.crumbs.length - 1 ? '#333333' : '#1B68B7')
              .maxLines(1)
              .onClick(() => {
                this.onCrumbTap(idx);
              })
            if (idx !== this.crumbs.length - 1) {
              Image($r('app.media.mobile_campus_base_next'))
                .width(8)
                .height(13)
                .margin({ left: 8 })
                .onClick(() => {
                  this.onCrumbTap(idx);
                })
            }
          }
          .margin({ left: 8 })
          .alignItems(VerticalAlign.Center)
        }, (crumb: ContactDepartmentAddressBook, idx: number) =>
          idx + '_' + crumb.bmmc + '_' + crumb.title + '_' + crumb.dataList.length)
      }
      .padding({ left: 11, right: 11, top: 11, bottom: 11 })
      .alignItems(VerticalAlign.Center)
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .backgroundColor($r('app.color.white'))
  }

  /** content 态：IndexableLayout 等价（置顶行 + 字母分组 + 部门页脚 + 右侧字母条） */
  @Builder
  directoryList() {
    Stack({ alignContent: Alignment.End }) {
      List({ scroller: this.scroller }) {
        ForEach(this.pinned, (bean: ContactDepartmentPerson, idx: number) => {
          ListItem() {
            this.personRow(bean)
          }
        }, (bean: ContactDepartmentPerson, idx: number) => 'p_' + idx + '_' + bean.GH + '_' + bean.XLH + '_' + bean.XM)
        ForEach(this.groups, (group: DeptLetterGroup) => {
          ListItem() {
            this.letterHeader(group.letter)
          }
          ForEach(group.persons, (bean: ContactDepartmentPerson) => {
            ListItem() {
              this.personRow(bean)
            }
          }, (bean: ContactDepartmentPerson) => 'p_' + bean.index + '_' + bean.GH + '_' + bean.XLH + '_' + bean.XM)
        }, (group: DeptLetterGroup) => group.letter + '_' + group.persons.length)
        if (this.departments.length > 0) {
          if (this.showDeptTitle) {
            ListItem() {
              this.letterHeader(this.deptTitle)
            }
          }
          ForEach(this.departments, (dept: ContactDepartmentDept, idx: number) => {
            ListItem() {
              this.deptRow(dept)
            }
          }, (dept: ContactDepartmentDept, idx: number) => 'd_' + idx + '_' + dept.BMDM + '_' + dept.BMMC)
        }
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .backgroundColor($r('app.color.white'))

      if (this.showIndexBar) {
        Column() {
          ForEach(this.groups, (group: DeptLetterGroup) => {
            Text(group.letter)
              .fontSize(11)
              .fontColor($r('app.color.ybg_blue'))
              .padding({ top: 2, bottom: 2, left: 6, right: 6 })
              .onClick(() => {
                this.scrollToLetter(group.letter);
              })
          }, (group: DeptLetterGroup) => 'bar_' + group.letter)
        }
        .margin({ right: 2 })
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  /** 字母组头 / 部门分组标题共用 mobile_campus_contact_item_class_title.xml */
  @Builder
  letterHeader(text: string) {
    Text(text)
      .fontSize(11)
      .fontColor($r('app.color.common_color_1'))
      .width('100%')
      .height(40)
      .padding({ left: 12, right: 12 })
      .backgroundColor('#F2F2F2')
      .textAlign(TextAlign.Start)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
  }

  /** mobile_campus_contact_view_department_group.xml：部门行 48dp + arrow_right + 底分隔线 */
  @Builder
  deptRow(dept: ContactDepartmentDept) {
    Column() {
      Row() {
        Text(dept.BMMC)
          .fontSize(17)
          .fontColor($r('app.color.common_color_1'))
          .maxLines(1)
          .layoutWeight(1)
        Image($r('app.media.arrow_right'))
          .width(20)
          .height(20)
      }
      .width('100%')
      .height(48)
      .padding({ left: 12, right: this.showIndexBar ? 39 : 12 })
      .backgroundColor($r('app.color.white'))
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.onDeptClick(dept);
      })

      Divider()
        .color($r('app.color.common_color_5'))
        .strokeWidth(0.5)
    }
    .width('100%')
    .backgroundColor($r('app.color.white'))
  }

  /** mobile_campus_contact_view_department_child.xml：外层 padTop 7.5dp + 内层白底 padL12 */
  @Builder
  personRow(bean: ContactDepartmentPerson) {
    Column() {
      Row() {
        this.avatarArea(bean)
        this.infoColumn(bean)
      }
      .width('100%')
      .padding({ left: 12 })
      .backgroundColor($r('app.color.white'))
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ top: 7.5 })
    .backgroundColor($r('app.color.white'))
  }

  /** 头像 36dp：TX 非空网络图，否则 XM 首字 + XB 性别底色（adapter.c j() 242-256） */
  @Builder
  avatarArea(bean: ContactDepartmentPerson) {
    if (bean.TX !== '') {
      Image(Constants.SOCKET_HOST + bean.TX)
        .width(36)
        .height(36)
        .objectFit(ImageFit.Cover)
    } else {
      Text(bean.XM === '' ? '' : bean.XM.substring(0, 1))
        .fontSize(18.5)
        .fontColor($r('app.color.ybg_white'))
        .width(36)
        .height(36)
        .textAlign(TextAlign.Center)
        .backgroundColor(contactDepartmentGenderColor(bean.XB))
        .borderRadius(18)
    }
  }

  /** 右侧列：padL12 + 上区（文字 + 电话图标）mt5/mb5 + 底线 mt7.5 */
  @Builder
  infoColumn(bean: ContactDepartmentPerson) {
    Column() {
      Row() {
        this.personTexts(bean)
        this.personActions(bean)
      }
      .width('100%')
      .padding({ top: 5, bottom: 5 })
      .alignItems(VerticalAlign.Center)

      Divider()
        .color($r('app.color.common_color_5'))
        .strokeWidth(0.5)
        .margin({ top: 7.5 })
    }
    .layoutWeight(1)
    .margin({ left: 12 })
    .alignItems(HorizontalAlign.Start)
  }

  /** tvName XM 17sp + tvCareer ZW 14sp #999999 ml11；tvSub 电话 14sp mt5 空隐藏 */
  @Builder
  personTexts(bean: ContactDepartmentPerson) {
    Column() {
      Row() {
        Text(bean.XM)
          .fontSize(17)
          .fontColor($r('app.color.common_color_1'))
          .maxLines(1)
        Text(bean.ZW)
          .fontSize(14)
          .fontColor('#999999')
          .margin({ left: 11 })
          .maxLines(1)
      }
      .alignItems(VerticalAlign.Center)

      Text(contactDepartmentPhoneOf(bean))
        .fontSize(14)
        .fontColor($r('app.color.mobile_campus_contact'))
        .margin({ top: 5 })
        .maxLines(1)
        .visibility(contactDepartmentPhoneOf(bean) === '' ? Visibility.None : Visibility.Visible)
    }
    .alignItems(HorizontalAlign.Start)
    .layoutWeight(1)
  }

  /** imgPhone(call)→tapType 1 打电话；imgMsg(msn)→tapType 0 发短信；电话空则都隐藏 */
  @Builder
  personActions(bean: ContactDepartmentPerson) {
    Row() {
      Image($r('app.media.mobile_campus_contact_call'))
        .width(32)
        .height(32)
        .visibility(contactDepartmentPhoneOf(bean) === '' ? Visibility.None : Visibility.Visible)
        .onClick(() => {
          this.onPhoneTap(bean, 1);
        })
      Image($r('app.media.mobile_campus_contact_msn'))
        .width(32)
        .height(32)
        .margin({ left: 15 })
        .visibility(contactDepartmentPhoneOf(bean) === '' ? Visibility.None : Visibility.Visible)
        .onClick(() => {
          this.onPhoneTap(bean, 0);
        })
    }
    .margin({ right: 23 })
    .alignItems(VerticalAlign.Center)
  }
}
