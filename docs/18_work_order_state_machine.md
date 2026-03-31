# 工單狀態機設計 (Work Order State Machine)

**文件版本：** v1.0
**最後更新：** 2026-03-31
**狀態：** 草稿 (Draft)
**關聯文件：** `Schema.sql`、`10_class_relationships.md`、`03_behavior_driven_development.md`、`06_api_design_specification.md`

---

## 1. 狀態定義

下表列出 `work_orders.status` 欄位所有合法狀態值，對應 Domain Layer 的 `WorkOrderStatus` 列舉（Enum）。

| 狀態值 | 中文名稱 | 說明 | 可操作角色 | 是否為終態 |
|:---|:---|:---|:---|:---|
| `created` | 已建立 | 工單由 ProblemCard（L3 升級）觸發建立，系統尚未完成技師匹配 | System, Admin | 否 |
| `assigned` | 已推播 | 系統已完成智能匹配，工單已推播至案件池，等待候選技師搶單 | System, Admin, Technician | 否 |
| `accepted` | 已接單 | 技師已從案件池中搶單成功，準備前往客戶地點 | Technician, Admin | 否 |
| `in_progress` | 維修中 | 技師已到場簽到，正在執行維修作業 | Technician, Admin | 否 |
| `completed` | 已完工 | 技師已提交完工報告（含照片、耗材清單），等待管理員確認或系統自動結案 | Admin, System | 否 |
| `closed` | 已結案 | 工單已確認完成，帳務已結算，發票已開立 | — | **是** |
| `cancelled` | 已取消 | 工單因故取消（管理員取消、客戶取消、特殊情況強制取消） | — | **是** |

> **備註：** `closed` 與 `cancelled` 為終態（Terminal State），一旦進入即不可再流轉。

---

## 2. 狀態流轉圖

```mermaid
stateDiagram-v2
    [*] --> created : ProblemCard L3 升級

    created --> assigned : T-01 系統自動匹配完成
    created --> accepted : T-13 管理員手動派單（跳過案件池）
    created --> cancelled : T-02 管理員取消

    assigned --> accepted : T-03 技師搶單成功
    assigned --> assigned : T-04 逾時 15 分鐘，重新推播
    assigned --> cancelled : T-05 管理員/客戶取消

    accepted --> in_progress : T-06 技師到場簽到
    accepted --> assigned : T-07 技師放棄，退回案件池
    accepted --> cancelled : T-08 管理員取消

    in_progress --> completed : T-09 技師提交完工報告
    in_progress --> cancelled : T-10 管理員強制取消

    completed --> closed : T-11 管理員確認 / 系統自動結案
    completed --> in_progress : T-12 管理員退回修改

    closed --> [*]
    cancelled --> [*]
```

---

## 3. 狀態轉換明細表

| 轉換 ID | 來源狀態 | 目標狀態 | 觸發事件 | 觸發角色 | Guard Conditions（前置條件） | 副作用 (Side Effects) |
|:---|:---|:---|:---|:---|:---|:---|
| T-01 | `created` | `assigned` | 系統自動匹配完成 | System | 1. `MatchTechnicianUseCase` 執行成功<br>2. 候選技師數量 >= 1<br>3. 工單狀態仍為 `created` | 1. 建立 `DispatchMatch` 記錄（含 score、distance_km、skill_match）<br>2. 推播通知候選技師（LINE Push / SMS）<br>3. 啟動 15 分鐘逾時計時器<br>4. 記錄 `WorkOrderAssigned` 領域事件 |
| T-02 | `created` | `cancelled` | 管理員取消工單 | Admin | 1. 工單狀態為 `created`<br>2. 操作者具有 `admin` 角色 | 1. 記錄取消原因（`cancel_reason`）<br>2. 通知客戶工單已取消<br>3. 更新 `updated_at` 時間戳記 |
| T-03 | `assigned` | `accepted` | 技師點擊搶單 | Technician | 1. 工單狀態仍為 `assigned`（SELECT FOR UPDATE）<br>2. 技師狀態為 `active`<br>3. 技師存在於該工單的 `DispatchMatch` 候選名單中<br>4. 樂觀鎖版本號一致 | 1. 設定 `technician_id` 為接單技師<br>2. 設定 `accepted_at` = NOW()<br>3. 通知客戶「技師已接單，預計 {estimated_arrival} 到達」<br>4. 取消其他候選技師的推播<br>5. 啟動 60 分鐘到場逾時計時器 |
| T-04 | `assigned` | `assigned` | 逾時 15 分鐘無人接單 | System | 1. 工單狀態仍為 `assigned`<br>2. 推播後已超過 15 分鐘<br>3. 重新推播次數 < 3 | 1. 擴大匹配範圍（增加距離半徑或降低評分門檻）<br>2. 重新推播通知候選技師<br>3. 重新啟動 15 分鐘計時器<br>4. 若已達最大重試次數，通知管理員人工介入 |
| T-05 | `assigned` | `cancelled` | 管理員或客戶取消 | Admin / Customer | 1. 工單狀態為 `assigned`<br>2. 操作者為 `admin` 或原始客戶 | 1. 記錄取消原因<br>2. 取消所有候選技師的推播通知<br>3. 清除 `DispatchMatch` 記錄<br>4. 通知相關人員工單已取消 |
| T-06 | `accepted` | `in_progress` | 技師到場簽到 | Technician | 1. 工單狀態為 `accepted`<br>2. 操作者為該工單的 `technician_id`<br>3. 提供 GPS 定位資訊（選填，可用於驗證） | 1. 設定 `started_at` = NOW()<br>2. 通知客戶「技師已到場，開始維修」<br>3. 啟動 24 小時完工逾時計時器 |
| T-07 | `accepted` | `assigned` | 技師放棄工單 | Technician | 1. 工單狀態為 `accepted`<br>2. 操作者為該工單的 `technician_id` | 1. 清除 `technician_id`（設為 NULL）<br>2. 清除 `accepted_at`<br>3. 將該技師從候選名單中移除<br>4. 重新觸發 `MatchTechnicianUseCase`<br>5. 重新推播至案件池<br>6. 記錄放棄原因供管理員查閱 |
| T-08 | `accepted` | `cancelled` | 管理員取消 | Admin | 1. 工單狀態為 `accepted`<br>2. 操作者具有 `admin` 角色 | 1. 記錄取消原因<br>2. 通知已接單技師工單已取消<br>3. 通知客戶工單已取消<br>4. 釋放技師工作量配額 |
| T-09 | `in_progress` | `completed` | 技師提交完工報告 | Technician | 1. 工單狀態為 `in_progress`<br>2. 操作者為該工單的 `technician_id`<br>3. 完工報告必填欄位齊全：`service_report`、`photos`（至少 1 張）、`materials_used` | 1. 設定 `completed_at` = NOW()<br>2. 儲存 `service_report`、`photos`、`materials_used`<br>3. 觸發 `CalculateQuotationUseCase` 計算 `final_price`<br>4. 觸發 `ServiceCompleted` 領域事件<br>5. 通知管理員有待確認的完工報告<br>6. 啟動 7 天自動結案計時器 |
| T-10 | `in_progress` | `cancelled` | 管理員強制取消 | Admin | 1. 工單狀態為 `in_progress`<br>2. 操作者具有 `admin` 角色<br>3. 提供強制取消原因（必填） | 1. 記錄強制取消原因（如：客戶拒絕服務、現場無法施工）<br>2. 通知技師工單已強制取消<br>3. 通知客戶工單已取消<br>4. 根據已投入工時決定是否產生部分費用 |
| T-11 | `completed` | `closed` | 管理員確認結案 / 系統自動結案 | Admin / System | 1. 工單狀態為 `completed`<br>2. 若為管理員操作：具有 `admin` 角色<br>3. 若為系統自動：已超過 7 天未處理 | 1. 建立 `Invoice` 記錄（含 `line_items`、金額、稅額）<br>2. 更新技師 `completed_orders` 計數（`increment_completed_orders()`）<br>3. 計算並更新技師評分（`update_rating()`）<br>4. 將完工資料回饋至知識庫（觸發 `DraftSOPUseCase`，實現知識庫自演化）<br>5. 通知客戶工單已結案並附上帳單 |
| T-12 | `completed` | `in_progress` | 管理員退回修改 | Admin | 1. 工單狀態為 `completed`<br>2. 操作者具有 `admin` 角色<br>3. 提供退回原因（必填） | 1. 清除 `completed_at`<br>2. 通知技師完工報告需修改，附上退回原因<br>3. 重新啟動 24 小時完工逾時計時器 |
| T-13 | `created` | `accepted` | 管理員手動派單 | Admin | 1. 工單狀態為 `created`<br>2. 操作者具有 `admin` 角色<br>3. 指定的技師狀態為 `active`<br>4. 指定的技師具備對應品牌技能 | 1. 設定 `technician_id` 為指定技師<br>2. 設定 `accepted_at` = NOW()<br>3. 跳過案件池，不建立 `DispatchMatch` 記錄<br>4. 通知技師已被指派工單<br>5. 通知客戶「已為您安排 {技師名稱}，預計 {時間} 到達」<br>6. 對應 API: `POST /api/v2/admin/dispatch/assign` |

---

## 4. 並行控制 (Concurrency Control)

搶單場景（T-03）是工單狀態機中最關鍵的並行控制點：多位候選技師可能同時點擊「接單」，系統必須確保同一工單僅被一位技師成功搶下。

### 4.1 資料庫層級：悲觀鎖 (Pessimistic Locking)

```sql
-- 搶單交易：使用 SELECT FOR UPDATE 鎖定該筆工單列
BEGIN;

SELECT id, status, version
FROM work_orders
WHERE id = $1 AND status = 'assigned'
FOR UPDATE;
-- 若查無資料或狀態不符，立即回傳「搶單失敗」

UPDATE work_orders
SET status = 'accepted',
    technician_id = $2,
    accepted_at = NOW(),
    version = version + 1,
    updated_at = NOW()
WHERE id = $1;

COMMIT;
```

**特性：** PostgreSQL 的 `SELECT FOR UPDATE` 會對該列加排他鎖（row-level exclusive lock），其他交易嘗試讀取同一列時會被阻塞，直到持鎖交易完成。確保在高併發下的資料一致性。

### 4.2 應用層級：樂觀鎖 (Optimistic Locking)

在 `work_orders` 表中加入 `version` 欄位（整數型，預設值 1），每次狀態變更時遞增：

```sql
UPDATE work_orders
SET status = 'accepted',
    technician_id = $2,
    accepted_at = NOW(),
    version = version + 1,
    updated_at = NOW()
WHERE id = $1
  AND status = 'assigned'
  AND version = $3;  -- 比對版本號
-- affected_rows = 0 表示已被其他交易搶先更新
```

**特性：** 不需要長時間持鎖，適合讀多寫少的場景。若 `affected_rows = 0`，代表版本已變更，應用層回傳「搶單失敗，工單已被其他技師接取」。

### 4.3 Redis 分散式鎖（選用方案）

當系統規模擴展至多節點部署時，可搭配 Redis 分散式鎖作為額外保護層：

```
SETNX lock:work_order:{order_id} {technician_id} EX 5
```

- **鎖定粒度：** 以工單 ID 為鍵
- **過期時間：** 5 秒（防止持鎖節點崩潰造成死鎖）
- **釋放時機：** 資料庫交易完成後主動釋放
- **失敗處理：** 若取鎖失敗，立即回傳搶單失敗訊息

### 4.4 建議策略

| 部署規模 | 建議方案 | 說明 |
|:---|:---|:---|
| 單節點 | 悲觀鎖（SELECT FOR UPDATE） | 實作簡單，PostgreSQL 原生支援，足以應付初期流量 |
| 多節點 | 樂觀鎖 + Redis 分散式鎖 | 避免跨節點的資料庫鎖競爭，Redis 作為第一道防線快速過濾重複請求 |

---

## 5. 逾時處理 (Timeout Rules)

系統透過排程任務（Celery Beat 或 APScheduler）定期掃描各狀態的逾時工單，執行對應的處理動作。

| 狀態 | 最大停留時間 | 逾時處理動作 | 優先級 |
|:---|:---|:---|:---|
| `assigned` | 15 分鐘（單次推播週期） | 1. 重新推播至擴大範圍的候選技師<br>2. 若已重試 3 次（累計 45 分鐘），升級通知管理員手動介入<br>3. 記錄逾時事件供後續分析 | 高 |
| `accepted` | 60 分鐘（預計到場時間） | 1. 推播提醒技師確認行程<br>2. 若超過 90 分鐘仍未到場，通知管理員<br>3. 管理員可決定是否將工單退回案件池 | 高 |
| `in_progress` | 24 小時（最長單次維修時間） | 1. 推播提醒技師儘速完成或回報異常<br>2. 通知管理員該工單維修時間異常<br>3. 管理員可評估是否需要額外支援 | 中 |
| `completed` | 7 天（管理員確認期限） | 1. 系統自動執行結案流程（T-11）<br>2. 自動建立 Invoice<br>3. 記錄「系統自動結案」標記，區別於人工確認 | 低 |
| `created` | 30 分鐘（匹配等待時間） | 1. 若 `MatchTechnicianUseCase` 持續無結果，通知管理員<br>2. 管理員可手動派單或擴大匹配條件 | 高 |

### 逾時掃描排程建議

```python
# 排程設定範例（Celery Beat）
CELERYBEAT_SCHEDULE = {
    'check-assigned-timeout': {
        'task': 'dispatch.tasks.check_assigned_timeout',
        'schedule': crontab(minute='*/5'),       # 每 5 分鐘掃描一次
    },
    'check-accepted-timeout': {
        'task': 'dispatch.tasks.check_accepted_timeout',
        'schedule': crontab(minute='*/15'),      # 每 15 分鐘掃描一次
    },
    'check-in-progress-timeout': {
        'task': 'dispatch.tasks.check_in_progress_timeout',
        'schedule': crontab(hour='*/2'),         # 每 2 小時掃描一次
    },
    'auto-close-completed': {
        'task': 'dispatch.tasks.auto_close_completed',
        'schedule': crontab(hour=2, minute=0),   # 每日凌晨 2 點掃描
    },
}
```

---

## 6. 狀態查詢索引建議

### 6.1 現有索引（Schema.sql 已定義）

| 索引名稱 | 欄位 | 用途 |
|:---|:---|:---|
| `idx_work_orders_technician_id` | `technician_id` | 技師工作台查詢自身工單 |
| `idx_work_orders_status` | `status` | 案件池、管理後台依狀態篩選工單 |

### 6.2 建議新增索引

| 索引名稱 | 欄位 | 索引類型 | 用途 | 說明 |
|:---|:---|:---|:---|:---|
| `idx_work_orders_status_created_at` | `(status, created_at)` | B-Tree 複合索引 | 逾時掃描排程 | 按狀態篩選後依建立時間排序，加速逾時檢測查詢 |
| `idx_work_orders_status_technician` | `(status, technician_id)` | B-Tree 複合索引 | 技師查詢特定狀態的工單 | 覆蓋「技師查看自身進行中工單」等高頻查詢 |
| `idx_work_orders_problem_card_id` | `problem_card_id` | B-Tree | 由問題卡查詢關聯工單 | 支援 V1→V2 資料串接場景，從客服上下文追溯派工狀態 |
| `idx_work_orders_accepted_at` | `accepted_at` | B-Tree | 計算技師回應時間 | 支援 SLA 統計報表與技師績效分析 |
| `idx_work_orders_completed_at` | `completed_at` | B-Tree | 自動結案掃描 | 加速「completed 狀態超過 7 天」的逾時查詢 |

### 6.3 建議新增索引的 DDL

```sql
-- 逾時掃描用複合索引
CREATE INDEX idx_work_orders_status_created_at
    ON work_orders(status, created_at);

-- 技師查詢特定狀態工單
CREATE INDEX idx_work_orders_status_technician
    ON work_orders(status, technician_id);

-- 問題卡關聯查詢
CREATE INDEX idx_work_orders_problem_card_id
    ON work_orders(problem_card_id);

-- 接單時間索引（SLA 統計）
CREATE INDEX idx_work_orders_accepted_at
    ON work_orders(accepted_at)
    WHERE accepted_at IS NOT NULL;

-- 完工時間索引（自動結案掃描）
CREATE INDEX idx_work_orders_completed_at
    ON work_orders(completed_at)
    WHERE completed_at IS NOT NULL;
```

> **備註：** `accepted_at` 與 `completed_at` 索引使用部分索引（Partial Index），僅索引非 NULL 值，減少索引體積並提升寫入效能。

---

## 附錄 A：狀態轉換合法性矩陣

快速查閱任意兩狀態之間是否存在合法轉換路徑。

| 來源 ＼ 目標 | created | assigned | accepted | in_progress | completed | closed | cancelled |
|:---|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| **created** | — | T-01 | T-13 | — | — | — | T-02 |
| **assigned** | — | T-04 | T-03 | — | — | — | T-05 |
| **accepted** | — | T-07 | — | T-06 | — | — | T-08 |
| **in_progress** | — | — | — | — | T-09 | — | T-10 |
| **completed** | — | — | — | T-12 | — | T-11 | — |
| **closed** | — | — | — | — | — | — | — |
| **cancelled** | — | — | — | — | — | — | — |

---

## 附錄 B：API 端點與狀態轉換對應

| 轉換 ID | 對應 API 端點 | HTTP 方法 |
|:---|:---|:---|
| T-01 | `POST /api/v2/admin/dispatch/auto-match` | POST |
| T-03 | `POST /api/v2/technician/work-orders/{id}/accept` | POST |
| T-06 | `POST /api/v2/technician/work-orders/{id}/checkin`（建議新增） | POST |
| T-09 | `POST /api/v2/technician/work-orders/{id}/complete` | POST |
| T-11 | `POST /api/v2/admin/work-orders/{id}/close` | POST |
| T-13 | `POST /api/v2/admin/dispatch/assign` | POST |
| T-02, T-05, T-08, T-10 | `POST /api/v2/admin/work-orders/{id}/cancel`（建議新增） | POST |
| T-07 | `POST /api/v2/technician/work-orders/{id}/abandon`（建議新增） | POST |
| T-12 | `POST /api/v2/admin/work-orders/{id}/reject`（建議新增） | POST |

---

## 附錄 C：領域事件與狀態轉換對應

| 領域事件 | 觸發轉換 | 事件消費者 |
|:---|:---|:---|
| `WorkOrderCreated` | ProblemCard L3 升級 → `created` | `MatchTechnicianUseCase`（自動觸發匹配） |
| `WorkOrderAssigned` | T-01 | LINE Push 通知服務（推播候選技師） |
| `WorkOrderAccepted` | T-03, T-13 | LINE Push 通知服務（通知客戶） |
| `ServiceStarted` | T-06 | 計時服務（啟動維修時間追蹤） |
| `ServiceCompleted` | T-09 | `CalculateQuotationUseCase`（觸發帳務計算） |
| `WorkOrderClosed` | T-11 | `GenerateReconciliationUseCase`（帳務結算）、`DraftSOPUseCase`（知識庫回饋） |
| `WorkOrderCancelled` | T-02, T-05, T-08, T-10 | 通知服務（通知相關人員） |
