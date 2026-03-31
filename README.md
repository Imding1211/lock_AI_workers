# 電子鎖智能客服與派工平台 (SmartLock-SaaS)

整合 AI 智能客服與自動化派工的 SaaS 平台，將電子鎖售後服務與技師工作流程標準化與系統化。
透過 AI 診斷與三層解決機制（案例庫搜尋 → 手冊 RAG → 轉人工/派工），提升自助解決率並消除派工瓶頸。

---

## 技術棧

| 層級 | 技術 |
|------|------|
| 後端 | Python 3.11+ / FastAPI / SQLAlchemy 2.0 (Async) / Pydantic v2 |
| 資料庫 | PostgreSQL 16 + pgvector / Redis 7 |
| AI | Gemini 2.5 Pro / LangChain 0.3.x / text-embedding-004 |
| 前端 V2.0 | Next.js 15.x / Tailwind CSS / shadcn/ui / Zustand |
| 整合 | LINE Messaging API / Docker Compose |

## 環境需求

- Python 3.11+（建議使用 Conda 管理）
- Node.js 20+
- Docker & Docker Compose
- PostgreSQL 16（透過 Docker 提供）
- Redis 7（透過 Docker 提供）

## 快速開始

```bash
# 1. 複製環境變數
cp .env.example .env

# 2. 啟動基礎服務
docker-compose up -d

# 3. 後端環境
conda create -n lock-ai python=3.11
conda activate lock-ai
cd backend && pip install -r requirements.txt

# 4. 資料庫遷移
alembic upgrade head

# 5. 啟動後端
uvicorn src.smart_lock.main:app --reload

# 6. 前端環境 (V2.0)
cd frontend && npm install && npm run dev
```

## 專案文件指引

`docs/` 目錄下的關鍵文件：

- `01_development_workflow_cookbook.md` — 開發流程與工作方式指南
- `02_project_brief_and_prd.md` — 產品需求文件（唯一事實來源 SSoT）
- `03_behavior_driven_development.md` — 行為驅動開發規範
- `05_architecture_and_design_document.md` — 系統架構藍圖（C4 模型、DDD、Clean Architecture）
- `06_api_design_specification.md` — API 設計規格
- `07_module_specification_and_tests.md` — 模組規格與測試定義
- `08_project_structure_guide.md` — 專案目錄結構規範
- `09_file_dependencies.md` — 檔案依賴關係
- `10_class_relationships.md` — 類別關係圖
- `11_code_review_and_refactoring_guide.md` — 程式碼審查與重構指南
- `12_frontend_architecture_specification.md` — 前端架構規格
- `13_security_and_readiness_checklists.md` — 安全性與上線檢查清單
- `14_deployment_and_operations_guide.md` — 部署與維運指南
- `15_documentation_and_maintenance_guide.md` — 文件維護指南
- `17_frontend_information_architecture.md` — 前端資訊架構
- `WBS_電子鎖智能平台.md` — 工作分解結構與開發進度
- `adrs/` — 架構決策記錄 (ADR)

## 延伸閱讀

- [GEMINI.md](./GEMINI.md) — AI Agent 開發指引（專案上下文與規範）
- [CLAUDE.md](./CLAUDE.md) — Claude Code 開發指引
