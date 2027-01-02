interface TodoCardItem {
  title: string;
  time: string;
}

interface ExamCardItem {
  title: string;
  time: string;
  place: string;
}

/**
 * R7 今日待办 / 最近考试 2×2 桌面服务卡片。
 * 数据由 WidgetDataHelper 从本地 Preferences 缓存读取（无缓存显示空态）；点击跳转 TodoPage / ExamPage。
 */
@Entry
@Component
struct TodoExamWidgetCard {
  @LocalStorageProp('todoItems') todoItems: TodoCardItem[] = [];
  @LocalStorageProp('examItems') examItems: ExamCardItem[] = [];
  @LocalStorageProp('todoCount') todoCount: number = 0;
  @LocalStorageProp('examCount') examCount: number = 0;

  private firstTodo(): TodoCardItem | null {
    return this.todoItems.length > 0 ? this.todoItems[0] : null;
  }

  private firstExam(): ExamCardItem | null {
    return this.examItems.length > 0 ? this.examItems[0] : null;
  }

  private openPage(targetPage: string): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: { targetPage: targetPage }
    });
  }

  private todoBadge(): string {
    const count: number = this.todoCount > this.todoItems.length ? this.todoItems.length : this.todoCount;
    return count > 0 ? String(count) + '项' : '';
  }

  @Builder
  todoSection() {
    Column() {
      Row() {
        Text('今日待办')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor('#333333')
          .layoutWeight(1)
        Text(this.todoBadge())
          .fontSize(10)
          .fontColor('#1B68B7')
      }
      .width('100%')

      if (this.firstTodo() !== null) {
        Text((this.firstTodo() as TodoCardItem).title)
          .fontSize(12)
          .fontColor('#333333')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 4 })
        Text((this.firstTodo() as TodoCardItem).time)
          .fontSize(10)
          .fontColor('#999999')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 2 })
      } else {
        Text('暂无待办')
          .fontSize(11)
          .fontColor('#999999')
          .width('100%')
          .margin({ top: 8 })
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 10, right: 10, top: 8, bottom: 6 })
    .onClick(() => {
      this.openPage('pages/TodoPage');
    })
  }

  @Builder
  examSection() {
    Column() {
      Row() {
        Text('最近考试')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor('#333333')
          .layoutWeight(1)
        Text(this.examCount > 0 ? String(this.examCount) + '场' : '')
          .fontSize(10)
          .fontColor('#97000C')
      }
      .width('100%')

      if (this.firstExam() !== null) {
        Text((this.firstExam() as ExamCardItem).title)
          .fontSize(12)
          .fontColor('#333333')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 4 })
        Text((this.firstExam() as ExamCardItem).time)
          .fontSize(10)
          .fontColor('#999999')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .margin({ top: 2 })
      } else {
        Text('暂无考试')
          .fontSize(11)
          .fontColor('#999999')
          .width('100%')
          .margin({ top: 8 })
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 10, right: 10, top: 6, bottom: 8 })
    .onClick(() => {
      this.openPage('pages/ExamPage');
    })
  }

  build() {
    Column() {
      this.todoSection()
      Divider()
        .color('#F0F0F0')
        .strokeWidth(0.5)
        .margin({ left: 10, right: 10 })
      this.examSection()
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
  }
}
