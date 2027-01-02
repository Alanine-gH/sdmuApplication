import { OaTodoRow, OaWorkApplyAttach, OaWorkApplyFlowNode } from './OaTodoModel';

/**
 * 待办详情模型 — 逐字段翻译 TodoDetailActivity（oa/todo/view/TodoDetailActivity.java，949 行）消费的数据体：
 *   - TodoDetailField  ← TodoDetail.FormFieldConfigListBean（base/FormEntity）+ fileList
 *       证据：oa/todo/entity/TodoDetail.java；widget/c.java L152-162（fileList 与 fieldValue 合并展示）
 *   - TodoDetailData   ← TodoDetail.java {formFieldConfigList, itemBasicInfoMap, processFlowDocList, bpmAttachList}
 *   - TodoFlowRow      ← widget/ProcedureLayout.p() 行渲染（TimelineLayout 节点）
 *   - TodoDetailSwitch ← SystemSwitch.Oa_switch.oa_circulate（TodoDetailActivity.L3 L821-827 传阅门槛）
 * 展示规则（show 模式 = widget/a.java d(t)→m(t)，详情页 G3 L663-706 全部调用 d()）全部来源反编译源码。
 */

/** 路由入参 — TodoDetailActivity.y(Intent) L914-948 的 bundle{type, bean(RowsBean), mainBean, appInfo} 扁平化 */
export interface TodoDetailNavParams {
  type: string;
  docUnid: string;
  processId: string;
  subject: string;
  hj: string;
  startTime: string;
  addName: string;
  nodeName: string;
  currentnodeid: string;
  authorCn: string;
}

/** select fieldRule 数组项 [{id, text}]（widget/o.java L114 `k.i(str, Entity.class)`） */
export class TodoOption {
  id: string = '';
  text: string = '';
}

/** 附件展示条目（BpmAttachListBean / AttachmentEntity；local=fieldValue 本地路径拆出项，c.java L155-162） */
export class TodoDetailFileItem {
  name: string = '';
  size: string = '';
  url: string = '';
  local: boolean = false;
}

/** TodoDetail.FormFieldConfigListBean（= base/FormEntity + fileList） */
export class TodoDetailField {
  fieldAnotherValue: string = '';
  fieldCheck: string = '';
  fieldDataDetail: string = '';
  fieldName: string = '';
  fieldNullable: string = '';
  fieldNumber: number = 0;
  fieldReadOnly: string = '';
  fieldRemark: string = '';
  fieldRule: string = '';
  fieldScreenName: string = '';
  fieldTextColor: string = '';
  fieldType: string = '';
  fieldValue: string = '';
  sortKey: string = '';
  wfOrUnid: string = '';
  /** 服务端附件（FormEntity.fileList）；由 network 层解析后回填 */
  fileList: OaWorkApplyAttach[] = [];

  static fromRecord(rec: Record<string, Object>): TodoDetailField {
    const f: TodoDetailField = new TodoDetailField();
    const keys: string[] = ['fieldAnotherValue', 'fieldCheck', 'fieldDataDetail', 'fieldName', 'fieldNullable',
      'fieldReadOnly', 'fieldRemark', 'fieldRule', 'fieldScreenName', 'fieldTextColor', 'fieldType',
      'fieldValue', 'sortKey', 'wfOrUnid'];
    for (const key of keys) {
      const v: Object = rec[key];
      let value: string = '';
      if (typeof v === 'string') {
        value = v as string;
      } else if (typeof v === 'number') {
        value = String(v as number);
      }
      f.setStr(key, value);
    }
    const vNum: Object = rec['fieldNumber'];
    if (typeof vNum === 'number') {
      f.fieldNumber = vNum as number;
    } else if (typeof vNum === 'string') {
      const n: number = Number(vNum as string);
      f.fieldNumber = Number.isNaN(n) ? 0 : n;
    }
    return f;
  }

  private setStr(key: string, value: string): void {
    if (key === 'fieldAnotherValue') { this.fieldAnotherValue = value; } else if (key === 'fieldCheck') { this.fieldCheck = value; }
    else if (key === 'fieldDataDetail') { this.fieldDataDetail = value; } else if (key === 'fieldName') { this.fieldName = value; }
    else if (key === 'fieldNullable') { this.fieldNullable = value; } else if (key === 'fieldReadOnly') { this.fieldReadOnly = value; }
    else if (key === 'fieldRemark') { this.fieldRemark = value; } else if (key === 'fieldRule') { this.fieldRule = value; }
    else if (key === 'fieldScreenName') { this.fieldScreenName = value; } else if (key === 'fieldTextColor') { this.fieldTextColor = value; }
    else if (key === 'fieldType') { this.fieldType = value; } else if (key === 'fieldValue') { this.fieldValue = value; }
    else if (key === 'sortKey') { this.sortKey = value; } else if (key === 'wfOrUnid') { this.wfOrUnid = value; }
  }
}

/** TodoDetail.java 全文对应（4 个集合） */
export class TodoDetailData {
  formFieldConfigList: TodoDetailField[] = [];
  itemBasicInfoMap: OaTodoRow = new OaTodoRow();
  processFlowDocList: OaWorkApplyFlowNode[] = [];
  bpmAttachList: OaWorkApplyAttach[] = [];
}

/** SystemSwitch.Oa_switch（L3 L821-827：oa_circulate=="1" 且 type=dy/yy 才显示传阅） */
export class TodoDetailSwitch {
  oaCirculate: string = '';
}

/** TimelineLayout 节点行（ProcedureLayout.p() + TodoDetailActivity.H3 L723-740 修补后的渲染结果） */
export class TodoFlowRow {
  nodeName: string = '';
  userName: string = '';
  career: string = '';
  remark: string = '';
  date: string = '';
  current: boolean = false;
}

/** 详情页只读渲染规则（widget 各类 m() 实现 + TodoDetailActivity 按钮可见性规则） */
export class TodoDetailView {
  /** ITagManager.STATUS_TRUE == "true" */
  static isTrue(value: string): boolean {
    return value === 'true';
  }

  static isPicker(fieldType: string): boolean {
    return fieldType === 'singleUserPicker' || fieldType === 'multiUserPicker' ||
      fieldType === 'singleDeptPicker' || fieldType === 'multiDeptPicker' || fieldType === 'docNumberPicker';
  }

  /** G3 L663-706 已处理的控件类型（其余「输出不处理的数据」只记日志不渲染） */
  static isRenderable(fieldType: string): boolean {
    if (fieldType === 'input' || fieldType === 'file' || fieldType === 'select' || fieldType === 'checkbox') {
      return true;
    }
    if (fieldType === 'radio' || fieldType === 'date' || fieldType === 'textarea') {
      return true;
    }
    return TodoDetailView.isPicker(fieldType);
  }

  /** select 规则数组 [{id,text}]（widget/o.java e() L114） */
  static selectOptions(fieldRule: string): TodoOption[] {
    const out: TodoOption[] = [];
    if (fieldRule === '') {
      return out;
    }
    try {
      const parsed: Object = JSON.parse(fieldRule) as Object;
      if (!Array.isArray(parsed)) {
        return out;
      }
      for (const one of parsed as Object[]) {
        const rec: Record<string, Object> = one as Record<string, Object>;
        const opt: TodoOption = new TodoOption();
        opt.id = TodoDetailView.strOf(rec, 'id');
        opt.text = TodoDetailView.strOf(rec, 'text');
        out.push(opt);
      }
    } catch (error) {
      return out;
    }
    return out;
  }

  /** checkbox / radio 规则对象 {id:text}（widget/d.java s() L114-129、RadioBoxLayout.e() L137-141） */
  static mapOptions(fieldRule: string): TodoOption[] {
    const out: TodoOption[] = [];
    if (fieldRule === '') {
      return out;
    }
    try {
      const rec: Record<string, Object> = JSON.parse(fieldRule) as Record<string, Object>;
      for (const key of Object.keys(rec)) {
        const v: Object = rec[key];
        const opt: TodoOption = new TodoOption();
        opt.id = key;
        opt.text = typeof v === 'string' ? (v as string) : String(v);
        out.push(opt);
      }
    } catch (error) {
      return out;
    }
    return out;
  }

  /** select 展示值：命中 id 的 text，未命中空串（o.java m() L200-214） */
  static selectText(field: TodoDetailField): string {
    const opts: TodoOption[] = TodoDetailView.selectOptions(field.fieldRule);
    for (const opt of opts) {
      if (opt.id === field.fieldValue) {
        return opt.text;
      }
    }
    return '';
  }

  /** radio 展示值：命中 text.trim()，未命中 "---"（RadioBoxLayout.m() L192-209） */
  static radioText(field: TodoDetailField): string {
    if (field.fieldValue === '') {
      return '---';
    }
    const opts: TodoOption[] = TodoDetailView.mapOptions(field.fieldRule);
    for (const opt of opts) {
      if (opt.id === field.fieldValue) {
        return opt.text.trim() === '' ? '---' : opt.text.trim();
      }
    }
    return '---';
  }

  /** checkbox 展示 chips：选中 id → text（d.java m() L209-235） */
  static checkboxTexts(field: TodoDetailField): string[] {
    const out: string[] = [];
    if (field.fieldValue === '') {
      return out;
    }
    const opts: TodoOption[] = TodoDetailView.mapOptions(field.fieldRule);
    for (const id of field.fieldValue.split(',')) {
      for (const opt of opts) {
        if (opt.id === id) {
          out.push(opt.text);
        }
      }
    }
    return out;
  }

  /** date 展示值：fieldValue 按 rule.dataType 解析 → rule.datePicker 格式；无规则原样（f.java D() L109-125） */
  static dateText(field: TodoDetailField): string {
    if (field.fieldValue === '') {
      return '---';
    }
    const fmt: string[] = TodoDetailView.datePatterns(field.fieldRule);
    if (fmt[0] === '' || fmt[1] === '') {
      return field.fieldValue;
    }
    const ms: number = TodoDetailView.parseDate(field.fieldValue, fmt[0]);
    if (ms < 0) {
      return field.fieldValue;
    }
    return TodoDetailView.formatDate(ms, fmt[1]);
  }

  /** file 展示项：fileList + fieldValue 本地路径（c.java m() L142-173） */
  static fileItems(field: TodoDetailField): TodoDetailFileItem[] {
    const out: TodoDetailFileItem[] = [];
    for (const one of field.fileList) {
      const item: TodoDetailFileItem = new TodoDetailFileItem();
      item.name = one.realFileName;
      item.size = one.fileSize;
      item.url = one.downloadUrl;
      out.push(item);
    }
    if (field.fieldValue !== '') {
      for (const path of field.fieldValue.split(',')) {
        const name: string = TodoDetailView.baseName(path);
        if (name === '') {
          continue;
        }
        const item: TodoDetailFileItem = new TodoDetailFileItem();
        item.name = name;
        item.url = path;
        item.local = true;
        out.push(item);
      }
    }
    return out;
  }

  /** picker 展示 chips：fieldAnotherValue 逗号串（j.java e() L118-150 配对拆分） */
  static pickerTexts(field: TodoDetailField): string[] {
    const out: string[] = [];
    if (field.fieldAnotherValue === '') {
      return out;
    }
    for (const one of field.fieldAnotherValue.split(',')) {
      if (one !== '') {
        out.push(one);
      }
    }
    return out;
  }

  /**
   * 办理按钮 A3 校验（L521-534）：fieldReadOnly 之外的空必填字段 → 控件 b() 文案。
   * b() 逐类型证据：input p.java L30-35、select o.java L101-104、checkbox d.java L131-134、
   * radio RadioBoxLayout L125-128、date f.java L140-143、picker j.java L112-115、file c.java L92-95。
   */
  static validateMessage(field: TodoDetailField): string {
    const nullable: boolean = TodoDetailView.isTrue(field.fieldNullable);
    const readonly: boolean = TodoDetailView.isTrue(field.fieldReadOnly);
    if (nullable || readonly) {
      return '';
    }
    const t: string = field.fieldType;
    const filled: boolean = t === 'file' ? field.fieldValue !== '' || field.fileList.length > 0 : field.fieldValue !== '';
    if (filled) {
      return '';
    }
    if (t === 'select' || t === 'radio') {
      return field.fieldScreenName + '不能为空';
    }
    if (t === 'checkbox') {
      return '需要填写' + field.fieldScreenName;
    }
    if (t === 'file') {
      return '请选择' + field.fieldScreenName + '附件';
    }
    if (TodoDetailView.isPicker(t)) {
      return field.fieldScreenName + '不能为空';
    }
    return '请填写' + field.fieldScreenName;
  }

  /** 编辑按钮可见性：L3 先按 type 定（db）+ G3 L708-710 全部只读/空列表时隐藏 m */
  static editVisible(todoType: string, fields: TodoDetailField[]): boolean {
    if (todoType !== 'db' || fields.length === 0) {
      return false;
    }
    for (const f of fields) {
      if (!TodoDetailView.isTrue(f.fieldReadOnly)) {
        return true;
      }
    }
    return false;
  }

  /** 处理流程按钮：L3 L808-811 仅 db 显示 mobile_campus_handle_process */
  static handleVisible(todoType: string): boolean {
    return todoType === 'db';
  }

  /** 撤回按钮：L3 L812-815 仅 yb；Q=is_hide_callback=false（strings.xml L523）故可见 */
  static undoVisible(todoType: string): boolean {
    return todoType === 'yb';
  }

  /** 传阅按钮：L821-827 systemSwitch.oa_switch.oa_circulate=="1" 且 type∈{dy,yy} */
  static circulateVisible(todoType: string, oaCirculate: string): boolean {
    if (oaCirculate !== '1') {
      return false;
    }
    return todoType === 'dy' || todoType === 'yy';
  }

  /**
   * ProcedureLayout.p()（widget/ProcedureLayout.java L112-165）+ H3 L723-740：
   *   last.nextNodeName 空 → 当前节点为空取"审核"否则取 last.nodeName；
   *   jb（经办结束）走 FLOW_TYPE.END → 末节点名强制"结束"且灰点；
   *   单节点：BOTTOM 行 + 伪 TOP/CURRENT 行（nextUserList 空 → 当前登录用户）；
   *   多节点：首行 BOTTOM、中段 NORMAL、末行 TOP（nextNodeName 非空且非 END → CURRENT 绿点）。
   */
  static flowRows(list: OaWorkApplyFlowNode[], endFlow: boolean, currentNodeName: string,
    currentUserName: string): TodoFlowRow[] {
    const rows: TodoFlowRow[] = [];
    if (list.length === 0) {
      return rows;
    }
    const last: OaWorkApplyFlowNode = list[list.length - 1];
    if (last.nextNodeName === '') {
      last.nextNodeName = currentNodeName === '' ? '审核' : last.nodeName;
    }
    const creatorId: string = list.length > 1 ? list[0].userId : '';
    if (list.length === 1) {
      rows.push(TodoDetailView.flowRowOf(list[0], creatorId, false, false));
      const pseudo: OaWorkApplyFlowNode = new OaWorkApplyFlowNode();
      pseudo.nodeName = list[0].nextNodeName;
      pseudo.userName = list[0].nextUserList === '' ? currentUserName : list[0].nextUserList;
      rows.push(TodoDetailView.flowRowOf(pseudo, creatorId, false, true));
      return rows;
    }
    for (let i = 0; i < list.length; i++) {
      const node: OaWorkApplyFlowNode = list[i];
      if (i === 0) {
        rows.push(TodoDetailView.flowRowOf(node, creatorId, true, false));
      } else if (i === list.length - 1) {
        if (endFlow) {
          node.nodeName = '结束';
          rows.push(TodoDetailView.flowRowOf(node, creatorId, false, false));
        } else {
          rows.push(TodoDetailView.flowRowOf(node, creatorId, false, node.nextNodeName !== ''));
        }
      } else {
        rows.push(TodoDetailView.flowRowOf(node, creatorId, false, false));
      }
    }
    return rows;
  }

  /** TimelineLayout 行内容（parseData/commonSetting/setNodeState 等价） */
  private static flowRowOf(node: OaWorkApplyFlowNode, creatorId: string, isStart: boolean,
    current: boolean): TodoFlowRow {
    const row: TodoFlowRow = new TodoFlowRow();
    if (node.nodeName !== '') {
      row.nodeName = node.nodeName;
    } else if (node.userId === '' || node.userId.trim() !== creatorId) {
      row.nodeName = '审核';
    } else {
      row.nodeName = '确认';
    }
    row.userName = node.userName;
    row.career = isStart ? '发出申请' : node.deptName;
    if (node.remark !== '' && (isStart ? node.remark.trim() !== '' : true)) {
      row.remark = node.remark;
    }
    row.date = node.endTime;
    row.current = current;
    return row;
  }

  private static strOf(rec: Record<string, Object>, key: string): string {
    const v: Object = rec[key];
    if (typeof v === 'string') {
      return v as string;
    }
    return '';
  }

  /** rule 的 dataType / datePicker 两个 SimpleDateFormat 模板 */
  private static datePatterns(fieldRule: string): string[] {
    const out: string[] = ['', ''];
    if (fieldRule === '') {
      return out;
    }
    try {
      const rec: Record<string, Object> = JSON.parse(fieldRule) as Record<string, Object>;
      out[0] = TodoDetailView.strOf(rec, 'dataType');
      out[1] = TodoDetailView.strOf(rec, 'datePicker');
    } catch (error) {
      return out;
    }
    return out;
  }

  /** SimpleDateFormat.parse 的常用模板实现（yyyy-MM-dd[ HH:mm:ss]），失败返回 -1 */
  private static parseDate(value: string, pattern: string): number {
    const hasTime: boolean = pattern.indexOf('H') >= 0;
    const parts: string[] = value.trim().split(' ');
    const ymd: string[] = parts[0].split('-');
    if (ymd.length !== 3) {
      return -1;
    }
    const y: number = Number(ymd[0]);
    const mo: number = Number(ymd[1]);
    const d: number = Number(ymd[2]);
    if (Number.isNaN(y) || Number.isNaN(mo) || Number.isNaN(d)) {
      return -1;
    }
    let h: number = 0;
    let mi: number = 0;
    let s: number = 0;
    if (hasTime && parts.length > 1) {
      const hms: string[] = parts[1].split(':');
      h = hms.length > 0 ? Number(hms[0]) : 0;
      mi = hms.length > 1 ? Number(hms[1]) : 0;
      s = hms.length > 2 ? Number(hms[2]) : 0;
    }
    const date: Date = new Date(y, mo - 1, d, Number.isNaN(h) ? 0 : h, Number.isNaN(mi) ? 0 : mi,
      Number.isNaN(s) ? 0 : s);
    return date.getTime();
  }

  /** SimpleDateFormat.format 的常用模板实现（yyyy/MM/dd/HH/mm/ss 令牌替换） */
  private static formatDate(ms: number, pattern: string): string {
    const d: Date = new Date(ms);
    const two = (n: number): string => n < 10 ? '0' + n.toString() : n.toString();
    let out: string = pattern;
    out = out.split('yyyy').join(String(d.getFullYear()));
    out = out.split('MM').join(two(d.getMonth() + 1));
    out = out.split('dd').join(two(d.getDate()));
    out = out.split('HH').join(two(d.getHours()));
    out = out.split('mm').join(two(d.getMinutes()));
    out = out.split('ss').join(two(d.getSeconds()));
    return out;
  }

  /** File.separator 之后的文件名（widget/c.java r() L87-90） */
  private static baseName(path: string): string {
    const idx: number = path.lastIndexOf('/');
    const winIdx: number = path.lastIndexOf('\\');
    const cut: number = Math.max(idx, winIdx);
    if (cut < 0) {
      return path.trim();
    }
    return path.substring(cut + 1).trim();
  }
}
