# RBAC 權限矩陣 (Role-Based Access Control)

**文件版本:** `v1.0`
**最後更新:** `2026-03-31`
**主要作者:** 系統分析師
**狀態:** 草稿 (Draft)

**相關文檔:**
- `docs/06_api_design_specification.md` — API 端點定義與認證機制（第 3.4 節 RBAC 定義）
- `Schema.sql` — `users.role` 欄位定義

---

## 1. 角色定義

### 1.1 admin（系統管理員）

- **描述：** 總部管理人員，擁有最高權限
- **可存取範圍：** 管理後台所有功能、全部資料
- **認證方式：** `POST /api/v1/auth/login`（Email + 密碼），取得 JWT Bearer Token
- **典型操作：** 工單管理、技師管理、計價規則設定、結算審核、系統設定

### 1.2 reviewer（審核員）

- **描述：** 負責審核 SOP 草稿、完工報告、對帳單
- **可存取範圍：** admin 的子集權限，主要聚焦於內容審核與知識庫管理
- **認證方式：** 同 admin，透過 `POST /api/v1/auth/login`
- **典型操作：** 審核 SOP 草稿、檢視對話記錄與問題卡、管理知識庫案例
- **來源依據：** docs/06 第 3.4 節 — `reviewer` 可存取 Conversations, ProblemCards, SOPDrafts, Knowledge Base

### 1.3 technician（技師）

- **描述：** 外勤維修人員，僅能存取自己相關的工單和帳務資料
- **可存取範圍：** 自身工單、自身個人資料、案件池中符合自身技能/區域的可接工單
- **認證方式：** `POST /api/v2/technician/auth/login`（手機號碼 + 密碼），取得 JWT Bearer Token
- **典型操作：** 瀏覽案件池、接單、完工回報、查看個人帳務

### 1.4 line_user（LINE 使用者）

- **描述：** 一般消費者，透過 LINE Bot 互動
- **可存取範圍：** 不直接存取 Web 平台 API，僅透過 LINE Messaging API 與系統互動
- **認證方式：** LINE Platform 的 `X-Line-Signature` 驗證（非 JWT）
- **典型操作：** 傳送訊息描述問題、接收 AI 客服回覆

---

## 2. V1.0 API 權限矩陣

### 2.1 認證端點

| 端點 | 方法 | admin | reviewer | technician | line_user | 備註 |
|:---|:---|:---|:---|:---|:---|:---|
| `/api/v1/auth/login` | POST | 公開 | 公開 | - | - | 管理員/審核員登入 |
| `/api/v1/auth/refresh` | POST | 公開 | 公開 | - | - | 刷新 Token |
| `/api/v1/auth/logout` | POST | Y | Y | - | - | 登出撤銷 Token |

### 2.2 LINE Webhook

| 端點 | 方法 | admin | reviewer | technician | line_user | 備註 |
|:---|:---|:---|:---|:---|:---|:---|
| `/api/v1/webhook/line` | POST | - | - | - | - | LINE Signature 驗證，無角色限制 |

### 2.3 Conversations（對話）

| 端點 | 方法 | admin | reviewer | technician | line_user | 備註 |
|:---|:---|:---|:---|:---|:---|:---|
| `GET /api/v1/conversations` | GET | R | R | - | - | 對話列表 |
| `GET /api/v1/conversations/{id}` | GET | R | R | - | - | 單一對話詳情 |
| `GET /api/v1/conversations/{id}/messages` | GET | R | R | - | - | 對話訊息歷程 |

### 2.4 ProblemCards（問題卡）

| 端點 | 方法 | admin | reviewer | technician | line_user | 備註 |
|:---|:---|:---|:---|:---|:---|:---|
| `POST /api/v1/problem-cards` | POST | C | - | - | - | 手動建立問題卡 |
| `GET /api/v1/problem-cards` | GET | R | R | - | - | 問題卡列表 |
| `GET /api/v1/problem-cards/{id}` | GET | R | R | - | - | 單一問題卡詳情 |
| `PATCH /api/v1/problem-cards/{id}` | PATCH | U | - | - | - | 部分更新問題卡 |
| `GET /api/v1/problem-cards/{id}/export` | GET | R | - | - | - | 匯出問題卡 |

### 2.5 Resolution Engine（解決方案引擎）

| 端點 | 方法 | admin | reviewer | technician | line_user | 備註 |
|:---|:---|:---|:---|:---|:---|:---|
| `POST /api/v1/problem-cards/{id}/resolve` | POST | C | - | - | - | 觸發三層解決引擎（系統內部亦可呼叫） |

### 2.6 Knowledge Base — Cases（知識庫案例）

| 端點 | 方法 | admin | reviewer | technician | line_user | 備註 |
|:---|:---|:---|:---|:---|:---|:---|
| `POST /api/v1/knowledge-base/cases` | POST | C | C | - | - | 新增案例 |
| `GET /api/v1/knowledge-base/cases` | GET | R | R | - | - | 案例列表 |
| `GET /api/v1/knowledge-base/cases/{id}` | GET | R | R | - | - | 單一案例詳情 |
| `PUT /api/v1/knowledge-base/cases/{id}` | PUT | U | - | - | - | 完整更新案例 |
| `DELETE /api/v1/knowledge-base/cases/{id}` | DELETE | D | - | - | - | 刪除案例 |
| `POST /api/v1/knowledge-base/cases/search` | POST | R | R | - | - | 向量語意搜尋 |

### 2.7 Knowledge Base — Manuals（手冊）

| 端點 | 方法 | admin | reviewer | technician | line_user | 備註 |
|:---|:---|:---|:---|:---|:---|:---|
| `POST /api/v1/knowledge-base/manuals/upload` | POST | C | - | - | - | 上傳手冊 PDF |
| `GET /api/v1/knowledge-base/manuals` | GET | R | R | - | - | 手冊列表 |
| `DELETE /api/v1/knowledge-base/manuals/{id}` | DELETE | D | - | - | - | 刪除手冊 |

### 2.8 SOP Drafts（SOP 草稿）

| 端點 | 方法 | admin | reviewer | technician | line_user | 備註 |
|:---|:---|:---|:---|:---|:---|:---|
| `GET /api/v1/sop-drafts` | GET | R | R | - | - | SOP 草稿列表 |
| `GET /api/v1/sop-drafts/{id}` | GET | R | R | - | - | 單一 SOP 草稿詳情 |
| `POST /api/v1/sop-drafts/{id}/review` | POST | U | U | - | - | 審核 SOP（核准/退回） |
| `POST /api/v1/sop-drafts/{id}/adopt` | POST | C | - | - | - | 將 SOP 轉入案例庫 |

### 2.9 Dashboard（儀表板）

| 端點 | 方法 | admin | reviewer | technician | line_user | 備註 |
|:---|:---|:---|:---|:---|:---|:---|
| `GET /api/v1/dashboard/stats` | GET | R | - | - | - | 儀表板統計數據 |

### 2.10 System Config（系統設定）

| 端點 | 方法 | admin | reviewer | technician | line_user | 備註 |
|:---|:---|:---|:---|:---|:---|:---|
| `GET /api/v1/config` | GET | R | - | - | - | 取得系統設定 |
| `PATCH /api/v1/config` | PATCH | U | - | - | - | 更新系統設定 |

---

## 3. V2.0 API 權限矩陣

### 3.1 技師認證端點

| 端點 | 方法 | admin | technician | 細粒度限制 |
|:---|:---|:---|:---|:---|
| `POST /api/v2/technician/auth/register` | POST | C | 公開 | admin 可代為建立；技師自行註冊為公開 |
| `POST /api/v2/technician/auth/login` | POST | - | 公開 | 手機號碼 + 密碼認證 |

### 3.2 技師個人資料

| 端點 | 方法 | admin | technician | 細粒度限制 |
|:---|:---|:---|:---|:---|
| `GET /api/v2/technician/me` | GET | - | R | 僅限自己的資料 |
| `PATCH /api/v2/technician/me` | PATCH | - | U | 僅限自己的資料（capabilities、regions、聯絡方式） |

### 3.3 工單管理

| 端點 | 方法 | admin | technician | 細粒度限制 |
|:---|:---|:---|:---|:---|
| `GET /api/v2/admin/work-orders` | GET | R | R | admin 看全部；technician 僅看符合自身技能/區域的工單及自身工單 |
| `GET /api/v2/admin/work-orders/{id}` | GET | R | R | technician 僅限自身工單或可接單的工單 |
| `POST /api/v2/technician/work-orders/{id}/accept` | POST | - | U | 僅限候選技師（工單 status 為 assigned 且技師符合條件） |
| `POST /api/v2/technician/work-orders/{id}/complete` | POST | - | U | 僅限該工單的承接技師（`technician_id = current_technician_id`） |
| `POST /api/v2/admin/work-orders/{id}/close` | POST | U | - | 管理員確認結案 |

### 3.4 派工引擎

| 端點 | 方法 | admin | technician | 細粒度限制 |
|:---|:---|:---|:---|:---|
| `POST /api/v2/admin/dispatch/auto-match` | POST | C | - | 自動媒合最佳技師 |
| `POST /api/v2/admin/dispatch/assign` | POST | C | - | 手動指派技師（建立工單） |

### 3.5 定價引擎

| 端點 | 方法 | admin | technician | 細粒度限制 |
|:---|:---|:---|:---|:---|
| `POST /api/v2/admin/pricing/calculate` | POST | R | R | 計算預估價格（唯讀操作） |
| `GET /api/v2/admin/pricing/rules` | GET | R | - | 計價規則列表 |
| `POST /api/v2/admin/pricing/rules` | POST | C | - | 建立計價規則 |
| `PUT /api/v2/admin/pricing/rules/{id}` | PUT | U | - | 更新計價規則 |

### 3.6 會計與對帳

| 端點 | 方法 | admin | technician | 細粒度限制 |
|:---|:---|:---|:---|:---|
| `GET /api/v2/admin/accounting/reconciliations` | GET | R | - | 對帳記錄列表 |
| `POST /api/v2/admin/accounting/reconciliations/{id}/approve` | POST | U | - | 核准對帳記錄 |
| `GET /api/v2/admin/accounting/settlements` | GET | R | - | 結算記錄列表 |
| `GET /api/v2/admin/accounting/vouchers` | GET | R | - | 憑證列表 |
| `GET /api/v2/admin/accounting/vouchers/{id}/export` | GET | R | - | 匯出憑證 PDF |

### 3.7 通知

| 端點 | 方法 | admin | technician | 細粒度限制 |
|:---|:---|:---|:---|:---|
| `POST /api/v2/admin/notifications/push` | POST | C | - | 系統內部使用或管理員手動觸發 |

---

## 4. 資料層級權限 (Row-Level Security)

### 4.1 技師只能查看/操作自己的資料

| 資料表 | 過濾條件 | 說明 |
|:---|:---|:---|
| `work_orders` | `WHERE technician_id = :current_technician_id` | 僅能查看自己承接的工單 |
| `work_orders`（案件池） | `WHERE status = 'assigned' AND 技能/區域匹配` | 可接單工單需符合自身 capabilities 與 service_regions |
| `invoices` | `WHERE work_order_id IN (自身工單)` | 透過工單關聯限制發票存取 |
| `technicians` | `WHERE id = :current_technician_id` | 僅能查看/更新自己的技師資料 |

### 4.2 管理員可查看所有資料

- 無 row-level 限制
- 可跨技師查詢所有工單、發票、對帳記錄
- 可存取系統統計資料與設定

### 4.3 審核員的資料存取範圍

- 可讀取所有 Conversations、ProblemCards、SOP Drafts、Knowledge Base 資料
- 不可存取 V2.0 派工/帳務相關資料
- 不可修改系統設定

---

## 5. JWT Token 結構

### 5.1 管理員 / 審核員 Token

```json
{
  "sub": "user_01HQXA1B2C3D4E5F6G",
  "role": "admin",
  "email": "admin@example.com",
  "exp": 1740000000,
  "iat": 1739996400
}
```

### 5.2 技師 Token

```json
{
  "sub": "user_02ABCD1234EFGH5678",
  "role": "technician",
  "technician_id": "tech_01HQXR8F9G0H1I2J3K",
  "exp": 1740000000,
  "iat": 1739996400
}
```

### 5.3 Token 欄位說明

| 欄位 | 型別 | 說明 |
|:---|:---|:---|
| `sub` | UUID | 使用者 ID（對應 `users.id`） |
| `role` | string | 角色（`admin` / `reviewer` / `technician`） |
| `technician_id` | UUID (選填) | 技師 ID（僅技師角色包含，對應 `technicians.id`） |
| `email` | string (選填) | 管理員/審核員的 Email |
| `exp` | integer | Token 過期時間（Unix timestamp） |
| `iat` | integer | Token 簽發時間（Unix timestamp） |

### 5.4 Token 有效期

| Token 類型 | 有效期 | 說明 |
|:---|:---|:---|
| Access Token | 1 小時 | 用於 API 請求認證 |
| Refresh Token | 7 天 | 用於刷新 Access Token |

---

## 6. 權限檢查實作建議

### 6.1 角色層級檢查（FastAPI Dependency Injection）

```python
from fastapi import Depends, HTTPException, status

def require_role(*allowed_roles: str):
    """檢查使用者角色是否在允許清單中"""
    async def role_checker(current_user: User = Depends(get_current_user)):
        if current_user.role not in allowed_roles:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail={"error": {"code": "permission_denied", "message": "權限不足"}}
            )
        return current_user
    return role_checker

# 使用範例
@router.get("/api/v2/admin/work-orders")
async def list_work_orders(user: User = Depends(require_role("admin", "technician"))):
    ...
```

### 6.2 資源擁有者檢查（細粒度權限）

```python
def require_owner(resource_type: str):
    """檢查使用者是否為資源擁有者"""
    async def owner_checker(
        resource_id: UUID,
        current_user: User = Depends(get_current_user)
    ):
        if current_user.role == "admin":
            return current_user  # admin 跳過擁有者檢查

        if resource_type == "work_order":
            work_order = await get_work_order(resource_id)
            if work_order.technician_id != current_user.technician_id:
                raise HTTPException(status_code=403, detail="僅限該工單的承接技師")

        return current_user
    return owner_checker

# 使用範例
@router.post("/api/v2/technician/work-orders/{id}/complete")
async def complete_work_order(
    id: UUID,
    user: User = Depends(require_owner("work_order"))
):
    ...
```

### 6.3 中介層自動注入 current_user

```python
from fastapi import Request
from fastapi.middleware import Middleware

async def auth_middleware(request: Request, call_next):
    """從 JWT Token 中解析使用者資訊，注入至 request.state"""
    token = request.headers.get("Authorization", "").replace("Bearer ", "")
    if token:
        try:
            payload = decode_jwt(token)
            request.state.current_user = UserContext(
                user_id=payload["sub"],
                role=payload["role"],
                technician_id=payload.get("technician_id")
            )
        except JWTError:
            pass  # 由各端點的 Depends 處理未認證情況
    response = await call_next(request)
    return response
```

### 6.4 資料庫層級防護（PostgreSQL RLS，選配）

```sql
-- 啟用 Row-Level Security
ALTER TABLE work_orders ENABLE ROW LEVEL SECURITY;

-- 管理員可查看所有工單
CREATE POLICY admin_all_access ON work_orders
  FOR ALL
  TO admin_role
  USING (true);

-- 技師僅可查看自己的工單
CREATE POLICY technician_own_orders ON work_orders
  FOR SELECT
  TO technician_role
  USING (technician_id = current_setting('app.current_technician_id')::UUID);
```

> **注意：** PostgreSQL RLS 為額外防護層。主要權限控制仍在應用程式層（FastAPI Depends），RLS 作為 defense-in-depth 策略。
