import { ApiService, BizJsonResult } from './ApiService';
import { ApiResponse } from '../model/ResponseModel';
import {
  ContactDepartmentAddressBook,
  ContactDepartmentGroup,
  ContactDepartmentPerson,
  ContactDepartmentDept
} from '../model/ContactDepartmentModel';

/**
 * 部门通讯录网络层 — 仅封装已核实端点，不改共享 Api.ets / ApiService.ets。
 *
 * 源码证据：
 *   - contact/a.java ContactFactory：a()="api"，b()="addressbook"，g(name)=
 *     /mobileapi_ydxy/api/addressbook/<name>（contact/a.java:9-29）。
 *   - contact/e/a.java ContactModel（extends netutil.a，加密通道）：
 *       V0 行 29-33：e.b(g("getAddressBook"))        + {bmdm}        → GET 教师部门通讯录
 *       W0 行 35-39：e.b(g("getStudentAddressBook")) + {bmdm}        → GET 学生部门通讯录
 *       T0 行 16-21：e.d(g("addTopContact"), {scyhid,type})          → 加密 POST 记常用联系人
 *   - 调用方 ContactDepartmentActivity：Y2() 行 259-275 按 which 选 V0/W0；c 类 a() 行 141-145 调 j(gh,"0")。
 *   - HAP 等价通道 = ApiService.bizJson（HttpClient.bizRequest 同协议：Access-Token + AES body）。
 */
export class ContactDepartmentApi {
  /** ContactModel.V0：教师部门通讯录 */
  static readonly ADDRESS_BOOK_PATH: string = '/mobileapi_ydxy/api/addressbook/getAddressBook';
  /** ContactModel.W0：学生部门通讯录 */
  static readonly STUDENT_ADDRESS_BOOK_PATH: string = '/mobileapi_ydxy/api/addressbook/getStudentAddressBook';
  /** ContactModel.T0：拨打电话确认/选定号码后记入常用联系人（type="0"） */
  static readonly ADD_TOP_CONTACT_PATH: string = '/mobileapi_ydxy/api/addressbook/addTopContact';

  /** 源码 ContactModel.V0：GET getAddressBook {bmdm} → AddressBook（which==0 分支） */
  static async getAddressBook(bmdm: string): Promise<ApiResponse<ContactDepartmentAddressBook>> {
    return ContactDepartmentApi.fetchBook(ContactDepartmentApi.ADDRESS_BOOK_PATH, bmdm);
  }

  /** 源码 ContactModel.W0：GET getStudentAddressBook {bmdm} → AddressBook（which!=0 分支） */
  static async getStudentAddressBook(bmdm: string): Promise<ApiResponse<ContactDepartmentAddressBook>> {
    return ContactDepartmentApi.fetchBook(ContactDepartmentApi.STUDENT_ADDRESS_BOOK_PATH, bmdm);
  }

  /** 源码 ContactModel.T0：POST addTopContact {scyhid:gh, type:"0"}（回调 i 类为 String，无业务后处理） */
  static async addTopContact(gh: string, type: string): Promise<ApiResponse<boolean>> {
    const params: Record<string, Object> = { 'scyhid': gh, 'type': type };
    const result: BizJsonResult = await ApiService.bizJson(ContactDepartmentApi.ADD_TOP_CONTACT_PATH, 'POST', params);
    return new ApiResponse<boolean>(result.code, result.message, result.code === 0);
  }

  /** V0/W0 共用请求体：e.b(path) + bVar.f13171d.put("bmdm", str)（contact/e/a.java:30-38） */
  private static async fetchBook(path: string, bmdm: string): Promise<ApiResponse<ContactDepartmentAddressBook>> {
    const params: Record<string, Object> = { 'bmdm': bmdm };
    const result: BizJsonResult = await ApiService.bizJson(path, 'GET', params);
    if (result.code !== 0) {
      return new ApiResponse<ContactDepartmentAddressBook>(result.code, result.message,
        new ContactDepartmentAddressBook());
    }
    return new ApiResponse<ContactDepartmentAddressBook>(0, result.message,
      ContactDepartmentApi.parseBook(result.data));
  }

  /** AddressBook 反序列化（Gson 1:1：title/subTitle/dataList；bmmc 由页面回填请求入参） */
  static parseBook(data: Object): ContactDepartmentAddressBook {
    const rec: Record<string, Object> = ApiService.asRecord(data);
    const book: ContactDepartmentAddressBook = new ContactDepartmentAddressBook();
    book.title = ApiService.pick(rec, ['title']);
    book.subTitle = ApiService.pick(rec, ['subTitle']);
    book.hasSubTitle = typeof rec['subTitle'] === 'string';
    for (const one of ApiService.parseChildArray(rec, 'dataList')) {
      book.dataList.push(ContactDepartmentApi.parseGroup(one));
    }
    return book;
  }

  /** AddressBook.DataListBean 解析：type/name + 三个子数组 */
  private static parseGroup(data: Object): ContactDepartmentGroup {
    const rec: Record<string, Object> = ApiService.asRecord(data);
    const group: ContactDepartmentGroup = new ContactDepartmentGroup();
    group.type = ApiService.pick(rec, ['type']);
    group.name = ApiService.pick(rec, ['name']);
    for (const one of ApiService.parseChildArray(rec, 'addressBookList')) {
      group.addressBookList.push(ContactDepartmentApi.parsePerson(one));
    }
    for (const one of ApiService.parseChildArray(rec, 'zhiding')) {
      group.zhiding.push(ContactDepartmentApi.parsePerson(one));
    }
    for (const one of ApiService.parseChildArray(rec, 'departmentList')) {
      group.departmentList.push(ContactDepartmentApi.parseDept(one));
    }
    return group;
  }

  /** AddressBookListBean 字段解析（adapter.c j() 行 224-267 用到的全部展示字段 + GH 拨号/详情入参） */
  private static parsePerson(data: Object): ContactDepartmentPerson {
    const rec: Record<string, Object> = ApiService.asRecord(data);
    const bean: ContactDepartmentPerson = new ContactDepartmentPerson();
    bean.BDSJH = ApiService.pick(rec, ['BDSJH']);
    bean.BGDH = ApiService.pick(rec, ['BGDH']);
    bean.BMDM = ApiService.pick(rec, ['BMDM']);
    bean.GH = ApiService.pick(rec, ['GH']);
    bean.ROLEVALUE = ApiService.pick(rec, ['ROLEVALUE']);
    bean.SJHM = ApiService.pick(rec, ['SJHM']);
    bean.TX = ApiService.pick(rec, ['TX']);
    bean.XB = ApiService.pick(rec, ['XB']);
    bean.XLH = ApiService.pick(rec, ['XLH']);
    bean.XM = ApiService.pick(rec, ['XM']);
    bean.ZW = ApiService.pick(rec, ['ZW']);
    return bean;
  }

  /** DepartmentListBean 字段解析（adapter.f 行 62：BMMC 展示；Activity c 类行 187-189：BMMC/BMDM 下钻） */
  private static parseDept(data: Object): ContactDepartmentDept {
    const rec: Record<string, Object> = ApiService.asRecord(data);
    const bean: ContactDepartmentDept = new ContactDepartmentDept();
    bean.BMDM = ApiService.pick(rec, ['BMDM']);
    bean.BMMC = ApiService.pick(rec, ['BMMC']);
    bean.SJBMDM = ApiService.pick(rec, ['SJBMDM']);
    return bean;
  }
}
