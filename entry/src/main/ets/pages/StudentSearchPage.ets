import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { EmptyView } from '../components/EmptyView';
import { LoadingView } from '../components/LoadingView';
import { ApiService } from '../network/ApiService';
import { LoginSession } from '../network/LoginSession';
import { StudentSearchApi } from '../network/StudentSearchApi';
import { ApiResponse } from '../model/ResponseModel';
import { StudentEntity } from '../model/ScoreModel';
import { StudentSearchHistory, StudentSearchHistoryStore } from '../model/StudentSearchModel';

/**
 * 学生搜索页 — 1:1 翻译 APK com.lysoft.android.lyyd.score.view.StudentSearchActivity（183 行）
 * + StudentSearchModel（score/c/b.java U0）/ StudentAdapter / HistoryRecordAdapter / HistoryRecordView。
 *
 * 【布局】mobile_campus_score_activity_student_search.xml：
 *   include mobile_campus_score_toolbar_search（Toolbar 44dp：输入框 32dp 圆角 1000dp #e7e7e7
 *     描边 #dadbdf、左侧 search_b 图标 drawablePadding 9dp、行内 padding 12dp；右侧“取消”）
 *   + divider_horizontal_grey_normal（8dp #f2f2f2）
 *   + FrameLayout：HistoryRecordView（默认可见）+ common_single_lv（搜索结果，默认 GONE）。
 * 【入参】y(Intent) 174-182：getStringExtra("PARAMS")，空则置 ""；该值即 searchStudent 的 params。
 * 【搜索】b.onEditorAction 47-73：IME actionSearch(3)/完成(6) → trim 非空才查；
 *   写历史 HistoryRecord{xm=trim} → d.b.q() → R2(trim, PARAMS)；随后隐藏键盘（g0.e）。
 * 【请求】R2 116-119 → StudentSearchModel.U0：POST api/avgCheck/searchStudent {studentName, params}。
 * 【结果】回调 d.g 92-95：setData(arrayList) + T2()（隐藏历史、展示列表）。
 *   行 mobile_campus_score_item_student_list：姓名 16sp #333、高 44dp padding 12dp、右侧 arrow_right2、
 *   底分隔线 1px #f2f2f2 marginStart 12。
 * 【历史区】S2 121-124：初始只显历史；mobile_campus_score_history_record 标题“历史搜索”
 *   （14sp #999、白底、padding 8dp）+ 行（姓名 14sp #333，右侧 delete_icon 删除）+ 底部
 *   “清空搜索记录”（17sp #999 上下 padding 16dp）；删除到空或点清空 → 整区 setVisibility(8)。
 * 【跳转】Q2 109-114：bundle{studentName=xm, studentId=xh} → StudentScoreActivity(S0) → HAP
 *   pages/StudentScorePage。
 * 【差异说明】源码无 loading/空/错态（搜索后仅切换列表可见性）；本次按整改要求补齐真实
 *   加载/空/错态（空态仅在已搜索且结果为 0 时展示），不引入 mock 数据。
 */
@Entry
@Component
struct StudentSearchPage {
  @State keyword: string = '';
  @State results: StudentEntity[] = [];
  @State history: StudentSearchHistory[] = [];
  /** 源码 S2/T2：历史区与结果列表互斥（默认历史区可见） */
  @State showHistory: boolean = true;
  @State isLoading: boolean = false;
  @State errorText: string = '';
  @State searched: boolean = false;
  private paramsValue: string = '';
  private historyKey: string = '';

  aboutToAppear(): void {
    this.readParams();
    // score/b/a.java:10-16 + lifemanager/d/b.java:7-9：键 = "_" + schoolId + "_" + userId
    this.historyKey = '_' + LoginSession.schoolId + '_' + LoginSession.userId;
    this.history = StudentSearchHistoryStore.load(this.hostContext(), this.historyKey);
  }

  private hostContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  /** 源码 y(Intent) 174-182：PARAMS 缺省置空串 */
  private readParams(): void {
    const raw: Record<string, Object> | undefined = router.getParams() as Record<string, Object> | undefined;
    if (raw === undefined || raw === null) {
      return;
    }
    const value: Object = raw['PARAMS'];
    if (typeof value === 'string') {
      this.paramsValue = value as string;
    }
  }

  /** 源码 b.onEditorAction 52-64：trim 非空 → 先存历史（q）→ 再 R2 搜索 */
  private onSubmit(): void {
    const name: string = this.keyword.trim();
    if (name === '') {
      return;
    }
    const record: StudentSearchHistory = new StudentSearchHistory();
    record.xm = name;
    this.history = StudentSearchHistoryStore.add(this.hostContext(), this.historyKey, record);
    this.search(name);
  }

  /** 源码 R2(str, PARAMS) 116-119 + 回调 d.g 92-95：搜索结果覆盖列表并切到结果态 */
  private search(name: string): void {
    this.showHistory = false;
    this.searched = true;
    this.isLoading = true;
    this.errorText = '';
    StudentSearchApi.searchStudent(name, this.paramsValue)
      .then((resp: ApiResponse<StudentEntity[]>) => {
        if (resp.code === 1000) {
          // 登录失效：HttpClient 统一层已跳登录，此处只收尾
          this.isLoading = false;
          return;
        }
        if (resp.code !== 0) {
          this.results = [];
          this.errorText = resp.message === '' ? '搜索失败，请稍后重试' : resp.message;
          this.isLoading = false;
          return;
        }
        this.results = resp.data;
        this.isLoading = false;
      })
      .catch((error: BusinessError) => {
        ApiService.logError('searchStudent fail: ' + error.message);
        this.results = [];
        this.errorText = '网络异常，请稍后重试';
        this.isLoading = false;
      });
  }

  /** 源码 a.onItemClick 39-45（历史行）：R2(historyRecord.xm, PARAMS)，不重复写历史 */
  private onHistoryTap(item: StudentSearchHistory): void {
    this.search(item.xm);
  }

  /** 源码 HistoryRecordAdapter.a.onClick 29-36：deleteData(i) 后若条数=0 回调隐藏历史区 */
  private onDeleteHistory(item: StudentSearchHistory): void {
    this.history = StudentSearchHistoryStore.remove(this.hostContext(), this.historyKey, item);
    if (this.history.length === 0) {
      this.showHistory = false;
    }
  }

  /** 源码 HistoryRecordView.b.onClick 39-49：d.b.e() 清空全部 → setData(空) → setVisibility(8) */
  private onClearHistory(): void {
    StudentSearchHistoryStore.clear(this.hostContext(), this.historyKey);
    this.history = [];
    this.showHistory = false;
  }

  /** 源码 c.onItemClick 79-83 → Q2 109-114：studentName/studentId 跳学生成绩单 */
  private openStudent(item: StudentEntity): void {
    router.pushUrl({
      url: 'pages/StudentScorePage',
      params: { 'studentName': item.xm, 'studentId': item.xh } as Record<string, Object>
    }).catch((error: BusinessError) => {
      ApiService.logError('open StudentScorePage fail: ' + error.message);
    });
  }

  /** mobile_campus_score_toolbar_search：输入框 + “取消”（e 类 onClick 98-106 → finish） */
  @Builder
  searchBar() {
    Row() {
      Row() {
        Image($r('app.media.search_b'))
          .width(16)
          .height(16)
        TextInput({ text: this.keyword, placeholder: '输入学生姓名信息搜索...' })
          .fontSize(14)
          .fontColor($r('app.color.common_color_1'))
          .placeholderColor('#B5B5B5')
          .placeholderFont({ size: 14 })
          .backgroundColor(Color.Transparent)
          .border({ width: 0 })
          .padding({ left: 9, right: 4 })
          .layoutWeight(1)
          .height(32)
          .enterKeyType(EnterKeyType.Search)
          .onChange((value: string) => {
            this.keyword = value;
          })
          .onSubmit(() => {
            this.onSubmit();
          })
        // ClearableEditText（framework/widget）焦点+非空时显 mobile_campus_oa_del 清空按钮
        if (this.keyword !== '') {
          Image($r('app.media.mobile_campus_oa_del'))
            .width(14)
            .height(14)
            .margin({ right: 8 })
            .onClick(() => {
              this.keyword = '';
            })
        }
      }
      .layoutWeight(1)
      .height(32)
      .borderRadius(16)
      .backgroundColor('#E7E7E7')
      .border({ width: 0.5, color: '#DADBDF' })
      .margin({ right: 4 })
      .padding({ left: 8, right: 8 })
      .alignItems(VerticalAlign.Center)

      Text('取消')
        .fontSize(16)
        .fontColor($r('app.color.common_color_1'))
        .margin({ left: 8 })
        .onClick(() => {
          router.back();
        })
    }
    .width('100%')
    .height(44)
    .padding({ left: 12, right: 12 })
    .backgroundColor($r('app.color.main_bg'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
  }

  /** 历史区：标题 + 行（含删除）+ 清空全部（mobile_campus_score_history_record*） */
  @Builder
  historyPanel() {
    Column() {
      Text('历史搜索')
        .fontSize(14)
        .fontColor($r('app.color.common_color_3'))
        .width('100%')
        .padding(8)
        .backgroundColor($r('app.color.white'))
      Divider().color($r('app.color.divider_grey')).strokeWidth(0.5)
      ForEach(this.history, (item: StudentSearchHistory) => {
        this.historyRow(item)
      }, (item: StudentSearchHistory) => item.xm)
      if (this.history.length > 0) {
        Text('清空搜索记录')
          .fontSize(17)
          .fontColor($r('app.color.common_color_3'))
          .textAlign(TextAlign.Center)
          .width('100%')
          .padding({ top: 16, bottom: 16 })
          .backgroundColor($r('app.color.white'))
          .onClick(() => {
            this.onClearHistory();
          })
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .backgroundColor($r('app.color.common_color_6'))
  }

  /** mobile_campus_score_item_history_record：姓名 14sp #333 + delete_icon + 0.5 分隔线 marginStart 12 */
  @Builder
  historyRow(item: StudentSearchHistory) {
    Column() {
      Row() {
        Text(item.xm)
          .fontSize(14)
          .fontColor($r('app.color.common_color_1'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Image($r('app.media.delete_icon'))
          .width(16)
          .height(16)
          .padding(2)
          .onClick(() => {
            this.onDeleteHistory(item);
          })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 9, bottom: 9 })
      .backgroundColor($r('app.color.white'))
      .onClick(() => {
        this.onHistoryTap(item);
      })
      Divider().color($r('app.color.divider_grey')).strokeWidth(0.5).margin({ left: 12 })
    }
    .width('100%')
  }

  /** 结果列表：common_single_lv（ListView 同款行） */
  @Builder
  resultList() {
    List() {
      ForEach(this.results, (item: StudentEntity, index: number) => {
        ListItem() {
          this.resultRow(item)
        }
      }, (item: StudentEntity, index: number) => item.xh + '_' + index)
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .backgroundColor($r('app.color.main_bg'))
  }

  /** mobile_campus_score_item_student_list：姓名 16sp #333 高 44dp padding 12dp + arrow_right2 */
  @Builder
  resultRow(item: StudentEntity) {
    Column() {
      Row() {
        Text(item.xm)
          .fontSize(16)
          .fontColor($r('app.color.common_color_1'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Image($r('app.media.arrow_right2'))
          .width(12)
          .height(12)
      }
      .width('100%')
      .height(44)
      .padding({ left: 12, right: 12 })
      .backgroundColor($r('app.color.white'))
      .onClick(() => {
        this.openStudent(item);
      })
      Divider().color($r('app.color.common_color_6')).strokeWidth(0.5).margin({ left: 12 })
    }
    .width('100%')
  }

  build() {
    Column() {
      this.searchBar()
      // divider_horizontal_grey_normal：8dp #f2f2f2
      Row()
        .width('100%')
        .height(8)
        .backgroundColor($r('app.color.common_color_6'))
      Column() {
        if (this.showHistory) {
          this.historyPanel()
        } else if (this.isLoading) {
          LoadingView()
        } else if (this.errorText !== '') {
          EmptyView({ tipText: this.errorText })
        } else if (this.results.length > 0) {
          this.resultList()
        } else if (this.searched) {
          EmptyView({ tipText: '暂无搜索结果' })
        }
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.main_bg'))
  }
}
