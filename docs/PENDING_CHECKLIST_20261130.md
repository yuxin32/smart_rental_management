# Smart Rental 待办清单

更新日期：2026 年 11 月 30 日（马来西亚时间，Cleaning window 项已更新）

本清单区分待修改、待确认、待验证和已决定延后的项目。自动测试通过不代表手机 UAT 已完成。

## 待修改／待确认／待验证

- [ ] **Permissible cleaning window — 已确认取消；代码已修改，071 已部署到 Staging，待手机 UAT**
  - 已确认采用推荐流程（30 Nov）。详见 docs/CLEANING_WINDOW_REMOVAL.md。
  - 本地已改：Add/Edit rental unit 表单、Request cleaning 时间选择、Matching、预约创建、Provider 接单、改期检查及相关文字。
  - Migration 071 已于 30 Nov 部署到 Integration Staging，部署前后检查均通过（未改动任何房源或预约数据）。
  - 部署顺序：先由 database maintainer 执行 `supabase/deploy/upgrade_remove_cleaning_window.sql`，再安装新 APK。
  - 待办：跑 `flutter test` 并记录结果；用 APK 1.0.3（71）做手机 UAT（UAT 表 D 组）。
  - Provider 工作时间、休息日、预约冲突及套餐时长检查继续保留；仍要求同一天内开始和结束。

### 预约流程（已确认；本地代码已修改，待部署）

1. **Add rental unit**：只填写房源基本资料，不要求预先设置清洁窗口。
2. **Request cleaning**：Owner 选择日期、开始时间及套餐时长。
3. **后台检查**：检查 Provider 是否已批准，以及服务类型、服务区域、工作时间、休息日和预约冲突是否符合条件。
4. **Provider 接单时**：再次检查数据库中最新的真实空档，包括工作时间、休息日和已确认预约，避免搜索之后发生的新冲突。

这里的“真实空档”仅指 App 数据库内记录的最新安排，不包含 Provider 在其他平台接下、但未记录到 App 的工作。时间符合只表示可以发送请求；请求仍须由 Provider 接受后才成为已确认预约。

此流程已确认采用，本地代码已修改。在 071 部署到 Staging 并完成手机 UAT 之前，已安装的 APK 及 Staging 仍保留旧的房源固定清洁窗口。

### 其他待办

- [ ] **邮箱验证后返回 App — 后台配置待确认，手机流程待验证**
  - App 的验证跳转代码已修改。
  - 上次后台 Redirect URLs 配置更新因权限不足被拒绝，尚未确认之后是否已手动补齐。
  - 下一步：确认 Supabase 的允许跳转地址，再使用真实邮箱测试 Owner／Provider 注册、验证和返回 App 登入。
  - 分别验证 App 已打开及完全关闭时的返回流程。

- [ ] **队友的 066–068 SQL — 本地源文件待补齐**
  - 这些迁移已在共享后台部署，但当前本地代码及 ZIP 缺少对应 SQL 源文件。
  - 下一步：从队友分支补齐，并核对与后台迁移记录一致。
  - 补齐前，不直接执行完整迁移推送，也不删除或修改后台迁移历史来跳过差异。

- [ ] **两台手机 UAT — 最新流程待实测**
  - 最新代码已通过自动检查；不能据此将手机 UAT 标记完成。
  - 测试 Owner／Provider 注册、邮箱验证及角色登入。
  - 测试新 Provider 待审核、Admin 要求修改、Provider 重新提交及批准后接单。
  - 测试 Owner 请求清洁、Provider 接单及双方状态更新。
  - 测试接单冲突、带原因婉拒、Owner 应用内通知，以及换时间／换 Provider 后建立新请求。
  - 测试 Before 照片开工、完成清洁、After 照片、备注、完成记录及模拟付款。
  - 测试取消、改期、过期、断网重试及角色越权。
  - 已批准的演示账号不会显示待审核页面；审核流程需使用新注册的 Provider。

- [ ] **UAT 结果与反馈整理 — 证据待汇总**
  - 按实际测试填写通过／失败、操作步骤、预期结果、实际结果及截图。
  - 整理真实参与人数、参与角色和用户反馈。
  - 区分已修复、待修复及复测结果。
  - 不预填未进行的测试，不编造人数、反馈或通过率。

- [ ] **完整新版 Proposal 2 — 按约定最后生成**
  - 保留原 Proposal 的结构，最终交付是完整新版 Proposal 2。
  - 按最终功能及真实 UAT 证据统一内容。
  - 保留已经统一的三个 Objective 编号与功能对应。
  - 对齐 Matching 的实际方式：先检查时间等资格条件，再按近似地理距离、评分及工作量排名。
  - 如实说明模拟付款、应用内通知、Provider 本地提醒及现有状态管理方式。
  - 若最终取消房源固定清洁窗口，再同步修改相关描述。

- [ ] **全 App 字体统一 — 字体已改为 Inter（本地），字号／字重／标题层级仍待确认**
  - 30 Nov：已确认全部使用 Inter。Tenant／Admin 主题（lib/core/theme/app_theme.dart）由 Roboto 改为 Inter，与 Owner／Provider 一致；原文件备份在 output/backup_font_inter/。
  - 尚未统一：字号、字重、标题层级、按钮与圆角样式、页面 Header 风格（已列出差异，待决定）。
  - 待办：跑 flutter test 并在手机上目视检查 Tenant／Admin 页面。
  - 此项不表示已确认的深蓝主色需要重新选择。

- [ ] **最新修改推送 GitHub — 本轮尚未推送**
  - 已提供包含最新本地修改的 ZIP。
  - 下一步：需要分享分支时，核对改动后提交并推送。
  - ZIP 打包不等于 GitHub 分支已更新，也不等于已经合并到 main。

## 按要求暂不进行

- **最新 APK 已生成**：版本 **1.0.2（70）**，文件为 `output/apks/SmartRental-UAT-20261130-v1.0.2-70.apk`。安装包已完成版本、签名、完整性和当前代码标记检查；两台手机 UAT 仍待进行。此前的“不生成 APK”要求已由本次生成请求更新。
- **生成完整 Proposal 2**：待功能决定和 UAT 证据整理后再完成。

## 已决定列为 Future Enhancement

- Stripe 等真实清洁付款网关；当前保留数据库记录的模拟付款流程。
- 道路距离、驾驶时间及基于路线的 Provider 排名。
- FCM 后台远程推送；当前保留应用内通知和 Provider 本地预约提醒。
- 根据租期、入住／退租信息自动建议清洁日期。
- On-call／即时清洁派单。

## 最近已完成，不列入待修改

- [x] 四个一致角色入口：Tenant、Owner、Service provider、Administrator。
- [x] Owner／Provider 直接进入对应登入表单。
- [x] Provider 待审核 Inbox／Profile 状态与资料设置入口。
- [x] Admin 申请清单、四项审核检查、批准及要求修改。
- [x] Provider 查看退回原因并重新提交。
- [x] 接单冲突提示，由 Provider 明确决定是否婉拒。
- [x] 带原因的婉拒记录与 Owner 应用内通知。
- [x] Owner 从底部弹窗选择新时间或其他 Provider，重新检查空档与报价。
- [x] 重新发送建立新请求，原 Declined 记录保留在 History。
- [x] 审批及冲突恢复接口已部署到整合 Staging。
- [x] 最新本地代码已打包为 ZIP，并通过压缩包完整性检查。
- [x] 按最新请求生成 APK 1.0.2（70），已核对与上一版签名一致。

## 建议处理顺序

1. ~~确认是否取消 Permissible cleaning window~~（已确认，本地已修改）→ 跑 `flutter test`，部署 071。
2. 确认邮箱验证后台配置，同时补齐队友的 066–068 SQL 源文件。
3. 使用最新 APK 1.0.2（70）安装到两台手机，进行 UAT。
4. 记录问题、修复和复测，整理用户反馈。
5. 汇总最终范围与证据，生成完整新版 Proposal 2。

字体统一和 GitHub 推送可按展示及团队协作需要安排，不将未完成项目误标为已完成。
