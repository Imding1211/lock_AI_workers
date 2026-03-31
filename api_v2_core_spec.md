# 派工平台 V2.0 核心 API 規格書 (API Design Specification)

---

**文件版本:** `v1.0`
**狀態:** `草稿 (Draft)`
**目標讀者:** 前端工程師 (Next.js), 後端工程師 (FastAPI)

---

## 目錄
1. [通用約定](#通用約定)
2. [技師端 API (Technician App)](#技師端-api-technician-app)
3. [管理端 API (Admin Panel)](#管理端-api-admin-panel)

---

## 1. 通用約定

*   **Base URL:** `https://api.smartlock.com/api/v2`
*   **認證方式:** JWT Bearer Token (放在 HTTP Header: `Authorization: Bearer <token>`)
*   **資料格式:** Request 與 Response 皆使用 `application/json`

---

## 2. 技師端 API (Technician App)

這是給技師用手機操作的 Web App 所需的 API，重點在於「輕量、快速」。

### 2.1 取得待接案件池 (Get Available Work Orders)
*技師打開首頁時，系統根據他的技能與所在地區，回傳可以接的案件。*

*   **Endpoint:** `GET /technician/work-orders/available`
*   **Request 參數 (Query):**
    *   `lat` (float): 技師當前緯度 (選填，用於距離排序)
    *   `lng` (float): 技師當前經度 (選填)
*   **Response (200 OK):**
    ```json
    {
      "data": [
        {
          "work_order_id": "uuid-1234",
          "brand": "Yale",
          "model": "YDM-4109",
          "address": "台北市大安區忠孝東路四段...",
          "symptoms": "密碼鍵盤無反應",
          "estimated_price": 1500,
          "urgency": "high",
          "distance_km": 2.5
        }
      ]
    }
    ```

### 2.2 技師一鍵接單 (Accept Work Order)
*技師點擊「接單」按鈕，鎖定該案件。*

*   **Endpoint:** `POST /technician/work-orders/{work_order_id}/accept`
*   **Request Body:**
    ```json
    {
      "estimated_arrival_minutes": 30
    }
    ```
*   **Response (200 OK):**
    ```json
    {
      "status": "success",
      "message": "接單成功，已通知客戶"
    }
    ```

### 2.3 提交完工報告 (Submit Completion Report)
*技師修好鎖後，上傳照片並填寫使用材料。*

*   **Endpoint:** `POST /technician/work-orders/{work_order_id}/complete`
*   **Content-Type:** `multipart/form-data` (因為要傳照片)
*   **Request 參數 (Form Data):**
    *   `summary`: "已更換主機板，測試正常"
    *   `materials_used`: `[{"name": "AA電池", "quantity": 4, "unit_price": 100}]` (JSON 字串)
    *   `before_photos`: (File 上傳)
    *   `after_photos`: (File 上傳)
*   **Response (200 OK):**
    ```json
    {
      "status": "success",
      "final_price": 1600,
      "message": "完工報告已提交，等待帳務確認"
    }
    ```

---

## 3. 管理端 API (Admin Panel)

這是給總部客服與管理員使用的電腦版後台 API，重點在於「全面、可控」。

### 3.1 查詢工單總表 (List All Work Orders)
*後台的工單列表，支援各種篩選條件。*

*   **Endpoint:** `GET /admin/work-orders`
*   **Request 參數 (Query):**
    *   `status`: (例如 `created`, `assigned`, `accepted`, `in_progress`, `completed`, `closed`, `cancelled`)
    *   `technician_id`: 查詢特定技師的單
    *   `limit`: 20
    *   `cursor`: (選填，上一頁回傳的 `next_cursor` 值)
*   **Response (200 OK):**
    ```json
    {
      "data": [
        {
          "work_order_id": "uuid-1234",
          "status": "in_progress",
          "technician_name": "陳師傅",
          "customer_phone": "0912345678",
          "created_at": "2026-03-31T10:00:00Z"
        }
      ],
      "pagination": {
        "next_cursor": "eyJpZCI6ICJ1dWlkLTEyMzUifQ==",
        "has_more": true
      }
    }
    ```

### 3.2 管理員手動派單 (Manual Assign)
*當系統自動派單失敗，或有 VIP 客戶時，管理員可以強制作業。*

*   **Endpoint:** `POST /admin/work-orders/{work_order_id}/assign`
*   **Request Body:**
    ```json
    {
      "technician_id": "uuid-5678",
      "reason": "VIP客戶指定陳師傅"
    }
    ```
*   **Response (200 OK):**
    ```json
    {
      "status": "success",
      "message": "已成功派發給 陳師傅"
    }
    ```

### 3.3 新增/修改計價規則 (Manage Price Rules)
*管理員在後台調整某個型號的維修價格。*

*   **Endpoint:** `POST /admin/price-rules`
*   **Request Body:**
    ```json
    {
      "brand": "Samsung",
      "lock_type": "指紋推拉鎖",
      "difficulty": "hard",
      "base_price": 2500
    }
    ```
*   **Response (201 Created):**
    ```json
    {
      "rule_id": "uuid-9999",
      "status": "success"
    }
    ```