import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { LoadingView } from '../components/LoadingView';
import { EmptyView } from '../components/EmptyView';
import { ApiService } from '../network/ApiService';
import { LoginSession } from '../network/LoginSession';
import { UserSelectorApi } from '../network/UserSelectorApi';
import { ApiResponse } from '../model/ResponseModel';
import { StaffTagBean, FastSelectTag, SelectorUser, SelectorDepartment,
  UserSelectorTree } from '../model/UserSelectorModel';

/**
 * 通用人员选择器 — 源码级翻译（CommonUserSelectorActivity + 3 个 Fragment）。
 *
 * 源码证据（temp/jadx_final）：
 *   - base/selector/view/CommonUserSelectorActivity.java（705 行）：
 *       标题"发送范围"(:564)、入参 selectorMode/selectorActionType/contextYyid(:686-699)、
 *       e3() 分流(:444-450)：searchSelectedPerson → i3() 已选搜索，否则 c3() → getStaffTag(:420-423)；
 *       c2(EventBus 32) 按 TAG_CODE 切数据源(:584-601)：base→getAllDepartment(contextYYid)、
 *       oaGroup→getOaGroupsInfo、oaRoles→getOaRolesInfo，且三回调均先 n.clear()（切标签清空已选，保真）；
 *       g3() BFS 扁平化(:457-489)、K0() 单选校验/回传(:523-559)、X() 逗号拼接 USERID(:394-411)。
 *   - UserSelectorMainFragment.java（694 行）：快捷标签 getFastSelect2(:434-436)、
 *       按 code 分流(:380-395) last_select/role_teacher/role_student/部门 code 路径(:468-512)、
 *       部门全选与成员勾选(:221-322)、底栏提交确认"是否确定？"(:334-357)、
 *       面包屑 UserIndicatorAdapter(:209-219)、底部"共选择:"点击进已选搜索(:244-260)。
 *   - UserSelectorSearchAllFragment.java（370 行）：本地全量搜索 USERNAME/USERID.contains(:193-203)、
 *       搜索历史最多 10 条本地持久化(:225-233)、提交 K0(list,true)(:130-141)。
 *   - UserSelectorSearchSelectedFragment.java（304 行）：已选中搜索(:157-187)、
 *       点击=标记待移除、提交 K0(list,false)(:133-146)。
 *   - 布局：mobile_campus_base_fragment_user_selector_main.xml / _selector_search_all.xml /
 *       _selector_search_selected.xml / _selector_bottom_view.xml / _item_department_v2.xml /
 *       _item_user_v2.xml / _item_search.xml / _tag_view.xml / _indicator.xml。
 *
 * 结果回传：APK 用 CommonPersonSelectorUtils.l(list) 静态暂存 + onActivityResult(-1) 取 a.i()；
 * HAP 用 AppStorage 'user_selector_result'（JSON 数组 [{USERID,USERNAME,BMMC}]）+ onPageShow 消费。
 */
const MODE_MAIN: string = 'main';
const MODE_SEARCH_ALL: string = 'searchAll';
const MODE_SEARCH_SELECTED: string = 'searchSelected';
const PREFS_NAME: string = 'mobile_campus_common_selector';
const RESULT_KEY: string = 'user_selector_result';
const BLUE: string = '#1B68B7';
const GREY_BG: string = '#F2F2F2';

@Entry
@Component
struct UserSelectorPage {
  @State loading: boolean = true;
  @State failed: boolean = false;
  @State failMsg: string = '';
  @State tags: StaffTagBean[] = [];
  @State activeTagIndex: number = 0;
  @State quickTags: FastSelectTag[] = [];
  @State activeQuickCode: string = '';
  @State pathCodes: string[] = [];
  @State childDepts: SelectorDepartment[] = [];
  @State staffUsers: SelectorUser[] = [];
  @State selectedCount: number = 0;
  @State allChecked: boolean = false;
  @State mode: string = MODE_MAIN;
  @State searchKeyword: string = '';
  @State searchDone: boolean = false;
  @State searchResults: SelectorUser[] = [];
  @State searchChecked: string[] = [];
  @State searchHistory: string[] = [];
  @State removeSet: string[] = [];
  private tree: UserSelectorTree = new UserSelectorTree();
  private rootDept: SelectorDepartment | null = null;
  private singleMode: boolean = false;
  private searchSelectedMode: boolean = false;
  private contextYyid: string = '';
  private preSelectedIds: string[] = [];
  private lastSelectedIds: string = '';

  aboutToAppear(): void {
    this.parseParams();
    this.loadCache();
    this.loadSelector();
  }

  /** 源码 y()(:686-699)：selectorMode/selectorActionType/contextYyid；preSelected 为 APK 静态基线等价 */
  private parseParams(): void {
    const raw: Record<string, Object> | undefined = router.getParams() as Record<string, Object> | undefined;
    if (raw === undefined || raw === null) {
      return;
    }
    this.singleMode = ApiService.pick(raw, ['selectorMode']) === 'singleMode';
    this.searchSelectedMode = ApiService.pick(raw, ['selectorActionType']) === 'searchSelectedPerson';
    this.contextYyid = ApiService.pick(raw, ['contextYyid']);
    const pre: string = ApiService.pick(raw, ['preSelected']);
    if (pre !== '') {
      this.preSelectedIds = this.parsePreSelected(pre);
    }
  }

  private parsePreSelected(json: string): string[] {
    const ids: string[] = [];
    try {
      const parsed: Object = JSON.parse(json) as Object;
      for (const one of ApiService.extractArray(parsed)) {
        const rec: Record<string, Object> = ApiService.asRecord(one);
        const uid: string = ApiService.pick(rec, ['USERID']);
        if (uid !== '') {
          ids.push(uid);
        }
      }
    } catch (error) {
      const err = error as BusinessError;
      ApiService.logError('preSelected parse fail: ' + err.message);
    }
    return ids;
  }

  /** 源码 base.d.b：本地缓存（${userId}historyList / ${userId}lastSelectedUser） */
  private loadCache(): void {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const store = preferences.getPreferencesSync(ctx, { name: PREFS_NAME });
      const uid: string = LoginSession.userId;
      const hist: preferences.ValueType = store.getSync(uid + 'historyList', '');
      this.searchHistory = typeof hist === 'string' ? this.parseStringList(hist as string) : [];
      const last: preferences.ValueType = store.getSync(uid + 'lastSelectedUser', '');
      this.lastSelectedIds = typeof last === 'string' ? last as string : '';
    } catch (error) {
      const err = error as BusinessError;
      ApiService.logError('selector cache read fail: ' + err.message);
    }
  }

  private parseStringList(json: string): string[] {
    const out: string[] = [];
    if (json === '') {
      return out;
    }
    try {
      const parsed: Object = JSON.parse(json) as Object;
      if (Array.isArray(parsed)) {
        for (const one of parsed as Object[]) {
          if (typeof one === 'string') {
            out.push(one as string);
          }
        }
      }
    } catch (error) {
      const err = error as BusinessError;
      ApiService.logError('history parse fail: ' + err.message);
    }
    return out;
  }

  private saveCache(key: string, value: string): void {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const store = preferences.getPreferencesSync(ctx, { name: PREFS_NAME });
      store.putSync(LoginSession.userId + key, value);
      store.flushSync();
    } catch (error) {
      const err = error as BusinessError;
      ApiService.logError('selector cache write fail: ' + err.message);
    }
  }

  /** 源码 e3()/c3()：先 getStaffTag（X0），成功后再 getAllDepartment（T0） */
  private loadSelector(): void {
    this.loading = true;
    this.failed = false;
    UserSelectorApi.getStaffTags()
      .then((tagResp: ApiResponse<StaffTagBean[]>) => {
        if (tagResp.code === 1000) {
          this.loading = false;
          return;
        }
        if (tagResp.code !== 0) {
          this.showFail(tagResp.message);
          return;
        }
        this.tags = tagResp.data;
        this.activeTagIndex = 0;
        this.loadDepartments();
      })
      .catch((error: BusinessError) => {
        this.showFail('网络异常：' + error.message);
      });
  }

  private loadDepartments(): void {
    UserSelectorApi.getDepartments(this.contextYyid)
      .then((resp: ApiResponse<SelectorDepartment>) => {
        if (resp.code === 1000) {
          this.loading = false;
          return;
        }
        if (resp.code !== 0) {
          this.showFail(resp.message);
          return;
        }
        this.applyTree(resp.data);
      })
      .catch((error: BusinessError) => {
        this.showFail('网络异常：' + error.message);
      });
  }

  /** 源码 g3() + a.i 回调：装树、回填基线已选、searchSelectedPerson 直达已选搜索 */
  private applyTree(root: SelectorDepartment): void {
    this.rootDept = root;
    this.tree.load(root);
    this.loading = false;
    if (root.BMDM === '' && root.CHILD.length === 0 && root.STAFF.length === 0) {
      this.showFail('暂无组织架构数据');
      return;
    }
    this.pathCodes = [root.BMDM];
    if (this.searchSelectedMode) {
      for (const id of this.preSelectedIds) {
        const user: SelectorUser | null = this.tree.user(id);
        if (user !== null) {
          this.tree.checkUser(user, true);
        }
      }
      this.refreshCounts();
      this.mode = MODE_SEARCH_SELECTED;
      this.searchResults = this.tree.selectedUsers();
      return;
    }
    this.refreshCounts();
    this.loadQuickTags();
  }

  /** 源码 UserSelectorMainFragment.i2()：getFastSelect2（U0），失败仅隐藏快捷区 */
  private loadQuickTags(): void {
    UserSelectorApi.getFastSelectTags()
      .then((resp: ApiResponse<FastSelectTag[]>) => {
        const list: FastSelectTag[] = resp.code === 0 ? resp.data : [];
        for (const tag of list) {
          if (tag.code === 'last_select') {
            tag.idSet = this.lastSelectedIds;
          }
        }
        this.quickTags = list;
      })
      .catch((error: BusinessError) => {
        ApiService.logError('getFastSelect2 fail: ' + error.message);
        this.quickTags = [];
      });
  }

  private showFail(message: string): void {
    this.loading = false;
    this.failed = true;
    this.failMsg = message === '' ? '网络异常，请稍后重试' : message;
  }

  /** 源码 c2(EventBus 32)：按 TAG_CODE 切数据源，三个回调均 n.clear()（保真：切标签清空已选） */
  private switchTag(index: number): void {
    if (index === this.activeTagIndex || index >= this.tags.length) {
      return;
    }
    this.activeTagIndex = index;
    this.activeQuickCode = '';
    this.loading = true;
    this.failed = false;
    const code: string = this.tags[index].TAG_CODE;
    if (code === 'oaGroup') {
      UserSelectorApi.getOaGroups()
        .then((resp: ApiResponse<SelectorDepartment>) => {
          this.onTagTree(resp);
        })
        .catch((error: BusinessError) => {
          this.showFail('网络异常：' + error.message);
        });
      return;
    }
    if (code === 'oaRoles') {
      UserSelectorApi.getOaRoles()
        .then((resp: ApiResponse<SelectorDepartment>) => {
          this.onTagTree(resp);
        })
        .catch((error: BusinessError) => {
          this.showFail('网络异常：' + error.message);
        });
      return;
    }
    UserSelectorApi.getDepartments(this.contextYyid)
      .then((resp: ApiResponse<SelectorDepartment>) => {
        this.onTagTree(resp);
      })
      .catch((error: BusinessError) => {
        this.showFail('网络异常：' + error.message);
      });
  }

  private onTagTree(resp: ApiResponse<SelectorDepartment>): void {
    if (resp.code === 1000) {
      this.loading = false;
      return;
    }
    if (resp.code !== 0) {
      this.showFail(resp.message);
      return;
    }
    this.tree.clearSelection();
    this.rootDept = resp.data;
    this.tree.load(resp.data);
    this.loading = false;
    this.pathCodes = [resp.data.BMDM];
    this.refreshCounts();
  }

  private refreshCounts(): void {
    this.selectedCount = this.tree.selectedCount();
    const dept: SelectorDepartment | null = this.currentDept();
    this.childDepts = dept === null ? [] : dept.CHILD.slice();
    this.staffUsers = dept === null ? [] : dept.STAFF.slice();
    this.allChecked = dept !== null && this.tree.isAllCheck(dept);
  }

  private currentDept(): SelectorDepartment | null {
    if (this.pathCodes.length === 0) {
      return this.rootDept;
    }
    const code: string = this.pathCodes[this.pathCodes.length - 1];
    if (code === '') {
      return this.rootDept;
    }
    const dept: SelectorDepartment | null = this.tree.dept(code);
    return dept === null ? this.rootDept : dept;
  }

  private deptName(code: string): string {
    if (code === '') {
      return this.rootDept === null ? '' : this.rootDept.BMMC;
    }
    const dept: SelectorDepartment | null = this.tree.dept(code);
    return dept === null ? '' : dept.BMMC;
  }

  /** 源码 UserSelectorAdapter.f.a：部门行点击下钻（面包屑追加） */
  private enterDept(dept: SelectorDepartment): void {
    this.pathCodes = this.pathCodes.concat([dept.BMDM]);
    this.refreshCounts();
  }

  /** 源码 UserIndicatorAdapter.c.a + j(i)：面包屑点击回退到第 i 层 */
  private onBreadcrumb(index: number): void {
    if (index < 0 || index >= this.pathCodes.length - 1) {
      return;
    }
    this.pathCodes = this.pathCodes.slice(0, index + 1);
    this.refreshCounts();
  }

  /** 源码 UserSelectorAdapter.f.c + SelectorDepartment.check(z)：复选框态 = selectedCount>0 */
  private toggleDept(dept: SelectorDepartment): void {
    const checked: boolean = dept.selectedCount > 0;
    this.tree.checkDepartment(dept, !checked, false);
    this.refreshCounts();
  }

  private toggleUser(user: SelectorUser): void {
    this.tree.checkUser(user, !user.isCheck);
    this.refreshCounts();
  }

  private onQuickTag(tag: FastSelectTag): void {
    if (tag.code === 'last_select' && tag.idSet === '') {
      this.toast('没有上次选择数据');
      return;
    }
    this.activeQuickCode = tag.code;
    this.tree.clearSelection();
    if (tag.idSet !== '') {
      this.checkByIds(tag.idSet);
    } else if (tag.code === 'role_teacher' || tag.code === 'role_student') {
      this.checkByRole(tag.code === 'role_student');
    } else {
      this.checkByDeptPath(tag.code, tag.name);
    }
    this.refreshCounts();
  }

  /** 源码 n2()：idSet 逗号分隔，逐个 y1().get(id).check(true) */
  private checkByIds(idSet: string): void {
    for (const id of idSet.split(',')) {
      if (id === '') {
        continue;
      }
      const user: SelectorUser | null = this.tree.user(id);
      if (user !== null) {
        this.tree.checkUser(user, true);
      }
    }
  }

  /** 源码 o2()：role_teacher/role_student 按 isStudent 全量勾选 */
  private checkByRole(student: boolean): void {
    for (const user of this.tree.allUsers()) {
      if (user.isStudent() === student) {
        this.tree.checkUser(user, true);
      }
    }
  }

  /** 源码 m2()：code 为逗号分隔部门路径，自末向前逐级 check(true)；"我的部门" 过滤学生 */
  private checkByDeptPath(code: string, name: string): void {
    const codes: string[] = code.split(',');
    let target: SelectorDepartment | null = null;
    for (let i = codes.length - 1; i >= 0; i--) {
      const dept: SelectorDepartment | null = this.tree.dept(codes[i]);
      if (dept !== null) {
        this.tree.checkDepartment(dept, true, name === '我的部门');
        target = dept;
      }
    }
    if (target !== null) {
      this.applyPath(target);
    }
  }

  /** 源码 q2()：面包屑重建为 root→target 链路 */
  private applyPath(dept: SelectorDepartment): void {
    const chain: string[] = [];
    let code: string = dept.BMDM;
    let guard: number = 0;
    while (guard < 32) {
      chain.unshift(code);
      const cur: SelectorDepartment | null = this.tree.dept(code);
      if (cur === null || cur.parentCode === '') {
        break;
      }
      code = cur.parentCode;
      guard++;
    }
    if (this.rootDept !== null && (chain.length === 0 || chain[0] !== this.rootDept.BMDM)) {
      chain.unshift(this.rootDept.BMDM);
    }
    this.pathCodes = chain;
  }

  private openSearchAll(): void {
    if (this.loading || this.failed) {
      return;
    }
    this.mode = MODE_SEARCH_ALL;
    this.searchKeyword = '';
    this.searchDone = false;
    this.searchResults = [];
    this.searchChecked = [];
  }

  private openSearchSelected(): void {
    if (this.selectedCount === 0) {
      return;
    }
    this.mode = MODE_SEARCH_SELECTED;
    this.searchKeyword = '';
    this.searchDone = false;
    this.searchResults = this.tree.selectedUsers();
    this.removeSet = [];
  }

  private onBackPressed(): void {
    if (this.mode === MODE_MAIN) {
      this.getUIContext().getRouter().back();
      return;
    }
    this.mode = MODE_MAIN;
    this.searchKeyword = '';
    this.searchDone = false;
    this.searchResults = [];
    this.removeSet = [];
    this.refreshCounts();
  }

  /** 源码 d2()/a2()：关键字非空校验 + 本地 contains 过滤（无服务端搜索接口） */
  private doSearch(kind: string, keyword: string): void {
    if (keyword === '') {
      this.toast('关键字不能为空');
      return;
    }
    if (kind === MODE_SEARCH_ALL) {
      this.pushHistory(keyword);
      this.searchResults = this.filterUsers(this.tree.allUsers(), keyword);
    } else {
      this.searchResults = this.filterUsers(this.tree.selectedUsers(), keyword);
    }
    this.searchDone = true;
  }

  private filterUsers(source: SelectorUser[], keyword: string): SelectorUser[] {
    const found: SelectorUser[] = [];
    for (const user of source) {
      if (user.USERNAME.indexOf(keyword) >= 0 || user.USERID.indexOf(keyword) >= 0) {
        found.push(user);
      }
    }
    return found;
  }

  /** 源码 X1()：命中词提到首位、最多 10 条、本地持久化 */
  private pushHistory(keyword: string): void {
    const next: string[] = [];
    next.push(keyword);
    for (const word of this.searchHistory) {
      if (word !== keyword && next.length < 10) {
        next.push(word);
      }
    }
    this.searchHistory = next;
    this.saveCache('historyList', JSON.stringify(next));
  }

  private removeHistory(word: string): void {
    const next: string[] = [];
    for (const one of this.searchHistory) {
      if (one !== word) {
        next.push(one);
      }
    }
    this.searchHistory = next;
    this.saveCache('historyList', JSON.stringify(next));
  }

  private clearHistory(): void {
    this.searchHistory = [];
    this.saveCache('historyList', JSON.stringify([]));
  }

  private applyHistory(word: string): void {
    this.searchKeyword = word;
    this.doSearch(MODE_SEARCH_ALL, word);
  }

  private isSearchChecked(user: SelectorUser, kind: string): boolean {
    if (kind === MODE_SEARCH_ALL) {
      return this.searchChecked.indexOf(user.USERID) >= 0;
    }
    return this.removeSet.indexOf(user.USERID) < 0;
  }

  private toggleSearchUser(user: SelectorUser, kind: string): void {
    if (kind === MODE_SEARCH_ALL) {
      if (this.searchChecked.indexOf(user.USERID) >= 0) {
        this.searchChecked = this.searchChecked.filter((id: string) => id !== user.USERID);
      } else {
        this.searchChecked = this.searchChecked.concat([user.USERID]);
      }
      return;
    }
    if (this.removeSet.indexOf(user.USERID) >= 0) {
      this.removeSet = this.removeSet.filter((id: string) => id !== user.USERID);
    } else {
      this.removeSet = this.removeSet.concat([user.USERID]);
    }
  }

  private allCheckedForSearch(): boolean {
    if (this.searchResults.length === 0) {
      return false;
    }
    for (const user of this.searchResults) {
      if (this.searchChecked.indexOf(user.USERID) < 0) {
        return false;
      }
    }
    return true;
  }

  private allRemoveChecked(): boolean {
    const list: SelectorUser[] = this.tree.selectedUsers();
    if (list.length === 0) {
      return false;
    }
    for (const user of list) {
      if (this.removeSet.indexOf(user.USERID) < 0) {
        return false;
      }
    }
    return true;
  }

  /** 源码 h 监听：当前部门未全选→先清空全部再整部门勾选；已全选→整部门取消 */
  private onBottomAll(kind: string): void {
    if (kind === MODE_SEARCH_ALL) {
      if (this.searchResults.length === 0) {
        return;
      }
      if (this.allCheckedForSearch()) {
        this.searchChecked = [];
        return;
      }
      const ids: string[] = [];
      for (const user of this.searchResults) {
        ids.push(user.USERID);
      }
      this.searchChecked = ids;
      return;
    }
    if (kind === MODE_SEARCH_SELECTED) {
      if (this.allRemoveChecked()) {
        this.removeSet = [];
        return;
      }
      const ids: string[] = [];
      for (const user of this.tree.selectedUsers()) {
        ids.push(user.USERID);
      }
      this.removeSet = ids;
      return;
    }
    const dept: SelectorDepartment | null = this.currentDept();
    if (dept === null) {
      return;
    }
    const checked: boolean = this.allChecked;
    if (!checked) {
      this.tree.clearSelection();
    }
    this.tree.checkDepartment(dept, !checked, false);
    this.refreshCounts();
  }

  private onBottomDone(kind: string): void {
    if (kind === MODE_SEARCH_ALL) {
      this.confirmSearchAll();
      return;
    }
    if (kind === MODE_SEARCH_SELECTED) {
      this.confirmSearchSelected();
      return;
    }
    this.confirmSelection();
  }

  /** 源码 j 点击：未选人 toast"当前未选择任何人"，否则确认弹窗"是否确定？" */
  private confirmSelection(): void {
    if (this.selectedCount === 0) {
      this.toast('当前未选择任何人');
      return;
    }
    if (this.singleMode && this.selectedCount > 1) {
      this.toast('只能选择一个用户');
      return;
    }
    this.confirmDialog('是否确定？', () => {
      this.finishWithSelection();
    });
  }

  /** 源码 UserSelectorSearchAllFragment.f：K0(list,true) 并入已选后 finish */
  private confirmSearchAll(): void {
    if (this.searchChecked.length === 0) {
      this.toast('当前未选择任何人');
      return;
    }
    if (this.singleMode && this.selectedCount + this.searchChecked.length > 1) {
      this.toast('只能选择一个用户');
      return;
    }
    for (const id of this.searchChecked) {
      const user: SelectorUser | null = this.tree.user(id);
      if (user !== null) {
        this.tree.checkUser(user, true);
      }
    }
    this.searchChecked = [];
    this.refreshCounts();
    this.finishWithSelection();
  }

  /** 源码 UserSelectorSearchSelectedFragment.e：K0(list,false) 从已选移除后 finish */
  private confirmSearchSelected(): void {
    for (const id of this.removeSet) {
      const user: SelectorUser | null = this.tree.user(id);
      if (user !== null) {
        this.tree.checkUser(user, false);
      }
    }
    this.removeSet = [];
    this.refreshCounts();
    this.finishWithSelection();
  }

  /** 源码 K0()(:523-559)：回传名单（等价 CommonPersonSelectorUtils.l(list) + setResult(-1) + finish） */
  private finishWithSelection(): void {
    const list: SelectorUser[] = this.tree.selectedUsers();
    const rows: Record<string, string>[] = [];
    const ids: string[] = [];
    for (const user of list) {
      const rec: Record<string, string> = {
        'USERID': user.USERID,
        'USERNAME': user.USERNAME,
        'BMMC': user.getBMMC()
      };
      rows.push(rec);
      ids.push(user.USERID);
    }
    this.saveCache('lastSelectedUser', ids.join(','));
    this.lastSelectedIds = ids.join(',');
    AppStorage.setOrCreate<string>(RESULT_KEY, JSON.stringify(rows));
    this.getUIContext().getRouter().back();
  }

  private showQuickArea(): boolean {
    if (this.quickTags.length === 0) {
      return false;
    }
    const code: string = this.activeTagIndex < this.tags.length ? this.tags[this.activeTagIndex].TAG_CODE : 'base';
    return code === 'base';
  }

  private initialOf(user: SelectorUser): string {
    return user.USERNAME === '' ? '' : user.USERNAME.substring(0, 1);
  }

  private avatarColor(index: number): string {
    const colors: string[] = ['#92D860', '#FF8080', '#FFD11F', '#97D0F2'];
    return colors[index % 4];
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  /** 源码 dialog.h（"是否确定？"） */
  private confirmDialog(message: string, onSure: () => void): void {
    this.getUIContext().showAlertDialog({
      title: '',
      message: message,
      primaryButton: {
        value: '取消',
        action: (): void => {
        }
      },
      secondaryButton: {
        value: '确定',
        fontColor: BLUE,
        action: (): void => {
          onSure();
        }
      }
    });
  }

  build() {
    Column() {
      TitleBar({
        title: '发送范围',
        showBack: true,
        rightIcon: this.mode === MODE_MAIN ? $r('app.media.mobile_campus_base_search') : null,
        onRightClick: () => {
          this.openSearchAll();
        },
        onBack: () => {
          this.onBackPressed();
        }
      })
      if (this.mode === MODE_MAIN) {
        this.mainContent()
      } else if (this.mode === MODE_SEARCH_ALL) {
        this.searchAllContent()
      } else {
        this.searchSelectedContent()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.white'))
  }

  @Builder
  mainContent() {
    if (this.loading) {
      Column() {
        LoadingView()
      }
      .width('100%')
      .layoutWeight(1)
    } else if (this.failed) {
      Column() {
        EmptyView({ tipText: this.failMsg })
      }
      .width('100%')
      .layoutWeight(1)
    } else {
      this.quickSelectArea()
      this.tagBar()
      this.breadcrumbBar()
      this.deptUserList()
      this.bottomBar(this.selectedCount, this.allChecked, MODE_MAIN)
    }
  }

  /** 源码 llTopLayout（tv_text"快速选择" + fl_quick_tags）：仅 TAG_CODE=base 且快捷标签非空显示 */
  @Builder
  quickSelectArea() {
    if (this.showQuickArea()) {
      Column() {
        Text('快速选择')
          .fontSize(14)
          .fontColor('#666666')
          .margin({ left: 8, top: 10 })
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.quickTags, (tag: FastSelectTag) => {
            Text(tag.name)
              .fontSize(14)
              .fontColor(this.activeQuickCode === tag.code ? '#FFFFFF' : '#4D4D4D')
              .backgroundColor(this.activeQuickCode === tag.code ? BLUE : GREY_BG)
              .borderRadius(3)
              .padding({ left: 14, right: 14, top: 6, bottom: 6 })
              .margin({ right: 12, top: 15 })
              .onClick(() => {
                this.onQuickTag(tag);
              })
          }, (tag: FastSelectTag) => tag.code)
        }
        .width('100%')
        .padding({ left: 8, right: 8 })
        Row()
          .width('100%')
          .height(12)
          .backgroundColor(GREY_BG)
          .margin({ top: 10 })
      }
      .width('100%')
    }
  }

  /** 源码 mTabLayout（CommonTabLayout + StaffTagBean，选中蓝字 + 3vp 下划线） */
  @Builder
  tagBar() {
    if (this.tags.length > 0) {
      Scroll() {
        Row() {
          ForEach(this.tags, (tag: StaffTagBean, index: number) => {
            Column() {
              Text(tag.TAG_NAME)
                .fontSize(14)
                .fontColor(index === this.activeTagIndex ? BLUE : '#333333')
              Row()
                .width(41)
                .height(1.5)
                .backgroundColor(index === this.activeTagIndex ? BLUE : '#FFFFFF')
                .margin({ top: 6 })
            }
            .height(46)
            .padding({ left: 16, right: 16 })
            .justifyContent(FlexAlign.Center)
            .onClick(() => {
              this.switchTag(index);
            })
          }, (tag: StaffTagBean, index: number) => tag.TAG_CODE + '#' + index)
        }
      }
      .width('100%')
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
    }
  }

  /** 源码 rv_path（UserIndicatorAdapter）：部门图标 + 面包屑 + "下一步"箭头 */
  @Builder
  breadcrumbBar() {
    Row() {
      Image($r('app.media.mobile_campus_base_structure'))
        .width(16)
        .height(16)
        .margin({ left: 8 })
      Scroll() {
        Row() {
          ForEach(this.pathCodes, (code: string, index: number) => {
            Row() {
              Text(this.deptName(code))
                .fontSize(16)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .fontColor(index === this.pathCodes.length - 1 ? '#333333' : BLUE)
              if (index !== this.pathCodes.length - 1) {
                Image($r('app.media.mobile_campus_base_next'))
                  .width(12)
                  .height(12)
                  .margin({ left: 8 })
              }
            }
            .margin({ right: 8 })
            .onClick(() => {
              this.onBreadcrumb(index);
            })
          }, (code: string, index: number) => code + '#' + index)
        }
      }
      .layoutWeight(1)
      .margin({ left: 8, right: 8 })
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height(50)
    .alignItems(VerticalAlign.Center)
  }

  /** 源码 rv_selector（UserSelectorAdapter）：CHILD 部门在前、STAFF 人员在后 */
  @Builder
  deptUserList() {
    if (this.childDepts.length === 0 && this.staffUsers.length === 0) {
      Column() {
        EmptyView({ tipText: '该部门暂无人员' })
      }
      .width('100%')
      .layoutWeight(1)
    } else {
      List() {
        ForEach(this.childDepts, (dept: SelectorDepartment) => {
          ListItem() {
            this.deptRow(dept)
          }
        }, (dept: SelectorDepartment) => dept.BMDM + '#' + dept.selectedCount + '#' + dept.totalUserCount)
        ForEach(this.staffUsers, (user: SelectorUser, index: number) => {
          ListItem() {
            this.userRow(user, index)
          }
        }, (user: SelectorUser, index: number) => user.USERID + '#' + (user.isCheck ? '1' : '0'))
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
  }

  /** 源码 mobile_campus_base_item_department_v2.xml（100dip=50vp） */
  @Builder
  deptRow(dept: SelectorDepartment) {
    Row() {
      Image($r('app.media.mobile_campus_base_structure_line'))
        .width(20)
        .height(20)
        .margin({ left: 8 })
      Text(dept.BMMC)
        .fontSize(16)
        .fontColor('#333333')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
        .margin({ left: 12 })
        .onClick(() => {
          this.enterDept(dept);
        })
      if (dept.selectedCount > 0) {
        Text('已选择' + dept.selectedCount + '人')
          .fontSize(13)
          .fontColor(BLUE)
          .margin({ right: 8 })
      }
      Column() {
        this.checkBoxMark(dept.selectedCount > 0)
      }
      .height(50)
      .padding({ left: 8, right: 8 })
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        this.toggleDept(dept);
      })
    }
    .width('100%')
    .height(50)
    .alignItems(VerticalAlign.Center)
  }

  /** 源码 mobile_campus_base_item_user_v2.xml（112dip=56vp，首字圆形头像四色轮换） */
  @Builder
  userRow(user: SelectorUser, index: number) {
    Row() {
      Text(this.initialOf(user))
        .fontSize(18.5)
        .fontColor($r('app.color.white'))
        .width(36)
        .height(36)
        .textAlign(TextAlign.Center)
        .borderRadius(18)
        .backgroundColor(this.avatarColor(index))
      Text(user.USERNAME)
        .fontSize(16)
        .fontColor('#333333')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
        .margin({ left: 12 })
      this.checkBoxMark(user.isCheck)
    }
    .width('100%')
    .height(56)
    .padding({ left: 8, right: 8 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.toggleUser(user);
    })
  }

  /** 源码 mobile_campus_base_selector_cb.xml（mobile_campus_base_chosen / _chose） */
  @Builder
  checkBoxMark(checked: boolean) {
    if (checked) {
      Image($r('app.media.mobile_campus_base_chosen'))
        .width(14)
        .height(14)
    } else {
      Image($r('app.media.mobile_campus_base_chose'))
        .width(14)
        .height(14)
    }
  }

  /** 源码 mobile_campus_base_selector_bottom_view.xml（96dip=48vp） */
  @Builder
  bottomBar(count: number, checked: boolean, kind: string) {
    Row() {
      Text('共选择:')
        .fontSize(16)
        .fontColor('#999999')
        .margin({ left: 16 })
      Text(count + '人')
        .fontSize(16)
        .fontColor(BLUE)
        .layoutWeight(1)
        .margin({ left: 8 })
        .onClick(() => {
          if (kind === MODE_MAIN) {
            this.openSearchSelected();
          }
        })
      Row() {
        this.checkBoxMark(checked)
        Text('全选')
          .fontSize(16)
          .fontColor('#999999')
          .margin({ left: 8 })
      }
      .height(48)
      .padding({ left: 8, right: 8 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.onBottomAll(kind);
      })
      Text('完成')
        .fontSize(17)
        .fontColor(count > 0 ? $r('app.color.white') : $r('app.color.common_color_3'))
        .textAlign(TextAlign.Center)
        .backgroundColor(count > 0 ? $r('app.color.mobile_campus_primary_color_default')
          : $r('app.color.common_color_36'))
        .width(120)
        .height(48)
        .onClick(() => {
          this.onBottomDone(kind);
        })
    }
    .width('100%')
    .height(48)
    .alignItems(VerticalAlign.Center)
  }

  /** 源码 mobile_campus_fragment_selector_search_all.xml：搜索框 + 历史/结果 + 底栏 */
  @Builder
  searchAllContent() {
    this.searchBar('输入姓名、学号、工号搜索...', MODE_SEARCH_ALL)
    if (!this.searchDone) {
      if (this.searchHistory.length === 0) {
        Column() {
          EmptyView({ tipText: '暂无搜索历史' })
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        this.historyList()
      }
    } else if (this.searchResults.length === 0) {
      Column() {
        EmptyView({ tipText: '暂无搜索结果' })
      }
      .width('100%')
      .layoutWeight(1)
    } else {
      this.searchResultList(MODE_SEARCH_ALL)
      this.bottomBar(this.searchChecked.length, this.allCheckedForSearch(), MODE_SEARCH_ALL)
    }
  }

  @Builder
  searchSelectedContent() {
    this.searchBar('输入姓名、学号、工号搜索...', MODE_SEARCH_SELECTED)
    if (this.searchResults.length === 0) {
      Column() {
        EmptyView({ tipText: '暂无已选人员' })
      }
      .width('100%')
      .layoutWeight(1)
    } else {
      this.searchResultList(MODE_SEARCH_SELECTED)
    }
    this.bottomBar(this.selectedCount - this.removeSet.length, this.allRemoveChecked(),
      MODE_SEARCH_SELECTED)
  }

  /** 源码 cet_search（ClearableEditText 32dip 圆角灰底 + 搜索图标） */
  @Builder
  searchBar(hint: string, kind: string) {
    Column() {
      Row() {
        Row() {
          Image($r('app.media.search_b'))
            .width(16)
            .height(16)
            .margin({ left: 8, right: 9 })
          TextInput({ placeholder: hint, text: this.searchKeyword })
            .fontSize(14)
            .fontColor('#333333')
            .placeholderColor('#B5B5B5')
            .placeholderFont({ size: 14 })
            .backgroundColor(Color.Transparent)
            .padding({ left: 0, right: 8 })
            .height('100%')
            .layoutWeight(1)
            .enterKeyType(EnterKeyType.Search)
            .onChange((value: string) => {
              this.searchKeyword = value;
              if (value === '') {
                this.searchDone = false;
                this.searchResults = kind === MODE_SEARCH_SELECTED ? this.tree.selectedUsers() : [];
              }
            })
            .onSubmit(() => {
              this.doSearch(kind, this.searchKeyword.trim());
            })
        }
        .layoutWeight(1)
        .height(32)
        .margin({ left: 8 })
        .borderRadius(8)
        .backgroundColor(GREY_BG)
        .alignItems(VerticalAlign.Center)
        Text('搜索')
          .fontSize(16)
          .fontColor(BLUE)
          .margin({ left: 12, right: 12 })
          .onClick(() => {
            this.doSearch(kind, this.searchKeyword.trim());
          })
      }
      .width('100%')
      .height(56)
      .alignItems(VerticalAlign.Center)
      Row()
        .width('100%')
        .height(8)
        .backgroundColor(GREY_BG)
    }
    .width('100%')
  }

  /** 源码 Z1()：历史搜索头 + SelectorSearchCacheAdapter 列表 + "清空搜索记录" */
  @Builder
  historyList() {
    Column() {
      Row() {
        Text('历史搜索')
          .fontSize(13)
          .fontColor('#696969')
      }
      .width('100%')
      .height(32)
      .padding({ left: 12 })
      .alignItems(VerticalAlign.Center)
      Row()
        .width('100%')
        .height(0.5)
        .backgroundColor(GREY_BG)
      List() {
        ForEach(this.searchHistory, (word: string) => {
          ListItem() {
            Row() {
              Text(word)
                .fontSize(16)
                .fontColor('#333333')
                .maxLines(1)
                .layoutWeight(1)
              Image($r('app.media.mobile_campus_base_close_g'))
                .width(20)
                .height(20)
                .onClick(() => {
                  this.removeHistory(word);
                })
            }
            .width('100%')
            .height(48)
            .padding({ left: 12, right: 12 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.applyHistory(word);
            })
          }
        }, (word: string) => word)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      Text('清空搜索记录')
        .fontSize(13)
        .fontColor('#696969')
        .margin({ top: 15, bottom: 15 })
        .onClick(() => {
          this.clearHistory();
        })
    }
    .width('100%')
    .layoutWeight(1)
  }

  /** 源码 mobile_campus_base_item_search.xml：姓名 + 部门 + 复选框 */
  @Builder
  searchResultList(kind: string) {
    List() {
      ForEach(this.searchResults, (user: SelectorUser) => {
        ListItem() {
          Row() {
            Text(user.USERNAME)
              .fontSize(16)
              .fontColor('#333333')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            Text(user.getBMMC())
              .fontSize(16)
              .fontColor('#999999')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(3)
              .margin({ left: 16 })
            Column() {
              this.checkBoxMark(this.isSearchChecked(user, kind))
            }
            .padding({ left: 8 })
          }
          .width('100%')
          .height(56)
          .padding({ left: 12, right: 12 })
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.toggleSearchUser(user, kind);
          })
        }
      }, (user: SelectorUser) => user.USERID + '#' + (this.isSearchChecked(user, kind) ? '1' : '0'))
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }
}
