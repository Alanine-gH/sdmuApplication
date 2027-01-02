import { router } from '@kit.ArkUI';
import { TitleBar } from '../components/TitleBar';
import { EmptyView } from '../components/EmptyView';

/**
 * 校圈主页 — 与 SchoolCircleEntryPage 同源重复页（同映射 SocialMainActivity）。
 * [2027-01-02 脱壳复核] APK SocialMainActivity(212 行)+SocialFragmentEx 的 1:1 实现在
 *   pages/SchoolCircleEntryPage.ets（W12/W20 已翻译）。本页此前仅为 20 行「页面开发中」占位且无引用，
 *   现改为路由别名：进入即 replaceUrl 到 SchoolCircleEntryPage，不重复实现。
 */
@Entry
@Component
struct SocialHomePage {
  aboutToAppear(): void {
    router.replaceUrl({ url: 'pages/SchoolCircleEntryPage' });
  }

  build() {
    Column() {
      TitleBar({ title: '校圈' })
      EmptyView({ tipText: '页面开发中' })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.main_bg'))
  }
}
