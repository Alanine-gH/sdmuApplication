/**
 * ZHY（智慧校园/迎新中心，主页服务端 Tab ID=4）实体 — 字段名与 APK Gson 模型完全一致（不做驼峰改写，
 * 保证 JSON.parse 直绑）。
 *
 * 【源码证据】temp/jadx_final/sources/com/lysoft/android/report/mobile_campus/module/main/
 *   - entity/ZhyBean.java（521 行）：
 *       L8-L9    private List<CenterBean> center; private List<JumpButtonBean> jumpButton;
 *       L11-L19  CenterBean{colors,description,icon,id,name,quickApps,quickNews,subModuleList}
 *       L21-L67  CenterBean.QuickAppsBean{icon,id,name,type,url}
 *       L69-L124 CenterBean.QuickNewsBean{content,create_time,name,source_type,title,url}
 *       L126-L418 CenterBean.SubModuleListBean{allApps,courseBanner,id,module_id,name,news,
 *                styleBanner,type}
 *         L136-L182 AllAppsBean{icon,id,name,type,url}
 *         L184-L221 CourseBannerBean{icon,id,name,url}
 *         L223-L278 NewsBean{create_time,id,name,source_type,title,url}
 *         L280-L353 StyleBannerBean{dept_id,dept_name,description,icon,id,url,user_id,user_name}
 *       L485-L504 JumpButtonBean{name,url}
 *   - entity/MainTab.java：public String ID / NAME / SORT / STATUS（getHomeTab 下发的顶级主页 Tab）
 *
 * 【消费方】
 *   - view/ZHYFragment.java L179-L225（R1）：center→ZhyCenterButtonAdapter 胶囊宫格、
 *     jumpButton→ZhyFourCriterionAdapter 四宫格、每个 center→CenterModuleAdapter 模块卡；
 *   - view/CenterDetailActivity.java L187-L202（O2）：subModuleList 按 type 1/2/3/4 分发；
 *   - view/NewsActivity.java L63-L70：{"jsonStr": NewsBean 数组, "from": center.name} 动态列表；
 *   - adapter 目录（QuickAppsAdapter/NewsAdapter/NewsItemAdapter/CenterModuleAdapter/
 *     CenterNewsAdapter/CenterOfficeHallAdapter/CenterStudentStyleAdapter/
 *     CenterCourseShowAdapter/OfficeHallItemAdapter/StudentStyleItemAdapter/NewsListAdapter/
 *     ZhyCenterButtonAdapter/ZhyCenterButtonItemAdapter/ZhyFourCriterionAdapter/
 *     ZhyFourCriterionItemAdapter）只读上述字段。
 *
 * 页面：pages/ZhyCenterPage.ets、pages/CenterDetailPage.ets；接口：network/ZhyApi.ets。
 */

/** ZhyBean.JumpButtonBean（L485-L504）：四宫格快捷跳转按钮，url 为空则不响应点击 */
export class ZhyJumpButton {
  name: string = '';
  url: string = '';
}

/** ZhyBean.CenterBean.QuickAppsBean（L21-L67）：中心模块内的快速应用（LX=2 → springboard 免登） */
export class ZhyQuickApp {
  icon: string = '';
  id: string = '';
  name: string = '';
  type: string = '';
  url: string = '';
}

/** ZhyBean.CenterBean.QuickNewsBean（L69-L124）：中心模块内的动态条（≤3 条，点击走 H5） */
export class ZhyQuickNews {
  content: string = '';
  create_time: number = 0;
  name: string = '';
  source_type: string = '';
  title: string = '';
  url: string = '';
}

/** SubModuleListBean.AllAppsBean（L136-L182）：type=1 办事大厅 4 列宫格应用 */
export class ZhyAllApp {
  icon: string = '';
  id: string = '';
  name: string = '';
  type: string = '';
  url: string = '';
}

/** SubModuleListBean.CourseBannerBean（L184-L221）：type=3 课程展示轮播图 */
export class ZhyCourseBanner {
  icon: string = '';
  id: string = '';
  name: string = '';
  url: string = '';
}

/** SubModuleListBean.NewsBean（L223-L278）：type=4 动态列表项（NewsActivity 同实体） */
export class ZhyNews {
  create_time: number = 0;
  id: string = '';
  name: string = '';
  source_type: string = '';
  title: string = '';
  url: string = '';
}

/** SubModuleListBean.StyleBannerBean（L280-L353）：type=2 学生风采横滑卡 */
export class ZhyStyleBanner {
  dept_id: string = '';
  dept_name: string = '';
  description: string = '';
  icon: string = '';
  id: string = '';
  url: string = '';
  user_id: string = '';
  user_name: string = '';
}

/** CenterBean.SubModuleListBean（L126-L418）：CenterDetailActivity.O2 按 type 分发渲染 */
export class ZhySubModule {
  allApps: ZhyAllApp[] = [];
  courseBanner: ZhyCourseBanner[] = [];
  id: string = '';
  module_id: string = '';
  name: string = '';
  news: ZhyNews[] = [];
  styleBanner: ZhyStyleBanner[] = [];
  type: string = '';
}

/**
 * ZhyBean.CenterBean（L11-L19）：中心模块。
 * colors 为逗号分隔色值串（ACCEPT_TIME_SEPARATOR_SP=","），语义见 CenterModuleAdapter L60-L79：
 *   [0]=模块卡底色，[1]=动态区底色，[2]=动态分隔线色；CenterDetailActivity.O2 L188-L192 用 [0] 作页面底色。
 */
export class ZhyCenter {
  colors: string = '';
  description: string = '';
  icon: string = '';
  id: string = '';
  name: string = '';
  quickApps: ZhyQuickApp[] = [];
  quickNews: ZhyQuickNews[] = [];
  subModuleList: ZhySubModule[] = [];
}

/** ZhyBean：GET/POST getCreditCloud 响应根（只有 center / jumpButton 两个字段） */
export class ZhyBean {
  center: ZhyCenter[] = [];
  jumpButton: ZhyJumpButton[] = [];
}

/**
 * MainTab：主页顶级 Tab（entity/MainTab.java：ID/NAME/SORT/STATUS）。
 * ID="1"→WMHFragment、"2"→ICampusFragment、"3"→IOfficeFragment、"4"→ZHYFragment
 * （MainFragmentV3.java L534-L542）；SORT 为数字字符串，m2()/a.compare L70-L72 按它升序排序。
 * sortNum 为 HAP 运行时解析值（非服务端字段），供 Index 排序避免重复 parseInt。
 */
export class ZhyHomeTab {
  ID: string = '';
  NAME: string = '';
  SORT: string = '';
  STATUS: string = '';
  sortNum: number = 0;
}
