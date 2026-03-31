# V2.0 派工系統模組介面契約 (Module Interface Contracts)

---

**文件版本 (Document Version):** `v1.0`
**最後更新 (Last Updated):** `2026-03-31`
**主要作者 (Lead Author):** `系統分析師`
**審核者 (Reviewers):** `技術架構師, 核心開發團隊`
**狀態 (Status):** `草稿 (Draft)`

**對應資料庫 Schema:** `Schema.sql`
**對應架構文件:** `docs/05_architecture_and_design_document.md`
**對應 BDD 情境:** `docs/03_behavior_driven_development.md#ⅴ-v20-bdd-情境`
**對應類別關係:** `docs/10_class_relationships.md#22-v20-領域模型`

---

## 目錄 (Table of Contents)

- [Module 6: DispatchService（派工邏輯服務）](#module-6-dispatchservice派工邏輯服務)
  - [規格 6-1: create_work_order](#規格-6-1-create_work_order)
  - [規格 6-2: auto_match](#規格-6-2-auto_match)
  - [規格 6-3: accept_order](#規格-6-3-accept_order)
  - [規格 6-4: start_service](#規格-6-4-start_service)
  - [規格 6-5: complete_order](#規格-6-5-complete_order)
  - [規格 6-6: close_order](#規格-6-6-close_order)
  - [規格 6-7: cancel_order](#規格-6-7-cancel_order)
  - [規格 6-8: manual_assign](#規格-6-8-manual_assign)
- [Module 7: PricingService（報價引擎）](#module-7-pricingservice報價引擎)
  - [規格 7-1: calculate_price](#規格-7-1-calculate_price)
  - [規格 7-2: calculate_final_price](#規格-7-2-calculate_final_price)
  - [規格 7-3: create_rule](#規格-7-3-create_rule)
  - [規格 7-4: update_rule](#規格-7-4-update_rule)
  - [規格 7-5: deactivate_rule](#規格-7-5-deactivate_rule)
- [Module 8: AccountingService（帳務服務）](#module-8-accountingservice帳務服務)
  - [規格 8-1: generate_invoice](#規格-8-1-generate_invoice)
  - [規格 8-2: issue_invoice](#規格-8-2-issue_invoice)
  - [規格 8-3: process_reimbursement](#規格-8-3-process_reimbursement)
  - [規格 8-4: generate_reconciliation](#規格-8-4-generate_reconciliation)
  - [規格 8-5: approve_settlement](#規格-8-5-approve_settlement)
  - [規格 8-6: export_report](#規格-8-6-export_report)
- [測試情境與案例](#測試情境與案例)

---

**目的**: 本文件將 V2.0 BDD 情境 (`docs/03_behavior_driven_development.md#ⅴ-v20-bdd-情境`) 分解到具體的模組層級，使用契約式設計 (Design by Contract, DbC) 精確定義每個函式的職責邊界。所有前置/後置條件均為可程式驗證的具體條件，直接指導 TDD 實踐。

---

## Module 6: DispatchService（派工邏輯服務）

**所在路徑**: `backend/src/smart_lock/application/dispatch/use_cases.py`
**對應領域層**: `backend/src/smart_lock/domains/dispatch/entities.py`
**對應 BDD Feature**: `docs/03_behavior_driven_development.md#feature-智慧派工引擎`、`docs/03_behavior_driven_development.md#feature-師傅工作台`
**對應 API 端點**: `POST /api/v2/dispatch/*`

**模組描述**: DispatchService 是 V2.0 派工系統的核心編排器，管理工單全生命週期：建立、匹配、接單、到場、完工、結案、取消。此模組以 `WorkOrder` 為聚合根，透過 `PricingService` 計算報價、透過 `AccountingService` 觸發帳務流程、透過 `NotificationService` 推播通知。工單狀態機遵循：`created → assigned → accepted → in_progress → completed → closed`，另有 `cancelled` 終態。

**核心聚合根**: `WorkOrder`
**依賴模組**: PricingService, AccountingService, NotificationService
**對應資料表**: `work_orders`, `technicians`

---

### 規格 6-1: `create_work_order`

**描述 (Description)**: 由已確認的 ProblemCard 建立新工單，並透過 PricingService 計算預估報價。

**函式簽名**:
```python
async def create_work_order(
    self,
    problem_card_id: uuid.UUID,
) -> WorkOrderDTO:
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `problem_card_id` 不可為空，且格式為合法 UUID。
    2. `problem_card_id` 對應的 `problem_cards` 記錄存在於資料庫。
    3. 該 ProblemCard 的 `status` = `"confirmed"` 或 `resolution_layer` = `"L3"`。
    4. 該 ProblemCard 尚未關聯到任何 `work_orders` 記錄（`SELECT COUNT(*) FROM work_orders WHERE problem_card_id = :id` 回傳 0）。
    5. ProblemCard 的 `brand` 與 `symptoms` 欄位非空（報價計算所需最低欄位）。

*   **後置條件 (Postconditions)**:
    1. `work_orders` 表新增一筆記錄，`status` = `"created"`。
    2. `work_orders.problem_card_id` = 輸入的 `problem_card_id`。
    3. `work_orders.estimated_price` 已透過 `PricingService.calculate_price()` 計算並寫入，值 > 0。
    4. `work_orders.customer_name`、`customer_phone`、`customer_address` 已從 ProblemCard 關聯的使用者與地址資訊複製。
    5. `work_orders.priority` 已根據 ProblemCard 的 `urgency` 欄位映射設定（urgent → urgent, high → high, medium → normal, low → normal）。
    6. `work_orders.created_at` = 當前時間戳記（UTC）。
    7. 回傳的 `WorkOrderDTO` 包含 `id`、`status`、`estimated_price`、`priority`。

*   **不變性 (Invariants)**:
    1. 一張 ProblemCard 最多對應一張 WorkOrder（`work_orders.problem_card_id` UNIQUE 約束）。
    2. WorkOrder 建立後，`problem_card_id` 不可變更。

*   **例外處理 (Exception Handling)**:
    - `ProblemCardNotFound`: `problem_card_id` 在 `problem_cards` 表中查無記錄。HTTP 404。
    - `InvalidProblemCardStatus`: ProblemCard 的 `status` 不為 `"confirmed"` 且 `resolution_layer` 不為 `"L3"`。HTTP 422。
    - `DuplicateWorkOrder`: 該 ProblemCard 已有關聯工單存在。HTTP 409。
    - `PricingError`: 報價計算失敗（品牌/鎖型組合在 `price_rules` 表中不存在或 `is_active` = false）。HTTP 422。

---

### 規格 6-2: `auto_match`

**描述 (Description)**: 針對已建立的工單，自動匹配最適合的 Top-5 候選技師，並透過 WebSocket 推播通知。

**函式簽名**:
```python
async def auto_match(
    self,
    work_order_id: uuid.UUID,
) -> list[TechnicianMatchDTO]:
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `work_order_id` 對應的 `work_orders` 記錄存在。
    2. 該 WorkOrder 的 `status` = `"created"`。

*   **後置條件 (Postconditions)**:
    1. 回傳 0~5 位候選技師清單，依匹配分數（`score`）降冪排序。
    2. 若候選技師數量 >= 1，`work_orders.status` 更新為 `"assigned"`。
    3. 若候選技師數量 = 0，`work_orders.status` 維持 `"created"`，管理員收到「無可匹配技師」通知。
    4. 每位候選技師透過 WebSocket 收到推播通知，內容包含：工單摘要、預估報價、客戶區域。
    5. 為每位候選技師建立 `DispatchMatch` 記錄，包含 `technician_id`、`score`、`distance_km`、`skill_match`。
    6. 回傳的每個 `TechnicianMatchDTO` 包含 `technician_id`、`name`、`score`、`distance_km`、`estimated_arrival_minutes`。

*   **匹配演算法 (Matching Algorithm)**:

    **第一步 — 篩選條件（必要，全部 AND）：**
    1. `technicians.status` = `"active"`。
    2. `technicians.capabilities` JSONB 包含該工單品牌（`@>` 運算子）。
    3. `technicians.service_regions` JSONB 包含客戶所在區域（以行政區層級比對）。

    **第二步 — 排序權重（加權計算 0~100 分）：**
    | 權重項目 | 比重 | 計算方式 |
    |:---|:---|:---|
    | 距離分數 | 40% | `max(0, 100 - distance_km * 2)`，距離越近分數越高 |
    | 技能匹配度 | 30% | 品牌完全匹配 50 分 + 鎖型經驗加 50 分（依 `completed_orders` 中同品牌比例） |
    | 評分 | 20% | `rating / 5.0 * 100` |
    | 完工率 | 10% | `completed_orders / max(total_assigned, 1) * 100` |

*   **不變性 (Invariants)**:
    1. 匹配過程不修改 `technicians` 表的任何記錄。
    2. 回傳的候選技師數量不超過 5。

*   **例外處理 (Exception Handling)**:
    - `WorkOrderNotFound`: 工單不存在。HTTP 404。
    - `InvalidStatusTransition`: 工單 `status` 不為 `"created"`。HTTP 422。
    - `NoMatchingTechnician`: 無符合篩選條件的技師 → 通知管理員手動處理，回傳空清單（非例外，但寫入事件日誌）。

---

### 規格 6-3: `accept_order`

**描述 (Description)**: 技師接單（搶單模式）。當多位候選技師同時搶單時，僅第一位成功，其餘收到 `OrderAlreadyTaken` 錯誤。

**函式簽名**:
```python
async def accept_order(
    self,
    work_order_id: uuid.UUID,
    technician_id: uuid.UUID,
    estimated_arrival_minutes: int,
) -> WorkOrderDTO:
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `work_order_id` 對應的 `work_orders` 記錄存在。
    2. WorkOrder 的 `status` = `"assigned"`。
    3. `technician_id` 為該工單的候選技師之一（存在於 `DispatchMatch` 記錄中）。
    4. 該技師的 `technicians.status` = `"active"`。
    5. `estimated_arrival_minutes` 為正整數且 <= 480（最長 8 小時）。

*   **後置條件 (Postconditions)**:
    1. `work_orders.status` → `"accepted"`。
    2. `work_orders.technician_id` = `technician_id`。
    3. `work_orders.accepted_at` = 當前時間戳記（UTC）。
    4. 其他候選技師收到 `order_taken` WebSocket 通知，告知該工單已被接走。
    5. 客戶收到「技師已接單」通知，內容包含技師姓名與預計到達時間。
    6. 回傳的 `WorkOrderDTO` 包含更新後的 `status`、`technician_id`、`accepted_at`。

*   **並行控制 (Concurrency Control)**:
    1. 使用 `SELECT ... FOR UPDATE` 鎖定 `work_orders` 該列。
    2. 鎖定後再次檢查 `status` 仍為 `"assigned"`，確認未被其他交易搶先更新。
    3. 若 `status` 已非 `"assigned"`，釋放鎖並拋出 `OrderAlreadyTaken`。

*   **不變性 (Invariants)**:
    1. 一張 WorkOrder 僅能被一位技師接單（`technician_id` 設定後，`status` 不再允許其他技師接單）。
    2. `accepted_at` 一旦設定，不可被後續操作覆寫。

*   **例外處理 (Exception Handling)**:
    - `WorkOrderNotFound`: 工單不存在。HTTP 404。
    - `InvalidStatusTransition`: 工單 `status` 不為 `"assigned"`。HTTP 422。
    - `OrderAlreadyTaken`: 工單已被其他技師接走（Race condition 處理）。HTTP 409。
    - `UnauthorizedTechnician`: 非該工單的候選技師嘗試接單。HTTP 403。
    - `InvalidArrivalEstimate`: `estimated_arrival_minutes` 不合法（<= 0 或 > 480）。HTTP 422。

---

### 規格 6-4: `start_service`

**描述 (Description)**: 技師到達現場，標記開始維修。

**函式簽名**:
```python
async def start_service(
    self,
    work_order_id: uuid.UUID,
    technician_id: uuid.UUID,
) -> WorkOrderDTO:
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `work_order_id` 對應的 WorkOrder 存在。
    2. WorkOrder 的 `status` = `"accepted"`。
    3. `technician_id` = WorkOrder 的 `technician_id`（僅接單技師可操作）。

*   **後置條件 (Postconditions)**:
    1. `work_orders.status` → `"in_progress"`。
    2. `work_orders.started_at` = 當前時間戳記（UTC）。
    3. 客戶收到「技師已到場，開始維修」通知。

*   **不變性 (Invariants)**:
    1. `started_at` 必定晚於 `accepted_at`。
    2. `started_at` 一旦設定，不可被後續操作覆寫。

*   **例外處理 (Exception Handling)**:
    - `WorkOrderNotFound`: 工單不存在。HTTP 404。
    - `InvalidStatusTransition`: 工單 `status` 不為 `"accepted"`。HTTP 422。
    - `UnauthorizedTechnician`: 操作者非該工單的指派技師。HTTP 403。

---

### 規格 6-5: `complete_order`

**描述 (Description)**: 技師完成維修後提交完工報告，系統計算最終結算金額並觸發帳務流程。

**函式簽名**:
```python
async def complete_order(
    self,
    work_order_id: uuid.UUID,
    technician_id: uuid.UUID,
    report: CompletionReportDTO,
) -> WorkOrderDTO:
```

**CompletionReportDTO 結構**:
```python
class CompletionReportDTO:
    summary: str                    # 施工報告（必填，10~1000 字元）
    materials_used: list[MaterialDTO]  # 使用材料清單（可為空）
    before_photos: list[str]        # 維修前照片 URL（可為空）
    after_photos: list[str]         # 維修後照片 URL（必填，至少 1 張）

class MaterialDTO:
    name: str           # 材料名稱
    quantity: int        # 數量（>= 1）
    unit_price: Decimal  # 單價（>= 0）
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `work_order_id` 對應的 WorkOrder 存在。
    2. WorkOrder 的 `status` = `"in_progress"`。
    3. `technician_id` = WorkOrder 的 `technician_id`。
    4. `report.summary` 長度介於 10~1000 字元（`10 <= len(report.summary) <= 1000`）。
    5. `report.after_photos` 至少包含 1 個有效 URL（`len(report.after_photos) >= 1`）。
    6. `report.materials_used` 中每項材料的 `quantity` >= 1 且 `unit_price` >= 0。

*   **後置條件 (Postconditions)**:
    1. `work_orders.status` → `"completed"`。
    2. `work_orders.completed_at` = 當前時間戳記（UTC）。
    3. `work_orders.service_report` = `report.summary`。
    4. `work_orders.photos` JSONB 包含 `before_photos` + `after_photos`。
    5. `work_orders.materials_used` JSONB 包含材料清單。
    6. `work_orders.final_price` = `PricingService.calculate_final_price(estimated_price, materials, modifiers)` 計算結果，值 > 0。
    7. `AccountingService.generate_invoice(work_order_id)` 已被呼叫，`invoices` 表新增一筆記錄。
    8. 管理員收到「新完工報告待確認」通知。
    9. 客戶收到「維修已完成」通知，內容包含最終金額。

*   **不變性 (Invariants)**:
    1. `completed_at` 必定晚於 `started_at`。
    2. `final_price` >= `estimated_price * 0.5`（最終金額不低於預估的 50%，防止異常資料）。
    3. `final_price` <= `estimated_price * 3.0`（最終金額不高於預估的 300%，超出需管理員審核）。

*   **例外處理 (Exception Handling)**:
    - `WorkOrderNotFound`: 工單不存在。HTTP 404。
    - `InvalidStatusTransition`: 工單 `status` 不為 `"in_progress"`。HTTP 422。
    - `UnauthorizedTechnician`: 操作者非該工單的指派技師。HTTP 403。
    - `InvalidCompletionReport`: 完工報告不符驗證規則（summary 長度不足、缺少 after_photos）。HTTP 422。
    - `PricingError`: 最終金額計算失敗。HTTP 500。

---

### 規格 6-6: `close_order`

**描述 (Description)**: 管理員確認結案，將工單標記為最終完結狀態。

**函式簽名**:
```python
async def close_order(
    self,
    work_order_id: uuid.UUID,
    admin_id: uuid.UUID,
) -> WorkOrderDTO:
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `work_order_id` 對應的 WorkOrder 存在。
    2. WorkOrder 的 `status` = `"completed"`。
    3. `admin_id` 對應的使用者存在且 `role` 為 `"admin"` 或 `"super_admin"`。

*   **後置條件 (Postconditions)**:
    1. `work_orders.status` → `"closed"`。
    2. `work_orders.updated_at` = 當前時間戳記（UTC）。
    3. 技師的 `technicians.completed_orders` 累計 +1。
    4. 客戶收到「案件已結案」通知。

*   **不變性 (Invariants)**:
    1. `"closed"` 為終態，結案後不可再變更狀態（除系統層級的資料修正）。

*   **例外處理 (Exception Handling)**:
    - `WorkOrderNotFound`: 工單不存在。HTTP 404。
    - `InvalidStatusTransition`: 工單 `status` 不為 `"completed"`。HTTP 422。
    - `UnauthorizedOperation`: 操作者非管理員角色。HTTP 403。

---

### 規格 6-7: `cancel_order`

**描述 (Description)**: 取消工單。可由管理員、技師或系統觸發。

**函式簽名**:
```python
async def cancel_order(
    self,
    work_order_id: uuid.UUID,
    cancelled_by: uuid.UUID,
    reason: str,
) -> WorkOrderDTO:
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `work_order_id` 對應的 WorkOrder 存在。
    2. WorkOrder 的 `status` 不為 `"completed"`、`"closed"` 或 `"cancelled"`（即 `status in ("created", "assigned", "accepted", "in_progress")`）。
    3. `cancelled_by` 對應的使用者存在。
    4. `reason` 非空字串，長度 >= 5 字元。

*   **後置條件 (Postconditions)**:
    1. `work_orders.status` → `"cancelled"`。
    2. `work_orders.updated_at` = 當前時間戳記（UTC）。
    3. 取消原因記錄於工單（可存入 `service_report` 或獨立欄位）。
    4. 若原工單已有指派技師（`status` 曾為 `"accepted"` 或 `"in_progress"`），技師收到「工單已取消」通知。
    5. 客戶收到「案件已取消」通知，內容包含取消原因。
    6. 若取消者為技師且當月取消次數 >= 3，記錄警告事件。

*   **不變性 (Invariants)**:
    1. `"cancelled"` 為終態，取消後不可再變更狀態。

*   **例外處理 (Exception Handling)**:
    - `WorkOrderNotFound`: 工單不存在。HTTP 404。
    - `InvalidStatusTransition`: 工單已為終態（completed / closed / cancelled）。HTTP 422。
    - `InvalidCancelReason`: 取消原因為空或長度不足。HTTP 422。

---

### 規格 6-8: `manual_assign`

**描述 (Description)**: 管理員手動指派技師，跳過自動匹配流程。常用於無法自動配對或需要特殊處理的案件。

**函式簽名**:
```python
async def manual_assign(
    self,
    work_order_id: uuid.UUID,
    technician_id: uuid.UUID,
    admin_id: uuid.UUID,
    reason: str,
) -> WorkOrderDTO:
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `work_order_id` 對應的 WorkOrder 存在。
    2. WorkOrder 的 `status` = `"created"`（尚未自動匹配或匹配失敗）。
    3. `technician_id` 對應的 `technicians` 記錄存在且 `status` = `"active"`。
    4. `admin_id` 對應的使用者存在且 `role` 為 `"admin"` 或 `"super_admin"`。
    5. `reason` 非空字串（手動指派需記錄理由）。

*   **後置條件 (Postconditions)**:
    1. `work_orders.status` → `"accepted"`（跳過 `"assigned"` 階段）。
    2. `work_orders.technician_id` = `technician_id`。
    3. `work_orders.accepted_at` = 當前時間戳記（UTC）。
    4. 指派原因記錄於審計日誌（admin_id, reason, timestamp）。
    5. 指定技師收到「管理員指派工單」推播通知。
    6. 客戶收到「已為您安排技師」通知。

*   **不變性 (Invariants)**:
    1. 手動指派與自動匹配互斥：已執行 `auto_match` 且 `status` = `"assigned"` 的工單不可再手動指派。

*   **例外處理 (Exception Handling)**:
    - `WorkOrderNotFound`: 工單不存在。HTTP 404。
    - `InvalidStatusTransition`: 工單 `status` 不為 `"created"`。HTTP 422。
    - `TechnicianNotFound`: 技師不存在。HTTP 404。
    - `TechnicianInactive`: 技師 `status` 不為 `"active"`。HTTP 422。
    - `UnauthorizedOperation`: 操作者非管理員角色。HTTP 403。

---

## Module 7: PricingService（報價引擎）

**所在路徑**: `backend/src/smart_lock/application/pricing/use_cases.py`
**對應領域層**: `backend/src/smart_lock/domains/pricing/entities.py`
**對應 BDD Feature**: `docs/03_behavior_driven_development.md#feature-標準化定價引擎`
**對應 API 端點**: `GET /api/v2/pricing/calculate`, `POST /api/v2/admin/pricing/rules`

**模組描述**: PricingService 負責根據品牌、鎖型、難度查詢 `price_rules` 報價表並計算費用，支援多種加價項目（夜間、偏遠、急件、假日）。此模組為純計算服務，不持有狀態，不直接操作工單。

**核心實體**: `PriceRule`
**依賴模組**: 無（被 DispatchService 依賴）
**對應資料表**: `price_rules`

---

### 規格 7-1: `calculate_price`

**描述 (Description)**: 根據品牌、鎖型、難度與加價修飾符，計算預估報價。

**函式簽名**:
```python
async def calculate_price(
    self,
    brand: str,
    lock_type: str,
    difficulty: str,
    modifiers: list[str] | None = None,
) -> PriceEstimateDTO:
```

**PriceEstimateDTO 結構**:
```python
class PriceEstimateDTO:
    base_price: Decimal       # 基礎價格（來自 price_rules.base_price）
    labor_cost: Decimal       # 工資（來自 price_rules.labor_cost）
    parts_cost: Decimal       # 標準材料費（來自 price_rules.parts_cost）
    surcharges: list[SurchargeDTO]  # 加價項目明細
    total: Decimal            # 總計

class SurchargeDTO:
    type: str        # 加價類型（night / remote / urgent / holiday）
    label: str       # 中文說明
    amount: Decimal  # 加價金額或比例計算後金額
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `brand` 非空字串。
    2. `lock_type` 非空字串。
    3. `difficulty` 為 `"easy"`、`"medium"` 或 `"hard"` 之一。
    4. `brand` + `lock_type` + `difficulty` 的組合在 `price_rules` 表中存在且 `is_active` = `true`。
    5. `modifiers`（若提供）中的每個元素必須為 `"night"`、`"remote"`、`"urgent"`、`"holiday"` 之一。

*   **後置條件 (Postconditions)**:
    1. 回傳完整報價明細 `PriceEstimateDTO`。
    2. `base_price` = `price_rules.base_price`（查詢結果）。
    3. `labor_cost` = `price_rules.labor_cost`。
    4. `parts_cost` = `price_rules.parts_cost`。
    5. `total` = `base_price` + `sum(surcharges[*].amount)`，且 `total` > 0。
    6. 所有金額以新台幣計算，小數點後兩位（四捨五入）。

*   **加價規則 (Modifier Rules)**:

    | 修飾符 | 中文名稱 | 計算方式 | 觸發條件 |
    |:---|:---|:---|:---|
    | `"night"` | 夜間加價 | `base_price * 0.30` | 服務時間落於 22:00~06:00 (UTC+8) |
    | `"remote"` | 偏遠地區加價 | 固定 +500 元 | 客戶地址位於偏遠區域清單內 |
    | `"urgent"` | 急件加價 | `base_price * 0.50` | ProblemCard.urgency = `"urgent"` |
    | `"holiday"` | 國定假日加價 | `base_price * 0.50` | 服務日期為中華民國國定假日 |

    **加價疊加規則**: 百分比類加價以 `base_price` 為基數分別計算後累加（非乘法疊加）。例如：夜間 + 急件 = `base_price + base_price * 0.30 + base_price * 0.50` = `base_price * 1.80`。

*   **不變性 (Invariants)**:
    1. 同一次計算中，相同修飾符不重複套用。
    2. `total` >= `base_price`（加價不為負數）。

*   **例外處理 (Exception Handling)**:
    - `PriceRuleNotFound`: `brand` + `lock_type` + `difficulty` 組合在 `price_rules` 表中查無記錄。HTTP 404。
    - `InactivePriceRule`: 查到的規則 `is_active` = `false`。HTTP 422。
    - `InvalidModifier`: `modifiers` 中包含不支援的修飾符。HTTP 422。

---

### 規格 7-2: `calculate_final_price`

**描述 (Description)**: 根據實際使用材料與加價項目，計算最終結算金額。通常在技師提交完工報告時由 DispatchService 呼叫。

**函式簽名**:
```python
async def calculate_final_price(
    self,
    estimated_price: Decimal,
    materials: list[MaterialDTO],
    modifiers: list[str] | None = None,
) -> Decimal:
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `estimated_price` > 0。
    2. `materials` 中每項材料的 `quantity` >= 1 且 `unit_price` >= 0。

*   **後置條件 (Postconditions)**:
    1. 回傳最終金額 = `estimated_price` + `sum(material.quantity * material.unit_price for material in materials)` + 額外加價。
    2. 回傳值 > 0，小數點後兩位。

*   **不變性 (Invariants)**:
    1. 最終金額不可為負數。

*   **例外處理 (Exception Handling)**:
    - `InvalidMaterialData`: 材料資料不合法（數量為 0 或負數、單價為負數）。HTTP 422。

---

### 規格 7-3: `create_rule`

**描述 (Description)**: 管理員新增報價規則。

**函式簽名**:
```python
async def create_rule(
    self,
    brand: str,
    lock_type: str,
    difficulty: str,
    base_price: Decimal,
    labor_cost: Decimal,
    parts_cost: Decimal,
    admin_id: uuid.UUID,
) -> PriceRuleDTO:
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `brand`、`lock_type` 非空字串。
    2. `difficulty` 為 `"easy"`、`"medium"` 或 `"hard"` 之一。
    3. `base_price` > 0，`labor_cost` >= 0，`parts_cost` >= 0。
    4. `brand` + `lock_type` + `difficulty` 的組合在 `price_rules` 表中不存在（或僅存在 `is_active` = `false` 的記錄）。
    5. `admin_id` 對應的使用者 `role` 為 `"admin"` 或 `"super_admin"`。

*   **後置條件 (Postconditions)**:
    1. `price_rules` 表新增一筆記錄，`is_active` = `true`。
    2. 操作記錄寫入審計日誌（admin_id, action="create_rule", timestamp）。

*   **例外處理 (Exception Handling)**:
    - `DuplicatePriceRule`: 該組合已有啟用中的規則。HTTP 409。
    - `UnauthorizedOperation`: 操作者非管理員。HTTP 403。

---

### 規格 7-4: `update_rule`

**描述 (Description)**: 管理員更新既有報價規則。

**函式簽名**:
```python
async def update_rule(
    self,
    rule_id: uuid.UUID,
    base_price: Decimal | None = None,
    labor_cost: Decimal | None = None,
    parts_cost: Decimal | None = None,
    admin_id: uuid.UUID = ...,
) -> PriceRuleDTO:
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `rule_id` 對應的 `price_rules` 記錄存在且 `is_active` = `true`。
    2. 至少提供一個更新欄位。
    3. 若提供 `base_price`，需 > 0。

*   **後置條件 (Postconditions)**:
    1. 指定欄位已更新，`updated_at` = 當前時間。
    2. 操作記錄寫入審計日誌（包含更新前後的值）。

*   **例外處理 (Exception Handling)**:
    - `PriceRuleNotFound`: 規則不存在。HTTP 404。
    - `InactivePriceRule`: 規則已停用，需先啟用才能更新。HTTP 422。

---

### 規格 7-5: `deactivate_rule`

**描述 (Description)**: 管理員停用報價規則（軟刪除）。

**函式簽名**:
```python
async def deactivate_rule(
    self,
    rule_id: uuid.UUID,
    admin_id: uuid.UUID,
) -> PriceRuleDTO:
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `rule_id` 對應的 `price_rules` 記錄存在且 `is_active` = `true`。
    2. `admin_id` 對應的使用者 `role` 為 `"admin"` 或 `"super_admin"`。

*   **後置條件 (Postconditions)**:
    1. `price_rules.is_active` → `false`。
    2. `price_rules.updated_at` = 當前時間。
    3. 後續呼叫 `calculate_price` 使用該 `brand` + `lock_type` + `difficulty` 組合時，將收到 `PriceRuleNotFound` 或 `InactivePriceRule`。

*   **不變性 (Invariants)**:
    1. 已完成工單引用的報價不受停用影響（`work_orders.estimated_price` 與 `final_price` 為快照值）。

*   **例外處理 (Exception Handling)**:
    - `PriceRuleNotFound`: 規則不存在。HTTP 404。
    - `AlreadyInactive`: 規則已為停用狀態。HTTP 422。

---

## Module 8: AccountingService（帳務服務）

**所在路徑**: `backend/src/smart_lock/application/accounting/use_cases.py`
**對應領域層**: `backend/src/smart_lock/domains/accounting/entities.py`
**對應 BDD Feature**: `docs/03_behavior_driven_development.md#feature-自動化會計系統`
**對應 API 端點**: `POST /api/v2/accounting/*`, `GET /api/v2/admin/accounting/*`

**模組描述**: AccountingService 負責發票產生、代墊款審核、對帳結算與報表匯出。此模組在工單完工時由 DispatchService 觸發發票建立，並支援按期間產生技師對帳單與結算單，最終由管理員審核後撥款。

**核心實體**: `Invoice`, `Reconciliation`, `Settlement`
**依賴模組**: DispatchService（事件訂閱：ServiceCompleted）
**對應資料表**: `invoices`（`reconciliations`, `settlements` 待建立）

---

### 規格 8-1: `generate_invoice`

**描述 (Description)**: 由已完工的工單自動建立發票草稿，包含費用明細。

**函式簽名**:
```python
async def generate_invoice(
    self,
    work_order_id: uuid.UUID,
) -> InvoiceDTO:
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `work_order_id` 對應的 WorkOrder 存在。
    2. WorkOrder 的 `status` = `"completed"`。
    3. 該 WorkOrder 尚未有關聯的 Invoice（`SELECT COUNT(*) FROM invoices WHERE work_order_id = :id` 回傳 0）。
    4. WorkOrder 的 `final_price` 不為 NULL 且 > 0。

*   **後置條件 (Postconditions)**:
    1. `invoices` 表新增一筆記錄，`status` = `"draft"`。
    2. `invoices.work_order_id` = 輸入的 `work_order_id`。
    3. `invoices.amount` = WorkOrder 的 `final_price`。
    4. `invoices.tax` = `amount * 0.05`（5% 營業稅）。
    5. `invoices.total` = `amount + tax`。
    6. `invoices.line_items` JSONB 包含至少一項（基本工資），若有材料費則額外列出每項材料。
    7. `invoices.invoice_number` 為系統產生的唯一編號，格式：`INV-YYYYMMDD-XXXX`（當日流水號）。
    8. 回傳的 `InvoiceDTO` 包含 `id`、`invoice_number`、`amount`、`tax`、`total`、`status`、`line_items`。

*   **不變性 (Invariants)**:
    1. 一張 WorkOrder 最多對應一張 Invoice。
    2. `invoice_number` 全局唯一（UNIQUE 約束）。
    3. `total` = `amount` + `tax`（精確到小數點後兩位）。

*   **例外處理 (Exception Handling)**:
    - `WorkOrderNotFound`: 工單不存在。HTTP 404。
    - `InvalidWorkOrderStatus`: 工單 `status` 不為 `"completed"`。HTTP 422。
    - `DuplicateInvoice`: 該工單已有 Invoice 存在。HTTP 409。
    - `InvalidFinalPrice`: `final_price` 為 NULL 或 <= 0。HTTP 422。

---

### 規格 8-2: `issue_invoice`

**描述 (Description)**: 將草稿發票正式開立。

**函式簽名**:
```python
async def issue_invoice(
    self,
    invoice_id: uuid.UUID,
) -> InvoiceDTO:
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `invoice_id` 對應的 Invoice 存在。
    2. Invoice 的 `status` = `"draft"`。

*   **後置條件 (Postconditions)**:
    1. `invoices.status` → `"issued"`。
    2. `invoices.issued_at` = 當前時間戳記（UTC）。
    3. 客戶收到發票通知（含 `invoice_number`、`total` 金額）。

*   **不變性 (Invariants)**:
    1. 開立後的發票金額不可變更（`amount`、`tax`、`total` 為唯讀）。

*   **例外處理 (Exception Handling)**:
    - `InvoiceNotFound`: 發票不存在。HTTP 404。
    - `InvalidInvoiceStatus`: 發票 `status` 不為 `"draft"`。HTTP 422。

---

### 規格 8-3: `process_reimbursement`

**描述 (Description)**: 審核技師代墊的材料費用，決定核銷結果。

**函式簽名**:
```python
async def process_reimbursement(
    self,
    invoice_id: uuid.UUID,
    materials: list[MaterialDTO],
    admin_id: uuid.UUID,
) -> ReimbursementResultDTO:
```

**ReimbursementResultDTO 結構**:
```python
class ReimbursementResultDTO:
    status: str              # approved / rejected / partially_approved
    approved_amount: Decimal  # 核准金額
    rejected_items: list[str] # 被駁回的材料名稱
    reason: str              # 審核說明
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `invoice_id` 對應的 Invoice 存在。
    2. `materials` 非空（至少一項代墊材料）。
    3. 每項材料的 `unit_price` > 0 且 `quantity` >= 1。
    4. `admin_id` 對應的使用者 `role` 為 `"admin"` 或 `"super_admin"`。

*   **後置條件 (Postconditions)**:
    1. 回傳 `ReimbursementResultDTO`，`status` 為 `"approved"`、`"rejected"` 或 `"partially_approved"` 之一。
    2. `approved_amount` >= 0 且 <= `sum(material.quantity * material.unit_price)`。
    3. 若 `status` = `"approved"`，技師的代墊款納入下期對帳結算。
    4. 審核結果記錄於審計日誌（admin_id, invoice_id, result, timestamp）。

*   **例外處理 (Exception Handling)**:
    - `InvoiceNotFound`: 發票不存在。HTTP 404。
    - `EmptyMaterialList`: 材料清單為空。HTTP 422。
    - `UnauthorizedOperation`: 操作者非管理員。HTTP 403。

---

### 規格 8-4: `generate_reconciliation`

**描述 (Description)**: 產生指定期間的技師對帳單，彙總所有已開立發票的服務收入、平台佣金與技師應收款項。

**函式簽名**:
```python
async def generate_reconciliation(
    self,
    period_start: date,
    period_end: date,
    technician_id: uuid.UUID | None = None,
) -> ReconciliationDTO:
```

**ReconciliationDTO 結構**:
```python
class ReconciliationDTO:
    id: uuid.UUID
    technician_id: uuid.UUID
    period_start: date
    period_end: date
    total_orders: int           # 期間完工單數
    total_revenue: Decimal      # 總營收
    platform_fee: Decimal       # 平台佣金（15%）
    technician_payout: Decimal  # 技師應收（85%）
    status: str                 # pending / approved / disputed
    invoice_ids: list[uuid.UUID]  # 包含的發票 ID 清單
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `period_start` < `period_end`。
    2. `period_end` <= 當前日期（不可產生未來的對帳單）。
    3. 若提供 `technician_id`，該技師必須存在於 `technicians` 表。
    4. 指定期間內至少有一張 `status` = `"issued"` 的 Invoice。

*   **後置條件 (Postconditions)**:
    1. 建立 `Reconciliation` 記錄，`status` = `"pending"`。
    2. `total_orders` = 期間內該技師的已開立 Invoice 數量。
    3. `total_revenue` = `SUM(invoices.total)` for all matched invoices。
    4. `platform_fee` = `total_revenue * 0.15`（平台佣金 15%）。
    5. `technician_payout` = `total_revenue - platform_fee`。
    6. `technician_payout` + `platform_fee` = `total_revenue`（精確到分）。
    7. 若未指定 `technician_id`，為所有有服務紀錄的技師各產生一份對帳單。

*   **不變性 (Invariants)**:
    1. 同一技師的同一期間不可重複產生對帳單。
    2. 對帳單僅包含 `status` = `"issued"` 的發票（草稿或已取消的不計入）。

*   **例外處理 (Exception Handling)**:
    - `InvalidDateRange`: `period_start` >= `period_end` 或 `period_end` > 當前日期。HTTP 422。
    - `TechnicianNotFound`: 指定的技師不存在。HTTP 404。
    - `NoInvoicesInPeriod`: 指定期間內無已開立發票。HTTP 404。
    - `DuplicateReconciliation`: 該技師該期間已有對帳單。HTTP 409。

---

### 規格 8-5: `approve_settlement`

**描述 (Description)**: 管理員審核對帳單並產生結算單，標記為待撥款狀態。

**函式簽名**:
```python
async def approve_settlement(
    self,
    reconciliation_id: uuid.UUID,
    admin_id: uuid.UUID,
) -> SettlementDTO:
```

**SettlementDTO 結構**:
```python
class SettlementDTO:
    id: uuid.UUID
    reconciliation_id: uuid.UUID
    technician_id: uuid.UUID
    amount: Decimal          # 結算金額 = technician_payout
    currency: str            # TWD
    status: str              # pending_payment / paid
    payment_method: str      # bank_transfer
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `reconciliation_id` 對應的 Reconciliation 存在。
    2. Reconciliation 的 `status` = `"pending"`。
    3. `admin_id` 對應的使用者 `role` 為 `"admin"` 或 `"super_admin"`。

*   **後置條件 (Postconditions)**:
    1. Reconciliation 的 `status` → `"approved"`。
    2. Reconciliation 的 `approved_by` = `admin_id`。
    3. 建立 `Settlement` 記錄，`status` = `"pending_payment"`。
    4. `Settlement.amount` = `Reconciliation.technician_payout`。
    5. `Settlement.currency` = `"TWD"`。
    6. 技師收到「對帳單已審核通過，結算款項處理中」通知。

*   **例外處理 (Exception Handling)**:
    - `ReconciliationNotFound`: 對帳單不存在。HTTP 404。
    - `InvalidReconciliationStatus`: 對帳單 `status` 不為 `"pending"`（可能已審核或有爭議）。HTTP 422。
    - `UnauthorizedOperation`: 操作者非管理員。HTTP 403。

---

### 規格 8-6: `export_report`

**描述 (Description)**: 匯出結算報表為指定格式檔案。

**函式簽名**:
```python
async def export_report(
    self,
    settlement_id: uuid.UUID,
    format: str,
) -> bytes:
```

**契約式設計 (Design by Contract, DbC)**:

*   **前置條件 (Preconditions)**:
    1. `settlement_id` 對應的 Settlement 存在。
    2. `format` 為 `"csv"` 或 `"xlsx"` 之一。

*   **後置條件 (Postconditions)**:
    1. 回傳二進位資料（`bytes`），內容為對應格式的報表檔案。
    2. CSV 報表包含欄位：`結算編號`、`技師姓名`、`期間`、`總單數`、`總營收`、`平台佣金`、`技師應收`、`結算狀態`。
    3. Excel 報表另包含各工單明細工作表（invoice_number, work_order_id, amount, completed_at）。
    4. 檔案大小 > 0 bytes。

*   **例外處理 (Exception Handling)**:
    - `SettlementNotFound`: 結算單不存在。HTTP 404。
    - `UnsupportedFormat`: `format` 不為 `"csv"` 或 `"xlsx"`。HTTP 422。

---

## 測試情境與案例

以下測試案例涵蓋三個模組的正常流程、異常路徑與邊界條件。

---

### TC-601: 工單建立 — 正常流程

*   **測試案例 ID**: `TC-601`
*   **對應規格**: 規格 6-1 `create_work_order`
*   **描述**: 由一張已確認的 ProblemCard 成功建立工單，驗證報價計算與資料複製。
*   **測試步驟 (Arrange-Act-Assert)**:
    1.  **Arrange**:
        - 建立 ProblemCard 記錄：`status` = `"confirmed"`, `brand` = `"Yale"`, `model` = `"YDM-7116"`, `symptoms` = `"密碼鍵盤無回應"`, `urgency` = `"high"`, `location` = `"台北市大安區"`。
        - 建立 `price_rules` 記錄：`brand` = `"Yale"`, `lock_type` = `"密碼鎖"`, `difficulty` = `"medium"`, `base_price` = 1500, `is_active` = `true`。
    2.  **Act**: 呼叫 `create_work_order(problem_card_id=<上述 ProblemCard ID>)`。
    3.  **Assert**:
        - 驗證 `work_orders` 表新增一筆記錄，`status` = `"created"`。
        - 驗證 `work_orders.estimated_price` = 1500。
        - 驗證 `work_orders.priority` = `"high"`。
        - 驗證 `work_orders.customer_address` 包含 `"台北市大安區"`。
        - 驗證 `work_orders.problem_card_id` = 輸入的 ProblemCard ID。

---

### TC-602: 搶單競爭 — 同時兩人接單

*   **測試案例 ID**: `TC-602`
*   **對應規格**: 規格 6-3 `accept_order`
*   **描述**: 兩位候選技師同時嘗試接單，驗證並行控制僅允許一人成功。
*   **測試步驟 (Arrange-Act-Assert)**:
    1.  **Arrange**:
        - 建立 WorkOrder：`status` = `"assigned"`。
        - 建立兩位候選技師 A 與 B，均為該工單的 DispatchMatch 記錄。
    2.  **Act**: 使用 `asyncio.gather` 同時呼叫 `accept_order(work_order_id, technician_A_id, 60)` 與 `accept_order(work_order_id, technician_B_id, 45)`。
    3.  **Assert**:
        - 恰好一人成功，`work_orders.status` = `"accepted"`，`technician_id` 為成功者。
        - 另一人收到 `OrderAlreadyTaken` 例外（HTTP 409）。
        - 驗證 `work_orders.accepted_at` 不為 NULL。

---

### TC-603: 報價計算 — 夜間急件

*   **測試案例 ID**: `TC-603`
*   **對應規格**: 規格 7-1 `calculate_price`
*   **描述**: 計算含夜間與急件加價的報價，驗證加價疊加邏輯。
*   **測試步驟 (Arrange-Act-Assert)**:
    1.  **Arrange**:
        - 建立 `price_rules` 記錄：`brand` = `"Samsung"`, `lock_type` = `"指紋推拉鎖"`, `difficulty` = `"hard"`, `base_price` = 2500, `is_active` = `true`。
    2.  **Act**: 呼叫 `calculate_price(brand="Samsung", lock_type="指紋推拉鎖", difficulty="hard", modifiers=["night", "urgent"])`。
    3.  **Assert**:
        - 驗證 `base_price` = 2500。
        - 驗證 `surcharges` 包含：夜間加價 `2500 * 0.30 = 750`、急件加價 `2500 * 0.50 = 1250`。
        - 驗證 `total` = `2500 + 750 + 1250` = 4500。

---

### TC-604: 工單建立 — 重複建立防護

*   **測試案例 ID**: `TC-604`
*   **對應規格**: 規格 6-1 `create_work_order`
*   **描述**: 同一張 ProblemCard 重複建立工單時，應收到 DuplicateWorkOrder 錯誤。
*   **測試步驟 (Arrange-Act-Assert)**:
    1.  **Arrange**:
        - 建立 ProblemCard 並已成功建立一張 WorkOrder。
    2.  **Act**: 再次呼叫 `create_work_order(problem_card_id=<同一 ProblemCard ID>)`。
    3.  **Assert**:
        - 預期拋出 `DuplicateWorkOrder` 例外（HTTP 409）。
        - 驗證 `work_orders` 表中該 ProblemCard 僅關聯一筆記錄。

---

### TC-605: 報價規則未定義 — 查無品牌鎖型

*   **測試案例 ID**: `TC-605`
*   **對應規格**: 規格 7-1 `calculate_price`
*   **描述**: 使用未設定的品牌/鎖型組合計算報價時，應收到 PriceRuleNotFound 錯誤。
*   **測試步驟 (Arrange-Act-Assert)**:
    1.  **Arrange**: `price_rules` 表中無 `brand` = `"Philips"` 的記錄。
    2.  **Act**: 呼叫 `calculate_price(brand="Philips", lock_type="digital_lock", difficulty="medium")`。
    3.  **Assert**:
        - 預期拋出 `PriceRuleNotFound` 例外（HTTP 404）。

---

### TC-606: 自動匹配 — 無符合技師

*   **測試案例 ID**: `TC-606`
*   **對應規格**: 規格 6-2 `auto_match`
*   **描述**: 當無技師符合篩選條件時，回傳空清單且通知管理員。
*   **測試步驟 (Arrange-Act-Assert)**:
    1.  **Arrange**:
        - 建立 WorkOrder：`brand` = `"Dormakaba"`, `customer_address` = `"花蓮市"`。
        - 所有技師的 `capabilities` 均不包含 `"Dormakaba"` 或 `service_regions` 不包含 `"花蓮市"`。
    2.  **Act**: 呼叫 `auto_match(work_order_id)`。
    3.  **Assert**:
        - 回傳空清單 `[]`。
        - 驗證 `work_orders.status` 維持 `"created"`（未轉為 `"assigned"`）。
        - 驗證管理員已收到無可匹配技師的通知。

---

### TC-607: 完工報告 — 缺少必填照片

*   **測試案例 ID**: `TC-607`
*   **對應規格**: 規格 6-5 `complete_order`
*   **描述**: 技師提交缺少維修後照片的完工報告時，應收到驗證錯誤。
*   **測試步驟 (Arrange-Act-Assert)**:
    1.  **Arrange**:
        - 建立 WorkOrder：`status` = `"in_progress"`, 已指派技師。
    2.  **Act**: 呼叫 `complete_order(work_order_id, technician_id, report=CompletionReportDTO(summary="更換鎖芯完成", materials_used=[], before_photos=[], after_photos=[]))`。
    3.  **Assert**:
        - 預期拋出 `InvalidCompletionReport` 例外（HTTP 422），錯誤訊息包含 `"after_photos"`。
        - 驗證 `work_orders.status` 維持 `"in_progress"`（未變更）。

---

### TC-608: 發票產生 — 正常流程

*   **測試案例 ID**: `TC-608`
*   **對應規格**: 規格 8-1 `generate_invoice`
*   **描述**: 工單完工後自動產生發票草稿，驗證金額與稅額計算。
*   **測試步驟 (Arrange-Act-Assert)**:
    1.  **Arrange**:
        - 建立 WorkOrder：`status` = `"completed"`, `final_price` = 1950.00。
    2.  **Act**: 呼叫 `generate_invoice(work_order_id)`。
    3.  **Assert**:
        - 驗證 `invoices` 表新增一筆記錄，`status` = `"draft"`。
        - 驗證 `invoices.amount` = 1950.00。
        - 驗證 `invoices.tax` = 97.50（1950 * 5%）。
        - 驗證 `invoices.total` = 2047.50。
        - 驗證 `invoices.invoice_number` 符合格式 `INV-YYYYMMDD-XXXX`。
        - 驗證 `invoices.line_items` JSONB 非空。

---

### TC-609: 對帳單產生 — 雙週結算

*   **測試案例 ID**: `TC-609`
*   **對應規格**: 規格 8-4 `generate_reconciliation`
*   **描述**: 產生指定技師的雙週對帳單，驗證佣金計算。
*   **測試步驟 (Arrange-Act-Assert)**:
    1.  **Arrange**:
        - 技師 A 在 2026-03-01 至 2026-03-15 期間有 3 張已開立 Invoice，`total` 分別為 2047.50、3696.00、2520.00（合計 8263.50）。
    2.  **Act**: 呼叫 `generate_reconciliation(period_start=date(2026,3,1), period_end=date(2026,3,15), technician_id=<技師 A ID>)`。
    3.  **Assert**:
        - 驗證 `total_orders` = 3。
        - 驗證 `total_revenue` = 8263.50。
        - 驗證 `platform_fee` = 1239.53（8263.50 * 15%，四捨五入）。
        - 驗證 `technician_payout` = 7023.97（8263.50 - 1239.53）。
        - 驗證 `status` = `"pending"`。

---

### TC-610: 手動指派 — 管理員覆蓋自動匹配

*   **測試案例 ID**: `TC-610`
*   **對應規格**: 規格 6-8 `manual_assign`
*   **描述**: 管理員手動指派技師，跳過 assigned 狀態直接進入 accepted。
*   **測試步驟 (Arrange-Act-Assert)**:
    1.  **Arrange**:
        - 建立 WorkOrder：`status` = `"created"`。
        - 建立技師：`status` = `"active"`。
        - 建立管理員使用者：`role` = `"admin"`。
    2.  **Act**: 呼叫 `manual_assign(work_order_id, technician_id, admin_id, reason="客戶指定技師")`。
    3.  **Assert**:
        - 驗證 `work_orders.status` = `"accepted"`（跳過 `"assigned"`）。
        - 驗證 `work_orders.technician_id` = 指定技師 ID。
        - 驗證 `work_orders.accepted_at` 不為 NULL。
        - 驗證審計日誌記錄包含 admin_id 與指派原因。

---

### TC-611: 狀態機違規 — 非法狀態轉換

*   **測試案例 ID**: `TC-611`
*   **對應規格**: 規格 6-6 `close_order`
*   **描述**: 嘗試結案一張非 completed 狀態的工單，應收到 InvalidStatusTransition 錯誤。
*   **測試步驟 (Arrange-Act-Assert)**:
    1.  **Arrange**: 建立 WorkOrder：`status` = `"in_progress"`。
    2.  **Act**: 呼叫 `close_order(work_order_id, admin_id)`。
    3.  **Assert**:
        - 預期拋出 `InvalidStatusTransition` 例外（HTTP 422）。
        - 驗證 `work_orders.status` 維持 `"in_progress"`。

---

### TC-612: 取消工單 — 終態工單不可取消

*   **測試案例 ID**: `TC-612`
*   **對應規格**: 規格 6-7 `cancel_order`
*   **描述**: 嘗試取消一張已結案的工單，應收到 InvalidStatusTransition 錯誤。
*   **測試步驟 (Arrange-Act-Assert)**:
    1.  **Arrange**: 建立 WorkOrder：`status` = `"closed"`。
    2.  **Act**: 呼叫 `cancel_order(work_order_id, admin_id, reason="客戶要求取消")`。
    3.  **Assert**:
        - 預期拋出 `InvalidStatusTransition` 例外（HTTP 422）。
        - 驗證 `work_orders.status` 維持 `"closed"`。

---

### TC-613: 發票重複建立防護

*   **測試案例 ID**: `TC-613`
*   **對應規格**: 規格 8-1 `generate_invoice`
*   **描述**: 對同一張工單重複建立發票，應收到 DuplicateInvoice 錯誤。
*   **測試步驟 (Arrange-Act-Assert)**:
    1.  **Arrange**:
        - 建立 WorkOrder：`status` = `"completed"`, `final_price` = 2000.00。
        - 已成功呼叫一次 `generate_invoice`。
    2.  **Act**: 再次呼叫 `generate_invoice(work_order_id)`。
    3.  **Assert**:
        - 預期拋出 `DuplicateInvoice` 例外（HTTP 409）。
        - 驗證 `invoices` 表中該工單僅關聯一筆記錄。

---

### TC-614: 匯出報表 — 不支援的格式

*   **測試案例 ID**: `TC-614`
*   **對應規格**: 規格 8-6 `export_report`
*   **描述**: 以不支援的格式匯出報表時，應收到 UnsupportedFormat 錯誤。
*   **測試步驟 (Arrange-Act-Assert)**:
    1.  **Arrange**: 建立 Settlement 記錄。
    2.  **Act**: 呼叫 `export_report(settlement_id, format="pdf")`。
    3.  **Assert**:
        - 預期拋出 `UnsupportedFormat` 例外（HTTP 422）。

---

### TC-615: 非候選技師嘗試接單

*   **測試案例 ID**: `TC-615`
*   **對應規格**: 規格 6-3 `accept_order`
*   **描述**: 非該工單候選技師嘗試接單，應收到 UnauthorizedTechnician 錯誤。
*   **測試步驟 (Arrange-Act-Assert)**:
    1.  **Arrange**:
        - 建立 WorkOrder：`status` = `"assigned"`。
        - 建立技師 C，不在該工單的 DispatchMatch 記錄中。
    2.  **Act**: 呼叫 `accept_order(work_order_id, technician_C_id, 60)`。
    3.  **Assert**:
        - 預期拋出 `UnauthorizedTechnician` 例外（HTTP 403）。
        - 驗證 `work_orders.status` 維持 `"assigned"`。
        - 驗證 `work_orders.technician_id` 仍為 NULL。
