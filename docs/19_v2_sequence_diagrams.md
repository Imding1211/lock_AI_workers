# V2.0 派工系統核心業務流程圖 (Sequence Diagrams)

**文件版本：** v1.0
**建立日期：** 2026-03-31
**狀態：** 草稿 (Draft)
**關聯文件：**
- `05_architecture_and_design_document.md` — 場景 3（技師接收與完成派工單）
- `06_api_design_specification.md` — 第 8 節 V2.0 API 端點
- `03_behavior_driven_development.md` — F-202 智慧派工引擎、F-201 師傅工作台
- `Schema.sql` — work_orders, technicians, invoices, price_rules 資料表

---

## 1. 工單建立流程（ProblemCard → WorkOrder）

> 當 L3 解決機制判定需派師傅到場維修時，系統自動從 ProblemCard 建立工單，並呼叫定價引擎計算預估報價。

```mermaid
sequenceDiagram
    autonumber
    participant TLR as Three-Layer Resolver
    participant DE as DispatchService
    participant PS as PricingService
    participant WOR as WorkOrderRepository
    participant DB as PostgreSQL

    TLR->>DE: create_work_order(problem_card_id)
    Note right of TLR: L3 判定 requires_technician<br/>ProblemCard.status = escalated

    DE->>DB: SELECT * FROM problem_cards WHERE id = :id
    DB-->>DE: ProblemCard（brand, model, location, symptoms, urgency）

    DE->>DB: 提取客戶資訊（customer_name, phone, address）
    DB-->>DE: 客戶聯絡資訊

    DE->>PS: calculate_price(brand, lock_type, difficulty)
    Note right of PS: POST /api/v2/admin/pricing/calculate

    PS->>DB: SELECT * FROM price_rules WHERE brand = :brand AND lock_type = :lock_type
    DB-->>PS: PriceRule（base_price, labor_cost, parts_cost, modifiers）

    PS->>PS: 計算 base_price + surcharges（夜間、急件等）
    PS-->>DE: { base_price: 800, surcharges: [...], total: 1160 }

    DE->>WOR: create(WorkOrder)
    WOR->>DB: INSERT INTO work_orders (problem_card_id, status, estimated_price, ...)
    Note right of DB: status = 'created'<br/>estimated_price = 1160<br/>technician_id = NULL
    DB-->>WOR: work_order_id
    WOR-->>DE: WorkOrder 實體

    DE->>DE: 觸發自動匹配流程
    Note over DE: emit event: WorkOrderCreated<br/>→ 進入流程 2
    DE-->>TLR: { work_order_id, status: "created" }
```

---

## 2. 智慧匹配與搶單流程（Auto-Match + Pool Bidding）

> 系統根據品牌能力、服務區域、評分、完工數等條件自動篩選候選技師，推播至案件池由技師搶單。包含搶單競爭與逾時遞補的完整分支。

```mermaid
sequenceDiagram
    autonumber
    participant DE as DispatchService
    participant MA as MatchingAlgorithm
    participant TR as TechnicianRepository
    participant DB as PostgreSQL
    participant RD as Redis
    participant WS as WebSocket
    participant TA as TechnicianApp-A
    participant TB as TechnicianApp-B
    participant CX as 客戶端

    DE->>MA: auto_match(work_order_id)
    Note right of DE: POST /api/v2/admin/dispatch/auto-match<br/>max_candidates: 5

    MA->>TR: find_eligible_technicians(brand, region)
    TR->>DB: SELECT * FROM technicians<br/>WHERE capabilities @> :brand<br/>AND service_regions @> :region<br/>AND status = 'active'
    DB-->>TR: 符合條件的技師列表
    TR-->>MA: List<Technician>

    MA->>MA: 排序演算法計算綜合評分
    Note right of MA: score = 0.4 × 技能匹配度<br/>+ 0.3 × 距離評分<br/>+ 0.3 × 歷史評分<br/>考量 current_workload

    MA-->>DE: Top-5 候選技師（含 match_score）

    DE->>DB: UPDATE work_orders SET status = 'assigned'<br/>WHERE id = :id
    Note right of DB: status: created → assigned

    DE->>RD: SETEX work_order:{id}:candidates [TTL=15min]
    Note right of RD: 快取候選名單與搶單狀態

    loop 推播給每位候選技師
        DE->>WS: push_notification(technician_id, work_order_summary)
    end
    WS->>TA: 🔔 新工單通知（品牌、地址、預估報價）
    WS->>TB: 🔔 新工單通知（品牌、地址、預估報價）

    Note over TA, TB: 技師 A 與技師 B 同時看到工單

    TA->>DE: accept_order(work_order_id, estimated_arrival: 45min)
    Note right of TA: POST /api/v2/technician/work-orders/{id}/accept

    TB->>DE: accept_order(work_order_id, estimated_arrival: 30min)
    Note right of TB: 幾乎同時發出接單請求

    DE->>DB: BEGIN TRANSACTION
    DE->>DB: SELECT status FROM work_orders<br/>WHERE id = :id FOR UPDATE
    DB-->>DE: status = 'assigned'

    alt 技師 A 的請求先到達（搶單成功）
        DE->>DB: UPDATE work_orders SET status = 'accepted',<br/>technician_id = :tech_a_id, accepted_at = NOW()
        DB-->>DE: UPDATE 1
        DE->>DB: COMMIT
        DE-->>TA: 200 OK { status: "accepted" }

        DE->>DB: SELECT status FROM work_orders<br/>WHERE id = :id FOR UPDATE
        DB-->>DE: status = 'accepted'
        DE-->>TB: 409 Conflict { error: "work_order_state_invalid" }
        Note right of TB: 工單已被其他技師接走

        DE->>RD: DEL work_order:{id}:candidates
        DE->>WS: notify_other_candidates("工單已被接走")
        WS->>TB: 該工單已被接走

        DE->>CX: 推播通知客戶
        Note right of CX: 技師已接單<br/>預計 45 分鐘到達
    end

    opt 15 分鐘內無人接單（逾時遞補）
        RD-->>DE: TTL expired event
        DE->>MA: expand_search(work_order_id, radius: +10km)
        MA-->>DE: 新一批候選技師
        DE->>WS: 推播新一批候選技師
        Note over DE: 若仍無人接單，<br/>通知管理員手動處理<br/>status → unmatched
    end
```

---

## 3. 技師接單 → 到場 → 完工回報流程

> 技師從接單到完成服務的完整生命週期，包含到場打卡、服務執行、照片上傳、完工回報與帳務觸發。

```mermaid
sequenceDiagram
    autonumber
    participant TA as TechnicianApp
    participant GW as API Gateway
    participant DE as DispatchService
    participant WOR as WorkOrderRepository
    participant DB as PostgreSQL
    participant FS as FileStorage
    participant AS as AccountingService
    participant WS as WebSocket
    participant AP as AdminPanel

    Note over TA: 技師已接單，前往客戶地點

    TA->>GW: POST /work-orders/{id}/start
    GW->>DE: start_service(work_order_id)

    DE->>WOR: update_status(id, 'in_progress')
    WOR->>DB: UPDATE work_orders<br/>SET status = 'in_progress', started_at = NOW()<br/>WHERE id = :id AND status = 'accepted'
    DB-->>WOR: UPDATE 1
    WOR-->>DE: WorkOrder（status: in_progress）
    DE-->>GW: 200 OK
    GW-->>TA: { status: "in_progress", started_at: "..." }

    Note over TA: ⏱ 技師執行維修作業...

    TA->>GW: POST /work-orders/{id}/photos (multipart/form-data)
    GW->>FS: upload(before.jpg, after.jpg)
    FS-->>GW: photo_urls[]
    Note right of FS: 維修前/後照片<br/>存至物件儲存

    GW->>WOR: update_photos(id, photo_urls)
    WOR->>DB: UPDATE work_orders SET photos = :urls
    DB-->>WOR: UPDATE 1
    GW-->>TA: 200 OK { photo_urls: [...] }

    TA->>GW: POST /work-orders/{id}/complete
    Note right of TA: multipart/form-data<br/>summary + materials_used + photos

    GW->>DE: complete_order(work_order_id, report)

    DE->>WOR: get(work_order_id)
    WOR->>DB: SELECT * FROM work_orders WHERE id = :id
    DB-->>WOR: WorkOrder
    WOR-->>DE: WorkOrder（estimated_price, materials_used）

    DE->>DE: 計算 final_price
    Note right of DE: final_price = base_price<br/>+ 材料費 (Σ qty × unit_price)<br/>+ surcharge（夜間、急件）

    DE->>WOR: update(id, status='completed', final_price, service_report, completed_at)
    WOR->>DB: UPDATE work_orders<br/>SET status='completed', final_price=:price,<br/>service_report=:report, completed_at=NOW()
    DB-->>WOR: UPDATE 1
    WOR-->>DE: WorkOrder（status: completed）

    DE->>DB: UPDATE technicians<br/>SET completed_orders = completed_orders + 1<br/>WHERE id = :tech_id
    Note right of DB: 更新技師累計完工數

    DE-)AS: emit ServiceCompleted(work_order_id)
    Note right of AS: 非同步事件觸發帳務流程

    AS->>DB: INSERT INTO invoices<br/>(work_order_id, amount, line_items, status='draft')
    Note right of DB: 自動產生 Invoice<br/>→ 進入流程 4
    DB-->>AS: invoice_id

    DE->>WS: notify_admin("新的完工報告待確認")
    WS->>AP: 🔔 工單完工通知

    DE-->>GW: 200 OK
    GW-->>TA: { status: "completed", final_price: 1220 }
```

---

## 4. 帳務結算流程（Invoice → Reconciliation → Settlement）

> 工單完工後自動產生帳單，經定期對帳、管理員審核後進入結算流程，最終匯出供外部會計系統匯入。

```mermaid
sequenceDiagram
    autonumber
    participant AS as AccountingService
    participant IR as InvoiceRepository
    participant DB as PostgreSQL
    participant SCH as Scheduler（定時排程）
    participant RS as ReconciliationService
    participant AP as AdminPanel
    participant SS as SettlementService
    participant EX as 匯出模組

    Note over AS: 接收 ServiceCompleted 事件

    AS->>IR: create_invoice(work_order_id)
    IR->>DB: SELECT final_price, materials_used<br/>FROM work_orders WHERE id = :id
    DB-->>IR: WorkOrder 結算資料

    IR->>IR: 拆解費用明細 (line_items)
    Note right of IR: line_items 包含：<br/>1. 工資 (labor_cost)<br/>2. 材料費 (parts_cost)<br/>3. 加價項 (surcharges)

    IR->>DB: INSERT INTO invoices<br/>(invoice_number, amount, tax, total,<br/>line_items, status='draft')
    DB-->>IR: invoice_id
    IR-->>AS: Invoice（status: draft）

    AS->>IR: issue_invoice(invoice_id)
    IR->>DB: UPDATE invoices SET status='issued',<br/>issued_at = NOW()
    DB-->>IR: UPDATE 1
    IR-->>AS: Invoice（status: issued）

    Note over SCH: ⏰ 每月 1 日 / 16 日執行對帳

    SCH->>RS: generate_reconciliation(period_start, period_end)

    RS->>DB: SELECT technician_id,<br/>COUNT(*) AS total_orders,<br/>SUM(total) AS total_revenue<br/>FROM invoices<br/>WHERE status='issued'<br/>AND issued_at BETWEEN :start AND :end<br/>GROUP BY technician_id
    DB-->>RS: 各技師期間帳務彙總

    loop 每位技師產生一筆對帳單
        RS->>RS: 計算平台抽成 (platform_fee = total × 15%)
        RS->>RS: 計算技師應付款 (payout = total - platform_fee)
        RS->>DB: INSERT INTO reconciliations<br/>(technician_id, period, total_orders,<br/>total_revenue, platform_fee,<br/>technician_payout, status='pending')
        DB-->>RS: reconciliation_id
    end

    RS-->>SCH: 對帳單產生完成

    AP->>RS: GET /api/v2/admin/accounting/reconciliations
    RS->>DB: SELECT * FROM reconciliations<br/>WHERE status = 'pending'
    DB-->>RS: 待審核對帳單列表
    RS-->>AP: List<Reconciliation>

    Note over AP: 管理員逐筆審核對帳單

    alt 審核通過
        AP->>RS: POST /reconciliations/{id}/approve
        Note right of AP: { note: "已核對完畢，金額正確" }

        RS->>DB: UPDATE reconciliations<br/>SET status='approved', approved_at=NOW()
        DB-->>RS: UPDATE 1

        RS->>SS: create_settlement(reconciliation_id)
        SS->>DB: INSERT INTO settlements<br/>(reconciliation_id, technician_id,<br/>amount, status='pending')
        DB-->>SS: settlement_id
        SS-->>RS: Settlement（status: pending）
        RS-->>AP: { status: "approved", settlement_id: "..." }

    else 有爭議
        AP->>RS: POST /reconciliations/{id}/dispute
        RS->>DB: UPDATE reconciliations<br/>SET status='disputed', dispute_reason=:reason
        DB-->>RS: UPDATE 1
        Note over AP: 管理員與技師協商後重新處理
    end

    AP->>SS: GET /api/v2/admin/accounting/settlements
    SS->>DB: SELECT * FROM settlements WHERE status='pending'
    DB-->>SS: 待付款結算單列表
    SS-->>AP: List<Settlement>

    AP->>EX: export_settlements(format='csv')
    EX->>DB: 查詢結算明細
    DB-->>EX: 結算資料
    EX-->>AP: CSV/Excel 檔案下載
    Note right of EX: 供外部會計系統匯入<br/>進行銀行轉帳

    AP->>SS: mark_as_paid(settlement_id)
    SS->>DB: UPDATE settlements<br/>SET status='paid', paid_at=NOW()
    DB-->>SS: UPDATE 1
    SS-->>AP: Settlement（status: paid）
```

---

## 5. 管理員手動派單流程

> 管理員在自動匹配不適用（如客戶指定技師、偏遠地區無候選）或需覆寫自動匹配結果時，透過後台直接指派技師。

```mermaid
sequenceDiagram
    autonumber
    participant AD as AdminPanel
    participant GW as API Gateway
    participant DE as DispatchService
    participant TR as TechnicianRepository
    participant DB as PostgreSQL
    participant WS as WebSocket
    participant TA as TechnicianApp
    participant CX as 客戶端

    AD->>GW: POST /api/v2/admin/dispatch/assign
    Note right of AD: { problem_card_id, technician_id,<br/>note: "客戶指定王師傅" }

    GW->>DE: manual_assign(problem_card_id, technician_id, note)

    DE->>TR: get_technician(technician_id)
    TR->>DB: SELECT * FROM technicians WHERE id = :id
    DB-->>TR: Technician
    TR-->>DE: Technician（status, capabilities, service_regions）

    alt 技師狀態為 active
        DE->>DB: SELECT * FROM problem_cards WHERE id = :pc_id
        DB-->>DE: ProblemCard（brand, location, symptoms）

        DE->>DB: INSERT INTO work_orders<br/>(problem_card_id, technician_id,<br/>status='accepted', customer_name, customer_phone,<br/>customer_address, accepted_at=NOW())
        Note right of DB: 手動派單直接跳至 accepted<br/>跳過 created → assigned 階段
        DB-->>DE: work_order_id

        DE->>DB: INSERT INTO dispatch_logs<br/>(work_order_id, action='manual_assign',<br/>assigned_by=:admin_id, reason=:note)
        Note right of DB: 記錄指派原因與操作者<br/>供稽核追蹤

        DE->>WS: notify_technician(technician_id, work_order)
        WS->>TA: 🔔 您有新的指派工單
        Note right of TA: 包含工單詳情：<br/>ProblemCard 摘要<br/>客戶地址、預估報價

        DE-)CX: 推播通知客戶
        Note right of CX: 已為您安排技師<br/>技師姓名：王大明<br/>預計聯繫時間：30 分鐘內

        DE-->>GW: 201 Created
        GW-->>AD: { work_order_id, status: "accepted",<br/>technician_id, note }

    else 技師狀態為 inactive 或 suspended
        DE-->>GW: 422 Unprocessable Entity
        GW-->>AD: { error: "technician_unavailable",<br/>message: "該技師目前無法接單" }
        Note over AD: 管理員需選擇其他技師
    end

    opt 管理員覆寫已存在的自動匹配結果
        AD->>GW: POST /api/v2/admin/work-orders/{id}/assign
        Note right of AD: 針對已存在的 assigned 工單<br/>強制更換指派技師

        GW->>DE: reassign(work_order_id, new_technician_id, reason)

        DE->>DB: UPDATE work_orders<br/>SET technician_id = :new_tech_id,<br/>status = 'accepted'<br/>WHERE id = :id
        DB-->>DE: UPDATE 1

        DE->>WS: notify_old_technician("您的工單已被重新指派")
        DE->>WS: notify_new_technician("您有新的指派工單")
        WS->>TA: 🔔 新的指派工單通知

        DE-->>GW: 200 OK
        GW-->>AD: { work_order_id, status: "accepted" }
    end
```

---

## 附錄：工單狀態機摘要

> 以下為各流程中 WorkOrder 的狀態轉換對照，對應 `work_orders.status` 欄位。

```
┌─────────┐    自動匹配     ┌──────────┐   技師接單    ┌──────────┐
│ created │──────────────→│ assigned │────────────→│ accepted │
└─────────┘               └──────────┘              └──────────┘
     │                                                    │
     │ 手動派單（跳過 assigned）                            │ 到場開始服務
     └────────────────────────────────────────────────→   │
                                                    ┌─────┴──────┐
                                                    │ in_progress │
                                                    └─────┬──────┘
                                                          │ 完工回報
                                                    ┌─────┴──────┐
                                                    │ completed  │
                                                    └─────┬──────┘
                                                          │ 管理員結案
                                                    ┌─────┴──────┐
                                                    │  closed    │
                                                    └────────────┘

例外狀態：cancelled（任何階段皆可取消）
例外狀態：unmatched（自動匹配無結果時）
```

| 狀態轉換 | 觸發動作 | 對應流程 |
|:---|:---|:---|
| → created | L3 建立工單 | 流程 1 |
| created → assigned | 自動匹配推播候選技師 | 流程 2 |
| assigned → accepted | 技師搶單成功 | 流程 2 |
| created → accepted | 管理員手動派單（跳過 assigned） | 流程 5 |
| accepted → in_progress | 技師到場點擊「開始服務」 | 流程 3 |
| in_progress → completed | 技師提交完工報告 | 流程 3 |
| completed → closed | 管理員審核結案 | 流程 3 / 4 |
| assigned → unmatched | 逾時無人接單 | 流程 2 |
| 任何狀態 → cancelled | 客戶取消或管理員取消 | — |
