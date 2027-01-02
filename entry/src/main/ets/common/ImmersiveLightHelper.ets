import { uiMaterial } from '@kit.ArkUI';

/**
 * 鸿蒙 API 26 原生沉浸光感材质助手（@kit.ArkUI uiMaterial.ImmersiveMaterial）
 * 依据 docs/harmony_features_audit_v36.md §2.1/§3.4/R3 与 SDK @ohos.arkui.uiMaterial.d.ts：
 * 1. 官方全页面生效面仅限弹窗/半模态/菜单/Toast 等弹窗类组件与接口、Slider/Toggle/Select，
 *    以及 Navigation/NavDestination 标题栏、横向 Tabs(barPosition: BarPosition.End) 的底部 TabBar；
 *    Button/Text/Column/Stack 等普通内容区组件手工设置 systemMaterial 不生效，已全部摘除。
 * 2. module.json5 中 ohos.arkui.UIMaterial.state=enable 会为弹窗等默认开启材质；
 *    undefined 表示恢复组件默认行为（不等于关闭），显式关闭必须传 uiMaterial.Material.empty。
 * 3. 材质生效时系统会把先前设置的 backgroundColor 恢复透明、borderWidth 恢复无边框；
 *    fallbackBg() 返回的纯色仅在材质未生效（本项目保守关闭的低算力/不支持设备）时作为回退底色。
 */
export class ImmersiveLightHelper {
  /**
   * 本项目保守启用策略：仅 EXQUISITE / GENTLE 才启用原生材质。
   * 依据 SDK d.ts：SMOOTH（低算力）设备仍支持沉浸材质，只是实现通路变为
   * backgroundColor/borderColor/borderWidth/shadow，且 style 仅在高中算力生效；
   * materialColor 在 SMOOTH 下会作为 backgroundColor，SDK 并不会强制覆盖为白底。
   * 本项目主动在 SMOOTH 关闭以规避半透明浅色材质与白字对比度风险；
   * 若未来放开 SMOOTH，必须逐组件校验 materialColor 与前景色对比度（白字不可配浅色材质）。
   */
  public static isSupported(): boolean {
    try {
      if (!uiMaterial.isImmersiveMaterialSupported()) {
        return false;
      }
      const level: uiMaterial.MaterialLevel = uiMaterial.getGlobalMaterialLevel();
      return level === uiMaterial.MaterialLevel.EXQUISITE || level === uiMaterial.MaterialLevel.GENTLE;
    } catch {
      return false;
    }
  }

  /**
   * 材质未生效时的回退底色：材质生效时系统会把 backgroundColor 透明化，此底色不会遮挡材质；
   * 材质未生效（低算力保守关闭/设备不支持）时保留原纯色，避免白底白字。
   */
  public static fallbackBg(color: ResourceColor): ResourceColor {
    return color;
  }

  /**
   * 官方生效面（SheetOptions.systemMaterial）专用：浅色高不透明度材质保证深色文字对比度；
   * 低算力/不支持时显式返回 Material.empty 关闭材质（ENABLE 模式下也不回落到默认材质）。
   */
  public static sheetMaterial(): uiMaterial.Material {
    if (!ImmersiveLightHelper.isSupported()) {
      return uiMaterial.Material.empty;
    }
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.THIN,
      materialColor: '#E6FFFFFF',
      applyShadow: true,
      interactive: false,
      lightEffect: { color: '#3397000C' }
    });
  }

  /**
   * 官方生效面（AlertDialogParam.systemMaterial 等弹窗）专用：高不透明度浅色材质；
   * 低算力/不支持时显式返回 Material.empty。
   */
  public static dialogMaterial(): uiMaterial.Material {
    if (!ImmersiveLightHelper.isSupported()) {
      return uiMaterial.Material.empty;
    }
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.REGULAR,
      materialColor: '#F2FFFFFF',
      applyShadow: true,
      interactive: false,
      lightEffect: { color: '#3397000C' }
    });
  }

  // ===== 以下为历史组件级材质工厂：仅保留方法兼容既有调用/测试 =====
  // 已从官方不生效的 Button/Text/Column/Stack 摘除挂载，新代码请使用 sheetMaterial()/dialogMaterial()。

  /** 主按钮沉浸光感材质（山管主题红半透玻璃 + 白色按压光感） */
  public static primaryButtonMaterial(): uiMaterial.ImmersiveMaterial | undefined {
    if (!ImmersiveLightHelper.isSupported()) {
      return undefined;
    }
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.REGULAR,
      materialColor: '#CC97000C',
      applyShadow: true,
      interactive: true,
      lightEffect: { color: Color.White }
    });
  }

  /** 次按钮沉浸光感材质（浅透白玻璃 + 主题红微光反馈） */
  public static secondaryButtonMaterial(): uiMaterial.ImmersiveMaterial | undefined {
    if (!ImmersiveLightHelper.isSupported()) {
      return undefined;
    }
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.THIN,
      materialColor: '#B8FFFFFF',
      applyShadow: true,
      interactive: true,
      lightEffect: { color: '#6697000C' }
    });
  }

  /** 卡片沉浸光感材质 */
  public static cardMaterial(): uiMaterial.ImmersiveMaterial | undefined {
    if (!ImmersiveLightHelper.isSupported()) {
      return undefined;
    }
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.THIN,
      materialColor: '#CCFFFFFF',
      applyShadow: true,
      interactive: true,
      lightEffect: { color: '#5597000C' }
    });
  }

  /** 标题栏/侧栏胶囊按钮沉浸光感材质 */
  public static pillMaterial(): uiMaterial.ImmersiveMaterial | undefined {
    if (!ImmersiveLightHelper.isSupported()) {
      return undefined;
    }
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
      materialColor: '#99FFFFFF',
      applyShadow: true,
      interactive: true,
      lightEffect: { color: '#6697000C' }
    });
  }

  /**
   * 悬浮底栏 TabBar 专用沉浸光感材质：仅在横向 Tabs(barPosition: BarPosition.End)
   * 且 barFloatingStyle 悬浮生效时由系统应用；调用方必须先判断 isSupported()
   * （低算力/不支持时由调用方不设置 barFloatingStyle，避免 ENABLE 默认材质误开）。
   */
  public static tabBarMaterial(): uiMaterial.ImmersiveMaterial {
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.THIN,
      materialColor: '#B8FFFFFF',
      applyShadow: true,
      interactive: true,
      lightEffect: { color: '#5597000C' }
    });
  }
}
