/**
 * 待办人员搜索选择页实体 — task-20 源码 1:1。
 *
 * 源码证据：
 *   - com.lysoft.android.lyyd.oa.selector.entity.SearchSelect（SearchSelect.java:7-17）：
 *       public String bmdm; public String bmmc; public List<UserListBean> userList;
 *       UserListBean { public String BMDM; BMMC; GH; XM; }
 *   - com.lysoft.android.lyyd.base.bean.SubDepartment.ResultDataBean（SubDepartment.java:13-31）：
 *       表格回传仅需 TYPE/GH/XM/BMDM/BMMC 五个字段（TodoSearchPersonSelectedActivity.Q2 行 132-145）。
 */

/** SearchSelect.UserListBean（子项行：GH 工号 / XM 姓名 / BMDM 部门代码 / BMMC 部门名称） */
export class TodoSearchUserListBean {
  GH: string = '';
  XM: string = '';
  BMDM: string = '';
  BMMC: string = '';
}

/** SearchSelect（分组：bmdm/bmmc 小写字段按 Gson 字段名 1:1） */
export class TodoSearchSelect {
  bmdm: string = '';
  bmmc: string = '';
  userList: TodoSearchUserListBean[] = [];
}

/** SubDepartment.ResultDataBean 子集：搜索页确定回传的 TYPE=1 人员项 */
export class TodoPersonResultBean {
  TYPE: string = '1';
  GH: string = '';
  XM: string = '';
  BMDM: string = '';
  BMMC: string = '';

  /** 源码 Q2() 行 136-142：TYPE 固定 "1"，其余四字段取所选子项 */
  static fromUser(user: TodoSearchUserListBean): TodoPersonResultBean {
    const bean: TodoPersonResultBean = new TodoPersonResultBean();
    bean.TYPE = '1';
    bean.GH = user.GH;
    bean.XM = user.XM;
    bean.BMDM = user.BMDM;
    bean.BMMC = user.BMMC;
    return bean;
  }

  /** AppStorage 管道 JSON 行（字段名与 OaSubDeptUser.fromRecord / Parcelable 字段一致） */
  toRecord(): Record<string, Object> {
    return {
      'TYPE': this.TYPE,
      'GH': this.GH,
      'XM': this.XM,
      'BMDM': this.BMDM,
      'BMMC': this.BMMC
    };
  }
}
