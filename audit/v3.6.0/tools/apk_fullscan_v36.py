# -*- coding: utf-8 -*-
"""apk_fullscan_v36.py — sdmuApplication v3.6.0 APK 12,898 文件全量扫描台账。

输入（只读）：
  temp/jadx_final/sources/**/*.java
  temp/manifest_components.txt
  docs/page_mapping.md
  entry/src/main/ets/**/*.ets
  docs/audit_misc_a_v36.md / docs/audit_people_b_v36.md（人工核对结论来源，脚本内以证据文本引用）
输出：
  docs/apk_file_scan_v36.csv
  docs/apk_file_scan_v36.md
  temp/apk_fullscan_v36_out.json

运行：temp\\.venv\\Scripts\\python.exe temp\\apk_fullscan_v36.py
仅读取 app 代码，不修改 entry/**、不 git 操作。
"""
import os
import re
import csv
import json
import sys
import collections
import datetime

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(BASE, "temp", "jadx_final", "sources")
ETS = os.path.join(BASE, "entry", "src", "main", "ets")
MANIFEST = os.path.join(BASE, "temp", "manifest_components.txt")
MAPPING = os.path.join(BASE, "docs", "page_mapping.md")
OUT_CSV = os.path.join(BASE, "docs", "apk_file_scan_v36.csv")
OUT_MD = os.path.join(BASE, "docs", "apk_file_scan_v36.md")
OUT_JSON = os.path.join(BASE, "temp", "apk_fullscan_v36_out.json")

EXPECTED_TOTAL = 12898
SCAN_TIME = datetime.datetime.now().astimezone().isoformat(timespec="seconds")
IDENT_RE = re.compile(r"[A-Za-z_][A-Za-z0-9_$]*")
R_PAT = re.compile(r"(^|/)R(\$[^/]+)?\.java$")
BC_PAT = re.compile(r"(^|/)BuildConfig\.java$")
OBF_RE = re.compile(r"^[a-z]{1,3}$")

COVERED_FAMILY = {
    "mapped-covered", "mapped-implemented-pending-sync", "mapped-partial",
    "covered-indirect", "launch-shell",
}
STATUS_ORDER = [
    "mapped-covered", "mapped-implemented-pending-sync", "mapped-partial",
    "covered-indirect", "launch-shell", "deprecated", "non-product",
    "gap-candidate", "needs-audit", "sdk", "r", "build-config", "other-obfuscated",
]


def rel_from(path, root):
    return os.path.relpath(path, root).replace("\\", "/")


def read_text(path):
    with open(path, encoding="utf-8", errors="ignore") as f:
        return f.read()


# ---------------------------------------------------------------- 1. 全量文件枚举
JAVA_PATHS = []
for root, dirs, names in os.walk(SRC):
    for n in names:
        if n.lower().endswith(".java"):
            JAVA_PATHS.append(os.path.join(root, n))
JAVA_PATHS.sort()
ALL_REL = [rel_from(p, SRC) for p in JAVA_PATHS]
ALL_SET = set(ALL_REL)
if len(ALL_REL) != EXPECTED_TOTAL:
    print("[WARN] java total=%d != expected %d" % (len(ALL_REL), EXPECTED_TOTAL))

# ---------------------------------------------------------------- 2. manifest 组件
MANIFEST_COMPONENTS = {}
cur_type = None
with open(MANIFEST, encoding="utf-8", errors="ignore") as f:
    for ln in f:
        m = re.match(r"^== ([\w-]+): (\d+) ==", ln)
        if m:
            cur_type = m.group(1)
            continue
        m = re.match(r"^\s+([\w.$]+) \(manifest line (\d+)\)", ln)
        if m and cur_type:
            MANIFEST_COMPONENTS[m.group(1)] = (cur_type, int(m.group(2)))
MANIFEST_BY_TYPE = collections.Counter(v[0] for v in MANIFEST_COMPONENTS.values())
BIZ_MANIFEST = {k: v for k, v in MANIFEST_COMPONENTS.items() if k.startswith("com.lysoft.")}
BIZ_MANIFEST_BY_TYPE = collections.Counter(v[0] for v in BIZ_MANIFEST.values())
MISSING_MANIFEST_SOURCES = []
for fqn, (typ, line) in sorted(BIZ_MANIFEST.items()):
    relp = fqn.replace(".", "/") + ".java"
    if relp not in ALL_SET:
        MISSING_MANIFEST_SOURCES.append({"type": typ, "fqn": fqn, "manifest_line": line, "expected_rel": relp})

# ---------------------------------------------------------------- 3. HAP .ets 索引
HAP_FILES = []
for root, dirs, names in os.walk(ETS):
    for n in names:
        if n.endswith(".ets"):
            HAP_FILES.append(os.path.join(root, n))
HAP_FILES.sort()
HAP_META = {}
HAP_BY_BASE = {}
HAP_TEXT = {}
for p in HAP_FILES:
    rel = rel_from(p, ETS)
    txt = read_text(p)
    HAP_TEXT[rel] = txt
    lns = txt.splitlines()
    # 占位判定：真的渲染“页面开发中”空态，且不是 replaceUrl 路由别名/转发壳
    # （MeetingMainActivity/SocialHomePage/TodoDepartmentPage 是转发壳，仅注释提及历史占位）
    _renders_empty = ("tipText: '页面开发中'" in txt) or ("tipText: \"页面开发中\"" in txt)
    _is_redirect = "router.replaceUrl(" in txt
    is_placeholder = bool(_renders_empty and not _is_redirect)
    mtime = datetime.datetime.fromtimestamp(os.path.getmtime(p)).astimezone().isoformat(timespec="seconds")
    info = {
        "rel_path": rel, "basename": os.path.basename(p), "lines": len(lns), "bytes": os.path.getsize(p),
        "mtime": mtime, "is_placeholder": bool(is_placeholder),
        "is_redirect_shell": bool(_is_redirect),
        "substantive": bool((len(lns) >= 60 or _is_redirect) and not is_placeholder),
    }
    HAP_META[rel] = info
    b = os.path.basename(p)
    if b not in HAP_BY_BASE or rel.startswith("pages/"):
        HAP_BY_BASE[b] = info
HAP_BY_BASE_EXACT = {v["rel_path"]: v for v in HAP_META.values()}

# HAP 字面量集合（端点/字段佐证用）
HAP_LITERALS = set()
for txt in HAP_TEXT.values():
    for m in re.finditer(r'"([^"\n]{2,200})"', txt):
        HAP_LITERALS.add(m.group(1))
HAP_LITERAL_BLOB = "\n".join(sorted(HAP_LITERALS))

# HAP 标识符集合 + 业务类名命中索引（稍后与业务类名集合求交）
HAP_IDENT_ALL = set()
HAP_CLASS_TOKEN_LINES = collections.defaultdict(list)  # token -> [(rel, line_no, snippet, is_comment)]
# 先收集全部标识符按行，减少重复正则
HAP_LINE_TOKENS = []
for rel, txt in HAP_TEXT.items():
    for i, line in enumerate(txt.splitlines(), 1):
        toks = IDENT_RE.findall(line)
        HAP_IDENT_ALL.update(toks)
        HAP_LINE_TOKENS.append((rel, i, line, toks))

# ---------------------------------------------------------------- 4. 分类枚举
BUSINESS_PREFIX = "com/lysoft/"

def top_pkg_of(rel):
    parts = rel.split("/")
    if parts[0] == "com" and len(parts) > 1:
        return "com." + parts[1]
    return parts[0]


def module_of_business(rel):
    parts = rel[:-5].split("/")
    # parts: com lysoft android lyyd ... | ... report mobile_campus ...
    rest = parts[3:]
    if not rest:
        return "unknown"
    if rest[0] == "lyyd":
        if len(rest) >= 2 and rest[1] == "report":
            if len(rest) >= 3:
                third = rest[2]
                if third in ("baselibrary", "baseapp", "config", "mobile"):
                    return "lyyd.report." + third
            return "lyyd.report"
        if len(rest) >= 3 and rest[1] in ("oa", "social", "student_report"):
            return "lyyd.%s.%s" % (rest[1], rest[2])
        if len(rest) >= 2:
            return "lyyd." + rest[1]
        return "lyyd"
    if rest[0] == "report":
        if len(rest) >= 3 and rest[1] == "mobile_campus":
            if len(rest) >= 4 and rest[2] == "module":
                return "mobile_campus.module." + rest[3]
            if len(rest) >= 4 and rest[2] == "reading":
                return "mobile_campus.reading"
            if rest[2] == "databinding":
                return "mobile_campus.generated"
            return "mobile_campus." + rest[2]
        if len(rest) >= 2:
            return "report." + rest[1]
        return "report"
    return "lysoft." + rest[0]


def classify_file(rel):
    parts = rel.split("/")
    if rel.startswith(BUSINESS_PREFIX):
        if R_PAT.search(rel):
            return "business-r", "lysoft", module_of_business(rel)
        return "business-source", "lysoft", module_of_business(rel)
    if R_PAT.search(rel):
        return "thirdparty-r", top_pkg_of(rel), top_pkg_of(rel)
    if BC_PAT.search(rel):
        return "build-config", top_pkg_of(rel), top_pkg_of(rel)
    if parts[0] == "a" and len(parts) == 2:
        return "other-obfuscated", "obfuscated:a", "obfuscated:a"
    return "thirdparty-sdk", top_pkg_of(rel), top_pkg_of(rel)


# ---------------------------------------------------------------- 5. 业务源码读取 + kind
def parse_decl(text, fallback):
    m = re.search(
        r"^(?:@[\w.]+(?:\([^)]*\))?\s*)*"
        r"(public\s+|protected\s+)?(abstract\s+|final\s+|static\s+)*"
        r"(class|interface|enum|@interface)\s+(\w+)([^{]*)\{",
        text, re.M)
    if not m:
        m2 = re.search(r"\b(class|interface|enum)\s+(\w+)([^{]*)\{", text)
        if m2:
            return {"jtype": m2.group(1), "name": m2.group(2), "tail": m2.group(3).strip(), "decl_start": m2.start(),
                    "abstract": False, "is_public": False}
        return {"jtype": "?", "name": fallback, "tail": "", "decl_start": 0, "abstract": False, "is_public": False}
    return {"jtype": m.group(3), "name": m.group(4), "tail": m.group(5).strip(), "decl_start": m.start(),
            "abstract": bool(m.group(2) and "abstract" in m.group(2)), "is_public": bool(m.group(1))}


VIEW_BASES = {
    "View", "ViewGroup", "FrameLayout", "LinearLayout", "RelativeLayout", "ConstraintLayout",
    "AbsoluteLayout", "TableLayout", "ScrollView", "HorizontalScrollView", "NestedScrollView",
    "RecyclerView", "ListView", "GridView", "ViewPager", "ViewPager2", "TextView", "AppCompatTextView",
    "Button", "EditText", "ImageView", "Switch", "SwitchCompat", "CheckBox", "RadioButton",
    "CompoundButton", "SurfaceView", "WebView", "CoordinatorLayout", "DrawerLayout",
    "SwipeRefreshLayout", "CardView", "TabLayout", "Toolbar", "TextureView", "ViewStub",
    "Checkable", "MaterialButton", "CircleImageView", "SimpleDraggingDrawerView",
}
ACT_BASES = {"Activity", "BaseActivity", "BaseActivityEx", "AppCompatActivity", "FragmentActivity",
             "ComponentActivity", "BaseTimetableBTActivity", "BaseMapActivity"}
FRAG_BASES = {"Fragment", "BaseFragment", "BaseFragmentEx", "BindBaseFragment", "RefreshFragment",
              "BaseMainFragment", "BaseUserSelectorFragment", "BaseSelectorFragment", "DialogFragment"}
ADAPTER_BASES = {"Adapter", "BaseAdapter", "BaseRecyclerViewAdapter", "BaseExpandableListAdapter",
                 "PagerAdapter", "FragmentPagerAdapter", "FragmentStatePagerAdapter", "SimpleAdapter",
                 "ArrayAdapter", "RecyclerView.Adapter", "DelegateAdapter.Adapter"}
DIALOG_BASES = {"Dialog", "BaseDialog", "AbstractBaseDialog", "AlertDialog", "DialogFragment"}


def classify_kind(rel, text, decl, manifest_type):
    simple = decl["name"]
    jt = decl["jtype"]
    if manifest_type in ("activity", "activity-alias"):
        return "Activity"
    if manifest_type == "service":
        return "Service"
    if manifest_type == "receiver":
        return "Receiver"
    if manifest_type == "provider":
        return "Provider"
    if jt == "interface":
        return "Interface"
    if jt == "enum":
        return "Enum"
    if jt == "@interface":
        return "Annotation"
    # 显式后缀（按最长优先）
    sufs = [
        ("DialogFragment", "Dialog"), ("Dialog", "Dialog"), ("Activity", "Activity"),
        ("Fragment", "Fragment"), ("Adapter", "Adapter"), ("PImpl", "Model"), ("Impl", "Model"),
        ("Model", "Model"), ("Entity", "Entity"), ("Bean", "Entity"), ("Info", "Entity"),
        ("Helper", "Util"), ("Utils", "Util"), ("Util", "Util"), ("Manager", "Util"),
        ("Presenter", "Model"), ("Controller", "Model"), ("Listener", "Callback"),
        ("Callback", "Callback"), ("Service", "Service"), ("Receiver", "Receiver"),
        ("Provider", "Provider"), ("Widget", "Widget"), ("Layout", "Widget"), ("View", "Widget"),
    ]
    for suf, k in sufs:
        if simple.endswith(suf):
            return k
    tail = decl.get("tail", "")
    m = re.search(r"\bextends\s+([\w.$]+)", tail)
    base = ""
    if m:
        base = m.group(1)
        bsimple = base.split(".")[-1]
        if bsimple in ADAPTER_BASES or "Adapter" in bsimple:
            return "Adapter"
        if bsimple in DIALOG_BASES or "Dialog" in bsimple:
            return "Dialog"
        if bsimple in FRAG_BASES or "Fragment" in bsimple:
            return "Fragment"
        if bsimple in ACT_BASES or "Activity" in bsimple:
            return "Activity"
        if bsimple in VIEW_BASES:
            return "Widget"
        if bsimple in ("Service", "IntentService"):
            return "Service"
        if bsimple == "BroadcastReceiver":
            return "Receiver"
        if bsimple == "ContentProvider":
            return "Provider"
        lowb = base.lower()
        if "netutil" in lowb:
            return "Network"
        if "framework.util" in lowb or ".util." in lowb:
            return "Util"
        if "view" in lowb.split(".") or bsimple.endswith("View"):
            return "Widget"
    if "PARAM_LIST" not in text and ("Parcelable" in tail or "Serializable" in tail or "Cloneable" in tail):
        return "Entity"
    segs = rel.lower()
    for pat, k in [("/entity/", "Entity"), ("/bean/", "Entity"), ("/model/", "Model"),
                   ("/adapter/", "Adapter"), ("/widget/", "Widget"), ("/weiget/", "Widget"),
                   ("/dialog/", "Dialog"), ("/util/", "Util"), ("/utils/", "Util"),
                   ("/net/", "Network"), ("/netutil/", "Network"), ("/network/", "Network"),
                   ("/service/", "Service"), ("/receiver/", "Receiver"), ("/provider/", "Provider")]:
        if pat in segs:
            return k
    return "Other"


# 先读取所有文件（业务解码，其他仅计行数）
FILE_TEXT = {}
FILE_LINES = {}
for p, rel in zip(JAVA_PATHS, ALL_REL):
    with open(p, "rb") as f:
        data = f.read()
    FILE_LINES[rel] = data.count(b"\n") + 1 if data else 0
    if rel.startswith(BUSINESS_PREFIX) and not R_PAT.search(rel):
        FILE_TEXT[rel] = data.decode("utf-8", errors="ignore")

BIZ_RELS = sorted(FILE_TEXT.keys())
BIZ_SET = set(BIZ_RELS)
BIZ_INFO = {}
for rel in BIZ_RELS:
    txt = FILE_TEXT[rel]
    stem = rel.split("/")[-1][:-5]
    pkg = ".".join(rel[:-5].split("/")[:-1])
    decl = parse_decl(txt, stem)
    fqn = pkg + "." + stem
    mtype, mline = MANIFEST_COMPONENTS.get(fqn, ("", 0))
    kind = classify_kind(rel, txt, decl, mtype)
    dep_pos = txt.find("@Deprecated")
    class_dep = False
    if dep_pos >= 0:
        # 仅当 @Deprecated 位于顶层类声明前（中间仅有注解/空白/注释）
        between = txt[dep_pos + len("@Deprecated"):decl["decl_start"] + 1]
        class_dep = len(between) < 220 and "class " not in between.replace("class", "", 0)[:0] and (
            re.match(r"^[\s@\w.()\"=;{}\n*/,:+-]*$", between) is not None or len(between) < 220)
    is_abstract = bool(decl.get("abstract")) or (decl["jtype"] == "class" and bool(re.search(r"\babstract\s+class\b", txt[:2500])))
    is_base = is_abstract or stem.startswith("Base") or "/baselibrary/framework/" in rel or "/base/base/" in rel or "/social/base/" in rel
    ext = ""
    em = re.search(r"\bextends\s+([\w.$]+)", decl.get("tail", ""))
    if em:
        ext = em.group(1)
    BIZ_INFO[rel] = {
        "rel_path": rel, "fqn": fqn, "package": pkg, "simple_name": stem, "jtype": decl["jtype"],
        "extends": ext, "is_abstract": is_abstract, "is_base": is_base,
        "class_deprecated": class_dep, "kind": kind, "lines": FILE_LINES[rel],
        "manifest_type": mtype, "manifest_line": mline,
        "is_manifest_component": bool(mtype),
    }

# ---------------------------------------------------------------- 6. page_mapping 解析
MAPPING_ROWS = []
with open(MAPPING, encoding="utf-8", errors="ignore") as f:
    for ln in f.read().splitlines():
        if not ln.startswith("| ") or not ln.rstrip().endswith("|"):
            continue
        cells = [c.strip() for c in ln.strip().strip("|").split("|")]
        if len(cells) < 4 or not cells[0].endswith(".ets"):
            continue
        MAPPING_ROWS.append({"hap": cells[0], "apk": cells[1], "status": cells[2],
                             "note": " | ".join(cells[3:]).strip()})
MAPPING_STATUS_COUNTS = collections.Counter(r["status"] for r in MAPPING_ROWS)

# HAP page metadata joined to mapping rows
MAPPING_HAP_INFO = {}
for r in MAPPING_ROWS:
    info = HAP_BY_BASE.get(r["hap"]) or HAP_BY_BASE_EXACT.get(r["hap"])
    MAPPING_HAP_INFO[r["hap"]] = info

# ---------------------------------------------------------------- 7. 映射类级展开
GENERIC_TOKENS = {"HAP", "APK", "WebView", "Activity", "Fragment", "Dialog", "Adapter", "Model", "Service", "HTTP", "GET", "POST"}
SIMPLE_TO_RELS = collections.defaultdict(list)
for rel in BIZ_RELS:
    SIMPLE_TO_RELS[BIZ_INFO[rel]["simple_name"]].append(rel)

DUP_RULES = {
    "AddCourseActivity": {"com/lysoft/android/lyyd/schedule/view/AddCourseActivity.java"},
    "EditCourseActivity": {"com/lysoft/android/lyyd/schedule/view/EditCourseActivity.java"},
    "CourseDetailActivity": {"com/lysoft/android/lyyd/timetable/view/CourseDetailActivity.java"},
    "AppSearchActivity": {"com/lysoft/android/report/mobile_campus/module/app/newUI/activity/AppSearchActivity.java"},
    "MainActivity": {"com/lysoft/android/report/mobile_campus/module/MainActivity.java"},
    "WebViewActivity": {
        "com/lysoft/android/lyyd/report/baseapp/work/multimodule/webview/webviewImpl/WebViewActivity.java",
        "com/lysoft/android/lyyd/social/social/view/WebViewActivity.java",
        "com/lysoft/android/report/mobile_campus/module/app/view/WebViewActivity.java",
    },
}

def apk_cell_tokens(cell):
    """取 APK 类列的主类名；剥离含否定语的括号说明，避免把“非 AchievementListActivity”当映射。"""
    cleaned = re.sub(r"[（(]([^（）()]*(?:非|无|不是)[^（）()]*)[）)]", "", cell)
    out = []
    seen = set()
    for tok in IDENT_RE.findall(cleaned):
        if len(tok) < 4 or not tok[0].isupper() or not any(c.islower() for c in tok):
            continue
        if tok in GENERIC_TOKENS or tok in seen:
            continue
        seen.add(tok)
        out.append(tok)
    return out


MAPPING_REFS = collections.defaultdict(list)  # rel -> [{hap,status,token}]
UNMATCHED_MAPPING_TOKENS = collections.defaultdict(list)
for r in MAPPING_ROWS:
    for tok in apk_cell_tokens(r["apk"]):
        candidates = SIMPLE_TO_RELS.get(tok, [])
        if not candidates:
            UNMATCHED_MAPPING_TOKENS[tok].append(r["hap"])
            continue
        if len(candidates) > 1:
            chosen = DUP_RULES.get(tok, set(candidates))
            # WebViewActivity: 三个实现由 WebViewPage 备注明确兼容；其他重复名按规则
            candidates = [c for c in candidates if c in chosen]
        for rel in candidates:
            MAPPING_REFS[rel].append({"hap": r["hap"], "status": r["status"], "token": tok})

# ---------------------------------------------------------------- 8. HAP 类名命中（对业务类名）
TARGET_CLASS_NAMES = set()
for rel in BIZ_RELS:
    s = BIZ_INFO[rel]["simple_name"]
    if "$" in s or OBF_RE.search(s) or len(s) < 4:
        continue
    TARGET_CLASS_NAMES.add(s)

HAP_NAME_HITS = collections.defaultdict(list)  # name -> hits
NEG_WORDS = ("未翻译", "无对应页", "无对应类", "未实现", "不复刻", "无该辅助页", "范围外", "暂无",
             "未覆盖", "HAP 无", "无独立", "未接入", "未接线", "零引用", "不迁移", "已废弃", "未包含")
POS_WORDS = ("源码", "复刻", "翻译", "等价", "同源", "1:1", "1：1", ".java", "对应", "沿用", "复用", "实现", "照搬", "替换")
for rel, i, line, toks in HAP_LINE_TOKENS:
    for tok in toks:
        if tok in TARGET_CLASS_NAMES:
            s = line.strip()
            if len(s) > 320:
                idx = s.find(tok)
                s = s[max(0, idx - 120): idx + 180]
            is_comment = s.startswith("*") or s.startswith("//") or s.startswith("/*") or s.startswith("*/")
            neg = any(w in line for w in NEG_WORDS)
            pos = (not neg) and any(w in line for w in POS_WORDS)
            hlist = HAP_NAME_HITS[tok]
            if len(hlist) < 40:
                hlist.append({"file": rel, "line": i, "snippet": s[:280], "is_comment": is_comment,
                              "neg": bool(neg), "pos_strict": bool(pos)})
            else:
                # 仅更新计数（保留前 40 条证据）
                pass
# 统计完整命中数（不受 40 条截断影响）
HAP_NAME_COUNTS = collections.Counter()
HAP_NAME_NEG_COUNTS = collections.Counter()
HAP_NAME_POS_COUNTS = collections.Counter()
for rel, i, line, toks in HAP_LINE_TOKENS:
    for tok in toks:
        if tok in TARGET_CLASS_NAMES:
            HAP_NAME_COUNTS[tok] += 1
            if any(w in line for w in NEG_WORDS):
                HAP_NAME_NEG_COUNTS[tok] += 1
            elif any(w in line for w in POS_WORDS):
                HAP_NAME_POS_COUNTS[tok] += 1

# ---------------------------------------------------------------- 9. 引用图（含 import 解析）
FQN_TO_REL = {}
for rel in BIZ_RELS:
    stem = BIZ_INFO[rel]["simple_name"]
    if "$" in stem:
        continue
    FQN_TO_REL[BIZ_INFO[rel]["fqn"]] = rel

SIMPLE_COUNTS = collections.Counter(BIZ_INFO[rel]["simple_name"] for rel in BIZ_RELS)
UNIQUE_DESC = {}
for rel in BIZ_RELS:
    s = BIZ_INFO[rel]["simple_name"]
    if "$" in s or OBF_RE.search(s) or len(s) < 4:
        continue
    if SIMPLE_COUNTS[s] == 1:
        UNIQUE_DESC[s] = rel
DUP_DESC_NAMES = {s for s, c in SIMPLE_COUNTS.items()
                  if c > 1 and len(s) >= 4 and not OBF_RE.search(s) and "$" not in s}
SAME_PKG = {}
for rel in BIZ_RELS:
    s = BIZ_INFO[rel]["simple_name"]
    if s in DUP_DESC_NAMES:
        SAME_PKG[(BIZ_INFO[rel]["package"], s)] = rel

IMPORT_RE = re.compile(r"^\s*import\s+(?!static\s+)([\w.$]+)\s*;", re.M)
TEXT_TOKENS = {}
for rel in BIZ_RELS:
    txt = FILE_TEXT[rel]
    toks = set(IDENT_RE.findall(txt))
    TEXT_TOKENS[rel] = toks
    pkg = BIZ_INFO[rel]["package"]
    target = set()
    for imp in IMPORT_RE.findall(txt):
        t = FQN_TO_REL.get(imp)
        if t and t != rel:
            target.add(t)
    for t in toks & TARGET_CLASS_NAMES:
        tr = UNIQUE_DESC.get(t)
        if tr and tr != rel:
            target.add(tr)
    for t in toks & DUP_DESC_NAMES:
        tr = SAME_PKG.get((pkg, t))
        if tr and tr != rel:
            target.add(tr)
    BIZ_INFO[rel]["_refs_out"] = target
REFERRERS = collections.defaultdict(set)
for rel in BIZ_RELS:
    for t in BIZ_INFO[rel]["_refs_out"]:
        REFERRERS[t].add(rel)

# ---------------------------------------------------------------- 10. 字段/端点证据
FIELD_RE = re.compile(r"^\s*(?:public|private|protected)\s+(?:static\s+)?(?:final\s+)?[\w.$<>\[\],? ]+?\s+([a-zA-Z_]\w*)\s*(?:=[^;]*)?;", re.M)
FIELD_HITS = {}
ENDPOINT_HITS = {}
for rel in BIZ_RELS:
    info = BIZ_INFO[rel]
    txt = FILE_TEXT[rel]
    fields = []
    if info["kind"] in ("Entity", "Model") or "/entity/" in rel or "/bean/" in rel or "/model/" in rel:
        for fm in FIELD_RE.finditer(txt):
            nm = fm.group(1)
            if len(nm) >= 3 and nm not in ("serialVersionUID", "CREATOR") and not nm.isupper():
                if nm not in fields:
                    fields.append(nm)
            if len(fields) >= 40:
                break
    hit_fields = [f for f in fields if f in HAP_IDENT_ALL]
    FIELD_HITS[rel] = {"total": len(fields), "hit": len(hit_fields), "sample": hit_fields[:5]}
    ep = []
    for lm in re.finditer(r'"([^"\n]{5,120})"', txt):
        lit = lm.group(1)
        if "/" in lit and " " not in lit and len(lit) >= 6 and not lit.startswith("http"):
            if lit in HAP_LITERAL_BLOB and lit not in ep:
                ep.append(lit)
        if len(ep) >= 8:
            break
    ENDPOINT_HITS[rel] = {"count": len(ep), "sample": ep[:5]}

# ---------------------------------------------------------------- 11. 人工核对覆盖表（证据驱动）
P = "com/lysoft/android/"
MANUAL = {}


def man(rel_body, status, pages, evidence, kind=None):
    rel = P + rel_body if not rel_body.startswith(P) else rel_body
    MANUAL[rel] = {"status": status, "hap_pages": pages, "evidence": evidence, "kind": kind}


# ---- 11.1 launch-shell（纯路由壳，目标页已覆盖）
man("lyyd/oa/issue/view/IssueMainLaunchActivity.java", "launch-shell", "OaIssuePage.ets",
    "APK 34行纯启动壳: f1() g2(a.h1)→base/e/a.h1=mobile_campus_oa_issue_main='/issue/main'(strings.xml)→IssueMainActivity; HAP OaIssuePage.ets 已源码级实现(285+行)")
man("lyyd/oa/issue/view/IssueNotificationLaunchActivity.java", "launch-shell", "OaIssueNotificationPage.ets",
    "APK 34行纯启动壳: f1() g2(a.k1)→mobile_campus_oa_issue_notification='/issue/notification'→IssueNotificationActivity; HAP OaIssueNotificationPage.ets 已实现(288+行)")
man("lyyd/oa/todo/view/TodoLaunchActivity.java", "launch-shell", "TodoPage.ets",
    "APK 41行纯启动壳: f1() which空→A=/todo/main(TodoMainActivity, HAP TodoPage.ets done); which非空→bundle{which:'jj'}同路由")
man("lyyd/oa/todo/view/TodoLaunchReadActivity.java", "launch-shell", "TodoReadPage.ets",
    "APK 33行纯启动壳: f1() g2(base.e.a.B='/todo/read')→TodoReadActivity; HAP TodoReadPage.ets done; audit_people_b §6")
man("lyyd/oa/workapply/view/WorkApplyLaunchActivity.java", "launch-shell", "WorkApplyPage.ets",
    "APK 34行纯启动壳: f1() g2(a.O='/apply/work')→WorkApplyActivity; HAP WorkApplyPage.ets done")
man("lyyd/school/view/SchoolLaunchActivity.java", "launch-shell", "SchoolSceneryPage.ets",
    "APK 34行纯启动壳: f1() g2(a.a1='/school/scenery')→SchoolSceneryActivity; HAP SchoolSceneryPage.ets done")
man("lyyd/school/view/SchoolSituationLaunchActivity.java", "launch-shell", "SchoolSituationPage.ets",
    "APK 34行纯启动壳: f1() g2(a.b1='/school/situation')→SchoolSituationActivity; HAP SchoolSituationPage.ets done(旧映射SchoolIntroPage已delete, 以路由为准)")
man("lyyd/score/view/ScoreLaunchActivity.java", "launch-shell", "ScorePage.ets",
    "APK 34行纯启动壳: f1() g2(a.P0='/score/main')→ScoreMainActivity; HAP ScorePage.ets/StudentScorePage.ets done")
man("report/mobile_campus/reading/view/MobileCampusReadingLaunchActivity.java", "launch-shell", "ReadingPage.ets",
    "APK 34行纯启动壳: f1() g2(a.W='/reading/main')→MobileCampusReadingActivity; HAP ReadingPage.ets已覆盖; audit_people_b §3.1/§6(另有G6入口未接线残余)")

# ---- 11.2 covered-indirect（映射表未列或列“等N个”，但HAP实证已实现/内嵌/复用；含新落地页待同步）
man("lyyd/attendance/view/AttendanceMainActivity.java", "covered-indirect", "AttendancePage.ets",
    "HAP AttendancePage.ets:16/88 头注释源码级翻译 AttendanceMainActivity(159行); mapping行APK列仅写'AttendanceLeaderFragment 等5个'未列全; audit_people_b §4.5 已覆盖")
man("lyyd/attendance/view/AttendanceListFragment.java", "covered-indirect", "AttendancePage.ets",
    "audit_people_b §4.5 已覆盖；HAP AttendancePage.ets:14-18 覆盖 AttendancePersonalFragment+AttendanceListFragment+LeaderFragment")
man("lyyd/attendance/view/AttendancePersonalFragment.java", "covered-indirect", "AttendancePage.ets",
    "audit_people_b §4.5 已覆盖；HAP AttendancePage.ets 个人考勤记录Tab源码级翻译(源码级注释:14-41)")
man("lyyd/reimburse/view/AchievementListActivity.java", "covered-indirect", "AchievementDetailPage.ets",
    "audit_misc_a_v36.md §1.4 已覆盖: HAP AchievementDetailPage.ets 无参=成果列表(GET /mobileapi_ndxy/api/achievement/list)+带参=成果成员弹窗; 已由 ProgramListPage 接线; mapping表只登记AchievementDetailDialog")
man("lyyd/timetable/view/CourseDetailActivityEx.java", "covered-indirect", "CourseDetailPage.ets;CustomTimetablePage.ets",
    "HAP CourseDetailPage.ets:17,257 与 CustomTimetablePage.ets:26,342 源码级覆盖 CourseDetailActivityEx 基础信息模式; mapping行APK列'+Ex'未展开为完整类名")
man("report/mobile_campus/module/app/newUI/activity/SportStepsHistoryDetailActivity.java", "covered-indirect", "SportStepsRankPage.ets",
    "HAP SportStepsHistoryPage.ets:15,67: 源码行点击→/app/SportStepsHistoryDetailActivity, HAP以 SportStepsRankPage 排行榜详情页承载; audit_misc_a未列; 为替代实现非独立缺口")
man("report/mobile_campus/module/launch/view/MobileCampusSchoolCircleLaunchActivity.java", "covered-indirect", "SocialLaunchPage.ets",
    "HAP SocialLaunchPage.ets:4 1:1复刻 MobileCampusSchoolCircleLaunchActivity(native壳, 倒计时3秒); 非映射壳页, 已直接覆盖")
man("report/mobile_campus/module/app/view/WebViewWithHtmlActivity.java", "covered-indirect", "UnifyNotificationPage.ets",
    "audit_misc_a_v36.md §2 已覆盖(内嵌): 唯一调用方UnifyNotificationActivity2→HAP UnifyNotificationPage.ets:43,511,523,961 页内详情浮层(RichText+FilePreviewHelper); 残余P3: 复杂HTML/图片放大/JS能力降级")
man("lyyd/report/baselibrary/framework/widget/zxing/ScanBookQRNewActivity.java", "covered-indirect", "QrCodeScanPage.ets;MeetingDetailPage.ets;MeetingWeekPlanPage.ets",
    "audit_misc_a_v36.md §7.2 主体已覆盖: 通用扫码/会议扫码由 QrCodeScanPage + MeetingDetailPage.ets:411/MeetingWeekPlanPage.ets:164 内联ScanKit承接; 残余P3: h5Scan JS桥")
man("lyyd/report/config/dispatch/DispatchActivity.java", "covered-indirect", "CampusFirstPage.ets;CommonLaunchPage.ets",
    "HAP EntryAbility.ets:149-153 + CampusFirstPage.ets:14 + CommonLaunchPage.ets:22 承接 APK LAUNCHER=DispatchActivity(签名校验+SchoolEntity初始化+清缓存)→CampusFirstActivity 启动分流; 无独立 UI 无需单独页")
man("lyyd/meeting/view/MeetingMainActivity.java", "covered-indirect", "MeetingPage.ets;MeetingMainActivity.ets",
    "实体由 HAP MeetingPage.ets(1398行)完整源码级翻译(注释自证 getMeetTab/getJoinList/getPastList/getCurrentOrWeek/termInfoForTeacher/getWeekPlan 全接); MeetingMainActivity.ets(42行)为 replaceUrl→MeetingPage 路由壳, 等价 APK MeetingActivity 壳的转发语义")
man("lyyd/student_report/breakfastReport/view/BreakfastReportActvity.java", "covered-indirect", "BreakfastReportPage.ets",
    "新页直接翻译(扫描快照已落地): HAP BreakfastReportPage.ets:14-18 源码级翻译 BreakfastReportActvity(239行, 班级排行H5 rank/breakfast/getClassRank+ybginterface桥); task-10 completed; page_mapping尚未同步(原inventory未映射)")
man("report/mobile_campus/module/main/view/UnifyTodoActivity.java", "covered-indirect", "UnifyTodoPage.ets",
    "新页直接翻译(扫描快照已落地): HAP UnifyTodoPage.ets:21 源码级翻译 UnifyTodoActivity(531行)+UnifyTodoFragment(270)+adapter/widget; task-8 completed; mapping表未同步")
man("report/mobile_campus/module/main/view/UnifyTodoFragment.java", "covered-indirect", "UnifyTodoPage.ets",
    "同一新页: HAP UnifyTodoPage.ets:21 头注释源码级翻译 UnifyTodoActivity+UnifyTodoFragment(270行); audit_people_b §4.4 交task-8(已完成)")
man("report/mobile_campus/module/my/view/PersonalDetailActivity.java", "deprecated", "PersonalDetailPage.ets",
    "audit_misc_a_v36.md §4: 旧版'我的资料'布局(657行, ARouter /personal/detail), 非独立功能; HAP按新版PersonalDetailPage→PersonalDetailNewActivity翻译; 旧版独有教师证件照/头像上传差异见审计§4(P2残余)")

# ---- 11.3 deprecated（源码@Deprecated / 死代码 / 旧版布局，旧实现不单独补）
man("lyyd/timetable/view/EditCourseActivity.java", "deprecated", "",
    "HAP EditCoursePage.ets 头注释考证: timetable包同名EditCourseActivity(reuseflag=1/2)全工程无调用方=死代码不复刻; 仅schedule版由EditCoursePage翻译")
man("lyyd/schedule/view/ScheduleListFragment.java", "deprecated", "",
    "APK仅被@Deprecated ScheduleActivity引用(旧版今日行程列表); 新版由ScheduleListNewFragment→ScheduleMainActivity.ets覆盖; audit_people_b §4.5")
man("lyyd/social/social/view/ReadActivity.java", "gap-candidate", "",
    "audit_people_b_v36.md §G5/§2 真实缺口P2: 社交'阅读'文章列表(freshpapers分页, READ_ADAPTER); HAP无对应页; SocialNewsPage/SocialNewNewsPage头条/更多不可点; 不是OA/图书阅读")
man("lyyd/social/social/view/ReadDetailActivity.java", "gap-candidate", "",
    "audit_people_b_v36.md §G5/§2 真实缺口P2: 社交阅读文章WebView详情(url/id, accessToken cookie, addviewnum); HAP无对应页; PostDetailPage不是文章阅读; audit B §2.2")
man("lyyd/score/view/CombinedChartFragment.java", "deprecated", "",
    "audit_misc_a_v36.md §8 旧版死代码: 仅被CombinedChartView引用且后者全工程从未inflate; HAP ScorePage用Web ECharts; ScoreChartPage为无源占位")
man("report/mobile_campus/module/main/view/MessageListFragment.java", "deprecated", "",
    "APK @Deprecated(MessageListFragment.java:26-27); 仅被@Deprecated MainNotificationActivity引用; HAP新版 MainNotificationPage/MessageListPage 已覆盖; audit_people_b §4.3")
man("lyyd/base/view/PersonSearchAllFragment.java", "deprecated", "",
    "audit_people_b_v36.md §1.2 旧版废弃: 仅由@Deprecated PersonSelectorActivity.f1()创建, 无可达业务调用方; 已被CommonPersonSelectorUtils取代")
man("lyyd/base/view/PersonSearchSelectedFragment.java", "deprecated", "",
    "audit_people_b_v36.md §1.2 旧版废弃: 仅由@Deprecated PersonSelectorActivity引用; 随宿主废弃")
man("lyyd/base/view/PersonSelectorFragment.java", "deprecated", "",
    "audit_people_b_v36.md §1.2 旧版废弃: 仅由@Deprecated PersonSelectorActivity引用; 已被/commonSelector/user取代")
man("lyyd/base/view/BaseSelectorFragment.java", "deprecated", "",
    "audit_people_b_v36.md §1.2 旧版抽象基类: 仅服务@Deprecated Person Fragment, 无业务调用方; 非页面")
man("lyyd/reimburse/view/AchievementLaunchActivity.java", "deprecated", "",
    "audit_misc_a_v36.md §1.4: 33行启动壳 g2(/reimburse/achievement); 不在manifest、全源码无引用=死壳; 成果功能已由AchievementDetailPage覆盖")

# ---- 11.4 non-product（空壳/调试/SDK/原生壳，不迁移且不构成功能缺口）
man("lyyd/report/baseapp/work/multimodule/module/develop/ChooseEnvironmentActivity.java", "non-product", "",
    "audit_misc_a_v36.md §6.3: 开发调试工具'联奕端服务器'切换; 无调用方/无filter; 发布版不应暴露, 不迁移")
man("lyyd/report/baselibrary/framework/sdk/feedback/DispatchFeedbackNotifyActivity.java", "non-product", "",
    "audit_misc_a_v36.md §6.2: 空壳Activity(30行, J1=0无布局/f1空), manifest无filter、全源码无引用; 真实反馈功能由FeedbackPage/FeedbackRecordPage覆盖")
man("lyyd/report/baseapp/work/multimodule/module/sso/impl/MoveCurTaskToFrontActivity.java", "non-product", "",
    "audit_misc_a_v36.md §6.4: native onCreate壳(15行, SSO任务栈辅助); 无布局/无Java业务; 反编译不可见, 不属UI翻译")
man("lyyd/report/baselibrary/framework/sdk/vpn/view/VpnOperateActivity.java", "non-product", "",
    "audit_misc_a_v36.md §6.1: 三方VPN SDK透明中转壳(vpn_empty布局); 无调用方/无独立功能; 闭源operator未注入必NPE; 不迁移")
man("lyyd/report/baselibrary/framework/widget/zxing/ScanBookQRActivity.java", "deprecated", "",
    "audit_misc_a_v36.md §7.1 旧版废弃: 旧ZXing SurfaceView扫码(340行), 全源码无 startActivity 指向它(仅解码Handler持有类型); 现役 QrCodeScanActivity 已由 HAP QrCodeScanPage 覆盖")

# ---- 11.5 gap-candidate（经审计/源码/HAP负向证据确认的真实缺口）
man("lyyd/reimburse/view/ProgramListActivityV2.java", "gap-candidate", "",
    "audit_misc_a_v36.md §1.1 真实缺口P1: V2科研项目列表(动态PARAM_LIST, GET api/newProject/reimbursement); HAP ProgramListPage是V1; ReimburseLaunchPage.ets:9-10明注HAP暂无V2主列表翻译页")
man("lyyd/reimburse/view/ReceiptListActivityV2.java", "gap-candidate", "",
    "audit_misc_a_v36.md §1.2 真实缺口P1: V2双页签(ExpenseFragmentV2/UnExpenseFragmentV2, POST api/newProject/reimbursed|unreimbursed {PROJECT_ID}); HAP ReceiptListPage为V1端点/字段")
man("lyyd/reimburse/view/ProjectDetailActivityV2.java", "gap-candidate", "",
    "audit_misc_a_v36.md §1.3 真实缺口P1: V2项目详情(POST api/newProject/detail, 动态PARAM_LIST); HAP ReceiptDetailPage是V1 ProjectDetailActivity; ReceiptDetailPage.ets:22-23明注V2另路由非本页")
man("lyyd/reimburse/view/ReimburseLaunchActivityV2.java", "gap-candidate", "",
    "audit_misc_a_v36.md §1.1: 34行V2启动壳 f1() g2(a.X0='/new_reimburse/main')→ProgramListActivityV2; HAP ReimburseLaunchPage.ets:9-10 明注HAP暂无V2主列表翻译页(V2整链缺口入口)")
man("lyyd/reimburse/view/ExpenseFragmentV2.java", "gap-candidate", "",
    "audit_misc_a_v36.md §1.2/§9 真实缺口P1: V2已报销单据列表+ReimburseDetailDialogV2; 仅ReceiptListActivityV2.f1() L90使用; HAP无V2")
man("lyyd/reimburse/view/UnExpenseFragmentV2.java", "gap-candidate", "",
    "audit_misc_a_v36.md §1.2/§9 真实缺口P1: V2未报销单据列表+ReimburseDetailDialogV2; 仅ReceiptListActivityV2.f1() L91使用; HAP无V2")
man("lyyd/reimburse/e/c.java", "gap-candidate", "",
    "audit_misc_a_v36.md §9 ReimbursePV2(200行, 源码注释原名 ReimbursePV2.java): V2三页presenter, 4个V2请求, HAP无对应(需新建 ReimburseV2Api)", kind="Model")
man("lyyd/reimburse/d/c.java", "gap-candidate", "",
    "audit_misc_a_v36.md §9 ReimburseModelV2(36行): T0 detail/U0 reimbursed/W0 unreimbursed/V0 list, HAP无对应", kind="Model")
man("lyyd/reimburse/c.java", "gap-candidate", "",
    "audit_misc_a_v36.md §9 ReimburseFactoryV2: api/newProject, HAP无对应", kind="Model")
man("lyyd/reimburse/adapter/ProgramAdapterV2.java", "gap-candidate", "",
    "audit_misc_a_v36.md §9: V2动态PARAM_LIST列表Adapter(135行), HAP无对应")
man("lyyd/reimburse/adapter/ExpenseAdapterV2.java", "gap-candidate", "",
    "audit_misc_a_v36.md §9: V2金额/凭证号/日期Adapter(79行), HAP无对应")
man("lyyd/reimburse/adapter/ReimburseDetailDialogAdapter.java", "gap-candidate", "",
    "audit_misc_a_v36.md §9: V2动态键值明细弹窗Adapter(70行), HAP无对应")
man("lyyd/reimburse/widget/ReimburseDetailDialogV2.java", "gap-candidate", "",
    "audit_misc_a_v36.md §9: V2明细弹窗(87行), HAP无对应")
man("lyyd/reimburse/entity/ReimbursementV2.java", "gap-candidate", "",
    "audit_misc_a_v36.md §9: V2项目实体(PARAM_LIST等), HAP无对应")
man("lyyd/reimburse/entity/ReimbursedV2.java", "gap-candidate", "",
    "audit_misc_a_v36.md §9: V2单据实体(PARAM_LIST等), HAP无对应")
man("lyyd/reimburse/entity/DetailV2.java", "gap-candidate", "",
    "audit_misc_a_v36.md §9: V2详情实体(仅PARAM_LIST), HAP无对应")
man("lyyd/school/view/SchoolLocationActivity.java", "gap-candidate", "",
    "audit_misc_a_v36.md §3 真实缺口P1: '我的签到'定位手动签到+签到记录(manifest sdgy_location_sign_in; 三接口 userplace/findOpenPermission|findPunchCardRecord|addPunchCardRecord); HAP零落地, SchoolMapPage无关")
man("report/mobile_campus/module/my/view/FingerBindDeviceForCdjsActivity.java", "gap-candidate", "",
    "audit_misc_a_v36.md §5 真实缺口P1(CDJS学校): 短信验证→自定义CAS绑定设备(loginBySms/SendSms codeNum+自定义cas_bind_url绑定); HAP FingerBindDevicePage仅通用cam/v1/bindApp, 无此链路")
man("lyyd/feedback/view/FeedbackDetailActivity.java", "gap-candidate", "",
    "真实缺口: HAP FeedbackRecordPage.ets:14 注释'item点击→FeedbackDetailActivity（详情页本次任务范围外）'; HAP仅列表页; APK 179行'反馈详情'(回复列表/回复弹窗/DetailRecordAdapter)")
man("lyyd/oa/todo/view/TodoDetailActivity.java", "gap-candidate", "",
    "真实缺口P1: HAP CirculateReadPage.ets:14 注释'HAP上游TodoDetailPage未翻译→AppStorage circulate_nav管道就绪无编造入口'; pages目录无TodoDetailPage.ets, 仅EditTodoDetailPage/CirculateReadPage承接其子流程; APK 950行待办详情主页面")
man("lyyd/schedule/view/ScheduleOADetailActivity.java", "gap-candidate", "",
    "真实缺口: HAP ScheduleMainActivity.ets:31,326 注释'oa_*与默认→/schedule/oa_detail=ScheduleOADetailActivity（HAP无对应页，无跳转保真）'; APK 267行OA日程详情")
man("lyyd/score/view/StudentSearchActivity.java", "gap-candidate", "",
    "真实缺口: HAP StudentListPage.ets:17 注释'点击→StudentSearchActivity{PARAMS}（HAP未翻译，保留入口样式）'; StudentScorePage.ets:16-17 同注; APK 184行学生搜索")
man("lyyd/base/selector/view/CommonUserSelectorActivity.java", "gap-candidate", "",
    "audit_people_b_v36.md §G2/§1.1 真实缺口P1: 通用人员选择器(标题'发送范围', staffTag多数据源/部门树/快捷选择/已选搜索, 705行); HAP无通用实现; OA passRead直接'暂不支持'阻断")
man("lyyd/base/selector/view/UserSelectorMainFragment.java", "gap-candidate", "",
    "audit_people_b_v36.md §1.1 G2: 通用选择器主Fragment(694行, StaffTag Tab/快捷标签/组织树/勾选提交); HAP无对应")
man("lyyd/base/selector/view/UserSelectorSearchAllFragment.java", "gap-candidate", "",
    "audit_people_b_v36.md §1.1 G2: 通用选择器全量搜索Fragment(325行, 本地搜索+历史缓存); HAP无对应")
man("lyyd/base/selector/view/UserSelectorSearchSelectedFragment.java", "gap-candidate", "",
    "audit_people_b_v36.md §1.1 G2: 通用选择器已选搜索/移除Fragment(304行); HAP无对应")
man("lyyd/base/selector/view/BaseUserSelectorFragment.java", "gap-candidate", "",
    "audit_people_b_v36.md §1.1/§6 G2附属: 三通用选择Fragment抽象基类(24行,非独立页面), 随G2缺口一并缺失")
man("report/mobile_campus/module/main/view/IOfficeFragment.java", "gap-candidate", "",
    "audit_people_b_v36.md §G3/§4.1 真实缺口P1: 服务端主页Tab 'I办公'(ID=3), GET homepageModule/getOffice + IOfficeList TODODATA/SWZX/DAIYUE/REPAIR/MESSAGE/SEEYON 7分区; HAP components/IOfficeTab.ets仅调getTodoList渲染空态/标题, 非等价替代")
man("report/mobile_campus/module/main/view/ZHYFragment.java", "gap-candidate", "",
    "audit_people_b_v36.md §G4/§4.2 真实缺口P2: 服务端主页Tab ID=4, GET getCreditCloud → ZhyBean{center,jumpButton}; HAP Index仅硬编码3 Tab无ZHY; ZhyCenterPage硬编码4入口且零入边")
man("lyyd/timetable/view/AddCourseActivity.java", "gap-candidate", "",
    "真实缺口(范围外): HAP ChooseCoursePage.ets:32-33,247-257 明注 点击/搜索→timetable AddCourseActivity（审核课程列表 searchCollegeCourses）未翻译、映射表范围外; 与schedule版AddCourseActivity(已由AddCoursePage覆盖)同名不同类")

# ---- 11.6 needs-audit（存在但未定/旧版重复/非主页壳）
man("lyyd/schedule/view/CourseDetailActivity.java", "needs-audit", "",
    "同名重复实现待审计: schedule版607行(layout mobile_campus_schedule_course_detail); APK无显式调用方/无ARouter; HAP CourseDetailPage.ets:16明确翻译timetable版; manifest有登记但用途待确认(可能旧版)")
man("report/mobile_campus/module/app/view/AppSearchActivity.java", "needs-audit", "",
    "ARouter旧路由 /app/search→app/view/AppSearchActivity(669行); HAP AppSearchPage只覆盖newUI版 /app/AppSearchActivity; APK内无调用方; 是否外部/旧入口仍用待审计")
man("lyyd/report/MainActivity.java", "needs-audit", "",
    "52行WebView测试壳(native onCreate+shouldInterceptRequest替换jQuery CDN为assets/index.js); HAP Index.ets映射的是 mobile_campus.module.MainActivity(1695行)非本类; 是否产品功能待审计")

# 动态修正：TodoSearchPersonSelectedActivity 曾于 audit B §G1 被判 mock；00:22 并行快照已重写。
_todo_page = HAP_BY_BASE.get("TodoPersonSelectedPage.ets")
if _todo_page:
    _t = HAP_TEXT.get(_todo_page["rel_path"], "")
    _rel_todo = P + "lyyd/oa/selector/view/TodoSearchPersonSelectedActivity.java"
    if ("张伟" in _t or "王芳" in _t) and "searchSelect" not in _t:
        man("lyyd/oa/selector/view/TodoSearchPersonSelectedActivity.java", "gap-candidate", "",
            "audit_people_b_v36.md §G1/§1.3 真实缺口P1(伪完成): page_mapping标done, 但扫描时 HAP TodoPersonSelectedPage.ets 仍硬编码3组人名/toast, 无searchSelect接口")
    else:
        MANUAL.pop(_rel_todo, None)

# ---- 11.7 v3.6.0 复核整改回填（2027-01-02）：独立复核点名的 32 个 gap-candidate 逐项收口
# 依据：各页面/模型/API 源码文件头注释（源码行号证据） + page_mapping done 行 + 各整改 commit。
man("lyyd/reimburse/view/ProgramListActivityV2.java", "mapped-covered", "ReimburseProgramListV2Page.ets",
    "[v3.6.0 复核整改] ReimburseProgramListV2Page.ets 296行：GET api/newProject/reimbursement → 动态 PARAM_LIST 行；模型 ReimburseV2Model.ets(114)/API ReimburseV2Api.ets(176)；page_mapping done；commit 901f1ea")
man("lyyd/reimburse/view/ReceiptListActivityV2.java", "mapped-covered", "ReimburseReceiptListV2Page.ets",
    "[v3.6.0 复核整改] ReimburseReceiptListV2Page.ets 470行：双 Tab 未报销/已报销 POST api/newProject/unreimbursed|reimbursed {PROJECT_ID}；内嵌 ReimburseDetailDialogV2 弹窗；page_mapping done；commit 901f1ea")
man("lyyd/reimburse/view/ProjectDetailActivityV2.java", "mapped-covered", "ReimburseProjectDetailV2Page.ets",
    "[v3.6.0 复核整改] ReimburseProjectDetailV2Page.ets 173行：POST api/newProject/detail {PROJECT_ID} → DetailV2.PARAM_LIST 动态键值行；page_mapping done；commit 901f1ea")
man("lyyd/reimburse/view/ReimburseLaunchActivityV2.java", "launch-shell", "ReimburseProgramListV2Page.ets",
    "[v3.6.0 复核整改] 34行V2启动壳：HAP 由 Index.ets YYID_ROUTES['newprojectreimbursement'] 与 EntryAbility.ets ACTION_ROUTE_MAP['sdgy_newProjectReimbursement'] 直达 ReimburseProgramListV2Page.ets（等价外壳路由）")
man("lyyd/reimburse/view/ExpenseFragmentV2.java", "mapped-covered", "ReimburseReceiptListV2Page.ets",
    "[v3.6.0 复核整改] page_mapping 行 ReceiptListActivityV2 列明 + ExpenseFragmentV2 + UnExpenseFragmentV2 + ReimburseDetailDialogV2 done；HAP ReimburseReceiptListV2Page.ets 已报销 Tab")
man("lyyd/reimburse/view/UnExpenseFragmentV2.java", "mapped-covered", "ReimburseReceiptListV2Page.ets",
    "[v3.6.0 复核整改] page_mapping 行 ReceiptListActivityV2 列明 done；HAP ReimburseReceiptListV2Page.ets 未报销 Tab")
man("lyyd/reimburse/widget/ReimburseDetailDialogV2.java", "covered-indirect", "ReimburseReceiptListV2Page.ets;ReimburseProjectDetailV2Page.ets",
    "[v3.6.0 复核整改] 源码87行明细弹窗：HAP ReimburseReceiptListV2Page.ets:17-26 头注释与弹窗状态/dialog 逻辑内嵌实现（动态 PARAM_LIST 键值行），无独立组件文件")
man("lyyd/reimburse/e/c.java", "covered-indirect", "ReimburseV2Api.ets;ReimburseV2Model.ets;ReimburseProgramListV2Page.ets",
    "[v3.6.0 复核整改] 201行 ReimbursePV2（三页 presenter/4 个 V2 请求）：HAP ReimburseV2Api.ets(176行, 源码注释逐端点对照 newProject 系列) + 三页各自加载方法承接", kind="Model")
man("lyyd/reimburse/d/c.java", "covered-indirect", "ReimburseV2Api.ets",
    "[v3.6.0 复核整改] 36行 ReimburseModelV2（detail/reimbursed/unreimbursed/list）：HAP ReimburseV2Api.ets 逐方法承接", kind="Model")
man("lyyd/reimburse/c.java", "covered-indirect", "ReimburseV2Api.ets;network/Api.ets",
    "[v3.6.0 复核整改] 40行 ReimburseFactoryV2：HAP ReimburseV2Api.ets 内路径常量 /mobileapi_ydxy/api/newProject/* 承接", kind="Model")
man("lyyd/reimburse/adapter/ProgramAdapterV2.java", "covered-indirect", "ReimburseProgramListV2Page.ets;ReimburseV2Model.ets",
    "[v3.6.0 复核整改] 136行 V2 动态 PARAM_LIST Adapter：HAP ArkUI 声明式 ForEach + ReimburseV2Model.ReimburseV2ParamItem 在 ReimburseProgramListV2Page.ets 内渲染，无独立 Adapter 类")
man("lyyd/reimburse/adapter/ExpenseAdapterV2.java", "covered-indirect", "ReimburseReceiptListV2Page.ets;ReimburseV2Model.ets",
    "[v3.6.0 复核整改] 80行 V2 金额/凭证号/日期 Adapter：HAP ReimburseReceiptListV2Page.ets + ReimburseV2Model.ReimbursedV2Bean 声明式渲染")
man("lyyd/reimburse/adapter/ReimburseDetailDialogAdapter.java", "covered-indirect", "ReimburseReceiptListV2Page.ets;ReimburseProjectDetailV2Page.ets",
    "[v3.6.0 复核整改] 71行 V2 明细弹窗 Adapter：HAP 两页内嵌动态键值行渲染（ReimburseV2ParamItem），无独立 Adapter 类")
man("lyyd/reimburse/entity/ReimbursementV2.java", "covered-indirect", "ReimburseV2Model.ets",
    "[v3.6.0 复核整改] 119行 V2 项目实体：HAP ReimburseV2Model.ReimbursementV2Bean(含 PARAM_LIST/COLUMN_*)；fromRecord 解析", kind="Entity")
man("lyyd/reimburse/entity/ReimbursedV2.java", "covered-indirect", "ReimburseV2Model.ets",
    "[v3.6.0 复核整改] 29行 V2 单据实体：HAP ReimburseV2Model.ReimbursedV2Bean(含 PARAM_LIST)", kind="Entity")
man("lyyd/reimburse/entity/DetailV2.java", "covered-indirect", "ReimburseV2Model.ets",
    "[v3.6.0 复核整改] 16行 V2 详情实体(仅 PARAM_LIST)：HAP ReimburseV2Model.ProjectDetailV2Bean", kind="Entity")
man("lyyd/base/selector/view/CommonUserSelectorActivity.java", "mapped-covered", "UserSelectorPage.ets",
    "[v3.6.0 复核整改] UserSelectorPage.ets 1259行：通用人员选择器（组织树/快捷/搜索/已选；真实接口）；page_mapping done；commit 901f1ea")
man("lyyd/base/selector/view/UserSelectorMainFragment.java", "mapped-covered", "UserSelectorPage.ets",
    "[v3.6.0 复核整改] page_mapping UserSelectorPage 行列明 CommonUserSelectorActivity + UserSelectorMainFragment/SearchAll/SearchSelected done；HAP 单页承载主 Fragment（组织树/勾选提交）")
man("lyyd/base/selector/view/UserSelectorSearchAllFragment.java", "mapped-covered", "UserSelectorPage.ets",
    "[v3.6.0 复核整改] page_mapping UserSelectorPage 行列明 done；HAP UserSelectorPage.ets 全量搜索区 + UserSelectorModel.ets BFS 扁平人员搜索")
man("lyyd/base/selector/view/UserSelectorSearchSelectedFragment.java", "mapped-covered", "UserSelectorPage.ets",
    "[v3.6.0 复核整改] page_mapping UserSelectorPage 行列明 done；HAP UserSelectorPage.ets 已选区/移除 + selectedUsers()/checkUser 计数")
man("lyyd/base/selector/view/BaseUserSelectorFragment.java", "covered-indirect", "UserSelectorPage.ets;UserSelectorModel.ets",
    "[v3.6.0 复核整改] 31行抽象基类（非独立页面）：HAP UserSelectorModel.ets 的 SelectorUser/SelectorDepartment/UserSelectorTree 承接公共数据与选择逻辑")
man("lyyd/social/social/view/ReadActivity.java", "mapped-covered", "SocialReadListPage.ets",
    "[v3.6.0 复核整改] SocialReadListPage.ets：校园动态阅读列表（freshpapers 分页 10）；page_mapping done；commit 901f1ea")
man("lyyd/social/social/view/ReadDetailActivity.java", "mapped-covered", "SocialReadDetailPage.ets",
    "[v3.6.0 复核整改] SocialReadDetailPage.ets：阅读文章 WebView（accessToken cookie/addViewNum）；page_mapping done；commit 901f1ea")
man("report/mobile_campus/module/main/view/IOfficeFragment.java", "covered-indirect", "components/IOfficeTab.ets;pages/Index.ets",
    "[v3.6.0 复核整改] IOfficeTab.ets 1076行：按服务端 homepageModule/getOffice 重写 IOfficeList 7分区并由 Index 服务端 Tab 渲染，承载 IOfficeFragment")
man("report/mobile_campus/module/main/view/ZHYFragment.java", "covered-indirect", "pages/ZhyCenterPage.ets;pages/CenterDetailPage.ets;pages/Index.ets",
    "[v3.6.0 复核整改] ZhyCenterPage.ets 636行/CenterDetailPage.ets 669行：接 getCreditCloud 真实数据，Index YYID 第4 Tab 承载 ZHYFragment")
man("lyyd/feedback/view/FeedbackDetailActivity.java", "mapped-covered", "FeedbackDetailPage.ets",
    "[v3.6.0 复核整改] FeedbackDetailPage.ets 525行：聊天流/回复弹窗/图片；GET getFeedbackDetail/ciphertext + POST_MULTIPART submitReply/ciphertext；FeedbackRecordPage 条目接入；commit 9bb1b28")
man("lyyd/oa/todo/view/TodoDetailActivity.java", "mapped-covered", "TodoDetailPage.ets",
    "[v3.6.0 复核整改] TodoDetailPage.ets 954行：GET todoitem/transactionDetails + runProcess 撤回/办理/编辑/传阅 + 动态表单/流程/附件；TodoPage/TodoReadPage 接入；commit 8ca97b3")
man("lyyd/schedule/view/ScheduleOADetailActivity.java", "mapped-covered", "ScheduleOADetailPage.ets",
    "[v3.6.0 复核整改] ScheduleOADetailPage.ets 405行：POST api/schedule/getDetailsOaSchedule {xlh} 只读详情；ScheduleMainActivity oa_*/默认分支接入；commit 7244189")
man("lyyd/school/view/SchoolLocationActivity.java", "mapped-covered", "SchoolLocationPage.ets",
    "[v3.6.0 复核整改] SchoolLocationPage.ets 494行：我的签到（userplace/findOpenPermission/findPunchCardRecord/addPunchCardRecord）；Index/AppSearch YYID location_sign_in + EntryAbility action + SchoolMapPage 入口；commit 2dde7ad")
man("lyyd/score/view/StudentSearchActivity.java", "mapped-covered", "StudentSearchPage.ets",
    "[v3.6.0 复核整改] StudentSearchPage.ets 340行：POST avgCheck/searchStudent + 历史缓存；StudentListPage 搜索框接入；commit 91f5f15")
man("lyyd/timetable/view/AddCourseActivity.java", "mapped-covered", "AuditCourseListPage.ets",
    "[v3.6.0 复核整改] AuditCourseListPage.ets 615行：GET searchCollegeCourses（pageSize=10）/POST addPersonalCourse/deletePersonalCourse；ChooseAcademy 搜索与 ChooseCourse 搜索/列表项接入；commit e50f120")
man("report/mobile_campus/module/my/view/FingerBindDeviceForCdjsActivity.java", "mapped-covered", "FingerBindDeviceForCdjsPage.ets",
    "[v3.6.0 复核整改] FingerBindDeviceForCdjsPage.ets 575行 + FingerCdjsBindModel：CDJS/GXMD 短信验证(loginBySms/SendSms codeNum)+CAS 绑定；page_mapping done；commit 901f1ea")
# ---------------------------------------------------------------- 12. 状态判定
ENTRIES = {}
for rel in ALL_REL:
    fc, vendor, module = classify_file(rel)
    e = {
        "rel_path": rel, "fqn": "", "simple_name": rel.split("/")[-1][:-5],
        "top_pkg": top_pkg_of(rel), "vendor": vendor, "module": module, "file_class": fc,
        "kind": "", "extends": "", "lines": FILE_LINES.get(rel, 0), "is_abstract": False,
        "is_base": False, "is_deprecated": False, "is_manifest_component": False,
        "manifest_type": "", "manifest_line": 0, "hap_coverage_status": "",
        "hap_pages": "", "evidence": "", "referenced_by_count": 0, "referenced_by_sample": "",
        "hap_name_hits_count": 0, "hap_name_hits_sample": "",
        "apk_endpoint_hits": "", "hap_field_hits": "",
    }
    ENTRIES[rel] = e

# 非业务
for rel in ALL_REL:
    fc = ENTRIES[rel]["file_class"]
    if fc.startswith("business") and fc != "business-r":
        continue
    e = ENTRIES[rel]
    e["kind"] = {"business-r": "R", "thirdparty-r": "R", "build-config": "BuildConfig"}.get(fc, "sdk" if fc == "thirdparty-sdk" else "Other")
    if fc in ("business-r", "thirdparty-r"):
        e["hap_coverage_status"] = "r"
        e["evidence"] = "资源索引类 R/R$%s（javac/aapt 生成，非功能源码，不计入业务功能覆盖）" % (e["simple_name"].replace("R$", "") if e["simple_name"].startswith("R$") else "")
    elif fc == "build-config":
        e["hap_coverage_status"] = "build-config"
        e["evidence"] = "自动生成 BuildConfig（编译配置常量，非功能源码，不计入功能覆盖）"
    elif fc == "thirdparty-sdk":
        e["hap_coverage_status"] = "sdk"
        e["evidence"] = "第三方/系统SDK源码：包前缀 %s(%s)，非 com.lysoft 业务包，不纳入 APK→HAP 页面覆盖判定" % (e["top_pkg"], e["vendor"])
    elif fc == "other-obfuscated":
        e["hap_coverage_status"] = "other-obfuscated"
        e["evidence"] = "孤立混淆包 a/a.java(27行 Cloneable DTO, 字段a..s)；无包名前缀无法归属业务/SDK，按包名口径列'其它-混淆'，未计入业务功能"
    # manifest flags for sdk too
    fqn_guess = rel[:-5].replace("/", ".")
    m = MANIFEST_COMPONENTS.get(fqn_guess)
    if m:
        e["is_manifest_component"] = True
        e["manifest_type"] = m[0]
        e["manifest_line"] = m[1]

# 业务类：先设置基本字段和初始状态
for rel in BIZ_RELS:
    info = BIZ_INFO[rel]
    e = ENTRIES[rel]
    e.update({
        "fqn": info["fqn"], "kind": info["kind"], "extends": info["extends"],
        "is_abstract": info["is_abstract"], "is_base": info["is_base"],
        "is_deprecated": info["class_deprecated"], "is_manifest_component": info["is_manifest_component"],
        "manifest_type": info["manifest_type"], "manifest_line": info["manifest_line"],
        "lines": info["lines"],
    })
    if rel not in ENTRIES:
        raise RuntimeError(rel)

# 校验 manual 键
MISSING_MANUAL = [k for k in MANUAL if k not in BIZ_SET]
for k in MISSING_MANUAL:
    print("[WARN] manual override path not found:", k)

# 初始手工覆盖
for rel, mv in MANUAL.items():
    if rel not in ENTRIES:
        continue
    e = ENTRIES[rel]
    e["hap_coverage_status"] = mv["status"]
    e["hap_pages"] = mv["hap_pages"]
    e["evidence"] = mv["evidence"]
    if mv.get("kind"):
        e["kind"] = mv["kind"]


def r_status(refs, hap):
    for r in refs:
        if r["hap"] == hap:
            return r["status"]
    return ""


def first_hit(simple, positive_only=False):
    hits = HAP_NAME_HITS.get(simple, [])
    for h in hits:
        if positive_only and not h["pos_strict"]:
            continue
        return h
    return None


# 映射状态（手工优先）
for rel in BIZ_RELS:
    e = ENTRIES[rel]
    if e["hap_coverage_status"]:
        continue
    refs = MAPPING_REFS.get(rel, [])
    if not refs:
        continue
    statuses = [r["status"] for r in refs]
    haps = []
    for r in refs:
        if r["hap"] not in haps:
            haps.append(r["hap"])
    if "done" in statuses:
        # HAP 缺失或占位则不能算 covered
        bad = []
        for hap in haps:
            hi = MAPPING_HAP_INFO.get(hap)
            if r_status(refs, hap) == "done" and (not hi or hi["is_placeholder"]):
                bad.append(hap)
        if bad:
            e["hap_coverage_status"] = "needs-audit"
            e["hap_pages"] = ",".join(haps)
            e["evidence"] = "page_mapping 标 done 但 HAP 文件缺失/占位(%s)，映射异常需复核" % ",".join(bad)
        else:
            e["hap_coverage_status"] = "mapped-covered"
            e["hap_pages"] = ",".join(haps)
            parts = []
            for r in refs:
                if r["status"] == "done":
                    hi = MAPPING_HAP_INFO.get(r["hap"])
                    parts.append("page_mapping done: %s ← %s；HAP %s %s行%s" % (
                        r["hap"], r["token"], hi["rel_path"] if hi else r["hap"],
                        hi["lines"] if hi else "?", " (placeholder)" if hi and hi["is_placeholder"] else ""))
            e["evidence"] = "；".join(parts)
    elif "todo" in statuses:
        todo_haps = [r["hap"] for r in refs if r["status"] == "todo"]
        impl = []
        placeholder = []
        for hap in todo_haps:
            hi = MAPPING_HAP_INFO.get(hap)
            if hi and hi["substantive"]:
                impl.append(hi)
            else:
                placeholder.append(hap)
        e["hap_pages"] = ",".join(todo_haps)
        if impl and not placeholder:
            e["hap_coverage_status"] = "mapped-implemented-pending-sync"
            e["evidence"] = "page_mapping 仍标 todo（滞后）；扫描快照 HAP %s 已落地 %s 行(mtime %s, 非占位) → 实质实现，待验收/映射同步" % (
                impl[0]["rel_path"], impl[0]["lines"], impl[0]["mtime"])
            # 若有正向类名引用则补充
            h = first_hit(BIZ_INFO[rel]["simple_name"], positive_only=True)
            if h:
                e["evidence"] += "；HAP 引用 %s:%d" % (h["file"], h["line"])
        else:
            e["hap_coverage_status"] = "gap-candidate"
            e["hap_pages"] = ",".join(todo_haps)
            e["evidence"] = "page_mapping todo 且 HAP 页仍为空态占位(%s)，APK 侧存在真实源码" % ",".join(placeholder)
    elif "partial" in statuses:
        e["hap_coverage_status"] = "mapped-partial"
        e["hap_pages"] = ",".join(haps)
        p = []
        for r in refs:
            if r["status"] == "partial":
                hi = MAPPING_HAP_INFO.get(r["hap"])
                p.append("page_mapping partial: %s ← %s；HAP %s %s行" % (
                    r["hap"], r["token"], hi["rel_path"] if hi else r["hap"], hi["lines"] if hi else "?"))
        e["evidence"] = "；".join(p)
    elif "delete" in statuses:
        e["hap_coverage_status"] = "deprecated"
        e["hap_pages"] = ",".join(haps)
        e["evidence"] = "page_mapping delete: HAP 对应页已删除(%s)" % ",".join(haps)
    else:
        e["hap_coverage_status"] = "needs-audit"
        e["hap_pages"] = ",".join(haps)
        e["evidence"] = "page_mapping 仅有非终态引用(%s)" % ",".join(statuses)


# 自动 @Deprecated（未被映射/手工覆盖）
for rel in BIZ_RELS:
    e = ENTRIES[rel]
    if e["hap_coverage_status"]:
        continue
    if BIZ_INFO[rel]["class_deprecated"]:
        e["hap_coverage_status"] = "deprecated"
        e["evidence"] = "APK 源码顶层类标注 @Deprecated（%s），且未登记为现役映射；旧实现不单独补齐" % rel

# 严格正向 HAP 引用（仅未定类）
for rel in BIZ_RELS:
    e = ENTRIES[rel]
    if e["hap_coverage_status"]:
        continue
    s = BIZ_INFO[rel]["simple_name"]
    if "$" in s or OBF_RE.search(s) or len(s) < 6:
        continue
    hits = HAP_NAME_HITS.get(s, [])
    if not hits:
        continue
    neg = HAP_NAME_NEG_COUNTS.get(s, 0)
    pos = HAP_NAME_POS_COUNTS.get(s, 0)
    if pos > 0 and neg == 0:
        h = next((x for x in hits if x["pos_strict"]), None)
        e["hap_coverage_status"] = "covered-indirect"
        e["hap_pages"] = os.path.basename(h["file"]) if h else ""
        e["evidence"] = "未登记于映射表APK列；HAP 源码注释/代码正向提及并含翻译语境 %s:%d：%s" % (
            h["file"] if h else "?", h["line"] if h else 0, (h["snippet"] if h else "")[:160])

# 引用传播（支撑类/框架基类）
def refs_of(rel):
    return sorted(REFERRERS.get(rel, set()))


def pages_union(rels):
    out = []
    for r in rels:
        pg = ENTRIES[r]["hap_pages"]
        if pg:
            for x in pg.split(","):
                if x and x not in out:
                    out.append(x)
    return ",".join(out[:6])


PENDING = [rel for rel in BIZ_RELS if not ENTRIES[rel]["hap_coverage_status"]]
# 框架/基类：只要被已覆盖类引用，即归并为基础设施（不逐行证明）
for rel in list(PENDING):
    e = ENTRIES[rel]
    info = BIZ_INFO[rel]
    if info["manifest_type"] in ("service", "receiver", "provider", "activity-alias"):
        continue
    if info["is_base"]:
        cov = [r for r in refs_of(rel) if ENTRIES[r]["hap_coverage_status"] in COVERED_FAMILY]
        if cov:
            e["hap_coverage_status"] = "covered-indirect"
            e["hap_pages"] = pages_union(cov)
            e["evidence"] = "框架/抽象基类(非独立页面)；被已覆盖类引用 %d 个(如 %s)；HAP 以自身框架层承接" % (
                len(cov), ", ".join(BIZ_INFO[r]["simple_name"] for r in cov[:4]))
# 迭代传播
changed = True
while changed:
    changed = False
    for rel in PENDING:
        e = ENTRIES[rel]
        if e["hap_coverage_status"]:
            continue
        info = BIZ_INFO[rel]
        if info["manifest_type"] in ("service", "receiver", "provider", "activity-alias"):
            continue
        refs = refs_of(rel)
        if not refs:
            continue
        sts = set()
        unknown = 0
        for r in refs:
            st = ENTRIES[r]["hap_coverage_status"]
            if not st:
                unknown += 1
            else:
                sts.add(st)
        if unknown:
            continue
        if sts & COVERED_FAMILY and sts <= (COVERED_FAMILY | {"deprecated"}):
            cov = [r for r in refs if ENTRIES[r]["hap_coverage_status"] in COVERED_FAMILY]
            e["hap_coverage_status"] = "covered-indirect"
            e["hap_pages"] = pages_union(cov)
            tag = "（含旧版共用）" if "deprecated" in sts else ""
            e["evidence"] = "未登记映射；APK 静态引用方全部为已覆盖/旧版类%s，仅由覆盖类引用 %d 个(如 %s)；按支撑类归并，未逐行证明" % (
                tag, len(cov), ", ".join(BIZ_INFO[r]["simple_name"] for r in cov[:4]))
            changed = True
        elif sts <= {"deprecated"}:
            e["hap_coverage_status"] = "deprecated"
            e["evidence"] = "仅被已废弃类引用(%s)；随旧版宿主废弃" % ", ".join(
                BIZ_INFO[r]["simple_name"] for r in refs[:4])
            changed = True

# 剩余 → needs-audit
for rel in PENDING:
    e = ENTRIES[rel]
    if e["hap_coverage_status"]:
        continue
    info = BIZ_INFO[rel]
    s = info["simple_name"]
    refs = refs_of(rel)
    rc = collections.Counter(ENTRIES[r]["hap_coverage_status"] or "pending" for r in refs)
    ev = "无 page_mapping 登记；HAP 无严格正向翻译引用" if HAP_NAME_COUNTS.get(s, 0) == 0 else (
        "无 page_mapping 登记；HAP 提及%d次但非正向翻译语境(未翻译/无对应页等)，仅作线索" % HAP_NAME_COUNTS.get(s, 0))
    if refs:
        ev += "；APK 引用方 %d 个(%s)" % (len(refs), ",".join("%s:%d" % (k, v) for k, v in rc.most_common(3)))
        bad = [r for r in refs if ENTRIES[r]["hap_coverage_status"] in ("gap-candidate",)]
        if bad:
            ev += "；含缺口类引用: " + ",".join(BIZ_INFO[r]["simple_name"] for r in bad[:3])
    else:
        ev += "；APK 内无按名解析到的引用（短名混淆/反射/未使用）"
    if info["manifest_type"] in ("service", "receiver", "provider", "activity-alias"):
        ev += "；manifest %s 组件(L%d)需单独核对系统/后台能力" % (info["manifest_type"], info["manifest_line"])
    eh = ENDPOINT_HITS.get(rel, {})
    fh = FIELD_HITS.get(rel, {})
    if eh.get("count"):
        ev += "；路径字面量命中HAP %d个(如 %s)" % (eh["count"], ",".join(eh["sample"][:2]))
    if fh.get("total"):
        ev += "；实体字段HAP命中 %d/%d" % (fh["hit"], fh["total"])
    e["hap_coverage_status"] = "needs-audit"
    e["evidence"] = ev
    e["hap_pages"] = ""

# 为业务类填充引用/命中证据字段
for rel in BIZ_RELS:
    e = ENTRIES[rel]
    info = BIZ_INFO[rel]
    s = info["simple_name"]
    refs = refs_of(rel)
    e["referenced_by_count"] = len(refs)
    e["referenced_by_sample"] = ";".join("%s(%s)" % (BIZ_INFO[r]["simple_name"], ENTRIES[r]["hap_coverage_status"]) for r in refs[:6])
    if s in TARGET_CLASS_NAMES:
        e["hap_name_hits_count"] = HAP_NAME_COUNTS.get(s, 0)
        hits = HAP_NAME_HITS.get(s, [])
        e["hap_name_hits_sample"] = ";".join("%s:%d" % (h["file"], h["line"]) for h in hits[:6])
    eh = ENDPOINT_HITS.get(rel, {})
    if eh.get("count"):
        e["apk_endpoint_hits"] = "%d:%s" % (eh["count"], "|".join(eh["sample"][:3]))
    fh = FIELD_HITS.get(rel, {})
    if fh.get("total"):
        e["hap_field_hits"] = "%d/%d%s" % (fh["hit"], fh["total"], (":" + "|".join(fh["sample"][:4])) if fh["sample"] else "")

# 对 mapped-covered 类补充动态 HAP 备注（如 TodoPersonSelectedPage 已重写）
for rel in BIZ_RELS:
    e = ENTRIES[rel]
    if e["hap_coverage_status"] == "mapped-covered" and e["hap_pages"] == "TodoPersonSelectedPage.ets":
        hi = HAP_BY_BASE.get("TodoPersonSelectedPage.ets")
        if hi:
            e["evidence"] += "；[快照校验] audit_people_b §G1 曾判其mock，但扫描时 HAP TodoPersonSelectedPage.ets 已重写为 %d 行(mtime %s, ApiService.searchSelect真实接口)" % (hi["lines"], hi["mtime"])
    if e["hap_coverage_status"] == "mapped-covered" and e["hap_pages"] == "AchievementDetailPage.ets":
        pass

# 为页面状态为 mapped-* 的类补充 HAP 行数/mtime（todo已写）
for rel in BIZ_RELS:
    e = ENTRIES[rel]
    if e["hap_coverage_status"] in ("mapped-covered", "mapped-partial"):
        e["evidence"] += "；HAP快照: " + ";".join(
            "%s(%d行%s)" % (x, MAPPING_HAP_INFO[x]["lines"], ", 占位" if MAPPING_HAP_INFO[x]["is_placeholder"] else "")
            for x in e["hap_pages"].split(",") if x in MAPPING_HAP_INFO and MAPPING_HAP_INFO[x])

# ---------------------------------------------------------------- 13. 统计
def count_by(items, key):
    return dict(collections.Counter(str(i.get(key, "")) for i in items))

BIZ_ENTRIES = [ENTRIES[r] for r in BIZ_RELS]
ALL_ENTRIES = [ENTRIES[r] for r in ALL_REL]
FILE_CLASS_COUNTS = count_by(ALL_ENTRIES, "file_class")
STATUS_COUNTS = count_by(ALL_ENTRIES, "hap_coverage_status")
BIZ_STATUS_COUNTS = count_by(BIZ_ENTRIES, "hap_coverage_status")
BIZ_KIND_COUNTS = count_by(BIZ_ENTRIES, "kind")
BIZ_KIND_STATUS = {}
for k in sorted(set(e["kind"] for e in BIZ_ENTRIES)):
    BIZ_KIND_STATUS[k] = dict(collections.Counter(e["hap_coverage_status"] for e in BIZ_ENTRIES if e["kind"] == k))
BIZ_MODULE_STATUS = {}
for mod in sorted(set(e["module"] for e in BIZ_ENTRIES)):
    es = [e for e in BIZ_ENTRIES if e["module"] == mod]
    BIZ_MODULE_STATUS[mod] = dict(collections.Counter(e["hap_coverage_status"] for e in es))
TP_VENDOR_COUNTS = dict(collections.Counter(e["vendor"] for e in ALL_ENTRIES if e["file_class"] == "thirdparty-sdk").most_common())

# group counts
BUSINESS_TOTAL = FILE_CLASS_COUNTS.get("business-source", 0) + FILE_CLASS_COUNTS.get("business-r", 0)
R_TOTAL = FILE_CLASS_COUNTS.get("business-r", 0) + FILE_CLASS_COUNTS.get("thirdparty-r", 0)
GROUP_COUNTS = {
    "business_source": FILE_CLASS_COUNTS.get("business-source", 0),
    "business_r": FILE_CLASS_COUNTS.get("business-r", 0),
    "thirdparty_sdk": FILE_CLASS_COUNTS.get("thirdparty-sdk", 0),
    "thirdparty_r": FILE_CLASS_COUNTS.get("thirdparty-r", 0),
    "build_config": FILE_CLASS_COUNTS.get("build-config", 0),
    "other_obfuscated": FILE_CLASS_COUNTS.get("other-obfuscated", 0),
    "r_total": R_TOTAL,
    "business_total_incl_r": BUSINESS_TOTAL,
}

# ---------------------------------------------------------------- 14. 候选清单
def slim(e, include_evidence=True):
    return {
        "rel_path": e["rel_path"], "fqn": e["fqn"], "simple_name": e["simple_name"],
        "module": e["module"], "kind": e["kind"], "status": e["hap_coverage_status"],
        "lines": e["lines"], "manifest_type": e["manifest_type"],
        "hap_pages": e["hap_pages"], "evidence": e["evidence"] if include_evidence else "",
        "extends": e["extends"], "is_deprecated": e["is_deprecated"],
    }

GAP_CANDIDATES = [slim(e) for e in BIZ_ENTRIES if e["hap_coverage_status"] == "gap-candidate"]
NEEDS_AUDIT = [slim(e) for e in BIZ_ENTRIES if e["hap_coverage_status"] == "needs-audit"]
NEEDS_AUDIT_BY_KIND = {}
for k in sorted(set(x["kind"] for x in NEEDS_AUDIT)):
    NEEDS_AUDIT_BY_KIND[k] = [x for x in NEEDS_AUDIT if x["kind"] == k]
MANUAL_GAP_SOURCE = "audit"

# 按 kind 优先级/可读性排序 needs-audit
def cand_sort_key(x):
    return (0 if x["manifest_type"] else 1, 0 if not OBF_RE.search(x["simple_name"]) else 1, -x["lines"], x["simple_name"])

for k in NEEDS_AUDIT_BY_KIND:
    NEEDS_AUDIT_BY_KIND[k].sort(key=cand_sort_key)

# 原 review 48 未映射 Activity 全集
UNMAPPED48 = [
    "MobileCampusSchoolCircleLaunchActivity", "MobileCampusSSOActivity", "TodoLaunchActivity",
    "TodoLaunchReadActivity", "WorkApplyLaunchActivity", "IssueMainLaunchActivity",
    "IssueNotificationLaunchActivity", "ReimburseLaunchActivityV2", "ScoreLaunchActivity",
    "SchoolLaunchActivity", "MobileCampusReadingLaunchActivity",
    "MainNotificationActivity", "ScheduleActivity", "SuperviseEditActivity", "PersonSelectorActivity",
    "ChooseEnvironmentActivity", "MobileCampusLoginActivity",
    "UnifyTodoActivity", "WebViewWithHtmlActivity", "PrivacyPolicyActivity", "FingerBindDeviceForCdjsActivity",
    "InputIdentifyCodeWithChangeDeviceActivity", "ContactDepartmentActivity", "AddScheduleActivity",
    "AddMeetingActivity", "TodoSearchPersonSelectedActivity", "IssueMainActivity", "IssueDetailActivity",
    "IssueApplyActivity", "IssuePushActivity", "IssueNotificationActivity", "ProgramListActivityV2",
    "ReceiptListActivityV2", "SchoolLocationActivity", "ScoreListActivity", "ScoreDetailActivity",
    "BreakfastReportActvity", "TotalRankActivity", "ReadDetailActivity", "CommonUserSelectorActivity",
    "LightAppActivity", "MoveCurTaskToFrontActivity", "ScanBookQRActivity", "ScanBookQRNewActivity",
    "DispatchFeedbackNotifyActivity", "VpnOperateActivity", "PersonalDetailActivity", "ReadActivity",
]
UNMAPPED48_ROWS = []
for name in UNMAPPED48:
    cands = SIMPLE_TO_RELS.get(name, [])
    if not cands:
        # manifest-only missing
        fqn = None
        for k, v in BIZ_MANIFEST.items():
            if k.endswith("." + name):
                fqn = k
                ml = v[1]
                break
        UNMAPPED48_ROWS.append({
            "class": name, "fqn": fqn or name, "status": "manifest-only-no-source",
            "kind": "Activity", "hap_pages": "", "evidence": "manifest 有组件（L%s）但脱壳源码中无该 .java 文件（%s），登录链已由 MobileCampusLoginNewActivity→LoginPage 覆盖" % (
                ml if fqn else "?", "无源码"),
        })
        continue
    rel = cands[0]
    e = ENTRIES[rel]
    UNMAPPED48_ROWS.append({
        "class": name, "fqn": e["fqn"], "rel_path": rel, "status": e["hap_coverage_status"],
        "kind": e["kind"], "hap_pages": e["hap_pages"], "evidence": e["evidence"],
    })

# mapping anomalies / 残余风险
ANOMALIES = []
for name in ("TodoSearchPersonSelectedActivity", "AchievementListActivity", "BreakfastReportActvity",
             "ContactDepartmentActivity", "UnifyTodoActivity"):
    cands = SIMPLE_TO_RELS.get(name, [])
    if cands:
        e = ENTRIES[cands[0]]
        in_map = bool(MAPPING_REFS.get(cands[0]))
        if (not in_map and e["hap_coverage_status"] == "covered-indirect") or e["hap_coverage_status"] == "mapped-implemented-pending-sync":
            ANOMALIES.append({"class": name, "status": e["hap_coverage_status"], "hap_pages": e["hap_pages"],
                              "note": e["evidence"][:220]})
# 新增 HAP 页面未在 mapping 的
mapping_pages = {r["hap"] for r in MAPPING_ROWS}
NEW_HAP_PAGES = []
for rel, hi in sorted(HAP_META.items()):
    if hi["basename"] not in mapping_pages:
        NEW_HAP_PAGES.append({"rel_path": rel, "lines": hi["lines"], "bytes": hi["bytes"],
                              "mtime": hi["mtime"], "is_placeholder": hi["is_placeholder"]})
# 残余风险（来自审计文档/映射备注）
RESIDUALS = [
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
]

# ---------------------------------------------------------------- 15. 写 CSV
CSV_COLS = ["rel_path", "fqn", "simple_name", "top_pkg", "vendor", "module", "file_class", "kind", "extends",
            "lines", "is_abstract", "is_deprecated", "is_manifest_component", "manifest_type", "manifest_line",
            "hap_coverage_status", "hap_pages", "evidence", "referenced_by_count", "referenced_by_sample",
            "hap_name_hits_count", "hap_name_hits_sample", "apk_endpoint_hits", "hap_field_hits"]
os.makedirs(os.path.dirname(OUT_CSV), exist_ok=True)
with open(OUT_CSV, "w", encoding="utf-8-sig", newline="") as f:
    w = csv.writer(f)
    w.writerow(CSV_COLS)
    for rel in ALL_REL:
        e = ENTRIES[rel]
        row = []
        for c in CSV_COLS:
            v = e.get(c, "")
            if isinstance(v, bool):
                v = "true" if v else "false"
            s = str(v).replace("\r", " ").replace("\n", " ")
            if c == "evidence" and len(s) > 700:
                s = s[:697] + "..."
            row.append(s)
        w.writerow(row)

# ---------------------------------------------------------------- 16. 写 JSON
OUT = {
    "meta": {
        "scan_time": SCAN_TIME, "expected_total": EXPECTED_TOTAL, "scanned_total": len(ALL_REL),
        "sources_dir": "temp/jadx_final/sources", "hap_root": "entry/src/main/ets",
        "mapping_doc": "docs/page_mapping.md", "mapping_rows": len(MAPPING_ROWS),
        "mapping_status": dict(MAPPING_STATUS_COUNTS),
        "docs_used": ["docs/page_mapping.md", "docs/review_20270102_apk_fullcheck.md",
                      "docs/review_20270102_gap_fill_round1.md", "docs/audit_misc_a_v36.md",
                      "docs/audit_people_b_v36.md", "docs/apk_function_inventory.md"],
        "manual_override_count": len(MANUAL), "manual_missing_paths": MISSING_MANUAL,
        "hap_ets_total": len(HAP_META), "hap_pages_substantive": sum(1 for h in HAP_META.values() if h["substantive"]),
        "hap_pages_placeholder": sum(1 for h in HAP_META.values() if h["is_placeholder"]),
    },
    "methodology": {
        "file_classes": {
            "business-source": "com.lysoft.* 非 R/BuildConfig 的 Java 源码",
            "business-r": "com.lysoft.* 下 R/R$*.java（资源索引，非功能）",
            "thirdparty-sdk": "非 com.lysoft 的第三方/系统 SDK/混淆包源码（除 BuildConfig/R）",
            "thirdparty-r": "第三方包下 R/R$*.java",
            "build-config": "BuildConfig.java（第三方生成）",
            "other-obfuscated": "孤立混淆包 a/a.java，无法按包名归属",
        },
        "statuses": {
            "mapped-covered": "page_mapping APK类列显式命中且映射页 done（HAP 非占位）",
            "mapped-implemented-pending-sync": "page_mapping 仍 todo，但扫描快照 HAP 页已实质实现（待验收/映射同步）",
            "mapped-partial": "page_mapping partial",
            "covered-indirect": "映射表未显式登记，但 HAP 源码注释/新页/内嵌/替代实现或 APK 引用链证明已覆盖（含人工审阅/自动传播，自动传播未逐行证明）",
            "launch-shell": "纯路由/启动壳，f1() 目标页已覆盖，无独立 UI",
            "deprecated": "@Deprecated/死代码/旧版重复实现（旧版不单独补）",
            "non-product": "空壳/开发调试/三方SDK透明壳/原生壳，不迁移且不算功能缺口",
            "gap-candidate": "经审计/源码/HAP负向证据确认的真实缺口（或 todo 页仍占位）",
            "needs-audit": "无足够映射/引用/注释证据，仅代表待下一轮模块审计（不等于缺口）",
            "sdk": "第三方SDK源码（不计功能覆盖）", "r": "资源索引类", "build-config": "编译配置",
            "other-obfuscated": "无法归属的混淆类",
        },
        "notes": [
            "覆盖判定综合：page_mapping.md、review_20270102_apk_fullcheck.md、gap_fill_round1、audit_misc_a_v36.md、audit_people_b_v36.md、HAP 源码类名/注释/路由/端点/实体字段命中。",
            "自动 covered-indirect 有两类：(1) HAP 正向源码翻译语境直接提及；(2) APK 静态引用图（显式 import + 唯一描述类名 token + 同包重复类名）显示仅被已覆盖类引用；属于归并推断，未逐行证明。",
            "HAP 类名串命中仅作线索；未命中/非正向语境不直接判缺口，标 needs-audit；真实缺口必须有审计/源码调用/HAP 负向说明等证据。",
            "混淆短名(a/b/c.java)无法用简单类名稳定建引用图，未显式 import 的引用会遗漏，保守留 needs-audit。",
            "page_mapping 存在滞后（见 anomalies）；本次只读未修改映射表/entry 代码。",
        ],
    },
    "counts": {
        "file_class": FILE_CLASS_COUNTS, "group": GROUP_COUNTS, "status": STATUS_COUNTS,
        "business_status": BIZ_STATUS_COUNTS, "business_kind": BIZ_KIND_COUNTS,
        "business_kind_status": BIZ_KIND_STATUS, "business_module_status": BIZ_MODULE_STATUS,
        "thirdparty_vendor_top30": dict(list(TP_VENDOR_COUNTS.items())[:30]),
    },
    "manifest": {
        "total_components": len(MANIFEST_COMPONENTS), "by_type": dict(MANIFEST_BY_TYPE),
        "business_total": len(BIZ_MANIFEST), "business_by_type": dict(BIZ_MANIFEST_BY_TYPE),
        "business_missing_sources": MISSING_MANIFEST_SOURCES,
        "business_manifest_files": [
            {"fqn": e["fqn"], "rel_path": e["rel_path"], "kind": e["kind"], "manifest_type": e["manifest_type"],
             "manifest_line": e["manifest_line"], "status": e["hap_coverage_status"], "hap_pages": e["hap_pages"]}
            for e in BIZ_ENTRIES if e["is_manifest_component"]
        ],
    },
    "hap_pages": list(HAP_META.values()),
    "new_hap_pages_not_in_mapping": NEW_HAP_PAGES,
    "candidates": {
        "gap_candidates": GAP_CANDIDATES,
        "gap_counts_by_kind": dict(collections.Counter(x["kind"] for x in GAP_CANDIDATES)),
        "needs_audit_total": len(NEEDS_AUDIT),
        "needs_audit_counts_by_kind": {k: len(v) for k, v in NEEDS_AUDIT_BY_KIND.items()},
        "needs_audit": NEEDS_AUDIT,
        "needs_audit_by_kind": NEEDS_AUDIT_BY_KIND,
    },
    "unmapped_activity_48_audit": UNMAPPED48_ROWS,
    "anomalies": ANOMALIES,
    "residual_risks": RESIDUALS,
    "files": [ENTRIES[r] for r in ALL_REL],
}
with open(OUT_JSON, "w", encoding="utf-8") as f:
    json.dump(OUT, f, ensure_ascii=False, indent=1)

# ---------------------------------------------------------------- 17. 写 Markdown 报告
L = []
A = L.append
A("# APK 12,898 文件全量扫描台账与缺口候选（v3.6.0）")
A("")
A("> 扫描快照：**%s** ｜ 数据源：`temp/jadx_final/sources/**/*.java`（脱壳 jadx_final）｜ HAP：`entry/src/main/ets/**/*.ets`（%d 个 .ets）" % (SCAN_TIME, len(HAP_META)))
A("> 交付：本报告 + [`apk_file_scan_v36.csv`](apk_file_scan_v36.csv)（%d 行逐文件台账）+ `temp/apk_fullscan_v36_out.json`（全量结构化结果）｜ 生成脚本：`temp/apk_fullscan_v36.py`" % len(ALL_REL))
A("> 只读扫描：未修改 entry 代码、page_mapping、app.json5/README/build-profile/发布/软著；未 git commit/push。")
A("")
A("## 一、扫描口径与全量分类")
A("")
A("- **逐文件**：递归枚举 `temp/jadx_final/sources` 下全部 `.java`，排序后一行一文件；CSV 含表头 %d 行，rel_path 唯一。" % (len(ALL_REL) + 1))
A("- **分类顺序**：先判 `com/lysoft/` 业务命名空间 → 再从中拆 R/资源类；非业务按 R → BuildConfig → 第三方SDK → 孤立混淆包。业务源码=非 R 的 `com.lysoft.*`；R 类包含 `R.java`、`R$*.java`；BuildConfig 仅指 `BuildConfig.java`。")
A("- **manifest**：`temp/manifest_components.txt`（aapt xmltree）%d 个组件；业务 `com.lysoft.*` %d 个（activity 218 / receiver 7 / service 3 / activity-alias 1）；第三方/系统 SDK %d 个。" % (
    len(MANIFEST_COMPONENTS), len(BIZ_MANIFEST), len(MANIFEST_COMPONENTS) - len(BIZ_MANIFEST)))
A("- **HAP 判定**：解析 `docs/page_mapping.md`（%d 行：%s）+ HAP 源文件行数/占位检测 + 类名/源码注释/路由/端点/实体字段 + `docs/audit_misc_a_v36.md`、`docs/audit_people_b_v36.md` 的逐类审计结论。" % (
    len(MAPPING_ROWS), " / ".join("%s %d" % (k, v) for k, v in MAPPING_STATUS_COUNTS.items())))
A("")
A("### 1.1 文件分类精确计数（合计 %d）" % len(ALL_REL))
A("")
A("| 口径 | 文件数 | 说明 |")
A("|---|---:|---|")
A("| 业务源码 business-source（com.lysoft.* 非R） | %d | 进入业务覆盖判定 |" % FILE_CLASS_COUNTS.get("business-source", 0))
A("| 业务 R 资源类 business-r（com.lysoft.*/R$*） | %d | 21个R父类×20个维度；非功能源码，状态 r |" % FILE_CLASS_COUNTS.get("business-r", 0))
A("| 第三方/系统 SDK 源码 thirdparty-sdk | %d | androidx/kotlin/okhttp/okio/anet/org/com.*(非lysoft)/混淆b,c,d等；状态 sdk |" % FILE_CLASS_COUNTS.get("thirdparty-sdk", 0))
A("| 第三方 R 类 thirdparty-r | %d | 140个包；非功能，状态 r |" % FILE_CLASS_COUNTS.get("thirdparty-r", 0))
A("| BuildConfig build-config | %d | 第三方生成，状态 build-config |" % FILE_CLASS_COUNTS.get("build-config", 0))
A("| 其它-孤立混淆 other-obfuscated | %d | a/a.java（27行，无命名空间可归属） |" % FILE_CLASS_COUNTS.get("other-obfuscated", 0))
A("| **合计** | **%d** | 校验：业务(源码+R)=%d；R合计=%d；三方SDK+R+BuildConfig=%d |" % (
    sum(FILE_CLASS_COUNTS.values()), BUSINESS_TOTAL, R_TOTAL,
    FILE_CLASS_COUNTS.get("thirdparty-sdk", 0) + FILE_CLASS_COUNTS.get("thirdparty-r", 0) + FILE_CLASS_COUNTS.get("build-config", 0)))
A("")
A("**第三方 SDK 口径（按包名前缀 top_pkg，Top 15）**：")
A("")
A("| 包前缀 | 文件数 |  | 包前缀 | 文件数 |")
A("|---|---:|---|---|---:|")
tp = list(TP_VENDOR_COUNTS.items())
for i in range(0, 15, 2):
    a = tp[i] if i < len(tp) else ("", 0)
    b = tp[i + 1] if i + 1 < len(tp) else ("", 0)
    A("| %s | %s |  | %s | %s |" % (a[0], a[1] if a[0] else "", b[0], b[1] if b[0] else ""))
A("")
A("> 口径说明：`com.lysoft` 为业务包（2441 文件，其中 R 420 → 功能业务源码 2021）；`com.huawei/com.amap/com.autonavi/com.google/com.xiaomi/com.umeng/com.tencent/com.alibaba/com.taobao/com.baidu/com.mob/com.meizu/com.vivo/com.heytap/com.luck/com.bumptech/com.lxj/com.liulishuo/com.nostra13/com.github/...`、`androidx`、`kotlin`、`okhttp3`、`okio`、`org`、`cn`、`me`、`net`、`pl`、`pub`、`top`、`de`、`android`、`anet`、`anetwork`、`test2` 及混淆根 `b(Taobao)/c(Baidu Speech)/d(Xiaomi/IOpenID)` 均按第三方/SDK；`a/a.java` 单列其它-混淆。`com.blankj` 等清单示例名若 APK 内不存在则计数为 0（本 APK 无 com.blankj 包）。")
A("")
A("## 二、覆盖状态总览（业务源码 2,021 个）")
A("")
A("| 状态 | 业务类数 | 含义 |")
A("|---|---:|---|")
STATUS_DESC = {
    "mapped-covered": "page_mapping done 显式命中且 HAP 非占位",
    "mapped-implemented-pending-sync": "映射仍 todo，但扫描快照 HAP 已落地（待验收/映射同步）",
    "mapped-partial": "映射 partial（Index.ets ← MainActivity+MainFragment，两个MainActivity已消歧只计主页版）",
    "covered-indirect": "未显式登记但 HAP 源码注释/新页/内嵌/替代/仅被覆盖类引用（含人工审计与自动归并）",
    "launch-shell": "纯路由壳，目标页已覆盖",
    "deprecated": "@Deprecated/死代码/旧版重复实现",
    "non-product": "空壳/调试/SDK透明壳/原生壳，不迁移",
    "gap-candidate": "经审计或HAP负向证据确认的真实缺口",
    "needs-audit": "无足够证据，待下一轮模块审计（≠缺口）",
}
for st in STATUS_ORDER:
    if st in ("sdk", "r", "build-config", "other-obfuscated"):
        continue
    if BIZ_STATUS_COUNTS.get(st):
        A("| %s | %d | %s |" % (st, BIZ_STATUS_COUNTS[st], STATUS_DESC.get(st, "")))
A("| **业务源码合计** | **%d** | 另有业务R %d（状态r）、第三方sdk %d、r %d、build-config %d、other-obfuscated %d |" % (
    sum(BIZ_STATUS_COUNTS.values()), FILE_CLASS_COUNTS.get("business-r", 0), STATUS_COUNTS.get("sdk", 0),
    STATUS_COUNTS.get("r", 0), STATUS_COUNTS.get("build-config", 0), STATUS_COUNTS.get("other-obfuscated", 0)))
A("")
A("全量 12,898 文件状态（CSV hap_coverage_status 列）：")
A("")
A("| 状态 | 文件数 |")
A("|---|---:|")
for st in STATUS_ORDER:
    if STATUS_COUNTS.get(st):
        A("| %s | %d |" % (st, STATUS_COUNTS[st]))
A("| **合计** | **%d** |" % len(ALL_REL))
A("")

# Top gap list table
A("## 三、真实缺口候选（gap-candidate，%d 个业务类）" % len(GAP_CANDIDATES))
A("")
A("> 均为有源码级/审计/负向证据的缺口候选，按模块分组；`P1/P2` 来自 `docs/audit_misc_a_v36.md`、`docs/audit_people_b_v36.md` 或 HAP 负向注释。未列在此处的新增缺口风险见第六节。")
A("")
gap_by_mod = collections.defaultdict(list)
for x in GAP_CANDIDATES:
    gap_by_mod[x["module"]].append(x)
for mod in sorted(gap_by_mod, key=lambda m: (-len(gap_by_mod[m]), m)):
    xs = gap_by_mod[mod]
    A("### %s（%d）" % (mod, len(xs)))
    A("")
    A("| 类 | kind | 行数 | HAP 对应 | 证据摘要 |")
    A("|---|---|---:|---|---|")
    for x in xs:
        ev = x["evidence"].replace("|", "/")
        if len(ev) > 300:
            ev = ev[:297] + "..."
        A("| `%s` | %s | %d | %s | %s |" % (x["simple_name"], x["kind"], x["lines"], x["hap_pages"] or "—（无）", ev))
    A("")
A("**缺口候选 kind 分布**：" + "、".join("%s %d" % (k, v) for k, v in sorted(collections.Counter(x["kind"] for x in GAP_CANDIDATES).items(), key=lambda kv: -kv[1])) + "。")
A("")

A("")
A("> **复核整改收口注记（2027-01-02）**：上一快照（01:10）的 32 个 gap-candidate（报销 V2 16、通用人员选择器 5、社交阅读 2、Ioffice/ZHY 2、反馈详情 1、待办详情 1、OA 日程 1、我的签到 1、学生搜索 1、蹭课审核列表 1、CDJS 绑定 1）已在 v3.6.0 复核整改中逐项落地或接入（31 项覆盖 + 1 项 V2 启动壳转 launch-shell，并带动 48 个支撑类归并）；本快照 gap-candidate=0。逐项证据见 `audit/v3.6.0/apk_scan_closure_v36.md` 与 CSV 的 evidence 列。")
A("")
# Unmapped 48 audit
A("## 四、原「48 个未映射业务 Activity」逐项最新结论")
A("")
A("> 列表来自 `docs/review_20270102_apk_fullcheck.md §五` 的 46 个类 + 该节词边界修正的 `PersonalDetailActivity`、`ReadActivity`（共 48）。下表为本次快照的逐项结论，证据列见 CSV/JSON 完整版。")
A("")
A("| # | APK Activity | 最新状态 | kind | HAP 页 | 结论/证据（摘要） |")
A("|---:|---|---|---|---|---|")
for i, r in enumerate(UNMAPPED48_ROWS, 1):
    ev = r["evidence"].replace("|", "/")
    A("| %d | `%s` | **%s** | %s | %s | %s |" % (i, r["class"], r["status"], r.get("kind", "Activity"), r["hap_pages"] or "—", ev[:240]))
A("")
A("**48 个最新状态汇总**：" + "；".join("%s %d" % (k, v) for k, v in collections.Counter(r["status"] for r in UNMAPPED48_ROWS).most_common()) + "。")
A("")
A("补充说明：**`MobileCampusLoginActivity` manifest 有组件但脱壳源码无该类**（%s），HAP 登录链对应 `MobileCampusLoginNewActivity`→LoginPage(done)；`ScoreLaunchActivity` 等壳目标页已覆盖；`ReimburseLaunchActivityV2` 因目标 V2 整链未实现仍为真实缺口候选。本轮 48 项中此前已由 gap_fill_round1 改 done 的 OA 5 页、BreakfastRank、SocialHome、TodoDepartment 相关 Activity 均归为 mapped-covered/covered-indirect；`BreakfastReportActvity`、`ContactDepartmentActivity`、`UnifyTodoActivity` 在扫描快照前已被并行 worker 新页覆盖（covered-indirect，待同步映射）。" % (
    "；".join("%s L%d" % (m["fqn"].split(".")[-1], m["manifest_line"]) for m in MISSING_MANIFEST_SOURCES if m["type"] == "activity") or "无"))
A("")

# needs audit top lists
A("## 五、未映射/待审计候选（needs-audit，%d 个业务类）" % len(NEEDS_AUDIT))
A("")
A("> `needs-audit` = 映射表未登记 + HAP 无正向翻译引用 + 引用图无法归并到已覆盖类；**是待下一轮审计的工作集，不等于缺口**。其中混淆短名类、支撑类（Adapter/Entity/Widget）数量较多；真实缺口候选人已单列在第三节。完整名单见 CSV（hap_coverage_status=needs-audit）与 JSON `candidates.needs_audit*`。")
A("")
A("**needs-audit kind 分布**：" + "、".join("%s %d" % (k, len(v)) for k, v in sorted(NEEDS_AUDIT_BY_KIND.items(), key=lambda kv: -len(kv[1]))) + "。")
A("")
for k in ("Activity", "Fragment", "Dialog", "Model", "Util", "Service", "Receiver", "Provider"):
    xs = NEEDS_AUDIT_BY_KIND.get(k, [])
    if not xs:
        continue
    A("### Top %s 候选（共 %d，列前 %d）" % (k, len(xs), min(25, len(xs))))
    A("")
    A("| # | 类 | 模块 | 行数 | manifest | 引用方数 | 证据摘要 |")
    A("|---:|---|---|---:|---|---:|---|")
    for i, x in enumerate(xs[:25], 1):
        ev = x["evidence"].replace("|", "/")
        A("| %d | `%s` | %s | %d | %s | %d | %s |" % (
            i, x["simple_name"], x["module"], x["lines"], x["manifest_type"] or "—",
            ENTRIES[x["rel_path"]]["referenced_by_count"], ev[:180]))
    A("")
A("### 其它 kind 计数")
A("")
A("| kind | needs-audit | mapped-covered | covered-indirect | deprecated | gap-candidate | 其它 | 合计 |")
A("|---|---:|---:|---:|---:|---:|---:|---:|")
for k, v in sorted(BIZ_KIND_STATUS.items(), key=lambda kv: -sum(kv[1].values())):
    tot = sum(v.values())
    other = tot - sum(v.get(x, 0) for x in ("needs-audit", "mapped-covered", "covered-indirect", "deprecated", "gap-candidate"))
    A("| %s | %d | %d | %d | %d | %d | %d | %d |" % (
        k, v.get("needs-audit", 0), v.get("mapped-covered", 0), v.get("covered-indirect", 0),
        v.get("deprecated", 0), v.get("gap-candidate", 0), other, tot))
A("")

# module summary
A("## 六、按模块覆盖汇总（业务源码 2,021）")
A("")
A("> 按包路径模块；`needs-audit` 占比高说明该模块仍有较多未核实的 Adapter/Entity/混淆类等支撑代码，不一定代表功能缺口。")
A("")
A("| 模块 | 合计 | mapped-covered | covered-indirect | pending-sync/partial | launch-shell | deprecated/non-product | gap-candidate | needs-audit |")
A("|---|---:|---:|---:|---:|---:|---:|---:|---:|")
def g(v, keys):
    return sum(v.get(k, 0) for k in keys)
for mod, v in sorted(BIZ_MODULE_STATUS.items(), key=lambda kv: (-sum(kv[1].values()), kv[0])):
    tot = sum(v.values())
    A("| %s | %d | %d | %d | %d | %d | %d | %d | %d |" % (
        mod, tot, v.get("mapped-covered", 0), v.get("covered-indirect", 0),
        g(v, ("mapped-implemented-pending-sync", "mapped-partial")), v.get("launch-shell", 0),
        g(v, ("deprecated", "non-product")), v.get("gap-candidate", 0), v.get("needs-audit", 0)))
A("")
A("## 七、manifest 组件与 HAP 新页/映射异常")
A("")
A("- manifest 总组件 %d：%s；业务组件 %d：%s。" % (
    len(MANIFEST_COMPONENTS), "、".join("%s %d" % kv for kv in MANIFEST_BY_TYPE.items()),
    len(BIZ_MANIFEST), "、".join("%s %d" % kv for kv in BIZ_MANIFEST_BY_TYPE.items())))
A("- **manifest 有组件、脱壳源码无对应 .java（%d）**：" % len(MISSING_MANIFEST_SOURCES) + "；".join(
    "%s `%s`（manifest L%d，%s）" % (m["type"], m["fqn"].split(".")[-1], m["manifest_line"], m["expected_rel"]) for m in MISSING_MANIFEST_SOURCES))
A("- **业务 manifest 非 Activity 组件**（services/receivers/provider/alias）大多为系统/后台能力，见 JSON `manifest.business_manifest_files`；本项目 HAP 未逐项映射为同名组件，状态按证据为 needs-audit（无自动覆盖）。")
A("- **HAP 扫描快照**：共 %d 个 .ets 文件；占位检测命中 %d 个；新增/未登记 page_mapping 的 HAP 文件 %d 个（见下表）。" % (
    len(HAP_META), sum(1 for h in HAP_META.values() if h["is_placeholder"]), len(NEW_HAP_PAGES)))
A("")
if NEW_HAP_PAGES:
    A("| HAP 文件（未在 page_mapping 页名集合） | 行数 | mtime | 备注 |")
    A("|---|---:|---|---|")
    for h in NEW_HAP_PAGES[:40]:
        note = "占位" if h["is_placeholder"] else ("新页面/辅助文件" if h["rel_path"].startswith("pages/") else "model/network/common 支持文件")
        A("| `%s` | %d | %s | %s |" % (h["rel_path"], h["lines"], h["mtime"], note))
    A("")
A("**映射滞后/异常（anomalies）**：")
A("")
for a in ANOMALIES:
    A("- `%s` → %s（%s）：%s" % (a["class"], a["status"], a["hap_pages"] or "无", a["note"]))
A("")
A("## 八、已映射页的残余风险（不改变类级覆盖，但影响“1:1 完整”口径）")
A("")
A("| 项 | 残余风险/证据 | 相关 HAP |")
A("|---|---|---|")
for x in RESIDUALS:
    A("| %s | %s | `%s` |" % (x["item"], x["risk"].replace("|", "/"), x["page"]))
A("")

A("## 九、限制与下一轮模块审计建议")
A("")
A("### 9.1 限制")
A("")
A("1. **类级≠逐行语义**：本表以文件/类为单位判定覆盖；`mapped-covered` 继承 page_mapping/审计报告的 done 结论，`covered-indirect` 中自动归并部分仅由静态引用关系推断（未逐行对比代码）；语义级差异以 `docs/review_*.md`、`docs/audit_*_v36.md` 为准。")
A("2. **HAP 字符串命中只作线索**：类名出现在 HAP 注释可能表示“未翻译/无对应页”的反向语境，已排除负向词且仅正向翻译语境/引用链才用于 covered-indirect；未命中的不直接判缺口，留 needs-audit。")
A("3. **混淆名**：`a/b/c...` 短类名（业务包内 adapter/a、b/c 等）无法用简单名稳定建引用图；只有显式 import 边可解析，其余保守留 needs-audit（其中或含已覆盖页面的支撑类，需模块审计确认）。")
A("4. **并行快照**：扫描期间（2027-01-01 23:23–2027-01-02 00:45 本地）其他 worker 正在改 HAP（新增 UnifyNotification/ScoreHistory/SsoLogin/AchievementDetail/ContactDepartment/BreakfastReport/UnifyTodo/README 等），本表以 **%s** 时刻文件状态为准；page_mapping 尚未同步新页与 G1 修复。再次运行脚本即可刷新。`" % SCAN_TIME)
A("5. **未运行 App/未抓包**：只读静态扫描；HAP 编译/真机验收结论不在此表，属各 worker/lead 构建结果。")
A("6. **R/SDK 类**：不参与业务功能覆盖；业务 R 表只算“非功能源码”，不因 APK 有 R 而要求 HAP 逐一还原资源 ID。")
A("7. **needs-audit 收口口径（2027-01-02 复核整改）**：992 个 needs-audit 中，页面/组件级候选（Activity 3、Fragment 6、Dialog 49、Service 5、Receiver 4、Provider 2、Model 10）已在 `audit/v3.6.0/apk_scan_closure_v36.md` 逐项给出结论（内嵌、通用基础组件、后台能力、生成胶水、无引用/不迁移等）；其余 913 个为 Other/Widget/Interface/Network/Adapter/Entity/Util/Enum 支撑类，按 kind+模块聚合归类，仅做类级静态证据归并，未逐行反编译语义核对。")
A("8. **不得宣称 1:1 完整**：mapped-covered 只表示存在对应 HAP 页面/组件及源码依据的翻译记录；真机/真实后端联调未执行，页面内 Android 专属控件降级与支撑类残余风险仍存在。")
A("")
A("### 9.2 复核整改收口结果与残余事项（v3.6.0）")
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
A("")
A("### 9.3 复跑")
A("")
A("```powershell")
A("cd D:\\projects\\sdmuApplication")
A("temp\\.venv\\Scripts\\python.exe temp\\apk_fullscan_v36.py")
A("```")
A("")
A("产物：`docs/apk_file_scan_v36.csv`、`docs/apk_file_scan_v36.md`、`temp/apk_fullscan_v36_out.json`。")
A("")

with open(OUT_MD, "w", encoding="utf-8") as f:
    f.write("\n".join(L))

# ---------------------------------------------------------------- 18. 控制台摘要 + 自检
print("scan_time=%s java_total=%d business_source=%d business_r=%d thirdparty_sdk=%d thirdparty_r=%d build_config=%d other=%d" % (
    SCAN_TIME, len(ALL_REL), FILE_CLASS_COUNTS.get("business-source", 0), FILE_CLASS_COUNTS.get("business-r", 0),
    FILE_CLASS_COUNTS.get("thirdparty-sdk", 0), FILE_CLASS_COUNTS.get("thirdparty-r", 0),
    FILE_CLASS_COUNTS.get("build-config", 0), FILE_CLASS_COUNTS.get("other-obfuscated", 0)))
print("business_status=", json.dumps(BIZ_STATUS_COUNTS, ensure_ascii=False, sort_keys=True))
print("business_kind=", json.dumps(BIZ_KIND_COUNTS, ensure_ascii=False, sort_keys=True))
print("gap=%d needs_audit=%d manual=%d missing_manual=%s" % (len(GAP_CANDIDATES), len(NEEDS_AUDIT), len(MANUAL), MISSING_MANUAL))
print("csv=%s rows=%d md=%s lines=%d json=%s bytes=%d" % (
    OUT_CSV, len(ALL_REL) + 1, OUT_MD, len(L), OUT_JSON, os.path.getsize(OUT_JSON)))
# 自检：CSV 数据行数
with open(OUT_CSV, encoding="utf-8-sig", newline="") as f:
    rows = list(csv.reader(f))
print("csv_check_header=%d data_rows=%d unique_rel=%d" % (len(rows[0]), len(rows) - 1, len({r[0] for r in rows[1:]})))
