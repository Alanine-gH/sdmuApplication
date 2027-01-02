import { display, router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { BreakpointSystem } from '../common/BreakpointSystem';
import { AdaptiveLayoutHelper } from '../common/AdaptiveLayoutHelper';
import { ApiService } from '../network/ApiService';
import { ZhyApi } from '../network/ZhyApi';
import {
  ZhyAllApp,
  ZhyCenter,
  ZhyCourseBanner,
  ZhyNews,
  ZhyStyleBanner,
  ZhySubModule
} from '../model/ZhyModel';

/**
 * 中心详情页 — 源码级复刻 CenterDetailActivity（module/main/view，252 行）
 * + 同文件双模式承载 NewsActivity（同包，77 行，“动态”列表）。
 *
 * 【源码证据】temp/jadx_final/sources/com/lysoft/android/report/mobile_campus/module/main/view/
 *   CenterDetailActivity：
 *     L245-L251 y(Intent)：jsonStr → Gson(ZhyBean.CenterBean) 赋给字段 o（无网络请求）
 *     L214-L221 T1：toolbar 标题 = centerBean.getName()
 *     L228-L243 f1：RecyclerView + DelegateAdapter；o 非空才 clear + O2(o)
 *     L187-L202 O2：背景 = colors.split(",")[0]（ACCEPT_TIME_SEPARATOR_SP）；subModuleList 逐条 J2
 *     L135-L152 J2：type 分发 "1"→M2(OfficeHall)、"2"→N2(StudentStyle)、
 *                    "3"→K2(CourseShow)、"4"→L2(CenterNews)
 *     L131-L133 I2：末尾追加 CenterBottomAdapter（mobile_campus_activity_center_bottom = 20dp 空白）
 *     L37-L62  CenterNewsAdapter 回调：i != -1 → a.k(K1(),"",news.url)（H5）；
 *              i == -1（tvMore“查看更多”）→ bundle{jsonStr=news 整组, from=center.name}
 *              → "/main/NewsActivity"
 *     L64-L86  CourseShow 回调：AppBean{LX:"2",YYID:"h5_credit_clever",YYMC,URL}+h5:true → e.a.v
 *     L88-L109 StudentStyle 回调：AppBean{LX:"2",YYMC,URL}+h5:true → e.a.v
 *     L111-L129 OfficeHall 回调：a.f(AppBean{LX:"2",YYID:id,YYMC:name}) → springboard 免登
 *   NewsActivity（“动态”列表）：
 *     L57-L58 T1：toolbar 标题固定 "动态"
 *     L63-L70 y(Intent)：from = getStringExtra("from")；jsonStr → Gson(List<NewsBean>)
 *     L51-L54 列表项点击 → a.k(K1(),"",news.url)
 *   - 布局 mobile_campus_activity_student_center.xml：toolbar_normal + RecyclerView 撑满；
 *   - 布局 mobile_campus_activity_news.xml：toolbar_normal + RecyclerView(LinearLayoutManager)；
 *   - adapter/NewsListAdapter L86-L93（mobile_campus_news_list_item.xml）：
 *       tvTitle 16sp #000000 maxLines1；tvFrom 14sp #999999 weight1 paddingRight10；
 *       tvTime 14sp #999999（create_time 按 "yyyy-MM-dd"）；容器白底 padding10；分隔线 #f5f5f5 0.5dp marginTop10。
 *
 * 【子模块视图尺寸】
 *   - OfficeHallView（mobile_campus_view_main_office_hall.xml）：标题行 3dp 白条 + 20sp 白组名
 *     marginTop 20 paddingH 12；4 列 GridLayoutManager；
 *   - StudentStyleView：横滑 item 宽 = size>3 ? (w-10)*5/17 : (w-10)/3；
 *     RoundedImageView 高 160dp 圆角 8dp + 底部 #99000000 user_name 14sp / dept_name 12sp；
 *   - CourseShowView：标题行 XML 可见性 gone（保真省略）；Banner 130dp 圆角 10dp CardView margin(20,20,20,10)；
 *   - CenterNewsView：白卡圆角 8dp margin(12,10,12)，≤5 条 15sp 黑 pad(12,10)，
 *     分隔线 0.5dp 取 colors[0] marginH 10，tvMore“查看更多” 14sp 取 colors[0]。
 *
 * 【HAP 适配说明】
 *   1. 路由参：中心模式 {jsonStr}（同 APK intent extra）；动态模式 {newsJson, from}（对应 NewsActivity intent）。
 *      两者同页双模式，等价原两 Activity 的前后栈；缺参安全空态。
 *   2. type2/3 按源码 h5:true 传 LightAppPage{h5:'1'} 直载 URL（原实现缺 h5 会误走 springboard）。
 *   3. 20dp 底部空白（CenterBottomAdapter）以固定高度行等价。
 */

/** 合法颜色串校验（#RRGGBB / #AARRGGBB），服务端脏数据回退白底 */
const COLOR_PATTERN: RegExp = /^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/;

@Entry
@Component
struct CenterDetailPage {
  /** y(Intent) 结果；缺参保持空 Bean */
  @State center: ZhyCenter = new ZhyCenter();
  /** O2：colors.split(",")[0] → RecyclerView 背景 */
  @State bgColor: string = '#FFFFFF';
  /** NewsActivity 模式（“动态”列表） */
  @State newsMode: boolean = false;
  @State newsList: ZhyNews[] = [];
  @State newsFrom: string = '';

  @StorageProp('currentBreakpoint') currentBreakpoint: string = 'sm';
  @StorageProp('avoidAreaLeftVp') avoidAreaLeftVp: number = 0;
  @StorageProp('avoidAreaRightVp') avoidAreaRightVp: number = 0;
  @StorageProp('avoidAreaBottomVp') avoidAreaBottomVp: number = 0;

  aboutToAppear(): void {
    const params: Record<string, Object> | undefined =
      router.getParams() as Record<string, Object> | undefined;
    if (params === undefined || params === null) {
      return;
    }
    // NewsActivity.y(Intent)：{"jsonStr": NewsBean[], "from": center.name}
    const newsJson: string = CenterDetailPage.pickStr(params, 'newsJson');
    if (newsJson !== '') {
      this.newsMode = true;
      this.newsList = ZhyApi.parseNewsJson(newsJson);
      this.newsFrom = CenterDetailPage.pickStr(params, 'from');
      return;
    }
    // CenterDetailActivity.y(Intent)：{"jsonStr": CenterBean}
    const json: string = CenterDetailPage.pickStr(params, 'jsonStr');
    if (json !== '') {
      this.applyCenter(json);
    }
  }

  /** y(Intent)·O2 背景：jsonStr → ZhyBean.CenterBean（解析失败保持空态） */
  private applyCenter(json: string): void {
    const bean: ZhyCenter | null = ZhyApi.parseCenterJson(json);
    if (bean === null) {
      return;
    }
    this.center = bean;
    this.bgColor = CenterDetailPage.firstColor(bean.colors);
  }

  /** O2 L188-L192：colors.split(",")[0] 作为页面底色 */
  private static firstColor(colors: string): string {
    if (colors === '') {
      return '#FFFFFF';
    }
    const parts: string[] = colors.split(',');
    const first: string = parts.length > 0 ? parts[0].trim() : '';
    return COLOR_PATTERN.test(first) ? first : '#FFFFFF';
  }

  /** 路由参取值（只接受非空字符串，其他类型忽略） */
  private static pickStr(params: Record<string, Object>, key: string): string {
    const value: Object = params[key];
    return typeof value === 'string' ? value as string : '';
  }

  /** StudentStyleItemAdapter L81：size>3 ? (w-10)*5/17 : (w-10)/3 */
  private styleItemWidth(count: number): number {
    const width: number = this.screenWidthVp() - 10;
    const itemWidth: number = count > 3 ? (width * 5) / 17 : width / 3;
    return itemWidth > 0 ? itemWidth : 100;
  }

  private screenWidthVp(): number {
    try {
      return this.getUIContext().px2vp(display.getDefaultDisplaySync().width);
    } catch (error) {
      const err = error as BusinessError;
      ApiService.logError('CenterDetailPage screenWidth fail: ' + err.message);
      return 360;
    }
  }

  /** 图标 URL：http(s) 原样，否则补 /mobileapi_ydxy/open/image/（同 ZhyApi 口径） */
  private iconUrl(icon: string): string {
    return ZhyApi.iconUrl(icon);
  }

  /**
   * a.f L191：先查原生 YYID 映射（app.util.b.e），命中原生页、否则 LightActivity（springboard）。
   * 同 Index.YYID_ROUTES 口径（页面间不互相依赖，小写入参）。
   */
  private nativeRoute(yyid: string): string | undefined {
    if (yyid === '') {
      return undefined;
    }
    const routes: Map<string, string> = new Map([
      ['timetable', 'pages/SchedulePage'],
      ['score', 'pages/ScoreHistoryPage'],
      ['cjcxjsb', 'pages/ScorePage'],
      ['mylibrary', 'pages/ReadingPage'],
      ['libraryreport', 'pages/BookBorrowReportPage'],
      ['campusview', 'pages/SchoolSceneryPage'],
      ['schoolintro', 'pages/SchoolSituationPage'],
      ['address_book', 'pages/ContactPage'],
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
      ['dormitorycheck', 'pages/InspectionRecordPage'],
      ['newprojectreimbursement', 'pages/ReimburseProgramListV2Page'],
      ['ydxyuniontodo', 'pages/UnifyTodoPage']
    ]);
    return routes.get(yyid.toLowerCase());
  }

  /** type1：a.f(AppBean{LX:"2",YYID:id,YYMC:name}) → 原生优先，否则 springboard 免登 */
  private openHallApp(app: ZhyAllApp): void {
    const native: string | undefined = this.nativeRoute(app.id);
    if (native !== undefined) {
      router.pushUrl({ url: native })
        .catch((error: BusinessError) => {
          ApiService.logError('CenterDetailPage openHallApp native fail: ' + error.message);
        });
      return;
    }
    const params: Record<string, string> = { 'title': app.name, 'url': app.url, 'yyid': app.id, 'lx': '2' };
    this.pushLightApp(params);
  }

  /** type2：AppBean{LX:"2",YYMC,URL}+h5:true → e.a.v（直载 URL） */
  private openStyle(item: ZhyStyleBanner, name: string): void {
    const params: Record<string, string> = {
      'title': name, 'url': item.url, 'yyid': '', 'lx': '2', 'h5': '1'
    };
    this.pushLightApp(params);
  }

  /** type3：AppBean{LX:"2",YYID:h5_credit_clever,YYMC,URL}+h5:true → e.a.v */
  private openCourse(item: ZhyCourseBanner, name: string): void {
    const params: Record<string, string> = {
      'title': name, 'url': item.url, 'yyid': 'h5_credit_clever', 'lx': '2', 'h5': '1'
    };
    this.pushLightApp(params);
  }

  private pushLightApp(params: Record<string, string>): void {
    router.pushUrl({ url: 'pages/LightAppPage', params: params })
      .catch((error: BusinessError) => {
        ApiService.logError('CenterDetailPage pushLightApp fail: ' + error.message);
      });
  }

  /** type4 item / NewsActivity item：a.k(K1(),"",url) → H5 直载 */
  private openNewsUrl(url: string): void {
    if (url === '') {
      return;
    }
    const params: Record<string, string> = {
      'title': '', 'url': url, 'yyid': 'xgma_yyid', 'lx': '4', 'h5': '1'
    };
    this.pushLightApp(params);
  }

  /** tvMore“查看更多”→ "/main/NewsActivity"{jsonStr=news, from=center.name}（同页动态模式） */
  private openNewsList(sub: ZhySubModule): void {
    const params: Record<string, string> = {
      'newsJson': JSON.stringify(sub.news),
      'from': this.center.name
    };
    router.pushUrl({ url: 'pages/CenterDetailPage', params: params })
      .catch((error: BusinessError) => {
        ApiService.logError('CenterDetailPage openNewsList fail: ' + error.message);
      });
  }

  /** NewsListAdapter.f(long,String) → "yyyy-MM-dd" */
  private static formatDate(timestamp: number): string {
    if (!Number.isFinite(timestamp) || timestamp <= 0) {
      return '';
    }
    const date: Date = new Date(timestamp);
    const month: number = date.getMonth() + 1;
    const day: number = date.getDate();
    const monthText: string = month < 10 ? '0' + month : String(month);
    const dayText: string = day < 10 ? '0' + day : String(day);
    return date.getFullYear() + '-' + monthText + '-' + dayText;
  }

  /** 组标题行：3dp 白条 + 20sp 白组名（paddingH 12 marginTop 20） */
  @Builder
  moduleTitle(name: string) {
    Row() {
      Row()
        .width(1.5)
        .height(24)
        .borderRadius(15)
        .backgroundColor(Color.White)
        .margin({ top: 1, bottom: 1 })
      Text(name)
        .fontSize(20)
        .fontColor(Color.White)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .padding({ left: 4, right: 4 })
    }
    .width('100%')
    .padding({ left: 12, right: 12 })
    .margin({ top: 10 })
    .alignItems(VerticalAlign.Center)
  }

  /** OfficeHallView：4 列宫格（item 宽 = (w-25)/4 由 Grid 1fr 等价） */
  @Builder
  officeHall(sub: ZhySubModule) {
    Column() {
      this.moduleTitle(sub.name)
      Grid() {
        ForEach(sub.allApps, (app: ZhyAllApp) => {
          GridItem() {
            Column() {
              if (this.iconUrl(app.icon) === '') {
                Image($r('app.media.default_app_icon'))
                  .width(24)
                  .height(24)
                  .objectFit(ImageFit.Contain)
                  .margin({ top: 8 })
              } else {
                Image(this.iconUrl(app.icon))
                  .width(24)
                  .height(24)
                  .objectFit(ImageFit.Contain)
                  .margin({ top: 8 })
              }
              Text(app.name)
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor(Color.Black)
                .textAlign(TextAlign.Center)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .padding({ left: 2.5, right: 2.5 })
                .margin({ top: 7.5, bottom: 2.5 })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Center)
            .borderRadius(6)
            .backgroundColor(Color.White)
            .hoverEffect(HoverEffect.Highlight)
            .onClick(() => {
              this.openHallApp(app);
            })
          }
        }, (app: ZhyAllApp) => 'hall_' + app.id + '_' + app.name)
      }
      .columnsTemplate(AdaptiveLayoutHelper.buildColumnsTemplate(
        BreakpointSystem.getGridColumns(this.currentBreakpoint, 4)
      ))
      .rowsGap(4)
      .columnsGap(4)
      .width('100%')
      .padding({ left: 2.5, right: 2.5 })
      .margin({ top: 2.5 })
      .height(AdaptiveLayoutHelper.computeGridHeightVp(
        sub.allApps.length,
        BreakpointSystem.getGridColumns(this.currentBreakpoint, 4),
        62,
        4,
        6
      ))
    }
    .width('100%')
  }

  /** StudentStyleView：横滚学生风采（圆角 8 高 80vp + 底部黑半透明姓名/学院） */
  @Builder
  studentStyle(sub: ZhySubModule) {
    Column() {
      this.moduleTitle(sub.name)
      Scroll() {
        Row() {
          ForEach(sub.styleBanner, (item: ZhyStyleBanner) => {
            Stack({ alignContent: Alignment.Bottom }) {
              if (this.iconUrl(item.icon) === '') {
                Column()
                  .width(this.styleItemWidth(sub.styleBanner.length))
                  .height(80)
                  .backgroundColor(Color.White)
              } else {
                Image(this.iconUrl(item.icon))
                  .width(this.styleItemWidth(sub.styleBanner.length))
                  .height(80)
                  .objectFit(ImageFit.Cover)
                  .borderRadius(4)
              }
              Column() {
                Text(item.user_name)
                  .fontSize(14)
                  .fontColor(Color.White)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .padding({ left: 2.5, right: 2.5 })
                Text(item.dept_name)
                  .fontSize(12)
                  .fontColor(Color.White)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .padding({ left: 2.5, right: 2.5 })
                  .margin({ top: 4 })
              }
              .width('100%')
              .padding({ top: 2.5, bottom: 2.5 })
              .alignItems(HorizontalAlign.Start)
              .backgroundColor('#99000000')
              .borderRadius({ bottomLeft: 4, bottomRight: 4 })
            }
            .width(this.styleItemWidth(sub.styleBanner.length))
            .margin({ left: 2.5, right: 2.5 })
            .onClick(() => {
              this.openStyle(item, sub.name);
            })
          }, (item: ZhyStyleBanner) => 'style_' + item.user_name + '_' + item.dept_name)
        }
        .padding({ left: 2.5, right: 2.5 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .margin({ top: 2.5 })
    }
    .width('100%')
  }

  /** CourseShowView：Banner 轮播 65vp（标题行 XML gone 保真省略） */
  @Builder
  courseShow(sub: ZhySubModule) {
    Column() {
      Swiper() {
        ForEach(sub.courseBanner, (item: ZhyCourseBanner) => {
          Stack() {
            if (this.iconUrl(item.icon) === '') {
              Image($r('app.media.default_app_icon'))
                .width('100%')
                .height('100%')
                .objectFit(ImageFit.Cover)
            } else {
              Image(this.iconUrl(item.icon))
                .width('100%')
                .height('100%')
                .objectFit(ImageFit.Cover)
            }
          }
          .width('100%')
          .height('100%')
          .onClick(() => {
            this.openCourse(item, sub.name);
          })
        }, (item: ZhyCourseBanner) => 'course_' + item.id + '_' + item.name)
      }
      .autoPlay(true)
      .interval(3000)
      .indicator(new DotIndicator().selectedColor('#FFFFFF'))
      .borderRadius(5)
      .width('100%')
      .height(65)
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 10, bottom: 5 })
    .alignItems(HorizontalAlign.Center)
  }

  /** CenterNewsView：白卡圆角 8 ≤5 条新闻 + 查看更多 */
  @Builder
  centerNews(sub: ZhySubModule, accent: string) {
    Column() {
      this.moduleTitle(sub.name)
      Column() {
        Column() {
          List() {
            ForEach(sub.news.slice(0, 5), (item: ZhyNews) => {
              ListItem() {
                Column() {
                  Text(item.name)
                    .fontSize(15)
                    .fontColor(Color.Black)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .padding({ left: 6, right: 6, top: 5, bottom: 5 })
                    .width('100%')
                  Row() {
                    Row()
                      .width('100%')
                      .height(0.25)
                      .backgroundColor(accent)
                  }
                  .width('100%')
                  .padding({ left: 5, right: 5 })
                }
                .width('100%')
                .onClick(() => {
                  this.openNewsUrl(item.url);
                })
              }
            }, (item: ZhyNews) => 'news_' + item.id + '_' + item.name)
          }
          .width('100%')
          .height(Math.min(sub.news.length, 5) * 26 + 6)
          .scrollBar(BarState.Off)

          Text('查看更多')
            .fontSize(14)
            .fontColor(accent)
            .textAlign(TextAlign.Center)
            .width('100%')
            .padding({ top: 5, bottom: 5 })
            .onClick(() => {
              // CenterDetailActivity L56-L61 → /main/NewsActivity{jsonStr, from}
              this.openNewsList(sub);
            })
        }
        .width('100%')
        .borderRadius(4)
        .backgroundColor(Color.White)
        .padding({ left: 2.5, right: 2.5, top: 2.5 })
      }
      .width('100%')
      .padding({ left: 6, right: 6, top: 5 })
    }
    .width('100%')
  }

  /** NewsActivity 列表项（mobile_campus_news_list_item.xml + NewsListAdapter） */
  @Builder
  newsCell(item: ZhyNews) {
    Column() {
      Text(item.name)
        .fontSize(16)
        .fontColor(Color.Black)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      Row() {
        Text(this.newsFrom)
          .fontSize(14)
          .fontColor('#999999')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding({ right: 10 })
          .layoutWeight(1)
        Text(CenterDetailPage.formatDate(item.create_time))
          .fontSize(14)
          .fontColor('#999999')
      }
      .width('100%')
      .margin({ top: 5 })
      .alignItems(VerticalAlign.Center)
      Row()
        .width('100%')
        .height(0.5)
        .backgroundColor('#F5F5F5')
        .margin({ top: 10 })
    }
    .width('100%')
    .padding(10)
    .backgroundColor(Color.White)
    .onClick(() => {
      this.openNewsUrl(item.url);
    })
  }

  /** toolbar_normal：中心模式 = CenterBean.name；动态模式 = "动态"（NewsActivity.T1 固定文案） */
  @Builder
  detailToolbar() {
    Row() {
      Row() {
        Image($r('app.media.nav_back_btn'))
          .width(20)
          .height(20)
          .objectFit(ImageFit.Contain)
          .padding({ left: 15, right: 5 })
          .hoverEffect(HoverEffect.Highlight)
          .onClick(() => {
            router.back();
          })
        Text(this.toolbarTitle())
          .fontSize(17)
          .fontColor($r('app.color.common_color_1'))
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Blank()
          .width(30)
      }
      .width('100%')
      .height(44)
      .padding({ left: this.avoidAreaLeftVp, right: this.avoidAreaRightVp })
      .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(44)
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.main_bg'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
  }

  private toolbarTitle(): string {
    if (this.newsMode) {
      return '动态';
    }
    return this.center.name === '' ? '中心详情' : this.center.name;
  }

  build() {
    Column() {
      this.detailToolbar()

      if (this.newsMode) {
        if (this.newsList.length === 0) {
          Scroll() {
            Column() {
              Text('暂无内容')
                .fontSize(14)
                .fontColor($r('app.color.explain_color'))
            }
            .width('100%')
            .constraintSize({ minHeight: 320 })
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
          }
          .width('100%')
          .layoutWeight(1)
          .backgroundColor($r('app.color.white'))
        } else {
          List() {
            ForEach(this.newsList, (item: ZhyNews, index: number) => {
              ListItem() {
                this.newsCell(item)
              }
            }, (item: ZhyNews, index: number) => 'nl_' + item.id + '_' + index)
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .padding({ bottom: this.avoidAreaBottomVp })
          .backgroundColor($r('app.color.white'))
        }
      } else if (this.center.subModuleList.length === 0) {
        // 无路由参（y() jsonStr 缺失）→ 空态（禁编造）
        Scroll() {
          Column() {
            Text('暂无内容')
              .fontSize(14)
              .fontColor($r('app.color.explain_color'))
          }
          .width('100%')
          .constraintSize({ minHeight: 320 })
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(this.bgColor)
      } else {
        Scroll() {
          Column() {
            ForEach(this.center.subModuleList, (sub: ZhySubModule, index: number) => {
              if (sub.type === '1') {
                this.officeHall(sub)
              } else if (sub.type === '2') {
                this.studentStyle(sub)
              } else if (sub.type === '3') {
                this.courseShow(sub)
              } else if (sub.type === '4') {
                this.centerNews(sub, this.bgColor)
              }
            }, (sub: ZhySubModule, index: number) => 'sub_' + sub.type + '_' + sub.name + '_' + index)
            // CenterBottomAdapter：20dp 底部空白
            Row()
              .width('100%')
              .height(Math.max(10, this.avoidAreaBottomVp))
          }
          .width('100%')
          .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
          .alignSelf(ItemAlign.Center)
          .padding({ left: this.avoidAreaLeftVp, right: this.avoidAreaRightVp })
        }
        .scrollable(ScrollDirection.Vertical)
        .scrollBar(BarState.Off)
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(this.bgColor)
      }
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }
}
