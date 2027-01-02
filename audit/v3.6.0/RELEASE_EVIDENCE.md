# v3.6.0 最终发布证据（2027-01-02，含独立复核整改）

本文件记录 v3.6.0 复核整改完成时的实测制品、测试、审计与 GitHub Release 状态。所有数字来自工具实测输出（非估算）。

## 1. 最终制品

| 项 | 实测值 |
|---|---|
| 本地未签名 HAP | `entry/build/default/outputs/default/entry-default-unsigned.hap` |
| 大小 | **22,529,900 B** |
| 构建完成时间（本机） | 2027-01-02 02:51:39 |
| SHA-256 | `9b564e2dfb1176df5229068e6829627aca737dd7ea426d981654be36e4376872` |
| HAP 内 `module.json`（解包读） | `app.bundleName=com.sdmu.sdmuapplication`、`versionCode=72`、`versionName=3.6.0` |
| 构建命令/结果 | `temp/build_with_lock.ps1` → `BUILD SUCCESSFUL`（最终构建及移除未使用 import 后复跑均成功） |

### `modules.abc` 符号实测（UTF-8 文本包含检查，最终构建产物）

`TodoDetailPage`=True、`FeedbackDetailPage`=True、`StudentSearchPage`=True、`ScheduleOADetailPage`=True、`AuditCourseListPage`=True、`SchoolLocationPage`=True；`searchCollegeCourses`=True、`getDetailsOaSchedule`=True、`searchStudent`=True、`transactionDetails`=True、`getFeedbackDetail`=True、`sdgy_location_sign_in`=True、`ACTION_ROUTE_MAP`=True。

## 2. 测试证据

| 项 | 实测值 |
|---|---|
| 命令 | `temp/test_with_lock.ps1`（hvigorw test，entry@default/product=default） |
| 最终结果 | **RESULT Success=89 Fail=0**（`BUILD SUCCESSFUL`；log `temp/unit_test_29856.log`） |
| 构成 | 既有 LocalUnit/M1/M2/M3/M4/Security 35 项 + 新增 `V36Pages.test.ets` **54 项**（f01c608 的 48 项 + 039ccb1 的 6 项） |
| 新增覆盖 | SsoLoginModel（parseExtras/pickUri/parseUri/hasRequiredFields/build/parseSsoEntity）、SchoolLocationTime（格式/inRange）、FingerCdjsBindModel（needCodeNum/todayStamp/parseEntityJson/parseEntityData/resolveCredentials/buildLoginBySmsBody）、ContactDepartment（电话优先级/性别色）、BreakfastReportRoute/Nav、UserSelectorTree（load/计数/父子链/checkUser/checkDepartment/clearSelection/isAllCheck）、ScheduleOADetailModel（字段映射/提醒索引/重要程度/标签/显示/HTML 判定）、TodoDetailView（isTrue/isPicker/isRenderable/options/selectText/radioText/checkboxTexts/pickerTexts/dateText/validateMessage/按钮可见性/fileItems/fromRecord）、FeedbackDetailModel（formatFeedbackTime/feedbackImageUrl/splitFeedbackImgs/buildFeedbackChatItems/groupFeedbackImages）、AuditCourseModel（auditWeekdayChar/buildAuditWeekTime/buildAuditTimeText/parseAddResult/fromRecord/teacherName/默认 filter） |
| 边界 | 仅纯函数/展示规则/解析逻辑；不 mock 网络；未覆盖 UI 渲染与真机交互 |

## 3. 审计收口实测

| 项 | 实测值 |
|---|---|
| 重扫快照 | 2027-01-02T02:48:05-08:00 |
| 全量文件 | 12,898 个 `.java` 每文件一行（CSV 12,899 行含表头、24 列、rel_path 唯一） |
| 业务源码 2,021 类 | mapped-covered **204**、mapped-partial 2、covered-indirect **749**、launch-shell 10、deprecated 60、non-product 4、gap-candidate **0**、needs-audit **992** |
| 原 32 个 gap-candidate | 全部带 `[v3.6.0 复核整改]` 证据收口：mapped-covered 18 + covered-indirect 13 + launch-shell 1 = 32（逐项见 `apk_scan_closure_v36.md` 第二节） |
| needs-audit 992 | 页面/组件级 **79** 类逐项 verdict（Activity 3/Fragment 6/Dialog 49/Service 5/Receiver 4/Provider 2/Model 10）+ 支撑类 **913** 类按 kind+模块归类；closure CSV 992 行、未归类 0 |
| 映射表 | `audit/v3.6.0/page_mapping_v36.md`：224 行；done=192 / todo=0 / partial=1 / no-source=29 / delete=2；`main_pages.json` 223 项；`pages/*.ets` 223 个 |
| 受控证据 | git 提交 cd4d743 纳入 `audit/v3.6.0/`（CSV/MD/closure/CSV/page_mapping/tools），后续提交补充发布说明与本证据 |

## 4. Git 状态

- `origin/master` 已推送至 `4986d5f`（含 14 个复核整改提交：`2dde7ad..4986d5f`）。
- 本文件提交后：v3.6.0 首批 26 个（`ab074a1..901f1ea`）+ 复核整改 **15** 个（`2dde7ad..` 最终 HEAD），合计 **41** 个提交。
- tag `v3.6.0`：由 `901f1ea` 移动至**本文件所在最终提交**（`git push --force origin v3.6.0`；以 `git rev-parse v3.6.0` / GitHub ref 为准）。

## 5. GitHub Release v3.6.0（匿名 API 实测）

| 项 | 实测值 |
|---|---|
| Release | id `507426920`，tag `v3.6.0`，name `v3.6.0`，draft=False，prerelease=False，Latest |
| 说明 | 已用 `gh release edit v3.6.0 --notes-file audit/v3.6.0/RELEASE_NOTES_v3.6.0.md` 更新（匿名 latest body 首行=该说明标题） |
| 旧资产 | id `988686911`，22,018,810 B，digest `sha256:c7365dba…13bd`（首批）；已 DELETE 删除 |
| 新资产 | id **`989158852`**，name `entry-default-unsigned.hap`，size **22,529,900**，state `uploaded`，digest **`sha256:9b564e2dfb1176df5229068e6829627aca737dd7ea426d981654be36e4376872`**（与本地 Get-FileHash 完全一致） |
| 上传结果 | `curl.exe --http1.1 --limit-rate 1000k --max-time 580` → `http=201 time=25.476772s uploaded=22529900B` |
| 云端 Release 列表（匿名 `releases?per_page=30`） | **共 3 个**：v3.6.0（id 507426920，assets=entry-default-unsigned.hap:22529900:uploaded:sha256:9b564e2d…6872）、v3.4.0（id 507332351，entry-default-unsigned.hap:19813987:uploaded:sha256:65a7aa16…6938）、v3.3.0（id 453371125，entry-default-unsigned.hap:19943977:uploaded:sha256:738264b7…0edf）；各 1 个资产 |
| 匿名 latest | tag=`v3.6.0`，id `507426920`，name=`v3.6.0` |

## 6. 未验证 / 残余（与发布说明第六节一致）

- 未真机/模拟器操作、未真实后端联调；鸿蒙特性与各新页交互仅源码核对+构建+单测。
- 审核课程列表子项仅以 CourseDetailPage `custom` 基础信息模式进入，未实现 `freeCourseParticulars` 审核详情统计/审核删除回传。
- TodoDetail 电子签章详情内嵌入口未接；Android 专属控件降级见各页头注释。
- needs-audit 992 中 913 个支撑类仅类级归类未逐行核对；79 个页面/组件级候选中部分为残余（下载/小组件弹窗、截屏服务、闹钟广播、wear、崩溃采集、会议外部人员装饰策略等）。
- 其它审计残余（资料页旧版证件照/头像裁剪、Reading G6 入口、h5Scan 等 JS 桥细项等）未在本轮全部消除。
