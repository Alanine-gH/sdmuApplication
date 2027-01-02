# APK 12,898 文件全量扫描台账与缺口候选（v3.6.0）

> 扫描快照：**2027-01-02T02:48:05-08:00** ｜ 数据源：`temp/jadx_final/sources/**/*.java`（脱壳 jadx_final）｜ HAP：`entry/src/main/ets/**/*.ets`（334 个 .ets）
> 交付：本报告 + [`apk_file_scan_v36.csv`](apk_file_scan_v36.csv)（12898 行逐文件台账）+ `temp/apk_fullscan_v36_out.json`（全量结构化结果）｜ 生成脚本：`temp/apk_fullscan_v36.py`
> 只读扫描：未修改 entry 代码、page_mapping、app.json5/README/build-profile/发布/软著；未 git commit/push。

## 一、扫描口径与全量分类

- **逐文件**：递归枚举 `temp/jadx_final/sources` 下全部 `.java`，排序后一行一文件；CSV 含表头 12899 行，rel_path 唯一。
- **分类顺序**：先判 `com/lysoft/` 业务命名空间 → 再从中拆 R/资源类；非业务按 R → BuildConfig → 第三方SDK → 孤立混淆包。业务源码=非 R 的 `com.lysoft.*`；R 类包含 `R.java`、`R$*.java`；BuildConfig 仅指 `BuildConfig.java`。
- **manifest**：`temp/manifest_components.txt`（aapt xmltree）338 个组件；业务 `com.lysoft.*` 229 个（activity 218 / receiver 7 / service 3 / activity-alias 1）；第三方/系统 SDK 109 个。
- **HAP 判定**：解析 `docs/page_mapping.md`（224 行：done 192 / no-source 29 / partial 1 / delete 2）+ HAP 源文件行数/占位检测 + 类名/源码注释/路由/端点/实体字段 + `docs/audit_misc_a_v36.md`、`docs/audit_people_b_v36.md` 的逐类审计结论。

### 1.1 文件分类精确计数（合计 12898）

| 口径 | 文件数 | 说明 |
|---|---:|---|
| 业务源码 business-source（com.lysoft.* 非R） | 2021 | 进入业务覆盖判定 |
| 业务 R 资源类 business-r（com.lysoft.*/R$*） | 420 | 21个R父类×20个维度；非功能源码，状态 r |
| 第三方/系统 SDK 源码 thirdparty-sdk | 10007 | androidx/kotlin/okhttp/okio/anet/org/com.*(非lysoft)/混淆b,c,d等；状态 sdk |
| 第三方 R 类 thirdparty-r | 415 | 140个包；非功能，状态 r |
| BuildConfig build-config | 34 | 第三方生成，状态 build-config |
| 其它-孤立混淆 other-obfuscated | 1 | a/a.java（27行，无命名空间可归属） |
| **合计** | **12898** | 校验：业务(源码+R)=2441；R合计=835；三方SDK+R+BuildConfig=10456 |

**第三方 SDK 口径（按包名前缀 top_pkg，Top 15）**：

| 包前缀 | 文件数 |  | 包前缀 | 文件数 |
|---|---:|---|---|---:|
| androidx | 1508 |  | com.huawei | 1202 |
| com.amap | 995 |  | com.google | 860 |
| org | 491 |  | com.xiaomi | 475 |
| com.umeng | 435 |  | com.tencent | 299 |
| com.bumptech | 266 |  | com.mob | 249 |
| com.alibaba | 226 |  | com.luck | 218 |
| com.taobao | 205 |  | anet | 204 |
| com.meizu | 198 |  | cn | 189 |

> 口径说明：`com.lysoft` 为业务包（2441 文件，其中 R 420 → 功能业务源码 2021）；`com.huawei/com.amap/com.autonavi/com.google/com.xiaomi/com.umeng/com.tencent/com.alibaba/com.taobao/com.baidu/com.mob/com.meizu/com.vivo/com.heytap/com.luck/com.bumptech/com.lxj/com.liulishuo/com.nostra13/com.github/...`、`androidx`、`kotlin`、`okhttp3`、`okio`、`org`、`cn`、`me`、`net`、`pl`、`pub`、`top`、`de`、`android`、`anet`、`anetwork`、`test2` 及混淆根 `b(Taobao)/c(Baidu Speech)/d(Xiaomi/IOpenID)` 均按第三方/SDK；`a/a.java` 单列其它-混淆。`com.blankj` 等清单示例名若 APK 内不存在则计数为 0（本 APK 无 com.blankj 包）。

## 二、覆盖状态总览（业务源码 2,021 个）

| 状态 | 业务类数 | 含义 |
|---|---:|---|
| mapped-covered | 204 | page_mapping done 显式命中且 HAP 非占位 |
| mapped-partial | 2 | 映射 partial（Index.ets ← MainActivity+MainFragment，两个MainActivity已消歧只计主页版） |
| covered-indirect | 749 | 未显式登记但 HAP 源码注释/新页/内嵌/替代/仅被覆盖类引用（含人工审计与自动归并） |
| launch-shell | 10 | 纯路由壳，目标页已覆盖 |
| deprecated | 60 | @Deprecated/死代码/旧版重复实现 |
| non-product | 4 | 空壳/调试/SDK透明壳/原生壳，不迁移 |
| needs-audit | 992 | 无足够证据，待下一轮模块审计（≠缺口） |
| **业务源码合计** | **2021** | 另有业务R 420（状态r）、第三方sdk 10007、r 835、build-config 34、other-obfuscated 1 |

全量 12,898 文件状态（CSV hap_coverage_status 列）：

| 状态 | 文件数 |
|---|---:|
| mapped-covered | 204 |
| mapped-partial | 2 |
| covered-indirect | 749 |
| launch-shell | 10 |
| deprecated | 60 |
| non-product | 4 |
| needs-audit | 992 |
| sdk | 10007 |
| r | 835 |
| build-config | 34 |
| other-obfuscated | 1 |
| **合计** | **12898** |

## 三、真实缺口候选（gap-candidate，0 个业务类）

> 均为有源码级/审计/负向证据的缺口候选，按模块分组；`P1/P2` 来自 `docs/audit_misc_a_v36.md`、`docs/audit_people_b_v36.md` 或 HAP 负向注释。未列在此处的新增缺口风险见第六节。

**缺口候选 kind 分布**：。


> **复核整改收口注记（2027-01-02）**：上一快照（01:10）的 32 个 gap-candidate（报销 V2 16、通用人员选择器 5、社交阅读 2、Ioffice/ZHY 2、反馈详情 1、待办详情 1、OA 日程 1、我的签到 1、学生搜索 1、蹭课审核列表 1、CDJS 绑定 1）已在 v3.6.0 复核整改中逐项落地或接入（31 项覆盖 + 1 项 V2 启动壳转 launch-shell，并带动 48 个支撑类归并）；本快照 gap-candidate=0。逐项证据见 `audit/v3.6.0/apk_scan_closure_v36.md` 与 CSV 的 evidence 列。

## 四、原「48 个未映射业务 Activity」逐项最新结论

> 列表来自 `docs/review_20270102_apk_fullcheck.md §五` 的 46 个类 + 该节词边界修正的 `PersonalDetailActivity`、`ReadActivity`（共 48）。下表为本次快照的逐项结论，证据列见 CSV/JSON 完整版。

| # | APK Activity | 最新状态 | kind | HAP 页 | 结论/证据（摘要） |
|---:|---|---|---|---|---|
| 1 | `MobileCampusSchoolCircleLaunchActivity` | **covered-indirect** | Activity | SocialLaunchPage.ets | HAP SocialLaunchPage.ets:4 1:1复刻 MobileCampusSchoolCircleLaunchActivity(native壳, 倒计时3秒); 非映射壳页, 已直接覆盖 |
| 2 | `MobileCampusSSOActivity` | **mapped-covered** | Activity | SsoLoginPage.ets | page_mapping done: SsoLoginPage.ets ← MobileCampusSSOActivity；HAP pages/SsoLoginPage.ets 315行；HAP快照: SsoLoginPage.ets(315行) |
| 3 | `TodoLaunchActivity` | **launch-shell** | Activity | TodoPage.ets | APK 41行纯启动壳: f1() which空→A=/todo/main(TodoMainActivity, HAP TodoPage.ets done); which非空→bundle{which:'jj'}同路由 |
| 4 | `TodoLaunchReadActivity` | **launch-shell** | Activity | TodoReadPage.ets | APK 33行纯启动壳: f1() g2(base.e.a.B='/todo/read')→TodoReadActivity; HAP TodoReadPage.ets done; audit_people_b §6 |
| 5 | `WorkApplyLaunchActivity` | **launch-shell** | Activity | WorkApplyPage.ets | APK 34行纯启动壳: f1() g2(a.O='/apply/work')→WorkApplyActivity; HAP WorkApplyPage.ets done |
| 6 | `IssueMainLaunchActivity` | **launch-shell** | Activity | OaIssuePage.ets | APK 34行纯启动壳: f1() g2(a.h1)→base/e/a.h1=mobile_campus_oa_issue_main='/issue/main'(strings.xml)→IssueMainActivity; HAP OaIssuePage.ets 已源码级实现(285+行) |
| 7 | `IssueNotificationLaunchActivity` | **launch-shell** | Activity | OaIssueNotificationPage.ets | APK 34行纯启动壳: f1() g2(a.k1)→mobile_campus_oa_issue_notification='/issue/notification'→IssueNotificationActivity; HAP OaIssueNotificationPage.ets 已实现(288+行) |
| 8 | `ReimburseLaunchActivityV2` | **launch-shell** | Activity | ReimburseProgramListV2Page.ets | [v3.6.0 复核整改] 34行V2启动壳：HAP 由 Index.ets YYID_ROUTES['newprojectreimbursement'] 与 EntryAbility.ets ACTION_ROUTE_MAP['sdgy_newProjectReimbursement'] 直达 ReimburseProgramListV2Page.ets（等价外壳路由） |
| 9 | `ScoreLaunchActivity` | **launch-shell** | Activity | ScorePage.ets | APK 34行纯启动壳: f1() g2(a.P0='/score/main')→ScoreMainActivity; HAP ScorePage.ets/StudentScorePage.ets done |
| 10 | `SchoolLaunchActivity` | **launch-shell** | Activity | SchoolSceneryPage.ets | APK 34行纯启动壳: f1() g2(a.a1='/school/scenery')→SchoolSceneryActivity; HAP SchoolSceneryPage.ets done |
| 11 | `MobileCampusReadingLaunchActivity` | **launch-shell** | Activity | ReadingPage.ets | APK 34行纯启动壳: f1() g2(a.W='/reading/main')→MobileCampusReadingActivity; HAP ReadingPage.ets已覆盖; audit_people_b §3.1/§6(另有G6入口未接线残余) |
| 12 | `MainNotificationActivity` | **deprecated** | Activity | — | APK 源码顶层类标注 @Deprecated（com/lysoft/android/report/mobile_campus/module/main/view/MainNotificationActivity.java），且未登记为现役映射；旧实现不单独补齐 |
| 13 | `ScheduleActivity` | **deprecated** | Activity | — | APK 源码顶层类标注 @Deprecated（com/lysoft/android/lyyd/schedule/view/ScheduleActivity.java），且未登记为现役映射；旧实现不单独补齐 |
| 14 | `SuperviseEditActivity` | **deprecated** | Activity | — | APK 源码顶层类标注 @Deprecated（com/lysoft/android/lyyd/supervise/view/SuperviseEditActivity.java），且未登记为现役映射；旧实现不单独补齐 |
| 15 | `PersonSelectorActivity` | **deprecated** | Activity | — | APK 源码顶层类标注 @Deprecated（com/lysoft/android/lyyd/base/view/PersonSelectorActivity.java），且未登记为现役映射；旧实现不单独补齐 |
| 16 | `ChooseEnvironmentActivity` | **non-product** | Activity | — | audit_misc_a_v36.md §6.3: 开发调试工具'联奕端服务器'切换; 无调用方/无filter; 发布版不应暴露, 不迁移 |
| 17 | `MobileCampusLoginActivity` | **manifest-only-no-source** | Activity | — | manifest 有组件（L410）但脱壳源码中无该 .java 文件（无源码），登录链已由 MobileCampusLoginNewActivity→LoginPage 覆盖 |
| 18 | `UnifyTodoActivity` | **covered-indirect** | Activity | UnifyTodoPage.ets | 新页直接翻译(扫描快照已落地): HAP UnifyTodoPage.ets:21 源码级翻译 UnifyTodoActivity(531行)+UnifyTodoFragment(270)+adapter/widget; task-8 completed; mapping表未同步 |
| 19 | `WebViewWithHtmlActivity` | **covered-indirect** | Activity | UnifyNotificationPage.ets | audit_misc_a_v36.md §2 已覆盖(内嵌): 唯一调用方UnifyNotificationActivity2→HAP UnifyNotificationPage.ets:43,511,523,961 页内详情浮层(RichText+FilePreviewHelper); 残余P3: 复杂HTML/图片放大/JS能力降级 |
| 20 | `PrivacyPolicyActivity` | **mapped-covered** | Activity | PrivacySettingsPage.ets,PrivacyTextPage.ets | page_mapping done: PrivacySettingsPage.ets ← PrivacyPolicyActivity；HAP pages/PrivacySettingsPage.ets 196行；page_mapping done: PrivacyTextPage.ets ← PrivacyPolicyActivity；HAP pages/PrivacyTextPage.ets 231行；HAP快照: PrivacySettingsPage.ets(196行) |
| 21 | `FingerBindDeviceForCdjsActivity` | **mapped-covered** | Activity | FingerBindDeviceForCdjsPage.ets | [v3.6.0 复核整改] FingerBindDeviceForCdjsPage.ets 575行 + FingerCdjsBindModel：CDJS/GXMD 短信验证(loginBySms/SendSms codeNum)+CAS 绑定；page_mapping done；commit 901f1ea；HAP快照: FingerBindDeviceForCdjsPage.ets(576行) |
| 22 | `InputIdentifyCodeWithChangeDeviceActivity` | **mapped-covered** | Activity | InputIdentifyCodeChangePage.ets | page_mapping done: InputIdentifyCodeChangePage.ets ← InputIdentifyCodeWithChangeDeviceActivity；HAP pages/InputIdentifyCodeChangePage.ets 159行；HAP快照: InputIdentifyCodeChangePage.ets(159行) |
| 23 | `ContactDepartmentActivity` | **mapped-covered** | Activity | ContactDepartmentPage.ets | page_mapping done: ContactDepartmentPage.ets ← ContactDepartmentActivity；HAP pages/ContactDepartmentPage.ets 767行；HAP快照: ContactDepartmentPage.ets(767行) |
| 24 | `AddScheduleActivity` | **mapped-covered** | Activity | ScheduleAddPage.ets | page_mapping done: ScheduleAddPage.ets ← AddScheduleActivity；HAP pages/ScheduleAddPage.ets 306行；HAP快照: ScheduleAddPage.ets(306行) |
| 25 | `AddMeetingActivity` | **mapped-covered** | Activity | MeetingAddPage.ets | page_mapping done: MeetingAddPage.ets ← AddMeetingActivity；HAP pages/MeetingAddPage.ets 917行；HAP快照: MeetingAddPage.ets(917行) |
| 26 | `TodoSearchPersonSelectedActivity` | **mapped-covered** | Activity | TodoPersonSelectedPage.ets | page_mapping done: TodoPersonSelectedPage.ets ← TodoSearchPersonSelectedActivity；HAP pages/TodoPersonSelectedPage.ets 400行；[快照校验] audit_people_b §G1 曾判其mock，但扫描时 HAP TodoPersonSelectedPage.ets 已重写为 400 行(mtime 2027-01-02T00:22:03-08:00, Api |
| 27 | `IssueMainActivity` | **mapped-covered** | Activity | OaIssuePage.ets | page_mapping done: OaIssuePage.ets ← IssueMainActivity；HAP pages/OaIssuePage.ets 300行；HAP快照: OaIssuePage.ets(300行) |
| 28 | `IssueDetailActivity` | **mapped-covered** | Activity | OaIssueDetailPage.ets | page_mapping done: OaIssueDetailPage.ets ← IssueDetailActivity；HAP pages/OaIssueDetailPage.ets 731行；HAP快照: OaIssueDetailPage.ets(731行) |
| 29 | `IssueApplyActivity` | **mapped-covered** | Activity | OaIssueApplyPage.ets | page_mapping done: OaIssueApplyPage.ets ← IssueApplyActivity；HAP pages/OaIssueApplyPage.ets 582行；HAP快照: OaIssueApplyPage.ets(582行) |
| 30 | `IssuePushActivity` | **mapped-covered** | Activity | OaIssuePushPage.ets | page_mapping done: OaIssuePushPage.ets ← IssuePushActivity；HAP pages/OaIssuePushPage.ets 419行；HAP快照: OaIssuePushPage.ets(419行) |
| 31 | `IssueNotificationActivity` | **mapped-covered** | Activity | OaIssueNotificationPage.ets | page_mapping done: OaIssueNotificationPage.ets ← IssueNotificationActivity；HAP pages/OaIssueNotificationPage.ets 288行；HAP快照: OaIssueNotificationPage.ets(288行) |
| 32 | `ProgramListActivityV2` | **mapped-covered** | Activity | ReimburseProgramListV2Page.ets | [v3.6.0 复核整改] ReimburseProgramListV2Page.ets 296行：GET api/newProject/reimbursement → 动态 PARAM_LIST 行；模型 ReimburseV2Model.ets(114)/API ReimburseV2Api.ets(176)；page_mapping done；commit 901f1ea；HAP快照: ReimburseProgramListV2Page.ets(296行) |
| 33 | `ReceiptListActivityV2` | **mapped-covered** | Activity | ReimburseReceiptListV2Page.ets | [v3.6.0 复核整改] ReimburseReceiptListV2Page.ets 470行：双 Tab 未报销/已报销 POST api/newProject/unreimbursed/reimbursed {PROJECT_ID}；内嵌 ReimburseDetailDialogV2 弹窗；page_mapping done；commit 901f1ea；HAP快照: ReimburseReceiptListV2Page.ets(470行) |
| 34 | `SchoolLocationActivity` | **mapped-covered** | Activity | SchoolLocationPage.ets | [v3.6.0 复核整改] SchoolLocationPage.ets 494行：我的签到（userplace/findOpenPermission/findPunchCardRecord/addPunchCardRecord）；Index/AppSearch YYID location_sign_in + EntryAbility action + SchoolMapPage 入口；commit 2dde7ad；HAP快照: SchoolLocationPage.ets( |
| 35 | `ScoreListActivity` | **mapped-covered** | Activity | ScoreHistoryPage.ets | page_mapping done: ScoreHistoryPage.ets ← ScoreListActivity；HAP pages/ScoreHistoryPage.ets 2224行；HAP快照: ScoreHistoryPage.ets(2224行) |
| 36 | `ScoreDetailActivity` | **mapped-covered** | Activity | ScoreHistoryPage.ets | page_mapping done: ScoreHistoryPage.ets ← ScoreDetailActivity；HAP pages/ScoreHistoryPage.ets 2224行；HAP快照: ScoreHistoryPage.ets(2224行) |
| 37 | `BreakfastReportActvity` | **covered-indirect** | Activity | BreakfastReportPage.ets | 新页直接翻译(扫描快照已落地): HAP BreakfastReportPage.ets:14-18 源码级翻译 BreakfastReportActvity(239行, 班级排行H5 rank/breakfast/getClassRank+ybginterface桥); task-10 completed; page_mapping尚未同步(原inventory未映射) |
| 38 | `TotalRankActivity` | **mapped-covered** | Activity | BreakfastRankPage.ets | page_mapping done: BreakfastRankPage.ets ← TotalRankActivity；HAP pages/BreakfastRankPage.ets 183行；HAP快照: BreakfastRankPage.ets(183行) |
| 39 | `ReadDetailActivity` | **mapped-covered** | Activity | SocialReadDetailPage.ets | [v3.6.0 复核整改] SocialReadDetailPage.ets：阅读文章 WebView（accessToken cookie/addViewNum）；page_mapping done；commit 901f1ea；HAP快照: SocialReadDetailPage.ets(276行) |
| 40 | `CommonUserSelectorActivity` | **mapped-covered** | Activity | UserSelectorPage.ets | [v3.6.0 复核整改] UserSelectorPage.ets 1259行：通用人员选择器（组织树/快捷/搜索/已选；真实接口）；page_mapping done；commit 901f1ea；HAP快照: UserSelectorPage.ets(1259行) |
| 41 | `LightAppActivity` | **deprecated** | Activity | — | APK 源码顶层类标注 @Deprecated（com/lysoft/android/lyyd/report/baseapp/work/multimodule/webview/webviewImpl/LightAppActivity.java），且未登记为现役映射；旧实现不单独补齐 |
| 42 | `MoveCurTaskToFrontActivity` | **non-product** | Activity | — | audit_misc_a_v36.md §6.4: native onCreate壳(15行, SSO任务栈辅助); 无布局/无Java业务; 反编译不可见, 不属UI翻译 |
| 43 | `ScanBookQRActivity` | **deprecated** | Activity | — | audit_misc_a_v36.md §7.1 旧版废弃: 旧ZXing SurfaceView扫码(340行), 全源码无 startActivity 指向它(仅解码Handler持有类型); 现役 QrCodeScanActivity 已由 HAP QrCodeScanPage 覆盖 |
| 44 | `ScanBookQRNewActivity` | **covered-indirect** | Activity | QrCodeScanPage.ets;MeetingDetailPage.ets;MeetingWeekPlanPage.ets | audit_misc_a_v36.md §7.2 主体已覆盖: 通用扫码/会议扫码由 QrCodeScanPage + MeetingDetailPage.ets:411/MeetingWeekPlanPage.ets:164 内联ScanKit承接; 残余P3: h5Scan JS桥 |
| 45 | `DispatchFeedbackNotifyActivity` | **non-product** | Activity | — | audit_misc_a_v36.md §6.2: 空壳Activity(30行, J1=0无布局/f1空), manifest无filter、全源码无引用; 真实反馈功能由FeedbackPage/FeedbackRecordPage覆盖 |
| 46 | `VpnOperateActivity` | **non-product** | Activity | — | audit_misc_a_v36.md §6.1: 三方VPN SDK透明中转壳(vpn_empty布局); 无调用方/无独立功能; 闭源operator未注入必NPE; 不迁移 |
| 47 | `PersonalDetailActivity` | **deprecated** | Activity | PersonalDetailPage.ets | audit_misc_a_v36.md §4: 旧版'我的资料'布局(657行, ARouter /personal/detail), 非独立功能; HAP按新版PersonalDetailPage→PersonalDetailNewActivity翻译; 旧版独有教师证件照/头像上传差异见审计§4(P2残余) |
| 48 | `ReadActivity` | **mapped-covered** | Activity | SocialReadListPage.ets | [v3.6.0 复核整改] SocialReadListPage.ets：校园动态阅读列表（freshpapers 分页 10）；page_mapping done；commit 901f1ea；HAP快照: SocialReadListPage.ets(334行) |

**48 个最新状态汇总**：mapped-covered 22；launch-shell 9；deprecated 7；covered-indirect 5；non-product 4；manifest-only-no-source 1。

补充说明：**`MobileCampusLoginActivity` manifest 有组件但脱壳源码无该类**（MobileCampusLoginActivity L410），HAP 登录链对应 `MobileCampusLoginNewActivity`→LoginPage(done)；`ScoreLaunchActivity` 等壳目标页已覆盖；`ReimburseLaunchActivityV2` 因目标 V2 整链未实现仍为真实缺口候选。本轮 48 项中此前已由 gap_fill_round1 改 done 的 OA 5 页、BreakfastRank、SocialHome、TodoDepartment 相关 Activity 均归为 mapped-covered/covered-indirect；`BreakfastReportActvity`、`ContactDepartmentActivity`、`UnifyTodoActivity` 在扫描快照前已被并行 worker 新页覆盖（covered-indirect，待同步映射）。

## 五、未映射/待审计候选（needs-audit，992 个业务类）

> `needs-audit` = 映射表未登记 + HAP 无正向翻译引用 + 引用图无法归并到已覆盖类；**是待下一轮审计的工作集，不等于缺口**。其中混淆短名类、支撑类（Adapter/Entity/Widget）数量较多；真实缺口候选人已单列在第三节。完整名单见 CSV（hap_coverage_status=needs-audit）与 JSON `candidates.needs_audit*`。

**needs-audit kind 分布**：Other 274、Widget 237、Interface 130、Network 84、Adapter 73、Entity 63、Dialog 49、Util 43、Model 10、Enum 9、Fragment 6、Service 5、Receiver 4、Activity 3、Provider 2。

### Top Activity 候选（共 3，列前 3）

| # | 类 | 模块 | 行数 | manifest | 引用方数 | 证据摘要 |
|---:|---|---|---:|---|---:|---|
| 1 | `AppSearchActivity` | mobile_campus.module.app | 670 | activity | 0 | ARouter旧路由 /app/search→app/view/AppSearchActivity(669行); HAP AppSearchPage只覆盖newUI版 /app/AppSearchActivity; APK内无调用方; 是否外部/旧入口仍用待审计 |
| 2 | `CourseDetailActivity` | lyyd.schedule | 608 | activity | 0 | 同名重复实现待审计: schedule版607行(layout mobile_campus_schedule_course_detail); APK无显式调用方/无ARouter; HAP CourseDetailPage.ets:16明确翻译timetable版; manifest有登记但用途待确认(可能旧版) |
| 3 | `MainActivity` | lyyd.report | 53 | activity | 0 | 52行WebView测试壳(native onCreate+shouldInterceptRequest替换jQuery CDN为assets/index.js); HAP Index.ets映射的是 mobile_campus.module.MainActivity(1695行)非本类; 是否产品功能待审计 |

### Top Fragment 候选（共 6，列前 6）

| # | 类 | 模块 | 行数 | manifest | 引用方数 | 证据摘要 |
|---:|---|---|---:|---|---:|---|
| 1 | `AppFragmentV2` | mobile_campus.module.app | 703 | — | 2 | 无 page_mapping 登记；HAP 提及2次但非正向翻译语境(未翻译/无对应页等)，仅作线索；APK 引用方 2 个(needs-audit:1,covered-indirect:1) |
| 2 | `PostListFragment` | lyyd.social.social | 413 | — | 3 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 3 个(needs-audit:1,deprecated:1,covered-indirect:1) |
| 3 | `MarketFragment` | mobile_campus.module.app | 398 | — | 2 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 2 个(needs-audit:1,covered-indirect:1) |
| 4 | `CustomContactSubFragment` | lyyd.contact | 58 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 5 | `NullFragment` | mobile_campus.module.app | 45 | — | 1 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 1 个(needs-audit:1) |
| 6 | `ScoreFragment` | lyyd.score | 12 | — | 3 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 3 个(covered-indirect:1,mapped-covered:1,pending:1)；实体字段HAP命中 2/3 |

### Top Dialog 候选（共 49，列前 25）

| # | 类 | 模块 | 行数 | manifest | 引用方数 | 证据摘要 |
|---:|---|---|---:|---|---:|---|
| 1 | `SocialDialog` | lyyd.report.baseapp | 142 | — | 7 | 无 page_mapping 登记；HAP 提及5次但非正向翻译语境(未翻译/无对应页等)，仅作线索；APK 引用方 7 个(covered-indirect:4,mapped-covered:2,pending:1) |
| 2 | `FingerDialog` | lyyd.report.baselibrary | 138 | — | 1 | 无 page_mapping 登记；HAP 提及1次但非正向翻译语境(未翻译/无对应页等)，仅作线索；APK 引用方 1 个(pending:1) |
| 3 | `MobileCampusAbstractCustomContentCancelSureDialog` | lyyd.base | 130 | — | 1 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 1 个(pending:1) |
| 4 | `PermissionGrantDialog` | lyyd.report.baselibrary | 126 | — | 1 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 1 个(needs-audit:1) |
| 5 | `AbstractCustomContentCancelSureDialog` | lyyd.report.baselibrary | 88 | — | 2 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 2 个(pending:2) |
| 6 | `LocationAccessDialog` | lyyd.report.baseapp | 78 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 7 | `SelectWidgetDialog` | lyyd.oa.todo | 74 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 8 | `AbstractOnlyListViewDialog` | lyyd.report.baseapp | 56 | — | 3 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 3 个(pending:3) |
| 9 | `LoadingDialog` | lyyd.report.baselibrary | 51 | — | 0 | 无 page_mapping 登记；HAP 提及1次但非正向翻译语境(未翻译/无对应页等)，仅作线索；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 10 | `TipsDialog` | mobile_campus.commond | 21 | — | 5 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 5 个(covered-indirect:2,mapped-partial:1,mapped-covered:1) |
| 11 | `DownloadDialog` | lyyd.oa.todo | 18 | — | 1 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 1 个(pending:1) |
| 12 | `b` | lyyd.social.market | 299 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 13 | `a` | lyyd.social.social | 278 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 14 | `a` | lyyd.report.baseapp | 270 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 15 | `a` | lyyd.feedback | 264 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 16 | `a` | mobile_campus.module.app | 247 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 17 | `h` | mobile_campus.module.main | 242 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 18 | `b` | lyyd.report.baseapp | 229 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 19 | `e` | lyyd.social.market | 219 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 20 | `e` | lyyd.oa.todo | 206 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 21 | `b` | lyyd.meeting | 202 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 22 | `c` | lyyd.report.baseapp | 192 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 23 | `f` | mobile_campus.module.main | 163 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 24 | `a` | lyyd.student_score | 158 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 25 | `b` | mobile_campus.module.launch | 149 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |

### Top Model 候选（共 10，列前 10）

| # | 类 | 模块 | 行数 | manifest | 引用方数 | 证据摘要 |
|---:|---|---|---:|---|---:|---|
| 1 | `MobileCampusFragmentMyPageBindingImpl` | mobile_campus.generated | 158 | — | 1 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 1 个(needs-audit:1) |
| 2 | `DataBinderMapperImpl` | mobile_campus.DataBinderMapperImpl | 119 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用）；实体字段HAP命中 0/1 |
| 3 | `MobileCampusMessageReportItemBindingImpl` | mobile_campus.generated | 108 | — | 1 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 1 个(needs-audit:1) |
| 4 | `MobileCampusActivitySettingBindingImpl` | mobile_campus.generated | 93 | — | 1 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 1 个(needs-audit:1) |
| 5 | `OPPNameSmsEmailImpl` | lyyd.meeting | 80 | — | 1 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 1 个(pending:1) |
| 6 | `DataBinderMapperImpl` | lyyd.report | 78 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用）；实体字段HAP命中 0/1 |
| 7 | `DataBinderMapperImpl` | lyyd.inspection | 74 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用）；实体字段HAP命中 0/1 |
| 8 | `OPPNameMailImpl` | lyyd.meeting | 73 | — | 1 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 1 个(pending:1) |
| 9 | `OPPNameSmsImpl` | lyyd.meeting | 73 | — | 1 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 1 个(pending:1) |
| 10 | `OPPNameImpl` | lyyd.meeting | 65 | — | 1 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 1 个(pending:1) |

### Top Util 候选（共 43，列前 25）

| # | 类 | 模块 | 行数 | manifest | 引用方数 | 证据摘要 |
|---:|---|---|---:|---|---:|---|
| 1 | `DBUtil` | lyyd.report.baselibrary | 141 | — | 3 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 3 个(needs-audit:3) |
| 2 | `DBHelper` | lyyd.report.baselibrary | 100 | — | 1 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 1 个(pending:1) |
| 3 | `DBYBG3_SQLiteOpenHelper` | lyyd.report.baseapp | 77 | — | 1 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 1 个(needs-audit:1) |
| 4 | `DeviceUuidFactory` | lyyd.report.baselibrary | 43 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 5 | `XmlUtil` | lyyd.report.baselibrary | 15 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 6 | `a` | mobile_campus.module.app | 430 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 7 | `f` | lyyd.report.baseapp | 425 | — | 5 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 5 个(covered-indirect:2,needs-audit:2,pending:1) |
| 8 | `g` | lyyd.report.baselibrary | 394 | — | 5 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 5 个(needs-audit:4,deprecated:1) |
| 9 | `b` | lyyd.school | 306 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 10 | `f` | lyyd.report.baselibrary | 260 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 11 | `b` | mobile_campus.module.app | 218 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 12 | `b` | lyyd.report.baselibrary | 211 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 13 | `a` | lyyd.report.baselibrary | 195 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 14 | `c` | lyyd.report.baselibrary | 135 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 15 | `a` | lyyd.report.baselibrary | 131 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 16 | `e` | lyyd.report.baselibrary | 109 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 17 | `c` | lyyd.report.baselibrary | 106 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 18 | `e` | lyyd.report.baselibrary | 105 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 19 | `d` | lyyd.report.baselibrary | 102 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 20 | `z` | lyyd.report.baselibrary | 99 | — | 2 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 2 个(needs-audit:1,covered-indirect:1) |
| 21 | `a` | lyyd.report.baselibrary | 95 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 22 | `a` | lyyd.report.baselibrary | 70 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 23 | `a` | lyyd.report.baselibrary | 62 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 24 | `a` | lyyd.timetable | 57 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 25 | `a` | lyyd.report.baselibrary | 56 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |

### Top Service 候选（共 5，列前 5）

| # | 类 | 模块 | 行数 | manifest | 引用方数 | 证据摘要 |
|---:|---|---|---:|---|---:|---|
| 1 | `ScreenShotService` | lyyd.feedback | 365 | service | 2 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 2 个(pending:2)；manifest service 组件(L867)需单独核对系统/后台能力 |
| 2 | `DataLayerListenerService` | lyyd.timetable | 205 | service | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用）；manifest service 组件(L1243)需单独核对系统/后台能力 |
| 3 | `DeskWidgetLaunchService` | lyyd.timetable | 67 | service | 3 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 引用方 3 个(covered-indirect:2,needs-audit:1)；manifest service 组件(L1236)需单独核对系统/后台能力 |
| 4 | `CrashReportService` | lyyd.report.baselibrary | 73 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 5 | `CrashService` | lyyd.report.baselibrary | 12 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |

### Top Receiver 候选（共 4，列前 4）

| # | 类 | 模块 | 行数 | manifest | 引用方数 | 证据摘要 |
|---:|---|---|---:|---|---:|---|
| 1 | `TimeTableAlarmReceiver` | lyyd.timetable | 230 | receiver | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用）；manifest receiver 组件(L1200)需单独核对系统/后台能力 |
| 2 | `TimeTableWearAlarmReceiver` | lyyd.timetable | 129 | receiver | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用）；manifest receiver 组件(L1207)需单独核对系统/后台能力 |
| 3 | `MyExamAlarmReceiver` | lyyd.examination | 74 | receiver | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用）；manifest receiver 组件(L1101)需单独核对系统/后台能力 |
| 4 | `MeizuTestReceiver` | lyyd.report.baselibrary | 8 | receiver | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用）；manifest receiver 组件(L1498)需单独核对系统/后台能力 |

### Top Provider 候选（共 2，列前 2）

| # | 类 | 模块 | 行数 | manifest | 引用方数 | 证据摘要 |
|---:|---|---|---:|---|---:|---|
| 1 | `DayCourseWidgetProvider` | lyyd.timetable | 283 | — | 0 | 无 page_mapping 登记；HAP 提及1次但非正向翻译语境(未翻译/无对应页等)，仅作线索；APK 内无按名解析到的引用（短名混淆/反射/未使用） |
| 2 | `TuikitFileProvider` | lyyd.report.baselibrary | 8 | — | 0 | 无 page_mapping 登记；HAP 无严格正向翻译引用；APK 内无按名解析到的引用（短名混淆/反射/未使用） |

### 其它 kind 计数

| kind | needs-audit | mapped-covered | covered-indirect | deprecated | gap-candidate | 其它 | 合计 |
|---|---:|---:|---:|---:|---:|---:|---:|
| Widget | 237 | 2 | 135 | 22 | 0 | 0 | 396 |
| Other | 274 | 0 | 48 | 3 | 0 | 0 | 325 |
| Adapter | 73 | 2 | 182 | 12 | 0 | 0 | 269 |
| Entity | 63 | 0 | 198 | 1 | 0 | 0 | 262 |
| Activity | 3 | 182 | 18 | 10 | 0 | 15 | 228 |
| Interface | 130 | 0 | 16 | 3 | 0 | 0 | 149 |
| Network | 84 | 0 | 11 | 0 | 0 | 0 | 95 |
| Dialog | 49 | 1 | 36 | 0 | 0 | 0 | 86 |
| Util | 43 | 0 | 43 | 0 | 0 | 0 | 86 |
| Fragment | 6 | 17 | 43 | 9 | 0 | 1 | 76 |
| Enum | 9 | 0 | 9 | 0 | 0 | 0 | 18 |
| Model | 10 | 0 | 5 | 0 | 0 | 0 | 15 |
| Receiver | 4 | 0 | 4 | 0 | 0 | 0 | 8 |
| Service | 5 | 0 | 0 | 0 | 0 | 0 | 5 |
| Provider | 2 | 0 | 1 | 0 | 0 | 0 | 3 |

## 六、按模块覆盖汇总（业务源码 2,021）

> 按包路径模块；`needs-audit` 占比高说明该模块仍有较多未核实的 Adapter/Entity/混淆类等支撑代码，不一定代表功能缺口。

| 模块 | 合计 | mapped-covered | covered-indirect | pending-sync/partial | launch-shell | deprecated/non-product | gap-candidate | needs-audit |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| lyyd.report.baselibrary | 394 | 6 | 118 | 0 | 0 | 13 | 0 | 257 |
| mobile_campus.module.main | 219 | 11 | 128 | 1 | 0 | 18 | 0 | 61 |
| lyyd.report.baseapp | 187 | 2 | 43 | 0 | 0 | 5 | 0 | 137 |
| lyyd.timetable | 93 | 12 | 27 | 0 | 0 | 1 | 0 | 53 |
| lyyd.base | 86 | 4 | 31 | 0 | 0 | 12 | 0 | 39 |
| lyyd.meeting | 84 | 10 | 37 | 0 | 0 | 1 | 0 | 36 |
| mobile_campus.module.app | 84 | 12 | 34 | 0 | 0 | 4 | 0 | 34 |
| lyyd.oa.todo | 77 | 10 | 40 | 0 | 2 | 0 | 0 | 25 |
| lyyd.school | 51 | 5 | 16 | 0 | 2 | 0 | 0 | 28 |
| lyyd.contact | 44 | 9 | 13 | 0 | 0 | 0 | 0 | 22 |
| lyyd.examination | 42 | 3 | 15 | 0 | 0 | 0 | 0 | 24 |
| lyyd.reimburse | 39 | 10 | 22 | 0 | 1 | 1 | 0 | 5 |
| lyyd.social.social | 38 | 8 | 16 | 0 | 0 | 1 | 0 | 13 |
| lyyd.supervise | 37 | 11 | 19 | 0 | 0 | 1 | 0 | 6 |
| mobile_campus.module.my | 37 | 18 | 14 | 0 | 0 | 1 | 0 | 4 |
| lyyd.score | 35 | 5 | 13 | 0 | 1 | 1 | 0 | 15 |
| lyyd.schedule | 34 | 7 | 12 | 0 | 0 | 3 | 0 | 12 |
| lyyd.student_score | 33 | 4 | 17 | 0 | 0 | 0 | 0 | 12 |
| mobile_campus.module.launch | 27 | 11 | 10 | 0 | 0 | 0 | 0 | 6 |
| mobile_campus.module.b | 25 | 0 | 6 | 0 | 0 | 0 | 0 | 19 |
| mobile_campus.reading | 25 | 3 | 18 | 0 | 1 | 0 | 0 | 3 |
| mobile_campus.module.c | 24 | 0 | 2 | 0 | 0 | 0 | 0 | 22 |
| lyyd.inspection | 23 | 5 | 8 | 0 | 0 | 1 | 0 | 9 |
| lyyd.social.friendship | 23 | 3 | 5 | 0 | 0 | 0 | 0 | 15 |
| lyyd.oa.selector | 22 | 6 | 15 | 0 | 0 | 0 | 0 | 1 |
| lyyd.feedback | 20 | 3 | 11 | 0 | 0 | 0 | 0 | 6 |
| lyyd.oa.issue | 20 | 6 | 10 | 0 | 2 | 0 | 0 | 2 |
| lyyd.oa.workapply | 19 | 6 | 7 | 0 | 1 | 0 | 0 | 5 |
| lyyd.attendance | 18 | 2 | 12 | 0 | 0 | 1 | 0 | 3 |
| lyyd.social.market | 17 | 3 | 7 | 0 | 0 | 0 | 0 | 7 |
| lyyd.social.d | 12 | 0 | 0 | 0 | 0 | 0 | 0 | 12 |
| mobile_campus.module.a | 12 | 0 | 1 | 0 | 0 | 0 | 0 | 11 |
| mobile_campus.commond | 11 | 0 | 2 | 0 | 0 | 0 | 0 | 9 |
| mobile_campus.module.yiban | 8 | 2 | 6 | 0 | 0 | 0 | 0 | 0 |
| lyyd.report | 7 | 0 | 1 | 0 | 0 | 0 | 0 | 6 |
| lyyd.oa.c | 6 | 0 | 0 | 0 | 0 | 0 | 0 | 6 |
| mobile_campus.generated | 6 | 0 | 1 | 0 | 0 | 0 | 0 | 5 |
| mobile_campus.module.d | 6 | 0 | 1 | 0 | 0 | 0 | 0 | 5 |
| lyyd.student_report.breakfastReport | 5 | 2 | 2 | 0 | 0 | 0 | 0 | 1 |
| lyyd.student_report.studyReport | 5 | 2 | 2 | 0 | 0 | 0 | 0 | 1 |
| lyyd.oa.b | 4 | 0 | 0 | 0 | 0 | 0 | 0 | 4 |
| lyyd.oa.d | 4 | 0 | 0 | 0 | 0 | 0 | 0 | 4 |
| lyyd.social.c | 4 | 0 | 0 | 0 | 0 | 0 | 0 | 4 |
| lyyd.student_report.c | 4 | 0 | 0 | 0 | 0 | 0 | 0 | 4 |
| lyyd.student_report.d | 4 | 0 | 0 | 0 | 0 | 0 | 0 | 4 |
| lyyd.student_report.e | 4 | 0 | 0 | 0 | 0 | 0 | 0 | 4 |
| lyyd.student_report.f | 4 | 0 | 0 | 0 | 0 | 0 | 0 | 4 |
| lyyd.student_report.g | 4 | 0 | 0 | 0 | 0 | 0 | 0 | 4 |
| lyyd.student_report.libraryReport | 4 | 1 | 2 | 0 | 0 | 0 | 0 | 1 |
| mobile_campus.b | 4 | 0 | 0 | 0 | 0 | 0 | 0 | 4 |
| lyyd.oa.a | 3 | 0 | 0 | 0 | 0 | 0 | 0 | 3 |
| lyyd.social.base | 3 | 0 | 1 | 0 | 0 | 0 | 0 | 2 |
| lyyd.student_report.gradeReport | 3 | 1 | 1 | 0 | 0 | 0 | 0 | 1 |
| lyyd.student_report.onecardReport | 3 | 1 | 1 | 0 | 0 | 0 | 0 | 1 |
| mobile_campus.module.e | 3 | 0 | 0 | 0 | 0 | 0 | 0 | 3 |
| lyyd.report.config | 2 | 0 | 1 | 0 | 0 | 0 | 0 | 1 |
| lyyd.social.a | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 1 |
| lyyd.social.b | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 1 |
| lyyd.student_report.TypeInfo | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 1 |
| lyyd.student_report.a | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 1 |
| lyyd.student_report.b | 1 | 0 | 1 | 0 | 0 | 0 | 0 | 0 |
| mobile_campus.DataBinderMapperImpl | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 1 |
| mobile_campus.a | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 1 |
| mobile_campus.module.MainActivity | 1 | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| mobile_campus.module.SDAdaptiveTextView | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 1 |

## 七、manifest 组件与 HAP 新页/映射异常

- manifest 总组件 338：activity 264、activity-alias 2、service 37、receiver 19、provider 16；业务组件 229：activity 218、activity-alias 1、service 3、receiver 7。
- **manifest 有组件、脱壳源码无对应 .java（3）**：activity-alias `WXEntryActivity`（manifest L2205，com/lysoft/android/lyyd/report/mobile/sdgy/wxapi/WXEntryActivity.java）；receiver `JpushReceiver`（manifest L284，com/lysoft/android/report/mobile_campus/commond/jpush/JpushReceiver.java）；activity `MobileCampusLoginActivity`（manifest L410，com/lysoft/android/report/mobile_campus/module/launch/view/MobileCampusLoginActivity.java）
- **业务 manifest 非 Activity 组件**（services/receivers/provider/alias）大多为系统/后台能力，见 JSON `manifest.business_manifest_files`；本项目 HAP 未逐项映射为同名组件，状态按证据为 needs-audit（无自动覆盖）。
- **HAP 扫描快照**：共 334 个 .ets 文件；占位检测命中 16 个；新增/未登记 page_mapping 的 HAP 文件 112 个（见下表）。

| HAP 文件（未在 page_mapping 页名集合） | 行数 | mtime | 备注 |
|---|---:|---|---|
| `common/AdaptiveLayoutHelper.ets` | 205 | 2026-11-23T05:57:00-08:00 | model/network/common 支持文件 |
| `common/AiHelper.ets` | 20 | 2026-11-22T23:36:08-08:00 | model/network/common 支持文件 |
| `common/BarcodeHelper.ets` | 356 | 2026-11-23T05:30:11-08:00 | model/network/common 支持文件 |
| `common/BiometricAuthHelper.ets` | 648 | 2026-11-25T01:18:55-08:00 | model/network/common 支持文件 |
| `common/BreakpointSystem.ets` | 478 | 2026-11-23T05:56:58-08:00 | model/network/common 支持文件 |
| `common/FilePreviewHelper.ets` | 490 | 2026-11-23T05:57:18-08:00 | model/network/common 支持文件 |
| `common/HoldingHandHelper.ets` | 195 | 2027-01-02T00:04:27-08:00 | model/network/common 支持文件 |
| `common/ImmersiveLightHelper.ets` | 150 | 2027-01-02T00:12:06-08:00 | model/network/common 支持文件 |
| `common/LiveViewIntentHelper.ets` | 320 | 2027-01-02T00:08:21-08:00 | model/network/common 支持文件 |
| `common/NluEntityHelper.ets` | 492 | 2026-11-23T06:21:18-08:00 | model/network/common 支持文件 |
| `common/OperatingHandHelper.ets` | 204 | 2027-01-02T00:06:47-08:00 | model/network/common 支持文件 |
| `common/PasteHelper.ets` | 148 | 2026-11-23T02:28:22-08:00 | model/network/common 支持文件 |
| `common/PerformanceSchedulerHelper.ets` | 264 | 2026-11-23T16:27:42-08:00 | model/network/common 支持文件 |
| `common/PetalMapHelper.ets` | 211 | 2026-11-23T02:29:15-08:00 | model/network/common 支持文件 |
| `common/PrivacyWindowHelper.ets` | 260 | 2026-11-23T02:28:16-08:00 | model/network/common 支持文件 |
| `common/ReminderCalendarHelper.ets` | 572 | 2026-11-25T01:27:11-08:00 | model/network/common 支持文件 |
| `common/SecureAssetHelper.ets` | 336 | 2026-11-23T06:22:32-08:00 | model/network/common 支持文件 |
| `common/ShareHelper.ets` | 241 | 2027-01-01T23:57:46-08:00 | model/network/common 支持文件 |
| `common/SpeechInputHelper.ets` | 361 | 2027-01-01T23:56:37-08:00 | model/network/common 支持文件 |
| `common/ThemeConstants.ets` | 11 | 2026-11-22T23:46:01-08:00 | model/network/common 支持文件 |
| `common/TtsReaderHelper.ets` | 443 | 2026-11-23T06:19:59-08:00 | model/network/common 支持文件 |
| `common/UpdateChecker.ets` | 169 | 2027-01-02T00:43:10-08:00 | model/network/common 支持文件 |
| `common/UrlSecurityHelper.ets` | 142 | 2026-11-24T23:34:36-08:00 | model/network/common 支持文件 |
| `common/VisionEnhancementHelper.ets` | 428 | 2026-11-23T16:27:35-08:00 | model/network/common 支持文件 |
| `common/WebJsBridgeHelper.ets` | 818 | 2027-01-02T00:38:18-08:00 | model/network/common 支持文件 |
| `common/WidgetDataHelper.ets` | 601 | 2027-01-01T23:55:12-08:00 | model/network/common 支持文件 |
| `components/ChooseSchoolItem.ets` | 48 | 2026-11-16T16:49:30-08:00 | model/network/common 支持文件 |
| `components/EmptyView.ets` | 22 | 2026-11-15T22:59:32-08:00 | model/network/common 支持文件 |
| `components/GesturePwdGrid.ets` | 232 | 2026-11-23T19:05:45-08:00 | model/network/common 支持文件 |
| `components/HomeTab.ets` | 292 | 2026-11-23T06:05:45-08:00 | model/network/common 支持文件 |
| `components/ICampusTab.ets` | 387 | 2026-11-23T06:05:34-08:00 | model/network/common 支持文件 |
| `components/IOfficeTab.ets` | 1076 | 2027-01-02T00:46:16-08:00 | model/network/common 支持文件 |
| `components/ListStateView.ets` | 25 | 2026-11-15T22:59:35-08:00 | model/network/common 支持文件 |
| `components/LoadingView.ets` | 23 | 2026-11-15T22:59:33-08:00 | model/network/common 支持文件 |
| `components/MineTab.ets` | 254 | 2027-01-02T00:13:58-08:00 | model/network/common 支持文件 |
| `components/ScheduleGrid.ets` | 272 | 2026-11-23T06:16:38-08:00 | model/network/common 支持文件 |
| `components/SocialTab.ets` | 158 | 2026-11-23T06:04:47-08:00 | model/network/common 支持文件 |
| `components/TitleBar.ets` | 149 | 2027-01-02T00:13:58-08:00 | model/network/common 支持文件 |
| `components/WMHTab.ets` | 376 | 2027-01-02T00:13:58-08:00 | model/network/common 支持文件 |
| `data/Constants.ets` | 33 | 2026-11-27T02:21:52-08:00 | model/network/common 支持文件 |

**映射滞后/异常（anomalies）**：


## 八、已映射页的残余风险（不改变类级覆盖，但影响“1:1 完整”口径）

| 项 | 残余风险/证据 | 相关 HAP |
|---|---|---|
| TodoSearchPersonSelectedActivity / TodoPersonSelectedPage | audit_people_b §G1 曾判 page_mapping done 但 HAP 硬编码 mock；v3.6.0 已重写为真实 searchSelect 实现（提交 901f1ea）；尚未真机回归 | `TodoPersonSelectedPage.ets` |
| WebViewWithHtmlActivity 内嵌实现 | RichText 不执行脚本/不强制图片100%宽/无图片点击放大；附件改 FilePreviewHelper，残余 P3 | `UnifyNotificationPage.ets` |
| ScanBookQRNewActivity 通用扫码 | H5 JS 桥 h5Scan 在 v3.6.0 已补 WebJsBridgeHelper（818行）；仍未真机验证 | `QrCodeScanPage.ets;WebJsBridgeHelper.ets` |
| PersonalDetailPage (PersonalDetailActivity/NewActivity) | v3.6.0 已补强 PersonalDetailPage（704行字段/头像）；audit_misc_a §4 旧版独有教师证件照/头像上传裁剪仍未做 | `PersonalDetailPage.ets` |
| ReadingPage/ReadingSearchPage/ReadingDetailPage | audit_people_b §G6: 页面已实现；v3.6.0 已修 YYID mylibrary→ReadingPage 与 libraryreport→BookBorrowReportPage；ReadingDetailPage 的 TTS 为 HAP 增强非APK功能 | `ReadingPage.ets` |
| ScheduleMainActivity(ScheduleListNewFragment) | 周/月手势简化、首次引导省略；v3.6.0 复核整改已接 oa_*/默认分支→ScheduleOADetailPage{xlh}（POST getDetailsOaSchedule） | `ScheduleMainActivity.ets;ScheduleOADetailPage.ets` |
| IOfficeTab (IOfficeFragment) | v3.6.0 已按 getOffice 重写 IOfficeTab（1076行，7分区）并由 Index 服务端 Tab 渲染；真实后端联调未执行 | `components/IOfficeTab.ets` |
| ZhyCenterPage/CenterDetailPage (ZHYFragment) | v3.6.0 已接 getCreditCloud 真实数据并支持 Index 第4 Tab（YYID 路由）；真实后端联调未执行 | `ZhyCenterPage.ets;CenterDetailPage.ets;Index.ets` |
| v3.6.0 复核新增 5 页（TodoDetail/FeedbackDetail/StudentSearch/ScheduleOADetail/AuditCourseListPage） | 源码静态翻译 + 构建通过 + 模型纯函数单测（全量89/0）；未真机或真实后端联调；AuditCourseListPage 子项点击仅以 custom 基础信息模式进入 CourseDetailPage，未实现 freeCourseParticulars 审核详情统计/审核删除回传；TodoDetail 电子签章的详情内嵌入口未接；各页 Android 专属控件做了降级（见文件头注释） | `TodoDetailPage.ets;FeedbackDetailPage.ets;StudentSearchPage.ets;ScheduleOADetailPage.ets;AuditCourseListPage.ets` |
| 全局真机验证 | 本轮全部验证为源码静态核对、Hvigor 构建、modules.abc 符号检查与 Hypium 单测（Success=89 Fail=0），未在真机/模拟器上操作验证页面交互与真实后端返回 | `—` |
| page_mapping 状态同步 | 已同步：2027-01-02 复核整改后 page_mapping 共 224 行（done=192 todo=0 partial=1 no-source=29 delete=2），新增 5 页已登记 done；扫描与映射状态一致 | `docs/page_mapping.md` |
| needs-audit 支撑类（992） | 非页面支撑类按类级引用图/模块归并收口（见 audit/v3.6.0/apk_scan_closure_v36.md）；未逐行语义核对，混淆命名 Widget/Other/Network 类可能含未迁移的交互细节 | `—` |

## 九、限制与下一轮模块审计建议

### 9.1 限制

1. **类级≠逐行语义**：本表以文件/类为单位判定覆盖；`mapped-covered` 继承 page_mapping/审计报告的 done 结论，`covered-indirect` 中自动归并部分仅由静态引用关系推断（未逐行对比代码）；语义级差异以 `docs/review_*.md`、`docs/audit_*_v36.md` 为准。
2. **HAP 字符串命中只作线索**：类名出现在 HAP 注释可能表示“未翻译/无对应页”的反向语境，已排除负向词且仅正向翻译语境/引用链才用于 covered-indirect；未命中的不直接判缺口，留 needs-audit。
3. **混淆名**：`a/b/c...` 短类名（业务包内 adapter/a、b/c 等）无法用简单名稳定建引用图；只有显式 import 边可解析，其余保守留 needs-audit（其中或含已覆盖页面的支撑类，需模块审计确认）。
4. **并行快照**：扫描期间（2027-01-01 23:23–2027-01-02 00:45 本地）其他 worker 正在改 HAP（新增 UnifyNotification/ScoreHistory/SsoLogin/AchievementDetail/ContactDepartment/BreakfastReport/UnifyTodo/README 等），本表以 **2027-01-02T02:48:05-08:00** 时刻文件状态为准；page_mapping 尚未同步新页与 G1 修复。再次运行脚本即可刷新。`
5. **未运行 App/未抓包**：只读静态扫描；HAP 编译/真机验收结论不在此表，属各 worker/lead 构建结果。
6. **R/SDK 类**：不参与业务功能覆盖；业务 R 表只算“非功能源码”，不因 APK 有 R 而要求 HAP 逐一还原资源 ID。
7. **needs-audit 收口口径（2027-01-02 复核整改）**：992 个 needs-audit 中，页面/组件级候选（Activity 3、Fragment 6、Dialog 49、Service 5、Receiver 4、Provider 2、Model 10）已在 `audit/v3.6.0/apk_scan_closure_v36.md` 逐项给出结论（内嵌、通用基础组件、后台能力、生成胶水、无引用/不迁移等）；其余 913 个为 Other/Widget/Interface/Network/Adapter/Entity/Util/Enum 支撑类，按 kind+模块聚合归类，仅做类级静态证据归并，未逐行反编译语义核对。
8. **不得宣称 1:1 完整**：mapped-covered 只表示存在对应 HAP 页面/组件及源码依据的翻译记录；真机/真实后端联调未执行，页面内 Android 专属控件降级与支撑类残余风险仍存在。

### 9.2 复核整改收口结果与残余事项（v3.6.0）

**已收口（2027-01-02 复核整改；逐项证据见 `audit/v3.6.0/apk_scan_closure_v36.md`）**：

| 原优先级 | 事项 | 结论 |
|---|---|---|
| P1 | OA 待办详情 TodoDetail | 已落地 `TodoDetailPage.ets`(954行)+TodoDetailModel(456)+TodoDetailApi(175)；TodoPage/TodoReadPage 点击、办理/编辑/传阅接线（commit 8ca97b3）；残余：电子签章详情内嵌入口未接 |
| P1 | 报销 V2 整链 | 已落地 ReimburseProgramListV2Page/ReimburseReceiptListV2Page/ReimburseProjectDetailV2Page + ReimburseV2Model/ReimburseV2Api；16 个 V2 候选类收口（15 覆盖 + ReimburseLaunchActivityV2→launch-shell） |
| P1 | 通用人员选择器 G2 | 已落地 UserSelectorPage.ets(1259行)+UserSelectorModel；OA passRead 接 R_S017_B075；5 个候选类收口 |
| P1 | I办公 Tab G3 | IOfficeTab.ets 1076行按 getOffice 重写并 7 分区渲染；IOfficeFragment 归 covered-indirect |
| P1 | 我的签到 | SchoolLocationPage.ets(494行)；复核整改接入 Index/AppSearch YYID、EntryAbility sdgy_location_sign_in、SchoolMapPage 右上入口（commit 2dde7ad） |
| P1 | CDJS 设备绑定 | FingerBindDeviceForCdjsPage.ets(575行)+FingerCdjsBindModel；page_mapping done |
| P1 | 反馈详情 | FeedbackDetailPage.ets(525行)+FeedbackDetailModel/API；FeedbackRecordPage 条目接入（commit 9bb1b28） |
| P2 | 社交阅读列表+详情 G5 | SocialReadListPage/SocialReadDetailPage + SocialReadModel/Api；2 个候选类 mapped-covered |
| P2 | ZHY 服务中心 G4 | ZhyCenterPage(636)/CenterDetailPage(669) 接 getCreditCloud，Index 支持第 4 Tab；ZHYFragment 归 covered-indirect |
| P2 | OA 日程详情/学生搜索/蹭课审核列表 | ScheduleOADetailPage(405)、StudentSearchPage(340)、AuditCourseListPage(615) 已落地并接入口（commit 7244189/91f5f15/e50f120） |

**仍为残余（不阻塞 v3.6.0 复核整改收口，但不得宣称 1:1 完整）**：

| 优先级 | 残余项 | 说明 |
|---|---|---|
| P1 | 真机/真实后端联调 | 本轮所有验证为源码静态核对 + Hvigor 构建 + modules.abc 符号检查 + Hypium 单测（Success=89 Fail=0）；未在设备上操作页面 |
| P2 | 审核课程子项详情 | AuditCourseListPage 子项点击以 CourseDetailPage custom 基础信息模式传递列表真实字段；未实现 freeCourseParticulars 审核详情统计、审核删除回传；onActivityResult(3364) 等价由 HAP onPageShow 重拉替代 |
| P2 | needs-audit 支撑类 913 项 | 非页面级；按 kind+模块聚合归口（详见 audit/v3.6.0/needs_audit_closure_v36.csv）；未逐行语义核对 |
| P2 | Android 后台能力/穿戴/小组件 | 闹钟广播（TimeTableAlarmReceiver/MyExamAlarmReceiver）、手表 wear 服务、截屏反馈服务、崩溃采集、推送 SDK 组件等未逐一迁移；HAP 已有 ArkTS 卡片（R7 2x2 待办/考试卡片）承接部分桌面卡片能力 |
| P2 | 其余审计残余 | 资料页字段/头像裁剪、G6 阅读入口与其它 review/audit 文档的 P2/P3 项未在本轮全部消除；以各 audit 文档结论为准 |

### 9.3 复跑

```powershell
cd D:\projects\sdmuApplication
temp\.venv\Scripts\python.exe temp\apk_fullscan_v36.py
```

产物：`docs/apk_file_scan_v36.csv`、`docs/apk_file_scan_v36.md`、`temp/apk_fullscan_v36_out.json`。
