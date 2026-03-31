# V2.0 頁面流程與 Wireframe 規格 (User Flow & Wireframe Specifications)

---

**文件版本 (Document Version):** `v1.0`
**最後更新 (Last Updated):** `2026-03-31`
**主要作者 (Lead Author):** `系統分析師 (SA)`
**審核者 (Reviewers):** `PM, UX 設計師, 前端技術負責人`
**狀態 (Status):** `草稿 (Draft)`
**目標讀者:** 前端工程師 (Next.js)

**相關文檔：**
- 專案 PRD：`docs/02_project_brief_and_prd.md`
- 前端架構規範：`docs/12_frontend_architecture_specification.md`
- 前端資訊架構：`docs/17_frontend_information_architecture.md`
- V2.0 API 規格書：`api_v2_core_spec.md`
- API 設計規範：`docs/06_api_design_specification.md`

---

## 目錄

- [第一部分：技師端 (Technician App)](#第一部分技師端-technician-app)
  - [1.1 技師端 User Flow](#11-技師端-user-flow)
  - [1.2 頁面規格](#12-頁面規格)
- [第二部分：管理後台 (Admin Panel)](#第二部分管理後台-admin-panel)
  - [2.1 管理端 User Flow](#21-管理端-user-flow)
  - [2.2 頁面規格](#22-頁面規格)
- [第三部分：共用設計規範](#第三部分共用設計規範)
  - [3.1 響應式斷點](#31-響應式斷點)
  - [3.2 狀態標籤顏色規範](#32-狀態標籤顏色規範)
  - [3.3 通用互動模式](#33-通用互動模式)
  - [3.4 表單驗證策略](#34-表單驗證策略)

---

## 第一部分：技師端 (Technician App)

> **設計原則：** Mobile-First 極簡流程，以案件池為中心的輻射架構。底部導航 3 項（案件池 | 我的工單 | 帳戶），所有觸控目標 >= 44x44px。
> **路由群組：** `(technician)/` — Mobile-First 底部導航佈局

### 1.1 技師端 User Flow

```mermaid
flowchart TD
    Start([技師開啟 App]) --> AuthCheck{已登入?}

    AuthCheck -->|否| T0[P-101: 技師登入頁<br/>/tech-login]
    AuthCheck -->|是| T1

    T0 -->|登入成功| T1[P-102: 案件池<br/>/pool]

    %% 案件池流程
    T1 -->|點擊案件卡片| T1Modal[案件詳情 Modal<br/>查看完整資訊]
    T1Modal -->|點擊「一鍵接單」| AcceptConfirm[接單確認彈窗<br/>填寫預估到達時間]
    AcceptConfirm -->|確認接單| T2[P-105: 我的工單<br/>/my-orders]
    AcceptConfirm -->|取消| T1
    T1Modal -->|關閉| T1

    %% 我的工單流程
    T2 -->|點擊工單卡片| T3[P-103: 工單詳情<br/>/my-orders/id]

    T3 -->|狀態=accepted<br/>點擊「導航」| NavMap[開啟 Google Maps<br/>導航至客戶地址]
    NavMap --> T3
    T3 -->|狀態=accepted<br/>點擊「開始服務」| StartService[狀態切換為 in_progress]
    StartService --> T3

    T3 -->|狀態=in_progress<br/>點擊「完工回報」| T4[P-104: 完工回報表單<br/>/my-orders/id/complete]

    T4 -->|填寫完成<br/>點擊「提交」| SubmitConfirm[完工確認彈窗<br/>顯示最終金額預覽]
    SubmitConfirm -->|確認提交| SubmitSuccess[提交成功<br/>狀態變更為 completed]
    SubmitConfirm -->|取消| T4
    SubmitSuccess --> T2

    %% 底部導航
    T1 <-->|底部 Tab| T2
    T1 <-->|底部 Tab| T5[P-106: 帳戶中心<br/>/account]
    T2 <-->|底部 Tab| T5

    %% 帳戶中心子頁
    T5 -->|查看明細| T6[P-107: 帳務明細<br/>歷史工單收入]
    T5 -->|登出| T0

    %% 樣式
    style T0 fill:#94a3b8,color:#fff
    style T1 fill:#8b5cf6,color:#fff
    style T2 fill:#a78bfa,color:#fff
    style T3 fill:#c4b5fd,color:#000
    style T4 fill:#22c55e,color:#fff
    style T5 fill:#e2e8f0,color:#000
    style T6 fill:#e2e8f0,color:#000
    style AcceptConfirm fill:#f59e0b,color:#fff
    style SubmitConfirm fill:#f59e0b,color:#fff
    style SubmitSuccess fill:#22c55e,color:#fff
```

**核心流程摘要：**

| 流程 | 路徑 | 預計操作時間 |
|:-----|:-----|:-------------|
| 登入 → 案件池 | `/tech-login` → `/pool` | ~10 秒 |
| 瀏覽案件 → 一鍵接單 | `/pool` → Modal → 確認 | ~30 秒 |
| 接單 → 到場 → 開始服務 | `/my-orders/{id}` → 導航 → 開始 | 依現場狀況 |
| 完工回報 → 提交 | `/my-orders/{id}/complete` → 確認 | ~5 分鐘 |
| 查看收入 | `/account` | ~1 分鐘 |

---

### 1.2 頁面規格

---

#### P-101: 技師登入頁 (/tech-login)

| 屬性 | 值 |
|:-----|:---|
| **路由** | `(technician)/tech-login/page.tsx` |
| **URL** | `/tech-login` |
| **頁面類型** | 認證頁（Mobile-First，無底部導航） |
| **導航深度** | Level 0 |
| **對應 PRD** | US-021（技師工作台入口） |

**API 端點：**

| 動作 | Method | Endpoint | Content-Type |
|:-----|:-------|:---------|:-------------|
| 技師登入 | POST | `/api/v2/technicians/login` | application/json |

**表單欄位：**

| 欄位 | 類型 | 必填 | 驗證規則 | 說明 |
|:-----|:-----|:----:|:---------|:-----|
| phone | tel | ✅ | 台灣手機格式 `09xx-xxx-xxx`，10 碼數字 | 手機號碼 |
| password | password | ✅ | 6-20 字元 | 密碼 |

**操作行為：**

| 操作 | 行為 | 失敗處理 |
|:-----|:-----|:---------|
| 點擊「登入」 | 呼叫 API → 成功導向 `/pool` | 顯示錯誤 Toast（帳號或密碼錯誤） |
| 連續 5 次失敗 | 鎖定帳號 15 分鐘 | 顯示鎖定倒數提示 |
| 登入成功 | JWT 存於 httpOnly Cookie（Secure, SameSite=Strict） | — |

**Wireframe 結構：**

```
┌─────────────────────────┐
│                         │
│    [Smart Lock Logo]    │
│     技師工作台           │
│                         │
│  ┌───────────────────┐  │
│  │ 📱 手機號碼        │  │
│  └───────────────────┘  │
│  ┌───────────────────┐  │
│  │ 🔒 密碼           │  │
│  └───────────────────┘  │
│                         │
│  ┌───────────────────┐  │
│  │      登  入        │  │
│  │   (h-12, w-full)  │  │
│  └───────────────────┘  │
│                         │
└─────────────────────────┘
```

---

#### P-102: 案件池頁面 (/pool)

| 屬性 | 值 |
|:-----|:---|
| **路由** | `(technician)/pool/page.tsx` |
| **URL** | `/pool` |
| **URL 參數** | `sort_by` (distance / reward / urgency，可選) |
| **頁面類型** | 即時更新列表頁（Mobile-First） |
| **導航深度** | Level 1（技師端首頁） |
| **對應 PRD** | US-021（案件池瀏覽）、US-022（一鍵接單）、US-027（推播通知） |

**API 端點：**

| 動作 | Method | Endpoint | 說明 |
|:-----|:-------|:---------|:-----|
| 取得案件池 | GET | `/api/v2/technician/work-orders/available?lat={lat}&lng={lng}` | 根據技師技能與區域篩選 |
| 一鍵接單 | POST | `/api/v2/technician/work-orders/{work_order_id}/accept` | Body: `{ estimated_arrival_minutes }` |

**頁面結構：**

```
┌─────────────────────────┐
│  可接案件    [排序 ▼]    │  ← sticky header
├─────────────────────────┤
│ ┌─────────────────────┐ │
│ │ 🔴 緊急  Yale YDM-4109│ │  ← urgency badge + 品牌型號
│ │ 台北市大安區忠孝東路...│ │  ← 地址（簡短）
│ │ 密碼鍵盤無反應       │ │  ← 症狀摘要
│ │ 💰 $1,500   📍 2.5km │ │  ← 預估金額 + 距離
│ │ ┌─────────────────┐ │ │
│ │ │   一鍵接單        │ │ │  ← h-12, w-full, 觸控友善
│ │ └─────────────────┘ │ │
│ └─────────────────────┘ │
│ ┌─────────────────────┐ │
│ │ 🟡 一般  Samsung ... │ │
│ │ ...                  │ │
│ └─────────────────────┘ │
│        (無限滾動)        │
├─────────────────────────┤
│  [案件池]  [我的工單]  [帳戶] │  ← 底部 Tab 導航
└─────────────────────────┘
```

**即時更新機制：**

| 機制 | 策略 | 說明 |
|:-----|:-----|:-----|
| 輪詢 | TanStack Query `refetchInterval: 15000` | 每 15 秒自動刷新案件池 |
| WebSocket | 監聽 `new_work_order` 事件 | 新工單即時插入列表頂部（帶滑入動畫） |
| 接單同步 | 監聽 `work_order_taken` 事件 | 已被接走的工單從列表移除（帶淡出動畫） |

**空狀態：**

```
┌─────────────────────────┐
│                         │
│     [空狀態插圖]         │
│                         │
│  目前沒有符合您條件的案件  │
│  系統會在有新案件時通知您  │
│                         │
└─────────────────────────┘
```

**每張案件卡片資料對應：**

| UI 欄位 | API Response 欄位 | 說明 |
|:--------|:------------------|:-----|
| 品牌+型號 | `brand` + `model` | 如 "Yale YDM-4109" |
| 地址 | `address` | 簡短顯示，完整地址在詳情中 |
| 症狀摘要 | `symptoms` | 限 2 行，溢出省略 |
| 預估金額 | `estimated_price` | 格式化為 NT$ |
| 緊急程度 | `urgency` | Badge 顏色依 3.2 規範 |
| 距離 | `distance_km` | 格式化為 "X.X km" |

---

#### P-103: 工單詳情頁 (/my-orders/[id])

| 屬性 | 值 |
|:-----|:---|
| **路由** | `(technician)/my-orders/[id]/page.tsx` |
| **URL** | `/my-orders/{id}` |
| **頁面類型** | 詳情頁 + 狀態操作（Mobile-First） |
| **導航深度** | Level 3 |
| **對應 PRD** | US-022（接單確認）、US-023（完工回報入口） |

**API 端點：**

| 動作 | Method | Endpoint | 說明 |
|:-----|:-------|:---------|:-----|
| 取得工單詳情 | GET | `/api/v2/technician/work-orders/{work_order_id}` | 含完整案件資訊 |
| 開始服務 | POST | `/api/v2/technician/work-orders/{work_order_id}/start` | 狀態 accepted → in_progress |

**頁面資訊區塊：**

| 區塊 | 欄位 | 互動方式 | 說明 |
|:-----|:-----|:---------|:-----|
| 狀態標示 | 工單狀態 Badge | 唯讀 | 依 3.2 顏色規範 |
| 案件資訊 | 品牌、型號、症狀描述、緊急程度 | 唯讀 | — |
| 客戶資訊 | 姓名、電話、地址 | 電話可撥打（`tel:` 連結）、地址可導航 | 點擊電話直接撥號 |
| 報價資訊 | 預估金額、報價明細 | 唯讀 | 依報價引擎計算結果 |
| 時間資訊 | 建立時間、預約時間、接單時間 | 唯讀 | 格式化為台灣時間 |

**狀態驅動的操作按鈕：**

| 工單狀態 | 顯示按鈕 | 點擊動作 | API 呼叫 |
|:---------|:---------|:---------|:---------|
| `assigned` | 「接單」(primary) | 彈出確認 Modal → 填寫預估到達時間 → 送出 | `POST .../accept` |
| `accepted` | 「導航」(secondary) + 「開始服務」(primary) | 導航：開啟 Google Maps；開始服務：狀態切換 | `POST .../start` |
| `in_progress` | 「完工回報」(success) | 導向 `/my-orders/{id}/complete` | — |
| `completed` | 無操作按鈕 | 唯讀，顯示完工報告摘要 | — |

**Wireframe 結構：**

```
┌─────────────────────────┐
│  ← 返回    工單詳情       │
├─────────────────────────┤
│  [已接單] 🟡              │  ← 狀態 Badge
│                          │
│  ── 案件資訊 ──          │
│  品牌：Yale               │
│  型號：YDM-4109           │
│  症狀：密碼鍵盤無反應      │
│  緊急程度：🔴 高           │
│                          │
│  ── 客戶資訊 ──          │
│  姓名：王先生              │
│  電話：📞 0912-345-678    │  ← 可撥打
│  地址：📍 台北市大安區...   │  ← 可導航
│                          │
│  ── 報價資訊 ──          │
│  預估金額：NT$ 1,500      │
│  基礎工資：NT$ 1,000      │
│  標準材料：NT$ 500        │
│                          │
├─────────────────────────┤
│  ┌──────┐ ┌───────────┐ │
│  │ 導航  │ │  開始服務   │ │  ← 雙按鈕佈局
│  └──────┘ └───────────┘ │
└─────────────────────────┘
```

---

#### P-104: 完工回報表單 (/my-orders/[id]/complete)

| 屬性 | 值 |
|:-----|:---|
| **路由** | `(technician)/my-orders/[id]/complete/page.tsx` |
| **URL** | `/my-orders/{id}/complete` |
| **頁面類型** | 表單頁（Mobile-First） |
| **導航深度** | Level 3 |
| **對應 PRD** | US-023（完工報告提交） |

**API 端點：**

| 動作 | Method | Endpoint | Content-Type |
|:-----|:-------|:---------|:-------------|
| 提交完工報告 | POST | `/api/v2/technician/work-orders/{work_order_id}/complete` | `multipart/form-data` |

**表單欄位：**

| 欄位 | 類型 | 必填 | 驗證規則 | 說明 |
|:-----|:-----|:----:|:---------|:-----|
| `summary` | textarea | ✅ | 10-1000 字元 | 施工報告（維修內容描述） |
| `before_photos` | file[] | ❌ | jpg/png/heic，單張 < 5MB | 維修前照片 |
| `after_photos` | file[] | ✅ | 至少 1 張，jpg/png/heic，單張 < 5MB | 維修後照片（必填） |
| `materials_used` | dynamic list | ❌ | — | 使用材料清單（動態新增/刪除） |
| `materials_used[].name` | text | ✅ | 非空白 | 材料名稱 |
| `materials_used[].quantity` | number | ✅ | >= 1，正整數 | 數量 |
| `materials_used[].unit_price` | number | ✅ | >= 0 | 單價（新台幣） |
| `advance_payment` | number | ❌ | >= 0 | 技師墊付金額 |
| `advance_receipt_photo` | file | ❌ | jpg/png/heic，< 5MB | 墊付發票照片 |

**照片上傳規格：**

| 項目 | 規格 |
|:-----|:-----|
| 前端壓縮 | 縮放至 1920px 寬（等比例），品質 0.8 |
| 格式轉換 | HEIC → JPEG（iOS 相容） |
| 預覽 | 縮圖預覽 + 刪除按鈕 |
| 上限 | 每類最多 10 張 |
| 進度 | 顯示上傳進度條 |

**材料清單互動：**

| 操作 | 行為 |
|:-----|:-----|
| 「+ 新增材料」 | 底部新增一列（名稱、數量、單價） |
| 「刪除」 | 移除該列，重新計算小計 |
| 底部小計 | 自動計算 `SUM(quantity * unit_price)` |

**Wireframe 結構：**

```
┌─────────────────────────┐
│  ← 返回    完工回報       │
├─────────────────────────┤
│                          │
│  ── 施工報告 ──          │
│  ┌───────────────────┐  │
│  │                   │  │
│  │  (textarea)       │  │
│  │  10-1000 字元     │  │
│  └───────────────────┘  │
│                          │
│  ── 維修前照片 ──        │
│  [📷+] [img] [img]      │  ← 點擊新增 / 縮圖預覽
│                          │
│  ── 維修後照片 * ──      │
│  [📷+] [img]             │  ← 必填，至少 1 張
│                          │
│  ── 使用材料 ──          │
│  ┌──────┬────┬──────┐   │
│  │ 名稱  │數量│ 單價  │   │
│  ├──────┼────┼──────┤   │
│  │AA電池 │ 4  │ $100 │ 🗑│
│  └──────┴────┴──────┘   │
│  [+ 新增材料]             │
│  材料小計：NT$ 400        │
│                          │
│  ── 墊付金額 ──          │
│  ┌───────────────────┐  │
│  │ NT$ 0              │  │
│  └───────────────────┘  │
│  [📷 墊付發票照片]       │
│                          │
├─────────────────────────┤
│  ┌───────────────────┐  │
│  │    提交完工報告     │  │  ← h-12, w-full, variant=success
│  └───────────────────┘  │
└─────────────────────────┘
```

**提交流程：**

```mermaid
flowchart LR
    A[點擊「提交」] --> B{表單驗證}
    B -->|通過| C[確認彈窗<br/>顯示金額預覽]
    B -->|失敗| D[標示錯誤欄位<br/>捲動至首個錯誤]
    C -->|確認| E[上傳照片 + 提交表單]
    C -->|取消| F[返回表單]
    E -->|成功| G[Toast: 完工報告已提交<br/>導向 /my-orders]
    E -->|失敗| H[Toast: 提交失敗<br/>保留表單資料]
```

---

#### P-105: 我的工單列表 (/my-orders)

| 屬性 | 值 |
|:-----|:---|
| **路由** | `(technician)/my-orders/page.tsx` |
| **URL** | `/my-orders` |
| **URL 參數** | `status` (accepted / in_progress / completed，可選) |
| **頁面類型** | 數據列表頁（Mobile-First） |
| **導航深度** | Level 2 |
| **對應 PRD** | US-021（技師工作台）、US-024（歷史案件） |

**API 端點：**

| 動作 | Method | Endpoint | 說明 |
|:-----|:-------|:---------|:-----|
| 取得我的工單 | GET | `/api/v2/technician/work-orders/mine?status={status}` | cursor-based 分頁 |

**Tab 篩選：**

| Tab | 篩選條件 | Badge 數字 |
|:----|:---------|:-----------|
| 進行中 | `status in (accepted, in_progress)` | 顯示數量 |
| 已完成 | `status in (completed, closed)` | — |
| 全部 | 不篩選 | — |

**卡片顯示欄位：**

| UI 欄位 | 資料來源 | 說明 |
|:--------|:---------|:-----|
| 品牌+型號 | `brand` + `model` | 主標題 |
| 地址 | `address` | 簡短顯示 |
| 狀態標籤 | `status` | 依 3.2 顏色規範 |
| 接單時間 | `accepted_at` | 格式化為相對時間 |

**Wireframe 結構：**

```
┌─────────────────────────┐
│  我的工單                 │
├─────────────────────────┤
│ [進行中(3)] [已完成] [全部]│  ← Tab 篩選
├─────────────────────────┤
│ ┌─────────────────────┐ │
│ │ Yale YDM-4109  [🟡已接]│ │
│ │ 台北市大安區...       │ │
│ │ 接單：2 小時前        │ │
│ └─────────────────────┘ │
│ ┌─────────────────────┐ │
│ │ Samsung SHP-...  [🟠服務中]│ │
│ │ 新北市板橋區...       │ │
│ │ 接單：5 小時前        │ │
│ └─────────────────────┘ │
│                          │
├─────────────────────────┤
│  [案件池]  [我的工單]  [帳戶] │
└─────────────────────────┘
```

**空狀態（進行中 Tab）：**
- 插圖 + 「目前沒有進行中的工單」
- 引導按鈕：「前往案件池接單」→ 導向 `/pool`

---

#### P-106: 帳戶中心 (/account)

| 屬性 | 值 |
|:-----|:---|
| **路由** | `(technician)/account/page.tsx` |
| **URL** | `/account` |
| **頁面類型** | 統計摘要頁（Mobile-First） |
| **導航深度** | Level 2 |
| **對應 PRD** | US-024（帳戶中心） |

**API 端點：**

| 動作 | Method | Endpoint | 說明 |
|:-----|:-------|:---------|:-----|
| 取得個人資訊 | GET | `/api/v2/technician/me` | 基本資料 + 統計數據 |
| 取得帳務明細 | GET | `/api/v2/technician/invoices` | 歷史收入明細 |

**頁面區塊：**

| 區塊 | 內容 | 說明 |
|:-----|:-----|:-----|
| 個人資訊 | 姓名、電話、技能標籤、服務區域 | 頂部摘要卡片 |
| 績效指標 | 評分、累計完工數 | 唯讀展示 |
| 本月收入摘要 | 本月已完成案件數、累計收入、待結算金額、已結算金額 | 4 張 KPI 卡片 |
| 歷史明細 | 按月份分組的工單收入列表 | 點擊可查看單筆明細 |

**操作：**

| 操作 | 行為 |
|:-----|:-----|
| 查看帳務明細 | 展開歷史明細區塊（按月份分組） |
| 匯出 PDF | 產生本月收入摘要 PDF |
| 登出 | 清除 JWT Cookie → 導向 `/tech-login` |

**Wireframe 結構：**

```
┌─────────────────────────┐
│  帳戶中心                 │
├─────────────────────────┤
│  ┌───────────────────┐  │
│  │ 👤 陳師傅           │  │
│  │ 📞 0912-345-678    │  │
│  │ 🏷 Yale, Samsung    │  │
│  │ ⭐ 4.8 | 累計 156 件│  │
│  └───────────────────┘  │
│                          │
│  ┌──────┐ ┌──────┐      │
│  │本月件數│ │累計收入│      │
│  │  12   │ │$18,000│     │
│  └──────┘ └──────┘      │
│  ┌──────┐ ┌──────┐      │
│  │待結算 │ │已結算 │      │
│  │$5,000│ │$13,000│     │
│  └──────┘ └──────┘      │
│                          │
│  ── 歷史明細 ──          │
│  2026 年 3 月 ──────     │
│  │ Yale YDM-4109  $1,500 │
│  │ Samsung ...    $2,000 │
│  2026 年 2 月 ──────     │
│  │ ...                   │
│                          │
│  [匯出 PDF]  [登出]      │
├─────────────────────────┤
│  [案件池]  [我的工單]  [帳戶] │
└─────────────────────────┘
```

---

#### P-107: 帳務明細（帳戶中心子區塊）

| 屬性 | 值 |
|:-----|:---|
| **呈現方式** | 帳戶中心頁面內的展開區塊（非獨立路由） |
| **API** | `GET /api/v2/technician/invoices?month={YYYY-MM}` |

**列表顯示：**

| UI 欄位 | 說明 |
|:--------|:-----|
| 月份分組標題 | "2026 年 3 月" |
| 工單品牌+型號 | 如 "Yale YDM-4109" |
| 金額 | 實際結算金額 |
| 狀態 | 待結算 / 已結算 |

**底部摘要：**

| 摘要項目 | 計算方式 |
|:---------|:---------|
| 本月總收入 | `SUM(final_price)` WHERE month = current |
| 待結算金額 | `SUM(final_price)` WHERE settlement_status = pending |

---

## 第二部分：管理後台 (Admin Panel)

> **設計原則：** 工具效率優先，側邊欄 + 頂部導航佈局，任務完成時間最小化。
> **路由群組：** `(dashboard)/` — 側邊欄 + 頂部導航佈局

### 2.1 管理端 User Flow

```mermaid
flowchart TD
    Start([管理員開啟後台]) --> AuthCheck{已登入?}

    AuthCheck -->|否| A0[P-201: 管理員登入<br/>/login]
    AuthCheck -->|是| A1

    A0 -->|登入成功| A1[P-202: 營運儀表板<br/>/dashboard]

    %% 側邊欄導航
    A1 --> A2[P-203: 工單管理 Kanban<br/>/work-orders]
    A1 --> A3[P-204: 技師管理<br/>/technicians]
    A1 --> A4[P-205: 帳務中心<br/>/accounting]
    A1 --> A5[P-206: 報價設定<br/>/settings#pricing-rules]

    %% 工單管理流程
    A2 -->|點擊工單卡片| A2Detail[工單詳情<br/>側邊抽屜 Drawer]
    A2Detail -->|手動派單| AssignModal[手動派單 Modal<br/>選擇技師]
    A2Detail -->|確認結案| CloseConfirm[結案確認彈窗]
    A2Detail -->|取消工單| CancelConfirm[取消確認彈窗]
    AssignModal -->|確認指派| A2
    CloseConfirm -->|確認| A2
    CancelConfirm -->|確認| A2
    A2Detail -->|查看技師| A3Detail[技師詳情<br/>/technicians/id]

    %% 技師管理流程
    A3 -->|點擊技師| A3Detail
    A3Detail -->|查看工單紀錄| A2

    %% 帳務流程
    A4 -->|審核對帳單| A4Review[對帳單審核<br/>批量核准/駁回]
    A4Review -->|產生結算單| A4Settle[結算單列表]
    A4Settle -->|匯出| A4Export[匯出 CSV/PDF]

    %% 報價設定
    A5 -->|新增/編輯規則| PriceModal[報價規則編輯 Modal]
    PriceModal --> A5

    %% 異常告警
    A1 -->|告警卡片: 超時未接單| A2

    %% 樣式
    style A0 fill:#94a3b8,color:#fff
    style A1 fill:#3b82f6,color:#fff
    style A2 fill:#60a5fa,color:#fff
    style A3 fill:#60a5fa,color:#fff
    style A4 fill:#60a5fa,color:#fff
    style A5 fill:#60a5fa,color:#fff
    style AssignModal fill:#f59e0b,color:#fff
    style CloseConfirm fill:#22c55e,color:#fff
    style CancelConfirm fill:#ef4444,color:#fff
```

**側邊欄導航結構：**

| 順序 | 圖示 | 名稱 | 路由 | 版本 | Badge |
|:-----|:-----|:-----|:-----|:-----|:------|
| 1 | 📊 | 儀表板 | `/dashboard` | V1.0+ | — |
| 2 | 💬 | 對話管理 | `/conversations` | V1.0 | 未處理數 |
| 3 | 📋 | 問題卡 | `/problem-cards` | V1.0 | — |
| 4 | 📚 | 知識庫 | `/knowledge-base/cases` | V1.0 | 待審核數 |
| 5 | 🔧 | 工單管理 | `/work-orders` | V2.0 | 待派工數 |
| 6 | 👷 | 技師管理 | `/technicians` | V2.0 | — |
| 7 | 💰 | 帳務中心 | `/accounting` | V2.0 | 待審核數 |
| 8 | ⚙️ | 系統設定 | `/settings` | V1.0+ | — |

---

### 2.2 頁面規格

---

#### P-201: 管理員登入頁 (/login)

| 屬性 | 值 |
|:-----|:---|
| **路由** | `(auth)/login/page.tsx` |
| **URL** | `/login` |
| **頁面類型** | 認證頁（無側邊欄佈局） |
| **導航深度** | Level 0 |

**API 端點：**

| 動作 | Method | Endpoint |
|:-----|:-------|:---------|
| 管理員登入 | POST | `/api/v1/auth/login` |

**表單欄位：**

| 欄位 | 類型 | 必填 | 驗證規則 | 說明 |
|:-----|:-----|:----:|:---------|:-----|
| email | email | ✅ | 有效 email 格式 | 電子郵件 |
| password | password | ✅ | 6-20 字元 | 密碼 |

**操作行為：**

| 操作 | 行為 |
|:-----|:-----|
| 登入成功 | JWT 存於 httpOnly Cookie → 導向 `/dashboard` |
| 登入失敗 | Toast 顯示錯誤訊息 |
| 忘記密碼 | 導向 `/forgot-password` |
| 連續 5 次失敗 | 鎖定帳號 15 分鐘 |

---

#### P-202: 營運儀表板 (/dashboard)

| 屬性 | 值 |
|:-----|:---|
| **路由** | `(dashboard)/dashboard/page.tsx` |
| **URL** | `/dashboard` |
| **頁面類型** | 儀表板頁（側邊欄佈局） |
| **導航深度** | Level 1（管理端首頁） |
| **對應 PRD** | US-034（營運儀表板） |

**API 端點：**

| 動作 | Method | Endpoint | 說明 |
|:-----|:-------|:---------|:-----|
| 儀表板統計 | GET | `/api/v1/dashboard/stats` | V1.0 統計數據 |
| 派工統計 | GET | `/api/v2/admin/dashboard/dispatch-stats` | V2.0 派工 KPIs |

**頂部 KPI 卡片（V2.0 新增）：**

| KPI 卡片 | 計算方式 | 更新頻率 | 圖示 |
|:---------|:---------|:---------|:-----|
| 今日新工單數 | `COUNT(created_at = today)` | 即時（60 秒輪詢） | 📥 |
| 待派工單數 | `COUNT(status IN ('created', 'assigned'))` | 即時（60 秒輪詢） | ⏳ |
| 進行中工單數 | `COUNT(status IN ('accepted', 'in_progress'))` | 即時（60 秒輪詢） | 🔧 |
| 今日完成率 | `completed / total * 100%` | 每小時 | ✅ |
| 平均回應時間 | `AVG(accepted_at - created_at)` | 每小時 | ⏱️ |
| 本月營收 | `SUM(final_price) WHERE status = 'closed'` | 每日 | 💰 |

**圖表區域：**

| 圖表 | 類型 | 數據 | Library |
|:-----|:-----|:-----|:--------|
| 近 7 天工單趨勢 | 折線圖 (Line) | 每日新建/完成工單數 | Recharts |
| 技師接單排行 | 柱狀圖 (Bar) | Top 10 技師本月接單數 | Recharts |
| 區域工單分布 | 圓餅圖 (Pie) | 各行政區工單佔比 | Recharts |

**異常告警列（V2.0）：**

| 告警類型 | 觸發條件 | 顯示樣式 | 點擊行為 |
|:---------|:---------|:---------|:---------|
| 超時未接單 | 工單 created > 2 小時無人接單 | 紅色告警卡片 | 導向 `/work-orders?status=created&overdue=true` |
| 技師離線 | 技師 > 4 小時無活動 | 黃色告警卡片 | 導向 `/technicians?status=inactive` |

**Wireframe 結構：**

```
┌──────┬──────────────────────────────────────┐
│      │  營運儀表板                    [管理員] │
│ 側   ├──────────────────────────────────────┤
│ 邊   │ ┌──────┐ ┌──────┐ ┌──────┐ ┌──────┐│
│ 欄   │ │今日新單│ │待派工 │ │進行中 │ │完成率 ││
│      │ │  15   │ │  8   │ │  12  │ │ 75%  ││
│ 導   │ └──────┘ └──────┘ └──────┘ └──────┘│
│ 航   │ ┌──────┐ ┌──────┐                   │
│      │ │回應時間│ │本月營收│                   │
│      │ │ 25min │ │$150K │                   │
│      │ └──────┘ └──────┘                   │
│      ├──────────────────────────────────────┤
│      │ 🔴 告警：3 筆工單超過 2 小時未接單     │
│      ├──────────────────────────────────────┤
│      │ ┌───────────────┐ ┌───────────────┐ │
│      │ │  工單趨勢       │ │  技師接單排行  │ │
│      │ │  (折線圖)       │ │  (柱狀圖)     │ │
│      │ └───────────────┘ └───────────────┘ │
│      │ ┌───────────────────────────────┐   │
│      │ │         區域工單分布 (圓餅圖)    │   │
│      │ └───────────────────────────────┘   │
└──────┴──────────────────────────────────────┘
```

---

#### P-203: 工單管理 — Kanban 看板 (/work-orders)

| 屬性 | 值 |
|:-----|:---|
| **路由** | `(dashboard)/work-orders/page.tsx` |
| **URL** | `/work-orders` |
| **URL 參數** | `status`, `technician_id`, `brand`, `urgency`, `date_from`, `date_to`, `cursor` |
| **頁面類型** | Kanban 看板（側邊欄佈局） |
| **導航深度** | Level 2 |
| **對應 PRD** | US-035（案件生命週期追蹤）、US-026（手動派單） |

**API 端點：**

| 動作 | Method | Endpoint | 說明 |
|:-----|:-------|:---------|:-----|
| 查詢工單列表 | GET | `/api/v2/admin/work-orders` | 支援 status, technician_id, limit, cursor 篩選 |
| 手動派單 | POST | `/api/v2/admin/work-orders/{work_order_id}/assign` | Body: `{ technician_id, reason }` |
| 確認結案 | POST | `/api/v2/admin/work-orders/{work_order_id}/close` | 管理員確認完工 |
| 取消工單 | POST | `/api/v2/admin/work-orders/{work_order_id}/cancel` | 附取消原因 |

**Kanban 四欄配置：**

| 欄位 | 包含狀態 | 顏色 | 說明 |
|:-----|:---------|:-----|:-----|
| 待派工 | `created`, `assigned` | 灰色/藍色 | 尚未有技師接單 |
| 進行中 | `accepted`, `in_progress` | 黃色/橙色 | 技師已接單或正在服務 |
| 待確認 | `completed` | 綠色 | 技師已完工，待管理員確認 |
| 已結案 | `closed` | 深灰 | 已確認結案 |

**每張 Kanban 卡片顯示：**

| UI 欄位 | 資料來源 | 說明 |
|:--------|:---------|:-----|
| 工單編號 | `work_order_id` | 顯示後 8 碼 |
| 品牌+型號 | `brand` + `model` | — |
| 技師姓名 | `technician_name` | 待派工欄位顯示「未指派」 |
| 建立時間 | `created_at` | 相對時間（如 "2 小時前"） |
| 緊急標籤 | `urgency` | Badge 顏色依 3.2 規範 |
| 超時標記 | 計算 `now - created_at > 2h` | 紅色邊框 |

**互動操作：**

| 操作 | 行為 | 確認機制 |
|:-----|:-----|:---------|
| 拖放卡片 | 快速變更工單狀態（限合法狀態轉移） | Modal 確認彈窗 |
| 點擊卡片 | 右側 Drawer 抽屜顯示工單完整詳情 | — |
| 篩選列 | 品牌、技師、日期範圍、緊急程度 | URL 參數同步 |
| 搜尋 | 工單編號、消費者電話、技師姓名、地址關鍵字 | — |

**工單詳情 Drawer 內的操作：**

| 按鈕 | 顯示條件 | API 呼叫 | 確認機制 |
|:-----|:---------|:---------|:---------|
| 「手動派單」 | status = `created` / `assigned` | `POST .../assign` | Modal：選擇技師 + 填寫原因 |
| 「確認結案」 | status = `completed` | `POST .../close` | Modal：確認結案 |
| 「取消工單」 | status NOT IN (`closed`, `cancelled`) | `POST .../cancel` | Modal：填寫取消原因 |
| 「查看技師」 | 已指派技師 | — | 導向 `/technicians/{id}` |
| 「查看問題卡」 | 有關聯 problem_card | — | 導向 `/problem-cards/{id}` |

**Wireframe 結構：**

```
┌──────┬──────────────────────────────────────────────────┐
│      │  工單管理                 [搜尋...] [篩選 ▼]       │
│ 側   ├────────────┬────────────┬────────────┬───────────┤
│ 邊   │  待派工 (8)  │  進行中 (12) │  待確認 (3) │ 已結案 (45)│
│ 欄   ├────────────┼────────────┼────────────┼───────────┤
│      │ ┌────────┐ │ ┌────────┐ │ ┌────────┐ │ ┌───────┐│
│      │ │🔴 #a1b2│ │ │🟡 #c3d4│ │ │🟢 #e5f6│ │ │ #g7h8 ││
│      │ │Yale    │ │ │Samsung │ │ │Gateman │ │ │Yale   ││
│      │ │未指派   │ │ │陳師傅   │ │ │林師傅   │ │ │王師傅  ││
│      │ │2hr ago │ │ │1hr ago │ │ │30m ago │ │ │昨天   ││
│      │ └────────┘ │ └────────┘ │ └────────┘ │ └───────┘│
│      │ ┌────────┐ │ ┌────────┐ │            │          │
│      │ │🟡 #i9j0│ │ │🟠 #k1l2│ │            │          │
│      │ │...     │ │ │...     │ │            │          │
│      │ └────────┘ │ └────────┘ │            │          │
│      │  (可拖放)   │  (可拖放)   │  (可拖放)   │          │
└──────┴────────────┴────────────┴────────────┴───────────┘
```

---

#### P-204: 技師管理 (/technicians)

| 屬性 | 值 |
|:-----|:---|
| **路由** | `(dashboard)/technicians/page.tsx` |
| **URL** | `/technicians` |
| **URL 參數** | `status` (active / inactive), `brand`, `cursor` |
| **頁面類型** | 數據表格頁（側邊欄佈局） |
| **導航深度** | Level 2 |
| **對應 PRD** | US-037（技師管理） |

**API 端點：**

| 動作 | Method | Endpoint | 說明 |
|:-----|:-------|:---------|:-----|
| 技師列表 | GET | `/api/v2/admin/technicians` | cursor-based 分頁 |
| 技師詳情 | GET | `/api/v2/admin/technicians/{id}` | 含歷史工單、績效 |
| 啟用/停用 | PATCH | `/api/v2/admin/technicians/{id}/status` | Body: `{ status }` |

**表格欄位：**

| 欄位 | 排序 | 篩選 | 說明 |
|:-----|:----:|:----:|:-----|
| 姓名 | ✅ | — | — |
| 電話 | — | — | — |
| 狀態 | — | ✅ | active / inactive，Badge 顯示 |
| 技能 | — | ✅ | 品牌標籤（多值） |
| 服務區域 | — | ✅ | 行政區標籤（多值） |
| 評分 | ✅ | — | 星等 + 數值 |
| 本月完工數 | ✅ | — | — |
| 操作 | — | — | 查看 / 啟用 / 停用 |

**技師詳情頁 (/technicians/[id])：**

| 區塊 | 內容 | 錨點 |
|:-----|:-----|:-----|
| 基本資料 | 姓名、電話、地址、帳戶資訊 | `#profile` |
| 技能認證 | 品牌技能列表、認證過期日管理 | `#skills` |
| 歷史工單 | 該技師的工單列表（可篩選狀態/日期） | `#history` |
| 績效統計 | 完工數、平均評分、平均回應時間、取消率 | `#performance` |

---

#### P-205: 帳務中心 (/accounting)

| 屬性 | 值 |
|:-----|:---|
| **路由** | `(dashboard)/accounting/page.tsx` |
| **URL** | `/accounting` |
| **頁面類型** | 多 Tab 管理頁（側邊欄佈局） |
| **導航深度** | Level 2 |
| **對應 PRD** | US-031（自動對帳）、US-032（結算報表）、US-033（記帳憑證） |

**API 端點：**

| 動作 | Method | Endpoint | 說明 |
|:-----|:-------|:---------|:-----|
| 對帳單列表 | GET | `/api/v2/accounting/reconciliations` | cursor-based 分頁 |
| 審核對帳單 | POST | `/api/v2/accounting/reconciliations/{id}/approve` | 核准/駁回 |
| 結算單列表 | GET | `/api/v2/accounting/settlements` | — |
| 匯出 | GET | `/api/v2/accounting/export` | 回傳 CSV/PDF |

**Tab 結構：**

| Tab | 內容 | 主要操作 |
|:----|:-----|:---------|
| 對帳單 | 月度技師對帳單列表 | 審核（核准/駁回）、查看明細 |
| 結算單 | 已審核通過的結算單 | 產生結算憑證、匯出 |
| 匯出紀錄 | 歷史匯出記錄 | 重新下載 |

**對帳單列表欄位：**

| 欄位 | 說明 |
|:-----|:-----|
| 技師姓名 | — |
| 月份 | 如 "2026-03" |
| 完成案件數 | — |
| 基礎工資總計 | NT$ |
| 墊付款總計 | NT$ |
| 應結算金額 | NT$ |
| 審核狀態 | 待審核 / 已核准 / 已駁回 |
| 操作 | 審核 / 查看明細 |

**帳務流程：**

```mermaid
flowchart LR
    A[對帳單列表] -->|審核| B{核准/駁回}
    B -->|核准| C[產生結算單]
    B -->|駁回| D[退回技師<br/>附駁回原因]
    C --> E[匯出 CSV/PDF]
    E --> F[匯出紀錄]
```

---

#### P-206: 報價設定 (/settings#pricing-rules)

| 屬性 | 值 |
|:-----|:---|
| **路由** | `(dashboard)/settings/page.tsx` 內的 `#pricing-rules` 錨點區塊 |
| **URL** | `/settings#pricing-rules` |
| **頁面類型** | 設定頁（側邊欄佈局） |
| **導航深度** | Level 2 |
| **對應 PRD** | US-028（報價表維護）、US-030（加價規則） |

**API 端點：**

| 動作 | Method | Endpoint | 說明 |
|:-----|:-------|:---------|:-----|
| 報價規則列表 | GET | `/api/v2/admin/price-rules` | — |
| 新增規則 | POST | `/api/v2/admin/price-rules` | Body: `{ brand, lock_type, difficulty, base_price }` |
| 修改規則 | PUT | `/api/v2/admin/price-rules/{id}` | — |
| 停用規則 | PATCH | `/api/v2/admin/price-rules/{id}/status` | — |

**報價規則表格欄位：**

| 欄位 | 類型 | 說明 |
|:-----|:-----|:-----|
| 品牌 | text | 如 Samsung, Yale, Gateman |
| 鎖型 | text | 如 密碼鎖、指紋鎖、電子把手 |
| 難度 | select | easy / normal / hard |
| 基礎價 | number | NT$（工資 + 標準材料） |
| 狀態 | toggle | 啟用 / 停用 |
| 操作 | — | 編輯 / 停用 |

**加價規則設定（#surcharge-rules）：**

| 欄位 | 說明 | 範例 |
|:-----|:-----|:-----|
| 規則名稱 | 自訂名稱 | "夜間加價" |
| 觸發條件 | 條件描述 | "服務時間 22:00-06:00" |
| 加價方式 | 固定金額 / 百分比 | 百分比 30% |
| 優先順序 | 數字越小越優先 | 1 |
| 狀態 | 啟用 / 停用 | 啟用 |

---

## 第三部分：共用設計規範

### 3.1 響應式斷點

| 斷點名稱 | 寬度範圍 | 主要對象 | Tailwind class |
|:---------|:---------|:---------|:---------------|
| `sm` | < 640px | 技師端（手機直式） | `sm:` |
| `md` | 640px - 1023px | 技師端（手機橫式 / 平板） | `md:` |
| `lg` | 1024px - 1279px | 管理端（小螢幕桌面） | `lg:` |
| `xl` | >= 1280px | 管理端（標準桌面） | `xl:` |

**佈局策略：**

| 應用 | 策略 | 說明 |
|:-----|:-----|:-----|
| 技師端 | Mobile-First | 以 `sm` 為基礎向上適配，底部 Tab 導航 |
| 管理端 | Desktop-First | 以 `lg` 為基礎，側邊欄可收合，1024px 以下自動收合 |

---

### 3.2 狀態標籤顏色規範

| 狀態 | 中文名稱 | 顏色 | Tailwind Badge 樣式 | 使用場景 |
|:-----|:---------|:-----|:--------------------|:---------|
| `created` | 已建立 | 灰色 | `bg-gray-100 text-gray-700 border-gray-300` (outline) | 工單剛建立，尚未派工 |
| `assigned` | 已指派 | 藍色 | `bg-blue-100 text-blue-700` (default) | 已推播至技師池 |
| `accepted` | 已接單 | 黃色 | `bg-yellow-100 text-yellow-700` (warning) | 技師已接單 |
| `in_progress` | 服務中 | 橙色 | `bg-orange-100 text-orange-700` (secondary) | 技師正在現場維修 |
| `completed` | 已完工 | 綠色 | `bg-green-100 text-green-700` (success) | 技師已提交完工報告 |
| `closed` | 已結案 | 深灰 | `bg-gray-200 text-gray-500` (outline) | 管理員確認結案 |
| `cancelled` | 已取消 | 紅色 | `bg-red-100 text-red-700` (destructive) | 工單已取消 |

**緊急程度標籤：**

| 緊急程度 | 顏色 | Badge 樣式 |
|:---------|:-----|:-----------|
| `low` | 綠色 | `bg-green-100 text-green-700` |
| `normal` | 藍色 | `bg-blue-100 text-blue-700` |
| `high` | 橙色 | `bg-orange-100 text-orange-700` |
| `urgent` | 紅色 | `bg-red-100 text-red-700` |

---

### 3.3 通用互動模式

#### 3.3.1 載入狀態

| 場景 | 模式 | 說明 |
|:-----|:-----|:-----|
| 首次載入 | Skeleton 骨架屏 | 模擬頁面佈局的灰色佔位區塊 |
| 資料刷新 | 靜默更新（不顯示全頁載入） | TanStack Query background refetch |
| 按鈕操作 | 按鈕 Loading 狀態 | 按鈕內顯示 Spinner + 禁用點擊 |
| 照片上傳 | 進度條 | 顯示上傳百分比 |

#### 3.3.2 空狀態

| 頁面 | 空狀態訊息 | 引導操作 |
|:-----|:-----------|:---------|
| 案件池 | 「目前沒有符合您條件的案件」 | 「系統會在有新案件時通知您」 |
| 我的工單（進行中） | 「目前沒有進行中的工單」 | 「前往案件池接單」按鈕 |
| 我的工單（已完成） | 「尚無已完成的工單」 | — |
| 工單管理 Kanban | 「目前沒有符合篩選條件的工單」 | 「清除篩選」按鈕 |
| 技師列表 | 「尚無技師資料」 | 「新增技師」按鈕 |

#### 3.3.3 錯誤處理

| 錯誤類型 | 處理方式 | 說明 |
|:---------|:---------|:-----|
| 網路錯誤 | Toast 通知 + 「重試」按鈕 | 自動在 3 秒後重試（最多 3 次） |
| 驗證錯誤 (400/422) | 表單欄位標紅 + 錯誤訊息 | 捲動至首個錯誤欄位 |
| 未授權 (401) | 自動導向登入頁 | 清除本地狀態 |
| 權限不足 (403) | Toast 通知 | 「您沒有權限執行此操作」 |
| 伺服器錯誤 (500) | 全頁錯誤畫面 + 「重試」按鈕 | 包含錯誤代碼供客服查詢 |

#### 3.3.4 確認操作（不可逆操作）

| 操作 | 確認機制 | 確認文字 |
|:-----|:---------|:---------|
| 一鍵接單 | Modal 確認彈窗 | 「確定要接下此案件嗎？接單後需在 30 分鐘內出發。」 |
| 提交完工報告 | Modal 確認彈窗 | 「確認提交？提交後無法修改。」+ 金額預覽 |
| 手動派單 | Modal 確認彈窗 | 「確定將此案件指派給 {技師名稱} 嗎？」 |
| 確認結案 | Modal 確認彈窗 | 「確定結案？結案後將進入帳務結算流程。」 |
| 取消工單 | Modal 確認彈窗 + 原因填寫 | 「請填寫取消原因」（textarea 必填） |
| 停用技師 | Modal 確認彈窗 | 「停用後該技師將無法接單，確定嗎？」 |

---

### 3.4 表單驗證策略

| 項目 | 技術方案 | 說明 |
|:-----|:---------|:-----|
| 表單管理 | React Hook Form | 非受控元件，效能優先 |
| Schema 驗證 | Zod | 型別安全的 Schema 驗證 |
| 驗證時機 | `onBlur` + `onSubmit` | 欄位失焦時驗證 + 提交時全表單驗證 |
| 錯誤顯示 | 欄位下方紅字 + 圖示 | 首個錯誤欄位自動捲動 |
| 伺服器端驗證 | API 回傳 422 後映射至欄位 | `setError()` 設定伺服器端錯誤 |

---

## 附錄 A：頁面與 API 端點對應總表

### 技師端

| 頁面 ID | 頁面名稱 | URL | 主要 API 端點 |
|:--------|:---------|:----|:-------------|
| P-101 | 技師登入 | `/tech-login` | `POST /api/v2/technicians/login` |
| P-102 | 案件池 | `/pool` | `GET /api/v2/technician/work-orders/available` |
| P-103 | 工單詳情 | `/my-orders/{id}` | `GET /api/v2/technician/work-orders/{id}` |
| P-104 | 完工回報 | `/my-orders/{id}/complete` | `POST /api/v2/technician/work-orders/{id}/complete` |
| P-105 | 我的工單 | `/my-orders` | `GET /api/v2/technician/work-orders/mine` |
| P-106 | 帳戶中心 | `/account` | `GET /api/v2/technician/me`, `GET /api/v2/technician/invoices` |

### 管理端

| 頁面 ID | 頁面名稱 | URL | 主要 API 端點 |
|:--------|:---------|:----|:-------------|
| P-201 | 管理員登入 | `/login` | `POST /api/v1/auth/login` |
| P-202 | 營運儀表板 | `/dashboard` | `GET /api/v1/dashboard/stats`, `GET /api/v2/admin/dashboard/dispatch-stats` |
| P-203 | 工單管理 | `/work-orders` | `GET /api/v2/admin/work-orders`, `POST .../assign`, `POST .../close` |
| P-204 | 技師管理 | `/technicians` | `GET /api/v2/admin/technicians` |
| P-205 | 帳務中心 | `/accounting` | `GET /api/v2/accounting/reconciliations` |
| P-206 | 報價設定 | `/settings#pricing-rules` | `GET/POST /api/v2/admin/price-rules` |

---

## 附錄 B：頁面路由與 Next.js 檔案對應表

```
app/
├── (auth)/
│   ├── login/page.tsx                          # P-201: 管理員登入
│   └── forgot-password/page.tsx
│
├── (dashboard)/
│   ├── dashboard/page.tsx                      # P-202: 營運儀表板
│   ├── conversations/                          # V1.0 對話管理
│   ├── problem-cards/                          # V1.0 問題卡管理
│   ├── knowledge-base/                         # V1.0 知識庫管理
│   ├── work-orders/page.tsx                    # P-203: 工單管理 Kanban
│   │   └── [id]/page.tsx                       #        工單詳情 (Drawer)
│   ├── technicians/page.tsx                    # P-204: 技師管理
│   │   └── [id]/page.tsx                       #        技師詳情
│   ├── accounting/page.tsx                     # P-205: 帳務中心
│   └── settings/page.tsx                       # P-206: 報價設定 (#pricing-rules)
│
└── (technician)/
    ├── tech-login/page.tsx                     # P-101: 技師登入
    ├── pool/page.tsx                           # P-102: 案件池
    ├── my-orders/
    │   ├── page.tsx                            # P-105: 我的工單列表
    │   └── [id]/
    │       ├── page.tsx                        # P-103: 工單詳情
    │       └── complete/page.tsx               # P-104: 完工回報表單
    └── account/page.tsx                        # P-106: 帳戶中心
```
