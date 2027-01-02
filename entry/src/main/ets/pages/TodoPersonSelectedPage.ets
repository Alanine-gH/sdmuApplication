import { BusinessError } from '@kit.BasicServicesKit';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { TodoPersonApi } from '../network/TodoPersonApi';
import { TodoPersonResultBean, TodoSearchSelect, TodoSearchUserListBean } from '../model/TodoPersonModel';
import { EmptyView } from '../components/EmptyView';
import { LoadingView } from '../components/LoadingView';

/**
 * 待办人员搜索选择页 — task-20 源码级重写（原硬编码 3 组 7 人 mock + 仅 toast 已全清）。
 * APK: com.lysoft.android.lyyd.oa.selector.view.TodoSearchPersonSelectedActivity（214 行，
 *      ARouter /selector/searchperson，字符串 mobile_campus_oa_selector_search_person）。
 *
 * 【入口】CarbonCopyListActivity 工具栏右侧搜索图标（CarbonCopyListActivity.java:374，
 *   h2(..., base.e.a.H, bundle{}, requestCode 123)）→ 本页；返回 -1 时 CarbonCopyList
 *   onActivityResult（:489-496）把 intent.getParcelableArrayListExtra("list") 原样
 *   setResult(-1) 并 finish → 冒泡给最初发起方。HAP 等价管道：
 *   本页确定 → AppStorage 'oa_search_person_result'（JSON 数组）→ back →
 *   CarbonCopyListPage.onPageShow 读非空即转写 'oa_copy_result' + back。
 * 【布局】mobile_campus_oa_activity_todo_search_selected.xml：
 *   mobile_campus_toolbar_base_search（搜索框 32 圆角灰 #F2F2F2 + 取消）+ MultiStateView
 *   （默认 viewState=content：ExpandableListView + layoutBottom 49dip 白底 padL12）。
 *   标题栏搜索模式：f1 行 192-194 复写 hint="输入关键字搜索..."；右上"取消"仅 finish（e 类行 121-128）。
 * 【搜索】IME action（3=SEARCH / 6=DONE，b 类行 76-95）→ S2(trim keyword) →
 *   SelectPImpl.C(a).u(keyword) → SelectModel.d1：GET /mobileapi_ydxy/api/select/searchSelect {keyword}
 *   （oa/b/c/a.java:73-77；SelectFactory oa/b/b.java a()="api" b()="select"）。
 * 【响应】ArrayList<SearchSelect>{bmdm,bmmc,userList[{GH,XM,BMDM,BMMC}]}（SearchSelect.java:7-17）。
 *   g 回调行 64-73：替换分组 → 有分组 v(content)，空 → EMPTY_SEARCH；
 *   f 回调行 48-61：toast(str2)；已有旧分组 v(content)，否则 -3010 → ERROR_NETWORK，其他 → 错误态。
 * 【分组】adapter/a.java getGroupView 行 211-227：强制 expandGroup(i)（全部分组展开，无折叠交互），
 *   分组头 mobile_campus_oa_view_todo_search_group：15fp #696969 高36 bg#F2F2F2 padH12，文本 bmmc。
 * 【子项】adapter/a.java getChildView 行 150-186 + mobile_campus_oa_view_todo_search_child：
 *   行高60 白底 padL12：cb 20dp + 圆形首字头像 36dp（XM 首字，childIndex%4 → 绿/粉/黄/蓝底）
 *   + XM 17fp common_color_1 + 细分隔线；img/tvSub 恒 gone（不渲染）。
 * 【单选】adapter/a.java 行 55-66：点击子项先 f12200b.clear() 再 put(key="groupIndex-childIndex",
 *   child) → 单选（非多选），回调 Activity c 类行 101-105 仅刷新"已选择：N人"；
 *   checked 判定 = f12200b.containsKey(groupIndex-childIndex)（行 179-183）。
 *   R2() 行 148-154：TYPE=="0" 加 count，否则 +1 → 本页只产 TYPE=1，选中即 1 人。
 * 【确定】d 类行 108-119 + Q2() 行 132-145：把选中项转 SubDepartment.ResultDataBean
 *   {TYPE:"1", GH, XM, BMDM, BMMC} 列表，putParcelableArrayListExtra("list") + setResult(-1) + finish；
 *   无选中时也返回空列表（原源码不拦截）。取消/系统返回不写结果。
 * 【禁 mock】本文件不含任何硬编码部门/人名；首屏保持源码默认 content 空列表（未搜索），
 *   搜索后按真实响应切换 content/empty/error/network/loading；空/错态真实。
 */
const SEARCH_PERSON_RESULT_KEY: string = 'oa_search_person_result';
const RESULT_TYPE_PERSON: string = '1';
const NETWORK_ERROR_CODE: number = -3010;
const PAGE_CONTENT: string = 'content';
const PAGE_LOADING: string = 'loading';
const PAGE_EMPTY: string = 'empty';
const PAGE_ERROR: string = 'error';
const PAGE_NETWORK: string = 'network';
/** adapter/a.java h() 行 101-117：i2%4 → green/pink/yellow/blue_circle（沿 CarbonCopyListPage 同源色值） */
const PERSON_COLORS: string[] = ['#92D860', '#FF8080', '#FFD11F', '#97D0F2'];

@Entry
@Component
struct TodoPersonSelectedPage {
  @State keyword: string = '';
  @State groups: TodoSearchSelect[] = [];
  @State viewState: string = PAGE_CONTENT;
  @State errorText: string = '';
  /** 选中的子项键 "groupIndex-childIndex"（源码 f12200b 至多一项） */
  @State selectedKey: string = '';
  @State selectedCount: number = 0;
  /** 响应代次：驱动 ForEach 键变化，避免同键复用旧行闭包 */
  @State generation: number = 0;
  @StorageProp('currentBreakpoint') currentBreakpoint: string = 'sm';
  @StorageProp('avoidAreaBottomVp') avoidAreaBottomVp: number = 0;
  @StorageProp('avoidAreaLeftVp') avoidAreaLeftVp: number = 0;
  @StorageProp('avoidAreaRightVp') avoidAreaRightVp: number = 0;
  @StorageProp('keyboardHeightVp') keyboardHeightVp: number = 0;
  /** 源码 adapter.a.f12200b 的唯一选中实体（点击时 clear 后 put，旧选中被替换） */
  private selectedUser: TodoSearchUserListBean | null = null;
  private requestSeq: number = 0;

  private childKey(groupIndex: number, childIndex: number): string {
    return groupIndex + '-' + childIndex;
  }

  /** 源码 S2（行 156-159）→ SelectModel.d1 GET searchSelect {keyword} */
  private search(): void {
    const keyword: string = this.keyword.trim();
    this.keyword = keyword;
    this.requestSeq += 1;
    const seq: number = this.requestSeq;
    this.viewState = PAGE_LOADING;
    TodoPersonApi.searchSelect(keyword)
      .then((response: ApiResponse<TodoSearchSelect[]>) => {
        if (seq !== this.requestSeq) {
          return;
        }
        this.applyResponse(response);
      })
      .catch((error: BusinessError) => {
        if (seq !== this.requestSeq) {
          return;
        }
        ApiService.logError('TodoPersonSelected searchSelect fail: ' + error.message);
        this.applyFailure(NETWORK_ERROR_CODE, '');
      });
  }

  /** 源码 g 回调（行 64-73）：成功替换分组，空 → EMPTY_SEARCH；1000 由统一层跳登录 */
  private applyResponse(response: ApiResponse<TodoSearchSelect[]>): void {
    if (response.code === 1000) {
      return;
    }
    if (response.code === 0) {
      this.groups = response.data;
      this.generation += 1;
      this.viewState = response.data.length > 0 ? PAGE_CONTENT : PAGE_EMPTY;
      return;
    }
    this.applyFailure(response.code, response.message);
  }

  /** 源码 f 回调（行 48-61）：toast(str2)；已有旧分组保留 content；否则 -3010 网络错误 / 其他错误态 */
  private applyFailure(code: number, message: string): void {
    if (message !== '') {
      this.toast(message);
    }
    if (this.groups.length > 0) {
      this.viewState = PAGE_CONTENT;
      return;
    }
    if (code === NETWORK_ERROR_CODE) {
      this.viewState = PAGE_NETWORK;
      return;
    }
    this.errorText = message;
    this.viewState = PAGE_ERROR;
  }

  /** 源码 adapter.a 行 55-66 + Activity c 类行 101-105：clear + put 当前项（单选），刷新“已选择：N人” */
  private onChildClick(groupIndex: number, childIndex: number, user: TodoSearchUserListBean): void {
    this.selectedUser = user;
    this.selectedKey = this.childKey(groupIndex, childIndex);
    this.selectedCount = this.countSelected();
  }

  /** 源码 R2() 行 148-154：TYPE="0" 加 count，否则 +1（本页结果仅 TYPE="1"） */
  private countSelected(): number {
    const user: TodoSearchUserListBean | null = this.selectedUser;
    if (user === null) {
      return 0;
    }
    const bean: TodoPersonResultBean = TodoPersonResultBean.fromUser(user);
    return bean.TYPE === '0' ? 0 : 1;
  }

  /** 源码 Q2() 行 132-145 + d 类行 108-119：ResultDataBean 列表写入管道并 back（等价 setResult(-1)+finish） */
  private submit(): void {
    const rows: Record<string, Object>[] = [];
    const user: TodoSearchUserListBean | null = this.selectedUser;
    if (user !== null) {
      rows.push(TodoPersonResultBean.fromUser(user).toRecord());
    }
    AppStorage.setOrCreate<string>(SEARCH_PERSON_RESULT_KEY, JSON.stringify(rows));
    this.getUIContext().getRouter().back();
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  build() {
    Column() {
      this.searchBar()
      if (this.viewState === PAGE_LOADING) {
        this.loadingState()
      } else if (this.viewState === PAGE_EMPTY) {
        this.emptyState('暂无搜索结果')
      } else if (this.viewState === PAGE_NETWORK) {
        this.emptyState('网络异常，请稍后重试')
      } else if (this.viewState === PAGE_ERROR) {
        this.emptyState(this.errorText !== '' ? this.errorText : '加载失败，请稍后重试')
      } else {
        this.listContent()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.white'))
  }

  /** mobile_campus_toolbar_base_search.xml：搜索框 32 圆角灰 + 取消（hint 由 f1 行 194 复写） */
  @Builder
  searchBar() {
    Column() {
      Row() {
        Row() {
          Image($r('app.media.search_b'))
            .width(16).height(16).margin({ left: 8, right: 9 })
          TextInput({ placeholder: '输入关键字搜索...', text: this.keyword })
            .fontSize(14).fontColor($r('app.color.common_color_1'))
            .placeholderColor('#B5B5B5').placeholderFont({ size: 14 })
            .backgroundColor(Color.Transparent).padding({ left: 0, right: 8 })
            .height('100%').layoutWeight(1)
            .enterKeyType(EnterKeyType.Search)
            .onChange((value: string) => { this.keyword = value; })
            .onSubmit(() => { this.search(); })
        }
        .layoutWeight(1).height(32).margin({ right: 4 }).borderRadius(8)
        .backgroundColor($r('app.color.common_color_6'))
        .alignItems(VerticalAlign.Center)

        Text('取消')
          .fontSize(14).fontColor($r('app.color.common_color_1'))
          .margin({ left: 8 }).height(44).textAlign(TextAlign.Center)
          .hoverEffect(HoverEffect.Highlight)
          .onClick(() => {
            // 源码 e 类行 121-128：取消 finish，不写结果
            this.getUIContext().getRouter().back();
          })
      }
      .width('100%').height(44)
      .padding({ left: Math.max(8, this.avoidAreaLeftVp), right: Math.max(12, this.avoidAreaRightVp) })
      .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
      .alignSelf(ItemAlign.Center).alignItems(VerticalAlign.Center)

      Divider().color($r('app.color.common_color_5')).strokeWidth(0.5).width('100%')
    }
    .width('100%').backgroundColor($r('app.color.main_bg'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
  }

  @Builder
  loadingState() {
    Column() {
      LoadingView()
    }
    .width('100%')
    .layoutWeight(1)
  }

  /** MultiStateView 的 empty/error/loading 视图替换整块 content（含底部栏，XML 行 10-66 结构如此） */
  @Builder
  emptyState(tip: string) {
    Column() {
      EmptyView({ tipText: tip })
    }
    .width('100%')
    .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
    .alignSelf(ItemAlign.Center)
    .padding({
      left: this.avoidAreaLeftVp,
      right: this.avoidAreaRightVp,
      bottom: this.keyboardHeightVp + this.avoidAreaBottomVp
    })
    .layoutWeight(1)
  }

  /** MultiStateView content：ExpandableListView 等价（分组强制展开）+ layoutBottom */
  @Builder
  listContent() {
    Column() {
      List() {
        ForEach(this.groups, (group: TodoSearchSelect, groupIndex: number) => {
          ListItem() {
            this.groupHeader(group)
          }
          ForEach(group.userList, (user: TodoSearchUserListBean, childIndex: number) => {
            ListItem() {
              this.childRow(groupIndex, childIndex, user)
            }
            .onClick(() => {
              this.onChildClick(groupIndex, childIndex, user);
            })
          }, (user: TodoSearchUserListBean, childIndex: number) => 'c_' + this.generation + '_'
            + groupIndex + '_' + childIndex + '_' + this.childKey(groupIndex, childIndex)
            + '_' + (this.selectedKey === this.childKey(groupIndex, childIndex) ? '1' : '0'))
        }, (group: TodoSearchSelect, groupIndex: number) => 'g_' + this.generation + '_' + groupIndex)
      }
      .width('100%')
      .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
      .alignSelf(ItemAlign.Center)
      .padding({ left: this.avoidAreaLeftVp, right: this.avoidAreaRightVp })
      .contentEndOffset(this.keyboardHeightVp)
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .backgroundColor($r('app.color.white'))

      this.bottomBar()
    }
    .width('100%')
    .layoutWeight(1)
  }

  /** mobile_campus_oa_view_todo_search_group：分组标题 15fp #696969 高36 bg#F2F2F2 padH12 */
  @Builder
  groupHeader(group: TodoSearchSelect) {
    Text(group.bmmc)
      .fontSize(15)
      .fontColor('#696969')
      .width('100%')
      .height(36)
      .padding({ left: 12, right: 12 })
      .backgroundColor('#F2F2F2')
      .textAlign(TextAlign.Start)
      .maxLines(1)
  }

  /** mobile_campus_oa_view_todo_search_child：cb20 + 四色首字圆36 + XM 17fp + 细分隔线 */
  @Builder
  childRow(groupIndex: number, childIndex: number, user: TodoSearchUserListBean) {
    Column() {
      Row() {
        this.checkBox(this.selectedKey === this.childKey(groupIndex, childIndex))
        Text(user.XM.length > 0 ? user.XM.substring(0, 1) : '')
          .fontSize(18.5)
          .fontColor($r('app.color.ybg_white'))
          .width(36)
          .height(36)
          .margin({ left: 12 })
          .textAlign(TextAlign.Center)
          .backgroundColor(PERSON_COLORS[childIndex % PERSON_COLORS.length])
          .borderRadius(18)
        Text(user.XM)
          .fontSize(17)
          .fontColor($r('app.color.common_color_1'))
          .margin({ left: 12 })
          .maxLines(1)
          .layoutWeight(1)
      }
      .width('100%')
      .height(60)
      .padding({ left: 12 })
      .alignItems(VerticalAlign.Center)
      .backgroundColor($r('app.color.white'))

      Divider().color($r('app.color.common_color_5')).strokeWidth(0.5).width('100%')
    }
    .width('100%')
    .backgroundColor($r('app.color.white'))
  }

  /** layoutBottom 高49 白底 padL12：已选择：N人 + 确定按钮 80 宽 primary 底白字 */
  @Builder
  bottomBar() {
    Column() {
      Row() {
        Text('已选择：' + this.selectedCount + '人')
          .fontSize(16)
          .fontColor($r('app.color.mobile_campus_primary_color_default'))
        Blank()
        Text('确定')
          .fontSize(17)
          .fontColor($r('app.color.white'))
          .backgroundColor($r('app.color.mobile_campus_primary_color_default'))
          .width(80)
          .height('100%')
          .textAlign(TextAlign.Center)
          .hoverEffect(HoverEffect.Highlight)
          .onClick(() => {
            this.submit();
          })
      }
      .width('100%')
      .height(49)
      .padding({ left: 12 })
      .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
      .alignSelf(ItemAlign.Center)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({
      left: this.avoidAreaLeftVp,
      right: this.avoidAreaRightVp,
      bottom: this.avoidAreaBottomVp
    })
    .backgroundColor($r('app.color.white'))
  }

  /** mobile_campus_oa_todo_cb：复选框 20（选中态实心圆 + ✓） */
  @Builder
  checkBox(checked: boolean) {
    Stack() {
      Circle()
        .width(20)
        .height(20)
        .fill(Color.Transparent)
        .stroke(checked ? $r('app.color.mobile_campus_primary_color_default') : $r('app.color.common_color_3'))
        .strokeWidth(1)
      if (checked) {
        Text('✓')
          .fontSize(12)
          .fontColor($r('app.color.white'))
          .backgroundColor($r('app.color.mobile_campus_primary_color_default'))
          .width(20)
          .height(20)
          .textAlign(TextAlign.Center)
          .borderRadius(10)
      }
    }
    .width(20)
    .height(20)
  }
}
