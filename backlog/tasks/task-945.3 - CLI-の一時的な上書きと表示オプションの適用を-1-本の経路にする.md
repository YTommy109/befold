---
id: TASK-945.3
title: CLI の一時的な上書きと表示オプションの適用を 1 本の経路にする
status: To Do
assignee: []
created_date: '2026-12-13T04:04:55Z'
labels: []
dependencies:
  - TASK-945.2
parent_task_id: TASK-945
priority: medium
type: task
ordinal: 891000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
TASK-945 の 3 段目。CLI の上書きの表し方が ShowLineNumbersSetting.applyOverride(suppressPersistence)、SidebarDisplayState.applyCLIOverride、SidebarDisplayOverrides、ViewerSplitViewController.setSidebarCollapsed、CLIDisplayOverrides と分かれている。適用経路は ViewerWindowController.init の引数(makeController)と ViewerDisplayOptionsApplier.apply(3 か所から呼ぶ)の 2 つで、新しいフォルダーの窓には両方が当たり二重適用になっている(DocumentlessWindows.openFolder)。古いコメント(SidebarCollapsible の --sidebar の説明、CLIOpenOptions.hasDocumentOnlyOptions が指す存在しない apply(_:toFolderWindow:))も直す。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 CLI の一時的な上書きは保存値を書かない 1 つの表し方で、汎用型の上で行われる
- [ ] #2 表示オプションの適用は窓が新しいか既存かを問わず 1 本の経路を通り、二重に当たらない
- [ ] #3 二重適用が戻ったら落ちるテストがある
<!-- AC:END -->
