# audit — 可审计发布证据

本目录为纳入 git 的发布审计证据（原始工作文件在 `docs/`、`temp/` 受 `.gitignore` 排除，无法随仓库审计，故将关键证据原样复制到此处受控）。

## v3.6.0（2027-01-02，含独立复核整改）

| 文件 | 内容 |
|---|---|
| `v3.6.0/apk_file_scan_v36.csv` | APK 12,898 个 `.java` 逐文件台账（24 列，含覆盖状态、HAP 承载、证据、引用/命中列） |
| `v3.6.0/apk_file_scan_v36.md` | 扫描报告（重扫 2027-01-02T02:48:05-08:00；覆盖总览、原 48 未映射 Activity 逐项结论、needs-audit Top 列表、残余风险、9.2 收口结果与残余事项） |
| `v3.6.0/apk_scan_closure_v36.md` | 收口报告：原 32 个 gap-candidate 逐项结论；needs-audit 79 个页面/组件级候选逐项结论；913 个支撑类按 kind+模块归类；方法与限制声明 |
| `v3.6.0/needs_audit_closure_v36.csv` | 992 个 needs-audit 类逐类 `closure_category/verdict`（无未归类项） |
| `v3.6.0/page_mapping_v36.md` | HAP 页面↔APK 源码映射快照（224 行；done=192 / todo=0 / partial=1 / no-source=29 / delete=2） |
| `v3.6.0/tools/` | 扫描生成、叙事更新、closure 生成脚本快照（原始位于 `temp/`） |
| `v3.6.0/RELEASE_NOTES_v3.6.0.md` | v3.6.0 发布说明（复核整改结果 + 残余事项） |
| `v3.6.0/RELEASE_EVIDENCE.md` | 最终 HAP SHA-256、构建/测试/发布/云端核对记录 |

### 关键结论（2027-01-02 重扫）
- 全量 12,898 文件；业务源码 2,021 类：mapped-covered 204、mapped-partial 2、covered-indirect 749、launch-shell 10、deprecated 60、non-product 4、**gap-candidate 0**、needs-audit **992**（重扫前 1,040；原 32 个缺口候选已逐项收口）。
- needs-audit 992：页面/组件级 79 类逐项结论；其余 913 类为非页面支撑类（Other/Widget/Interface/Network/Adapter/Entity/Util/Enum）按 kind+模块聚合归类。
- **诚实声明**：台账为类级覆盖口径（静态引用图 + HAP 名称/注释线索 + 人工审计/源码核对），支撑类未逐行语义核对；不宣称 100% 逐行语义等价。真机/模拟器与真实后端联调未执行（残余见扫描报告 9.1/9.2 与发布说明第六节）。

### 复跑（依赖脱壳 APK 源码 `temp/jadx_final`，未入 git）
```powershell
cd D:\projects\sdmuApplication
temp\.venv\Scripts\python.exe temp\apk_fullscan_v36.py
temp\.venv\Scripts\python.exe temp\gen_needs_audit_closure.py
```
