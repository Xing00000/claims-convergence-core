# 理賠核心 · PostgreSQL 18

這套模型負責理賠決定、權利分配與支付追蹤。保險公司可以沿用自己的保單管理、商品規則、文件、財務與銀行服務。理賠保留當時採用的版本、證據與回執，讓更正後的案件仍能解釋原決定。

## 領域邊界

|權責方|理賠端持有的契約|不跨界的操作|
|---|---|---|
|保單管理、客戶主檔與文件系統|保單、當事人、保障與證據的本地識別映射、效期、版本與必要快照|理賠不改保單正本。外部編號須先按來源與保險人分區|
|商品與規則發布|核准文件、來源摘要、編譯成品摘要、版本與相依模型|商品發布者不能自行代表獨立驗算者簽核|
|理賠審理|按知識截止點選取的事實與試算結果、調整及核定|新證據另開批次。舊批次沿用原版本|
|權利分配與受領|受益比例、期間權利、抵押順位、受領版本與預占|更換代領人不改寫原給付|
|準備金|逐段幣別、匯率證據、核准與過帳回報|理賠不代替會計入帳|
|請款與財務|BR-73 白名單請款、冪等鍵、回執與對帳|財務自行核准及執行。銀行帳號、病歷與條款不隨請款傳送|

理賠庫的 schema 是同一交易內的本地資料。保單及規則資料可由上游系統提供並透過轉接器載入。跨公司邊界使用有版本的契約，不依賴跨庫外鍵或分散式交易。這個版本有實作理賠與財務兩個獨立資料庫之間的送件與收件範例。其他上游系統的同步、授權及真實性查驗由部署方接入。

## 新建空庫

以 [通用](insurance_claims_v0_1_9.md) 或 [壽險](life_claims_simple_v0_1_9.md) 為核心，再載入 [重播](claims_rule_engine_review.md) 及 [規則](claims_rule_definitions.md)。`build_pg18.py` 從文件抽出正式 DDL，跳過示範資料，在同一交易安裝完整控制。以下檔名可自行指定。**這些是全新建庫腳本，既有資料遷移須另行規劃。**

```bash
python build_pg18.py general > general.sql
python build_pg18.py life > life.sql
python build_pg18.py finance > finance.sql
psql -X -v ON_ERROR_STOP=1 -d claims_empty -f general.sql
# 若已使用其他財務系統，可省略參考財務庫
psql -X -v ON_ERROR_STOP=1 -d finance_empty -f finance.sql
```

通用與壽險擇一。完整配置各有 411 與 350 張表，財務庫另有 6 張。安裝帳號須擁有新物件，服務帳號只獲授必要的 USAGE、SELECT、INSERT 或 EXECUTE。不得讓服務持有 schema 的 CREATE、物件所有權、超級使用者權限或修改觸發器的權限。權限範圍與租戶隔離依部署需求另設。

## BR-84 與 BR-85 的提交順序

每個啟用的範圍各用一個獨立登入帳號。角色由部署方建立，建庫腳本只向既有帳號授權。後建的帳號可用物件所有者重跑 [verifier_grants.sql](acceptance/verifier_grants.sql)。缺少對應簽核時拒絕提交。

|範圍與登入身分|業務鍵|資料庫重新比對的時點|
|---|---|---|
|RELEASE · `claims_release_verifier`|rule_version_id|給付規則 PUBLISH|
|RUN · `claims_run_verifier`|run_id|run_archives 封存|
|SPLIT · `claims_split_verifier`|allocation_decision_id|allocation_seals 封存|
|RESERVE · `claims_reserve_verifier`|batch_id|正向 reserve_rulings 核准|
|PAYMENT · `claims_payment_verifier`|instruction_id|payment_requests 提交|

1. 固定鍵和版本。發布先驗商品適用性、型別、跨給付依賴及實際編譯成品。給付規則必須綁定 CORE-2 模型。規則草稿寫入與提交均採 SERIALIZABLE。純計息版本另依既有計息發布與證據流程。
2. 獨立驗算者從可信來源取得輸入、重算並確認完整內容。欄位依 `rules.proposal85(rule_version_id, evidence_id, actor_ref)` 或 `claim.envelope84(scope, subject_id, header)` 的 JSONB 定義。RUN 的 header 是整列 run_archives，PAYMENT 提供 payee_ref，SPLIT 與 RESERVE 傳空物件。時間標準化為 UTC，金額用十進位數。驗算者不得直接照簽提交者提供的結果。需要同一交易先寫明細再封存的情境，驗算者應先從上游命令建構預期內容。參考 [請款範例](acceptance/postgres18.py)。
3. 對應登入身分執行 `select claim.approve84(scope, subject_id, expected_jsonb)` 並提交。登入身分取自 session_user。共用資料庫登入再切換角色無法代簽。相同鍵與內容重送回到原核准，異文拒絕。錯誤或過期的預期內容須換新版本或命令鍵，禁止改寫舊核准。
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
```

靜態套件檢查 641 筆情境、CHECK 與模組結構。實庫套件自行建立只聽私有 Unix socket 的暫時叢集。合成的上游保單、核定與預占等前置資料由測試管理員在獨立交易關閉一般觸發器載入。發布、試算封存、分配封存、準備金核准、請款及財務驗收皆在觸發器啟用的非超級帳號下執行。這些是邊界整合測試，未涵蓋所有前置流程或 641 筆端到端情境。

小額網格採 2 或 3 行，每行 1 至 5、匯率 0.1 至 2.0、精度 0。兩版都逐一比對 SQL、Python 與獨立枚舉的最小絕對誤差解，另測小數精度 1 至 4。3,000 組中 2,601 組有解、399 組轉人工。16,000 次排列應保持業務行金額一致。

若要比較同業，建議以相同盲測案件、人工覆核量和硬體，比較更正後受影響給付的召回率、漏查金額、逐行重播一致率、錯付率、轉人工率、每案成本及 p99。這裡的合成反例只證明指定控制，尚無商用系統的同條件比較。
