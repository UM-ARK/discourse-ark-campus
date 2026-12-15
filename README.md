# discourse-ark-campus

Discourse 外掛：只向 ARK 後端回傳「這個 Harbor 使用者可以收到推薦」的公開話題編號。

ARK ALL 校園單則推送會先從內容庫挑候選話題，再 `POST /ark-campus/eligible` 過濾已讀、靜音、自己發表、訪客或該使用者不可見的項目。缺少 `CAMPUS_HARBOR_TOKEN`、外掛未安裝或回應異常時，後端會略過 Harbor 話題，澳大／ARK 活動推送不受影響。

## 安裝

1. 在 Discourse `app.yml` 的 `hooks.after_code` 外掛清單加入：

```yaml
- git clone https://github.com/UM-ARK/discourse-ark-campus.git && git -C discourse-ark-campus checkout --detach <commit>
```

2. 同一份 `app.yml` 的 `env:` 加入 `CAMPUS_HARBOR_TOKEN`（至少 32 bytes）。ARK 後端 `.env` 必須用同一把密鑰。
3. 依標準流程 `./launcher rebuild app`。

## 行為

- 路徑：`POST /ark-campus/eligible`
- 認證：`Authorization: Bearer <CAMPUS_HARBOR_TOKEN>`。密鑰不足 32 bytes 或比對失敗回 403。
- 請求 JSON：`user_id`（正整數）、`ids`（最多 100 個整數話題編號）。
- 回應 JSON：`{ "eligible": [<topic_id>, ...] }`，只含該使用者與訪客都可見、未讀、未靜音、非自己發表的公開一般話題。
- 不讀取、不回傳標題、作者、正文或任何私人內容。

## 權限

此端點跳過 CSRF／XHR 檢查，只靠共用密鑰。反向代理應只允許 ARK 後端呼叫，且不要記錄授權標頭或請求內容。
