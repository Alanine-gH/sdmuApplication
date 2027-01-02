import { Api } from '../network/Api';

/**
 * 反馈详情页数据模型 — 严格对应源码
 *   temp/jadx_final/sources/com/lysoft/android/lyyd/feedback/entity/FeedbackRecord.java（L9-L24）
 *   temp/jadx_final/sources/com/lysoft/android/lyyd/feedback/entity/ReplyBean.java（L9-L16）
 * 与 adapter/FeedbackDetailRecordAdapter.java 的聊天项语义（L200-L229）。
 */

/** 源码 ReplyBean：id/feedbackId/content/createTime/userId/userName/imgs */
export class FeedbackDetailReply {
  id: number = 0;
  feedbackId: number = 0;
  content: string = '';
  createTime: number = 0;
  userId: string = '';
  userName: string = '';
  imgs: string = '';
}

/** 源码 FeedbackRecord（列表 records/ciphertext 与详情 getFeedbackDetail/ciphertext 共用该实体） */
export class FeedbackDetailRecord {
  id: number = 0;
  content: string = '';
  time: number = 0;
  status: string = '';
  typeName: string = '';
  imgs: string = '';
  userId: string = '';
  userName: string = '';
  replyList: FeedbackDetailReply[] = [];
}

/** 聊天列表一行（源码 FeedbackDetailRecordAdapter.onBindViewHolder L200-L209 一行一条） */
export class FeedbackChatItem {
  key: string = '';
  content: string = '';
  timeText: string = '';
  imgs: string[] = [];
  /** 源码 L202：userId == setData(list) 首项 userId → mobile_campus_feedback_mipmap_ask，否则 …_reply */
  isOwner: boolean = false;
}

/** 行内图片（源码 adapter.i() L114-L188 按分组换行，需保留全局下标供 BrowsePhotosActivity 定位） */
export class FeedbackChatImage {
  name: string = '';
  index: number = 0;
}

/** 加载态 — 对应源码 MultiStateView 的 content/empty/error/loading 四态 */
export class FeedbackDetailLoadStatus {
  static readonly LOADING: string = 'loading';
  static readonly CONTENT: string = 'content';
  static readonly EMPTY: string = 'empty';
  static readonly ERROR: string = 'error';
}

/** 路由参数键：源码 FeedbackDetailActivity.y(Intent) L172-L177 读 "data"(FeedbackRecord) */
export class FeedbackDetailRoute {
  static readonly DATA: string = 'data';
}

/** 源码 FeedbackDetailRecordAdapter.f(long) L110-L112：new SimpleDateFormat("yyyy/MM/dd HH:mm") */
export function formatFeedbackTime(ms: number): string {
  if (ms <= 0) {
    return '';
  }
  const d: Date = new Date(ms);
  const pad = (n: number): string => {
    return n < 10 ? '0' + String(n) : String(n);
  };
  return d.getFullYear() + '/' + pad(d.getMonth() + 1) + '/' + pad(d.getDate()) +
    ' ' + pad(d.getHours()) + ':' + pad(d.getMinutes());
}

/** 源码 FeedbackDetailRecordAdapter L40：f11515a = mySetup.feedbackUrl + "/appstores/common/image/" */
export function feedbackImageUrl(name: string): string {
  if (name === '') {
    return '';
  }
  if (name.startsWith('http://') || name.startsWith('https://') || name.startsWith('/')) {
    return name;
  }
  return Api.FEEDBACK_HOST_DEFAULT + '/appstores/common/image/' + name;
}

/** 源码 adapter L122-L131：imgs 以 ACCEPT_TIME_SEPARATOR_SP(",") 拆分为列表 */
export function splitFeedbackImgs(imgs: string): string[] {
  const out: string[] = [];
  if (imgs === '') {
    return out;
  }
  const parts: string[] = imgs.split(',');
  for (const one of parts) {
    if (one !== '') {
      out.push(one);
    }
  }
  return out;
}

/**
 * 源码 FeedbackDetailActivity.N2() L89-L111 + FeedbackDetailRecordAdapter.setData L226-L229：
 * 首项由反馈本体构造（createTime=time、content、userId、userName、imgs）后 add(0, ...) 到 replyList 头部；
 * adapter 以首项 userId 作为图标判定基准，故首项 isOwner 恒为 true。
 */
export function buildFeedbackChatItems(record: FeedbackDetailRecord): FeedbackChatItem[] {
  const items: FeedbackChatItem[] = [];
  const owner: FeedbackChatItem = new FeedbackChatItem();
  owner.key = 'fb_' + String(record.id);
  owner.content = record.content;
  owner.timeText = formatFeedbackTime(record.time);
  owner.imgs = splitFeedbackImgs(record.imgs);
  owner.isOwner = true;
  items.push(owner);
  for (let i = 0; i < record.replyList.length; i++) {
    const reply: FeedbackDetailReply = record.replyList[i];
    const item: FeedbackChatItem = new FeedbackChatItem();
    item.key = 'rp_' + String(reply.id) + '_' + String(i);
    item.content = reply.content;
    item.timeText = formatFeedbackTime(reply.createTime);
    item.imgs = splitFeedbackImgs(reply.imgs);
    item.isOwner = reply.userId === record.userId;
    items.push(item);
  }
  return items;
}

/**
 * 源码 FeedbackDetailRecordAdapter.i() L114-L188 行内图片分组：
 *   1 张 → 200×200；<=3 张 → 一行；4 或 6 张 → 每行 2 张；5 张 → 3+2；>6 张 → 每行 3 张；最多渲染 9 张。
 */
export function groupFeedbackImages(imgs: string[]): FeedbackChatImage[][] {
  const rows: FeedbackChatImage[][] = [];
  const total: number = imgs.length > 9 ? 9 : imgs.length;
  if (total <= 0) {
    return rows;
  }
  let perRow: number = total === 1 ? 1 : 3;
  if (total === 4 || total === 6) {
    perRow = 2;
  }
  let index: number = 0;
  while (index < total) {
    const row: FeedbackChatImage[] = [];
    while (row.length < perRow && index < total) {
      const cell: FeedbackChatImage = new FeedbackChatImage();
      cell.name = imgs[index];
      cell.index = index;
      row.push(cell);
      index += 1;
    }
    rows.push(row);
  }
  return rows;
}
