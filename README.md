# 抽记 · Flutter

由 UniApp 词库/抽记项目移植的 Flutter 版本，目录位于仓库根下的 `flutter_app/`。

## 功能

- 词库浏览 / 搜索 / 添加（查词 API）/ 长按删除
- 抽记（题量 10/30/50/100、仅错词、提交/不会）
- 选题算法与 UniApp 对齐（新词不每轮霸占第一题）
- 今日排行、历史、错词本（待加强 + 按日）
- 设置：API 地址、同步/上传

## 运行

```bash
cd flutter_app
flutter pub get
flutter run
```

默认 API：`https://bookctl.studycert.cn`（可在设置中修改）。

## 结构

```
lib/
  models/       数据模型
  providers/    WordStore 本地存储 + 同步
  services/     API、抽记选题
  screens/      词库 / 抽记 / 排行 / 错词本 / 设置 / 历史
  theme/        橙系浅色 / 深色
assets/
  seed-data.json
```
