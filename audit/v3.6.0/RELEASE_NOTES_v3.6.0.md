# sdmuApplication v3.6.0 发布说明（含 2027-01-02 独立复核整改）

仓库：https://github.com/Alanine-gH/sdmuApplication ｜ 分支 `master` ｜ `versionName 3.6.0` / `versionCode 72` / `bundleName com.sdmu.sdmuapplication`

## 一、本次发布制品与测试（最终）

| 项 | 结果 |
|---|---|
| 未签名 HAP | `entry-default-unsigned.hap`，**22,529,900 B**，构建时间 2027-01-02 02:51:39，**SHA-256 `9b564e2dfb1176df5229068e6829627aca737dd7ea426d981654be36e4376872`** |
| HAP 内 `module.json` | versionName=3.6.0 / versionCode=72 / bundleName=com.sdmu.sdmuapplication（解包实测） |
| 单元测试 | Hypium：**Success=89 / Fail=0**（v3.6.0 首批 35 项 + 复核整改新增 **54** 项，新增文件 `entry/src/test/V36Pages.test.ets`，不 mock 接口） |
| 整包构建 | `temp/build_with_lock.ps1` → **BUILD SUCCESSFUL**；`modules.abc` 实测含 5 个新增页及端点符号（`searchCollegeCourses`/`getDetailsOaSchedule`/`searchStudent`/`transactionDetails`/`getFeedbackDetail`）与 `sdgy_location_sign_in`/`ACTION_ROUTE_MAP` |
| 提交数 | v3.6.0 首批 26 个（`ab074a1..901f1ea`）+ 复核整改 15 个（`2dde7ad..`最终提交）；合计 **41 个提交**（≥10） |
| 页面映射 | `page_mapping` **224 行：done=192 / todo=0 / partial=1 / no-source=29 / delete=2**；`main_pages.json` 注册 **223** 条路由（与 `pages/*.ets` 223 个文件一致） |
| 审计快照 | 重扫 2027-01-02T02:48:05-08:00：业务源码 2,021 类；**gap-candidate=0**；needs-audit=992（页面/组件级 79 类逐项结论 + 913 个非页面支撑类按 kind+模块归类） |
| 云端版本 | 仅保留 **v3.3.0 / v3.4.0 / v3.6.0**（各 1 个资产；v3.6.0 资产已替换为上述最终未签名 HAP，Release tag 指向最终提交） |

## 二、独立复核缺陷与整改结果

v3.6.0 首批（901f1ea）经独立复核未通过，复核指出的硬性缺陷已全部整改：

| # | 复核缺陷 | 整改结果 |
|---|---|---|
| 1 | 5 个 APK 页面缺失：TodoDetailActivity(949行)、FeedbackDetailActivity(179)、StudentSearchActivity(184)、ScheduleOADetailActivity(267)、timetable `AddCourseActivity`(343，审核课程列表 searchCollegeCourses) | 5 页均按 APK 源码 1:1 补齐（页面+model+API）并接入真实入口；见下表 |
| 2 | `SchoolLocationPage`（我的签到）零入边、不可达 | Index/AppSearch 增加 YYID `location_sign_in→pages/SchoolLocationPage`；EntryAbility 新增 `ACTION_ROUTE_MAP`（`sdgy_location_sign_in` 等）与 `handleActionWant` 冷/热启动分发；SchoolMapPage TitleBar 增加「我的签到」右上入口（commit 2dde7ad） |
| 3 | 逐文件台账未收口、且 docs/temp 被 gitignore 不在仓库无法审计 | 重扫并收口：gap-candidate 32→**0**、needs-audit 1,040→**992**；生成 `audit/v3.6.0/` 受控证据包（台账 CSV/MD、收口报告、992 项 closure CSV、page_mapping 快照、生成脚本）纳入 git（commit cd4d743）；修正“全部补齐/1:1 完整”式夸大措辞 |
| 4 | 单测 35/35 仅覆盖 helper，新页面零测试 | 新增 `V36Pages.test.ets` **54 项**纯函数/展示规则测试（89/0），覆盖 SSO 深链解析与提交、签到时段、CDJS 绑定解析、通讯录电话/性别色、早餐路由、人员选择树计数、OA 日程映射/提醒/标签、待办详情展示/校验/按钮可见性、反馈聊天项/图片分组、审核课程模型；仍**无真机验证**（如实列为残余） |

### 5 个新增页面明细

| 新增页面 | APK 源码 | 规模（页/model/API 行） | 真实端点 / 接线 | 提交 |
|---|---|---|---|---|
| `TodoDetailPage.ets` | oa.todo `TodoDetailActivity`(949行) | 996/489/185 | GET `java/todoitem/transactionDetails`；GET `systemSwitch/getInfo`(oa_circulate)；POST `runProcess`(actionid=Undo 撤回)；办理写 `workapply_submit_bundle`→TodoProcedureOtherPage；编辑→EditTodoDetailPage；传阅→CirculateReadPage；TodoPage/TodoReadPage 点击改跳本页 | 8ca97b3 |
| `FeedbackDetailPage.ets` | feedback `FeedbackDetailActivity`(179行) | 525/156/138 | GET `/appstores/open/feedback/getFeedbackDetail/ciphertext`；POST_MULTIPART `submitReply/ciphertext`(≤9 图)；反馈本体+replyList 聊天流/回复弹窗；FeedbackRecordPage 条目点击接线 | 9bb1b28 |
| `StudentSearchPage.ets` | score `StudentSearchActivity`(184行) | 340/111/42 | POST `/mobileapi_ydxy/api/avgCheck/searchStudent` `{studentName,params}`；历史 prefs `student_search`；结果/历史→StudentScorePage；StudentListPage 搜索框接线 | 91f5f15 |
| `ScheduleOADetailPage.ets` | schedule `ScheduleOADetailActivity`(267行) | 405/135/57 | 加密 POST `/mobileapi_ydxy/api/schedule/getDetailsOaSchedule` `{xlh}` → OaScheduleDetail 13 字段只读详情（源码本页无编辑/删除/跳转）；ScheduleMainActivity `oa_*`/默认分支→本页 | 7244189 |
| `AuditCourseListPage.ets` | timetable `AddCourseActivity`(343行，course_aduitchoose，同名不同类) | 615/143/155 | GET `searchCollegeCourses`(pageSize=10,pageNum,xydm[,kcmc 或 search+searchKey,timeFilter,zydm,nj])；POST `addPersonalCourse {courseid,force}` / `deletePersonalCourse`；ChooseAcademy 搜索、ChooseCourse 搜索与列表项点击接线 | e50f120 |

路由注册：9349cf1（Todo/Feedback/StudentSearch）、9888d6d（ScheduleOADetail）、4aac2c3（AuditCourseListPage）。测试提交：f01c608（48 项）、039ccb1（审核课程模型 6 项）。

## 三、首批 v3.6.0 功能摘要（901f1ea，保留）

- **映射表 todo 清零 4 页**：UnifyNotificationPage（1115 行）、ScoreHistoryPage（2224 行）、SsoLoginPage（315 行）、AchievementDetailPage（322 行）。
- **APK 未映射功能落地**：部门通讯录 ContactDepartmentPage(767)、早餐打卡 BreakfastReportPage(227)、统一待办 UnifyTodoPage(1572)+模型/API、报销 V2 全链（列表 296/双 Tab 470/详情 173+模型 114+API 176）、CDJS 设备绑定 FingerBindDeviceForCdjsPage(575)+模型、我的签到 SchoolLocationPage(494)、个人资料补强、待办人员选择真实接口、通用人员选择器 UserSelectorPage(1259)、I办公 IOfficeTab 改接 getOffice(1076)、智慧校园第 4 Tab+ZhyCenterPage(636)/CenterDetailPage(669)、校园动态阅读 SocialReadListPage/SocialReadDetailPage、WebView JS 桥 WebJsBridgeHelper(818)+WebViewPage/LightAppPage 等。
- **入口映射修正**：`score`→ScoreHistoryPage、`cjcxjsb`→ScorePage、`mylibrary`→ReadingPage、`libraryreport`→BookBorrowReportPage；新增 `newprojectreimbursement`/`ydxyuniontodo`；复核整改新增 `location_sign_in`。
- **鸿蒙特性**：R1 实况窗（默认关闭+合法 TIMER 事件）、R2 智感握姿（5 个 FAB 接入）、R3 沉浸光感（sheet/dialogMaterial 接入并清理 22 处非生效挂载）、R4 离线语音（SpeechInputHelper 361 行）、R5 碰一碰/隔空传送（分享扩展）、R6 交互手识别（CirculateReadPage 试点）、R7 2×2 待办/考试服务卡片、SSO 深链 `sdgy://mobile.campus.sso`（SsoLoginPage）。
- 详见仓库 `audit/v3.6.0/` 审计证据与首批提交 `ab074a1..901f1ea`。

## 四、APK 逐文件核验与收口（可审计，纳入 git）

受控证据目录 **`audit/v3.6.0/`**（commit cd4d743）：

- `apk_file_scan_v36.csv`：12,898 个 `.java` 每文件一行、24 列（rel_path/fqn/kind/lines/manifest/coverage_status/hap_pages/evidence/引用与命中列）。
- `apk_file_scan_v36.md`：扫描报告（重扫 2027-01-02T02:48:05-08:00；含覆盖总览、原 48 未映射 Activity 逐项结论、needs-audit Top 列表、残余风险、9.2 收口结果与残余事项）。
- `apk_scan_closure_v36.md`：收口报告——原 32 个 gap-candidate 逐项结论（31 覆盖 + 1 V2 启动壳转 launch-shell）、needs-audit 79 个页面/组件级候选逐项结论、913 个支撑类按 kind+模块归类、方法限制声明。
- `needs_audit_closure_v36.csv`：992 个 needs-audit 类逐类 `closure_category/verdict`（无未归类项）。
- `page_mapping_v36.md`：224 行映射快照（done=192）；`tools/`：扫描、叙事更新、closure 生成脚本快照。
- `RELEASE_EVIDENCE.md`：HAP sha256、构建/测试/发布/云端核对记录。

**重扫后业务源码 2,021 类状态**：mapped-covered **204**、mapped-partial 2、covered-indirect **749**、launch-shell 10、deprecated 60、non-product 4、gap-candidate **0**、needs-audit **992**。
（全量 12,898 文件另含第三方 SDK 10,007、r 835、build-config 34、other 1。）

**needs-audit 992 构成**：Other 274、Widget 237、Interface 130、Network 84、Adapter 73、Entity 63、Dialog 49、Util 43、Model 10、Enum 9、Fragment 6、Service 5、Receiver 4、Activity 3、Provider 2。
- 页面/组件级 79 类（Activity 3、Fragment 6、Dialog 49、Service 5、Receiver 4、Provider 2、Model 10）在 `apk_scan_closure_v36.md` 逐项给出结论（内嵌已覆盖页、通用基础弹窗、Android DataBinding 胶水、后台/穿戴能力、无引用旧实现等；部分标注残余）。
- 其余 913 类为非页面支撑类，按 kind+模块聚合归类，仅做类级静态证据归并。

**方法与诚实声明**：采用“类级静态引用图 + HAP 名称/注释正向线索 + 人工审计/源码核对”，`mapped-covered` 仅表示有对应 HAP 页面/组件与源码依据的翻译记录，**不宣称 100% 逐行语义等价**；support 类未逐行反编译核对；`gap-candidate=0` 表示原审计口径下的缺口候选均已收口，不代表不存在任何行为细节差异。

## 五、测试与验证

| 项 | 证据 |
|---|---|
| 单元测试 | `temp/test_with_lock.ps1` → **Success=89 Fail=0**；新增 `V36Pages.test.ets` 54 项 + 既有 LocalUnit/M1–M4/Security 35 项 |
| 整包构建 | `temp/build_with_lock.ps1` → BUILD SUCCESSFUL（最终构建 2027-01-02 02:51:39，HAP 22,529,900 B） |
| HAP 版本 | 解包 `module.json`：3.6.0 / 72 / com.sdmu.sdmuapplication |
| 编译产物符号 | `modules.abc` 实测：TodoDetail/FeedbackDetail/StudentSearch/ScheduleOADetail/AuditCourseListPage + SchoolLocationPage；`searchCollegeCourses`/`getDetailsOaSchedule`/`searchStudent`/`transactionDetails`/`getFeedbackDetail`/`sdgy_location_sign_in`/`ACTION_ROUTE_MAP` 全部存在 |
| 审计收口 | gap-candidate=0；needs-audit 992 全部有 closure_category/verdict；audit 证据包已 commit（cd4d743） |
| Release 核对 | 匿名 API：releases 列表仅 v3.3.0/v3.4.0/v3.6.0，各 1 资产；latest tag=v3.6.0；资产 digest sha256 与本地一致（详见 RELEASE_EVIDENCE.md） |

## 六、已知残余与未验证（如实，不夸大）

- **未执行真机/模拟器操作验证，未做真实后端联调**：所有结论来自源码静态核对、构建、`modules.abc` 符号检查与 Hypium 单测；页面交互、真实接口返回与鸿蒙特性（R1 实况窗权益、R2 握姿、R3 沉浸光感、R4 语音、R5 碰一碰/隔空传送、R6 交互手、R7 卡片、SSO 深链冷/热启动）均待真机验证。
- **审核课程子项详情残余**：AuditCourseListPage 子项点击以 CourseDetailPage 的 `custom` 基础信息模式传列表真实字段；未实现 `freeCourseParticulars {courseid}` 审核详情统计、审核删除回传；源码 onActivityResult(3364) 等价由 HAP `onPageShow` 重拉替代。
- **TodoDetail 残余**：详情页电子签章内嵌入口未接（签章弹窗链路在 TodoProcedureOtherPage）；Android 专属书签/长按选文/PdfView 页内弹层改为系统预览/纯文本等降级（见文件头注释）。
- **needs-audit 残余**：992 项中 913 个支撑类仅类级归类、未逐行核对（混淆命名 Widget/Other/Network 类可能含未迁移的交互细节）；79 个页面/组件级候选中部分为残余（如待办下载/小组件选择弹窗未单独迁移、ScreenShotService 截屏监听/闹钟广播/手表 wear 服务未迁移、会议外部人员姓名装饰策略未逐行核对）。
- **其它审计残余**：资料页教师证件照/头像裁剪、Reading G6 入口、h5Scan 等 JS 桥细项、push 域不可达分支错误态等未在本轮全部消除；以各 audit 文档结论为准。
- **needs-audit 支撑类量仍为 992**：本轮未把它们伪装成 covered；如需彻底消除需逐模块语义审计（体量大、超出本轮复核整改范围）。

## 七、复核整改提交清单（13 个代码/审计提交 + 2 个文档提交）

```
2dde7ad fix(reachability): 我的签到页接入 YYID/AppSearch 路由、EntryAbility sdgy_location_sign_in action 分发与校园地图右上入口
8ca97b3 feat(oa): 补齐 TodoDetailPage（TodoDetailActivity 949 行）待办详情/流程/附件/撤回/传阅；TodoPage/TodoReadPage 改跳详情页
9bb1b28 feat(feedback): 补齐 FeedbackDetailPage（聊天流/回复弹窗/图片）并接反馈记录条目入口
91f5f15 feat(score): 补齐 StudentSearchPage（searchStudent + 历史记录）并接学生名单搜索入口
9349cf1 chore(routing): 注册 TodoDetailPage/FeedbackDetailPage/StudentSearchPage 路由
7244189 feat(schedule): 补齐 ScheduleOADetailPage（getDetailsOaSchedule 只读详情）并接日程 OA/默认分支跳转
9888d6d chore(routing): 注册 ScheduleOADetailPage 路由
f01c608 test(v36): 新增 V36Pages 单测 48 项（SSO 深链/签到时段/CDJS 绑定/通讯录/早餐路由/人员选择树/OA 日程/待办详情/反馈聊天分组）
e50f120 feat(timetable): 补齐蹭课审核课程列表 AuditCourseListPage（searchCollegeCourses 分组/筛选/下拉与分页/加退课）；接 ChooseAcademy 搜索与 ChooseCourse 搜索/列表项入口
4aac2c3 chore(routing): 注册 AuditCourseListPage 路由（main_pages 223 项）
039ccb1 test(v36): 补充审核课程模型单测 6 项（全量 89 项通过）
7801fd1 refactor(timetable): 移除 AuditCourseModel 未使用的 BusinessError import（行为不变）
cd4d743 docs(audit): 将 v3.6.0 逐文件扫描台账/收口报告/needs-audit 结论 CSV/page_mapping/生成脚本纳入 git 受控审计目录 audit/v3.6.0
（随后 2 个文档提交：README 页面数/审计说明更新；audit/v3.6.0 发布说明与 RELEASE_EVIDENCE）
```

## 八、发布资产与云端状态

- GitHub Release **v3.6.0**（id 507426920）：tag 由 `901f1ea` 更新为最终提交（`git push --force origin v3.6.0`）；资产 `entry-default-unsigned.hap` 已删除旧资产（id 988686911）并上传最终 HAP（见 `RELEASE_EVIDENCE.md` 最终记录）。
- 云端 Releases 仅 **v3.3.0 / v3.4.0 / v3.6.0**，各 1 个资产；v3.6.0 为 Latest（非 draft/prerelease）。
- 资产校验：大小 22,529,900 B；SHA-256 `9b564e2dfb1176df5229068e6829627aca737dd7ea426d981654be36e4376872`；GitHub 资产 digest 应为 `sha256:9b564e2dfb1176df5229068e6829627aca737dd7ea426d981654be36e4376872`（以 RELEASE_EVIDENCE.md 实测为准）。
- 本 Release 提供未签名 HAP；上架需自行配置签名证书与 Profile。
