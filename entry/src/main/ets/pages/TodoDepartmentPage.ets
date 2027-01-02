import { router } from '@kit.ArkUI';
import { TitleBar } from '../components/TitleBar';
import { EmptyView } from '../components/EmptyView';

/**
 * OA 部门页 — 与 DepartmentListPage 同源重复页（同映射 DepartmentListActivity）。
 * [2027-01-02 脱壳复核] APK DepartmentListActivity(276 行) 的 1:1 实现在
 *   pages/DepartmentListPage.ets（W9 已翻译：组织架构树/多选/下级/确认回传 AppStorage oa_dept_result）。
 *   本页此前仅为 20 行「页面开发中」占位且无引用，现改为路由别名：进入即 replaceUrl 到 DepartmentListPage。
 */
@Entry
@Component
struct TodoDepartmentPage {
  aboutToAppear(): void {
    router.replaceUrl({ url: 'pages/DepartmentListPage' });
  }

  build() {
    Column() {
      TitleBar({ title: '部门待办' })
      EmptyView({ tipText: '页面开发中' })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.main_bg'))
  }
}
