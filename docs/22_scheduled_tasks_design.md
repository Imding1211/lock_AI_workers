# 排程任務設計 (Scheduled Tasks Design)

**文件版本:** `v1.0`
**最後更新:** `2026-03-31`
**主要作者:** 系統分析師
**狀態:** 草稿 (Draft)

**相關文檔:**
- `docs/03_behavior_driven_development.md` — BDD 情境中的逾時、結算、過期案例
- `docs/06_api_design_specification.md` — API 端點與資料模型定義
- `Schema.sql` — 資料庫結構定義

---

## 1. 技術方案

### 1.1 主要方案：APScheduler + FastAPI

- **框架：** APScheduler 3.x（整合於 FastAPI 生命週期，透過 `lifespan` 事件啟停排程器）
- **持久化：** PostgreSQL Job Store（確保應用程式重啟後任務不遺失）
- **觸發器類型：**
  - `IntervalTrigger` — 固定間隔執行（如每 5 分鐘）
  - `CronTrigger` — 定時排程（如每天凌晨 02:00）

### 1.2 備選方案：Celery Beat + Redis Broker

- 適用於未來多 Worker 水平擴展場景
- 以 Redis 作為訊息佇列，Celery Beat 作為排程觸發器
- 優勢：天然支援分散式任務分配、任務重試、優先級佇列

### 1.3 方案選擇建議

| 面向 | APScheduler | Celery Beat |
|:---|:---|:---|
| 部署複雜度 | 低（內嵌於 FastAPI） | 中（需額外 Redis + Worker 程序） |
| 水平擴展 | 需搭配 advisory lock | 原生支援 |
| 任務持久化 | PostgreSQL Job Store | Redis / RabbitMQ |
| 適用階段 | MVP / 單機部署 | 生產環境多節點部署 |

**建議：** MVP 階段使用 APScheduler，待流量成長後遷移至 Celery Beat。

---

## 2. 任務總覽

| 任務名稱 | 執行頻率 | 觸發時間 | 描述 | 優先級 |
|:---|:---|:---|:---|:---|
| `order_timeout_checker` | 每 5 分鐘 | 持續 | 工單逾時監控與自動處理 | P0 |
| `auto_close_orders` | 每日 | 02:00 | 已完工工單自動結案 | P1 |
| `biweekly_settlement_report` | 雙週 | 每月 1 日、16 日 09:00 | 雙週結算報表產生 | P1 |
| `monthly_commission` | 每月 | 每月 1 日 03:00 | 月結佣金計算 | P1 |
| `stale_case_cleanup` | 每日 | 04:00 | 知識庫過期案例清理 | P2 |
| `database_backup` | 每日 | 01:00 | 資料庫備份至遠端儲存 | P0 |

---

## 3. 任務詳細規格

### 3.1 工單逾時監控 (order_timeout_checker)

- **頻率：** 每 5 分鐘（`IntervalTrigger(minutes=5)`）
- **對應 BDD 情境：** `Fallback to next technician when first match declines`（docs/03，接案逾時 15 分鐘自動推播下一位技師）
- **邏輯：**

  **規則 1 — 已指派但未接受：**
  ```sql
  SELECT * FROM work_orders
  WHERE status = 'assigned'
    AND updated_at < NOW() - INTERVAL '15 minutes';
  ```
  - 處理方式：重新推播至案件池，或依照派工匹配演算法推送給下一位候選技師
  - 記錄逾時事件至工單日誌（對應 BDD：`"林師傅 timeout → push to 陳師傅"`）

  **規則 2 — 已接受但疑似未到場：**
  ```sql
  SELECT * FROM work_orders
  WHERE status = 'accepted'
    AND accepted_at < NOW() - INTERVAL '60 minutes';
  ```
  - 處理方式：發送通知給管理員「技師可能未到場」

  **規則 3 — 進行中但異常滯留：**
  ```sql
  SELECT * FROM work_orders
  WHERE status = 'in_progress'
    AND started_at < NOW() - INTERVAL '24 hours';
  ```
  - 處理方式：發送通知給管理員「工單異常滯留」

  **規則 4 — 緊急案件縮短回應時間：**
  ```sql
  SELECT * FROM work_orders
  WHERE status = 'assigned'
    AND priority = 'urgent'
    AND updated_at < NOW() - INTERVAL '5 minutes';
  ```
  - 處理方式：立即推播下一位候選技師（對應 BDD：緊急案件回應逾時縮短至 5 分鐘）

- **副作用：**
  - 呼叫 `POST /api/v2/admin/notifications/push` 發送通知
  - 可能觸發工單狀態變更（`assigned` → 重回 `created`）
  - 更新 `work_orders.updated_at`

- **錯誤處理：** 任務失敗時記錄 error log，下次執行時重試；連續失敗 3 次觸發告警

---

### 3.2 自動結案 (auto_close_orders)

- **頻率：** 每天凌晨 02:00（`CronTrigger(hour=2, minute=0)`）
- **邏輯：**
  ```sql
  UPDATE work_orders
  SET status = 'closed', updated_at = NOW()
  WHERE status = 'completed'
    AND completed_at < NOW() - INTERVAL '7 days';
  ```
- **副作用：**
  - 更新工單狀態為 `closed`
  - 記錄自動結案原因（`auto_closed_after_7_days`）至工單日誌
  - 觸發技師 `completed_orders` 計數更新（`technicians.completed_orders`）

- **錯誤處理：** 以交易（transaction）包裹批次更新，失敗時整批回滾並記錄 log

---

### 3.3 雙週結算報表產生 (biweekly_settlement_report)

- **頻率：** 每月 1 日和 16 日 09:00（`CronTrigger(day='1,16', hour=9, minute=0)`）
- **對應 BDD 情境：** `Generate bi-weekly settlement report for technician`（docs/03，settlement_cycle = bi-weekly）
- **邏輯：**

  1. **計算結算期間：**
     - 若當日為 1 日 → 期間為上月 16 日 00:00 至上月底 23:59:59
     - 若當日為 16 日 → 期間為當月 1 日 00:00 至 15 日 23:59:59

  2. **彙總發票資料：**
     ```sql
     SELECT wo.technician_id,
            COUNT(*) AS total_orders,
            SUM(i.total) AS total_revenue
     FROM invoices i
     JOIN work_orders wo ON i.work_order_id = wo.id
     WHERE i.status = 'issued'
       AND i.issued_at BETWEEN :period_start AND :period_end
     GROUP BY wo.technician_id;
     ```

  3. **按技師分組建立 Reconciliation 記錄：**
     - 計算平台佣金（15%）：`platform_fee = total_revenue * 0.15`
     - 計算技師應付金額：`technician_payout = total_revenue - platform_fee`
     - 寫入 `reconciliations` 相關資料表

  4. **發送通知：**
     - 呼叫 `POST /api/v2/admin/notifications/push` 通知管理員「新的結算報表已就緒」
     - 通知各技師結算摘要

- **輸出：** Reconciliation 記錄（可透過 `GET /api/v2/admin/accounting/reconciliations` 查詢）
- **錯誤處理：** 單一技師結算失敗不影響其他技師，記錄失敗項並通知管理員人工處理

---

### 3.4 月結佣金計算 (monthly_commission)

- **頻率：** 每月 1 日 03:00（`CronTrigger(day=1, hour=3, minute=0)`）
- **對應任務：** v2_tasks.md [T-304] 月結報表自動生成
- **邏輯：**

  1. **計算每位技師上月統計：**
     ```sql
     SELECT wo.technician_id,
            COUNT(*) AS completed_count,
            SUM(wo.final_price) AS total_revenue,
            SUM(wo.final_price) * 0.15 AS commission
     FROM work_orders wo
     WHERE wo.status IN ('completed', 'closed')
       AND wo.completed_at >= DATE_TRUNC('month', NOW() - INTERVAL '1 month')
       AND wo.completed_at < DATE_TRUNC('month', NOW())
     GROUP BY wo.technician_id;
     ```

  2. **建立 MonthlyReport 記錄：** 包含完工數、總營收、佣金、平均評分等

- **輸出：** MonthlyReport 記錄（支援 CSV/Excel 匯出，對應 [T-305]）
- **錯誤處理：** 計算結果異常（如負值）時標記為待審核，通知管理員

---

### 3.5 知識庫過期案例清理 (stale_case_cleanup)

- **頻率：** 每天凌晨 04:00（`CronTrigger(hour=4, minute=0)`）
- **對應 BDD 情境：** `Admin force-closes a stale case`（docs/03，Stale Cases 概念）
- **邏輯：**
  ```sql
  UPDATE case_entries
  SET is_active = FALSE, updated_at = NOW()
  WHERE match_count = 0
    AND is_active = TRUE
    AND created_at < NOW() - INTERVAL '180 days';
  ```
- **副作用：**
  - 標記為 `is_active = false`（軟刪除，不移除向量資料）
  - 記錄清理數量至系統日誌
  - 清理的案例仍可透過管理後台手動恢復

- **錯誤處理：** 以交易包裹，失敗時回滾並記錄 log

---

### 3.6 資料庫備份 (database_backup)

- **頻率：** 每天凌晨 01:00（`CronTrigger(hour=1, minute=0)`）
- **邏輯：**
  1. 執行 `pg_dump` 產生完整資料庫備份
  2. 壓縮備份檔案（gzip）
  3. 上傳至遠端儲存（S3 / GCS）
  4. 驗證上傳完整性（checksum 比對）
  5. 清理超過 30 天的舊備份

- **保留期限：** 30 天（依 PRD 規定）
- **命名規則：** `smartlock_backup_YYYYMMDD_HHmmss.sql.gz`
- **錯誤處理：** 備份失敗時立即發送告警通知管理員；連續失敗 2 天觸發高優先級告警

---

## 4. 監控與告警

### 4.1 監控指標

| 任務名稱 | 監控指標 | 正常範圍 | 告警條件 |
|:---|:---|:---|:---|
| `order_timeout_checker` | 每次執行處理的逾時工單數 | 0-5 筆 | 單次 > 10 筆（可能系統異常） |
| `order_timeout_checker` | 執行耗時 | < 30 秒 | > 60 秒 |
| `auto_close_orders` | 每次結案數量 | 0-50 筆 | > 100 筆（需確認是否正常） |
| `biweekly_settlement_report` | 執行耗時 | < 5 分鐘 | > 10 分鐘 |
| `biweekly_settlement_report` | 結算異常筆數 | 0 筆 | > 0 筆（需人工介入） |
| `monthly_commission` | 執行耗時 | < 10 分鐘 | > 20 分鐘 |
| `stale_case_cleanup` | 每次清理數量 | 0-20 筆 | > 50 筆 |
| `database_backup` | 備份檔案大小 | 穩定成長 | 較前日縮減 > 20%（資料可能遺失） |
| `database_backup` | 執行耗時 | < 30 分鐘 | > 60 分鐘 |

### 4.2 告警通道

| 嚴重度 | 通知方式 | 範例情境 |
|:---|:---|:---|
| **Critical** | 簡訊 + LINE 推播 + Email | 資料庫備份連續失敗 |
| **Warning** | LINE 推播 + Email | 逾時工單數異常偏高 |
| **Info** | Email / 系統日誌 | 結算報表產生完成 |

### 4.3 健康檢查

- 每個任務執行後記錄 `last_run_at`、`last_status`（success / failed）、`duration_ms`
- 提供 `GET /api/v1/health/scheduler` 端點，回傳所有排程任務的最近執行狀態
- 若任一 P0 任務超過預期執行間隔的 2 倍未執行，觸發告警

---

## 5. 部署注意事項

### 5.1 多 Worker 防重複執行

- 使用 PostgreSQL Advisory Lock 確保同一時間只有一個 Worker 執行特定任務
- 鎖定策略：以任務名稱的 hash 值作為 lock ID
  ```python
  SELECT pg_try_advisory_lock(hashtext('order_timeout_checker'));
  ```
- 取得鎖定失敗時靜默跳過，不視為錯誤

### 5.2 時區設定

- 所有排程觸發時間統一使用 **Asia/Taipei (UTC+8)**
- 資料庫中的時間戳記仍使用 **TIMESTAMP WITH TIME ZONE**（存儲為 UTC）
- APScheduler 設定：`timezone='Asia/Taipei'`

### 5.3 任務相依性

```
database_backup (01:00)
    ↓
auto_close_orders (02:00) — 備份完成後才執行狀態變更
    ↓
monthly_commission (03:00) — 結案完成後才計算佣金
    ↓
stale_case_cleanup (04:00) — 最低優先級，最後執行
```

- `biweekly_settlement_report`（09:00）與上述夜間批次無相依，於上班時間執行方便管理員即時處理
- `order_timeout_checker` 為獨立間隔任務，不受其他任務影響

### 5.4 效能考量

- 所有批次查詢需使用資料庫索引（`idx_work_orders_status`、`idx_work_orders_technician_id`）
- 大量更新使用 batch commit（每 100 筆一次 commit），避免長時間鎖表
- 結算報表等耗時任務設定合理的 timeout（預設 30 分鐘）

### 5.5 日誌規範

- 每個任務啟動時記錄 `[SCHEDULER] {task_name} started at {timestamp}`
- 每個任務完成時記錄 `[SCHEDULER] {task_name} completed in {duration_ms}ms, processed {count} records`
- 失敗時記錄完整 stack trace 與影響範圍
