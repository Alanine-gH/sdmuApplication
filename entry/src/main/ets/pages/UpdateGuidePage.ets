import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { bundleManager, common } from '@kit.AbilityKit';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { TitleBar } from '../components/TitleBar';
import { ApiService } from '../network/ApiService';
import { UpdateChecker } from '../common/UpdateChecker';

/**
 * 更新指南页 — HAP 自建（无 APK 对应源码，视觉沿用设置页卡片行规范）：
 * SettingPage"检测更新"经 UpdateChecker（GitHub Releases）发现新版本后的落点页：
 *   - 版本对比：本地 bundleManager.versionName vs Release tag_name
 *   - 更新内容：Release body（空 → "暂无更新说明"）；附 .hap 安装包直链（可点）
 *   - 前往 GitHub 下载页：openLink 系统浏览器（DownloadAddressPage 同款失败兜底）
 *   - 更新教程：HarmonyOS NEXT 侧载 .hap 需开发者模式 + hdc，如实说明不编造一键安装
 * 入参：latestVersion / releaseNotes / releasePageUrl / hapAssetUrl（UpdateChecker 下发）。
 */
@Entry
@Component
struct UpdateGuidePage {
  @State latestVersion: string = '';
  @State releaseNotes: string = '';
  @State releasePageUrl: string = '';
  @State hapAssetUrl: string = '';
  @State localVersion: string = '';
  @StorageProp('currentBreakpoint') currentBreakpoint: string = 'sm';
  @StorageProp('avoidAreaBottomVp') avoidAreaBottomVp: number = 0;
  @StorageProp('avoidAreaLeftVp') avoidAreaLeftVp: number = 0;
  @StorageProp('avoidAreaRightVp') avoidAreaRightVp: number = 0;

  aboutToAppear(): void {
    try {
      const info: bundleManager.BundleInfo =
        bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      this.localVersion = 'V' + info.versionName;
    } catch (error) {
      ApiService.logError('UpdateGuidePage version fail: ' + error.message);
    }
    const params: object | undefined = router.getParams() as object | undefined;
    if (params !== undefined && params !== null) {
      const rec: Record<string, Object> = params as Record<string, Object>;
      this.latestVersion = this.readParam(rec, 'latestVersion');
      this.releaseNotes = this.readParam(rec, 'releaseNotes');
      this.releasePageUrl = this.readParam(rec, 'releasePageUrl');
      this.hapAssetUrl = this.readParam(rec, 'hapAssetUrl');
    }
  }

  private readParam(rec: Record<string, Object>, key: string): string {
    const v: Object = rec[key];
    return typeof v === 'string' ? (v as string) : '';
  }

  /** openLink 系统浏览器（DownloadAddressPage 同款：失败回退 github.com 根域） */
  private openLink(url: string): void {
    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
    ctx.openLink(url).catch(() => {
      ApiService.logError('UpdateGuidePage openLink fail: ' + url);
      ctx.openLink('https://github.com/').catch(() => {
        this.getUIContext().getPromptAction().showToast({ message: '打开浏览器失败' });
      });
    });
  }

  @Builder
  sectionCard(title: string) {
    Text(title)
      .fontSize(15)
      .fontWeight(FontWeight.Bold)
      .fontColor($r('app.color.common_color_1'))
      .width('100%')
      .margin({ bottom: 10 })
  }

  @Builder
  guideStep(index: string, text: string) {
    Row() {
      Text(index)
        .fontSize(14)
        .fontColor(Color.White)
        .width(22)
        .height(22)
        .borderRadius(11)
        .textAlign(TextAlign.Center)
        .backgroundColor($r('app.color.blue_default'))
        .margin({ right: 10 })
      Text(text)
        .fontSize(14)
        .fontColor($r('app.color.common_color_1'))
        .lineHeight(20)
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .margin({ bottom: 12 })
  }

  build() {
    Column() {
      TitleBar({ title: '检查更新', showBack: true })

      Scroll() {
        Column() {
          // 版本对比卡
          Column() {
            this.sectionCard('版本')
            Row() {
              Text('当前版本')
                .fontSize(14)
                .fontColor($r('app.color.common_color_3'))
              Blank()
              Text(this.localVersion === '' ? '未知' : this.localVersion)
                .fontSize(14)
                .fontColor($r('app.color.common_color_1'))
            }
            .width('100%')
            .margin({ bottom: 8 })

            Row() {
              Text('最新版本')
                .fontSize(14)
                .fontColor($r('app.color.common_color_3'))
              Blank()
              Text(this.latestVersion === '' ? '未知' : this.latestVersion)
                .fontSize(14)
                .fontColor($r('app.color.blue_default'))
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .borderRadius(8)
          .backgroundColor($r('app.color.white'))

          // 更新内容卡
          Column() {
            this.sectionCard('更新内容')
            Text(this.releaseNotes === '' ? '暂无更新说明' : this.releaseNotes)
              .fontSize(13)
              .fontColor($r('app.color.common_color_2'))
              .lineHeight(20)
              .width('100%')
            if (this.hapAssetUrl !== '') {
              Text('安装包直链：' + this.hapAssetUrl)
                .fontSize(12)
                .fontColor($r('app.color.blue_default'))
                .maxLines(2)
                .width('100%')
                .margin({ top: 8 })
                .onClick(() => {
                  this.openLink(this.hapAssetUrl);
                })
            }
          }
          .width('100%')
          .padding(14)
          .borderRadius(8)
          .backgroundColor($r('app.color.white'))
          .margin({ top: 12 })
          .alignItems(HorizontalAlign.Start)

          // 更新教程卡（HarmonyOS NEXT 侧载真实路径，不编造一键安装）
          Column() {
            this.sectionCard('更新教程')
            this.guideStep('1', '点击下方"前往 GitHub 下载页"，在 Assets 区域下载最新 .hap 安装包（.apk 为旧安卓版安装包）')
            this.guideStep('2', '手机开启开发者模式：设置 → 通用 → 开发者模式，打开后按提示重启手机')
            this.guideStep('3', '数据线连接电脑并允许 USB 调试，电脑端执行：hdc install -r 路径/文件名.hap（hdc 随 DevEco Studio 提供）')
            this.guideStep('4', '安装完成重新打开 App 即为新版本；应用上架应用市场后，可直接在应用市场更新')
            Text('提示：GitHub 在部分网络环境访问较慢，打不开时可稍后重试或更换网络。')
              .fontSize(12)
              .fontColor($r('app.color.common_color_3'))
              .lineHeight(18)
              .width('100%')
          }
          .width('100%')
          .padding(14)
          .borderRadius(8)
          .backgroundColor($r('app.color.white'))
          .margin({ top: 12 })
          .alignItems(HorizontalAlign.Start)

          // 前往下载页
          Text('前往 GitHub 下载页')
            .fontSize(16)
            .fontColor(Color.White)
            .textAlign(TextAlign.Center)
            .width('100%')
            .padding({ top: 12, bottom: 12 })
            .borderRadius(8)
            .backgroundColor($r('app.color.blue_default'))
            .margin({ top: 16, bottom: Math.max(24, this.avoidAreaBottomVp) })
            .onClick(() => {
              const url: string = this.releasePageUrl !== '' ? this.releasePageUrl
                : UpdateChecker.RELEASE_PAGE_URL;
              this.openLink(url);
            })
        }
        .width('100%')
        .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
        .padding({ left: 12, right: 12, top: 12 })
        .alignSelf(ItemAlign.Center)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .padding({ left: this.avoidAreaLeftVp, right: this.avoidAreaRightVp })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.common_color_6'))
  }
}
