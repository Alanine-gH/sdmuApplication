/**
 * 通用人员选择器实体 + 选择树 — 1:1 对应 APK（com.lysoft.android.lyyd.base.*）。
 *
 * 源码证据：
 *   - base/bean/StaffTagBean.java：TAG_CODE / TAG_NAME（服务端下发选择器标签页）。
 *   - base/selector/bean/FastSelectTag.java：public String code / idSet / name（快捷选择标签）。
 *   - base/selector/bean/SelectorUser.java：USERID / USERNAME / id / isCheck；
 *       isStudent() = "2".equals(parent.TYPE)；getBMMC() = parent.BMMC。
 *   - base/selector/bean/SelectorDepartment.java：BMDM / BMMC / TYPE / CHILD / STAFF / totalUserCount，
 *       calculateUserCount()（自身 STAFF + 子部门 totalUserCount 累加）、isAllCheck()（selectedCount>=totalUserCount）。
 *   - base/i/a/a.java + base/i/a/b.java：AbstractChild.parent / AbstractParent.selectedCount 沿父链增减。
 *   - base/selector/view/CommonUserSelectorActivity.java:457-489 g3()：BFS 扁平化 + setParent + 计数。
 *
 * ArkTS 约束：APK 用对象互引用（parent 指针）实现计数上浮；此处改为 parentCode + 部门索引表，
 * 语义等价（沿 parentCode 链逐级 ±1），避免 ArkTS 循环引用与深度递归。
 */

/** 源码 base.bean.StaffTagBean：标签页（TAG_CODE 决定数据源：base/oaGroup/oaRoles） */
export class StaffTagBean {
  TAG_CODE: string;
  TAG_NAME: string;

  constructor(code: string, name: string) {
    this.TAG_CODE = code;
    this.TAG_NAME = name;
  }
}

/** 源码 base.selector.bean.FastSelectTag：快捷选择标签（last_select / role_teacher / role_student / 部门 code 路径） */
export class FastSelectTag {
  code: string;
  idSet: string;
  name: string;

  constructor(code: string, name: string) {
    this.code = code;
    this.name = name;
    this.idSet = '';
  }
}

/** 源码 base.selector.bean.SelectorUser（parent 指针拆为 parentCode/parentName/parentType 三字段） */
export class SelectorUser {
  USERID: string;
  USERNAME: string;
  id: number;
  isCheck: boolean;
  parentCode: string;
  parentName: string;
  parentType: string;

  constructor(userId: string, userName: string) {
    this.USERID = userId;
    this.USERNAME = userName;
    this.id = 0;
    this.isCheck = false;
    this.parentCode = '';
    this.parentName = '';
    this.parentType = '';
  }

  /** 源码 SelectorUser.isStudent()："2".equals(parent.TYPE) */
  isStudent(): boolean {
    return this.parentType === '2';
  }

  /** 源码 SelectorUser.getBMMC()：((SelectorDepartment) getParent()).BMMC */
  getBMMC(): string {
    return this.parentName;
  }
}

/** 源码 base.selector.bean.SelectorDepartment */
export class SelectorDepartment {
  BMDM: string;
  BMMC: string;
  TYPE: string;
  CHILD: SelectorDepartment[];
  STAFF: SelectorUser[];
  parentCode: string;
  totalUserCount: number;
  selectedCount: number;

  constructor(bmdm: string, bmmc: string, type: string) {
    this.BMDM = bmdm;
    this.BMMC = bmmc;
    this.TYPE = type;
    this.CHILD = [];
    this.STAFF = [];
    this.parentCode = '';
    this.totalUserCount = 0;
    this.selectedCount = 0;
  }
}

/**
 * 选择树：CommonUserSelectorActivity 的 l（USERID→user）/ m（BMDM→dept）/ n（已选集合）三容器的等价实现。
 */
export class UserSelectorTree {
  root: SelectorDepartment | null = null;
  private depts: Map<string, SelectorDepartment> = new Map();
  private users: Map<string, SelectorUser> = new Map();
  private flat: SelectorUser[] = [];

  /**
   * 源码 g3()（CommonUserSelectorActivity.java:457-489）：
   * BFS 建立 dept 索引、回填 STAFF 的 parent、末尾 calculateUserCount() 自底向上汇总人数。
   */
  load(root: SelectorDepartment): void {
    this.root = root;
    this.depts.clear();
    this.users.clear();
    this.flat = [];
    const visited: SelectorDepartment[] = [];
    const queue: SelectorDepartment[] = [];
    queue.push(root);
    let guard: number = 0;
    while (queue.length > 0 && guard < 20000) {
      const dept: SelectorDepartment | undefined = queue.shift();
      if (dept === undefined) {
        break;
      }
      guard++;
      if (dept.BMDM !== '') {
        this.depts.set(dept.BMDM, dept);
      }
      visited.push(dept);
      for (const staff of dept.STAFF) {
        staff.parentCode = dept.BMDM;
        staff.parentName = dept.BMMC;
        staff.parentType = dept.TYPE;
        this.users.set(staff.USERID, staff);
        this.flat.push(staff);
      }
      for (const child of dept.CHILD) {
        child.parentCode = dept.BMDM;
        queue.push(child);
      }
    }
    // 源码 calculateUserCount()：子部门 totalUserCount 已就绪后自底向上汇总（逆 BFS 序）
    for (let i = visited.length - 1; i >= 0; i--) {
      const dept: SelectorDepartment = visited[i];
      let count: number = dept.STAFF.length;
      for (const child of dept.CHILD) {
        count = count + child.totalUserCount;
      }
      dept.totalUserCount = count;
      dept.selectedCount = 0;
    }
  }

  /** 源码 m（Map<String, SelectorDepartment>）取部门 */
  dept(code: string): SelectorDepartment | null {
    const found: SelectorDepartment | undefined = this.depts.get(code);
    return found === undefined ? null : found;
  }

  /** 源码 l（Map<String, SelectorUser>）取人员 */
  user(userId: string): SelectorUser | null {
    const found: SelectorUser | undefined = this.users.get(userId);
    return found === undefined ? null : found;
  }

  /** 源码 y1()：全量人员（搜索用） */
  allUsers(): SelectorUser[] {
    return this.flat.slice();
  }

  /** 源码 t1()：已选集合（按树遍历顺序，保证列表稳定） */
  selectedUsers(): SelectorUser[] {
    const list: SelectorUser[] = [];
    for (const user of this.flat) {
      if (user.isCheck) {
        list.push(user);
      }
    }
    return list;
  }

  /** 源码 n.size() */
  selectedCount(): number {
    let count: number = 0;
    for (const user of this.flat) {
      if (user.isCheck) {
        count++;
      }
    }
    return count;
  }

  /**
   * 源码 SelectorUser.check(z)（SelectorUser.java:36-46）：
   * 状态变化时沿 parent 链 increaseSelectedCount/decreaseSelectedCount。
   */
  checkUser(user: SelectorUser, checked: boolean): void {
    if (user.isCheck === checked) {
      return;
    }
    user.isCheck = checked;
    const delta: number = checked ? 1 : -1;
    let code: string = user.parentCode;
    let guard: number = 0;
    while (code !== '' && guard < 32) {
      const parent: SelectorDepartment | undefined = this.depts.get(code);
      if (parent === undefined) {
        break;
      }
      parent.selectedCount = parent.selectedCount + delta;
      code = parent.parentCode;
      guard++;
    }
  }

  /**
   * 源码 SelectorDepartment.check(z, filter)（SelectorDepartment.java:23-42）：
   * 先本部门 STAFF 再递归 CHILD；teacherOnly 对应源码 "我的部门" 的 b.a 过滤器（过滤学生）。
   */
  checkDepartment(dept: SelectorDepartment, checked: boolean, teacherOnly: boolean): void {
    for (const staff of dept.STAFF) {
      if (teacherOnly && staff.isStudent()) {
        continue;
      }
      this.checkUser(staff, checked);
    }
    for (const child of dept.CHILD) {
      this.checkDepartment(child, checked, teacherOnly);
    }
  }

  /** 源码 f2()：清空全部已选 */
  clearSelection(): void {
    for (const user of this.flat) {
      if (user.isCheck) {
        this.checkUser(user, false);
      }
    }
  }

  /** 源码 isAllCheck()：selectedCount >= totalUserCount（空部门不下发"全选"态，避免误显示） */
  isAllCheck(dept: SelectorDepartment): boolean {
    return dept.totalUserCount > 0 && dept.selectedCount >= dept.totalUserCount;
  }
}
