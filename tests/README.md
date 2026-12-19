# 理賠與跨域驗收

所有 Python 程式均為測試資產。在專案根目錄依 [README](../README.md#驗證與比較範圍) 安裝測試依賴，執行各項驗收。請以一般使用者執行，保留 Python 斷言。資料庫測試只使用臨時建立的 PostgreSQL 18 叢集。

- `data_only.py` 在只有 awk 與建庫原始檔的隔離目錄重建 SQL，並檢查錯誤參數。
- `deployment.py` 將測試參數傳給正式的 [組裝入口](../build_pg18.awk)。`schema_counts.py` 統計實體表與欄位，並檢查是否出現含義不清的欄名。
- `verify.py` 比對 `claims.feature` 的靜態情境、SQL 宣告和金額邊界。可加 `--output /tmp/claims-results` 保存報告。
- `convergence.py` 枚舉到件順序、重審、拒賠和復效。`postgres18.py` 測試規則、請款和財務。`capabilities.py` 在獨立空庫逐一測試全部能力組合。
- `boundaries.py` 執行同庫、分庫及授權反例，包含同名異碼、判準錯版、未登錄代碼、核賠理由與結果衝突。`--evm` 另需 README 說明的本機 EVM 依賴。
- `reference/` 是獨立驗算與模擬外部系統用的測試程式。正式環境需自行提供應用流程、簽核、投遞和外部整合。
- `examples/` 收錄從資料字典與規則文件移出的測例及輔助函式。可用以下命令逐檔執行，只有函式定義的檔案僅檢查載入。

```sh
for example in tests/examples/*.py; do python "$example" || exit 1; done
```
