import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ApiService } from '../network/ApiService';

/**
 * 学生搜索本地历史模型 —— 源码 score/entity/HistoryRecord.java + score/b/a.java
 * （StudentSearchSharePreferencesUtil）+ score/d/b.java 静态历史方法（h/p/q/f/e）。
 *
 * 【字段】HistoryRecord.java:6-9：仅 public String xh; public String xm;（本页只展示 xm，
 *   mobile_campus_score_item_history_record 的 history_record_student_class 源码从不赋值）。
 * 【存储】score/b/a.java:10-24：SharedPreferences 名 "student_search"，键 = b.a()
 *   = "_" + schoolId + "_" + userId（lifemanager/d/b.java:7-9），值为 Gson 序列化的
 *   List<HistoryRecord> 字符串；空串直接丢弃不落库。
 * 【容量】score/d/b.java:208-226 q()：最多 4 条（长度已满 4 先移除末位），新记录插到首位，
 *   并从下标 1 起去重同 xm。
 * 【删除】score/d/b.java:183-197 f()：按 xm 命中删除后整表回写。
 */

/** HistoryRecord（score/entity/HistoryRecord.java）：历史搜索行 */
export class StudentSearchHistory {
  xh: string = '';
  xm: string = '';
}

/** 历史搜索读写（源 StudentSearchSharePreferencesUtil + StudentSearchPImpl 静态方法） */
export class StudentSearchHistoryStore {
  /** score/b/a.java:12：getSharedPreferences("student_search", 0) */
  static readonly PREF_NAME: string = 'student_search';
  /** score/d/b.java:214：q() 中 if (listH.size() == 4) remove(size()-1) */
  static readonly MAX_SIZE: number = 4;

  /**
   * 源码 score/d/b.java:199-202 h()：读 JSON 并反序列化为 List<HistoryRecord>。
   * 源码解析失败返回 null；此处统一返回空表（调用侧 q()/f() 对 null 与空表同分支处理）。
   */
  static load(ctx: common.UIAbilityContext, key: string): StudentSearchHistory[] {
    const list: StudentSearchHistory[] = [];
    try {
      const store: preferences.Preferences =
        preferences.getPreferencesSync(ctx, { name: StudentSearchHistoryStore.PREF_NAME });
      const raw: preferences.ValueType = store.getSync(key, '');
      if (typeof raw !== 'string' || (raw as string) === '') {
        return list;
      }
      const parsed: Object = JSON.parse(raw as string) as Object;
      for (const one of ApiService.extractArray(parsed)) {
        const rec: Record<string, Object> = ApiService.asRecord(one);
        const bean: StudentSearchHistory = new StudentSearchHistory();
        bean.xh = ApiService.pick(rec, ['xh']);
        bean.xm = ApiService.pick(rec, ['xm']);
        list.push(bean);
      }
    } catch (error) {
      const err = error as BusinessError;
      ApiService.logError('student_search load fail: ' + err.message);
    }
    return list;
  }

  /** 源码 score/d/b.java:204-206 p(list)：Gson 序列化整表回写（a.e 内部空串丢弃，这里直接写 JSON） */
  static save(ctx: common.UIAbilityContext, key: string, list: StudentSearchHistory[]): void {
    try {
      const store: preferences.Preferences =
        preferences.getPreferencesSync(ctx, { name: StudentSearchHistoryStore.PREF_NAME });
      store.putSync(key, JSON.stringify(list));
      store.flushSync();
    } catch (error) {
      const err = error as BusinessError;
      ApiService.logError('student_search save fail: ' + err.message);
    }
  }

  /** 源码 score/d/b.java:208-226 q()：满 4 先删末位 → 插首位 → 下标 1 起去重同 xm */
  static add(ctx: common.UIAbilityContext, key: string, record: StudentSearchHistory): StudentSearchHistory[] {
    const list: StudentSearchHistory[] = StudentSearchHistoryStore.load(ctx, key);
    if (list.length === StudentSearchHistoryStore.MAX_SIZE) {
      list.pop();
    }
    list.unshift(record);
    for (let i = 1; i < list.length; i++) {
      if (list[i].xm === record.xm) {
        list.splice(i, 1);
        break;
      }
    }
    StudentSearchHistoryStore.save(ctx, key, list);
    return list;
  }

  /**
   * 源码 score/d/b.java:183-197 f()：按 xm 命中删除后回写。
   * 源代码在 h()==null 分支会把该记录重新 add 进去（反编译可见缺陷），此处按“删除”语义落库。
   */
  static remove(ctx: common.UIAbilityContext, key: string, record: StudentSearchHistory): StudentSearchHistory[] {
    const list: StudentSearchHistory[] = StudentSearchHistoryStore.load(ctx, key);
    for (let i = 0; i < list.length; i++) {
      if (list[i].xm === record.xm) {
        list.splice(i, 1);
        break;
      }
    }
    StudentSearchHistoryStore.save(ctx, key, list);
    return list;
  }

  /** 源码 score/d/b.java:179-181 e()：清空全部历史（p(new ArrayList())） */
  static clear(ctx: common.UIAbilityContext, key: string): void {
    StudentSearchHistoryStore.save(ctx, key, []);
  }
}
