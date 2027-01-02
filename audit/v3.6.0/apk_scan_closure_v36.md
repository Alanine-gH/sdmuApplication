# v3.6.0 复核整改 — APK 逐文件扫描收口报告（audit 可审计副本）

> 生成：2027-01-02（America/Los_Angeles）｜ 输入：`docs/apk_file_scan_v36.csv`（重扫后 12,898 数据行 / 24 列）｜ 生成脚本：`temp/gen_needs_audit_closure.py`（原样随证据保存于 `audit/v3.6.0/tools/`）
> 配套：`audit/v3.6.0/apk_file_scan_v36.md`、`audit/v3.6.0/apk_file_scan_v36.csv`、`audit/v3.6.0/needs_audit_closure_v36.csv`（992 行逐类结论）。

## 一、结论摘要

- 全量逐文件台账 12,898 行（`all rows` 状态：build-config=34、covered-indirect=749、deprecated=60、launch-shell=10、mapped-covered=204、mapped-partial=2、needs-audit=992、non-product=4、other-obfuscated=1、r=835、sdk=10007）。
- 业务源码 2,021 类状态：mapped-covered=204、mapped-partial=2、covered-indirect=749、launch-shell=10、deprecated=60、non-product=4、gap-candidate=0、needs-audit=992。
- **gap-candidate = 0**：独立复核指出的 32 个缺口候选已逐项落地、接线或在源码/映射层给出收口结论（第二节）。
- **needs-audit = 992**（重扫前 1,040）：页面/组件级 79 类逐项给出结论（第三节）；其余 913 类为非页面支撑类，按 kind+模块聚合归类（第四节、附表 CSV）。
- **本报告不宣称 100% 逐行语义等价**：方法为“类级静态引用图 + HAP 名称/注释线索 + 人工审计/源码核对”，真机与真实后端联调未执行（第五节）。

## 二、原 32 个 gap-candidate 逐项收口（`[v3.6.0 复核整改]` 证据标记）

| # | 类 | kind | 模块 | 新状态 | HAP 承载 | 证据摘要 |
|---|---|---|---|---|---|---|
| 1 | `BaseUserSelectorFragment` | Fragment | lyyd.base | covered-indirect | UserSelectorPage.ets;UserSelectorModel.ets | 31行抽象基类（非独立页面）：HAP UserSelectorModel.ets 的 SelectorUser/SelectorDepartment/UserSelectorTree 承接公共数据与选择逻辑 |
| 2 | `CommonUserSelectorActivity` | Activity | lyyd.base | mapped-covered | UserSelectorPage.ets | UserSelectorPage.ets 1259行：通用人员选择器（组织树/快捷/搜索/已选；真实接口）；page_mapping done；commit 901f1ea；HAP快照: UserSelectorPage.ets(1259行) |
| 3 | `UserSelectorMainFragment` | Fragment | lyyd.base | mapped-covered | UserSelectorPage.ets | page_mapping UserSelectorPage 行列明 CommonUserSelectorActivity + UserSelectorMainFragment/SearchAll/SearchSelected done；HAP 单页承载主 Fragment（组织树/勾选提交）；... |
| 4 | `UserSelectorSearchAllFragment` | Fragment | lyyd.base | mapped-covered | UserSelectorPage.ets | page_mapping UserSelectorPage 行列明 done；HAP UserSelectorPage.ets 全量搜索区 + UserSelectorModel.ets BFS 扁平人员搜索；HAP快照: UserSelectorPage.ets(1259行) |
| 5 | `UserSelectorSearchSelectedFragment` | Fragment | lyyd.base | mapped-covered | UserSelectorPage.ets | page_mapping UserSelectorPage 行列明 done；HAP UserSelectorPage.ets 已选区/移除 + selectedUsers()/checkUser 计数；HAP快照: UserSelectorPage.ets(1259行) |
| 6 | `FeedbackDetailActivity` | Activity | lyyd.feedback | mapped-covered | FeedbackDetailPage.ets | FeedbackDetailPage.ets 525行：聊天流/回复弹窗/图片；GET getFeedbackDetail/ciphertext + POST_MULTIPART submitReply/ciphertext；FeedbackRecordPage 条目接入；commit 9bb... |
| 7 | `TodoDetailActivity` | Activity | lyyd.oa.todo | mapped-covered | TodoDetailPage.ets | TodoDetailPage.ets 954行：GET todoitem/transactionDetails + runProcess 撤回/办理/编辑/传阅 + 动态表单/流程/附件；TodoPage/TodoReadPage 接入；commit 8ca97b3；HAP快照: TodoDe... |
| 8 | `ExpenseAdapterV2` | Adapter | lyyd.reimburse | covered-indirect | ReimburseReceiptListV2Page.ets;ReimburseV2Model.ets | 80行 V2 金额/凭证号/日期 Adapter：HAP ReimburseReceiptListV2Page.ets + ReimburseV2Model.ReimbursedV2Bean 声明式渲染 |
| 9 | `ProgramAdapterV2` | Adapter | lyyd.reimburse | covered-indirect | ReimburseProgramListV2Page.ets;ReimburseV2Model.ets | 136行 V2 动态 PARAM_LIST Adapter：HAP ArkUI 声明式 ForEach + ReimburseV2Model.ReimburseV2ParamItem 在 ReimburseProgramListV2Page.ets 内渲染，无独立 Adapter 类 |
| 10 | `ReimburseDetailDialogAdapter` | Adapter | lyyd.reimburse | covered-indirect | ReimburseReceiptListV2Page.ets;ReimburseProjectDetailV2Page.ets | 71行 V2 明细弹窗 Adapter：HAP 两页内嵌动态键值行渲染（ReimburseV2ParamItem），无独立 Adapter 类 |
| 11 | `c` | Model | lyyd.reimburse | covered-indirect | ReimburseV2Api.ets;network/Api.ets | 40行 ReimburseFactoryV2：HAP ReimburseV2Api.ets 内路径常量 /mobileapi_ydxy/api/newProject/* 承接 |
| 12 | `c` | Model | lyyd.reimburse | covered-indirect | ReimburseV2Api.ets | 36行 ReimburseModelV2（detail/reimbursed/unreimbursed/list）：HAP ReimburseV2Api.ets 逐方法承接 |
| 13 | `c` | Model | lyyd.reimburse | covered-indirect | ReimburseV2Api.ets;ReimburseV2Model.ets;ReimburseProgramListV2Page.ets | 201行 ReimbursePV2（三页 presenter/4 个 V2 请求）：HAP ReimburseV2Api.ets(176行, 源码注释逐端点对照 newProject 系列) + 三页各自加载方法承接 |
| 14 | `DetailV2` | Entity | lyyd.reimburse | covered-indirect | ReimburseV2Model.ets | 16行 V2 详情实体(仅 PARAM_LIST)：HAP ReimburseV2Model.ProjectDetailV2Bean |
| 15 | `ReimbursedV2` | Entity | lyyd.reimburse | covered-indirect | ReimburseV2Model.ets | 29行 V2 单据实体：HAP ReimburseV2Model.ReimbursedV2Bean(含 PARAM_LIST) |
| 16 | `ReimbursementV2` | Entity | lyyd.reimburse | covered-indirect | ReimburseV2Model.ets | 119行 V2 项目实体：HAP ReimburseV2Model.ReimbursementV2Bean(含 PARAM_LIST/COLUMN_*)；fromRecord 解析 |
| 17 | `ExpenseFragmentV2` | Fragment | lyyd.reimburse | mapped-covered | ReimburseReceiptListV2Page.ets | page_mapping 行 ReceiptListActivityV2 列明 + ExpenseFragmentV2 + UnExpenseFragmentV2 + ReimburseDetailDialogV2 done；HAP ReimburseReceiptListV2Page.ets... |
| 18 | `ProgramListActivityV2` | Activity | lyyd.reimburse | mapped-covered | ReimburseProgramListV2Page.ets | ReimburseProgramListV2Page.ets 296行：GET api/newProject/reimbursement → 动态 PARAM_LIST 行；模型 ReimburseV2Model.ets(114)/API ReimburseV2Api.ets(176)；pag... |
| 19 | `ProjectDetailActivityV2` | Activity | lyyd.reimburse | mapped-covered | ReimburseProjectDetailV2Page.ets | ReimburseProjectDetailV2Page.ets 173行：POST api/newProject/detail {PROJECT_ID} → DetailV2.PARAM_LIST 动态键值行；page_mapping done；commit 901f1ea；HAP快照: R... |
| 20 | `ReceiptListActivityV2` | Activity | lyyd.reimburse | mapped-covered | ReimburseReceiptListV2Page.ets | ReimburseReceiptListV2Page.ets 470行：双 Tab 未报销/已报销 POST api/newProject/unreimbursed/reimbursed {PROJECT_ID}；内嵌 ReimburseDetailDialogV2 弹窗；page_mappi... |
| 21 | `ReimburseLaunchActivityV2` | Activity | lyyd.reimburse | launch-shell | ReimburseProgramListV2Page.ets | 34行V2启动壳：HAP 由 Index.ets YYID_ROUTES['newprojectreimbursement'] 与 EntryAbility.ets ACTION_ROUTE_MAP['sdgy_newProjectReimbursement'] 直达 ReimbursePro... |
| 22 | `UnExpenseFragmentV2` | Fragment | lyyd.reimburse | mapped-covered | ReimburseReceiptListV2Page.ets | page_mapping 行 ReceiptListActivityV2 列明 done；HAP ReimburseReceiptListV2Page.ets 未报销 Tab；HAP快照: ReimburseReceiptListV2Page.ets(470行) |
| 23 | `ReimburseDetailDialogV2` | Dialog | lyyd.reimburse | covered-indirect | ReimburseReceiptListV2Page.ets;ReimburseProjectDetailV2Page.ets | 源码87行明细弹窗：HAP ReimburseReceiptListV2Page.ets:17-26 头注释与弹窗状态/dialog 逻辑内嵌实现（动态 PARAM_LIST 键值行），无独立组件文件 |
| 24 | `ScheduleOADetailActivity` | Activity | lyyd.schedule | mapped-covered | ScheduleOADetailPage.ets | ScheduleOADetailPage.ets 405行：POST api/schedule/getDetailsOaSchedule {xlh} 只读详情；ScheduleMainActivity oa_*/默认分支接入；commit 7244189；HAP快照: ScheduleOADe... |
| 25 | `SchoolLocationActivity` | Activity | lyyd.school | mapped-covered | SchoolLocationPage.ets | SchoolLocationPage.ets 494行：我的签到（userplace/findOpenPermission/findPunchCardRecord/addPunchCardRecord）；Index/AppSearch YYID location_sign_in + Entry... |
| 26 | `StudentSearchActivity` | Activity | lyyd.score | mapped-covered | StudentSearchPage.ets | StudentSearchPage.ets 340行：POST avgCheck/searchStudent + 历史缓存；StudentListPage 搜索框接入；commit 91f5f15；HAP快照: StudentSearchPage.ets(340行) |
| 27 | `ReadActivity` | Activity | lyyd.social.social | mapped-covered | SocialReadListPage.ets | SocialReadListPage.ets：校园动态阅读列表（freshpapers 分页 10）；page_mapping done；commit 901f1ea；HAP快照: SocialReadListPage.ets(334行) |
| 28 | `ReadDetailActivity` | Activity | lyyd.social.social | mapped-covered | SocialReadDetailPage.ets | SocialReadDetailPage.ets：阅读文章 WebView（accessToken cookie/addViewNum）；page_mapping done；commit 901f1ea；HAP快照: SocialReadDetailPage.ets(276行) |
| 29 | `AddCourseActivity` | Activity | lyyd.timetable | mapped-covered | AuditCourseListPage.ets | AuditCourseListPage.ets 615行：GET searchCollegeCourses（pageSize=10）/POST addPersonalCourse/deletePersonalCourse；ChooseAcademy 搜索与 ChooseCourse 搜索/列表... |
| 30 | `IOfficeFragment` | Fragment | mobile_campus.module.main | covered-indirect | components/IOfficeTab.ets;pages/Index.ets | IOfficeTab.ets 1076行：按服务端 homepageModule/getOffice 重写 IOfficeList 7分区并由 Index 服务端 Tab 渲染，承载 IOfficeFragment |
| 31 | `ZHYFragment` | Fragment | mobile_campus.module.main | covered-indirect | pages/ZhyCenterPage.ets;pages/CenterDetailPage.ets;pages/Index.ets | ZhyCenterPage.ets 636行/CenterDetailPage.ets 669行：接 getCreditCloud 真实数据，Index YYID 第4 Tab 承载 ZHYFragment |
| 32 | `FingerBindDeviceForCdjsActivity` | Activity | mobile_campus.module.my | mapped-covered | FingerBindDeviceForCdjsPage.ets | FingerBindDeviceForCdjsPage.ets 575行 + FingerCdjsBindModel：CDJS/GXMD 短信验证(loginBySms/SendSms codeNum)+CAS 绑定；page_mapping done；commit 901f1ea；HAP快照... |

收口计数：32 = mapped-covered 18 + covered-indirect 13 + launch-shell 1。

## 三、needs-audit 页面/组件级候选逐项结论（79 类）

### Activity（3）

| 类 | 模块 | 行数 | APK 引用方数量 | 收口结论 |
|---|---|---:|---:|---|
| `MainActivity` | lyyd.report | 53 | 0 | 非产品测试壳（52行 WebView 测试页；HAP Index 映射的是 mobile_campus.module.MainActivity）；不迁移 |
| `CourseDetailActivity` | lyyd.schedule | 608 | 0 | 同名重复/旧实现（schedule 包 607行；APK 内无调用方、无 ARouter；HAP CourseDetailPage 翻译 timetable 版）；不构成用户可达缺口，残余：外部反射调用不保证 |
| `AppSearchActivity` | mobile_campus.module.app | 670 | 0 | 旧版 ARouter /app/search 入口（APK 内无调用方；HAP AppSearchPage 仅覆盖 newUI 版 /app/AppSearchActivity）；残余：外部旧链接可能不可达 |

### Fragment（6）

| 类 | 模块 | 行数 | APK 引用方数量 | 收口结论 |
|---|---|---:|---:|---|
| `CustomContactSubFragment` | lyyd.contact | 58 | 0 | APK 内无按名引用（短名/反射不可解析）；非现行页面入口，不迁移 |
| `ScoreFragment` | lyyd.score | 12 | 3 | 成绩页内嵌子视图（被 FragmentTabAdapter/StudentListActivity 引用，均 covered）；HAP StudentScore/ScorePage 内嵌渲染承接 |
| `PostListFragment` | lyyd.social.social | 413 | 3 | 校园动态页内嵌帖子列表子视图（SocialFragmentEx covered；SocialFragment deprecated）；HAP 动态页内嵌渲染承接，未逐行核对 |
| `AppFragmentV2` | mobile_campus.module.app | 703 | 2 | 工作台应用宫格子视图（被 WorkFragment covered-indirect 引用）；HAP Index/AppsTab 承接，非独立路由页 |
| `MarketFragment` | mobile_campus.module.app | 398 | 2 | 工作台应用市场子视图（被 WorkFragment covered-indirect 引用）；HAP 应用宫格承接，非独立路由页 |
| `NullFragment` | mobile_campus.module.app | 45 | 1 | 空占位 Fragment（无 UI；仅被混淆类 d 引用）；不迁移 |

### Dialog（49）

| 类 | 模块 | 行数 | APK 引用方数量 | 收口结论 |
|---|---|---:|---:|---|
| `MobileCampusAbstractCustomContentCancelSureDialog` | lyyd.base | 130 | 1 | 通用弹窗抽象基类（非独立页面）；HAP 以 ArkUI 弹窗/确认框承接 |
| `a` | lyyd.base | 79 | 0 | 模块内弹窗实现类（混淆名 a，包 lyyd/base/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `a` | lyyd.examination | 90 | 0 | 模块内弹窗实现类（混淆名 a，包 lyyd/examination/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `a` | lyyd.feedback | 264 | 0 | 模块内弹窗实现类（混淆名 a，包 lyyd/feedback/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `b` | lyyd.meeting | 202 | 0 | 模块内弹窗实现类（混淆名 b，包 lyyd/meeting/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `DownloadDialog` | lyyd.oa.todo | 18 | 1 | 待办附件下载弹窗（内嵌 Todo 模块）；HAP TodoDetailPage 附件经 FilePreviewHelper 打开，下载进度弹窗未单独迁移（残余） |
| `SelectWidgetDialog` | lyyd.oa.todo | 74 | 0 | 待办小组件选择弹窗；HAP R7 已有 2x2 待办/考试卡片，选择弹窗未单独迁移（残余） |
| `e` | lyyd.oa.todo | 206 | 0 | 模块内弹窗实现类（混淆名 e，包 lyyd/oa/todo/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `g` | lyyd.oa.todo | 76 | 0 | 模块内弹窗实现类（混淆名 g，包 lyyd/oa/todo/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `a` | lyyd.report.baseapp | 124 | 0 | 模块内弹窗实现类（混淆名 a，包 lyyd/report/baseapp/b）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `b` | lyyd.report.baseapp | 107 | 0 | 模块内弹窗实现类（混淆名 b，包 lyyd/report/baseapp/b）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `d` | lyyd.report.baseapp | 105 | 0 | 模块内弹窗实现类（混淆名 d，包 lyyd/report/baseapp/b）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `e` | lyyd.report.baseapp | 112 | 0 | 模块内弹窗实现类（混淆名 e，包 lyyd/report/baseapp/b）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `a` | lyyd.report.baseapp | 61 | 0 | 模块内弹窗实现类（混淆名 a，包 lyyd/report/baseapp/c/a/b/a）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `LocationAccessDialog` | lyyd.report.baseapp | 78 | 0 | WebView 定位权限提示弹窗（通用基础弹窗）；HAP 系统授权/WebView 权限提示替代 |
| `SocialDialog` | lyyd.report.baseapp | 142 | 7 | 动态/集市分享弹窗（被 MyPostAdapter/MarketItemAdapter 等 covered/mapped 类引用）；HAP 以系统 ShareKit/分享能力替代 |
| `a` | lyyd.report.baseapp | 270 | 0 | 模块内弹窗实现类（混淆名 a，包 lyyd/report/baseapp/work/multimodule/weiget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `b` | lyyd.report.baseapp | 229 | 0 | 模块内弹窗实现类（混淆名 b，包 lyyd/report/baseapp/work/multimodule/weiget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `c` | lyyd.report.baseapp | 192 | 0 | 模块内弹窗实现类（混淆名 c，包 lyyd/report/baseapp/work/multimodule/weiget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `AbstractOnlyListViewDialog` | lyyd.report.baseapp | 56 | 3 | 通用列表选择弹窗基类（框架 UI 基建） |
| `d` | lyyd.report.baseapp | 50 | 0 | 模块内弹窗实现类（混淆名 d，包 lyyd/report/baseapp/work/multimodule/weiget/dialog）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `f` | lyyd.report.baseapp | 9 | 0 | 模块内弹窗实现类（混淆名 f，包 lyyd/report/baseapp/work/multimodule/weiget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `g` | lyyd.report.baseapp | 59 | 0 | 模块内弹窗实现类（混淆名 g，包 lyyd/report/baseapp/work/multimodule/weiget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `PermissionGrantDialog` | lyyd.report.baselibrary | 126 | 1 | 权限授权提示弹窗（框架权限基建，被 ScreenShotService 引用）；HAP 使用系统权限弹窗 |
| `a` | lyyd.report.baselibrary | 79 | 0 | 模块内弹窗实现类（混淆名 a，包 lyyd/report/baselibrary/framework/util/permission/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `LoadingDialog` | lyyd.report.baselibrary | 51 | 0 | xpopup 加载中弹窗（通用 UI 基建）；HAP LoadingView/LoadingProgress 替代 |
| `AbstractCustomContentCancelSureDialog` | lyyd.report.baselibrary | 88 | 2 | 通用确认弹窗基类（框架 UI 基建） |
| `a` | lyyd.report.baselibrary | 95 | 0 | 模块内弹窗实现类（混淆名 a，包 lyyd/report/baselibrary/framework/widget/dialog）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `b` | lyyd.report.baselibrary | 66 | 0 | 模块内弹窗实现类（混淆名 b，包 lyyd/report/baselibrary/framework/widget/dialog）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `c` | lyyd.report.baselibrary | 116 | 1 | 模块内弹窗实现类（混淆名 c，包 lyyd/report/baselibrary/framework/widget/dialog）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `FingerDialog` | lyyd.report.baselibrary | 138 | 1 | 指纹验证弹窗（框架指纹基建）；HAP 使用系统用户认证/指纹能力 |
| `a` | lyyd.social.friendship | 48 | 0 | 模块内弹窗实现类（混淆名 a，包 lyyd/social/friendship/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `b` | lyyd.social.friendship | 93 | 0 | 模块内弹窗实现类（混淆名 b，包 lyyd/social/friendship/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `b` | lyyd.social.market | 299 | 0 | 模块内弹窗实现类（混淆名 b，包 lyyd/social/market/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `c` | lyyd.social.market | 81 | 0 | 模块内弹窗实现类（混淆名 c，包 lyyd/social/market/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `d` | lyyd.social.market | 59 | 0 | 模块内弹窗实现类（混淆名 d，包 lyyd/social/market/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `e` | lyyd.social.market | 219 | 0 | 模块内弹窗实现类（混淆名 e，包 lyyd/social/market/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `a` | lyyd.social.social | 278 | 0 | 模块内弹窗实现类（混淆名 a，包 lyyd/social/social/weiget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `a` | lyyd.student_score | 158 | 0 | 模块内弹窗实现类（混淆名 a，包 lyyd/student_score/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `b` | lyyd.student_score | 53 | 0 | 模块内弹窗实现类（混淆名 b，包 lyyd/student_score/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `d` | lyyd.timetable | 131 | 0 | 模块内弹窗实现类（混淆名 d，包 lyyd/timetable/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `g` | lyyd.timetable | 97 | 0 | 模块内弹窗实现类（混淆名 g，包 lyyd/timetable/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `TipsDialog` | mobile_campus.commond | 21 | 5 | 通用提示弹窗（mobile_campus 公共组件，被 MainActivity/AppSearchActivity 引用）；HAP 以 AlertDialog/PromptAction 替代 |
| `a` | mobile_campus.module.app | 247 | 0 | 模块内弹窗实现类（混淆名 a，包 report/mobile_campus/module/app/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `b` | mobile_campus.module.app | 67 | 0 | 模块内弹窗实现类（混淆名 b，包 report/mobile_campus/module/app/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `b` | mobile_campus.module.launch | 149 | 0 | 模块内弹窗实现类（混淆名 b，包 report/mobile_campus/module/launch/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `f` | mobile_campus.module.main | 163 | 0 | 模块内弹窗实现类（混淆名 f，包 report/mobile_campus/module/main/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `g` | mobile_campus.module.main | 138 | 0 | 模块内弹窗实现类（混淆名 g，包 report/mobile_campus/module/main/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |
| `h` | mobile_campus.module.main | 242 | 0 | 模块内弹窗实现类（混淆名 h，包 report/mobile_campus/module/main/widget）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余） |

### Service（5）

| 类 | 模块 | 行数 | APK 引用方数量 | 收口结论 |
|---|---|---:|---:|---|
| `ScreenShotService` | lyyd.feedback | 365 | 2 | 截屏反馈监听后台服务（Android 系统截屏监听）；HAP 未迁移同等后台截屏监听（残余：后台能力，非页面）；PermissionGrantDialog 属其依赖 |
| `CrashReportService` | lyyd.report.baselibrary | 73 | 0 | 第三方崩溃采集 SDK 服务（无按名引用）；非业务页面，不迁移（残余：崩溃上报能力未对齐） |
| `CrashService` | lyyd.report.baselibrary | 12 | 0 | 第三方崩溃采集 SDK 服务（无按名引用）；非业务页面，不迁移（残余：崩溃上报能力未对齐） |
| `DataLayerListenerService` | lyyd.timetable | 205 | 0 | Android Wear 手表数据层服务（无按名引用）；穿戴伴生能力不迁移 |
| `DeskWidgetLaunchService` | lyyd.timetable | 67 | 3 | 桌面课程卡片启动服务（被 WidgetProvider/WeekCourseWidgetProvider covered-indirect 引用）；HAP 以 ArkTS 卡片（R7 2x2 待办/考试卡片）承接部分桌面卡片能力 |

### Receiver（4）

| 类 | 模块 | 行数 | APK 引用方数量 | 收口结论 |
|---|---|---:|---:|---|
| `MyExamAlarmReceiver` | lyyd.examination | 74 | 0 | 考试闹钟广播接收器（无按名引用）；HAP 未迁移系统闹钟广播（残余：后台提醒能力，非页面） |
| `MeizuTestReceiver` | lyyd.report.baselibrary | 8 | 0 | 友盟/魅族推送 SDK 测试接收器（无按名引用）；SDK 内部，不迁移 |
| `TimeTableWearAlarmReceiver` | lyyd.timetable | 129 | 0 | Android Wear 手表课表闹钟接收器（无按名引用）；穿戴伴生能力不迁移 |
| `TimeTableAlarmReceiver` | lyyd.timetable | 230 | 0 | 课表闹钟广播接收器（无按名引用）；HAP 未迁移同等系统闹钟广播（残余：后台提醒能力，非页面） |

### Provider（2）

| 类 | 模块 | 行数 | APK 引用方数量 | 收口结论 |
|---|---|---:|---:|---|
| `TuikitFileProvider` | lyyd.report.baselibrary | 8 | 0 | 腾讯 IM SDK FileProvider（无按名引用）；SDK 内部，不迁移 |
| `DayCourseWidgetProvider` | lyyd.timetable | 283 | 0 | 桌面课程卡片 Provider（HAP 提及为负向线索）；HAP 以 ArkTS 卡片承接（R7），Android AppWidget 机制不迁移 |

### Model（10）

| 类 | 模块 | 行数 | APK 引用方数量 | 收口结论 |
|---|---|---:|---:|---|
| `DataBinderMapperImpl` | lyyd.inspection | 74 | 0 | Android DataBinding 生成胶水（编译期产物）；不迁移 |
| `OPPNameImpl` | lyyd.meeting | 65 | 1 | 会议外部人员姓名展示策略实现（被 OutsidePersonLayout 引用）；HAP 会议页外部人员展示承接，未逐行核对该装饰策略 |
| `OPPNameMailImpl` | lyyd.meeting | 73 | 1 | 会议外部人员邮箱展示策略实现（被 OutsidePersonLayout 引用）；HAP 会议页外部人员展示承接，未逐行核对该装饰策略 |
| `OPPNameSmsEmailImpl` | lyyd.meeting | 80 | 1 | 会议外部人员短信/邮箱展示策略实现（被 OutsidePersonLayout 引用）；HAP 会议页外部人员展示承接，未逐行核对该装饰策略 |
| `OPPNameSmsImpl` | lyyd.meeting | 73 | 1 | 会议外部人员短信展示策略实现（被 OutsidePersonLayout 引用）；HAP 会议页外部人员展示承接，未逐行核对该装饰策略 |
| `DataBinderMapperImpl` | lyyd.report | 78 | 0 | Android DataBinding 生成胶水（编译期产物）；不迁移 |
| `DataBinderMapperImpl` | mobile_campus.DataBinderMapperImpl | 119 | 0 | Android DataBinding 生成胶水（编译期产物）；不迁移 |
| `MobileCampusActivitySettingBindingImpl` | mobile_campus.generated | 93 | 1 | Android DataBinding 生成胶水（被 DataBinderMapperImpl 引用）；不迁移 |
| `MobileCampusFragmentMyPageBindingImpl` | mobile_campus.generated | 158 | 1 | Android DataBinding 生成胶水（被 DataBinderMapperImpl 引用）；不迁移 |
| `MobileCampusMessageReportItemBindingImpl` | mobile_campus.generated | 108 | 1 | Android DataBinding 生成胶水（被 DataBinderMapperImpl 引用）；不迁移 |

说明：以上 79 类全部为非独立入口的组件/弹窗/生成胶水/后台能力或无引用旧实现；结论为“不构成用户可达页面缺口”或“由已覆盖页/系统 UI 承接”，其中标注“残余/未逐行核对”的部分属于已知残余风险，未声称语义等价。逐类引用方样例见 `needs_audit_closure_v36.csv`。

## 四、needs-audit 非页面支撑类归类（913 类）

| kind | 数量 | 收口归类 | 结论口径 |
|---|---:|---|---|
| Other | 274 | support-other | 内部/混淆支撑类（非独立页面；按 kind+模块聚合归类，未逐行核对） |
| Widget | 237 | support-widget | UI 支撑组件（非独立页面；按 kind+模块聚合归类，未逐行核对） |
| Interface | 130 | support-interface | 接口/回调契约（非页面） |
| Network | 84 | support-network | 网络/协议支撑（经 HAP API 层统一承接；类级引用图归并，未逐行核对） |
| Adapter | 73 | support-adapter | 视图适配器（ArkUI 声明式渲染承接；未逐行核对） |
| Entity | 63 | support-entity | 数据实体/DTO（非页面；字段级对应见 HAP model） |
| Util | 43 | support-util | 工具类（非页面） |
| Enum | 9 | support-enum | 枚举/常量（含个别误归类的工具类；非页面） |

按模块分布（Top 15，支撑类）：

| 模块 | 支撑类数量 |
|---|---:|
| lyyd.report.baselibrary | 245 |
| lyyd.report.baseapp | 123 |
| mobile_campus.module.main | 58 |
| lyyd.timetable | 46 |
| lyyd.base | 37 |
| lyyd.meeting | 31 |
| lyyd.school | 28 |
| mobile_campus.module.app | 28 |
| lyyd.examination | 22 |
| mobile_campus.module.c | 22 |
| lyyd.contact | 21 |
| lyyd.oa.todo | 21 |
| mobile_campus.module.b | 19 |
| lyyd.score | 14 |
| lyyd.social.friendship | 13 |

**口径与残余**：支撑类（Widget/Other/Network/Adapter/Entity/Interface/Util/Enum）非独立页面，不改变页面可达性结论；其“已覆盖/替代”由类级静态引用图（显式 import 边）是否全部落入已覆盖类、HAP 名称正向线索与模块归并得出。混淆命名（`a/b/c...`）类无法稳定建引用图，保守留在 needs-audit；未逐行反编译核对其中是否含未迁移的交互细节，属残余风险。

## 五、方法与限制（不得夸大）

1. 扫描以 Java 文件/类为单位：先按 `com/lysoft/*` 非 R 业务源码筛选（2,021 类），再依“人工覆盖表（`man()`）/page_mapping 显式映射/HAP 注释正向引用/静态引用传播”赋状态；`gap-candidate` 必须有源码级或 HAP 负向证据。
2. `mapped-covered` 表示存在对应 HAP 页面/组件及源码依据的翻译记录（page_mapping done 或复核整改回填），不等价于逐行语义等价；`covered-indirect` 的自动传播部分仅由静态引用关系推断。
3. `needs-audit` 表示“证据不足/未逐行核对的待审计池”，不等于缺口；本轮对其中的页面/组件级 79 类逐项给出结论，支撑类 913 类仅做类级归类（残余见第四节）。
4. 32 个原缺口候选的“落地”均对应 HAP 真实页面/API（真实端点、无 mock 数据）；合成数据/编造端点不在本台账内。
5. 验证范围仅限：源码静态核对、Hvigor 构建（BUILD SUCCESSFUL）、`modules.abc` 符号存在性、Hypium 单测（Success=89 Fail=0）。**未执行真机/模拟器页面操作与真实后端联调**；页面内 Android 专属控件降级、审核课程子项详情（`freeCourseParticulars`）等残余见扫描报告第九节 9.2 与 `audit/v3.6.0/RELEASE_EVIDENCE.md`。

## 六、证据文件与复跑

- `audit/v3.6.0/apk_file_scan_v36.csv`：12,898 文件逐行台账（24 列，含 evidence/hap_pages/引用/命中列）。
- `audit/v3.6.0/apk_file_scan_v36.md`：扫描报告（含覆盖总览、原 48 未映射 Activity 逐项结论、needs-audit Top 列表、残余风险与 9.2 收口结果）。
- `audit/v3.6.0/needs_audit_closure_v36.csv`：992 个 needs-audit 类逐类收口结论（closure_category/verdict/引用方样例）。
- `audit/v3.6.0/page_mapping_v36.md`：HAP 页面↔APK 源码映射快照（224 行；done=192）。
- `audit/v3.6.0/tools/apk_fullscan_v36.py`、`tools/patch_scan_narrative.py`、`tools/gen_needs_audit_closure.py`：生成与叙事更新脚本快照。
- 复跑：`temp/.venv/Scripts/python.exe temp/apk_fullscan_v36.py` 后运行 `temp/gen_needs_audit_closure.py`；脚本依赖 `temp/jadx_final`（脱壳 APK 源码，未纳入 git，受版权/体积限制）与 `docs/page_mapping.md`。
