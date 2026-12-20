# discourse-ark-campus

Discourse 外掛：只向 ARK 後端回傳「這個 Harbor 使用者可以收到推薦」的公開話題編號。

ARK ALL 校園單則推送會先從內容庫挑候選話題，再由校園外掛過濾已讀、靜音、自己發表、訪客或該使用者不可見的項目。缺少 `CAMPUS_HARBOR_TOKEN`、外掛未安裝或回應異常時，後端會略過 Harbor 話題，澳大／ARK 活動推送不受影響。

## 安裝

1. 在 Discourse `app.yml` 的 `hooks.after_code` 外掛清單加入：

```yaml
- git clone https://github.com/UM-ARK/discourse-ark-campus.git && git -C discourse-ark-campus checkout --detach <commit>
```

2. 同一份 `app.yml` 的 `env:` 加入 `CAMPUS_HARBOR_TOKEN`（至少 32 bytes）。ARK 後端 `.env` 必須用同一把密鑰。
3. 保留原有的 `DISCOURSE_MAX_REQS_PER_IP_EXCEPTIONS`，在同一個環境變數加入經核對的 ARK 後端 IPv6 出口。以下為文件示例，部署時替換為實際的單一主機位址。Discourse 的例外不會取消 Nginx 限流。

```yaml
env:
  DISCOURSE_MAX_REQS_PER_IP_EXCEPTIONS: >-
    192.0.2.1/32
    2001:db8::1/128
```

4. 更新原有外掛的 checkout 版本，不要重複加入。按標準流程 `./launcher rebuild app` 套用新程式及環境變數。單純 restart 沿用舊容器。

## 行為

- 路徑：`POST /ark-campus/eligible`
- 認證：`Authorization: Bearer <CAMPUS_HARBOR_TOKEN>`。密鑰不足 32 bytes 或比對失敗回 403。
- 請求 JSON：`user_id`（正整數）、`ids`（最多 100 個整數話題編號）。
- 回應 JSON：`{ "eligible": [<topic_id>, ...] }`，只含該使用者與訪客都可見、未讀、未靜音、非自己發表的公開一般話題。
- 不讀取、不回傳標題、作者、正文或任何私人內容。

## 批次查詢（0.2.0 起）

`POST /ark-campus/eligible-batch` 沿用同一密鑰。一次提交 1 至 50 個用戶編號及最多 100 個候選話題編號。每個用戶都會獨立檢查權限。無效帳戶、未啟用及停權帳戶回傳空清單。格式或數量錯誤回傳 400，認證失敗回傳 403。

```json
{"user_ids":[10,11],"ids":[21,22]}
```

```json
{"eligible_by_user":{"10":[21],"11":[]}}
```

## 本機測試

使用具備兩個公開分類、一個受限分類及停用電郵的隔離 Harbor Local 容器。將外掛唯讀掛載到 `/var/www/discourse/plugins/discourse-ark-campus`，用本機專用的 `CAMPUS_HARBOR_TOKEN` 啟動。於 Discourse 根目錄執行 `bundle exec rails runner plugins/discourse-ark-campus/test/local_eligibility.rb`。測試使用本機 Rails 路由，結束時回滾資料庫交易。

## 權限

兩個端點均跳過 CSRF／XHR 檢查，只靠共用密鑰。反向代理應只允許 ARK 後端呼叫，且不要記錄授權標頭或請求內容。
