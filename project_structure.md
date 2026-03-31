# 專案目錄與架構指南 (Project Structure Guide)

> ⚠️ **注意**：本文件為精簡版概覽。完整且權威的目錄結構規範請參閱 [`docs/08_project_structure_guide.md`](docs/08_project_structure_guide.md)。

> **目的**：本指南為新進開發者提供專案目錄結構的標準與規範。無論是人工開發或 AI 輔助開發，都必須嚴格遵守此目錄結構，確保專案具備高可維護性。

---

## 1. 頂層目錄結構 (Top-Level)

專案採用 Monorepo 形式管理，前後端分離，但放在同一個 Git 儲存庫下。

```text
lock_AI_workers/
├── backend/                # FastAPI 後端服務 (Python)
├── frontend/               # Next.js 前端服務 (TypeScript)
├── docs/                   # 專案所有設計、規格與業務文件
├── .env.example            # 環境變數範本 (不包含敏感機密)
├── docker-compose.yml      # 本地開發與快速部署用的容器配置
└── README.md               # 開發者快速上手指南 (Quickstart)
```

---

## 2. 後端目錄結構 (backend/)

後端採用 **Clean Architecture (潔淨架構)**，將業務邏輯與框架細節分離。

```text
backend/
├── pyproject.toml              # 依賴套件管理 (推薦使用 Poetry 或 uv)
├── alembic/                    # 資料庫版控遷移腳本 (Migration)
└── src/
    └── smart_lock/
        ├── main.py             # FastAPI 應用程式進入點
        ├── core/               # 跨模組共用的核心基礎
        │   ├── config.py       # 環境變數載入與設定
        │   ├── security.py     # JWT 認證、密碼雜湊
        │   ├── database.py     # DB 連線池與 Session 管理
        │   └── exceptions.py   # 全域錯誤處理
        │
        ├── domain/             # [核心] 領域層：純業務實體，不依賴任何外部框架
        │   ├── problem_card.py # 問題卡實體
        │   ├── work_order.py   # 派工單實體與狀態列舉
        │   └── technician.py   # 技師實體
        │
        ├── application/        # [應用層] 業務邏輯與介面定義 (Use Cases)
        │   ├── dispatch_svc.py # 派工邏輯服務
        │   ├── pricing_svc.py  # 報價邏輯服務
        │   └── interfaces/     # 定義 Repository 的抽象類別 (ABC/Protocol)
        │
        └── infrastructure/     # [基礎設施層] 外部依賴實作 (DB, API)
            ├── routers/        # FastAPI 的 API 端點 (Controllers)
            ├── repositories/   # SQLAlchemy 資料庫操作實作
            ├── orm_models.py   # SQLAlchemy 表結構定義
            └── external/       # 外部服務串接 (LINE API, Google AI)
```

---

## 3. 前端目錄結構 (frontend/)

前端 V2.0 採用 **Next.js 15.x (App Router)**，並搭配 Tailwind CSS 與 shadcn/ui。

```text
frontend/
├── package.json
├── tailwind.config.ts
└── src/
    ├── app/                # Next.js App Router 頁面路由
    │   ├── (auth)/         # 登入相關頁面
    │   ├── (technician)/   # 技師工作台相關頁面 (如 /pool, /my-orders)
    │   ├── (dashboard)/    # 管理員後台相關頁面
    │   ├── api/            # Next.js Serverless API (BFF層)
    │   ├── layout.tsx      # 全域佈局
    │   └── globals.css     # 全域樣式
    │
    ├── components/         # 畫面元件
    │   ├── ui/             # 基礎共用元件 (shadcn/ui，如 Button, Input)
    │   ├── layout/         # 佈局元件 (Navbar, Sidebar)
    │   └── features/       # 具備業務邏輯的複合元件 (如 WorkOrderCard)
    │
    ├── lib/                # 工具與輔助函式
    │   ├── api.ts          # Axios/Fetch 封裝，處理 Token 注入
    │   ├── utils.ts        # 常用工具 (如日期格式化、Tailwind class 合併)
    │   └── schemas.ts      # Zod 表單驗證規則
    │
    ├── hooks/              # 自訂 React Hooks (如 useAuth, useWorkOrders)
    ├── store/              # 全域狀態管理 (Zustand)
    └── types/              # TypeScript 型別定義 (與後端 API 對齊)
```

---

## 4. 開發協作守則

1. **依賴方向限制 (後端)**：`infrastructure/` 可以 import `application/` 和 `domain/`，但 `domain/` 絕對不能 import 任何與資料庫 (SQLAlchemy) 或 Web 框架 (FastAPI) 相關的套件。
2. **元件職責 (前端)**：`components/ui/` 必須是純展示元件 (Dumb Components)，不應包含任何 API 呼叫；API 呼叫應放在 `app/` 頁面層或自訂的 `hooks/` 中。
3. **命名慣例**：
   - 後端 Python 檔案與變數一律使用 `snake_case`。
   - 前端 React 元件檔名一律使用 `kebab-case` (例如 `work-order-card.tsx`)。
   - 前端變數與函式使用 `camelCase`。
