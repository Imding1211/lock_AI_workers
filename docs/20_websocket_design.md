# WebSocket 即時推播機制設計

**文件版本:** v1.0
**建立日期:** 2026-03-31
**狀態:** 草稿 (Draft)
**關聯文件:**
- `dispatch_platform_architecture.md` — 系統架構圖
- `docs/06_api_design_specification.md` — API 設計規格（§8.6 Notifications）
- `docs/12_frontend_architecture_specification.md` — 前端架構規格（即時更新策略）

---

## 1. 設計目標

| 目標項目 | 指標 |
|:---------|:-----|
| 推播延遲 | 技師接收新工單通知的端到端延遲 < 1 秒 |
| 同時在線 | 支援至少 500 位技師同時連線 |
| 可靠性 | 斷線自動重連，搭配離線佇列確保不遺失通知（at-least-once delivery） |
| 技術整合 | 與現有 FastAPI + Redis 7 + Next.js 15 技術棧無縫整合 |
| 降級容錯 | WebSocket 不可用時自動降級為 HTTP Polling |

---

## 2. 架構概覽

```mermaid
flowchart LR
    subgraph "後端核心系統"
        DE["⚙️ 派工引擎<br/>Dispatch Engine"]
        AC["📊 帳務模組<br/>Accounting"]
        API["🚪 API Gateway<br/>FastAPI"]
    end

    subgraph "即時推播層"
        REDIS_PS["Redis 7<br/>Pub/Sub Channels"]
        WS_W1["WebSocket Handler<br/>Worker 1"]
        WS_W2["WebSocket Handler<br/>Worker 2"]
        WS_WN["WebSocket Handler<br/>Worker N"]
        REDIS_Q["Redis 7<br/>離線訊息佇列"]
    end

    subgraph "前端介面"
        TECH_APP["📱 技師 Web App<br/>Next.js PWA"]
        ADMIN_APP["🖥️ 管理後台<br/>Next.js"]
    end

    DE -->|"發布事件"| REDIS_PS
    AC -->|"發布事件"| REDIS_PS
    API -->|"發布事件"| REDIS_PS

    REDIS_PS -->|"訂閱"| WS_W1
    REDIS_PS -->|"訂閱"| WS_W2
    REDIS_PS -->|"訂閱"| WS_WN

    WS_W1 -->|"WebSocket"| TECH_APP
    WS_W2 -->|"WebSocket"| TECH_APP
    WS_WN -->|"WebSocket"| ADMIN_APP

    REDIS_PS -.->|"技師離線時<br/>暫存通知"| REDIS_Q
    REDIS_Q -.->|"重連後<br/>補推"| WS_W1
```

### 2.1 多 Worker 部署架構

FastAPI 透過 Uvicorn 啟動多個 Worker 進程，每個 Worker 各自維護一組 WebSocket 連線。跨 Worker 廣播透過 Redis Pub/Sub 實現：

```mermaid
sequenceDiagram
    participant DE as 派工引擎
    participant Redis as Redis Pub/Sub
    participant W1 as Worker 1
    participant W2 as Worker 2
    participant T1 as 技師 A (連在 W1)
    participant T2 as 技師 B (連在 W2)

    DE->>Redis: PUBLISH ws:pool:taipei_daan (新工單)
    Redis-->>W1: 收到訊息
    Redis-->>W2: 收到訊息
    W1->>T1: WebSocket push (new_work_order)
    W2->>T2: WebSocket push (new_work_order)
```

---

## 3. WebSocket 端點

### 3.1 連線端點

| 項目 | 說明 |
|:-----|:-----|
| **URL** | `wss://api.smartlock.com/ws/v2/technician` |
| **認證方式** | 連線時透過 query parameter 傳遞 JWT Token |
| **完整 URL** | `wss://api.smartlock.com/ws/v2/technician?token={jwt_token}` |
| **Protocol** | RFC 6455 WebSocket |

**連線流程：**

```mermaid
sequenceDiagram
    participant Client as 技師 App
    participant WS as WebSocket Server
    participant Auth as JWT 驗證

    Client->>WS: GET /ws/v2/technician?token=xxx<br/>Upgrade: websocket
    WS->>Auth: 驗證 JWT Token
    alt Token 有效
        Auth-->>WS: technician_id, regions, capabilities
        WS-->>Client: 101 Switching Protocols
        WS->>WS: 註冊連線到連線池<br/>訂閱相關 Redis Channels
        WS->>Client: {"event": "connected", "data": {"technician_id": "tech_xxx"}}
    else Token 無效或過期
        Auth-->>WS: 驗證失敗
        WS-->>Client: 4001 Close Frame (Unauthorized)
    end
```

**WebSocket Close Code 定義：**

| Close Code | 含義 | 說明 |
|:-----------|:-----|:-----|
| 4001 | Unauthorized | JWT Token 無效或過期 |
| 4002 | Token Expired | Token 於連線期間過期，需重新取得 Token 後重連 |
| 4003 | Duplicate Connection | 同一技師已有活躍連線（不允許重複連線） |
| 4008 | Policy Violation | 違反使用政策（如傳送無效訊息格式） |
| 4009 | Heartbeat Timeout | 心跳逾時，Server 主動關閉 |

### 3.2 管理員端點

| 項目 | 說明 |
|:-----|:-----|
| **URL** | `wss://api.smartlock.com/ws/v2/admin` |
| **認證方式** | 同技師端，query parameter 傳遞 JWT Token |
| **用途** | 接收工單狀態變更、系統通知等即時事件 |

### 3.3 心跳機制

```
┌──────────────────────────────────────────────────────┐
│  Client                         Server               │
│    │                              │                   │
│    │──── ping frame ────────────►│                   │
│    │◄─── pong frame ─────────────│ (每 30 秒一次)    │
│    │                              │                   │
│    │──── ping frame ────────────►│                   │
│    │◄─── pong frame ─────────────│                   │
│    │                              │                   │
│    │  (連續 3 次未收到 ping)       │                   │
│    │              ╳               │                   │
│    │◄─── 4009 Close Frame ───────│ (Server 主動關閉)  │
└──────────────────────────────────────────────────────┘
```

- Client 每 **30 秒** 發送一次 WebSocket ping frame
- Server 回應 pong frame
- Server 若連續 **3 次（90 秒）** 未收到 Client 的 ping，主動關閉連線（Close Code: 4009）
- Client 檢測到斷線後，使用 **Exponential Backoff** 策略重連：
  - 重連間隔：1s → 2s → 4s → 8s → 16s → 30s（上限）
  - 加入 ±20% 的隨機抖動（jitter），避免同時大量重連造成 Server 壓力

---

## 4. 事件類型定義

### 4.1 Server → Client 事件

所有 Server 推播事件遵循統一封包格式：

```json
{
  "event": "string (事件類型)",
  "data": {},
  "message_id": "string (UUID，用於 ack 確認)",
  "timestamp": "string (ISO 8601)"
}
```

#### 4.1.1 `new_work_order` — 新工單通知

案件池有新工單時，推播給符合區域與能力條件的所有在線技師。

```json
{
  "event": "new_work_order",
  "data": {
    "work_order_id": "wo_01HQXS9G0H1I2J3K4L",
    "problem_card_id": "pc_01HQXR7E8F9G0H1I2J",
    "brand": "Yale",
    "model": "YDM-4109",
    "address": "台北市大安區忠孝東路四段 120 號",
    "district": "taipei_daan",
    "symptoms": "密碼鍵盤無反應",
    "price": {
      "base_price": 1200,
      "surcharges": [
        { "name": "夜間加成", "amount": 300 }
      ],
      "total": 1500
    },
    "urgency": "high",
    "distance_km": 2.5,
    "expires_at": "2026-03-31T10:15:00+08:00"
  },
  "message_id": "550e8400-e29b-41d4-a716-446655440001",
  "timestamp": "2026-03-31T10:00:00+08:00"
}
```

#### 4.1.2 `order_taken` — 工單已被其他技師接走

當某技師成功接下工單後，通知其他仍在瀏覽該工單的技師。

```json
{
  "event": "order_taken",
  "data": {
    "work_order_id": "wo_01HQXS9G0H1I2J3K4L"
  },
  "message_id": "550e8400-e29b-41d4-a716-446655440002",
  "timestamp": "2026-03-31T10:02:30+08:00"
}
```

#### 4.1.3 `order_assigned` — 管理員直接指派工單

管理員透過後台將工單指定給特定技師。

```json
{
  "event": "order_assigned",
  "data": {
    "work_order_id": "wo_01HQXS9G0H1I2J3K4L",
    "problem_card_id": "pc_01HQXR7E8F9G0H1I2J",
    "brand": "Samsung",
    "model": "SHP-DP609",
    "address": "台北市信義區松仁路 100 號 12 樓",
    "district": "taipei_xinyi",
    "symptoms": "指紋辨識失靈",
    "price": {
      "base_price": 1800,
      "surcharges": [],
      "total": 1800
    },
    "scheduled_at": "2026-03-31T14:00:00+08:00",
    "reason": "VIP 客戶指定"
  },
  "message_id": "550e8400-e29b-41d4-a716-446655440003",
  "timestamp": "2026-03-31T10:05:00+08:00"
}
```

#### 4.1.4 `order_cancelled` — 工單取消通知

已接取的工單被客戶或管理員取消。

```json
{
  "event": "order_cancelled",
  "data": {
    "work_order_id": "wo_01HQXS9G0H1I2J3K4L",
    "reason": "客戶自行解決",
    "cancelled_by": "customer"
  },
  "message_id": "550e8400-e29b-41d4-a716-446655440004",
  "timestamp": "2026-03-31T10:10:00+08:00"
}
```

#### 4.1.5 `order_status_changed` — 工單狀態變更通知

推播給管理員端，用於即時更新工單看板。

```json
{
  "event": "order_status_changed",
  "data": {
    "work_order_id": "wo_01HQXS9G0H1I2J3K4L",
    "previous_status": "accepted",
    "new_status": "in_progress",
    "technician_id": "tech_01HQXR8F9G0H1I2J3K",
    "technician_name": "王大明",
    "updated_at": "2026-03-31T14:05:00+08:00"
  },
  "message_id": "550e8400-e29b-41d4-a716-446655440005",
  "timestamp": "2026-03-31T14:05:00+08:00"
}
```

> **狀態流轉對照：** `created → assigned → accepted → in_progress → completed → closed`（任何階段均可 → `cancelled`）

#### 4.1.6 `system_notification` — 系統通知

排班提醒、帳務結算完成、系統維護公告等。

```json
{
  "event": "system_notification",
  "data": {
    "notification_type": "payment_received",
    "title": "帳務結算完成",
    "body": "您 2026 年 3 月份的維修結算款項 NT$45,600 已匯入指定帳戶。",
    "action_url": "/my-orders?tab=settlement&month=2026-03",
    "priority": "normal"
  },
  "message_id": "550e8400-e29b-41d4-a716-446655440006",
  "timestamp": "2026-03-31T09:00:00+08:00"
}
```

`notification_type` 可選值（對齊 API 規格 §8.6）：
- `new_work_order` — 新工單提醒
- `order_assigned` — 工單指派
- `order_cancelled` — 工單取消
- `payment_received` — 款項入帳
- `system_announcement` — 系統公告

`priority` 可選值：`high`（需震動/音效提醒）、`normal`（靜默通知）

### 4.2 Client → Server 事件

#### 4.2.1 `subscribe_pool` — 訂閱案件池

技師上線並進入案件池頁面時發送，Server 根據技師的 `regions` 與 `capabilities` 訂閱對應的 Redis Channel。

```json
{
  "event": "subscribe_pool",
  "data": {
    "regions": ["taipei_daan", "taipei_xinyi", "taipei_songshan"]
  }
}
```

#### 4.2.2 `unsubscribe_pool` — 取消訂閱案件池

技師離開案件池頁面、設定為忙碌狀態、或主動下線時發送。

```json
{
  "event": "unsubscribe_pool",
  "data": {}
}
```

#### 4.2.3 `ack` — 確認收到通知

Client 收到推播後回傳確認，用於實現 at-least-once delivery。Server 收到 `ack` 後從待確認佇列移除該訊息。

```json
{
  "event": "ack",
  "data": {
    "message_id": "550e8400-e29b-41d4-a716-446655440001"
  }
}
```

> **未確認訊息重發機制：** 若 Server 在 **10 秒** 內未收到 `ack`，將重發該訊息，最多重試 **3 次**。仍未確認則寫入離線佇列。

---

## 5. Redis Pub/Sub Channel 設計

### 5.1 Channel 命名規則

| Channel 模式 | 用途 | 範例 |
|:-------------|:-----|:-----|
| `ws:technician:{technician_id}` | 點對點推播 | `ws:technician:tech_01HQXR8F9G0H1I2J3K` |
| `ws:pool:{region}` | 區域案件池廣播 | `ws:pool:taipei_daan` |
| `ws:admin:broadcast` | 管理員全體廣播 | `ws:admin:broadcast` |
| `ws:broadcast` | 系統全體廣播 | `ws:broadcast` |

### 5.2 Channel 訂閱策略

```mermaid
flowchart TD
    TECH_CONN["技師連線建立"] --> SUB_PERSONAL["訂閱個人 Channel<br/>ws:technician:{id}"]
    TECH_CONN --> SUB_BROADCAST["訂閱全體廣播<br/>ws:broadcast"]

    SUBSCRIBE_POOL["收到 subscribe_pool"] --> SUB_REGIONS["根據 regions 訂閱<br/>ws:pool:taipei_daan<br/>ws:pool:taipei_xinyi<br/>..."]

    UNSUBSCRIBE_POOL["收到 unsubscribe_pool"] --> UNSUB_REGIONS["取消訂閱所有<br/>ws:pool:* channels"]

    ADMIN_CONN["管理員連線建立"] --> SUB_ADMIN["訂閱管理員 Channel<br/>ws:admin:broadcast"]
    ADMIN_CONN --> SUB_BROADCAST_ADMIN["訂閱全體廣播<br/>ws:broadcast"]
```

### 5.3 訊息發布範例

```python
# 派工引擎發布新工單到區域 channel
import redis.asyncio as redis

async def publish_new_work_order(
    redis_client: redis.Redis,
    work_order: dict,
    target_regions: list[str]
) -> None:
    """將新工單推播到指定區域的案件池 channel"""
    payload = json.dumps({
        "event": "new_work_order",
        "data": work_order,
        "message_id": str(uuid.uuid4()),
        "timestamp": datetime.now(timezone.utc).isoformat()
    })
    for region in target_regions:
        await redis_client.publish(f"ws:pool:{region}", payload)


# 指派工單到特定技師
async def publish_order_assigned(
    redis_client: redis.Redis,
    technician_id: str,
    assignment_data: dict
) -> None:
    """將指派工單通知推播到特定技師的個人 channel"""
    payload = json.dumps({
        "event": "order_assigned",
        "data": assignment_data,
        "message_id": str(uuid.uuid4()),
        "timestamp": datetime.now(timezone.utc).isoformat()
    })
    await redis_client.publish(f"ws:technician:{technician_id}", payload)
```

---

## 6. 連線管理

### 6.1 連線狀態追蹤

使用 Redis Hash 追蹤所有在線技師的連線狀態：

```
Redis Key: ws:connections
Type: Hash
Fields:
  tech_01HQXR8F9G0H1I2J3K → {"worker_id": "worker-1", "connected_at": "2026-03-31T08:00:00Z", "subscribed_regions": ["taipei_daan"]}
  tech_02ABCD1234EFGH5678 → {"worker_id": "worker-2", "connected_at": "2026-03-31T08:15:00Z", "subscribed_regions": ["taipei_xinyi"]}
```

**用途：**
- 查詢技師是否在線（決定推播或暫存）
- 管理員儀表板顯示在線技師數量
- 避免重複連線（同一技師只允許一個活躍連線）

### 6.2 離線訊息佇列

當技師離線時，推播訊息暫存至 Redis List，待技師重連後補推：

```
Redis Key: ws:offline:{technician_id}
Type: List (RPUSH / LPOP)
TTL: 86400 秒 (24 小時)
```

**流程：**

```mermaid
sequenceDiagram
    participant DE as 派工引擎
    participant WS as WebSocket Handler
    participant Redis as Redis
    participant Client as 技師 App

    DE->>Redis: PUBLISH ws:technician:tech_xxx (order_assigned)
    WS->>Redis: HGET ws:connections tech_xxx

    alt 技師在線
        Redis-->>WS: 連線資訊
        WS->>Client: WebSocket push
    else 技師離線
        Redis-->>WS: (nil)
        WS->>Redis: RPUSH ws:offline:tech_xxx {payload}
        WS->>Redis: EXPIRE ws:offline:tech_xxx 86400
    end

    Note over Client: 技師重新上線
    Client->>WS: WebSocket 連線建立
    WS->>Redis: LRANGE ws:offline:tech_xxx 0 -1
    Redis-->>WS: [msg1, msg2, ...]
    WS->>Client: 依序推播暫存訊息
    WS->>Redis: DEL ws:offline:tech_xxx
```

### 6.3 多 Worker 部署注意事項

| 項目 | 設計 |
|:-----|:-----|
| Worker 啟動 | 每個 Uvicorn Worker 啟動時建立獨立的 Redis Pub/Sub 訂閱連線 |
| 連線池 | 每個 Worker 維護自己的 `dict[str, WebSocket]` 本地連線池 |
| 跨 Worker 廣播 | 所有 Worker 都訂閱相同的 Redis Channel，收到訊息後檢查本地連線池是否有目標連線 |
| Worker 關閉 | 優雅關閉（graceful shutdown）時，通知所有連線中的 Client 並清理 Redis 連線記錄 |

---

## 7. 降級策略

當 WebSocket 連線無法建立或持續斷線時，自動降級為 HTTP Polling。

### 7.1 降級觸發條件

- WebSocket 連線連續 **5 次** 重連失敗（已達 Backoff 上限 30 秒）
- 瀏覽器不支援 WebSocket（極少數情況）

### 7.2 Polling 端點

```
GET /api/v2/technician/notifications/poll
```

**Request Headers:**
```
Authorization: Bearer {jwt_token}
```

**Query Parameters:**

| 參數 | 類型 | 必填 | 說明 |
|:-----|:-----|:-----|:-----|
| `since` | ISO 8601 | 否 | 只回傳此時間之後的通知，預設為最近 5 分鐘 |

**Response (200 OK):**

```json
{
  "notifications": [
    {
      "event": "new_work_order",
      "data": { "..." : "..." },
      "message_id": "550e8400-...",
      "timestamp": "2026-03-31T10:00:00+08:00"
    }
  ],
  "has_more": false,
  "poll_interval_seconds": 15
}
```

### 7.3 降級與恢復流程

```mermaid
stateDiagram-v2
    [*] --> WebSocket連線中: 初始化
    WebSocket連線中 --> 已連線: 連線成功
    WebSocket連線中 --> 重連中: 連線失敗

    已連線 --> 重連中: 斷線偵測
    重連中 --> 已連線: 重連成功
    重連中 --> HTTP_Polling: 連續5次重連失敗

    HTTP_Polling --> WebSocket連線中: 每60秒嘗試升級回WebSocket
    HTTP_Polling --> HTTP_Polling: 每15秒輪詢
```

---

## 8. 前端整合指南

### 8.1 React Hook 介面定義

對齊前端架構規格（`docs/12_frontend_architecture_specification.md`）中定義的 `use-websocket.ts`：

```typescript
// src/app/_shared/hooks/use-websocket.ts

type ConnectionStatus = 'connecting' | 'connected' | 'disconnected' | 'reconnecting' | 'polling';

interface WebSocketMessage<T = unknown> {
  event: string;
  data: T;
  message_id: string;
  timestamp: string;
}

interface UseWebSocketOptions {
  /** 是否自動連線，預設 true */
  autoConnect?: boolean;
  /** 連線成功後自動訂閱的區域 */
  subscribeRegions?: string[];
  /** 收到事件的回呼函式 */
  onMessage?: (message: WebSocketMessage) => void;
  /** 連線狀態變更的回呼函式 */
  onStatusChange?: (status: ConnectionStatus) => void;
}

interface UseWebSocketReturn {
  /** 目前連線狀態 */
  status: ConnectionStatus;
  /** 手動發送訊息 */
  send: (event: string, data: Record<string, unknown>) => void;
  /** 手動連線 */
  connect: () => void;
  /** 手動斷線 */
  disconnect: () => void;
  /** 訂閱案件池 */
  subscribePool: (regions: string[]) => void;
  /** 取消訂閱案件池 */
  unsubscribePool: () => void;
  /** 最後一則訊息 */
  lastMessage: WebSocketMessage | null;
}

function useWebSocket(options?: UseWebSocketOptions): UseWebSocketReturn;
```

### 8.2 使用範例

#### 技師案件池頁面

```typescript
// src/app/(technician)/pool/page.tsx
'use client';

import { useWebSocket } from '@/shared/hooks/use-websocket';
import { useQueryClient } from '@tanstack/react-query';
import { useEffect } from 'react';

export default function PoolPage() {
  const queryClient = useQueryClient();

  const { status, subscribePool, unsubscribePool } = useWebSocket({
    autoConnect: true,
    subscribeRegions: ['taipei_daan', 'taipei_xinyi'],
    onMessage: (message) => {
      switch (message.event) {
        case 'new_work_order':
          // 有新工單，刷新案件池列表
          queryClient.invalidateQueries({ queryKey: ['work-orders'] });
          showNotification('新工單', message.data.symptoms);
          break;
        case 'order_taken':
          // 工單被接走，從列表移除
          queryClient.setQueryData(['work-orders'], (old: WorkOrder[]) =>
            old.filter((wo) => wo.id !== message.data.work_order_id)
          );
          break;
      }
    },
    onStatusChange: (newStatus) => {
      if (newStatus === 'polling') {
        console.warn('WebSocket 不可用，已降級為 HTTP Polling');
      }
    },
  });

  useEffect(() => {
    return () => {
      unsubscribePool();
    };
  }, [unsubscribePool]);

  return (
    <div>
      <ConnectionStatusBadge status={status} />
      {/* 案件池列表... */}
    </div>
  );
}
```

#### 連線狀態指示器

```typescript
// src/app/_shared/components/ConnectionStatusBadge.tsx
'use client';

interface Props {
  status: ConnectionStatus;
}

const STATUS_CONFIG: Record<ConnectionStatus, { label: string; color: string }> = {
  connecting:    { label: '連線中...',     color: 'bg-yellow-500' },
  connected:     { label: '即時連線',      color: 'bg-green-500' },
  disconnected:  { label: '已斷線',        color: 'bg-red-500' },
  reconnecting:  { label: '重新連線中...', color: 'bg-yellow-500' },
  polling:       { label: '輪詢模式',      color: 'bg-orange-500' },
};

export function ConnectionStatusBadge({ status }: Props) {
  const config = STATUS_CONFIG[status];
  return (
    <span className="inline-flex items-center gap-1.5 text-xs">
      <span className={`h-2 w-2 rounded-full ${config.color}`} />
      {config.label}
    </span>
  );
}
```

### 8.3 與 TanStack Query 的整合策略

| 場景 | 策略 | 說明 |
|:-----|:-----|:-----|
| 新工單到達 | `invalidateQueries` | WebSocket 事件觸發 TanStack Query 重新取得列表資料 |
| 工單被接走 | `setQueryData` (Optimistic) | 直接從本地快取移除，無需重新請求 |
| 降級 Polling | `refetchInterval: 15000` | 切換到 Polling 模式時啟用 TanStack Query 自動輪詢 |
| 連線恢復 | `invalidateQueries` | WebSocket 重連成功後，強制刷新所有相關查詢 |

---

## 9. 監控指標

### 9.1 關鍵指標定義

| 指標名稱 | 類型 | 說明 | 警戒閾值 |
|:---------|:-----|:-----|:---------|
| `ws_active_connections` | Gauge | 目前活躍 WebSocket 連線數 | > 450 (接近 500 上限時告警) |
| `ws_message_latency_seconds` | Histogram | 訊息從發布到 Client 收到 ack 的延遲 | p95 > 2s |
| `ws_disconnect_rate` | Counter | 每分鐘非正常斷線次數 | > 50/min |
| `ws_reconnect_count` | Counter | 每分鐘重連次數 | > 100/min |
| `ws_fallback_polling_ratio` | Gauge | 降級到 HTTP Polling 的技師比例 | > 10% |
| `ws_offline_queue_size` | Gauge | 離線訊息佇列中的待推播訊息數 | > 1000 |
| `ws_ack_timeout_count` | Counter | ack 逾時（需重發）的訊息數 | > 20/min |

### 9.2 日誌格式

所有 WebSocket 相關日誌使用結構化 JSON 格式：

```json
{
  "logger": "ws_handler",
  "level": "INFO",
  "event": "connection_established",
  "technician_id": "tech_01HQXR8F9G0H1I2J3K",
  "worker_id": "worker-1",
  "remote_addr": "203.0.113.42",
  "timestamp": "2026-03-31T08:00:00Z"
}
```

### 9.3 健康檢查端點

```
GET /api/v2/health/websocket
```

**Response:**

```json
{
  "status": "healthy",
  "active_connections": 320,
  "workers": 4,
  "redis_pubsub": "connected",
  "offline_queue_size": 12,
  "uptime_seconds": 86400
}
```

---

## 10. 安全考量

| 項目 | 措施 |
|:-----|:-----|
| **認證** | JWT Token 於連線建立時驗證，Token 過期時 Server 發送 4002 Close Frame 要求重新認證 |
| **授權** | 技師只能訂閱自己 `regions` 範圍內的案件池 Channel，Server 端驗證 |
| **頻率限制** | Client → Server 訊息限制每秒 10 則，超過則回傳錯誤並記錄 |
| **訊息大小** | 單則訊息上限 64 KB |
| **傳輸加密** | 強制使用 WSS（TLS 1.2+） |
| **輸入驗證** | 所有 Client 傳入的事件均透過 Pydantic v2 Schema 驗證 |

---

## 附錄 A：FastAPI WebSocket Handler 骨架

```python
# src/smart_lock/infrastructure/websocket/handler.py

from fastapi import WebSocket, WebSocketDisconnect, Query
from redis.asyncio import Redis
import json
import asyncio

class ConnectionManager:
    """管理所有 WebSocket 連線"""

    def __init__(self, redis: Redis):
        self.redis = redis
        self.active_connections: dict[str, WebSocket] = {}

    async def connect(self, websocket: WebSocket, technician_id: str) -> None:
        await websocket.accept()
        self.active_connections[technician_id] = websocket
        await self.redis.hset(
            "ws:connections",
            technician_id,
            json.dumps({"worker_id": WORKER_ID, "connected_at": now_iso()})
        )
        # 推播離線期間暫存的訊息
        await self._flush_offline_queue(websocket, technician_id)

    async def disconnect(self, technician_id: str) -> None:
        self.active_connections.pop(technician_id, None)
        await self.redis.hdel("ws:connections", technician_id)

    async def _flush_offline_queue(
        self, websocket: WebSocket, technician_id: str
    ) -> None:
        key = f"ws:offline:{technician_id}"
        messages = await self.redis.lrange(key, 0, -1)
        for msg in messages:
            await websocket.send_text(msg)
        await self.redis.delete(key)

    async def start_redis_listener(self) -> None:
        """啟動 Redis Pub/Sub 監聽，轉發訊息到對應的 WebSocket"""
        pubsub = self.redis.pubsub()
        await pubsub.psubscribe("ws:*")
        async for message in pubsub.listen():
            if message["type"] == "pmessage":
                await self._route_message(
                    message["channel"].decode(),
                    message["data"].decode()
                )

    async def _route_message(self, channel: str, payload: str) -> None:
        if channel.startswith("ws:technician:"):
            tech_id = channel.split(":")[-1]
            ws = self.active_connections.get(tech_id)
            if ws:
                await ws.send_text(payload)
            else:
                # 技師不在此 Worker，忽略（其他 Worker 會處理）
                pass
        elif channel.startswith("ws:pool:"):
            # 廣播給所有訂閱此區域的技師
            for tech_id, ws in self.active_connections.items():
                # TODO: 檢查技師是否訂閱此區域
                await ws.send_text(payload)
        elif channel == "ws:broadcast":
            for ws in self.active_connections.values():
                await ws.send_text(payload)
```

---

## 附錄 B：相關端點彙整

| 端點 | 方法 | 用途 | 對應文件 |
|:-----|:-----|:-----|:---------|
| `/ws/v2/technician` | WebSocket | 技師即時推播 | 本文件 §3.1 |
| `/ws/v2/admin` | WebSocket | 管理員即時推播 | 本文件 §3.2 |
| `/api/v2/technician/notifications/poll` | GET | Polling 降級端點 | 本文件 §7.2 |
| `/api/v2/admin/notifications/push` | POST | 手動推播通知 | API 規格 §8.6 |
| `/api/v2/health/websocket` | GET | WebSocket 健康檢查 | 本文件 §9.3 |
