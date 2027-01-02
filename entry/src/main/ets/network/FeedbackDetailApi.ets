import { BusinessError } from '@kit.BasicServicesKit';
import { Api } from './Api';
import { ApiService } from './ApiService';
import { CryptoUtil } from './CryptoUtil';
import { HttpClient } from './HttpClient';
import { ApiResponse } from '../model/ResponseModel';
import { FeedbackDetailRecord, FeedbackDetailReply } from '../model/FeedbackDetailModel';

/** 详情结果（源码 c<FeedbackRecord> 回调：code + msg + 单对象；record 为 null 即空/错态） */
export class FeedbackDetailResult {
  code: number = -1;
  message: string = '';
  record: FeedbackDetailRecord | null = null;
}

/**
 * 反馈详情/回复接口（独立文件，不改共享 Api.ets / ApiService.ets）。
 *
 * 【端点考证】源码 com.lysoft.android.lyyd.feedback.FeedbackFactory.a（反编译 a.java L34-L81）：
 *   a()="open"、b()="feedback"、c()="appstores"，d(ServerType.SCHOOL) = mySetup.feedbackUrl +
 *   "/appstores" + "/open" + "/feedback" + "/" + path（feedbackUrl 缺省 R$string.ydxy_url_release =
 *   https://ydxy.ly-sky.com:8098）。
 *   1) 详情：FeedbackModel.U0 L82-L91 → e.b(GET "getFeedbackDetail/ciphertext")，
 *      f13171d.put("data", c.i(Gson(Bean2{xlh}), 固定key))，bVar.j=false；
 *      → GET /appstores/open/feedback/getFeedbackDetail/ciphertext?data=<AES 密文>
 *        （同值已落 Api.FEEDBACK_DETAIL L265，直接引用）。
 *   2) 回复：FeedbackModel.Y0 L119-L128 → e.f(POST_MULTIPART "submitReply/ciphertext", files)，
 *      data = c.i(Gson(Bean4{userId,userName,content,feedbackId}), 固定key)，j=false；
 *      图片文件逐个 SubmitFileBean.keyName="imgs"（FeedbackPImpl.r L301-L314）。
 *   j=false 通道 = HttpClient.feedbackGet / feedbackSubmitMultipart（已逆向的明文 AT + UC 头，
 *   响应 data 明文不走解密）——与既翻译的 FeedbackPage/FeedbackRecordPage 同一通道。
 */
export class FeedbackDetailApi {
  /** 源码 FeedbackModel.Y0：FeedbackFactory.d(SCHOOL, "submitReply/ciphertext") */
  static readonly REPLY_PATH: string = '/appstores/open/feedback/submitReply/ciphertext';

  /** 源码 FeedbackModel.L74/L85/L103/L122：c.i(json, "VmxNbUkzTkRBdE5UWmpNaQ==") 前先 Base64 解码一次得 16 字节 key */
  private static innerKeyB64(): string {
    return CryptoUtil.bytesToBase64(CryptoUtil.base64ToBytes(Api.FEEDBACK_ENCRYPT_KEY_B64));
  }

  private static encryptData(inner: Record<string, Object>): string {
    return CryptoUtil.encryptAES(JSON.stringify(inner), FeedbackDetailApi.innerKeyB64());
  }

  /** 源码 FeedbackModel.U0 L82-L91：GET getFeedbackDetail/ciphertext，data=AES({xlh}) */
  static async getDetail(xlh: string): Promise<FeedbackDetailResult> {
    const result: FeedbackDetailResult = new FeedbackDetailResult();
    try {
      const inner: Record<string, Object> = { 'xlh': xlh };
      const fields: Record<string, string> = { 'data': FeedbackDetailApi.encryptData(inner) };
      const url: string = Api.FEEDBACK_HOST_DEFAULT + Api.FEEDBACK_DETAIL;
      const resp: ApiResponse<Object> = await HttpClient.feedbackGet(url, fields);
      result.code = resp.code;
      result.message = resp.message;
      if (resp.code === 0) {
        result.record = FeedbackDetailApi.parseRecord(resp.data);
      }
      return result;
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('FeedbackDetailApi.getDetail fail: ' + be.message);
      result.code = -1;
      result.message = '网络请求失败';
      return result;
    }
  }

  /**
   * 源码 FeedbackModel.Y0 + FeedbackPImpl.r L301-L314：POST_MULTIPART submitReply/ciphertext，
   * data=AES({userId,userName,content,feedbackId})，图片逐个 keyName="imgs"。
   * 入参顺序与 widget/a.java L141 一致：(f11590c=userId, f11591d=userName, 内容, e=feedbackId, 图片)。
   */
  static async submitReply(userId: string, userName: string, content: string, feedbackId: string,
    photoUris: string[]): Promise<ApiResponse<Object>> {
    try {
      const inner: Record<string, Object> = {
        'userId': userId,
        'userName': userName,
        'content': content,
        'feedbackId': feedbackId
      };
      const fields: Record<string, string> = { 'data': FeedbackDetailApi.encryptData(inner) };
      const url: string = Api.FEEDBACK_HOST_DEFAULT + FeedbackDetailApi.REPLY_PATH;
      return await HttpClient.feedbackSubmitMultipart(url, fields, photoUris);
    } catch (error) {
      const be = error as BusinessError;
      ApiService.logError('FeedbackDetailApi.submitReply fail: ' + be.message);
      return new ApiResponse<Object>(-1, '网络请求失败', new Object());
    }
  }

  /** 源码 widget/a$b$C0178a.g L119-L123：!"0".equals(str) || !bool → "回复失败"；成功需 code 0 且 data true */
  static isReplySuccess(resp: ApiResponse<Object>): boolean {
    if (resp.code !== 0) {
      return false;
    }
    const data: Object = resp.data;
    if (typeof data === 'boolean') {
      return data as boolean;
    }
    return typeof data === 'string' && (data as string) === 'true';
  }

  /** Gson 字段 1:1 映射 FeedbackRecord（不猜同义字段） */
  private static parseRecord(data: Object): FeedbackDetailRecord {
    const rec: Record<string, Object> = ApiService.asRecord(data);
    const record: FeedbackDetailRecord = new FeedbackDetailRecord();
    record.id = ApiService.pickNumber(rec, ['id']);
    record.content = ApiService.pick(rec, ['content']);
    record.time = ApiService.pickNumber(rec, ['time']);
    record.status = ApiService.pick(rec, ['status']);
    record.typeName = ApiService.pick(rec, ['typeName']);
    record.imgs = ApiService.pick(rec, ['imgs']);
    record.userId = ApiService.pick(rec, ['userId']);
    record.userName = ApiService.pick(rec, ['userName']);
    record.replyList = FeedbackDetailApi.parseReplies(rec['replyList']);
    return record;
  }

  /** 源码 FeedbackRecord.replyList：List<ReplyBean> */
  private static parseReplies(raw: Object): FeedbackDetailReply[] {
    const replies: FeedbackDetailReply[] = [];
    for (const one of ApiService.extractArray(raw)) {
      const rec: Record<string, Object> = ApiService.asRecord(one);
      const reply: FeedbackDetailReply = new FeedbackDetailReply();
      reply.id = ApiService.pickNumber(rec, ['id']);
      reply.feedbackId = ApiService.pickNumber(rec, ['feedbackId']);
      reply.content = ApiService.pick(rec, ['content']);
      reply.createTime = ApiService.pickNumber(rec, ['createTime']);
      reply.userId = ApiService.pick(rec, ['userId']);
      reply.userName = ApiService.pick(rec, ['userName']);
      reply.imgs = ApiService.pick(rec, ['imgs']);
      replies.push(reply);
    }
    return replies;
  }
}
