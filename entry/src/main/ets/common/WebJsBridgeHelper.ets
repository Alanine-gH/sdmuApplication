import { router, promptAction } from '@kit.ArkUI';
import { common, Want, abilityAccessCtrl, PermissionRequestResult } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { geoLocationManager } from '@kit.LocationKit';
import { wifiManager } from '@kit.ConnectivityKit';
import { cameraPicker, camera } from '@kit.CameraKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { http } from '@kit.NetworkKit';
import fs from '@ohos.file.fs';
import { ApiService } from '../network/ApiService';
import { HttpClient } from '../network/HttpClient';
import { LoginSession } from '../network/LoginSession';
import { Constants } from '../data/Constants';
import { UrlSecurityHelper } from './UrlSecurityHelper';
import { FilePreviewHelper, FilePreviewResult } from './FilePreviewHelper';

/**
 * H5 WebView JS 桥 — 源码级翻译（task-25 [P3 残差]，docs/audit_misc_a_v36.md #7.2 h5Scan 桥补齐）。
 *
 * 【APK 桥注册点】（temp/jadx_final/sources，2027-01-02 逐文件核对）：
 * - CommonJsInteraction.java(:208-266) 系统 WebView 桥，注册名 "ybginterface"：
 *   webviewImpl/WebViewActivity:278（匿名子类仅重载 clearHistory→重载页面）、
 *   webviewImpl/LightAppActivity:819、social/WebViewActivity:171。方法：clearHistory/
 *   exitActivity/h5Scan/jumpToAppsMoudle/jumpToLightAppsMoudle/jumpToLightH5AppsMoudle/
 *   mobileCampusLogin/nativeImgOpean/onShareSuccess。
 * - X5CommonJsInteraction.java(:268-365)：X5 内核版同族，多 saveBase64FromBlobData(:329)、
 *   mobileCampusLogin(String)(:363)。仅经子类（X5CampusJs/X5LocateJsInteration）注册。
 * - LocateJsInteration.java(:13-27) 空壳桥 + X5LocateJsInteration.java(:89-181) 22 方法
 *   （多空实现，X5LightActivity$13 覆盖真实行为），注册名 "ybgLightApp"：
 *   LightActivity:785、X5LightActivity:1982、NewsFragment:908（NewsPage 已实现同族桥）。
 * - CampusJsInteraction.java(:199-240)（LightActivity:926 "ybginterface"）/
 *   X5CampusJsInteraction.java(:302-339)（X5LightActivity:2212 "ybginterface"）：
 *   h5Scan(:201/:304)→权限→startActivityForResult(ScanBookQRNewActivity,415)；
 *   huaweiScan(:318)→QrCodeScanActivity(HMS),17；onActivityResult→
 *   javascript:handleScanData('<result>')（d 类 :185 / h 类 :288）；
 *   openPictureChooser(:210/:337)→权限(131)→相册/拍照→POST_MULTIPART(keyName="PIC")→
 *   javascript:receiveImageUrl('<urls>')（c 类 :170 / f 类 :258）。
 * - jsInteraction/a.java DownloadFileJsInteraction（X5LightActivity:2217 "downloadFile"）：
 *   downloadFile(文件名, url) → 下载到 d.g=externalCacheDir/todo → r.n 打开。
 * - X5CacheJsInteraction("ybgCache",X5LightActivity:2215)/X5AIJsInteraction("XyAi",:2213)：
 *   X5 内核缓存与腾讯云 ASR 专项桥，HAP 无对应内核/SDK 能力，不迁移（NewsFragment 同注册
 *   且 NewsPage 先例亦未接，报告列未覆盖项）。
 *
 * 【宿主校验】源码 JSUtil.processJSRunnable(:38-41)/X5JSUtil 对每次桥调用先做
 *   checkTheHostIsValid（webview.getUrl() 命中服务端下发 IP 名单，webview/d/a.java）；
 *   HAP 以 UrlSecurityHelper.isTrustedAuthHost 受信任域近似，凭据不外泄不可信域。
 *   ybgLightApp 桥在 APK 仅 signInSuccess 经 processJSRunnable 受校验，其余直调宿主。
 * Android 特有意图（微信小程序/蓝牙/录音/系统文件选择器）记录日志不编造（NewsPage 同先例）。
 */

/** 桥宿主回调：由 WebViewPage/LightAppPage 注入（NewsPage YbgLightAppJsBridge 构造注入同构） */
export interface WebBridgeHost {
  log: (msg: string) => void;
  toast: (msg: string) => void;
  goBack: () => void;
  loadJs: (js: string) => void;
  currentUrl: () => string;
  reloadWithAuth: () => void;
  appContext: () => common.UIAbilityContext | undefined;
}

/** LX=1 原生 YYID → HAP 原生页映射（与 Index.YYID_ROUTES/AppSearchPage.nativeMap 同口径；
 *  jumpToAppsMoudle 未命中按 APK AppsUtil.b catch(:55) ActivityNotFound toast 同文案） */
const NATIVE_YYID_ROUTES: Map<string, string> = new Map<string, string>([
  ['timetable', 'pages/SchedulePage'],
  ['score', 'pages/ScoreHistoryPage'],
  ['cjcxjsb', 'pages/ScorePage'],
  ['mylibrary', 'pages/ReadingPage'],
  ['libraryreport', 'pages/BookBorrowReportPage'],
  ['campusview', 'pages/SchoolSceneryPage'],
  ['schoolintro', 'pages/SchoolSituationPage'],
  ['studyreport', 'pages/StudyReportPage'],
  ['schedule', 'pages/ScheduleMainActivity'],
  ['news', 'pages/NewsPage'],
  ['contact', 'pages/ContactPage'],
  ['meeting', 'pages/MeetingPage'],
  ['exam', 'pages/ExamPage'],
  ['attendance', 'pages/AttendancePage'],
  ['supervise', 'pages/SupervisePage'],
  ['workapply', 'pages/WorkApplyPage'],
  ['receipt', 'pages/ReceiptListPage'],
  ['market', 'pages/MarketPage'],
  ['inspection', 'pages/InspectionRecordPage'],
  ['dormitorycheck', 'pages/InspectionRecordPage']
]);

/** 源码 WebViewFactory.g("list")（module/a/c.java:24 → AbstractHttpUrlFactory.f(:48-69) 段序
 *  server/c()=mobileapi_ydxy/a()=api/b()="app"(PushConstants.EXTRA_APPLICATION_PENDING_INTENT)/list；
 *  POST_MULTIPART 图片上传端点，WebViewModel.W0(:34-36)） */
const WEB_PIC_UPLOAD_URL: string = Constants.SOCKET_HOST + '/mobileapi_ydxy/api/app/list';

/** 桥宿主 URL 白名单校验（源码 JSUtil.checkTheHostIsValid(:53-79) 等价） */
function bridgeHostAllowed(host: WebBridgeHost): boolean {
  return UrlSecurityHelper.isTrustedAuthHost(host.currentUrl());
}

/**
 * ybginterface 桥 — CommonJsInteraction/X5CommonJsInteraction/CampusJsInteraction/X5CampusJsInteraction
 * 全集；WebViewPage 按 webviewImpl/WebViewActivity 方法表暴露，LightAppPage 全量暴露。
 */
export class YbgInterfaceBridge {
  protected host: WebBridgeHost;
  private blobChunks: Map<number, string> = new Map<number, string>();
  private lastBlobTime: number = 0;
  private scanning: boolean = false;

  constructor(host: WebBridgeHost) {
    this.host = host;
  }

  /** CommonJsInteraction.clearHistory(:209)：基类空实现（LightActivity/X5LightActivity 继承空语义） */
  clearHistory(): void {
  }

  /** CommonJsInteraction.exitActivity(:213) → e 类(:126-140)：finish 宿主页 */
  exitActivity(): void {
    if (!bridgeHostAllowed(this.host)) {
      return;
    }
    this.host.goBack();
  }

  /** CampusJsInteraction.h5Scan(:201)/X5CampusJsInteraction.h5Scan(:304)：权限后起扫码(415)，
   *  onActivityResult i==415 → javascript:handleScanData('<result>')（d 类 :185）。
   *  HAP 等价 @kit.ScanKit startScan（QrCodeScanPage/MeetingDetailPage 已验证通道）。 */
  h5Scan(): void {
    this.startScanAndCallback();
  }

  /** X5CampusJsInteraction.huaweiScan(:318)：HMS 扫码 requestCode 17（d 类 :119-148），
   *  handleQrCodeScanResult(:308) 同 handleScanData 回调 —— HAP 与 h5Scan 同通道 */
  huaweiScan(): void {
    this.startScanAndCallback();
  }

  private startScanAndCallback(): void {
    if (this.scanning || !bridgeHostAllowed(this.host)) {
      return;
    }
    this.scanning = true;
    const options: scanBarcode.ScanOptions = { scanTypes: [scanCore.ScanType.QR_CODE] };
    scanBarcode.startScan(options)
      .then((result: scanBarcode.ScanResult): void => {
        this.scanning = false;
        // 源码 CampusJsInteraction d 类(:185)/X5CampusJsInteraction h 类(:288)：handleScanData('%s')
        // 原样注入与 APK String.format 保真（含引号转义缺口，同源码）
        this.host.loadJs("javascript:handleScanData('" + result.originalValue + "')");
      })
      .catch((error: BusinessError): void => {
        this.scanning = false;
        // 源码取消/失败（resultCode != -1）不回调，仅日志
        this.host.log('h5Scan fail: ' + error.message);
      });
  }

  /** CommonJsInteraction.jumpToAppsMoudle(:223) → AppsUtil.b（c/a/c/a/b/a.java:42-58）：
   *  action "sdgy_<YYID>" 查原生 Activity，未命中 ActivityNotFoundException → toast 同文案 */
  jumpToAppsMoudle(yyid: string): void {
    if (yyid === '' || !bridgeHostAllowed(this.host)) {
      return;
    }
    const target: string | undefined = NATIVE_YYID_ROUTES.get(yyid.toLowerCase());
    if (target === undefined) {
      this.host.toast('程序猿正在加班加点赶功能');
      return;
    }
    router.pushUrl({ url: target });
  }

  /** CommonJsInteraction.jumpToLightAppsMoudle(:228)：c 类(:62-92) YYMC=JS参1/YYID=JS参2 →
   *  AppsUtil.c(:60-69) LightAppActivity{appInfo} 非 h5 springboard 免登 */
  jumpToLightAppsMoudle(appName: string, yyid: string): void {
    if (yyid === '' || !bridgeHostAllowed(this.host)) {
      return;
    }
    this.openLightApp(appName, '', yyid, false);
  }

  /** CommonJsInteraction.jumpToLightH5AppsMoudle(:233)：d 类(:94-124) YYMC=JS参1/URL=JS参2 →
   *  AppsUtil.d(:71-81) LightAppActivity{appInfo,h5=true} 直载 */
  jumpToLightH5AppsMoudle(appName: string, url: string): void {
    if (url === '' || !UrlSecurityHelper.isSafeHttpUrl(url) || !bridgeHostAllowed(this.host)) {
      return;
    }
    this.openLightApp(appName, url, '', true);
  }

  private openLightApp(title: string, url: string, yyid: string, h5: boolean): void {
    router.pushUrl({
      url: 'pages/LightAppPage',
      params: { 'title': title, 'url': url, 'yyid': yyid, 'h5': h5 ? '1' : '0' } as Record<string, string>
    });
  }

  /** CommonJsInteraction.mobileCampusLogin(:238) → f0.g（toast_un_login 默认文案）+
   *  BaseApplication.logout("")；X5CommonJsInteraction.mobileCampusLogin(String)(:363) → f0.h(str)。
   *  HAP 等价 HttpClient.handleSessionExpired（清会话 + toast + 回登录页）。 */
  mobileCampusLogin(msg?: string): void {
    if (!bridgeHostAllowed(this.host)) {
      return;
    }
    if (msg !== undefined && msg !== null && msg !== '') {
      this.host.toast(msg);
    }
    HttpClient.handleSessionExpired()
      .catch((error: BusinessError): void => this.host.log('mobileCampusLogin fail: ' + error.message));
  }

  /** CommonJsInteraction.nativeImgOpean(:243)：data:image 拒绝；相对地址按页面 URL 解析(:249)；
   *  URL 字节 >500KB 拒绝(:257 getBytes().length/1024>500) → BrowsePhotosPage
   *  {photoUrlList,[url],0,NONE}（c/b/d/c.java JumpPageUtil.a 等价） */
  nativeImgOpean(rawUrl: string): void {
    if (rawUrl === '' || rawUrl.startsWith('data:image/') || !bridgeHostAllowed(this.host)) {
      return;
    }
    const resolved: string = this.resolveImageUrl(rawUrl);
    if (resolved === '') {
      return;
    }
    const encoder: util.TextEncoder = new util.TextEncoder();
    if (encoder.encodeInto(resolved).byteLength / 1024 > 500) {
      return;
    }
    router.pushUrl({
      url: 'pages/BrowsePhotosPage',
      params: { 'photoUrlList': [resolved], 'startPosition': 0, 'extraOperation': 'none' } as Record<string, Object>
    });
  }

  /** 源码 new URL(new URL(base), str) 相对地址解析等价 */
  private resolveImageUrl(raw: string): string {
    if (UrlSecurityHelper.isSafeHttpUrl(raw)) {
      return raw;
    }
    if (raw.startsWith('//')) {
      return 'https:' + raw;
    }
    const pageUrl: string = this.host.currentUrl();
    if (pageUrl === '') {
      return '';
    }
    if (raw.startsWith('/')) {
      const hostEnd: number = pageUrl.indexOf('/', pageUrl.indexOf('//') + 2);
      return hostEnd < 0 ? pageUrl + raw : pageUrl.substring(0, hostEnd) + raw;
    }
    const lastSlash: number = pageUrl.lastIndexOf('/');
    const base: string = lastSlash > 0 ? pageUrl.substring(0, lastSlash + 1) : pageUrl;
    return base + raw;
  }

  /** CommonJsInteraction.onShareSuccess(:264) → widget.a 空 run(:28-36) */
  onShareSuccess(shareData: string): void {
    this.host.log('onShareSuccess ' + shareData);
  }

  /** X5CampusJsInteraction.jumpToWeChatApp(:323)/openBluetooth(:332)：Android 微信 SDK/蓝牙
   *  Intent 特有流程，内部实现未考证（b 类在 0x70a86dcaf000.dex 前段未展开），HAP 记录日志 */
  jumpToWeChatApp(p1: string, p2: string, p3: string): void {
    this.host.log('jumpToWeChatApp ' + p1 + ' ' + p2 + ' ' + p3 + ' (not wired)');
  }

  openBluetooth(): void {
    this.host.log('openBluetooth: Android bluetooth intent (not wired)');
  }

  /** CampusJsInteraction.openPictureChooser(:210)/X5CampusJsInteraction(:337)：权限(131) →
   *  widget.b 弹窗 相册/拍照 → 选图（相册固定上限 9，c.b.d.b.b(ctx,9)）→ uploadImages */
  openPictureChooser(maxCount: number): void {
    if (!bridgeHostAllowed(this.host)) {
      return;
    }
    promptAction.showDialog({
      title: '选择图片来源',
      buttons: [
        { text: '相册', color: '#1b68b6' },
        { text: '拍照', color: '#1b68b6' }
      ]
    })
      .then((res: promptAction.ShowDialogSuccessResponse): void => {
        if (res.index === 0) {
          this.pickFromGalleryAndUpload();
        } else if (res.index === 1) {
          this.pickFromCameraAndUpload();
        }
      })
      .catch((error: BusinessError): void => this.host.log('openPictureChooser dialog: ' + error.message));
  }

  /** 源码 59733 分支：SELECTED_PHOTOS（上限 9）→ uploadImages */
  private pickFromGalleryAndUpload(): void {
    const ctx: common.UIAbilityContext | undefined = this.host.appContext();
    if (ctx === undefined) {
      return;
    }
    const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
    const options: photoAccessHelper.PhotoSelectOptions = {
      MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE,
      maxSelectNumber: 9
    };
    picker.select(options)
      .then((result: photoAccessHelper.PhotoSelectResult): void => {
        const paths: string[] = [];
        for (const uri of result.photoUris) {
          const local: string = YbgInterfaceBridge.copyUriToCache(ctx, uri, 'h5pic');
          if (local !== '') {
            paths.push(local);
          }
        }
        this.uploadImages(paths);
      })
      .catch((error: BusinessError): void => this.host.log('pick gallery fail: ' + error.message));
  }

  /** 源码 requestCode 1 分支：ImageCaptureManager 拍照 → uploadImages */
  private async pickFromCameraAndUpload(): Promise<void> {
    const ctx: common.UIAbilityContext | undefined = this.host.appContext();
    if (ctx === undefined) {
      return;
    }
    try {
      const profile: cameraPicker.PickerProfile = {
        cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK
      };
      const result: cameraPicker.PickerResult =
        await cameraPicker.pick(ctx, [cameraPicker.PickerMediaType.PHOTO], profile);
      const local: string = YbgInterfaceBridge.copyUriToCache(ctx, result.resultUri, 'h5pic');
      if (local !== '') {
        this.uploadImages([local]);
      }
    } catch (error) {
      const be = error as BusinessError;
      this.host.log('pick camera fail: ' + be.message);
    }
  }

  /** 源码 CampusJsInteraction.uploadImages(:195) → WebViewModel.W0(:34-36)：POST_MULTIPART(PIC)
   *  → g 回调 code=="0" → urls 逗号拼接 → javascript:receiveImageUrl('<urls>')（c 类 :170 / f 类 :258）；
   *  失败 f 回调空实现 → 静默（保持源码行为，仅日志） */
  private uploadImages(paths: string[]): void {
    if (paths.length === 0) {
      return;
    }
    YbgInterfaceBridge.postPicMultipart(WEB_PIC_UPLOAD_URL, paths)
      .then((urls: string[]): void => {
        if (urls.length === 0) {
          this.host.log('uploadImages: server returned no urls');
          return;
        }
        this.host.loadJs("javascript:receiveImageUrl('" + urls.join(',') + "')");
      })
      .catch((error: BusinessError): void => this.host.log('uploadImages fail: ' + error.message));
  }

  /** X5CommonJsInteraction.saveBase64FromBlobData(:329)：分块 base64 聚合（按 index 排序拼接，
   *  5s 无新块清空，constant a.r=5000）→ 自 ";base64," 截取解码落盘 → r.n 打开（a 类） */
  saveBase64FromBlobData(chunk: string, index: number, total: number, fileName: string): void {
    if (!bridgeHostAllowed(this.host)) {
      return;
    }
    const now: number = Date.now();
    if (now - this.lastBlobTime > 5000) {
      this.blobChunks.clear();
    }
    this.lastBlobTime = now;
    this.blobChunks.set(index, chunk);
    if (this.blobChunks.size < total) {
      return;
    }
    const keys: number[] = [];
    this.blobChunks.forEach((_value: string, key: number): void => {
      keys.push(key);
    });
    keys.sort((a: number, b: number): number => a - b);
    let merged: string = '';
    for (const k of keys) {
      const part: string | undefined = this.blobChunks.get(k);
      merged += part === undefined ? '' : part;
    }
    this.blobChunks.clear();
    const base64Start: number = merged.indexOf(';base64,');
    const payload: string = base64Start >= 0 ? merged.substring(base64Start + 8) : merged;
    this.writeBlobFile(payload, fileName);
  }

  /** 源码 g.d(base64→文件) + a 类 r.n 打开 → HAP 落 cacheDir + FilePreviewHelper 预览 */
  private writeBlobFile(payload: string, fileName: string): void {
    const ctx: common.UIAbilityContext | undefined = this.host.appContext();
    if (ctx === undefined || payload === '') {
      return;
    }
    try {
      const safeName: string = UrlSecurityHelper.sanitizeFileName(fileName, 'blob_download');
      const target: string = ctx.cacheDir + '/' + safeName;
      const bytes: Uint8Array = new util.Base64Helper().decodeSync(payload);
      const file: fs.File = fs.openSync(target, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, bytes.buffer as ArrayBuffer, { length: bytes.byteLength });
      } finally {
        fs.closeSync(file);
      }
      FilePreviewHelper.openLocalFilePreview(ctx, target, safeName)
        .then((res: FilePreviewResult): void => {
          if (!res.success) {
            this.host.toast(res.message);
          }
        })
        .catch((error: BusinessError): void => this.host.log('blob open fail: ' + error.message));
    } catch (error) {
      const be = error as BusinessError;
      this.host.log('saveBase64FromBlobData fail: ' + be.message);
    }
  }

  /** media uri → 沙箱 cache 文件（MeetingReportEditPage.copyUriToCache 同款，fs 需真实路径） */
  private static copyUriToCache(ctx: common.UIAbilityContext, uri: string, prefix: string): string {
    if (uri === '') {
      return '';
    }
    try {
      const target: string = ctx.cacheDir + '/' + prefix + '_' + Date.now() + '_' +
        String(Math.floor(Math.random() * 9000) + 1000) + '.jpg';
      const src: fs.File = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      try {
        const dst: fs.File = fs.openSync(target, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE);
        try {
          fs.copyFileSync(src.fd, dst.fd);
        } finally {
          fs.closeSync(dst);
        }
      } finally {
        fs.closeSync(src);
      }
      return target;
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('WebJsBridge copy fail: ' + be.message);
      return '';
    }
  }

  /** 源码 WebViewModel.W0 → baseapp netutil.e.f(url, files)：POST_MULTIPART，文件 part
   *  keyName="PIC"（WebViewPImpl.i(:119) SubmitFileBean.setKeyName("PIC")） */
  private static appendPicPart(parts: Uint8Array[], encoder: util.TextEncoder,
    boundary: string, uri: string): void {
    const rawName: string = uri.substring(uri.lastIndexOf('/') + 1);
    const fileName: string = UrlSecurityHelper.sanitizeFileName(rawName, 'h5pic');
    const stat: fs.Stat = fs.statSync(uri);
    const maxFileBytes: number = 50 * 1024 * 1024;
    if (stat.size <= 0 || stat.size > maxFileBytes) {
      throw new Error('上传文件大小超出安全限制: ' + String(stat.size));
    }
    const file: fs.File = fs.openSync(uri, fs.OpenMode.READ_ONLY);
    try {
      const buf: ArrayBuffer = new ArrayBuffer(stat.size);
      fs.readSync(file.fd, buf);
      const ext: string = fileName.lastIndexOf('.') >= 0 ?
        fileName.substring(fileName.lastIndexOf('.') + 1).toLowerCase() : 'jpg';
      const mime: string = ext === 'png' ? 'image/png' : 'image/jpeg';
      parts.push(encoder.encodeInto('--' + boundary + '\r\n'));
      parts.push(encoder.encodeInto('Content-Disposition: form-data; name="PIC"; filename="' + fileName + '"\r\n'));
      parts.push(encoder.encodeInto('Content-Type: ' + mime + '\r\n\r\n'));
      parts.push(new Uint8Array(buf));
      parts.push(encoder.encodeInto('\r\n'));
    } finally {
      fs.closeSync(file);
    }
  }

  private static concatBytes(parts: Uint8Array[]): Uint8Array {
    let total: number = 0;
    for (const p of parts) {
      total += p.length;
    }
    const out: Uint8Array = new Uint8Array(total);
    let offset: number = 0;
    for (const p of parts) {
      out.set(p, offset);
      offset += p.length;
    }
    return out;
  }

  /** 明文 7 字段 AT（与 HttpClient.plainAccessToken 同构；该私有方法跨文件不可复用，禁改共享层） */
  private static plainAccessToken(): string {
    const token: Record<string, string> = {
      'clientVersion': Constants.CLIENT_VERSION,
      'deviceId': Constants.DEVICE_ID,
      'deviceModel': Constants.DEVICE_MODEL,
      'sessionKey': LoginSession.sessionKey === '' ? Constants.SESSION_KEY : LoginSession.sessionKey,
      'userId': LoginSession.userId,
      'userType': LoginSession.userType === '' ? '1' : LoginSession.userType,
      'xxdm': LoginSession.schoolId === '' ? 'sdmu' : LoginSession.schoolId
    };
    return JSON.stringify(token);
  }

  /** 上传请求（头 = baseapp netutil.e.g()：Access-Token=明文7字段 + Unique-Code=onlyCode，无 AppType） */
  private static async postPicMultipart(url: string, filePaths: string[]): Promise<string[]> {
    const client: http.HttpRequest = http.createHttp();
    try {
      const boundary: string = '----WebKitFormBoundary' + Date.now();
      const parts: Uint8Array[] = [];
      const encoder: util.TextEncoder = new util.TextEncoder();
      for (const path of filePaths) {
        YbgInterfaceBridge.appendPicPart(parts, encoder, boundary, path);
      }
      parts.push(encoder.encodeInto('--' + boundary + '--\r\n'));
      const body: ArrayBuffer = YbgInterfaceBridge.concatBytes(parts).buffer as ArrayBuffer;
      const header: Record<string, string> = {
        'Content-Type': 'multipart/form-data; boundary=' + boundary,
        'Access-Token': YbgInterfaceBridge.plainAccessToken(),
        'Unique-Code': LoginSession.onlyCode === '' ? Constants.UNIQUE_CODE : LoginSession.onlyCode
      };
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.POST,
        header: header,
        extraData: body,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 15000,
        readTimeout: 60000
      };
      const response: http.HttpResponse = await client.request(url, options);
      if (response.responseCode !== 200) {
        ApiService.logError('WebJsBridge upload HTTP ' + response.responseCode);
        return [];
      }
      return YbgInterfaceBridge.parseUploadUrls(response.result as string);
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('WebJsBridge upload fail: ' + be.message);
      return [];
    } finally {
      client.destroy();
    }
  }

  /** 响应 {code,message,data:[url,...]}（HttpDataListResultCallBack.h(:28-50) 解析 data JSON 数组） */
  private static parseUploadUrls(raw: string): string[] {
    const urls: string[] = [];
    try {
      const parsed: Object = JSON.parse(raw);
      if (parsed !== null && typeof parsed === 'object') {
        const rec = parsed as Record<string, Object>;
        const codeObj: Object = rec['code'];
        if (typeof codeObj === 'number' && (codeObj as number) === 0) {
          urls.push(...YbgInterfaceBridge.pickUrlList(rec));
        } else if (typeof codeObj === 'string' && (codeObj as string).trim() === '0') {
          urls.push(...YbgInterfaceBridge.pickUrlList(rec));
        }
      }
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('WebJsBridge upload parse fail: ' + be.message);
    }
    return urls;
  }

  private static pickUrlList(rec: Record<string, Object>): string[] {
    const urls: string[] = [];
    if (Array.isArray(rec['data'])) {
      for (const one of rec['data'] as Object[]) {
        if (typeof one === 'string') {
          urls.push(one as string);
        }
      }
    }
    return urls;
  }
}

/** webviewImpl/WebViewActivity$2$a：clearHistory 重载(:296-300) → B2()(:167-181) 重载当前 URL */
export class WebViewJsInterfaceBridge extends YbgInterfaceBridge {
  clearHistory(): void {
    if (!bridgeHostAllowed(this.host)) {
      return;
    }
    this.host.reloadWithAuth();
  }
}

/**
 * ybgLightApp 桥 — LocateJsInteration/X5LocateJsInteration 全集（X5LightActivity$13 覆盖真实行为，
 * LightActivity$3/webviewImpl LightAppActivity$2 同族；NewsFragment$6 已由 NewsPage 实现）。
 */
export class YbgLightAppBridge {
  private host: WebBridgeHost;

  constructor(host: WebBridgeHost) {
    this.host = host;
  }

  /** X5LocateJsInteration.JsUpdateBadgeNum(:90)：空实现（EventBus 18 主界面角标，HAP 宿主未接） */
  JsUpdateBadgeNum(): void {
    this.host.log('JsUpdateBadgeNum (no-op)');
  }

  /** X5LightActivity$13.clickOnAndroid(:497)/clickOnAndroidSystem(:508)：定位 → funFromjs 回调
   *  （APK 此两方法直调宿主 b2() 不经 processJSRunnable，无 URL 校验，保真） */
  clickOnAndroid(): void {
    this.locateAndCallback();
  }

  clickOnAndroidSystem(): void {
    this.locateAndCallback();
  }

  /** 权限 → 系统定位（NewsPage.fetchLocation 同款 HAP 等价通道） */
  private locateAndCallback(): void {
    const ctx: common.UIAbilityContext | undefined = this.host.appContext();
    if (ctx === undefined) {
      return;
    }
    const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
    atManager.requestPermissionsFromUser(ctx,
      ['ohos.permission.LOCATION', 'ohos.permission.APPROXIMATELY_LOCATION'])
      .then((result: PermissionRequestResult): void => {
        if (result.authResults.length > 0 && result.authResults[0] === 0) {
          this.getCurrentLocation();
        } else {
          this.host.toast('获取经纬度出错，请重试');
        }
      })
      .catch((error: BusinessError): void => {
        this.host.log('locate perm fail: ' + error.message);
        this.host.toast('获取经纬度出错，请重试');
      });
  }

  private getCurrentLocation(): void {
    geoLocationManager.getCurrentLocation()
      .then((loc: geoLocationManager.Location): void => {
        this.reverseGeocode(loc.latitude, loc.longitude);
      })
      .catch((error: BusinessError): void => {
        // 源码 LightAppActivity$2$b$b$f(:229) 定位失败 m("获取经纬度出错，请重试")（NewsPage 同约定）
        this.host.log('locate fail: ' + error.message);
        this.host.toast('获取经纬度出错，请重试');
      });
  }

  /** 源码高德逆地理 → HAP getAddressesFromLocation 等价（NewsPage.reverseGeocode 同先例） */
  private reverseGeocode(lat: number, lng: number): void {
    const req: geoLocationManager.ReverseGeoCodeRequest = { latitude: lat, longitude: lng, maxItems: 1 };
    geoLocationManager.getAddressesFromLocation(req)
      .then((addrs: Array<geoLocationManager.GeoAddress>): void => {
        let addr: string = '';
        if (addrs.length > 0 && addrs[0].placeName !== undefined && addrs[0].placeName !== '') {
          addr = addrs[0].placeName as string;
        } else if (addrs.length > 0 && addrs[0].descriptions !== undefined &&
          addrs[0].descriptions.length > 0) {
          addr = addrs[0].descriptions[0];
        }
        this.postFunFromjs(addr, lat, lng);
      })
      .catch((error: BusinessError): void => {
        // 源码逆地理失败仍按空地址回调（NewsPage 同款保真）
        this.host.log('geocode fail: ' + error.message);
        this.postFunFromjs('', lat, lng);
      });
  }

  /** 源码 X5LightActivity$13$c$a RunnableC0361a(:248)/LightAppActivity$2(:117)：
   *  funFromjs('%s','%f','%f','%s','%s') = (地址, 纬度, 经度, 设备标识, LocationEntity JSON) */
  private postFunFromjs(addr: string, lat: number, lng: number): void {
    const entity: Record<string, Object> = {
      'addr': addr, 'area': '', 'city': '', 'country': '',
      'latitude': lat, 'longitude': lng, 'province': ''
    };
    const js: string = "javascript:funFromjs('" + addr + "','" + lat.toFixed(6) + "','" +
      lng.toFixed(6) + "','" + Constants.DEVICE_ID + "','" + JSON.stringify(entity) + "')";
    this.host.loadJs(js);
  }

  /** X5LightActivity$13.closeWindow(:514)：finish 宿主页 */
  closeWindow(): void {
    this.host.goBack();
  }

  /** X5LightActivity$13.signInSuccess(:609) → X5JSUtil.processJSRunnable(e 类)：宿主校验后 finish */
  signInSuccess(): void {
    if (!bridgeHostAllowed(this.host)) {
      return;
    }
    this.host.goBack();
  }

  /** X5LightActivity$13.commitShare(:520)：m.a("commitShare", str) 日志 */
  commitShare(shareData: string): void {
    this.host.log('commitShare ' + shareData);
  }

  /** X5LocateJsInteration.getAppName(:110)/getSchoolName(:114)/getUpdateTime(:118)/getValidTime(:122)：
   *  空实现（X5LightActivity$13 未覆盖） */
  getAppName(): void {
  }

  getSchoolName(): void {
  }

  getUpdateTime(): void {
  }

  getValidTime(): void {
  }

  /** X5LightActivity$13.getWifiInfo(:526)：WiFi 信息 WifiInfoBean{bssid,ssid}.toJson(:7-34)
   *  → returnWifiInfo('<json>')；未连 WiFi（无 SSID/BSSID）→ returnWifiInfo('')（:200-203） */
  getWifiInfo(): void {
    wifiManager.getLinkedInfo()
      .then((info: wifiManager.WifiLinkedInfo): void => {
        const ssid: string = info.ssid.replace(/"/g, '');
        const bssid: string = info.bssid || '';
        if (ssid === '' || bssid === '') {
          this.host.loadJs("javascript:returnWifiInfo('')");
          return;
        }
        const bean: Record<string, string> = { 'bssid': bssid, 'ssid': ssid };
        this.host.loadJs("javascript:returnWifiInfo('" + JSON.stringify(bean) + "')");
      })
      .catch((error: BusinessError): void => {
        this.host.log('getWifiInfo fail: ' + error.message);
        this.host.loadJs("javascript:returnWifiInfo('')");
      });
  }

  /** X5LightActivity$13.onFullScreenChange(:532)：横竖屏由 Web 视频全屏原生处理，日志保真 */
  onFullScreenChange(mode: string): void {
    this.host.log('onFullScreenChange ' + mode);
  }

  /** X5LightActivity$13.openBrowser(:558)：ACTION_VIEW 外部浏览器 */
  openBrowser(url: string): void {
    if (!UrlSecurityHelper.isSafeHttpUrl(url)) {
      return;
    }
    const ctx: common.UIAbilityContext | undefined = this.host.appContext();
    if (ctx === undefined) {
      return;
    }
    const want: Want = { action: 'ohos.want.action.viewData', uri: url };
    ctx.startAbility(want)
      .catch((error: BusinessError): void => this.host.log('openBrowser fail: ' + error.message));
  }

  /** X5LightActivity$13.record(:567)/recordStart(:579)/recordEnd(:573)：MediaRecorder/RECORD_SOUND
   *  Android 特有流程，HAP 记录日志（NewsPage 同先例） */
  record(): void {
    this.host.log('record: RECORD_SOUND intent (not wired)');
  }

  recordStart(): void {
    this.host.log('recordStart: MediaRecorder start (not wired)');
  }

  recordEnd(): void {
    this.host.log('recordEnd: audio base64 callback (not wired)');
  }

  /** X5LightActivity$13.refreshHomepage(:585)：EventBus 58 主页刷新，HAP 宿主未接 */
  refreshHomepage(): void {
    this.host.log('refreshHomepage: EventBus 58 (host not wired)');
  }

  /** X5LightActivity$13.selectPicture(:597)/selectVideo(:603)/selectFile(:591)：Android GET_CONTENT
   *  文件选择器特有流程，HAP 记录日志（NewsPage 同先例） */
  selectPicture(): void {
    this.host.log('selectPicture: GET_CONTENT image (not wired)');
  }

  selectVideo(): void {
    this.host.log('selectVideo: GET_CONTENT audio/video (not wired)');
  }

  selectFile(): void {
    this.host.log('selectFile: GET_CONTENT application (not wired)');
  }

  /** X5LocateJsInteration.startRecognize(:170)/stopRecognize(:179)：腾讯云 ASR SDK 特有流程，
   *  HAP 语音输入由 SpeechInputHelper 于搜索页落地（task-15），H5 桥侧暂不接避免跨任务耦合 */
  startRecognize(): void {
    this.host.log('startRecognize: TxAi ASR (not wired)');
  }

  stopRecognize(): void {
    this.host.log('stopRecognize: TxAi ASR (not wired)');
  }
}

/** jsInteraction/a.java DownloadFileJsInteraction（X5LightActivity:2217 注册名 "downloadFile"） */
export class DownloadFileBridge {
  private host: WebBridgeHost;

  constructor(host: WebBridgeHost) {
    this.host = host;
  }

  /** downloadFile(:101)：参数1=目标文件名（d.g=externalCacheDir/todo 下，:102）、参数2=下载 URL；
   *  下载后 r.n 打开(:86-91)（该打开步骤经 processJSRunnable 校验）→ HAP 等价
   *  FilePreviewHelper.downloadAndPreview(cacheDir/todo) */
  downloadFile(fileName: string, url: string): void {
    if (!bridgeHostAllowed(this.host)) {
      return;
    }
    const ctx: common.UIAbilityContext | undefined = this.host.appContext();
    if (ctx === undefined || fileName === '' || !UrlSecurityHelper.isSafeHttpUrl(url)) {
      return;
    }
    FilePreviewHelper.downloadAndPreview(ctx, url, fileName, 'todo')
      .then((res: FilePreviewResult): void => {
        if (!res.success) {
          this.host.toast(res.message === '' ? '文件不支持预览' : res.message);
        }
      })
      .catch((error: BusinessError): void => this.host.log('downloadFile fail: ' + error.message));
  }
}
