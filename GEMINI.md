# GEMINI.md - 電子鎖智能客服與派工平台 (SmartLock-SaaS) 指引

本文件為「電子鎖智能客服與派工平台」的專案上下文指引，旨在幫助 AI Agent 理解專案全貌、技術標準與開發流程。本專案是一個以文件驅動開發 (Documentation-Driven Development) 為核心的高規範專案。

---

## 🚀 專案概觀 (Project Overview)

**專案名稱**: Smart Lock AI Support & Service Dispatch SaaS Platform (SmartLock-SaaS)
**專案目標**: 打造一個整合 AI 智能客服與自動化派工的 SaaS 平台，將電子鎖售後服務與技師工作流程標準化與系統化。
**核心價值**: 透過 AI 診斷 (ProblemCard) 與三層解決機制，將資深技師的領域知識轉化為自進化知識庫，提升自助解決率並消除派工瓶頸。

### 核心模組
1.  **Module 1: AI 智能客服 (V1.0)** - LINE Bot 互動、AI 問診、三層解決機制 (L1: 案例庫搜尋, L2: 手冊 RAG, L3: 轉人工/派工)、SOP 自動生成。
2.  **Module 2: 技師派工與帳務平台 (V2.0)** - 技師 Web App、智慧匹配派工引擎、報價矩陣引擎、自動化帳務結算。

---

## 🛠 技術棧 (Tech Stack)

### 後端 (Backend)
- **語言**: Python 3.11+
- **框架**: FastAPI (非同步非阻塞架構)
- **伺服器**: Uvicorn / Gunicorn
- **ORM**: SQLAlchemy 2.0 (Async)
- **資料驗證**: Pydantic v2

### AI & LLM
- **模型**: Google Gemini 2.5 Pro (多模態理解、對話生成、SOP 草擬)
- **框架**: LangChain 0.3.x (Prompt 管理、RAG Pipeline)
- **向量化**: Google text-embedding-004 (768 維)

### 數據與基礎設施 (Data & Infra)
- **主資料庫**: PostgreSQL 16 + `pgvector` (關聯式與向量儲存合一)
- **快取/Session**: Redis 7
- **容器化**: Docker + Docker Compose
- **外部整合**: LINE Messaging API

### 前端 (Frontend)
- **V1.0 管理台**: FastAPI + Jinja2 + HTMX (伺服器端渲染)
- **V2.0 技師端/管理台**: Next.js 15.x (React/TypeScript)

---

## 📂 目錄導覽 (Directory Guide)

專案文件結構高度組織化，開發時應嚴格遵守 `docs/` 中的定義：

- `docs/02_project_brief_and_prd.md`: **唯一事實來源 (SSoT)**。定義商業目標、使用者故事與 UAT 標準。
- `docs/05_architecture_and_design_document.md`: 系統架構藍圖。包含 C4 模型、DDD 戰略設計與 Clean Architecture 分層。
- `docs/adrs/`: 架構決策記錄 (ADR)，包含框架選型、DB 決策等。
- `docs/08_project_structure_guide.md`: 定義 `src/` 目錄的模組化結構與職責。
- `docs/WBS_電子鎖智能平台.md`: 詳細的工作分解結構與開發進度計畫。

---

## 🏗 開發規範 (Development Conventions)

### 架構模式 (Architecture)
1.  **Modular Monolith (模組化單體)**: V1.0 採用單體部署但邏輯模組化，每個限界上下文 (Bounded Context) 為獨立 package。
2.  **Clean Architecture (分層設計)**: 嚴格遵守 `Domain -> Application -> Infrastructure` 的依賴方向。
3.  **DDD (領域驅動設計)**: 使用 `ProblemCard` 作為核心聚合根 (Aggregate Root)，透過 Domain Events 進行模組間通訊。

### 關鍵工作流 (Key Workflows)
- **AI 客服流**: LINE Webhook -> Conversation Manager -> ProblemCard Engine -> Three-Layer Resolver (L1/L2/L3) -> LINE SDK Adapter。
- **知識進化流**: 案件解決 -> SOP Generator (AI 草擬) -> Admin Review -> Knowledge Base (向量化索引)。

---

## 💻 指令參考 (Command Reference)

### 環境建置 (使用 Conda，全域偏好)
```bash
conda create -n lock-ai python=3.11
conda activate lock-ai
pip install -r requirements.txt
```

### 啟動與測試 (預期指令)
```bash
# 啟動開發伺服器
uvicorn backend.src.smart_lock.main:app --reload

# 執行 Docker Compose
docker-compose up -d

# 執行測試
pytest
```

---

## ⚠️ 注意事項 (Precautions)
- **安全第一**: 禁止在程式碼中 hardcode API Keys。所有金鑰應透過 `.env` 讀取。
- **繁體中文**: 所有程式碼註解、文件、Git Commit 訊息及 AI 生成內容，均需使用繁體中文（台灣用語）。
- **非同步陷阱**: 在 FastAPI handler 中嚴格禁止使用同步阻塞呼叫，需使用 `async/await` 或 `asyncio.to_thread`。
- **變更流程**: 需求變更必須先更新 `docs/02_project_brief_and_prd.md` 與對應架構文件，方可開始改 Code。
