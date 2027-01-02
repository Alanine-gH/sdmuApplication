import { router } from '@kit.ArkUI';
import { Context } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { EmptyView } from '../components/EmptyView';
import { LoadingView } from '../components/LoadingView';
import { ApiService } from '../network/ApiService';
import { LoginSession } from '../network/LoginSession';
import { ApiResponse } from '../model/ResponseModel';
import { FeedbackDetailApi, FeedbackDetailResult } from '../network/FeedbackDetailApi';
import {
  FeedbackChatImage,
  FeedbackChatItem,
  FeedbackDetailLoadStatus,
  FeedbackDetailRecord,
  FeedbackDetailRoute,
  buildFeedbackChatItems,
  feedbackImageUrl,
  groupFeedbackImages
} from '../model/FeedbackDetailModel';

/**
 * 反馈详情页 — 1:1 翻译 FeedbackDetailActivity.java（178 行）+ mobile_campus_feedback_activity_detail.xml。
 *
 * 【布局】FrameLayout(common_color_5) = LinearLayout[toolbar_normal(标题“反馈详情”，T1 L124-L127) +
 *   MultiStateView(content/empty/error/loading) 包 RecyclerView rv_record（bg white、marginTop 12dp）]
 *   + tv_reply（60×60dp 圆形 #005ca0、白字 18fp“回复”、layout_gravity end|bottom、
 *   marginBottom 33dp、marginEnd 17dp，Y0 L140-L142 绑定点击）。
 * 【数据】y(Intent) L172-L177：bundle "data"=FeedbackRecord；n=AppInfo。f1() L144-L161：
 *   m!=null → N2(m,false)（直接用列表带过来的对象）；否则 M2(n.getXLH(), false)。
 *   M2 L84-L86 → FeedbackPImpl.i → FeedbackModel.U0：GET getFeedbackDetail/ciphertext，
 *   data=AES(固定key, {xlh})，j=false 明文通道。
 *   N2 L89-L111：用反馈本体造 ReplyBean 插到 replyList 首位 → adapter.setData；z=true 时 scroll 到末尾；
 *   并 new widget.a(ctx, userId, userName, id, this)（回复弹窗，提交后回调 U0()）。
 * 【聊天项】FeedbackDetailRecordAdapter L200-L209：图标 userId==首项 userId ? ask : reply；内容 17fp
 *   common_color_1；时间 yyyy/MM/dd HH:mm、14fp #b2bdc9；图片按 1/2/3 列分组（单图 200dp）；
 *   非末项底部 17dp 占位 + 2px common_color_5 分隔线；点图 → BrowsePhotosActivity(NONE)。
 * 【回复】widget/a.java（FeedbackReplyDialog）：底部弹窗 35dp 头部“回复”+44×24dp “发送”（enable
 *   #005ca1 实心白字 / disable 描边 #005ca1）+ 83dp 输入框（bg #f2f2f2、hint“请输入内容...”、300 字限制）
 *   + “上传图片”（14dp pic_b_select 图标，最多 9 张）→ POST_MULTIPART submitReply/ciphertext；
 *   成功（code "0" 且 data true）→ 清空图片/输入 + U0() 重载详情并滚到底 + 关闭；失败→“回复失败”；
 *   空内容→“输入的内容不能为空”（R$string.input_can_not_be_empty L343）。
 * 【说明】HAP 列表模型（ApiService.FeedbackRecordEntry）未携带 replyList，故本页进入后统一走详情接口
 *   取真实 replyList；详情返回的 content/imgs/time 为空时用路由参数同名字段补位（列表已带，非编造）。
 */
@Entry
@Component
struct FeedbackDetailPage {
  @State items: FeedbackChatItem[] = [];
  @State loadStatus: string = FeedbackDetailLoadStatus.LOADING;
  @State showReplySheet: boolean = false;
  @State replyText: string = '';
  @State replyPhotos: string[] = [];
  @State submitting: boolean = false;
  @StorageProp('avoidAreaBottomVp') avoidAreaBottomVp: number = 0;
  /** 源码字段 m：FeedbackRecord */
  private record: FeedbackDetailRecord | null = null;
  /** 源码 M2(xlh)：详情接口入参 */
  private feedbackId: string = '';
  private listScroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.readParams();
    if (this.feedbackId === '') {
      // 源码 m==null 分支依赖 appInfo.getXLH()（L158）；HAP 无 appInfo 通道 → 仅呈现路由带入的反馈本体
      this.applyRecord(false);
      return;
    }
    this.loadDetail(false);
  }

  /** 源码 y(Intent) L172-L177：bundle "data"=FeedbackRecord（Parcelable → 同名字段对象） */
  private readParams(): void {
    const params: Record<string, Object> | undefined =
      router.getParams() as Record<string, Object> | undefined;
    const initial: FeedbackDetailRecord = new FeedbackDetailRecord();
    if (params !== undefined && params !== null) {
      const raw: Object = params[FeedbackDetailRoute.DATA];
      if (raw !== undefined && raw !== null && typeof raw === 'object') {
        const rec: Record<string, Object> = raw as Record<string, Object>;
        initial.id = ApiService.pickNumber(rec, ['id']);
        initial.content = ApiService.pick(rec, ['content']);
        initial.time = ApiService.pickNumber(rec, ['time']);
        initial.status = ApiService.pick(rec, ['status']);
        initial.typeName = ApiService.pick(rec, ['typeName']);
        initial.imgs = ApiService.pick(rec, ['imgs']);
      }
    }
    this.record = initial;
    this.feedbackId = initial.id > 0 ? String(initial.id) : '';
  }

  /** 源码 f1() L154-L160：m!=null → N2(m,false)；否则 M2(xlh,false) 拉详情 */
  private loadDetail(scrollBottom: boolean): void {
    if (this.loadStatus !== FeedbackDetailLoadStatus.CONTENT) {
      this.loadStatus = FeedbackDetailLoadStatus.LOADING;
    }
    FeedbackDetailApi.getDetail(this.feedbackId)
      .then((result: FeedbackDetailResult) => {
        if (result.code === 1000) {
          // 登录失效：HttpClient 统一层已 toast + 跳登录
          return;
        }
        if (result.code !== 0 || result.record === null) {
          // 源码 a.f L52-L57：toast(msg) + t(l, EMPTY)；HAP 以错误态呈现，不伪造内容
          ApiService.logError('FeedbackDetailPage detail fail: ' + result.message);
          this.items = [];
          this.loadStatus = FeedbackDetailLoadStatus.ERROR;
          return;
        }
        this.record = this.mergeRecord(result.record);
        this.applyRecord(scrollBottom);
      })
      .catch((error: BusinessError) => {
        ApiService.logError('FeedbackDetailPage detail error: ' + error.message);
        this.items = [];
        this.loadStatus = FeedbackDetailLoadStatus.ERROR;
      });
  }

  /** 详情字段为空时用列表带入的反馈本体补位（id/time/content/imgs 均来自真实记录） */
  private mergeRecord(detail: FeedbackDetailRecord): FeedbackDetailRecord {
    const base: FeedbackDetailRecord | null = this.record;
    if (base === null) {
      return detail;
    }
    if (detail.id <= 0) {
      detail.id = base.id;
    }
    if (detail.content === '') {
      detail.content = base.content;
    }
    if (detail.imgs === '') {
      detail.imgs = base.imgs;
    }
    if (detail.time <= 0) {
      detail.time = base.time;
    }
    return detail;
  }

  /** 源码 N2() L89-L111：造首项 + replyList → adapter.setData；全空则空态 */
  private applyRecord(scrollBottom: boolean): void {
    const record: FeedbackDetailRecord | null = this.record;
    if (record === null || (record.id <= 0 && record.content === '')) {
      this.items = [];
      this.loadStatus = FeedbackDetailLoadStatus.EMPTY;
      return;
    }
    this.items = buildFeedbackChatItems(record);
    this.loadStatus = FeedbackDetailLoadStatus.CONTENT;
    if (scrollBottom) {
      // 源码 L107-L109：r.scrollToPosition(getItemCount()-1)，等 List 完成重建后执行
      setTimeout(() => {
        if (this.items.length > 0) {
          this.listScroller.scrollToIndex(this.items.length - 1, true);
        }
      }, 100);
    }
  }

  /** 源码 Y0 L140-L142 + b.onClick L72-L82：tv_reply → 弹窗（需 feedbackRecord.id） */
  private openReply(): void {
    const record: FeedbackDetailRecord | null = this.record;
    if (record === null || record.id <= 0) {
      this.toast('反馈详情加载中，请稍后重试');
      return;
    }
    this.replyText = '';
    this.replyPhotos = [];
    this.showReplySheet = true;
  }

  /** 源码 widget/a K() L227-L230：输入 trim 非空才启用发送 */
  private canSend(): boolean {
    return this.replyText.trim() !== '' && !this.submitting;
  }

  /** 源码 widget/a$c L165-L172：按 9-count 选图（超 9 张提示），结果追加到图片列表 */
  private async pickReplyPhotos(): Promise<void> {
    if (this.replyPhotos.length >= 9) {
      this.toast('当前选择图片数已经达到最大值9张');
      return;
    }
    try {
      const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
      const options: photoAccessHelper.PhotoSelectOptions = {
        MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE,
        maxSelectNumber: 9 - this.replyPhotos.length
      };
      const result: photoAccessHelper.PhotoSelectResult = await picker.select(options);
      const next: string[] = this.replyPhotos.slice();
      for (const uri of result.photoUris) {
        next.push(this.copyToCache(uri));
      }
      this.replyPhotos = next;
    } catch (error) {
      const be = error as BusinessError;
      // 用户取消选择同 Android RESULT_CANCEL：不提示
      ApiService.logError('FeedbackDetailPage pick photo: ' + be.message);
    }
  }

  /** media uri → 沙箱 cache 真实路径（multipart 上传需 fs.statSync/openSync 可用路径） */
  private copyToCache(uri: string): string {
    const ctx: Context = this.getUIContext().getHostContext() as Context;
    const fileName: string = 'feedback_reply_' + Date.now() + '_' +
      String(Math.floor(Math.random() * 9000) + 1000) + '.jpg';
    const target: string = ctx.cacheDir + '/' + fileName;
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
  }

  /** 源码 FeedbackReplyPhotoAdapter a.onClick L33-L36：移除该图并刷新 */
  private removeReplyPhoto(index: number): void {
    const next: string[] = [];
    for (let i = 0; i < this.replyPhotos.length; i++) {
      if (i !== index) {
        next.push(this.replyPhotos[i]);
      }
    }
    this.replyPhotos = next;
  }

  /** 源码 widget/a$b.a L135-L143：空内容拦截 → g0.i loading → FeedbackPImpl.r 提交 */
  private async submitReply(): Promise<void> {
    const record: FeedbackDetailRecord | null = this.record;
    if (this.submitting || record === null) {
      return;
    }
    const content: string = this.replyText.trim();
    if (content === '') {
      this.toast('输入的内容不能为空');
      return;
    }
    this.submitting = true;
    try {
      // 源码 widget/a L194-L202 构造实参：feedbackRecord.userId/userName（反馈本人=当前登录用户）；
      // 详情接口未回传时用登录会话补位（同一用户，「反馈记录」仅本人可见）
      const uid: string = record.userId !== '' ? record.userId : LoginSession.userId;
      const uname: string = record.userName !== '' ? record.userName : LoginSession.sessionName;
      const resp: ApiResponse<Object> = await FeedbackDetailApi.submitReply(uid, uname, content,
        String(record.id), this.replyPhotos.slice());
      if (resp.code === 1000) {
        return;
      }
      if (FeedbackDetailApi.isReplySuccess(resp)) {
        // 源码 C0178a.g L119-L129：清图片/输入 + m.U0() + dismiss
        this.replyPhotos = [];
        this.replyText = '';
        this.showReplySheet = false;
        this.loadDetail(true);
        return;
      }
      this.toast('回复失败');
    } finally {
      this.submitting = false;
    }
  }

  /** 源码 adapter a.onClick L59-L78：BrowsePhotosActivity{photoUrlList, startPosition, NONE} */
  private openPhoto(imgs: string[], index: number): void {
    const urls: string[] = [];
    for (const name of imgs) {
      urls.push(feedbackImageUrl(name));
    }
    const params: Record<string, Object> = {
      'photoUrlList': urls,
      'startPosition': index,
      'extraOperation': 'none'
    };
    router.pushUrl({ url: 'pages/BrowsePhotosPage', params: params });
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        TitleBar({ title: '反馈详情', showBack: true })

        if (this.loadStatus === FeedbackDetailLoadStatus.LOADING) {
          Column() {
            LoadingView()
          }
          .width('100%')
          .layoutWeight(1)
        } else if (this.loadStatus === FeedbackDetailLoadStatus.ERROR) {
          Column() {
            EmptyView({ tipText: '网络不给力' })
          }
          .width('100%')
          .layoutWeight(1)
        } else if (this.loadStatus === FeedbackDetailLoadStatus.EMPTY) {
          Column() {
            EmptyView({ tipText: '暂无数据' })
          }
          .width('100%')
          .layoutWeight(1)
        } else {
          List({ scroller: this.listScroller }) {
            ForEach(this.items, (item: FeedbackChatItem, index: number) => {
              ListItem() {
                this.chatItem(item, index === this.items.length - 1)
              }
            }, (item: FeedbackChatItem) => item.key)
          }
          .width('100%')
          .layoutWeight(1)
          .margin({ top: 12 })
          .backgroundColor($r('app.color.white'))
          .scrollBar(BarState.Off)
        }
      }
      .width('100%')
      .height('100%')

      // tv_reply：60×60 圆 #005ca0，白字 18fp，marginEnd 17 / marginBottom 33（叠加底部安全区）
      Text('回复')
        .fontSize(18)
        .fontColor($r('app.color.white'))
        .textAlign(TextAlign.Center)
        .width(60)
        .height(60)
        .borderRadius(30)
        .backgroundColor('#005CA0')
        .margin({ right: 17, bottom: 33 + this.avoidAreaBottomVp })
        .onClick(() => {
          this.openReply();
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.common_color_5'))
    .bindSheet($$this.showReplySheet, this.replySheetBuilder(), {
      height: SheetSize.FIT_CONTENT,
      showClose: false,
      onDisappear: () => {
        this.replyText = '';
        this.replyPhotos = [];
      }
    })
  }

  /** mobile_campus_feedback_record_detail_chat.xml + FeedbackDetailRecordAdapter.onBindViewHolder */
  @Builder
  chatItem(item: FeedbackChatItem, isLast: boolean) {
    Row() {
      Column() {
        Image(item.isOwner ? $r('app.media.mobile_campus_feedback_mipmap_ask') :
          $r('app.media.mobile_campus_feedback_mipmap_reply'))
          .width(25)
          .height(23)
      }
      .width(53)
      .alignItems(HorizontalAlign.Center)

      Column() {
        Text(item.content)
          .fontSize(17)
          .fontColor($r('app.color.common_color_1'))
          .width('100%')
        Text(item.timeText)
          .fontSize(14)
          .fontColor('#b2bdc9')
          .margin({ top: 4 })
        if (item.imgs.length > 0) {
          this.chatImages(item)
        }
        // 源码 L45-L48：透明占位 17dp；L49-L53：v_line 2px（末项 GONE）
        Row()
          .width('100%')
          .height(17)
        if (!isLast) {
          Divider()
            .color($r('app.color.common_color_5'))
            .strokeWidth(1)
            .width('100%')
        }
      }
      .layoutWeight(1)
      .padding({ right: 12 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ top: 12 })
    .alignItems(VerticalAlign.Top)
  }

  /** 源码 adapter.i() L114-L188：单图 200dp；多图 75dp + 间距 5dp，按分组换行 */
  @Builder
  chatImages(item: FeedbackChatItem) {
    Column() {
      ForEach(groupFeedbackImages(item.imgs), (row: FeedbackChatImage[], rowIndex: number) => {
        Row() {
          ForEach(row, (cell: FeedbackChatImage) => {
            Image(feedbackImageUrl(cell.name))
              .width(item.imgs.length === 1 ? 200 : 75)
              .height(item.imgs.length === 1 ? 200 : 75)
              .objectFit(ImageFit.Cover)
              .backgroundColor($r('app.color.common_color_5'))
              .margin({ right: 5, bottom: 5 })
              .onClick(() => {
                this.openPhoto(item.imgs, cell.index);
              })
          }, (cell: FeedbackChatImage, index: number) =>
            item.key + '_' + String(rowIndex) + '_' + String(cell.index))
        }
        .width('100%')
      }, (row: FeedbackChatImage[], rowIndex: number) => item.key + '_row_' + String(rowIndex))
    }
    .width('100%')
    .margin({ top: 9 })
    .alignItems(HorizontalAlign.Start)
  }

  /** mobile_campus_feedback_reply_dialog.xml（widget/a.java）*/ 
  @Builder
  replySheetBuilder() {
    Column() {
      Row() {
        Text('回复')
          .fontSize(12)
          .fontColor($r('app.color.common_color_1'))
        Blank()
        Text('发送')
          .fontSize(12)
          .fontColor(this.canSend() ? $r('app.color.white') : '#005CA1')
          .textAlign(TextAlign.Center)
          .width(44)
          .height(24)
          .borderRadius(2)
          .backgroundColor(this.canSend() ? '#005CA1' : Color.Transparent)
          .border({ width: this.canSend() ? 0 : 1, color: '#005CA1' })
          .onClick(() => {
            this.submitReply();
          })
      }
      .width('100%')
      .height(35)
      .alignItems(VerticalAlign.Center)

      TextArea({ placeholder: '请输入内容...', text: this.replyText })
        .fontSize(16)
        .fontColor($r('app.color.black'))
        .placeholderColor($r('app.color.common_color_3'))
        .placeholderFont({ size: 16 })
        .height(83)
        .maxLength(300)
        .backgroundColor('#F2F2F2')
        .borderRadius(0)
        .padding(8)
        .width('100%')
        .onChange((value: string) => {
          this.replyText = value;
        })

      Row() {
        Image($r('app.media.mobile_campus_feedback_mipmap_pic_b_select'))
          .width(14)
          .height(14)
        Text('上传图片')
          .fontSize(14)
          .fontColor('#005CA1')
          .margin({ left: 3 })
      }
      .width('100%')
      .padding(4)
      .backgroundColor('#F2F2F2')
      .onClick(() => {
        this.pickReplyPhotos();
      })

      Scroll() {
        Row() {
          ForEach(this.replyPhotos, (uri: string, index: number) => {
            this.replyPhotoCell(uri, index)
          }, (uri: string, index: number) => uri + '_' + String(index))
        }
        .padding(4)
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
    }
    .width('100%')
    .padding({ left: 12, right: 12, bottom: 12 + this.avoidAreaBottomVp })
    .alignItems(HorizontalAlign.Start)
  }

  /** mobile_campus_feedback_reply_item_photo.xml：75×75（margin 7.5）+ delete_icon 右上（padL4 padB4） */
  @Builder
  replyPhotoCell(uri: string, index: number) {
    Stack({ alignContent: Alignment.TopEnd }) {
      Image(uri)
        .width(75)
        .height(75)
        .objectFit(ImageFit.Cover)
      Image($r('app.media.delete_icon'))
        .width(16)
        .height(16)
        .padding({ left: 4, bottom: 4 })
        .onClick(() => {
          this.removeReplyPhoto(index);
        })
    }
    .width(75)
    .height(75)
    .margin(7.5)
  }
}
