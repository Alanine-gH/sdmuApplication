<div align="center">

<img src="AppScope/resources/base/media/app_icon.png" width="120" alt="山管校园鸿蒙版 · sdmuApplication" />

# 山管校园鸿蒙版 · sdmuApplication

**山东管理学院校园移动服务客户端 HarmonyOS NEXT 原生 ArkTS 复刻版**

当前版本 v3.6.0（VersionCode 72），面向 HarmonyOS NEXT（API 12+，arm64）。
将原 Android 混合架构客户端逐页面重构为 ArkTS 原生页面与轻应用跳板，覆盖门户、课表、一卡通、通讯录与消息待办等核心模块。

[![Release](https://img.shields.io/github/v/release/Alanine-gH/sdmuApplication?style=flat-square&label=release&color=4C8BF5)](https://github.com/Alanine-gH/sdmuApplication/releases/latest) [![Stars](https://img.shields.io/github/stars/Alanine-gH/sdmuApplication?style=flat-square&logo=github&color=4C8BF5)](https://github.com/Alanine-gH/sdmuApplication/stargazers) [![License](https://img.shields.io/badge/license-未声明-lightgrey?style=flat-square)](#许可证) ![platform](https://img.shields.io/badge/platform-HarmonyOS%20NEXT-0A59F7?style=flat-square) ![ArkTS](https://img.shields.io/badge/ArkTS-Native-3178C6?style=flat-square) ![version](https://img.shields.io/badge/version-3.6.0%20%2872%29-10B981?style=flat-square)

[简介](#简介) · [功能](#功能概览) · [架构](#技术架构) · [构建](#构建与运行) · [许可](#许可证)

</div>

---

> **非官方声明**：本项目为个人学习与校园服务鸿蒙生态适配复刻工程，非学校官方发布客户端；请勿将任何签名证书或个人登录票据提交至公开仓库。

> 当前仓库尚未添加开源 `LICENSE` 文件，如需公开分发请先明确协议。

## 简介

`sdmuApplication` 是山东管理学院校园移动服务客户端的 **HarmonyOS NEXT 原生复刻版**。原 Android 客户端采用「原生壳 + X5 WebView 混合架构」，本项目将其迁移重构为 ArkTS 原生页面 + 原生 `Web` 轻应用跳板：

- **原生页面**：门户首页、应用宫格、校园风光、学校概况、课表、通讯录、意见反馈等 217 个页面已完成原生复刻（其中 188 个为完整实现页，其余为启动转发壳/路由别名/透明宿主页）。
- **轻应用（H5）**：一卡通、智慧后勤等依赖学校 H5 服务的入口通过原生 `Web` 承载并注入免登票据。

## 功能概览

| 模块 | 说明 |
| :--- | :--- |
| 门户首页 | 轮播图、通知公告、快捷入口、校园资讯 |
| 应用宫格 | 200+ 校内应用入口，支持搜索、分类及原生/轻应用路由分发 |
| 课表 | 对接学校教务接口拉取与展示学期课表 |
| 一卡通 | 扫码付款、余额查询、宿舍电量、校园卡挂失等入口（SSO 302 链路） |
| 通讯录 | 校内通讯录，支持保存联系人至本地 |
| 消息 / 待办 | 校内消息中心与流程待办 |
| 我的 | 个人信息、意见反馈、修改密码、隐私协议 |

## 技术架构

```text
entry/src/main/ets/
├── entryability/   # EntryAbility（窗口生命周期与宽屏适配）
├── pages/          # 206 个 ArkTS 页面
├── components/     # 通用 UI 组件（TitleBar、MineTab 等）
├── network/        # Api / ApiService / HttpClient（签名与加密通道）
└── common/ model/  # 工具与数据模型
```

宽屏（`>=600vp`）支持自适应三栏布局；Web 轻应用支持免登头注入、DoH 解析与错误状态机。

## 构建与运行

1. 安装配套 HarmonyOS SDK 的 **DevEco Studio**。
2. 打开工程后使用命令行或 IDE 构建：

```powershell
hvigorw --mode module -p product=default assembleHap --analyze=normal --parallel --incremental --daemon
```

HAP 产物位于 `entry/build/default/outputs/default/entry-default-signed.hap`。发布上架 `.app` 包需自行配置发布证书与 Profile。

## 许可证

本仓库目前未包含 `LICENSE` 文件。校内接口与界面版权归原服务提供方所有。
