-- ==============================================================================
-- 專案名稱: 電子鎖智能客服與派工平台 (SmartLock-SaaS)
-- 檔案名稱: Schema.sql
-- 描述: PostgreSQL 資料庫結構定義 (DDL)，包含 V1.0 與 V2.0 核心表
-- ==============================================================================

-- 啟用 uuid 擴展 (用於產生 UUID)
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
-- 啟用 pgvector 擴展 (用於 V1.0 知識庫向量搜尋)
CREATE EXTENSION IF NOT EXISTS vector;

-- ==========================================
-- [V1.0] 核心客服與知識庫表 (簡化版示意)
-- ==========================================

-- 用戶表 (包含消費者、管理員、技師的基本資料)
CREATE TABLE users (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    line_user_id VARCHAR(50) UNIQUE,
    display_name VARCHAR(100),
    phone VARCHAR(20),
    email VARCHAR(100),
    role VARCHAR(20) DEFAULT 'line_user', -- line_user, admin, technician
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 對話記錄表 (Conversations)
-- 說明：紀錄用戶與 AI 客服之間的對話
CREATE TABLE conversations (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES users(id),            -- 關聯用戶
    channel VARCHAR(20) DEFAULT 'line',            -- 頻道 (line, web, api)
    status VARCHAR(20) DEFAULT 'active',           -- 狀態 (active/collecting/resolving/resolved/escalated/expired)
    started_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    ended_at TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 訊息表 (Messages)
-- 說明：對話中的每一則訊息
CREATE TABLE messages (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    conversation_id UUID REFERENCES conversations(id), -- 關聯對話
    role VARCHAR(20) NOT NULL,                          -- 角色 (user/assistant/system)
    content TEXT NOT NULL,                              -- 訊息內容
    media_urls JSONB DEFAULT '[]',                      -- 附件 URL 列表
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 案例庫表 (Case Entries) — 知識庫
-- 說明：儲存歷史維修案例，供 AI 向量搜尋匹配
CREATE TABLE case_entries (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    title VARCHAR(200) NOT NULL,                -- 案例標題
    brand VARCHAR(50),                          -- 品牌
    model VARCHAR(50),                          -- 型號
    symptoms TEXT,                              -- 故障症狀描述
    solution TEXT NOT NULL,                     -- 解決方案
    sop_steps JSONB DEFAULT '[]',              -- SOP 步驟 (JSON 陣列)
    embedding vector(768),                     -- 向量嵌入 (用於語意搜尋)
    match_count INT DEFAULT 0,                 -- 被匹配次數
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 手冊表 (Manuals)
-- 說明：上傳的電子鎖安裝/維修手冊
CREATE TABLE manuals (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    title VARCHAR(200) NOT NULL,               -- 手冊標題
    brand VARCHAR(50),                         -- 品牌
    file_url TEXT,                             -- 檔案 URL
    total_chunks INT DEFAULT 0,                -- 分片總數
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 手冊分片表 (Manual Chunks)
-- 說明：手冊切分後的文字區塊，用於 RAG 向量搜尋
CREATE TABLE manual_chunks (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    manual_id UUID REFERENCES manuals(id),     -- 關聯手冊
    chunk_index INT NOT NULL,                  -- 分片序號
    content TEXT NOT NULL,                     -- 分片內容
    embedding vector(768),                     -- 向量嵌入
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 問題卡表 (AI 診斷結果)
CREATE TABLE problem_cards (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    conversation_id UUID REFERENCES conversations(id), -- 關聯到對話紀錄
    brand VARCHAR(50),    -- 品牌 (如 Yale, Samsung)
    model VARCHAR(50),    -- 型號
    location TEXT,        -- 客戶地址/區域
    symptoms TEXT,        -- 故障症狀
    urgency VARCHAR(20),  -- 緊急程度 (low, medium, high, urgent)
    door_status VARCHAR(20),            -- 門況狀態
    network_status VARCHAR(20),         -- 網路狀態
    intent VARCHAR(50),                 -- 意圖分類
    completeness_score NUMERIC(3, 2) DEFAULT 0.00, -- 完整度分數
    resolution_layer VARCHAR(5),        -- 解決層級 (L1/L2/L3)
    extracted_fields JSONB DEFAULT '{}',-- AI 提取欄位
    media_urls JSONB DEFAULT '[]',      -- 附件 URL
    status VARCHAR(20) DEFAULT 'confirmed',
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- SOP 草稿表 (SOP Drafts)
-- 說明：AI 根據維修案例產生的 SOP 草稿，待人工審核
CREATE TABLE sop_drafts (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    problem_card_id UUID REFERENCES problem_cards(id), -- 關聯問題卡
    title VARCHAR(200),                                -- 標題
    content TEXT NOT NULL,                             -- SOP 內容
    status VARCHAR(20) DEFAULT 'pending_review',       -- 狀態 (pending_review/approved/rejected/published)
    reviewed_by UUID REFERENCES users(id),             -- 審核者
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);


-- ==========================================
-- [V2.0] 派工與帳務系統核心表 (Dispatch & Accounting)
-- ==========================================

-- 1. 技師表 (Technicians)
-- 說明：延伸自 users 表，紀錄技師的專業技能與服務狀態
CREATE TABLE technicians (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID REFERENCES users(id) ON DELETE CASCADE,
    capabilities JSONB DEFAULT '[]',      -- 技能矩陣 (JSON 陣列，例如 ["Yale", "Samsung"])
    service_regions JSONB DEFAULT '[]',   -- 服務區域 (JSON 陣列，例如 ["台北市大安區", "新北市板橋區"])
    rating NUMERIC(3, 2) DEFAULT 5.00,    -- 平均評分 (1.00 ~ 5.00)
    status VARCHAR(20) DEFAULT 'active',  -- 狀態 (active, inactive, suspended)
    completed_orders INT DEFAULT 0,       -- 累計完工數量
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 2. 派工單表 (Work Orders)
-- 說明：平台的核心樞紐，連結客戶問題與技師服務
CREATE TABLE work_orders (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    problem_card_id UUID REFERENCES problem_cards(id), -- 來源：AI 產生的問題卡
    technician_id UUID REFERENCES technicians(id),     -- 承接此單的技師 (未派單時為 NULL)
    
    -- 狀態機
    status VARCHAR(30) DEFAULT 'created', -- created, assigned, accepted, in_progress, completed, closed, cancelled
    priority VARCHAR(20) DEFAULT 'normal',-- 優先級
    
    -- 客戶資訊 (從 ProblemCard 或 L3 收集來)
    customer_name VARCHAR(100),
    customer_phone VARCHAR(20),
    customer_address TEXT,
    
    -- 金額
    estimated_price NUMERIC(10, 2),       -- 系統預估報價
    final_price NUMERIC(10, 2),           -- 實際結算金額
    
    -- 完工回報 (技師填寫)
    service_report TEXT,                  -- 施工內容/原因
    photos JSONB DEFAULT '[]',            -- 維修前後照片 URL 列表
    materials_used JSONB DEFAULT '[]',    -- 使用的耗材清單
    
    -- 時間戳記
    scheduled_at TIMESTAMP WITH TIME ZONE, -- 預約時間
    accepted_at TIMESTAMP WITH TIME ZONE,  -- 技師接單時間
    started_at TIMESTAMP WITH TIME ZONE,   -- 到場開始維修時間
    completed_at TIMESTAMP WITH TIME ZONE, -- 完工時間
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 3. 計價規則表 (Price Rules)
-- 說明：定義不同品牌、鎖型與難度的基礎價格
CREATE TABLE price_rules (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    brand VARCHAR(50) NOT NULL,          -- 品牌
    lock_type VARCHAR(50) NOT NULL,      -- 鎖型 (例如：密碼鎖, 指紋推拉鎖)
    difficulty VARCHAR(20) DEFAULT 'medium', -- 難度 (easy, medium, hard)
    base_price NUMERIC(10, 2) NOT NULL,  -- 基礎連工帶料價
    labor_cost NUMERIC(10, 2),           -- 工資
    parts_cost NUMERIC(10, 2),           -- 材料費
    modifiers JSONB DEFAULT '[]',        -- 特殊加價規則 (夜間、偏遠等)
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 4. 帳務與發票表 (Invoices)
-- 說明：工單完工後產生的帳單紀錄
CREATE TABLE invoices (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    work_order_id UUID REFERENCES work_orders(id) ON DELETE CASCADE,
    invoice_number VARCHAR(50) UNIQUE NOT NULL, -- 憑證號碼
    amount NUMERIC(10, 2) NOT NULL,             -- 金額
    tax NUMERIC(10, 2) DEFAULT 0.00,            -- 稅額
    total NUMERIC(10, 2) NOT NULL,              -- 總金額 (含稅)
    status VARCHAR(20) DEFAULT 'draft',         -- 狀態 (draft, issued, paid)
    line_items JSONB NOT NULL,                  -- 費用明細 (工資、材料、加價)
    issued_at TIMESTAMP WITH TIME ZONE,         -- 開立時間
    paid_at TIMESTAMP WITH TIME ZONE,           -- 付款時間
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- ==========================================
-- 建立索引 (Indexes) 以優化查詢效能
-- ==========================================

-- 查詢某技師的工單 (技師工作台常用)
CREATE INDEX idx_work_orders_technician_id ON work_orders(technician_id);

-- 依據狀態篩選工單 (案件池、管理後台常用)
CREATE INDEX idx_work_orders_status ON work_orders(status);

-- 查詢計價規則 (報價引擎常用)
CREATE INDEX idx_price_rules_lookup ON price_rules(brand, lock_type);

-- 查詢某用戶的對話紀錄
CREATE INDEX idx_conversations_user_id ON conversations(user_id);

-- 查詢某對話的訊息列表
CREATE INDEX idx_messages_conversation_id ON messages(conversation_id);

-- 依品牌篩選案例庫
CREATE INDEX idx_case_entries_brand ON case_entries(brand);

-- 依狀態篩選 SOP 草稿
CREATE INDEX idx_sop_drafts_status ON sop_drafts(status);
