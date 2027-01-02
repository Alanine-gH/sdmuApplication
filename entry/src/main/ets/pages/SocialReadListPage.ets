import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { TitleBar } from '../components/TitleBar';
import { LoadingView } from '../components/LoadingView';
import { EmptyView } from '../components/EmptyView';
import { ApiService, BizJsonResult } from '../network/ApiService';
import { SocialReadApi } from '../network/SocialReadApi';
import { SocialReadArticle, SocialReadRoute, SocialReadTime } from '../model/SocialReadModel';
import { Constants } from '../data/Constants';
import { BreakpointSystem } from '../common/BreakpointSystem';

/**
 * 校园动态「阅读」列表页 — 源码级翻译 ReadActivity（social/social/view/ReadActivity.java，180 行）
 * + ReadAdapter（social/social/adapter/ReadAdapter.java，88 行）+ ReadPresenter（social/d/c/g.java）。
 * 注意：本页不是 OA 待阅/传阅（TodoReadPage/CirculateReadPage），也不是图书馆借阅（ReadingPage）。
 *
 * 【入口】NewNewsActivity.java:111-119 "更多"（freshthings_click_more）→ ReadActivity.class（无 extras）；
 *         NewNewsActivityEx.java:107-115 同上。HAP 由 SocialNewsPage / SocialNewNewsPage "更多 >" 接入。
 * 【布局】common_refresh_lv_rl_toolbar：TitleBar("阅读"，R.string.scoial_read) +
 *         PullToRefreshLayout(Refresh) + ListView(List) + 头部 divider_horizontal_grey_normal(8dp #f2f2f2)
 *         + 列表项 social_read_item_list + 尾部 R2() "没有更多了哦"。
 * 【数据】f1()/f2()：p.b(1, m=10) → SocialModel.o → GET freshpapers {pageNum,pageSize} @ LIANYI(push 域)。
 *         下拉 a.a()：l=1 重拉第 1 页；上拉 a.b()：p.b(l+1, 10) 追加。
 *         push 域当前不可达 → 真实错误态，绝不 mock 文章。
 * 【列表项 ReadAdapter.getView】COVER(110×60 fitXY) + TITLE(14fp common_color_1 max3 行) +
 *         e.h(PUBLISHTIME, SERVERSTIMES, "") + VIEWNUM+"  阅读"；底部分隔线 divider_horizontal_grey_thin。
 * 【点击 ReadActivity.java:59-72】跳过 header；埋点 reading_click_article（HAP 无统计 SDK，略）；
 *         VIEWNUM 本地 +1 刷新；Intent url=URL、id=XLH → ReadDetailActivity（HAP SocialReadDetailPage）。
 * 【尾视图 ReadActivity.java:75-82,138-151】第 1 页不足 10 条：隐藏尾部并禁上拉；
 *         后续页不足 10 条：显示"没有更多了哦"并禁上拉；满 10 条允许继续上拉。
 * 【状态 138-174】成功空列表→空态；失败且无内容→错误态（重试=重新拉第 1 页）。
 *         加载更多失败保留已有列表并提供重试（不丢已加载内容）。
 */
@Entry
@Component
struct SocialReadListPage {
  @State articles: SocialReadArticle[] = [];
  @State viewState: string = 'loading';
  @State refreshing: boolean = false;
  @State loadingMore: boolean = false;
  @State loadMoreFailed: boolean = false;
  @State noMore: boolean = false;
  @State showNoMoreTip: boolean = false;
  @StorageProp('currentBreakpoint') currentBreakpoint: string = 'sm';
  @StorageProp('avoidAreaBottomVp') avoidAreaBottomVp: number = 0;
  /** 源码 l：最后一次成功加载的页码 */
  private page: number = 0;
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.fetchFirstPage();
  }

  /** 源码 f1()/f2()：进入即 p.b(1, m, r)，加载态 */
  private fetchFirstPage(): void {
    this.viewState = 'loading';
    this.refreshing = false;
    this.loadingMore = false;
    this.loadMoreFailed = false;
    this.fetchPage(1);
  }

  /** 源码 a.a()（下拉）：this.l = 1; p.b(1, m) */
  private onPullRefresh(): void {
    this.refreshing = true;
    this.loadMoreFailed = false;
    this.fetchPage(1);
  }

  /** 源码 a.b()（上拉）：p.b(this.l + 1, m)；满页且未在加载时才会触发 */
  private loadNextPage(): void {
    if (this.loadingMore || this.refreshing || this.noMore || this.viewState !== 'content') {
      return;
    }
    this.loadingMore = true;
    this.loadMoreFailed = false;
    this.fetchPage(this.page + 1);
  }

  /** ReadPresenter.b → SocialModel.o → GET freshpapers（10 条/页） */
  private fetchPage(pageNum: number): void {
    SocialReadApi.getFreshPapers(pageNum, SocialReadRoute.PAGE_SIZE)
      .then((result: BizJsonResult) => {
        if (result.code !== 0) {
          this.handlePageFailure(pageNum, 'code=' + result.code + ' msg=' + result.message);
          return;
        }
        this.handlePageSuccess(pageNum, ApiService.extractArray(result.data));
      })
      .catch((error: BusinessError) => {
        this.handlePageFailure(pageNum, 'fail: ' + error.message);
      });
  }

  /** 源码 i(list, page)（ReadActivity.java:138-174）：替换/追加、尾视图显隐、空态 */
  private handlePageSuccess(pageNum: number, rows: Object[]): void {
    const list: SocialReadArticle[] = SocialReadArticle.listFrom(rows);
    this.page = pageNum;
    this.articles = pageNum === 1 ? list : this.articles.concat(list);
    this.noMore = list.length < SocialReadRoute.PAGE_SIZE;
    this.showNoMoreTip = pageNum !== 1 && this.noMore;
    this.viewState = this.articles.length > 0 ? 'content' : 'empty';
    this.refreshing = false;
    this.loadingMore = false;
    this.loadMoreFailed = false;
  }

  /** 源码 166-170 失败分支：无缓存→NETWORK_ERROR；加载更多失败保留列表并允许重试 */
  private handlePageFailure(pageNum: number, reason: string): void {
    ApiService.logError('freshpapers ' + reason);
    this.refreshing = false;
    this.loadingMore = false;
    if (pageNum === 1) {
      if (this.articles.length === 0) {
        this.viewState = 'error';
      }
    } else {
      this.loadMoreFailed = true;
    }
  }

  /** 源码 b.onItemClick（ReadActivity.java:59-72）：本地 VIEWNUM+1 刷新 → ReadDetailActivity{url,id} */
  private onArticleTap(article: SocialReadArticle, index: number): void {
    const updated: SocialReadArticle[] = this.articles.slice();
    updated[index] = article.bumpedViewNum();
    this.articles = updated;
    router.pushUrl({
      url: SocialReadRoute.DETAIL_PAGE,
      params: { 'url': article.URL, 'id': article.XLH }
    });
  }

  private coverSrc(cover: string): string {
    return cover.startsWith('http') ? cover : Constants.SOCKET_HOST + '/' + cover;
  }

  private articleTime(article: SocialReadArticle): string {
    return SocialReadTime.relative(article.PUBLISHTIME, article.SERVERSTIMES);
  }

  /** 头部灰色分隔条 divider_horizontal_grey_normal：8dp、common_color_6 #f2f2f2 */
  @Builder
  topDivider() {
    Row()
      .width('100%')
      .height(8)
      .backgroundColor($r('app.color.common_color_6'))
  }

  /** 封面 110×60：源码 ImageView scaleType=fitXY（无图时灰底占位，不编造图片） */
  @Builder
  articleCover(cover: string) {
    if (cover !== '') {
      Image(this.coverSrc(cover))
        .width(110)
        .height(60)
        .objectFit(ImageFit.Fill)
        .backgroundColor($r('app.color.common_color_6'))
        .margin({ right: 15 })
    } else {
      Row()
        .width(110)
        .height(60)
        .backgroundColor($r('app.color.common_color_6'))
        .margin({ right: 15 })
    }
  }

  /** social_read_item_list.xml：110×60 封面 + 标题 + 相对时间 + VIEWNUM+"  阅读" + 细分隔线 */
  @Builder
  articleItem(article: SocialReadArticle, index: number) {
    Column() {
      Row() {
        this.articleCover(article.COVER)
        Column() {
          Text(article.TITLE)
            .fontSize(14)
            .fontColor($r('app.color.common_color_1'))
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Row() {
            Text(this.articleTime(article))
              .fontSize(12)
              .fontColor($r('app.color.common_color_3'))
              .layoutWeight(1)
            Text(article.VIEWNUM + '  阅读')
              .fontSize(12)
              .fontColor($r('app.color.common_color_3'))
          }
          .width('100%')
          .margin({ top: 10 })
          .alignItems(VerticalAlign.Bottom)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 15, top: 10, right: 15, bottom: 10 })
      .alignItems(VerticalAlign.Center)

      Divider()
        .color($r('app.color.divider_grey'))
        .strokeWidth(0.5)
        .width('100%')
    }
    .width('100%')
    .backgroundColor($r('app.color.white'))
    .hoverEffect(HoverEffect.Highlight)
    .onClick(() => {
      this.onArticleTap(article, index);
    })
  }

  /** 尾部：源码 R2() "没有更多了哦"；加载更多中转圈；失败点击重试 */
  @Builder
  listFooter() {
    Row() {
      if (this.loadingMore) {
        LoadingProgress()
          .width(20)
          .height(20)
          .color($r('app.color.sdmu_primary'))
        Text('加载中...')
          .fontSize(12)
          .fontColor($r('app.color.common_color_3'))
          .margin({ left: 8 })
      } else if (this.loadMoreFailed) {
        Text('加载失败，点击重试')
          .fontSize(12)
          .fontColor($r('app.color.common_color_3'))
          .padding(8)
          .onClick(() => {
            this.loadNextPage();
          })
      } else if (this.showNoMoreTip) {
        Text('没有更多了哦')
          .fontSize(12)
          .fontColor($r('app.color.common_color_3'))
          .padding(8)
      }
    }
    .width('100%')
    .height(44)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
  }

  /** 失败态（无内容时）：error_view 样式与项目社交页一致（图标 + 提示 + 重试） */
  @Builder
  errorView() {
    Column() {
      Image($r('app.media.mobile_campus_page_internet'))
        .width(120)
        .objectFit(ImageFit.Contain)
      Text('网络好像有点问题，过一会再试吧')
        .fontSize(14)
        .fontColor($r('app.color.sdmu_text_hint'))
        .margin({ top: 16 })
      Text('重试')
        .fontSize(15)
        .fontColor($r('app.color.white'))
        .padding({ left: 17, right: 17, top: 4, bottom: 4 })
        .backgroundColor($r('app.color.blue_default'))
        .margin({ top: 16 })
        .hoverEffect(HoverEffect.Highlight)
        .onClick(() => {
          this.fetchFirstPage();
        })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  /** 内容态：Refresh（下拉重置第 1 页）+ List（onReachEnd 上拉下一页 + 尾视图） */
  @Builder
  contentView() {
    Refresh({ refreshing: this.refreshing }) {
      List({ scroller: this.scroller }) {
        ListItem() {
          this.topDivider()
        }
        ForEach(this.articles, (article: SocialReadArticle, index: number) => {
          ListItem() {
            this.articleItem(article, index)
          }
        }, (article: SocialReadArticle, index: number) => String(index) + '-' + article.XLH + '-' + article.VIEWNUM)
        if (this.loadingMore || this.loadMoreFailed || this.showNoMoreTip) {
          ListItem() {
            this.listFooter()
          }
        }
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .contentEndOffset(this.avoidAreaBottomVp > 0 ? this.avoidAreaBottomVp : 0)
      .constraintSize({ maxWidth: BreakpointSystem.getContentMaxWidth(this.currentBreakpoint) })
      .onReachEnd(() => {
        this.loadNextPage();
      })
    }
    .width('100%')
    .layoutWeight(1)
    .onRefreshing(() => {
      this.onPullRefresh();
    })
  }

  build() {
    Column() {
      TitleBar({ title: SocialReadRoute.TITLE_READ, showBack: true })
      if (this.viewState === 'loading') {
        LoadingView()
      } else if (this.viewState === 'empty') {
        Column() {
          EmptyView({ tipText: '暂无内容' })
        }
        .width('100%')
        .layoutWeight(1)
      } else if (this.viewState === 'error') {
        this.errorView()
      } else {
        this.contentView()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.main_bg'))
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }
}
