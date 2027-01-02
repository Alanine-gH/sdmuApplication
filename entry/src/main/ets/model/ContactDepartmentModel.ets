/**
 * 部门通讯录数据模型 — 源码级 1:1（contact/entity/AddressBook.java:8-55，Gson 字段名逐个保留）：
 *   AddressBook { bmmc, dataList, subTitle, title }
 *   DataListBean { addressBookList, departmentList, name, type, zhiding }
 *   DataListBean.AddressBookListBean { BDSJH, BGDH, BMDM, GH, ROLEVALUE, SJHM, TX, XB, XLH, XM, ZW, index }
 *   DataListBean.DepartmentListBean { BMDM, BMMC, SJBMDM }
 *
 * 数据来源：ContactDepartmentActivity（view/ContactDepartmentActivity.java:41-125）两个回调
 *   a 类（which==0，ContactModel.V0 getAddressBook）与 b 类（which!=0，ContactModel.W0 getStudentAddressBook）。
 */

/** AddressBook.DataListBean.AddressBookListBean（成员行；Java BGDH/ROLEVALUE 为 Object，统一按字符串收敛） */
export class ContactDepartmentPerson {
  BDSJH: string = '';
  BGDH: string = '';
  BMDM: string = '';
  GH: string = '';
  ROLEVALUE: string = '';
  SJHM: string = '';
  TX: string = '';
  XB: string = '';
  XLH: string = '';
  XM: string = '';
  ZW: string = '';
  /** 源码 int index = -1；adapter.c 在把列表交给 IndexableLayout 前按组内下标回填（v/w 行 291-300/331-340） */
  index: number = -1;
}

/** AddressBook.DataListBean.DepartmentListBean（下级部门行） */
export class ContactDepartmentDept {
  BMDM: string = '';
  BMMC: string = '';
  SJBMDM: string = '';
}

/** AddressBook.DataListBean（dataList 中的分组容器：type=addressBookList/zhiding/departmentList） */
export class ContactDepartmentGroup {
  type: string = '';
  name: string = '';
  addressBookList: ContactDepartmentPerson[] = [];
  zhiding: ContactDepartmentPerson[] = [];
  departmentList: ContactDepartmentDept[] = [];
}

/** AddressBook 响应体（同时充当面包屑 ContactIndicatorAdapter 的 LinkedList 元素） */
export class ContactDepartmentAddressBook {
  /** 面包屑显示名：根节点固定"通讯录"（Activity f1 行 371-373），响应后回填请求入参 bmmc（行 73/114） */
  bmmc: string = '';
  dataList: ContactDepartmentGroup[] = [];
  /** 学生模式（which!=0）下级部门分组标题 = 响应 subTitle；教师模式固定"部门"（adapter.c x 行 187-199） */
  subTitle: string = '';
  /**
   * 源码 subTitle 为 null 时 DepartmentFooterAdapter 不追加标题行
   * （me/yokeyword/indexablerv/a.java:23-31 `if (str2 != null)`）；区分 null 与 "" 供页面 1:1 渲染。
   */
  hasSubTitle: boolean = false;
  /** toolbar 标题（回调 g() 行 72/113：p.setText(addressBook.title)） */
  title: string = '';
}

/** 源码 adapter.c 行 232：BDSJH 非空优先，否则 SJHM */
export function contactDepartmentPhoneOf(bean: ContactDepartmentPerson): string {
  return bean.BDSJH !== '' ? bean.BDSJH : bean.SJHM;
}

/**
 * 源码 adapter.c B() 行 173-185：XB=="女"→gender_woman / "男"→gender_man / 其他→gender_unknown。
 * 三张 drawable 的实色与 ContactClassAddressBookPage（W9 实证）一致：#FF5F5F / #3A7BFF / #F9C043。
 */
export function contactDepartmentGenderColor(xb: string): string {
  if (xb === '女') {
    return '#FF5F5F';
  }
  if (xb === '男') {
    return '#3A7BFF';
  }
  return '#F9C043';
}
