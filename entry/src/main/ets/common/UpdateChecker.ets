import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { bundleManager } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

/** GitHub Release 更新信息（HAP 自建，无 APK 对应源码） */
export class GithubReleaseInfo {
  /** API 正常返回合法 release（仓库已建且已发布 Release） */
  available: boolean = false;
  /** 远端版本新于本地 */
  hasUpdate: boolean = false;
  /** Release tag_name（如 v3.4.0） */
  latestVersion: string = '';
  /** Release 说明（body，可为空） */
  releaseNotes: string = '';
  /** Release 页面地址（浏览器打开） */
  releasePageUrl: string = '';
  /** assets 中 .hap 安装包直链（无则空串） */
  hapAssetUrl: string = '';
}

/**
 * 检查更新数据层 — 更新源 GitHub Releases。
 * 【单点配置】仓库改名/迁移只改 GITHUB_OWNER / GITHUB_REPO 两行；当前仓库
 * Alanine-gH/sdmuApplication（2027-01-02 修正：原 Hokit 占位 404，实际远端为 Alanine-gH）。
 * 【请求】GET api.github.com/.../releases/latest（GitHub API 强制要求 User-Agent 头）。
 * 【降级】非 200（含 404 仓库未建/未发 Release、403 限流）与网络异常统一 available=false，
 *  UI 层按"暂未获取到更新信息"如实提示。
 * 【对比】tag_name（v3.4.0）与本地 versionName（3.4.0）去 v 前缀后逐段数值比较。
 */
export class UpdateChecker {
  private static readonly GITHUB_OWNER: string = 'Alanine-gH';
  private static readonly GITHUB_REPO: string = 'sdmuApplication';
  private static readonly API_URL: string = 'https://api.github.com/repos/'
    + UpdateChecker.GITHUB_OWNER + '/' + UpdateChecker.GITHUB_REPO + '/releases/latest';
  static readonly RELEASE_PAGE_URL: string = 'https://github.com/'
    + UpdateChecker.GITHUB_OWNER + '/' + UpdateChecker.GITHUB_REPO + '/releases/latest';

  /** 检查入口：任何失败路径都返回 available=false 的结果对象，不抛异常 */
  static async check(): Promise<GithubReleaseInfo> {
    const result: GithubReleaseInfo = new GithubReleaseInfo();
    result.releasePageUrl = UpdateChecker.RELEASE_PAGE_URL;
    const localVersion: string = UpdateChecker.localVersion();
    if (localVersion === '') {
      return result;
    }
    const body: string = await UpdateChecker.fetchLatestReleaseJson();
    if (body === '') {
      return result;
    }
    return UpdateChecker.parseRelease(body, localVersion, result);
  }

  private static localVersion(): string {
    try {
      const info: bundleManager.BundleInfo =
        bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      return info.versionName;
    } catch (error) {
      UpdateChecker.log('localVersion fail: ' + error.message);
      return '';
    }
  }

  /** GET latest release；非 200（含 404 仓库未建）与异常统一返回空串 */
  private static async fetchLatestReleaseJson(): Promise<string> {
    const client: http.HttpRequest = http.createHttp();
    try {
      const resp = await client.request(UpdateChecker.API_URL, {
        method: http.RequestMethod.GET,
        header: {
          'User-Agent': 'SDMU-Campus-HAP-UpdateChecker',
          'Accept': 'application/vnd.github+json'
        },
        connectTimeout: 10000,
        readTimeout: 10000
      });
      if (resp.responseCode !== 200) {
        UpdateChecker.log('HTTP ' + resp.responseCode);
        return '';
      }
      if (typeof resp.result !== 'string') {
        return '';
      }
      return resp.result;
    } catch (error) {
      UpdateChecker.log('request fail: ' + error.message);
      return '';
    } finally {
      client.destroy();
    }
  }

  private static parseRelease(body: string, localVersion: string, result: GithubReleaseInfo): GithubReleaseInfo {
    let release: Record<string, Object>;
    try {
      release = JSON.parse(body) as Record<string, Object>;
    } catch (error) {
      UpdateChecker.log('parse fail: ' + error.message);
      return result;
    }
    const tag: Object = release['tag_name'];
    if (typeof tag !== 'string' || (tag as string) === '') {
      return result;
    }
    result.available = true;
    result.latestVersion = tag as string;
    result.releaseNotes = UpdateChecker.pickStr(release, 'body');
    result.releasePageUrl = UpdateChecker.pickStr(release, 'html_url');
    if (result.releasePageUrl === '') {
      result.releasePageUrl = UpdateChecker.RELEASE_PAGE_URL;
    }
    result.hapAssetUrl = UpdateChecker.hapAssetUrl(release);
    result.hasUpdate = UpdateChecker.isNewer(result.latestVersion, localVersion);
    return result;
  }

  /** assets 数组中找首个 .hap 安装包的 browser_download_url */
  private static hapAssetUrl(release: Record<string, Object>): string {
    const raw: Object = release['assets'];
    if (typeof raw !== 'object' || raw === null) {
      return '';
    }
    const list = raw as Array<Object>;
    for (const item of list) {
      const asset = item as Record<string, Object>;
      const name: string = UpdateChecker.pickStr(asset, 'name');
      const url: string = UpdateChecker.pickStr(asset, 'browser_download_url');
      if (name !== '' && url !== '' && name.toLowerCase().endsWith('.hap')) {
        return url;
      }
    }
    return '';
  }

  private static pickStr(rec: Record<string, Object>, key: string): string {
    const v: Object = rec[key];
    return typeof v === 'string' ? (v as string) : '';
  }

  /** 逐段数值比较：v3.10.0 > v3.9.1；无法解析的段按 0 */
  private static isNewer(remote: string, local: string): boolean {
    const r: number[] = UpdateChecker.segments(remote);
    const l: number[] = UpdateChecker.segments(local);
    const n: number = Math.max(r.length, l.length);
    for (let i = 0; i < n; i++) {
      const rv: number = i < r.length ? r[i] : 0;
      const lv: number = i < l.length ? l[i] : 0;
      if (rv !== lv) {
        return rv > lv;
      }
    }
    return false;
  }

  private static segments(v: string): number[] {
    const parts: string[] = v.trim().replace(/^v/i, '').split('.');
    const nums: number[] = [];
    for (const p of parts) {
      const n = Number(p);
      nums.push(Number.isNaN(n) ? 0 : Math.floor(n));
    }
    return nums;
  }

  private static log(msg: string): void {
    hilog.error(0x0000, 'UpdateChecker', '%{public}s', msg);
  }
}
