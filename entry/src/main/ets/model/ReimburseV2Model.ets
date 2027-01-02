/**
 * 报销 V2 全链数据模型 — APK 源码字段 1:1（Gson 反射字段名原样保留）。
 *
 * 【源码证据】temp/jadx_final/sources/com/lysoft/android/lyyd/reimburse/
 *   - entity/ReimbursementV2.java L9-L118：科研项目条目 + PARAMLISTBean。
 *     L11-L22：BUSINESS_NUMBER / PROJECT_NAME / PROJECT_ID / TEACHER_ID / DEPT_ID /
 *     COLUMN_NAME1-3 / COLUMN_VALUE1-3 / PARAM_LIST；
 *     L24-L64 PARAMLISTBean：COLUMN_NAME / COLUMN_NO / COLUMN_VALUE。
 *   - entity/ReimbursedV2.java L7-L28：报销单据条目 + PARAMLISTBean（同上三字段）。
 *     L8-L21：COLUMN_NAME1-3 / COLUMN_VALUE1-3 / PARAM_LIST / PROJECT_ID / PROOF_ID /
 *     PROOF_NUMBER / REIMBURSEMENT_DATE / REIMBURSEMENT_MONEY / REIMBURSEMENT_STATE / TEACHER_ID。
 *   - entity/DetailV2.java L7-L15：项目详情仅 PARAM_LIST（DetailV2.PARAMLISTBean）。
 *   - 三个 PARAMLISTBean 字段完全一致，HAP 合并为 ReimburseV2ParamItem。
 *
 * 【字段使用点（决定 UI 展示口径）】
 *   - adapter/ProgramAdapterV2.java L107-L117：PROJECT_NAME→tvTitle、String.valueOf(DEPT_ID)→tvNum、
 *     PROJECT_ID→tvProjectNum；PARAM_LIST 逐项 addKeyValue（L62-L73：COLUMN_NAME 为空跳过，
 *     COLUMN_VALUE null 视为 ""，两者 setText 前均 trim）。
 *   - adapter/ExpenseAdapterV2.java L63-L66：String.valueOf(REIMBURSEMENT_MONEY)→tvMoney、
 *     PROOF_NUMBER→tvName、REIMBURSEMENT_DATE→tvDate（日期原样，无格式化）。
 *   - adapter/ReimburseDetailDialogAdapter.java L39-L48：COLUMN_NAME/COLUMN_VALUE 空串兜底后 trim。
 *   - view/ProjectDetailActivityV2.java L54-L82：同 K2/M2 动态行渲染规则。
 *   - 其余实体字段（BUSINESS_NUMBER/TEACHER_ID/COLUMN_NAME1-3/COLUMN_VALUE1-3/PROOF_ID/
 *     REIMBURSEMENT_STATE 等）源码仅定义、V2 列表/弹窗/详情未使用，保留以忠实模型。
 *
 * 页面：pages/ReimburseProgramListV2Page.ets、pages/ReimburseReceiptListV2Page.ets、
 *       pages/ReimburseProjectDetailV2Page.ets；接口：network/ReimburseV2Api.ets。
 */

/** ReimbursementV2.PARAMLISTBean / ReimbursedV2.PARAMLISTBean / DetailV2.PARAMLISTBean */
export class ReimburseV2ParamItem {
  COLUMN_NAME: string = '';
  COLUMN_NO: string = '';
  COLUMN_VALUE: string = '';
}

/** ReimbursementV2：GET api/newProject/reimbursement 响应项 */
export class ReimbursementV2Bean {
  BUSINESS_NUMBER: string = '';
  COLUMN_NAME1: string = '';
  COLUMN_NAME2: string = '';
  COLUMN_NAME3: string = '';
  COLUMN_VALUE1: string = '';
  COLUMN_VALUE2: string = '';
  COLUMN_VALUE3: string = '';
  PROJECT_NAME: string = '';
  PROJECT_ID: string = '';
  TEACHER_ID: string = '';
  DEPT_ID: string = '';
  PARAM_LIST: ReimburseV2ParamItem[] = [];
}

/** ReimbursedV2：POST api/newProject/reimbursed|unreimbursed 响应项 */
export class ReimbursedV2Bean {
  COLUMN_NAME1: string = '';
  COLUMN_NAME2: string = '';
  COLUMN_NAME3: string = '';
  COLUMN_VALUE1: string = '';
  COLUMN_VALUE2: string = '';
  COLUMN_VALUE3: string = '';
  PARAM_LIST: ReimburseV2ParamItem[] = [];
  PROJECT_ID: string = '';
  PROOF_ID: string = '';
  PROOF_NUMBER: string = '';
  REIMBURSEMENT_DATE: string = '';
  REIMBURSEMENT_MONEY: string = '';
  REIMBURSEMENT_STATE: string = '';
  TEACHER_ID: string = '';
}

/** DetailV2：POST api/newProject/detail 响应（仅动态 PARAM_LIST） */
export class ProjectDetailV2Bean {
  PARAM_LIST: ReimburseV2ParamItem[] = [];
}

/**
 * 路由与参数键（源码证据）：
 *   - base/e/a.java：X0=mobile_campus_reimburse_v2_main (/new_reimburse/main)；
 *     Y0=mobile_campus_reimburse_v2_list (/new_reimburse/receiptList)；
 *     Z0=mobile_campus_reimburse_v2_detail (/new_reimburse/detail)（strings.xml 三条）。
 *   - ProgramListActivityV2.java L75 / L102：bundle.putString("PROJECT_NUMBER", item.PROJECT_ID)。
 *   - ReceiptListActivityV2.java L105：intent.getStringExtra("PROJECT_NUMBER")。
 *   - ProjectDetailActivityV2.java L115：intent.getStringExtra("PROJECT_NUMBER")。
 *   即路由参数键沿用 "PROJECT_NUMBER"，携带的值是 PROJECT_ID（请求体键才叫 PROJECT_ID）。
 */
export class ReimburseV2Route {
  static readonly MAIN_ROUTE: string = '/new_reimburse/main';
  static readonly RECEIPT_LIST_ROUTE: string = '/new_reimburse/receiptList';
  static readonly PROJECT_DETAIL_ROUTE: string = '/new_reimburse/detail';
  static readonly ACTION_NEW_PROJECT_REIMBURSEMENT: string = 'sdgy_newProjectReimbursement';
  static readonly PROJECT_ID_PARAM: string = 'PROJECT_NUMBER';
  static readonly PAGE_PROGRAM_LIST: string = 'pages/ReimburseProgramListV2Page';
  static readonly PAGE_RECEIPT_LIST: string = 'pages/ReimburseReceiptListV2Page';
  static readonly PAGE_PROJECT_DETAIL: string = 'pages/ReimburseProjectDetailV2Page';
}

/**
 * 双页签标题：ReceiptListActivityV2.java L61-L64 static l = {"未报销单据","已报销单据"}；
 * 顺序必须与 ViewPager 页一致（L90-L91：ExpenseFragmentV2 在 0，UnExpenseFragmentV2 在 1）。
 * 注意：ExpenseFragmentV2.Q1 → e/c.e → U0 POST reimbursed；UnExpenseFragmentV2.Q1 → e/c.j → W0
 * POST unreimbursed —— 源码标题顺序与数据源错位，V2 页面按源码保真（见报销单据页注释）。
 */
export class ReimburseV2TabTitle {
  static readonly UNREIMBURSED: string = '未报销单据';
  static readonly REIMBURSED: string = '已报销单据';
}

/** MultiStateView 四态（loading/content/empty/error）运行时状态值 */
export class ReimburseV2LoadStatus {
  static readonly LOADING: string = 'loading';
  static readonly CONTENT: string = 'content';
  static readonly EMPTY: string = 'empty';
  static readonly ERROR: string = 'error';
}
