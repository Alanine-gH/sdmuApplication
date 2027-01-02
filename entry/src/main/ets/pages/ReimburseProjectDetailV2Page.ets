import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { EmptyView } from '../components/EmptyView';
import { LoadingView } from '../components/LoadingView';
import { ApiService } from '../network/ApiService';
import { ApiResponse } from '../model/ResponseModel';
import { ReimburseV2Api } from '../network/ReimburseV2Api';
import {
  ProjectDetailV2Bean,
  ReimburseV2ParamItem,
  ReimburseV2Route,
  ReimburseV2LoadStatus
} from '../model/ReimburseV2Model';

/**
 * 项目详情 V2 — 源码级翻译 ProjectDetailActivityV2（118 行）。
 *
 * 【源码证据】temp/jadx_final/sources/com/lysoft/android/lyyd/reimburse/view/ProjectDetailActivityV2.java
 *   - 布局 mobile_campus_reimburse_activity_project_detailv2.xml：toolbar_normal +
 *     MultiStateView(empty/error/loading/content) 包 ScrollView(scrollbars=none) →
 *     LinearLayout ll_container（padLeft/Right = px_to_dip_36 = 18vp，padBottom = px_to_dip_42 = 21vp）。
 *   - L90-L99 / L96-L99：标题“项目详情”。
 *   - L112-L117 y(Intent)：o = intent.getStringExtra("PROJECT_NUMBER")（实际是 PROJECT_ID）。
 *   - L69-L71 L2() → l.g(new a(DetailV2.class)).d(this.o) → e/c.d L170-L172 → d/c.T0 L14-L18：
 *     POST api/newProject/detail，body {PROJECT_ID: o} → DetailV2（仅 PARAM_LIST）。
 *   - 回调 L32-L51：网络异常 e() → u2(ERROR)；业务失败 f() → q2（非内容态）；成功 g() →
 *     v(CONTENT) + M2(detailV2)。
 *   - L73-L83 M2：detail null 或 PARAM_LIST null/空 → q2（空态）；否则逐项 K2。
 *   - L54-L67 K2：COLUMN_NAME 为空 → return；COLUMN_VALUE null → ""；
 *     inflate mobile_campus_reimburse_project_detail_item：tv_key=COLUMN_NAME.trim()（宽 80dp、
 *     px_to_dip_30=15fp、common_color_3），tv_value=COLUMN_VALUE.trim()（15fp、#1B68B7）；
 *     文本内容原样，不重排、不合并、不改成卡片。
 *
 * 【禁 mock】仅调用真实 POST api/newProject/detail；未传 PROJECT_NUMBER 时按源码以空串请求，
 *   服务端返回错误/空数据则真实呈现错误态/空态。
 */
@Entry
@Component
struct ReimburseProjectDetailV2Page {
  @State params: ReimburseV2ParamItem[] = [];
  @State loadState: string = ReimburseV2LoadStatus.LOADING;
  /** 源码字段 o：intent PROJECT_NUMBER（值即 PROJECT_ID，作为请求体 PROJECT_ID） */
  private projectId: string = '';

  aboutToAppear(): void {
    this.projectId = this.readProjectId();
    this.loadDetail();
  }

  /** 源码 y(Intent) L114-L117：intent.getStringExtra("PROJECT_NUMBER") */
  private readProjectId(): string {
    const raw: Record<string, Object> | undefined = router.getParams() as Record<string, Object> | undefined;
    if (raw === undefined || raw === null) {
      return '';
    }
    const value: Object = raw[ReimburseV2Route.PROJECT_ID_PARAM];
    return typeof value === 'string' ? value as string : '';
  }

  /** 源码 L2() → e/c.d → d/c.T0：POST api/newProject/detail {PROJECT_ID} */
  private loadDetail(): void {
    this.loadState = ReimburseV2LoadStatus.LOADING;
    ReimburseV2Api.getProjectDetailV2(this.projectId)
      .then((response: ApiResponse<ProjectDetailV2Bean>) => {
        if (response.code === 1000) {
          // 登录失效：HttpClient 统一层已处理
          return;
        }
        if (response.code !== 0) {
          // 源码回调 f()：q2 空/错态；业务失败信息记日志，不伪造详情
          ApiService.logError('ReimburseProjectDetailV2Page fail: ' + response.message);
          this.params = [];
          this.loadState = ReimburseV2LoadStatus.ERROR;
          return;
        }
        this.applyDetail(response.data);
      })
      .catch((error: BusinessError) => {
        // 源码回调 e()：u2(ERROR)
        ApiService.logError('ReimburseProjectDetailV2Page error: ' + error.message);
        this.params = [];
        this.loadState = ReimburseV2LoadStatus.ERROR;
      });
  }

  /**
   * 源码 M2 L74-L83：detail 为 null / PARAM_LIST 为 null 或空 → 空态；否则进入内容态。
   * API 层 parseDetail 已将 null/缺失 detail 归一为 PARAM_LIST=[]，故此处只需判空列表。
   */
  private applyDetail(detail: ProjectDetailV2Bean): void {
    if (detail.PARAM_LIST.length === 0) {
      this.params = [];
      this.loadState = ReimburseV2LoadStatus.EMPTY;
      return;
    }
    this.params = detail.PARAM_LIST;
    this.loadState = ReimburseV2LoadStatus.CONTENT;
  }

  /** 源码 K2 L55-L57：COLUMN_NAME 为空（原始值判空，不 trim）直接跳过不渲染 */
  private displayParams(): ReimburseV2ParamItem[] {
    const visible: ReimburseV2ParamItem[] = [];
    for (const item of this.params) {
      if (item.COLUMN_NAME !== '') {
        visible.push(item);
      }
    }
    return visible;
  }

  build() {
    Column() {
      TitleBar({ title: '项目详情', showBack: true })

      if (this.loadState === ReimburseV2LoadStatus.LOADING) {
        Column() {
          LoadingView()
        }
        .width('100%')
        .layoutWeight(1)
      } else if (this.loadState === ReimburseV2LoadStatus.ERROR) {
        Column() {
          EmptyView({ tipText: '网络不给力' })
        }
        .width('100%')
        .layoutWeight(1)
      } else if (this.loadState === ReimburseV2LoadStatus.EMPTY) {
        Column() {
          EmptyView({ tipText: '暂无数据' })
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        Scroll() {
          Column() {
            ForEach(this.displayParams(), (item: ReimburseV2ParamItem, index: number) => {
              this.detailItem(item)
            }, (item: ReimburseV2ParamItem, index: number) => String(index) + '_' + item.COLUMN_NAME)
          }
          .width('100%')
          .padding({ left: 18, right: 18, bottom: 21 })
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.TopStart)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.main_bg'))
  }

  /** mobile_campus_reimburse_project_detail_item.xml：tv_key 80vp + tv_value #1B68B7，mt15 */
  @Builder
  detailItem(item: ReimburseV2ParamItem) {
    Row() {
      Text(item.COLUMN_NAME.trim())
        .fontSize(15)
        .fontColor($r('app.color.common_color_3'))
        .width(80)
      Text(item.COLUMN_VALUE.trim())
        .fontSize(15)
        .fontColor('#1B68B7')
        .layoutWeight(1)
    }
    .width('100%')
    .margin({ top: 15 })
    .alignItems(VerticalAlign.Top)
  }
}
