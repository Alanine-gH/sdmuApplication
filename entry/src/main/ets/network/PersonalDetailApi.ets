import { util } from '@kit.ArkTS';
import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import fs from '@ohos.file.fs';
import { ApiResponse } from '../model/ResponseModel';
import { HttpClient } from './HttpClient';
import { CryptoUtil } from './CryptoUtil';
import { LoginSession } from './LoginSession';
import { Constants } from '../data/Constants';
import { UrlSecurityHelper } from '../common/UrlSecurityHelper';

/** 头像上传响应实体 — 1:1 对应 APK AvatarEntity（com.lysoft.android.report.mobile_campus.module.launch.entity.AvatarEntity，仅 uuid） */
export class AvatarEntity {
  uuid: string = '';
}

interface ApiRawData {
  code: Object;
  message: string;
  data: Object;
}

/**
 * 我的资料 · 头像上传数据层（只读复用 HttpClient/CryptoUtil/LoginSession，不改共享 Api/ApiService/HttpClient）。
 *
 * 源码证据链（PersonalDetailNewActivity.f3 / onActivityResult 59732 → module/c/j/e.d → module/b/g/j）：
 *  1) O0 → V0（module/b/g/j.O0/V0）：POST {校内域}/mobileapi_ydxy/api/user/updateAvatar
 *     · URL 工厂 module/b/a.g("updateAvatar") = d.c() + "/" + mobileapi_ydxy + "/api/user/updateAvatar"
 *       （d.c()=SchoolEntityUtils.serverUrl；与 Android 端同源的校内域）。
 *     · e.f(url, files) = POST_MULTIPART + m(true) 加密通道（netutil/f.s()）：
 *       表单参数 f13171d={defaultIcon:""} 整体 JSON → AES → 仅一个 form part "data"；
 *       文件 SubmitFileBean keyName="pic"、filename=压缩图名；
 *       请求头 = 加密 Access-Token + Unique-Code + AppType=ydxy（无额外 xxdm）。
 *     · 响应 data AES 解密后 JSON = AvatarEntity；仅本路结果回传页面（h 回调 uuid 非空 → 更新头像）。
 *  2) e → syncUserInfoToLy（module/c/i/f.T0 + module/c/a.g("getValues")）：
 *     · GET {校内域}/mobileapi_ydxy/open/common/getValues?app_key=syncUserInfoToLy
 *       （e.b 构造 + bVar.j=false：明文通道，明文 Access-Token JSON + Unique-Code=onlyCode，无 AppType，响应 data 明文）。
 *     · 回调 b.g：data=="1" 才把压缩图再传连乙 W0。
 *  3) W0：POST https://www.yibaogao.com/mobileapi/campus/user/updateAvatar（连乙域 d.b()=lianyi_url_release）
 *     · 同款加密 multipart（data + pic），额外明文请求头 xxdm=schoolId（f13170c.put("xxdm", ...)）；
 *     · 回调 b 为空实现 → fire-and-forget，失败不影响页面主上传结果。
 *
 * 说明：图片压缩 i.m(path, imageDir, 150KB) 与裁剪由页面用 ImageKit 完成后传入本地 JPEG 路径。
 */
export class PersonalDetailApi {
  /** 校内更新头像路径（源码 module/b/a.g("updateAvatar")，e.f + m(true) 加密 multipart） */
  private static readonly SCHOOL_AVATAR_UPDATE: string = '/mobileapi_ydxy/api/user/updateAvatar';
  /** 连乙同步查询（源码 module/c/a.g("getValues") → /mobileapi_ydxy/open/common/getValues） */
  private static readonly GET_VALUES_PATH: string = '/mobileapi_ydxy/open/common/getValues';
  private static readonly SYNC_APP_KEY: string = 'syncUserInfoToLy';
  /** 连乙域更新头像完整 URL（源码 d.b() + "/mobileapi/campus/user/updateAvatar"） */
  private static readonly LIANYI_AVATAR_UPDATE: string = 'https://www.yibaogao.com/mobileapi/campus/user/updateAvatar';
  private static readonly PIC_KEY: string = 'pic';
  private static readonly MAX_FILE_BYTES: number = 50 * 1024 * 1024;
  private static readonly USER_AGENT: string =
    'Dalvik/2.1.0 (Linux; U; Android 14; 25060RK16C Build/UQ1A.240205.11101510)';

  /**
   * 源码 V0/UploadAvatar（校内域）：POST_MULTIPART 加密上传 pic → AvatarEntity。
   * 复用 HttpClient.bizMultipartPost（其实现即 netutil/f.s() POST_MULTIPART：data=密文 + pic 文件 + 加密 AT/UC/AppType）。
   */
  static async uploadAvatarToSchool(filePath: string): Promise<ApiResponse<AvatarEntity>> {
    try {
      const formFields: Record<string, string> = { 'defaultIcon': '' };
      const response: ApiResponse<Object> = await HttpClient.bizMultipartPost(
        PersonalDetailApi.SCHOOL_AVATAR_UPDATE, formFields, [filePath], PersonalDetailApi.PIC_KEY);
      if (response.code === 0) {
        return new ApiResponse<AvatarEntity>(0, response.message, PersonalDetailApi.parseAvatar(response.data));
      }
      return new ApiResponse<AvatarEntity>(response.code, response.message, new AvatarEntity());
    } catch (error) {
      const be = error as BusinessError;
      CryptoUtil.log('uploadAvatarToSchool fail code=' + be.code + ' msg=' + be.message);
      return new ApiResponse<AvatarEntity>(-1, '头像上传失败', new AvatarEntity());
    }
  }

  /**
   * 源码 module/b/g/j.e：syncUserInfoToLy 连乙同步。
   * 先 getValues 明文 GET 查询（j=false 通道）；data=="1" 时再上传连乙 updateAvatar（W0）。
   * 源码回调 b 无 UI 处理 → 本方法吞掉全部失败仅记日志，不阻断校内主上传。
   */
  static async syncUserInfoToLy(filePath: string): Promise<void> {
    try {
      const params: Record<string, string> = { 'app_key': PersonalDetailApi.SYNC_APP_KEY };
      const gate: ApiResponse<Object> = await HttpClient.plainBizGet(PersonalDetailApi.GET_VALUES_PATH, params);
      // 回调 b.g：if ("1".equals(str3)) → W0（str3 即明文 data）
      if (gate.code !== 0 || String(gate.data) !== '1') {
        return;
      }
      await PersonalDetailApi.uploadAvatarToLianyi(filePath);
    } catch (error) {
      const be = error as BusinessError;
      CryptoUtil.log('syncUserInfoToLy fail code=' + be.code + ' msg=' + be.message);
    }
  }

  /** 源码 W0：连乙域加密 multipart POST（data=AES({defaultIcon:""}) + pic + 明文 xxdm 头） */
  private static async uploadAvatarToLianyi(filePath: string): Promise<ApiResponse<Object>> {
    const client: http.HttpRequest = http.createHttp();
    try {
      const boundary: string = '----WebKitFormBoundary' + Date.now();
      const body: ArrayBuffer = PersonalDetailApi.buildAvatarBody(boundary, filePath);
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.POST,
        header: await PersonalDetailApi.buildLianyiHeaders(boundary),
        extraData: body,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 15000,
        readTimeout: 50000
      };
      const response: http.HttpResponse = await client.request(PersonalDetailApi.LIANYI_AVATAR_UPDATE, options);
      if (response.responseCode === 200) {
        return await PersonalDetailApi.parseEncryptedResponse(response.result as string);
      }
      return new ApiResponse<Object>(-1, 'HTTP ' + response.responseCode + ' @lianyiAvatar', new Object());
    } catch (error) {
      const be = error as BusinessError;
      CryptoUtil.log('uploadAvatarToLianyi fail code=' + be.code + ' msg=' + be.message);
      return new ApiResponse<Object>(-1, '连乙头像同步失败: ' + be.message, new Object());
    } finally {
      client.destroy();
    }
  }

  /** 连乙 W0 请求头：加密 AT + Unique-Code + AppType + 额外明文 xxdm=schoolId（源码 f13170c.put("xxdm")） */
  private static async buildLianyiHeaders(boundary: string): Promise<Record<string, string>> {
    const atEnc: string = await HttpClient.buildEncryptedAccessToken();
    const header: Record<string, string> = {
      'Content-Type': 'multipart/form-data; boundary=' + boundary,
      'Access-Token': atEnc,
      'Unique-Code': LoginSession.onlyCode === '' ? Constants.UNIQUE_CODE : LoginSession.onlyCode,
      'AppType': Constants.APP_TYPE,
      'xxdm': LoginSession.schoolId === '' ? 'sdmu' : LoginSession.schoolId,
      'User-Agent': PersonalDetailApi.USER_AGENT
    };
    return header;
  }

  /** 组包：data 字段（AES(JSON{defaultIcon:""})） + 文件 part pic + 结束 boundary（netutil/f.s + impl.k case 7） */
  private static buildAvatarBody(boundary: string, filePath: string): ArrayBuffer {
    const parts: Uint8Array[] = [];
    const encoder: util.TextEncoder = new util.TextEncoder();
    const payloadEnc: string = CryptoUtil.encryptAES(JSON.stringify({ 'defaultIcon': '' }), LoginSession.aesKey);
    parts.push(encoder.encodeInto('--' + boundary + '\r\n'));
    parts.push(encoder.encodeInto('Content-Disposition: form-data; name="data"\r\n\r\n'));
    parts.push(encoder.encodeInto(payloadEnc + '\r\n'));
    PersonalDetailApi.appendAvatarFilePart(parts, encoder, boundary, filePath);
    parts.push(encoder.encodeInto('--' + boundary + '--\r\n'));
    return PersonalDetailApi.concatBytes(parts).buffer as ArrayBuffer;
  }

  /** 文件 part：keyName=pic、filename=压缩图名（源码 SubmitFileBean.setKeyName("pic")） */
  private static appendAvatarFilePart(parts: Uint8Array[], encoder: util.TextEncoder,
    boundary: string, filePath: string): void {
    const rawName: string = filePath.substring(filePath.lastIndexOf('/') + 1);
    const fileName: string = UrlSecurityHelper.sanitizeFileName(rawName, 'pic.jpg');
    const keyName: string = UrlSecurityHelper.sanitizeMultipartToken(PersonalDetailApi.PIC_KEY) || 'pic';
    const stat: fs.Stat = fs.statSync(filePath);
    if (stat.size <= 0 || stat.size > PersonalDetailApi.MAX_FILE_BYTES) {
      throw new Error('头像文件大小超出安全限制: ' + String(stat.size));
    }
    const file: fs.File = fs.openSync(filePath, fs.OpenMode.READ_ONLY);
    try {
      const buf: ArrayBuffer = new ArrayBuffer(stat.size);
      fs.readSync(file.fd, buf);
      const mime: string = fileName.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
      parts.push(encoder.encodeInto('--' + boundary + '\r\n'));
      parts.push(encoder.encodeInto('Content-Disposition: form-data; name="' + keyName +
        '"; filename="' + fileName + '"\r\n'));
      parts.push(encoder.encodeInto('Content-Type: ' + mime + '\r\n\r\n'));
      parts.push(new Uint8Array(buf));
      parts.push(encoder.encodeInto('\r\n'));
    } finally {
      fs.closeSync(file);
    }
  }

  private static concatBytes(parts: Uint8Array[]): Uint8Array {
    let total: number = 0;
    for (const part of parts) {
      total += part.length;
    }
    const out: Uint8Array = new Uint8Array(total);
    let offset: number = 0;
    for (const part of parts) {
      out.set(part, offset);
      offset += part.length;
    }
    return out;
  }

  /** 加密通道响应（NetUtils.y：j=true 且 code=="0" → data AES 解密后返回明文串） */
  private static async parseEncryptedResponse(text: string): Promise<ApiResponse<Object>> {
    const raw: ApiRawData = JSON.parse(text) as ApiRawData;
    const code: number = HttpClient.normalizeCode(raw.code);
    const dataStr: string = typeof raw.data === 'string' ? raw.data as string : '';
    if (code === 0 && dataStr !== '') {
      const plain: string = await HttpClient.decryptData(dataStr);
      return new ApiResponse<Object>(0, raw.message, plain as Object);
    }
    return new ApiResponse<Object>(code, raw.message, raw.data);
  }

  /** 响应 data → AvatarEntity（源码 k.c().j(str, AvatarEntity.class)：Gson 按字段名 uuid 映射） */
  private static parseAvatar(data: Object): AvatarEntity {
    const entity: AvatarEntity = new AvatarEntity();
    let rec: Record<string, Object> | null = null;
    if (typeof data === 'string') {
      const text: string = data as string;
      if (text !== '') {
        rec = JSON.parse(text) as Record<string, Object>;
      }
    } else if (data !== null && data !== undefined && typeof data === 'object') {
      rec = data as Record<string, Object>;
    }
    if (rec !== null) {
      const uuid: Object | undefined = rec['uuid'];
      if (typeof uuid === 'string') {
        entity.uuid = uuid as string;
      }
    }
    return entity;
  }
}
