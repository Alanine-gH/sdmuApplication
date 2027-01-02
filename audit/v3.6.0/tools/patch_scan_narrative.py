# -*- coding: utf-8 -*-
"""Patch temp/apk_fullscan_v36.py narrative template for v3.6.0 review-fix closure (temp helper)."""
import io

PATH = r"D:/projects/sdmuApplication/temp/apk_fullscan_v36.py"

with io.open(PATH, "r", encoding="utf-8") as f:
    lines = f.read().split("\n")

def find_line(pred, start=0):
    for i in range(start, len(lines)):
        if pred(lines[i]):
            return i
    raise RuntimeError("marker not found")

# ---- 1. replace RESIDUALS list
s = find_line(lambda l: l.startswith("RESIDUALS = ["))
e = find_line(lambda l: l.strip() == "]", s)
new_residuals = '''RESIDUALS = [
    {"item": "TodoSearchPersonSelectedActivity / TodoPersonSelectedPage", "risk": "audit_people_b §G1 曾判 page_mapping done 但 HAP 硬编码 mock；v3.6.0 已重写为真实 searchSelect 实现（提交 901f1ea）；尚未真机回归", "page": "TodoPersonSelectedPage.ets"},
    {"item": "WebViewWithHtmlActivity 内嵌实现", "risk": "RichText 不执行脚本/不强制图片100%宽/无图片点击放大；附件改 FilePreviewHelper，残余 P3", "page": "UnifyNotificationPage.ets"},
    {"item": "ScanBookQRNewActivity 通用扫码", "risk": "H5 JS 桥 h5Scan 在 v3.6.0 已补 WebJsBridgeHelper（818行）；仍未真机验证", "page": "QrCodeScanPage.ets;WebJsBridgeHelper.ets"},
    {"item": "PersonalDetailPage (PersonalDetailActivity/NewActivity)", "risk": "v3.6.0 已补强 PersonalDetailPage（704行字段/头像）；audit_misc_a §4 旧版独有教师证件照/头像上传裁剪仍未做", "page": "PersonalDetailPage.ets"},
    {"item": "ReadingPage/ReadingSearchPage/ReadingDetailPage", "risk": "audit_people_b §G6: 页面已实现；v3.6.0 已修 YYID mylibrary→ReadingPage 与 libraryreport→BookBorrowReportPage；ReadingDetailPage 的 TTS 为 HAP 增强非APK功能", "page": "ReadingPage.ets"},
    {"item": "ScheduleMainActivity(ScheduleListNewFragment)", "risk": "周/月手势简化、首次引导省略；v3.6.0 复核整改已接 oa_*/默认分支→ScheduleOADetailPage{xlh}（POST getDetailsOaSchedule）", "page": "ScheduleMainActivity.ets;ScheduleOADetailPage.ets"},
    {"item": "IOfficeTab (IOfficeFragment)", "risk": "v3.6.0 已按 getOffice 重写 IOfficeTab（1076行，7分区）并由 Index 服务端 Tab 渲染；真实后端联调未执行", "page": "components/IOfficeTab.ets"},
    {"item": "ZhyCenterPage/CenterDetailPage (ZHYFragment)", "risk": "v3.6.0 已接 getCreditCloud 真实数据并支持 Index 第4 Tab（YYID 路由）；真实后端联调未执行", "page": "ZhyCenterPage.ets;CenterDetailPage.ets;Index.ets"},
    {"item": "v3.6.0 复核新增 5 页（TodoDetail/FeedbackDetail/StudentSearch/ScheduleOADetail/AuditCourseListPage）", "risk": "源码静态翻译 + 构建通过 + 模型纯函数单测（全量89/0）；未真机或真实后端联调；AuditCourseListPage 子项点击仅以 custom 基础信息模式进入 CourseDetailPage，未实现 freeCourseParticulars 审核详情统计/审核删除回传；TodoDetail 电子签章的详情内嵌入口未接；各页 Android 专属控件做了降级（见文件头注释）", "page": "TodoDetailPage.ets;FeedbackDetailPage.ets;StudentSearchPage.ets;ScheduleOADetailPage.ets;AuditCourseListPage.ets"},
    {"item": "全局真机验证", "risk": "本轮全部验证为源码静态核对、Hvigor 构建、modules.abc 符号检查与 Hypium 单测（Success=89 Fail=0），未在真机/模拟器上操作验证页面交互与真实后端返回", "page": "—"},
    {"item": "page_mapping 状态同步", "risk": "已同步：2027-01-02 复核整改后 page_mapping 共 224 行（done=192 todo=0 partial=1 no-source=29 delete=2），新增 5 页已登记 done；扫描与映射状态一致", "page": "docs/page_mapping.md"},
    {"item": "needs-audit 支撑类（992）", "risk": "非页面支撑类按类级引用图/模块归并收口（见 audit/v3.6.0/apk_scan_closure_v36.md）；未逐行语义核对，混淆命名 Widget/Other/Network 类可能含未迁移的交互细节", "page": "—"},
]'''.split("\n")
lines[s:e + 1] = new_residuals

# ---- 2. closure note before "Unmapped 48 audit"
u = find_line(lambda l: l.strip() == "# Unmapped 48 audit")
new_note = '''A("")
A("> **复核整改收口注记（2027-01-02）**：上一快照（01:10）的 32 个 gap-candidate（报销 V2 16、通用人员选择器 5、社交阅读 2、Ioffice/ZHY 2、反馈详情 1、待办详情 1、OA 日程 1、我的签到 1、学生搜索 1、蹭课审核列表 1、CDJS 绑定 1）已在 v3.6.0 复核整改中逐项落地或接入（31 项覆盖 + 1 项 V2 启动壳转 launch-shell，并带动 48 个支撑类归并）；本快照 gap-candidate=0。逐项证据见 `audit/v3.6.0/apk_scan_closure_v36.md` 与 CSV 的 evidence 列。")
A("")'''.split("\n")
lines[u:u] = new_note

# ---- 3. extra limitation lines after R/SDK item
r = find_line(lambda l: l.startswith('A("6. **R/SDK 类**'))
extra = '''A("7. **needs-audit 收口口径（2027-01-02 复核整改）**：992 个 needs-audit 中，页面/组件级候选（Activity 3、Fragment 6、Dialog 49、Service 5、Receiver 4、Provider 2、Model 10）已在 `audit/v3.6.0/apk_scan_closure_v36.md` 逐项给出结论（内嵌、通用基础组件、后台能力、生成胶水、无引用/不迁移等）；其余 913 个为 Other/Widget/Interface/Network/Adapter/Entity/Util/Enum 支撑类，按 kind+模块聚合归类，仅做类级静态证据归并，未逐行反编译语义核对。")
A("8. **不得宣称 1:1 完整**：mapped-covered 只表示存在对应 HAP 页面/组件及源码依据的翻译记录；真机/真实后端联调未执行，页面内 Android 专属控件降级与支撑类残余风险仍存在。")'''.split("\n")
lines[r + 1:r + 1] = extra

# ---- 4. replace 9.2 block
s2 = find_line(lambda l: "### 9.2 " in l)
e2 = find_line(lambda l: l.startswith('A("### 9.3 复跑")'), s2)
new92 = '''A("### 9.2 复核整改收口结果与残余事项（v3.6.0）")
A("")
A("**已收口（2027-01-02 复核整改；逐项证据见 `audit/v3.6.0/apk_scan_closure_v36.md`）**：")
A("")
A("| 原优先级 | 事项 | 结论 |")
A("|---|---|---|")
A("| P1 | OA 待办详情 TodoDetail | 已落地 `TodoDetailPage.ets`(954行)+TodoDetailModel(456)+TodoDetailApi(175)；TodoPage/TodoReadPage 点击、办理/编辑/传阅接线（commit 8ca97b3）；残余：电子签章详情内嵌入口未接 |")
A("| P1 | 报销 V2 整链 | 已落地 ReimburseProgramListV2Page/ReimburseReceiptListV2Page/ReimburseProjectDetailV2Page + ReimburseV2Model/ReimburseV2Api；16 个 V2 候选类收口（15 覆盖 + ReimburseLaunchActivityV2→launch-shell） |")
A("| P1 | 通用人员选择器 G2 | 已落地 UserSelectorPage.ets(1259行)+UserSelectorModel；OA passRead 接 R_S017_B075；5 个候选类收口 |")
A("| P1 | I办公 Tab G3 | IOfficeTab.ets 1076行按 getOffice 重写并 7 分区渲染；IOfficeFragment 归 covered-indirect |")
A("| P1 | 我的签到 | SchoolLocationPage.ets(494行)；复核整改接入 Index/AppSearch YYID、EntryAbility sdgy_location_sign_in、SchoolMapPage 右上入口（commit 2dde7ad） |")
A("| P1 | CDJS 设备绑定 | FingerBindDeviceForCdjsPage.ets(575行)+FingerCdjsBindModel；page_mapping done |")
A("| P1 | 反馈详情 | FeedbackDetailPage.ets(525行)+FeedbackDetailModel/API；FeedbackRecordPage 条目接入（commit 9bb1b28） |")
A("| P2 | 社交阅读列表+详情 G5 | SocialReadListPage/SocialReadDetailPage + SocialReadModel/Api；2 个候选类 mapped-covered |")
A("| P2 | ZHY 服务中心 G4 | ZhyCenterPage(636)/CenterDetailPage(669) 接 getCreditCloud，Index 支持第 4 Tab；ZHYFragment 归 covered-indirect |")
A("| P2 | OA 日程详情/学生搜索/蹭课审核列表 | ScheduleOADetailPage(405)、StudentSearchPage(340)、AuditCourseListPage(615) 已落地并接入口（commit 7244189/91f5f15/e50f120） |")
A("")
A("**仍为残余（不阻塞 v3.6.0 复核整改收口，但不得宣称 1:1 完整）**：")
A("")
A("| 优先级 | 残余项 | 说明 |")
A("|---|---|---|")
A("| P1 | 真机/真实后端联调 | 本轮所有验证为源码静态核对 + Hvigor 构建 + modules.abc 符号检查 + Hypium 单测（Success=89 Fail=0）；未在设备上操作页面 |")
A("| P2 | 审核课程子项详情 | AuditCourseListPage 子项点击以 CourseDetailPage custom 基础信息模式传递列表真实字段；未实现 freeCourseParticulars 审核详情统计、审核删除回传；onActivityResult(3364) 等价由 HAP onPageShow 重拉替代 |")
A("| P2 | needs-audit 支撑类 913 项 | 非页面级；按 kind+模块聚合归口（详见 audit/v3.6.0/needs_audit_closure_v36.csv）；未逐行语义核对 |")
A("| P2 | Android 后台能力/穿戴/小组件 | 闹钟广播（TimeTableAlarmReceiver/MyExamAlarmReceiver）、手表 wear 服务、截屏反馈服务、崩溃采集、推送 SDK 组件等未逐一迁移；HAP 已有 ArkTS 卡片（R7 2x2 待办/考试卡片）承接部分桌面卡片能力 |")
A("| P2 | 其余审计残余 | 资料页字段/头像裁剪、G6 阅读入口与其它 review/audit 文档的 P2/P3 项未在本轮全部消除；以各 audit 文档结论为准 |")
A("")'''.split("\n")
lines[s2:e2] = new92

with io.open(PATH, "w", encoding="utf-8", newline="\n") as f:
    f.write("\n".join(lines))

print("patched narrative: lines=%d" % len(lines))
