import { describe, it, expect } from '@ohos/hypium';
import { SsoLoginModel, SsoLoginParams, SsoLoginSubmit, SSOEntity } from '../main/ets/model/SsoLoginModel';
import { SchoolLocationTime } from '../main/ets/model/SchoolLocationModel';
import { FingerCdjsBindModel, CasUserEntity, CasBindCredentials } from '../main/ets/model/FingerCdjsBindModel';
import {
  ContactDepartmentPerson,
  contactDepartmentPhoneOf,
  contactDepartmentGenderColor
} from '../main/ets/model/ContactDepartmentModel';
import {
  BreakfastReportRoute,
  BreakfastReportRouteKey,
  BreakfastReportRouteParams,
  BreakfastReportNav
} from '../main/ets/model/BreakfastReportModel';
import { UserSelectorTree, SelectorUser, SelectorDepartment } from '../main/ets/model/UserSelectorModel';
import {
  OaScheduleDetail,
  ScheduleDetail,
  toScheduleDetail,
  isDigitsOnly,
  resolveNotifyIndex,
  resolveImportanceValue,
  resolveTagText,
  resolveNotifyDisplay,
  looksLikeHtml
} from '../main/ets/model/ScheduleOADetailModel';
import { TodoDetailField, TodoDetailView, TodoOption, TodoDetailFileItem } from '../main/ets/model/TodoDetailModel';
import { OaWorkApplyAttach } from '../main/ets/model/OaTodoModel';
import {
  FeedbackDetailRecord,
  FeedbackDetailReply,
  FeedbackChatItem,
  FeedbackChatImage,
  formatFeedbackTime,
  feedbackImageUrl,
  splitFeedbackImgs,
  buildFeedbackChatItems,
  groupFeedbackImages
} from '../main/ets/model/FeedbackDetailModel';
import { Api } from '../main/ets/network/Api';
import {
  AuditCourseItem,
  AuditCourseGroup,
  AuditCourseFilterState,
  auditWeekdayChar,
  buildAuditWeekTime,
  buildAuditTimeText,
  parseAddResult
} from '../main/ets/model/AuditCourseModel';

/**
 * v3.6.0 复核整改：新增页面/模型纯函数单测。
 * 仅覆盖无网络/无持久化副作用的纯逻辑（解析、映射、展示规则、选择树计数），不 mock 接口。
 */
export default function v36PagesTest() {
  describe('v36PagesTest', () => {
    it('ssoParseExtrasOnlyAcceptsStrings', 0, () => {
      const extras: Record<string, Object> = {
        'userId': 'u1',
        'appId': 'a1',
        'token': 123,
        'signature': 'sig'
      };
      const p: SsoLoginParams = SsoLoginModel.parseExtras(extras);
      expect(p.userId).assertEqual('u1');
      expect(p.appId).assertEqual('a1');
      expect(p.token).assertEqual('');
      expect(p.signature).assertEqual('sig');
      expect(p.hasRequiredFields()).assertFalse();
    });

    it('ssoPickUriPrefersUriThenData', 0, () => {
      const both: Record<string, Object> = { 'uri': 'sdgy://a?x=1', 'data': 'sdgy://b?y=2' };
      expect(SsoLoginModel.pickUri(both)).assertEqual('sdgy://a?x=1');
      const dataOnly: Record<string, Object> = { 'uri': '', 'data': 'sdgy://b?y=2' };
      expect(SsoLoginModel.pickUri(dataOnly)).assertEqual('sdgy://b?y=2');
      const none: Record<string, Object> = {};
      expect(SsoLoginModel.pickUri(none)).assertEqual('');
    });

    it('ssoParseUriValidAndDecoded', 0, () => {
      const uri: string = 'sdgy://mobile.campus.sso?userId=u%201&appId=a1&token=t1&signature=s1';
      const p: SsoLoginParams | null = SsoLoginModel.parseUri(uri);
      expect(p !== null).assertTrue();
      if (p !== null) {
        expect(p.userId).assertEqual('u 1');
        expect(p.appId).assertEqual('a1');
        expect(p.token).assertEqual('t1');
        expect(p.signature).assertEqual('s1');
        expect(p.hasRequiredFields()).assertTrue();
      }
    });

    it('ssoParseUriFirstValueWins', 0, () => {
      const uri: string = 'sdgy://mobile.campus.sso?userId=first&userId=second&token=t1';
      const p: SsoLoginParams | null = SsoLoginModel.parseUri(uri);
      expect(p !== null).assertTrue();
      if (p !== null) {
        expect(p.userId).assertEqual('first');
        expect(p.appId).assertEqual('');
      }
    });

    it('ssoParseUriRejectsOtherSchemeOrHost', 0, () => {
      expect(SsoLoginModel.parseUri('https://mobile.campus.sso?userId=u')).assertNull();
      expect(SsoLoginModel.parseUri('sdgy://mobile.campus.ssoX?userId=u')).assertNull();
      expect(SsoLoginModel.parseUri('sdgy://other?userId=u')).assertNull();
    });

    it('ssoParseUriNoQueryGivesEmptyParams', 0, () => {
      const p: SsoLoginParams | null = SsoLoginModel.parseUri('sdgy://mobile.campus.sso');
      expect(p !== null).assertTrue();
      if (p !== null) {
        expect(p.hasRequiredFields()).assertFalse();
      }
    });

    it('ssoParseUriInvalidPercentKeepsRaw', 0, () => {
      const p: SsoLoginParams | null = SsoLoginModel.parseUri('sdgy://mobile.campus.sso?userId=%E0%A4%A&token=t');
      expect(p !== null).assertTrue();
      if (p !== null) {
        expect(p.userId).assertEqual('%E0%A4%A');
      }
    });

    it('ssoSubmitBuildCarriesAllRequiredAndDeviceFields', 0, () => {
      const p: SsoLoginParams = new SsoLoginParams();
      p.userId = 'u1';
      p.appId = 'a1';
      p.token = 't1';
      p.signature = 's1';
      const body: Record<string, Object> = SsoLoginSubmit.build(p);
      expect(body['userId']).assertEqual('u1');
      expect(body['appId']).assertEqual('a1');
      expect(body['token']).assertEqual('t1');
      expect(body['signature']).assertEqual('s1');
      expect(body['city']).assertEqual('');
      expect(body['province']).assertEqual('');
      expect(body['deviceType']).assertEqual('1');
      expect(typeof body['clientVersion']).assertEqual('string');
      expect(typeof body['serverApiVersion']).assertEqual('string');
      expect(typeof body['androidClientVersionCode']).assertEqual('string');
      expect(typeof body['deviceModel']).assertEqual('string');
      expect(typeof body['deviceVersion']).assertEqual('string');
      expect(typeof body['deviceId']).assertEqual('string');
      expect(body['latitude']).assertEqual('');
      expect(body['longitude']).assertEqual('');
      expect(body['imei']).assertEqual('');
      expect(body['checkCode'] === undefined).assertTrue();
      expect(body['phoneNum'] === undefined).assertTrue();
    });

    it('ssoParseEntityFromJsonString', 0, () => {
      const raw: string = '{"appId":"a1","signature":"s1","timestamp":"1730000000","token":"t1","userId":"u1"}';
      const e: SSOEntity | null = SsoLoginModel.parseSsoEntity(raw);
      expect(e !== null).assertTrue();
      if (e !== null) {
        expect(e.appId).assertEqual('a1');
        expect(e.signature).assertEqual('s1');
        expect(e.token).assertEqual('t1');
        expect(e.userId).assertEqual('u1');
        expect(e.timestamp).assertEqual(1730000000);
      }
    });

    it('ssoParseEntityFromObjectAndNumberTimestamp', 0, () => {
      const rec: Record<string, Object> = { 'userId': 'u2', 'timestamp': 42 };
      const e: SSOEntity | null = SsoLoginModel.parseSsoEntity(rec);
      expect(e !== null).assertTrue();
      if (e !== null) {
        expect(e.userId).assertEqual('u2');
        expect(e.timestamp).assertEqual(42);
        expect(e.token).assertEqual('');
      }
    });

    it('ssoParseEntityRejectsEmptyMalformedAndArray', 0, () => {
      expect(SsoLoginModel.parseSsoEntity('')).assertNull();
      expect(SsoLoginModel.parseSsoEntity('not-json')).assertNull();
      expect(SsoLoginModel.parseSsoEntity('[]')).assertNull();
      expect(SsoLoginModel.parseSsoEntity('null')).assertNull();
    });

    it('schoolLocationTimePatternAndNowFormat', 0, () => {
      expect(SchoolLocationTime.CARD_TIME_PATTERN).assertEqual('yyyy-MM-dd HH:mm');
      const now: string = SchoolLocationTime.nowCardTime();
      expect(/^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$/.test(now)).assertTrue();
    });

    it('schoolLocationInRangeRejectsMalformedInput', 0, () => {
      expect(SchoolLocationTime.inRange('', '12:00')).assertFalse();
      expect(SchoolLocationTime.inRange('08:00', '')).assertFalse();
      expect(SchoolLocationTime.inRange('0800', '12:00')).assertFalse();
      expect(SchoolLocationTime.inRange('08:00', '1200')).assertFalse();
      expect(SchoolLocationTime.inRange('ab:cd', '12:00')).assertFalse();
    });

    it('schoolLocationInRangeAcceptsCurrentTime', 0, () => {
      const d: Date = new Date();
      const mins: number = d.getHours() * 60 + d.getMinutes();
      // 仅避开 00:00 与 23:59 两个分钟边界，保证断言与运行时钟无关
      if (mins >= 1 && mins <= 23 * 60 + 58) {
        expect(SchoolLocationTime.inRange('00:00', '23:59')).assertTrue();
      } else {
        expect(SchoolLocationTime.inRange('', '')).assertFalse();
      }
      expect(SchoolLocationTime.inRange('23:59', '00:00')).assertFalse();
    });

    it('fingerCdjsNeedCodeNumOnlyForGxmdAndCdjs', 0, () => {
      expect(FingerCdjsBindModel.needCodeNum('GXMD')).assertTrue();
      expect(FingerCdjsBindModel.needCodeNum('CDJS')).assertTrue();
      expect(FingerCdjsBindModel.needCodeNum('SDMU')).assertFalse();
      expect(FingerCdjsBindModel.needCodeNum('')).assertFalse();
      expect(FingerCdjsBindModel.SMS_CODE_NUM).assertEqual('6');
      expect(FingerCdjsBindModel.BIND_TYPE_ID).assertEqual('1');
      expect(FingerCdjsBindModel.SMS_COUNTDOWN_FIRST_SECONDS).assertEqual(61);
      expect(FingerCdjsBindModel.SMS_GET_CODE_TEXT).assertEqual('获取验证码');
      expect(FingerCdjsBindModel.SMS_GET_AGAIN_TEXT).assertEqual('重新获取');
    });

    it('fingerCdjsTodayStampIsEightDigits', 0, () => {
      const stamp: string = FingerCdjsBindModel.todayStamp();
      expect(/^\d{8}$/.test(stamp)).assertTrue();
      expect(stamp.startsWith(String(new Date().getFullYear()))).assertTrue();
    });

    it('fingerCdjsParseEntityJsonRejectsInvalid', 0, () => {
      expect(FingerCdjsBindModel.parseEntityJson('')).assertNull();
      expect(FingerCdjsBindModel.parseEntityJson('not-json')).assertNull();
      expect(FingerCdjsBindModel.parseEntityJson('[]')).assertNull();
    });

    it('fingerCdjsParseEntityJsonMapsSnakeCaseFields', 0, () => {
      const raw: string = '{"userId":"u1","userName":"张三","cas_bind_phone":"13800138000",' +
        '"cas_bind_url":"https://cas.example","ydxy_cas_appid":"app","ydxy_cas_secret":"sec","sex":"1"}';
      const e: CasUserEntity | null = FingerCdjsBindModel.parseEntityJson(raw);
      expect(e !== null).assertTrue();
      if (e !== null) {
        expect(e.userId).assertEqual('u1');
        expect(e.userName).assertEqual('张三');
        expect(e.casBindPhone).assertEqual('13800138000');
        expect(e.casBindUrl).assertEqual('https://cas.example');
        expect(e.ydxyCasAppid).assertEqual('app');
        expect(e.ydxyCasSecret).assertEqual('sec');
      }
    });

    it('fingerCdjsParseEntityDataFromObjectAndString', 0, () => {
      const rec: Record<string, Object> = { 'userId': 'u2', 'ydxy_cas_appid': 'a2' };
      const fromObj: CasUserEntity | null = FingerCdjsBindModel.parseEntityData(rec);
      expect(fromObj !== null).assertTrue();
      if (fromObj !== null) {
        expect(fromObj.userId).assertEqual('u2');
        expect(fromObj.ydxyCasAppid).assertEqual('a2');
      }
      const fromStr: CasUserEntity | null = FingerCdjsBindModel.parseEntityData('{"userId":"u3"}');
      expect(fromStr !== null).assertTrue();
      if (fromStr !== null) {
        expect(fromStr.userId).assertEqual('u3');
      }
    });

    it('fingerCdjsResolveCredentialsPrefersOriginalThenFillsFromLogin', 0, () => {
      const original: CasUserEntity = new CasUserEntity();
      original.casBindUrl = 'o-url';
      original.ydxyCasSecret = 'o-sec';
      original.userId = '';
      const login: CasUserEntity = new CasUserEntity();
      login.casBindUrl = 'l-url';
      login.ydxyCasAppid = 'l-app';
      login.ydxyCasSecret = 'l-sec';
      login.userId = 'l-user';
      const cred: CasBindCredentials = FingerCdjsBindModel.resolveCredentials(original, login);
      expect(cred.url).assertEqual('o-url');
      expect(cred.appid).assertEqual('l-app');
      expect(cred.secret).assertEqual('o-sec');
      expect(cred.userId).assertEqual('l-user');
      const onlyLogin: CasBindCredentials = FingerCdjsBindModel.resolveCredentials(null, login);
      expect(onlyLogin.url).assertEqual('l-url');
      expect(onlyLogin.appid).assertEqual('l-app');
      expect(onlyLogin.userId).assertEqual('l-user');
    });

    it('fingerCdjsBuildLoginBySmsBody', 0, () => {
      const body: Record<string, Object> = FingerCdjsBindModel.buildLoginBySmsBody('CDJS', '13800138000', '123456');
      expect(body['userId']).assertEqual('');
      expect(body['passw']).assertEqual('');
      expect(body['schoolId']).assertEqual('CDJS');
      expect(body['phoneNum']).assertEqual('13800138000');
      expect(body['checkCode']).assertEqual('123456');
      expect(body['deviceType']).assertEqual('1');
      expect(body['androidClientVersionCode']).assertEqual('68');
      expect(typeof body['deviceId']).assertEqual('string');
    });

    it('contactDepartmentPhonePrefersBdsjhThenSjhm', 0, () => {
      const bean: ContactDepartmentPerson = new ContactDepartmentPerson();
      bean.BDSJH = '13800000000';
      bean.SJHM = '13800000000';
      expect(contactDepartmentPhoneOf(bean)).assertEqual('13800000000');
      bean.BDSJH = '';
      expect(contactDepartmentPhoneOf(bean)).assertEqual('13800000000');
    });

    it('contactDepartmentGenderColors', 0, () => {
      expect(contactDepartmentGenderColor('女')).assertEqual('#FF5F5F');
      expect(contactDepartmentGenderColor('男')).assertEqual('#3A7BFF');
      expect(contactDepartmentGenderColor('')).assertEqual('#F9C043');
      expect(contactDepartmentGenderColor('未知')).assertEqual('#F9C043');
    });

    it('breakfastRouteParseDefaults', 0, () => {
      const p: BreakfastReportRouteParams = BreakfastReportRoute.parse(undefined);
      expect(p.yyMC).assertEqual('');
      expect(p.openApplication).assertEqual('');
      expect(p.title()).assertEqual('早餐排行');
      expect(p.showClose()).assertFalse();
      expect(BreakfastReportRouteKey.DEFAULT_TITLE).assertEqual('早餐排行');
    });

    it('breakfastRouteParseValidParams', 0, () => {
      const rec: Record<string, Object> = { 'yyMC': '第一餐厅', 'openApplication': '1' };
      const p: BreakfastReportRouteParams = BreakfastReportRoute.parse(rec);
      expect(p.title()).assertEqual('第一餐厅');
      expect(p.showClose()).assertTrue();
      const child: Record<string, Object> = p.childParams();
      expect(child['yyMC']).assertEqual('第一餐厅');
      expect(child['openApplication']).assertEqual('1');
    });

    it('breakfastRouteIgnoresWrongTypesAndNonOneOpenFlag', 0, () => {
      const rec: Record<string, Object> = { 'yyMC': 123, 'openApplication': '0' };
      const p: BreakfastReportRouteParams = BreakfastReportRoute.parse(rec);
      expect(p.yyMC).assertEqual('');
      expect(p.openApplication).assertEqual('');
      expect(p.showClose()).assertFalse();
      const other: Record<string, Object> = { 'yyMC': '', 'openApplication': 'yes' };
      expect(BreakfastReportRoute.parse(other).showClose()).assertFalse();
    });

    it('breakfastNavTargetsAndOpenValue', 0, () => {
      expect(BreakfastReportNav.PERSONAL).assertEqual('pages/BreakfastPersonalPage');
      expect(BreakfastReportNav.TOTAL_RANK).assertEqual('pages/BreakfastRankPage');
      expect(BreakfastReportRouteKey.OPEN_VALUE).assertEqual('1');
    });

    it('userSelectorLoadCountsAndParents', 0, () => {
      const root: SelectorDepartment = new SelectorDepartment('D0', '学校', '1');
      const college: SelectorDepartment = new SelectorDepartment('D1', '学院', '2');
      const office: SelectorDepartment = new SelectorDepartment('D2', '教务处', '3');
      const stu1: SelectorUser = new SelectorUser('u1', '学生甲');
      const stu2: SelectorUser = new SelectorUser('u2', '学生乙');
      const teacher: SelectorUser = new SelectorUser('u3', '教师丙');
      college.STAFF.push(stu1);
      college.STAFF.push(stu2);
      office.STAFF.push(teacher);
      root.CHILD.push(college);
      root.CHILD.push(office);
      const tree: UserSelectorTree = new UserSelectorTree();
      tree.load(root);
      expect(root.totalUserCount).assertEqual(3);
      expect(college.totalUserCount).assertEqual(2);
      expect(office.totalUserCount).assertEqual(1);
      expect(root.selectedCount).assertEqual(0);
      expect(stu1.parentCode).assertEqual('D1');
      expect(stu1.parentName).assertEqual('学院');
      expect(stu1.parentType).assertEqual('2');
      expect(stu1.isStudent()).assertTrue();
      expect(stu1.getBMMC()).assertEqual('学院');
      expect(teacher.isStudent()).assertFalse();
      expect(tree.allUsers().length).assertEqual(3);
    });

    it('userSelectorLookups', 0, () => {
      const root: SelectorDepartment = new SelectorDepartment('D0', '学校', '1');
      const leaf: SelectorDepartment = new SelectorDepartment('D1', '学院', '2');
      const u: SelectorUser = new SelectorUser('u1', '学生甲');
      leaf.STAFF.push(u);
      root.CHILD.push(leaf);
      const tree: UserSelectorTree = new UserSelectorTree();
      tree.load(root);
      expect(tree.dept('D1') !== null).assertTrue();
      expect(tree.dept('missing') === null).assertTrue();
      expect(tree.user('u1') !== null).assertTrue();
      expect(tree.user('missing') === null).assertTrue();
      const found: SelectorUser | null = tree.user('u1');
      if (found !== null) {
        expect(found.USERNAME).assertEqual('学生甲');
      }
    });

    it('userSelectorCheckUserPropagatesUpwards', 0, () => {
      const root: SelectorDepartment = new SelectorDepartment('D0', '学校', '1');
      const college: SelectorDepartment = new SelectorDepartment('D1', '学院', '2');
      const office: SelectorDepartment = new SelectorDepartment('D2', '教务处', '3');
      const stu1: SelectorUser = new SelectorUser('u1', '学生甲');
      const stu2: SelectorUser = new SelectorUser('u2', '学生乙');
      const teacher: SelectorUser = new SelectorUser('u3', '教师丙');
      college.STAFF.push(stu1);
      college.STAFF.push(stu2);
      office.STAFF.push(teacher);
      root.CHILD.push(college);
      root.CHILD.push(office);
      const tree: UserSelectorTree = new UserSelectorTree();
      tree.load(root);
      tree.checkUser(stu1, true);
      expect(stu1.isCheck).assertTrue();
      expect(college.selectedCount).assertEqual(1);
      expect(root.selectedCount).assertEqual(1);
      expect(office.selectedCount).assertEqual(0);
      expect(tree.selectedCount()).assertEqual(1);
      expect(tree.selectedUsers().length).assertEqual(1);
      expect(tree.isAllCheck(college)).assertFalse();
      tree.checkUser(stu1, true);
      expect(root.selectedCount).assertEqual(1);
      tree.checkUser(stu2, true);
      expect(college.selectedCount).assertEqual(2);
      expect(root.selectedCount).assertEqual(2);
      expect(tree.isAllCheck(college)).assertTrue();
      tree.checkUser(stu1, false);
      expect(college.selectedCount).assertEqual(1);
      expect(root.selectedCount).assertEqual(1);
      expect(tree.isAllCheck(college)).assertFalse();
    });

    it('userSelectorCheckDepartmentTeacherOnly', 0, () => {
      const root: SelectorDepartment = new SelectorDepartment('D0', '学校', '1');
      const college: SelectorDepartment = new SelectorDepartment('D1', '学院', '2');
      const office: SelectorDepartment = new SelectorDepartment('D2', '教务处', '3');
      const stu1: SelectorUser = new SelectorUser('u1', '学生甲');
      const stu2: SelectorUser = new SelectorUser('u2', '学生乙');
      const teacher: SelectorUser = new SelectorUser('u3', '教师丙');
      college.STAFF.push(stu1);
      college.STAFF.push(stu2);
      office.STAFF.push(teacher);
      root.CHILD.push(college);
      root.CHILD.push(office);
      const tree: UserSelectorTree = new UserSelectorTree();
      tree.load(root);
      tree.checkDepartment(root, true, true);
      expect(tree.selectedCount()).assertEqual(1);
      expect(teacher.isCheck).assertTrue();
      expect(stu1.isCheck).assertFalse();
      expect(root.selectedCount).assertEqual(1);
      expect(tree.isAllCheck(root)).assertFalse();
      tree.checkDepartment(college, true, false);
      expect(tree.selectedCount()).assertEqual(3);
      expect(root.selectedCount).assertEqual(3);
      expect(tree.isAllCheck(root)).assertTrue();
      tree.clearSelection();
      expect(tree.selectedCount()).assertEqual(0);
      expect(root.selectedCount).assertEqual(0);
      expect(college.selectedCount).assertEqual(0);
      expect(stu1.isCheck).assertFalse();
    });

    it('scheduleOaToScheduleDetailMapsFields', 0, () => {
      const oa: OaScheduleDetail = new OaScheduleDetail();
      oa.ADDRESS = 'addr';
      oa.JSSJ = '2027-01-02 10:00';
      oa.KSSJ = '2027-01-02 09:00';
      oa.LOCATE = '教学楼101';
      oa.SCHEDULE_COLOR = '1';
      oa.SCHEDULE_CONTENT = '<p>内容</p>';
      oa.SCHEDULE_ID = 'sid';
      oa.SCHEDULE_REMIND = '1';
      oa.SCHEDULE_TYPE = 'st';
      oa.TASK_ID = 'tid';
      oa.TASK_TYPE = 'oa_weekPlan';
      oa.TITLE = '标题';
      oa.XLH = 'xlh1';
      const d: ScheduleDetail = toScheduleDetail(oa);
      expect(d.KSRQ).assertEqual('2027-01-02 09:00');
      expect(d.END_TIME).assertEqual('2027-01-02 10:00');
      expect(d.LOCATE).assertEqual('教学楼101');
      expect(d.TITLE).assertEqual('标题');
      expect(d.SCHEDULE_ID).assertEqual('sid');
      expect(d.SCHEDULE_CONTENT).assertEqual('<p>内容</p>');
      expect(d.SCHEDULE_COLOR).assertEqual('1');
      expect(d.SCHEDULE_REMIND).assertEqual('1');
      expect(d.SCHEDULE_TYPE).assertEqual('st');
      expect(d.TASK_ID).assertEqual('tid');
      expect(d.TASK_TYPE).assertEqual('oa_weekPlan');
      expect(d.REMIND_TIME).assertEqual('');
    });

    it('scheduleOaDigitsAndNotifyIndex', 0, () => {
      expect(isDigitsOnly('123')).assertTrue();
      expect(isDigitsOnly('12a')).assertFalse();
      expect(isDigitsOnly('')).assertFalse();
      expect(isDigitsOnly(' 1')).assertFalse();
      expect(resolveNotifyIndex('')).assertEqual(0);
      expect(resolveNotifyIndex('abc')).assertEqual(0);
      expect(resolveNotifyIndex('2')).assertEqual(2);
      expect(resolveNotifyIndex('0')).assertEqual(0);
    });

    it('scheduleOaImportanceAndTagText', 0, () => {
      expect(resolveImportanceValue('')).assertEqual('2');
      expect(resolveImportanceValue('abc')).assertEqual('2');
      expect(resolveImportanceValue('1')).assertEqual('1');
      expect(resolveImportanceValue('01')).assertEqual('01');
      expect(resolveTagText('1')).assertEqual('紧急');
      expect(resolveTagText('2')).assertEqual('重要');
      expect(resolveTagText('01')).assertEqual('');
      expect(resolveTagText('')).assertEqual('');
    });

    it('scheduleOaNotifyDisplay', 0, () => {
      expect(resolveNotifyDisplay(0, '')).assertEqual('不提醒');
      expect(resolveNotifyDisplay(1, '')).assertEqual('当天提醒');
      expect(resolveNotifyDisplay(2, '09:00')).assertEqual('09:00');
      expect(resolveNotifyDisplay(2, '')).assertEqual('');
      expect(resolveNotifyDisplay(3, '')).assertEqual('');
      expect(resolveNotifyDisplay(-1, '')).assertEqual('');
    });

    it('scheduleOaLooksLikeHtml', 0, () => {
      expect(looksLikeHtml('')).assertFalse();
      expect(looksLikeHtml('纯文本内容')).assertFalse();
      expect(looksLikeHtml('<p>内容</p>')).assertTrue();
      expect(looksLikeHtml('a&nbsp;b')).assertTrue();
    });

    it('todoDetailFieldFromRecordParsesStringsAndNumber', 0, () => {
      const rec: Record<string, Object> = {
        'fieldType': 'input',
        'fieldValue': 'hello',
        'fieldNumber': '7',
        'fieldScreenName': '名称',
        'fieldNullable': 'false',
        'fieldReadOnly': 'true',
        'unknownKey': 'ignored'
      };
      const f: TodoDetailField = TodoDetailField.fromRecord(rec);
      expect(f.fieldType).assertEqual('input');
      expect(f.fieldValue).assertEqual('hello');
      expect(f.fieldNumber).assertEqual(7);
      expect(f.fieldScreenName).assertEqual('名称');
      expect(f.fieldNullable).assertEqual('false');
      expect(f.fieldReadOnly).assertEqual('true');
    });

    it('todoDetailViewTypePredicates', 0, () => {
      expect(TodoDetailView.isTrue('true')).assertTrue();
      expect(TodoDetailView.isTrue('TRUE')).assertFalse();
      expect(TodoDetailView.isTrue('')).assertFalse();
      expect(TodoDetailView.isPicker('singleUserPicker')).assertTrue();
      expect(TodoDetailView.isPicker('multiDeptPicker')).assertTrue();
      expect(TodoDetailView.isPicker('docNumberPicker')).assertTrue();
      expect(TodoDetailView.isPicker('input')).assertFalse();
      expect(TodoDetailView.isRenderable('input')).assertTrue();
      expect(TodoDetailView.isRenderable('select')).assertTrue();
      expect(TodoDetailView.isRenderable('textarea')).assertTrue();
      expect(TodoDetailView.isRenderable('singleUserPicker')).assertTrue();
      expect(TodoDetailView.isRenderable('unknownType')).assertFalse();
    });

    it('todoDetailViewSelectOptionsAndText', 0, () => {
      const rule: string = '[{"id":"1","text":"选项一"},{"id":"2","text":"选项二"}]';
      const opts: TodoOption[] = TodoDetailView.selectOptions(rule);
      expect(opts.length).assertEqual(2);
      expect(opts[0].id).assertEqual('1');
      expect(opts[0].text).assertEqual('选项一');
      expect(TodoDetailView.selectOptions('').length).assertEqual(0);
      expect(TodoDetailView.selectOptions('not-json').length).assertEqual(0);
      expect(TodoDetailView.selectOptions('{}').length).assertEqual(0);
      const f: TodoDetailField = new TodoDetailField();
      f.fieldRule = rule;
      f.fieldValue = '2';
      expect(TodoDetailView.selectText(f)).assertEqual('选项二');
      f.fieldValue = '9';
      expect(TodoDetailView.selectText(f)).assertEqual('');
    });

    it('todoDetailViewMapOptionsRadioAndCheckbox', 0, () => {
      const rule: string = '{"1":"男","2":"女"}';
      const opts: TodoOption[] = TodoDetailView.mapOptions(rule);
      expect(opts.length).assertEqual(2);
      expect(opts[0].id).assertEqual('1');
      expect(opts[0].text).assertEqual('男');
      expect(TodoDetailView.mapOptions('').length).assertEqual(0);
      const f: TodoDetailField = new TodoDetailField();
      f.fieldRule = rule;
      f.fieldValue = '1';
      expect(TodoDetailView.radioText(f)).assertEqual('男');
      f.fieldValue = '';
      expect(TodoDetailView.radioText(f)).assertEqual('---');
      f.fieldValue = '9';
      expect(TodoDetailView.radioText(f)).assertEqual('---');
      f.fieldValue = '1,2';
      const texts: string[] = TodoDetailView.checkboxTexts(f);
      expect(texts.length).assertEqual(2);
      expect(texts[0]).assertEqual('男');
      expect(texts[1]).assertEqual('女');
      f.fieldValue = '';
      expect(TodoDetailView.checkboxTexts(f).length).assertEqual(0);
    });

    it('todoDetailViewPickerTextsAndDateEmpty', 0, () => {
      const f: TodoDetailField = new TodoDetailField();
      f.fieldAnotherValue = '张三,李四';
      expect(TodoDetailView.pickerTexts(f).length).assertEqual(2);
      f.fieldAnotherValue = '';
      expect(TodoDetailView.pickerTexts(f).length).assertEqual(0);
      expect(TodoDetailView.dateText(f)).assertEqual('---');
      f.fieldValue = '2027-01-02';
      expect(TodoDetailView.dateText(f)).assertEqual('2027-01-02');
    });

    it('todoDetailViewValidateMessagePerType', 0, () => {
      const f: TodoDetailField = new TodoDetailField();
      f.fieldType = 'input';
      f.fieldScreenName = '名称';
      f.fieldNullable = 'false';
      f.fieldReadOnly = 'false';
      expect(TodoDetailView.validateMessage(f)).assertEqual('请填写名称');
      f.fieldNullable = 'true';
      expect(TodoDetailView.validateMessage(f)).assertEqual('');
      f.fieldNullable = 'false';
      f.fieldReadOnly = 'true';
      expect(TodoDetailView.validateMessage(f)).assertEqual('');
      f.fieldReadOnly = 'false';
      f.fieldType = 'checkbox';
      expect(TodoDetailView.validateMessage(f)).assertEqual('需要填写名称');
      f.fieldType = 'select';
      expect(TodoDetailView.validateMessage(f)).assertEqual('名称不能为空');
      f.fieldType = 'singleDeptPicker';
      expect(TodoDetailView.validateMessage(f)).assertEqual('名称不能为空');
      f.fieldType = 'file';
      f.fieldScreenName = '证明材料';
      expect(TodoDetailView.validateMessage(f)).assertEqual('请选择证明材料附件');
      f.fieldType = 'input';
      f.fieldValue = '已填';
      expect(TodoDetailView.validateMessage(f)).assertEqual('');
    });

    it('todoDetailViewButtonVisibilityRules', 0, () => {
      const editable: TodoDetailField = new TodoDetailField();
      editable.fieldReadOnly = 'false';
      const readonlyField: TodoDetailField = new TodoDetailField();
      readonlyField.fieldReadOnly = 'true';
      expect(TodoDetailView.editVisible('db', [editable])).assertTrue();
      expect(TodoDetailView.editVisible('db', [readonlyField])).assertFalse();
      expect(TodoDetailView.editVisible('db', [])).assertFalse();
      expect(TodoDetailView.editVisible('yb', [editable])).assertFalse();
      expect(TodoDetailView.handleVisible('db')).assertTrue();
      expect(TodoDetailView.handleVisible('yb')).assertFalse();
      expect(TodoDetailView.undoVisible('yb')).assertTrue();
      expect(TodoDetailView.undoVisible('db')).assertFalse();
      expect(TodoDetailView.circulateVisible('dy', '1')).assertTrue();
      expect(TodoDetailView.circulateVisible('yy', '1')).assertTrue();
      expect(TodoDetailView.circulateVisible('db', '1')).assertFalse();
      expect(TodoDetailView.circulateVisible('dy', '0')).assertFalse();
    });

    it('todoDetailViewFileItemsServerAndLocal', 0, () => {
      const f: TodoDetailField = new TodoDetailField();
      const attach: OaWorkApplyAttach = new OaWorkApplyAttach();
      attach.realFileName = '服务端.pdf';
      attach.fileSize = '1024';
      attach.downloadUrl = 'https://x/服务端.pdf';
      f.fileList.push(attach);
      f.fieldValue = '/local/a.pdf,/local/b.doc';
      const items: TodoDetailFileItem[] = TodoDetailView.fileItems(f);
      expect(items.length).assertEqual(3);
      expect(items[0].name).assertEqual('服务端.pdf');
      expect(items[0].size).assertEqual('1024');
      expect(items[0].local).assertFalse();
      expect(items[1].name).assertEqual('a.pdf');
      expect(items[1].local).assertTrue();
      expect(items[2].name).assertEqual('b.doc');
      expect(items[2].url).assertEqual('/local/b.doc');
    });

    it('feedbackTimeFormatAndImageUrl', 0, () => {
      expect(formatFeedbackTime(0)).assertEqual('');
      expect(formatFeedbackTime(-5)).assertEqual('');
      const ms: number = new Date(2027, 0, 2, 3, 4).getTime();
      expect(formatFeedbackTime(ms)).assertEqual('2027/01/02 03:04');
      expect(feedbackImageUrl('')).assertEqual('');
      expect(feedbackImageUrl('https://x/a.jpg')).assertEqual('https://x/a.jpg');
      expect(feedbackImageUrl('http://x/a.jpg')).assertEqual('http://x/a.jpg');
      expect(feedbackImageUrl('/rel/a.jpg')).assertEqual('/rel/a.jpg');
      expect(feedbackImageUrl('a.jpg')).assertEqual(Api.FEEDBACK_HOST_DEFAULT + '/appstores/common/image/a.jpg');
    });

    it('feedbackSplitImgsSkipsEmptyParts', 0, () => {
      expect(splitFeedbackImgs('').length).assertEqual(0);
      const parts: string[] = splitFeedbackImgs('a.jpg,b.jpg,,c.jpg,');
      expect(parts.length).assertEqual(3);
      expect(parts[0]).assertEqual('a.jpg');
      expect(parts[2]).assertEqual('c.jpg');
    });

    it('feedbackBuildChatItemsOwnerAndReplies', 0, () => {
      const ms: number = new Date(2027, 0, 2, 3, 4).getTime();
      const record: FeedbackDetailRecord = new FeedbackDetailRecord();
      record.id = 7;
      record.content = '反馈正文';
      record.time = ms;
      record.imgs = 'a.jpg,b.jpg';
      record.userId = 'u1';
      const r1: FeedbackDetailReply = new FeedbackDetailReply();
      r1.id = 8;
      r1.content = '同用户回复';
      r1.createTime = ms;
      r1.userId = 'u1';
      const r2: FeedbackDetailReply = new FeedbackDetailReply();
      r2.id = 9;
      r2.content = '他人回复';
      r2.createTime = ms;
      r2.userId = 'u2';
      r2.imgs = 'c.jpg';
      record.replyList.push(r1);
      record.replyList.push(r2);
      const items: FeedbackChatItem[] = buildFeedbackChatItems(record);
      expect(items.length).assertEqual(3);
      expect(items[0].key).assertEqual('fb_7');
      expect(items[0].content).assertEqual('反馈正文');
      expect(items[0].isOwner).assertTrue();
      expect(items[0].imgs.length).assertEqual(2);
      expect(items[0].timeText).assertEqual('2027/01/02 03:04');
      expect(items[1].key).assertEqual('rp_8_0');
      expect(items[1].isOwner).assertTrue();
      expect(items[1].imgs.length).assertEqual(0);
      expect(items[2].key).assertEqual('rp_9_1');
      expect(items[2].isOwner).assertFalse();
      expect(items[2].imgs.length).assertEqual(1);
    });

    it('feedbackGroupImagesByCount', 0, () => {
      expect(groupFeedbackImages([]).length).assertEqual(0);
      const one: FeedbackChatImage[][] = groupFeedbackImages(['a0']);
      expect(one.length).assertEqual(1);
      expect(one[0].length).assertEqual(1);
      expect(one[0][0].index).assertEqual(0);
      const four: FeedbackChatImage[][] = groupFeedbackImages(['a0', 'a1', 'a2', 'a3']);
      expect(four.length).assertEqual(2);
      expect(four[0].length).assertEqual(2);
      expect(four[1].length).assertEqual(2);
      const five: FeedbackChatImage[][] = groupFeedbackImages(['a0', 'a1', 'a2', 'a3', 'a4']);
      expect(five.length).assertEqual(2);
      expect(five[0].length).assertEqual(3);
      expect(five[1].length).assertEqual(2);
      expect(five[1][1].index).assertEqual(4);
      const seven: FeedbackChatImage[][] = groupFeedbackImages(['a0', 'a1', 'a2', 'a3', 'a4', 'a5', 'a6']);
      expect(seven.length).assertEqual(3);
      expect(seven[2].length).assertEqual(1);
      const twelve: FeedbackChatImage[][] = groupFeedbackImages(
        ['a0', 'a1', 'a2', 'a3', 'a4', 'a5', 'a6', 'a7', 'a8', 'a9', 'a10', 'a11']);
      expect(twelve.length).assertEqual(3);
      expect(twelve[2].length).assertEqual(3);
      expect(twelve[2][2].index).assertEqual(8);
      expect(twelve[2][2].name).assertEqual('a8');
    });

    it('auditCourseWeekdayCharHandlesSevenAsSunday', 0, () => {
      expect(auditWeekdayChar('1')).assertEqual('一');
      expect(auditWeekdayChar('3')).assertEqual('三');
      expect(auditWeekdayChar('6')).assertEqual('六');
      expect(auditWeekdayChar('7')).assertEqual('日');
      expect(auditWeekdayChar('0')).assertEqual('日');
      expect(auditWeekdayChar('')).assertEqual('');
      expect(auditWeekdayChar('abc')).assertEqual('abc');
      expect(auditWeekdayChar('8')).assertEqual('8');
    });

    it('auditCourseWeekAndTimeText', 0, () => {
      const item: AuditCourseItem = new AuditCourseItem();
      item.qsjsz = '1-16';
      item.dsz = '';
      item.xqj = '3';
      item.djj = '1-2';
      expect(buildAuditWeekTime(item)).assertEqual('1-16周');
      item.dsz = '1';
      expect(buildAuditWeekTime(item)).assertEqual('1-16周(单周)');
      item.dsz = '2';
      expect(buildAuditWeekTime(item)).assertEqual('1-16周(双周)');
      expect(buildAuditTimeText(item)).assertEqual('1-16周(双周)   周三   1-2节');
    });

    it('auditCourseParseAddResultMatchesPresenter', 0, () => {
      expect(parseAddResult('')).assertEqual(1);
      expect(parseAddResult('abc')).assertEqual(1);
      expect(parseAddResult('12.5')).assertEqual(1);
      expect(parseAddResult('1')).assertEqual(1);
      expect(parseAddResult('2')).assertEqual(2);
      expect(parseAddResult('3')).assertEqual(3);
      expect(parseAddResult('0')).assertEqual(0);
    });

    it('auditCourseItemFromRecordMapsAllFieldsAndBz', 0, () => {
      const rec: Record<string, Object> = {
        'skdd': 'A101',
        'qsjsz': '1-16',
        'xn': '2026-2027',
        'bz': '0',
        'dsz': '2',
        'xqj': '7',
        'gh': 'g001',
        'skls': '张三',
        'xq': '1',
        'kcmc': '高等数学',
        'kcdm': 'C001',
        'courseid': 'id001',
        'djj': '1-2',
        'kcxz': '必修',
        'kcfl': '',
        'xf': '4',
        'rxnf': '2026'
      };
      const item: AuditCourseItem = AuditCourseItem.fromRecord(rec);
      expect(item.skdd).assertEqual('A101');
      expect(item.qsjsz).assertEqual('1-16');
      expect(item.xn).assertEqual('2026-2027');
      expect(item.bz).assertEqual('0');
      expect(item.isAdded).assertTrue();
      expect(item.dsz).assertEqual('2');
      expect(item.xqj).assertEqual('7');
      expect(item.gh).assertEqual('g001');
      expect(item.skls).assertEqual('张三');
      expect(item.kcmc).assertEqual('高等数学');
      expect(item.kcdm).assertEqual('C001');
      expect(item.courseId).assertEqual('id001');
      expect(item.djj).assertEqual('1-2');
      expect(item.kcxz).assertEqual('必修');
      expect(item.xf).assertEqual('4');
      expect(item.rxnf).assertEqual('2026');
      const other: AuditCourseItem = AuditCourseItem.fromRecord({ 'bz': '1', 'courseid': 'id002' });
      expect(other.isAdded).assertFalse();
      const missing: AuditCourseItem = AuditCourseItem.fromRecord({});
      expect(missing.isAdded).assertFalse();
      expect(missing.kcmc).assertEqual('');
    });

    it('auditCourseGroupTeacherNamePrefersFirstCourseSkls', 0, () => {
      const group: AuditCourseGroup = new AuditCourseGroup();
      group.teacherKey = 'key-teacher';
      expect(group.teacherName()).assertEqual('key-teacher');
      const item: AuditCourseItem = new AuditCourseItem();
      item.skls = '李四';
      group.courses.push(item);
      expect(group.teacherName()).assertEqual('李四');
    });

    it('auditCourseFilterStateDefaults', 0, () => {
      const filter: AuditCourseFilterState = new AuditCourseFilterState();
      expect(filter.searchKey).assertEqual('');
      expect(filter.isCustomSearchKey).assertFalse();
      expect(filter.time).assertEqual(0);
      expect(filter.zydm).assertEqual('');
      expect(filter.nj).assertEqual('');
    });
  });
}
