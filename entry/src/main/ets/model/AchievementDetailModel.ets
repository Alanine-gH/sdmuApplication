/**
 * 科研“我的成果”数据模型 — 源码字段 1:1。
 *
 * 【源码证据】
 *   temp/jadx_final/sources/com/lysoft/android/lyyd/reimburse/entity/AchievementList.java L6-L13：
 *     public class AchievementList implements INotProguard {
 *       public long ACHIEVEMENTS_DATA;
 *       public String ACHIEVEMENTS_MEMBER;
 *       public String ACHIEVEMENTS_NAME;
 *       public String ACHIEVEMENTS_NUMBER;
 *       public String ACHIEVEMENTS_TYPE;
 *       public String STATUS;
 *     }
 *   字段使用点：
 *   - AchievementListActivity.c.getView L153-L161：ACHIEVEMENTS_NUMBER/NAME/TYPE 直接 setText，
 *     ACHIEVEMENTS_DATA>0 时按 SimpleDateFormat("yyyy-MM-dd").format(new Date(ms)) 显示，否则 "——"；
 *     ACHIEVEMENTS_MEMBER 不在列表行展示（item_achievement.xml L64-L86 tvPeople 容器 visibility=gone）。
 *   - AchievementListActivity.b.onItemClick L77-L80：点击行 → AchievementDetailDialog.o(item.ACHIEVEMENTS_MEMBER)。
 *   - AchievementDetailDialog.o L39-L41：tvPeople.setText(str)，即弹窗只展示“成果成员”这一个字段。
 * STATUS 仅属实体，列表与弹窗均未使用，保留字段以忠实 Gson 模型（不参与 UI）。
 */
export class AchievementDetailBean {
  ACHIEVEMENTS_DATA: number = 0;
  ACHIEVEMENTS_MEMBER: string = '';
  ACHIEVEMENTS_NAME: string = '';
  ACHIEVEMENTS_NUMBER: string = '';
  ACHIEVEMENTS_TYPE: string = '';
  STATUS: string = '';
}

/**
 * 页面化弹窗的路由参数键（沿用源码实体字段名，避免自造字段）。
 * 证据：AchievementListActivity.b.onItemClick L78 → AchievementDetailDialog.o(String str) L39。
 */
export class AchievementRouteKey {
  static readonly MEMBER: string = 'ACHIEVEMENTS_MEMBER';
}
