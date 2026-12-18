# 保險生命週期與理賠核心 · PostgreSQL 18

用同一組業務介面支援單庫、分庫和既有保險系統。從商品、報價、投保、核保、收費與出單，到契變、理賠、財務、再保、滿期與續保，請先看[全民相互保險公司的範例與限制](LIFECYCLE.md)。[實際驗收](acceptance/journey.py)把兩位發單人的保單號映射到同一契約，另以外掛模組驗證存證。這是可執行的參考架構。

## 領域邊界

|移出理賠庫的表|權威來源|理賠留存|
|---|---|---|
|`rules.*` 全部 17 表|商品規則發布端 `catalog`|已核准的發布包、版本、來源與成品摘要。編輯圖只在商品端|
|`party.unit_names`、`organization_unit_relations`、`party_roles`、`party_preferences`|組織及客戶服務 `directory`|案件涉及的身分、任職證據、通知當時的聯絡許可|
|`property.catastrophe_codes` 僅通用版|災害登錄 `registry`|事件識別及其與損失的關係|
|原已獨立的財務與會計 6 表|財務 `finance`|請款、預占、外部結果及對帳|

[逐表責任表](domains/ownership.md)涵蓋原有 422 張表與兩張新表。理賠端的 `policy.*`、`product.*`、醫療資料與回執用於重播。權威正本由各自領域維護，不能從理賠端直接變更。每個部署都可採用自己的程式實作相同的[業務介面](services/lifecycle.py)和[收件介面](services/delivery.py)。

## 新建空庫

**本版改變了 general 與 life 的建庫內容。** 通用理賠為 391 張表，壽險為 331 張，二者擇一。舊版整合模型仍可用 `reference-general` 或 `reference-life` 重建，分別為 411 與 350 張。只在空庫使用，既有資料的遷移須另行規劃。

```bash
# 單庫組合。可以省略已由外部系統供應的領域
python build_pg18.py general catalog applications underwriting billing policy_admin \
  endorsements directory documents clinical registry finance reinsurance mutual notary > combined.sql
psql -X -v ON_ERROR_STOP=1 -d insurance_empty -f combined.sql

# 分庫示範。為各領域指定不同擁有者與連線
python build_pg18.py life > claims.sql
python build_pg18.py catalog > catalog.sql
python build_pg18.py billing > billing.sql
psql -X -v ON_ERROR_STOP=1 -d claims_empty -f claims.sql
psql -X -v ON_ERROR_STOP=1 -d catalog_empty -f catalog.sql
psql -X -v ON_ERROR_STOP=1 -d billing_empty -f billing.sql
```

每個模組個別提交。混合部署可在同一資料庫逐個執行不同模組，各自以自己的帳號安裝。[建庫程式](build_pg18.py)重用[通用](insurance_claims_v0_1_9.md)、[壽險](life_claims_simple_v0_1_9.md)、[重播](claims_rule_engine_review.md)與[規則](claims_rule_definitions.md)的 DDL。腳本不會建立登入者。請先建立需要的角色，參考[測試中的接線與授權](acceptance/boundaries.py)。

- 參考轉接器的 `<領域>_service` 帳號可查詢、追加自己領域內的資料。商品、理賠和財務的業務寫入者需按職務另行授權。勿賦予服務帳號 CREATE、物件所有權、超級使用者或調整觸發器的權限。
- `claims_<來源>_feed` 的來源有 catalog、directory、documents、policy_admin、clinical、registry。來源端只授予 outgoing 檢視表的讀取權，理賠端授予收件函式執行權。每個投遞連線均使用對應獨立登入與 SERIALIZABLE。保服端依事故日讀取效力歷史，透過受控的 policy_admin 通道傳入保障依據。
- 聯合發單簽署者各自取得 mutual schema 的 USAGE 及 `mutual.sign(uuid,text)` 的 EXECUTE。存證模組可以省略，省略時不需要 Node.js。

## BR-84 與 BR-85 的提交順序

每個啟用的範圍各用一個獨立登入帳號。角色由部署方建立，建庫腳本只向既有帳號授權。後建的帳號可用物件所有者重跑 [verifier_grants.sql](acceptance/verifier_grants.sql)。缺少對應簽核時拒絕提交。

|範圍與登入身分|業務鍵|資料庫重新比對的時點|
|---|---|---|
|RELEASE · `catalog_release_verifier`|rule_version_id|商品庫發布給付規則|
|RELEASE · `claims_release_verifier`|發布用 rule_version_id，撤回用 event_id|理賠端接收完整事件|
|RUN · `claims_run_verifier`|run_id|run_archives 封存|
|SPLIT · `claims_split_verifier`|allocation_decision_id|allocation_seals 封存|
|RESERVE · `claims_reserve_verifier`|batch_id|正向 reserve_rulings 核准|
|PAYMENT · `claims_payment_verifier`|instruction_id|payment_requests 提交|

1. 固定鍵和版本。發布先驗商品適用性、型別、跨給付依賴及實際編譯成品。給付規則必須綁定 CORE-2 模型。規則草稿寫入與提交均採 SERIALIZABLE。純計息版本另依既有計息發布與證據流程。
2. 獨立驗算者從可信來源取得輸入、重算並確認完整內容。欄位依 `rules.proposal85(rule_version_id, evidence_id, actor_ref)` 或 `claim.envelope84(scope, subject_id, header)` 的 JSONB 定義。RUN 的 header 是整列 run_archives，PAYMENT 提供 payee_ref，SPLIT 與 RESERVE 傳空物件。時間標準化為 UTC，金額用十進位數。驗算者不得直接照簽提交者提供的結果。需要同一交易先寫明細再封存的情境，驗算者應先從上游命令建構預期內容。參考 [請款範例](acceptance/postgres18.py)。
3. 商品端以 `catalog.approve84('RELEASE', rule_version_id, proposal)` 核准，再提交 `catalog.rule_release_events`。理賠驗算者另行核對 `catalog.outgoing.payload` 全文，確保條款與發布、撤回身分一致。理賠核准用完整事件作為 RELEASE 的預期內容。其餘範圍沿用本地 envelope。對應登入身分執行 `select claim.approve84(scope, subject_id, expected_jsonb)` 並提交。登入身分取自 session_user。共用資料庫登入再切換角色無法代簽。相同鍵與內容重送回到原核准，異文拒絕。錯誤或過期的預期內容須換新版本或命令鍵，禁止改寫舊核准。
4. 另一帳號開啟 SERIALIZABLE 交易，寫入業務資料並封存。資料庫自行組合實際內容，檢查核准、算術、外鍵及守恆。遇 40001、40P01 時整筆回滾並有限次重讀重試。結果未知先按原鍵查詢。
5. 應用系統以發布時的 artifact_ref 取回成品並驗證位元組摘要。run_archives.rule_hash 須等於該 sha256 十六進位值。來源摘要採 PG18-v1 的 JSONB 文字與固定排序，跨資料庫版本重編前須有相容性測試。模型或共同子模型發布後不可新增、修改、刪除或截斷，撤回只改變可選資格。

簽核紀錄綁定受控登入者與預期內容。資料庫無法替外部機構驗證文件真偽、保額來源、報價授權、編譯器或存放於外部的成品。資料庫登入授權不等同於跨機構的數位簽章。應於介接端完成簽章、時效、身分與重放檢查，並限制核准紀錄的查閱與保留期間。

## 金額與跨庫投遞

- [參考服務](services/br84.py) 採 NET-CAP-1。倍率上限依契約金額和最大倍率以 cap_scale 取整，作用於協調後淨額。不同順序的商品須定義其他版本，不能直接套用。比例採同順位最簡共同分母。
- FX-POSITIVE-1 適用於允許整單 HALF_UP、每個非零來源行須為正且限向下或向上取整的付款。先取下整與一單位的較大值，再按可增加行的小數餘額遞減分配。餘額相同時按已封存的 allocation_id 升序，同一分配內本金優先。來源鍵重建時要保留映射。三行 1、1、4 乘 0.7，付款精度 0，得到 1、1、2。沒有可行解就轉人工。
- 付款匯率最多六位小數，費用及準備金匯率最多十四位，不得先隱式取整。明細 UUIDv4 必須明示且只用於傳輸及追蹤。每次重試保留指示、冪等與明細鍵。
- 整合服務只需 payment 的 USAGE 及 `payment.export84(uuid)` 的 EXECUTE。這是受信任的內部投遞帳號，對外 API 另做請款與租戶授權。請款表兼作待送來源。[財務端範例](services/finance_intake.py) 接收完整的十欄資料列，以獨立連線原子寫入應付單、明細及 ACCEPTED。輸入來自驗證過的通道，UUID、帶時區時間、Decimal 須無損解碼。
- 回覆遺失可重送同一內容，順序不同仍回原回執。同鍵異文隔離，併發唯一衝突時回滾並重讀原單核對。逾時保留在途預占。收到明確失敗或撤單回覆才釋放。外部付款、訊息排程、重試與對帳作業由整合服務負責。

## 驗證與比較範圍

需要 Python 3.11+、PostgreSQL 18 的 initdb、pg_ctl。以一般 OS 使用者在本機執行，避免使用 Python 的 -O 選項。

```bash
python -m pip install gherkin-official==32.2.0 pglast==8.9 'psycopg[binary]>=3.2,<4'
python acceptance/verify.py
python acceptance/postgres18.py
python acceptance/boundaries.py

# 選用本機 EVM 測試，不連公開鏈
npm install --prefix /tmp/insurance-evm --ignore-scripts solc@0.8.30 ethers@6.15.0 ganache@7.9.2
NODE_PATH=/tmp/insurance-evm/node_modules python acceptance/boundaries.py --evm
```

`boundaries.py` 會檢查逐表責任、完整同庫建置，並在通用分庫和壽險同庫執行相同的業務流程。加上 `--evm` 時編譯並部署本機 Solidity 合約，驗證雙方核准的摘要與回執，另模擬交易失敗、未達終局和重組。

靜態套件檢查 641 筆情境、CHECK 與模組結構。實庫套件自行建立只聽私有 Unix socket 的暫時叢集。合成的上游保單、核定與預占等前置資料由測試管理員在獨立交易關閉一般觸發器載入。發布、試算封存、分配封存、準備金核准、請款及財務驗收皆在觸發器啟用的非超級帳號下執行。這些是邊界整合測試，未涵蓋所有前置流程或 641 筆端到端情境。

小額網格採 2 或 3 行，每行 1 至 5、匯率 0.1 至 2.0、精度 0。兩版都逐一比對 SQL、Python 與獨立枚舉的最小絕對誤差解，另測小數精度 1 至 4。3,000 組中 2,601 組有解、399 組轉人工。16,000 次排列應保持業務行金額一致。

若要比較同業，建議以相同盲測案件、人工覆核量和硬體，比較更正後受影響給付的召回率、漏查金額、逐行重播一致率、錯付率、轉人工率、每案成本及 p99。這裡的合成反例只證明指定控制，尚無商用系統的同條件比較。
