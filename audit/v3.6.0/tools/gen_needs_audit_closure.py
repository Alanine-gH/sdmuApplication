# -*- coding: utf-8 -*-
"""Generate needs-audit closure CSV and the v3.6.0 review-fix closure report (audit evidence)."""
import csv
import io
import os

BASE = r"D:/projects/sdmuApplication"
SCAN_CSV = os.path.join(BASE, "docs", "apk_file_scan_v36.csv")
SCAN_MD = os.path.join(BASE, "docs", "apk_file_scan_v36.md")
OUT_DIR = os.path.join(BASE, "audit", "v3.6.0")
OUT_CSV = os.path.join(OUT_DIR, "needs_audit_closure_v36.csv")
OUT_MD = os.path.join(OUT_DIR, "apk_scan_closure_v36.md")

os.makedirs(OUT_DIR, exist_ok=True)

with io.open(SCAN_CSV, "r", encoding="utf-8-sig", newline="") as f:
    rows = list(csv.DictReader(f))

status_count = {}
for r in rows:
    status_count[r["hap_coverage_status"]] = status_count.get(r["hap_coverage_status"], 0) + 1
biz_rows = [r for r in rows if r["file_class"] == "business-source"]
biz_status = {}
for r in biz_rows:
    biz_status[r["hap_coverage_status"]] = biz_status.get(r["hap_coverage_status"], 0) + 1
na = [r for r in biz_rows if r["hap_coverage_status"] == "needs-audit"]
closed_gap = [r for r in biz_rows if "[v3.6.0 复核整改]" in r["evidence"]]

# ---------------- per-class verdicts for page/component-level candidates ----------------
ACTIVITY_VERDICTS = {
    "MainActivity": "非产品测试壳（52行 WebView 测试页；HAP Index 映射的是 mobile_campus.module.MainActivity）；不迁移",
    "CourseDetailActivity": "同名重复/旧实现（schedule 包 607行；APK 内无调用方、无 ARouter；HAP CourseDetailPage 翻译 timetable 版）；不构成用户可达缺口，残余：外部反射调用不保证",
    "AppSearchActivity": "旧版 ARouter /app/search 入口（APK 内无调用方；HAP AppSearchPage 仅覆盖 newUI 版 /app/AppSearchActivity）；残余：外部旧链接可能不可达",
}
FRAGMENT_VERDICTS = {
    "CustomContactSubFragment": "APK 内无按名引用（短名/反射不可解析）；非现行页面入口，不迁移",
    "ScoreFragment": "成绩页内嵌子视图（被 FragmentTabAdapter/StudentListActivity 引用，均 covered）；HAP StudentScore/ScorePage 内嵌渲染承接",
    "PostListFragment": "校园动态页内嵌帖子列表子视图（SocialFragmentEx covered；SocialFragment deprecated）；HAP 动态页内嵌渲染承接，未逐行核对",
    "AppFragmentV2": "工作台应用宫格子视图（被 WorkFragment covered-indirect 引用）；HAP Index/AppsTab 承接，非独立路由页",
    "MarketFragment": "工作台应用市场子视图（被 WorkFragment covered-indirect 引用）；HAP 应用宫格承接，非独立路由页",
    "NullFragment": "空占位 Fragment（无 UI；仅被混淆类 d 引用）；不迁移",
}
SERVICE_VERDICTS = {
    "ScreenShotService": "截屏反馈监听后台服务（Android 系统截屏监听）；HAP 未迁移同等后台截屏监听（残余：后台能力，非页面）；PermissionGrantDialog 属其依赖",
    "CrashReportService": "第三方崩溃采集 SDK 服务（无按名引用）；非业务页面，不迁移（残余：崩溃上报能力未对齐）",
    "CrashService": "第三方崩溃采集 SDK 服务（无按名引用）；非业务页面，不迁移（残余：崩溃上报能力未对齐）",
    "DataLayerListenerService": "Android Wear 手表数据层服务（无按名引用）；穿戴伴生能力不迁移",
    "DeskWidgetLaunchService": "桌面课程卡片启动服务（被 WidgetProvider/WeekCourseWidgetProvider covered-indirect 引用）；HAP 以 ArkTS 卡片（R7 2x2 待办/考试卡片）承接部分桌面卡片能力",
}
RECEIVER_VERDICTS = {
    "MyExamAlarmReceiver": "考试闹钟广播接收器（无按名引用）；HAP 未迁移系统闹钟广播（残余：后台提醒能力，非页面）",
    "MeizuTestReceiver": "友盟/魅族推送 SDK 测试接收器（无按名引用）；SDK 内部，不迁移",
    "TimeTableWearAlarmReceiver": "Android Wear 手表课表闹钟接收器（无按名引用）；穿戴伴生能力不迁移",
    "TimeTableAlarmReceiver": "课表闹钟广播接收器（无按名引用）；HAP 未迁移同等系统闹钟广播（残余：后台提醒能力，非页面）",
}
PROVIDER_VERDICTS = {
    "TuikitFileProvider": "腾讯 IM SDK FileProvider（无按名引用）；SDK 内部，不迁移",
    "DayCourseWidgetProvider": "桌面课程卡片 Provider（HAP 提及为负向线索）；HAP 以 ArkTS 卡片承接（R7），Android AppWidget 机制不迁移",
}
MODEL_VERDICTS = {
    "DataBinderMapperImpl": "Android DataBinding 生成胶水（编译期产物）；不迁移",
    "MobileCampusActivitySettingBindingImpl": "Android DataBinding 生成胶水（被 DataBinderMapperImpl 引用）；不迁移",
    "MobileCampusFragmentMyPageBindingImpl": "Android DataBinding 生成胶水（被 DataBinderMapperImpl 引用）；不迁移",
    "MobileCampusMessageReportItemBindingImpl": "Android DataBinding 生成胶水（被 DataBinderMapperImpl 引用）；不迁移",
    "OPPNameImpl": "会议外部人员姓名展示策略实现（被 OutsidePersonLayout 引用）；HAP 会议页外部人员展示承接，未逐行核对该装饰策略",
    "OPPNameMailImpl": "会议外部人员邮箱展示策略实现（被 OutsidePersonLayout 引用）；HAP 会议页外部人员展示承接，未逐行核对该装饰策略",
    "OPPNameSmsEmailImpl": "会议外部人员短信/邮箱展示策略实现（被 OutsidePersonLayout 引用）；HAP 会议页外部人员展示承接，未逐行核对该装饰策略",
    "OPPNameSmsImpl": "会议外部人员短信展示策略实现（被 OutsidePersonLayout 引用）；HAP 会议页外部人员展示承接，未逐行核对该装饰策略",
}
DIALOG_VERDICTS = {
    "MobileCampusAbstractCustomContentCancelSureDialog": "通用弹窗抽象基类（非独立页面）；HAP 以 ArkUI 弹窗/确认框承接",
    "DownloadDialog": "待办附件下载弹窗（内嵌 Todo 模块）；HAP TodoDetailPage 附件经 FilePreviewHelper 打开，下载进度弹窗未单独迁移（残余）",
    "SelectWidgetDialog": "待办小组件选择弹窗；HAP R7 已有 2x2 待办/考试卡片，选择弹窗未单独迁移（残余）",
    "LocationAccessDialog": "WebView 定位权限提示弹窗（通用基础弹窗）；HAP 系统授权/WebView 权限提示替代",
    "SocialDialog": "动态/集市分享弹窗（被 MyPostAdapter/MarketItemAdapter 等 covered/mapped 类引用）；HAP 以系统 ShareKit/分享能力替代",
    "AbstractOnlyListViewDialog": "通用列表选择弹窗基类（框架 UI 基建）",
    "PermissionGrantDialog": "权限授权提示弹窗（框架权限基建，被 ScreenShotService 引用）；HAP 使用系统权限弹窗",
    "LoadingDialog": "xpopup 加载中弹窗（通用 UI 基建）；HAP LoadingView/LoadingProgress 替代",
    "AbstractCustomContentCancelSureDialog": "通用确认弹窗基类（框架 UI 基建）",
    "FingerDialog": "指纹验证弹窗（框架指纹基建）；HAP 使用系统用户认证/指纹能力",
    "TipsDialog": "通用提示弹窗（mobile_campus 公共组件，被 MainActivity/AppSearchActivity 引用）；HAP 以 AlertDialog/PromptAction 替代",
}
SUPPORT_VERDICTS = {
    "Other": ("support-other", "内部/混淆支撑类（非独立页面；按 kind+模块聚合归类，未逐行核对）"),
    "Widget": ("support-widget", "UI 支撑组件（非独立页面；按 kind+模块聚合归类，未逐行核对）"),
    "Interface": ("support-interface", "接口/回调契约（非页面）"),
    "Network": ("support-network", "网络/协议支撑（经 HAP API 层统一承接；类级引用图归并，未逐行核对）"),
    "Adapter": ("support-adapter", "视图适配器（ArkUI 声明式渲染承接；未逐行核对）"),
    "Entity": ("support-entity", "数据实体/DTO（非页面；字段级对应见 HAP model）"),
    "Util": ("support-util", "工具类（非页面）"),
    "Enum": ("support-enum", "枚举/常量（含个别误归类的工具类；非页面）"),
}


def verdict_of(r):
    k = r["kind"]
    s = r["simple_name"]
    rel = r["rel_path"]
    if k == "Activity":
        return "page-activity", ACTIVITY_VERDICTS.get(s, "未单列（需复核）")
    if k == "Fragment":
        return "page-fragment", FRAGMENT_VERDICTS.get(s, "未单列（需复核）")
    if k == "Service":
        return "page-service", SERVICE_VERDICTS.get(s, "未单列（需复核）")
    if k == "Receiver":
        return "page-receiver", RECEIVER_VERDICTS.get(s, "未单列（需复核）")
    if k == "Provider":
        return "page-provider", PROVIDER_VERDICTS.get(s, "未单列（需复核）")
    if k == "Model":
        return "page-model", MODEL_VERDICTS.get(s, "未单列（需复核）")
    if k == "Dialog":
        if s in DIALOG_VERDICTS:
            return "page-dialog", DIALOG_VERDICTS[s]
        # obfuscated dialog subclasses a/b/c/...
        pkg = rel.replace("com/lysoft/android/", "").rsplit("/", 1)[0]
        return "page-dialog", "模块内弹窗实现类（混淆名 %s，包 %s）；无独立路由/无按名可解析引用；非页面级缺口，未逐行核对语义（残余）" % (s, pkg)
    cat, txt = SUPPORT_VERDICTS.get(k, ("support-other", "未归类支撑类；非页面"))
    return cat, txt


closure_rows = []
for r in na:
    cat, verdict = verdict_of(r)
    closure_rows.append({
        "rel_path": r["rel_path"],
        "simple_name": r["simple_name"],
        "kind": r["kind"],
        "module": r["module"],
        "lines": r["lines"],
        "closure_category": cat,
        "verdict": verdict,
        "referenced_by_count": r["referenced_by_count"],
        "referenced_by_sample": r["referenced_by_sample"],
        "hap_pages": r["hap_pages"],
        "original_status": r["hap_coverage_status"],
    })

with io.open(OUT_CSV, "w", encoding="utf-8-sig", newline="") as f:
    w = csv.DictWriter(f, fieldnames=["rel_path", "simple_name", "kind", "module", "lines", "closure_category",
                                      "verdict", "referenced_by_count", "referenced_by_sample", "hap_pages",
                                      "original_status"])
    w.writeheader()
    for x in closure_rows:
        w.writerow(x)

# ---------------- summary tables ----------------
kind_counts = {}
for r in na:
    kind_counts[r["kind"]] = kind_counts.get(r["kind"], 0) + 1
cat_counts = {}
for x in closure_rows:
    cat_counts[x["closure_category"]] = cat_counts.get(x["closure_category"], 0) + 1
support_total = sum(v for k, v in kind_counts.items() if k in SUPPORT_VERDICTS)

L = []
A = L.append
A("# v3.6.0 复核整改 — APK 逐文件扫描收口报告（audit 可审计副本）")
A("")
A("> 生成：2027-01-02（America/Los_Angeles）｜ 输入：`docs/apk_file_scan_v36.csv`（重扫后 12,898 数据行 / 24 列）｜ 生成脚本：`temp/gen_needs_audit_closure.py`（原样随证据保存于 `audit/v3.6.0/tools/`）")
A("> 配套：`audit/v3.6.0/apk_file_scan_v36.md`、`audit/v3.6.0/apk_file_scan_v36.csv`、`audit/v3.6.0/needs_audit_closure_v36.csv`（992 行逐类结论）。")
A("")
A("## 一、结论摘要")
A("")
A("- 全量逐文件台账 12,898 行（`all rows` 状态：" + "、".join("%s=%d" % (k, status_count[k]) for k in sorted(status_count)) + "）。")
A("- 业务源码 2,021 类状态：" + "、".join("%s=%d" % (k, biz_status.get(k, 0)) for k in ["mapped-covered", "mapped-partial", "covered-indirect", "launch-shell", "deprecated", "non-product", "gap-candidate", "needs-audit"]) + "。")
A("- **gap-candidate = 0**：独立复核指出的 32 个缺口候选已逐项落地、接线或在源码/映射层给出收口结论（第二节）。")
A("- **needs-audit = 992**（重扫前 1,040）：页面/组件级 79 类逐项给出结论（第三节）；其余 913 类为非页面支撑类，按 kind+模块聚合归类（第四节、附表 CSV）。")
A("- **本报告不宣称 100% 逐行语义等价**：方法为“类级静态引用图 + HAP 名称/注释线索 + 人工审计/源码核对”，真机与真实后端联调未执行（第五节）。")
A("")
A("## 二、原 32 个 gap-candidate 逐项收口（`[v3.6.0 复核整改]` 证据标记）")
A("")
A("| # | 类 | kind | 模块 | 新状态 | HAP 承载 | 证据摘要 |")
A("|---|---|---|---|---|---|---|")
for i, r in enumerate(closed_gap, 1):
    ev = r["evidence"].replace("|", "/")
    ev = ev.replace("[v3.6.0 复核整改]", "").strip()
    if len(ev) > 150:
        ev = ev[:147] + "..."
    A("| %d | `%s` | %s | %s | %s | %s | %s |" % (i, r["simple_name"], r["kind"], r["module"], r["hap_coverage_status"], r["hap_pages"] or "—", ev))
A("")
A("收口计数：32 = mapped-covered %d + covered-indirect %d + launch-shell %d。" % (
    sum(1 for r in closed_gap if r["hap_coverage_status"] == "mapped-covered"),
    sum(1 for r in closed_gap if r["hap_coverage_status"] == "covered-indirect"),
    sum(1 for r in closed_gap if r["hap_coverage_status"] == "launch-shell")))
A("")
A("## 三、needs-audit 页面/组件级候选逐项结论（79 类）")
A("")
for k in ["Activity", "Fragment", "Dialog", "Service", "Receiver", "Provider", "Model"]:
    items = [x for x in closure_rows if x["kind"] == k]
    A("### %s（%d）" % (k, len(items)))
    A("")
    A("| 类 | 模块 | 行数 | APK 引用方数量 | 收口结论 |")
    A("|---|---|---:|---:|---|")
    for x in items:
        A("| `%s` | %s | %s | %s | %s |" % (x["simple_name"], x["module"], x["lines"], x["referenced_by_count"], x["verdict"]))
    A("")
A("说明：以上 79 类全部为非独立入口的组件/弹窗/生成胶水/后台能力或无引用旧实现；结论为“不构成用户可达页面缺口”或“由已覆盖页/系统 UI 承接”，其中标注“残余/未逐行核对”的部分属于已知残余风险，未声称语义等价。逐类引用方样例见 `needs_audit_closure_v36.csv`。")
A("")
A("## 四、needs-audit 非页面支撑类归类（%d 类）" % support_total)
A("")
A("| kind | 数量 | 收口归类 | 结论口径 |")
A("|---|---:|---|---|")
for k in ["Other", "Widget", "Interface", "Network", "Adapter", "Entity", "Util", "Enum"]:
    cat, txt = SUPPORT_VERDICTS[k]
    A("| %s | %d | %s | %s |" % (k, kind_counts.get(k, 0), cat, txt))
A("")
A("按模块分布（Top 15，支撑类）：")
A("")
A("| 模块 | 支撑类数量 |")
A("|---|---:|")
mod_counts = {}
for x in closure_rows:
    if x["closure_category"].startswith("support-"):
        mod_counts[x["module"]] = mod_counts.get(x["module"], 0) + 1
for mod in sorted(mod_counts, key=lambda m: (-mod_counts[m], m))[:15]:
    A("| %s | %d |" % (mod, mod_counts[mod]))
A("")
A("**口径与残余**：支撑类（Widget/Other/Network/Adapter/Entity/Interface/Util/Enum）非独立页面，不改变页面可达性结论；其“已覆盖/替代”由类级静态引用图（显式 import 边）是否全部落入已覆盖类、HAP 名称正向线索与模块归并得出。混淆命名（`a/b/c...`）类无法稳定建引用图，保守留在 needs-audit；未逐行反编译核对其中是否含未迁移的交互细节，属残余风险。")
A("")
A("## 五、方法与限制（不得夸大）")
A("")
A("1. 扫描以 Java 文件/类为单位：先按 `com/lysoft/*` 非 R 业务源码筛选（2,021 类），再依“人工覆盖表（`man()`）/page_mapping 显式映射/HAP 注释正向引用/静态引用传播”赋状态；`gap-candidate` 必须有源码级或 HAP 负向证据。")
A("2. `mapped-covered` 表示存在对应 HAP 页面/组件及源码依据的翻译记录（page_mapping done 或复核整改回填），不等价于逐行语义等价；`covered-indirect` 的自动传播部分仅由静态引用关系推断。")
A("3. `needs-audit` 表示“证据不足/未逐行核对的待审计池”，不等于缺口；本轮对其中的页面/组件级 79 类逐项给出结论，支撑类 913 类仅做类级归类（残余见第四节）。")
A("4. 32 个原缺口候选的“落地”均对应 HAP 真实页面/API（真实端点、无 mock 数据）；合成数据/编造端点不在本台账内。")
A("5. 验证范围仅限：源码静态核对、Hvigor 构建（BUILD SUCCESSFUL）、`modules.abc` 符号存在性、Hypium 单测（Success=89 Fail=0）。**未执行真机/模拟器页面操作与真实后端联调**；页面内 Android 专属控件降级、审核课程子项详情（`freeCourseParticulars`）等残余见扫描报告第九节 9.2 与 `audit/v3.6.0/RELEASE_EVIDENCE.md`。")
A("")
A("## 六、证据文件与复跑")
A("")
A("- `audit/v3.6.0/apk_file_scan_v36.csv`：12,898 文件逐行台账（24 列，含 evidence/hap_pages/引用/命中列）。")
A("- `audit/v3.6.0/apk_file_scan_v36.md`：扫描报告（含覆盖总览、原 48 未映射 Activity 逐项结论、needs-audit Top 列表、残余风险与 9.2 收口结果）。")
A("- `audit/v3.6.0/needs_audit_closure_v36.csv`：992 个 needs-audit 类逐类收口结论（closure_category/verdict/引用方样例）。")
A("- `audit/v3.6.0/page_mapping_v36.md`：HAP 页面↔APK 源码映射快照（224 行；done=192）。")
A("- `audit/v3.6.0/tools/apk_fullscan_v36.py`、`tools/patch_scan_narrative.py`、`tools/gen_needs_audit_closure.py`：生成与叙事更新脚本快照。")
A("- 复跑：`temp/.venv/Scripts/python.exe temp/apk_fullscan_v36.py` 后运行 `temp/gen_needs_audit_closure.py`；脚本依赖 `temp/jadx_final`（脱壳 APK 源码，未纳入 git，受版权/体积限制）与 `docs/page_mapping.md`。")
A("")

with io.open(OUT_MD, "w", encoding="utf-8", newline="\n") as f:
    f.write("\n".join(L))

unassigned = [x for x in closure_rows if "未单列" in x["verdict"] or "未归类" in x["verdict"]]
print("needs_audit=%d closed_gap_rows=%d closure_rows=%d unassigned=%d" % (len(na), len(closed_gap), len(closure_rows), len(unassigned)))
print("closure_categories=", sorted(cat_counts.items()))
print("support_total=%d page_level=%d" % (support_total, sum(v for k, v in cat_counts.items() if k.startswith("page-"))))
print("csv=%s rows=%d md=%s lines=%d" % (OUT_CSV, len(closure_rows), OUT_MD, len(L)))
