# 電子鎖派工平台 (V2.0) 架構設計圖

這份文件包含了電子鎖派工平台的架構圖，使用 Mermaid 語法編寫。您可以將下方的 Mermaid 程式碼區塊複製並貼上到 [Mermaid Live Editor](https://mermaid.live/) 中，以生成並下載視覺化的架構圖。

## 系統架構圖 (System Architecture Diagram)

以下架構圖展示了前端使用者介面、後端核心處理模組，以及底層資料庫之間的互動關係。

```mermaid
graph TB
    %% 這是使用者與他們使用的介面
    subgraph "前端介面 (Frontend Tier)"
        TECH_USER["👷‍♂️ 技師\n(在外維修)"]
        ADMIN_USER["👨‍💼 管理員\n(在總部)"]
        
        TECH_APP["技師 Web App\n(Next.js / 手機版網頁)\n👉 接收派工、回報完工、導航"]
        ADMIN_APP["管理後台\n(Next.js / 電腦版網頁)\n👉 監控派工狀態、結算帳務"]
        
        TECH_USER -->|"操作手機"| TECH_APP
        ADMIN_USER -->|"操作電腦"| ADMIN_APP
    end

    %% 這是系統的核心大腦
    subgraph "後端核心系統 (Backend Core - FastAPI)"
        API_GATEWAY["🚪 API 閘道器\n(REST API Routes)\n👉 負責檢查權限與轉發請求"]
        
        %% 派工平台的核心模組
        DISPATCH_ENGINE["⚙️ 智慧派工引擎\n(Dispatch Engine)\n👉 找出最適合的技師並派單"]
        PRICING_ENGINE["💰 報價引擎\n(Pricing Engine)\n👉 根據品牌與故障計算費用"]
        ACCOUNTING["📊 帳務模組\n(Accounting Module)\n👉 處理發票與技師結算"]
        WS_SERVER["🔔 即時推播服務\n(WebSocket Server)\n👉 有新工單時馬上通知技師"]
        
        %% API 到模組的連線
        API_GATEWAY --> DISPATCH_ENGINE
        API_GATEWAY --> PRICING_ENGINE
        API_GATEWAY --> ACCOUNTING
        
        %% 內部邏輯連線
        DISPATCH_ENGINE -->|"詢問價格"| PRICING_ENGINE
        DISPATCH_ENGINE -->|"服務完成後通知"| ACCOUNTING
        DISPATCH_ENGINE -->|"推播新工單"| WS_SERVER
    end

    %% 這是資料儲存的地方
    subgraph "資料庫層 (Data Tier)"
        DB["🗄️ 主資料庫\n(PostgreSQL)\n👉 存放工單、技師資料、帳務"]
        CACHE["⚡ 快取與佇列\n(Redis)\n👉 暫存即時狀態"]
    end

    %% 前後端連線
    TECH_APP -->|"呼叫 REST API\n(拿取資料/傳送報告)"| API_GATEWAY
    ADMIN_APP -->|"呼叫 REST API\n(看報表/管理)"| API_GATEWAY
    WS_SERVER -.->|"即時新工單通知"| TECH_APP

    %% 後端到資料庫連線
    DISPATCH_ENGINE --> DB
    PRICING_ENGINE --> DB
    ACCOUNTING --> DB
    WS_SERVER --> CACHE
```

## 架構說明

這張圖是為了幫助團隊理解系統的全貌，特別是在前後端溝通時：

1.  **前端開發重點 (藍色區塊)**:
    *   **技師 Web App**：需要適應手機螢幕，重點在於接單流程、拍照上傳，以及**必須實作 WebSocket 客戶端**以接收 `WS_SERVER` 傳來的即時工單通知。
    *   **管理後台**：需要豐富的數據表格展示，透過呼叫 `API_GATEWAY` 來獲取並呈現 `ACCOUNTING` 與 `DISPATCH_ENGINE` 的資料。
2.  **後端開發重點 (綠色區塊)**:
    *   所有來自前端的請求都會經過 `API_GATEWAY`，這裡需要處理 JWT 身分驗證。
    *   `DISPATCH_ENGINE` 是整個 V2.0 的核心，它負責建立工單，並需要與 `PRICING_ENGINE` 互動來取得維修報價。
    *   當工單狀態改變（例如技師完成工作），`DISPATCH_ENGINE` 會觸發 `ACCOUNTING` 進行後續的帳務處理。
3.  **資料庫層 (黃色區塊)**:
    *   所有結構化的業務資料（工單 `WorkOrder`、技師 `Technician`、發票 `Invoice`）都儲存在 `PostgreSQL`。
    *   `Redis` 用於處理需要低延遲的操作，例如 WebSocket 連線狀態或推播佇列。
