# 保險生命週期 · PostgreSQL 18

只有一份理賠核心。以[業務能力](docs/capabilities.md)選配實體表與約束，各領域可單庫、分庫或接入既有服務。[混合契約範例](docs/lifecycle.md)在一張保單中結合員工團體保障、眷屬資格、個人附約與財產保障。各標的有自己的生效期間、條件與條款，亦可共用限額。

## 在空庫建置

這個專案維護 PostgreSQL 18 資料模型、約束、事件契約與授權。建庫與執行都不需要 Python。應用服務、簽核者、投遞與重試由部署方提供。[測試目錄](tests/README.md)內的驗算模型與轉接器僅用於驗收。

在專案根目錄用 [awk](build_pg18.awk) 組裝，成功後再用 psql 執行。每個[業務領域](domains/)及[外掛](adapters/)各有一個同名 SQL 入口。六份[共用定義](domains/shared/)在組裝時載入。只需將選定模組的輸出交給資料庫管理員。

```bash
# 理賠只啟用指定能力
awk -f build_pg18.awk claims --capabilities medical benefit_checks reserves > claims.sql &&
psql -X -v ON_ERROR_STOP=1 -d claims_empty -f claims.sql

# 單庫安裝所有業務領域，理賠預設啟用全部能力
awk -f build_pg18.awk claims catalog applications underwriting billing policy_admin \
  endorsements directory documents clinical registry finance reinsurance membership > insurance.sql &&
psql -X -v ON_ERROR_STOP=1 -d insurance_empty -f insurance.sql

# 兩個可選的外部映射，可分庫安裝或日後加裝
awk -f build_pg18.awk mutual notary > mappings.sql

# 各自建庫，例示核保與收費
awk -f build_pg18.awk underwriting > underwriting.sql
awk -f build_pg18.awk billing > billing.sql
```

建庫限空庫。模組各自提交。請先建立所需登入角色，勿直接執行含條件指令的範本。資料維護權見[領域責任](docs/ownership.md)。

## 資料表與欄位統計

以 PostgreSQL 18.7 空庫實測。完整保險生命週期有 **525 張表、2,460 個欄位**。加裝聯合發單與區塊鏈存證後，共 **531 張表、2,486 個欄位**。

|部署組合|實體表|欄位|
|---|---:|---:|
|最小理賠核心（`claims --capabilities`）|306|1,426|
|理賠全部能力（`claims`）|386|1,758|
|完整保險生命週期（含理賠全部能力）|525|2,460|
|完整保險生命週期及兩個外掛|531|2,486|

各列為該組合的總數。下表按建庫模組拆分，包含各領域本地投影、事件收送及歷史表。欄位逐表計數，同名欄位分別計入。排除系統表、檢視表、索引及已刪除欄位。

|領域|建庫模組|實體表|欄位|
|---|---|---:|---:|
|理賠全部能力|`claims`|386|1,758|
|商品與規則|`catalog`|47|210|
|投保|`applications`|13|74|
|核保|`underwriting`|9|51|
|收費|`billing`|8|45|
|保單管理|`policy_admin`|8|46|
|契約變更|`endorsements`|6|42|
|再保險|`reinsurance`|9|54|
|財務會計|`finance`|13|74|
|會員治理|`membership`|8|31|
|當事人與組織|`directory`|10|41|
|文件管理|`documents`|2|13|
|臨床資料|`clinical`|3|13|
|登錄資料|`registry`|3|8|
|聯合發單外掛|`mutual`|5|20|
|區塊鏈存證外掛|`notary`|1|6|
|**合計**||**531**|**2,486**|

依[驗證環境說明](#驗證與比較範圍)安裝依賴後，在專案根目錄執行 `python tests/schema_counts.py`。[統計程式](tests/schema_counts.py)會建立暫時叢集，依序輸出模組名稱、表數與欄位數。

## 代碼的識別範圍

同一碼值可由不同機構賦予不同含義。依業務上的函數相依決定鍵的組成，3NF 不要求每個 `_code` 都另存 `_scheme`。

|識別方式|適用情形|
|---|---|
|`*_scheme`、`*_version`、`*_code`|給付、申請項目、事故分類、原因、準備金類別、文件類型、診斷、處置、部位、病房、費用、危險事故。只按完整組合比對。|
|`*_scheme`、`*_code`|角色、職責、關係、性別、偏好等。條款和計畫另有版本表，規則與量表沿用 `version_code`。|
|沿用既有範圍|組織內單位由組織識別，量表指標由量表及版本識別。狀態機、幣別和運算子依既定契約解讀。|

例如 `(A, 1, X)`、`(A, 2, X)`、`(B, 1, X)` 是三個不同的給付鍵。商品發布、保障配對、他保重算與請款均保留這個區別。`CORE` 保留原有 `DEATH`、`ACC_DEATH` 分類檢查。其他代碼表以核准規則的 `death_basis` 判定。對應不同機構的代碼時，在來源端明確轉換，原始證據保留原碼及版本。開放代碼的內容由代碼表發布者管理，資料庫不驗證外部字典的每一個值。

**介面變更**　文件事件須帶 `type_scheme`、`type_version`，臨床事件須帶 `instrument_scheme`。請款明細增加 `benefit_scheme`、`benefit_version`。既有資料須依原始來源回填並重建相關鍵與投影，已簽核的歷史封包需保留原文。請同步更新發送與接收端，缺少來源依據時不可猜測預設版本。

## 第三方文件與事實證據

[原件與事實的關係圖](docs/claims.md#fig-14)　[欄位字典](docs/claims.md#dict-14)　[驗收案例](tests/boundaries.py)

一份文件可以記載多項事實，同一項事實也可以引用多份文件。所有文件共用 `evidence_records`。原件由文件領域保管，理賠用 `fact_sources` 固定每版事實引用的原件。未啟用醫療模組仍可採信以下資料。

|第三方文件範例|可供查核的事實|結構化結果|
|---|---|---|
|公證書|承保財物的受損面積|數值及計量單位|
|診斷書、病理切片報告|疾病分類、病理分型|指定代碼表與版次的結果碼|
|死亡診斷書、除戶戶籍謄本|死亡查證、登記日期|狀態碼與日期各自成項|
|巴氏量表|分項與總分|每個指標一項數值，依量表版本限制範圍|
|最新生存戶籍謄本|特定日期的生存狀態|狀態碼及適用日|

新增文件類型時登錄 `evidence_types`，用 `fact_source_types` 指定可支持的事實。每個 `fact_id` 固定事實定義與一個對象。以 SERIALIZABLE 交易先寫來源，再寫 `fact_versions`。依定義填結果碼、數值或日期，撤回時三者留空。`evidence.as_of(事實鍵, 業務日, 知悉截止)` 先找當時已知的最後版本，撤回後不復用前版。

條款評估、核賠、期款分別用 `assessment_facts`、`decision_facts`、`installment_facts` 採信確切版本。更正後由 `claim.v_impacted_units23` 列出重審候選。文件是否真實、出具人權限與「最新」的有效期限由接入服務及適用條款確認。除戶原因須另行查證。

商品在 `catalog.rule_fact_inputs` 以事實碼系、版次、代碼指定需求。例如 `@area` 對應 `APPRAISAL / 1 / AREA`。理賠收件前須先登錄相同的 `fact_types`。理算按 [BR-57](docs/claims.md#fig-6r) 核對版本集合，核賠封存逐筆檢查採信。

`adjudication.fact_candidates(案號, 業務日, 知悉截止)` 列出符合商品輸入及案件範圍的給付候選。服務將待查項目寫入 `review_candidates`，再按 `candidate_id` 追加歸案或排除結果。未處理的候選會阻擋結案。啟用 `loss` 後，場所查勘也使用共用事實，按事故當時採用的標的位置核對。

## 事件、事實與契約認定

同一份查勘報告記載豪雨，甲保障可以認定為近因，乙保障可以認定為促成因素。兩者引用同一筆事實版本。

|責任|資料與限制|
|---|---|
|事件與來源|未取得保單時即可建立 `incidents`。事件分類及通報成因使用 `fact_series.incident_id`，每次更正或撤回追加 `fact_versions`，並保留原件。|
|收件分流|`intake_routes` 只記錄配對、待查、撤件、重複及移轉。待查或未配對時禁止結案。|
|條款認定|`assessment_cases` 固定審理單元、規則版本、判準及評估對象。規則決定條款版本，`policy.clauses_at` 按適用日與知悉截止選版。批改後即使判準名稱相同，理算仍須採用相符的認定。|
|核賠決定|商品以 `rule_fact_inputs.is_cause` 指定成因輸入。每一決定在 `decision_facts.finding_code` 記錄因果判斷。事故修訂與事實版本分別留存，原決定仍可重現。|

## 裁定、理由與顯示名稱

**BR-86**　以失能認定為例，`(criterion_ref, result_code)` 決定 `result_name`。兩版判準的「需照護」可以分別是 A 和 B。認定只存判準版本與代碼，顯示名稱可重複，不能反查代碼。判準封存後改版須另給識別。原始報告保留在憑據端。

|處理環節|資料約束|
|---|---|
|商品與理算|代碼輸入由 `rule_benefit_inputs.criterion_ref` 指向同一規則的判準。未指定判準時只能使用數值。`coded_input` 和 `numeric_input` 恰填一個。|
|核賠與例外|核給的 `reason_code` 留空，部分核給和拒賠須填相容的原因碼。例外用 `exception_code` 交代改判依據，再檢查新結果與原因。核賠須與最終獲准組合一致。|
|覆核及跨域|核保轉審、證據取捨、付款失敗等按用途限定內部代碼。外部原因碼與語系名稱由介面映射。文字備註 `change_note` 和 `request_note` 不決定狀態。|

[判準字典](domains/catalog.sql)的候選鍵是 `(criterion_ref, result_code)`，兩欄缺一不可。第三方事實的名稱另從 `evidence.fact_codes` 依結果代碼表、版次與代碼取得。規則輸入由 `(rule_version_id, input_code)` 決定，不重存可從判準是否存在推得的型別。依這些相依符合 3NF。

設計參照 [FHIR R5 Coding](https://hl7.org/fhir/R5/datatypes.html#Coding) 的代碼與顯示名稱、[ClaimResponse](https://hl7.org/fhir/R5/claimresponse-definitions.html#ClaimResponse.item.adjudication.reason) 的類別、原因、金額及數量，以及 X12 的[調整原因](https://x12.org/codes/claim-adjustment-reason-codes)和[補充說明](https://x12.org/codes/remittance-advice-remark-codes)。內部代碼表是本專案的設計，尚未涵蓋所有外部碼表。

[PostgreSQL 18 的 CHECK 約束](https://www.postgresql.org/docs/18/ddl-constraints.html#DDL-CONSTRAINTS-CHECK-CONSTRAINTS)允許運算結果為 NULL。因此 `valid_reason_v1` 明確檢查必填、禁填及適用的原因碼。例如 `PARTIAL + LIMIT_REACHED` 合法，`DENIED + LIMIT_REACHED` 和 `DENIED + NULL` 均拒絕。代碼集是版本化的內部契約，新增原因需同步調整相關約束與介面。

規則來源摘要格式為 `CORE-2/PG18-v2`。

## 領域與介面

|業務|資料表與契約|
|---|---|
|商品、投保、核保與收費|[商品](domains/catalog.sql)、[投保](domains/applications.sql)、[核保](domains/underwriting.sql)、[收費](domains/billing.sql)|
|保服、契變及再保|[保單](domains/policy_admin.sql)、[批改](domains/endorsements.sql)、[再保](domains/reinsurance.sql)|
|多標的、主附約和條件|[投保明細](domains/applications.sql)、[保障區段](domains/policy_admin.sql)、[理賠採信](domains/claims.sql)|
|雙時間軸及跨案重審|[查詢及操作流程](docs/temporal.md)、[本地歷史](domains/shared/history.sql)、[重審範圍](domains/claims.sql)|
|保障逆轉、補付及追回|[差額與銀行入帳](domains/finance.sql)|
|自負額與理算順序|[條款範例](docs/deductibles.md)、[選項](domains/shared/deductible_options.sql)、[核賠防護](domains/claims.sql)|
|跨域投遞|[領域間的投遞方向](docs/lifecycle.md)、[收送與去重](domains/shared/events.sql)|
|會員、聯合發單及存證|[會員治理](domains/membership.sql)、[外部發單對照](adapters/mutual.sql)、[外部證明](adapters/notary.sql)|
|理賠決策與重播|[資料字典](docs/claims.md)、[判準與重播](docs/replay.md)、[規則定義](docs/rules.md)、[理賠 SQL](domains/claims.sql)|

每個模組個別提交。同庫也可將各模組逐一安裝，分別指定擁有者。建庫前建立需要的登入角色。測試中的角色接線見 [boundaries.py](tests/boundaries.py)。正式服務不應持有 CREATE、表格所有權、超級使用者權限或控制觸發器的權限。

- 各 `<領域>_service` 只在本地讀取及追加指定資料。商品、理賠和財務的業務寫入者需依職務另外授權。核保轉審及契變核准分別使用 `underwriting_reviewer`、`endorsements_reviewer`。
- 各 `relay_<來源>_<目的>` 僅可讀取來源端指定檢視表並在目的端執行 deliver。角色名稱使用 schema 名，例如 `relay_policy_admin_claim`。跨庫可使用相同角色名稱和不同憑證，連線分開。投遞帳號是信任邊界，不能交給前端。
- `claims_<來源>_feed` 用於 catalog、directory、documents、policy_admin、clinical、registry 的識別、證據與規則投影。保服識別與效力事件都到達後才能登錄事故日保障。交易採 SERIALIZABLE。
- 追回核准用 `finance_recovery_reviewer`，實收入帳用 `finance_bank_feed`，回送理賠用 `relay_finance_claim`。詳見[停復效與差額結算](docs/temporal.md)。這些角色須在建庫前按需建立。
- 聯合發單簽署者各自取得 mutual schema 的 USAGE 及 `mutual.sign(uuid,text)` 的 EXECUTE。會員投票只需 membership schema 的 USAGE 與 votes 的 INSERT。兩者分開授權。

## BR-84 與 BR-85 的提交順序

每個啟用的範圍各用一個獨立登入帳號。角色由部署方建立，建庫腳本只向既有帳號授權。後建的帳號可用物件所有者重跑[理賠 SQL](domains/claims.sql)末段的 `do $grants$` 授權區塊。缺少對應簽核時拒絕提交。

|範圍與登入身分|業務鍵|資料庫重新比對的時點|
|---|---|---|
|RELEASE · `catalog_release_verifier`|rule_version_id|商品庫發布給付規則|
|RELEASE · `claims_release_verifier`|發布用 rule_version_id，撤回用 event_id|理賠端接收完整事件|
|RUN · `claims_run_verifier`|run_id|run_archives 封存|
|SPLIT · `claims_split_verifier`|allocation_decision_id|allocation_seals 封存|
|RESERVE · `claims_reserve_verifier`|batch_id|正向 reserve_rulings 核准|
|PAYMENT · `claims_payment_verifier`|instruction_id|payment_requests 提交|

1. 固定鍵和版本。發布先驗商品適用性、型別、跨給付依賴及實際編譯成品。給付規則必須綁定 CORE-2 模型。規則草稿寫入與提交均採 SERIALIZABLE。純計息版本另依既有計息發布與證據流程。
2. 獨立驗算者從可信來源取得輸入、重算並確認完整內容。欄位依 `rules.proposal85(rule_version_id, evidence_id, actor_ref)` 或 `claim.envelope84(scope, subject_id, header)` 的 JSONB 定義。RUN 的 header 是整列 run_archives，PAYMENT 提供 payee_ref，SPLIT 與 RESERVE 傳空物件。時間標準化為 UTC，金額用十進位數。驗算者不得直接照簽提交者提供的結果。需要同一交易先寫明細再封存的情境，驗算者應先從上游命令建構預期內容。參考 [請款範例](tests/postgres18.py)。
3. 商品端以 `catalog.approve84('RELEASE', rule_version_id, proposal)` 核准，再提交 `catalog.rule_release_events`。理賠驗算者另行核對 `catalog.outgoing.payload` 全文，確保條款與發布、撤回身分一致。理賠核准用完整事件作為 RELEASE 的預期內容。其餘範圍沿用本地 envelope。對應登入身分執行 `select claim.approve84(scope, subject_id, expected_jsonb)` 並提交。登入身分取自 session_user。共用資料庫登入再切換角色無法代簽。相同鍵與內容重送回到原核准，異文拒絕。錯誤或過期的預期內容須換新版本或命令鍵，禁止改寫舊核准。
4. 另一帳號開啟 SERIALIZABLE 交易，寫入業務資料並封存。資料庫自行組合實際內容，檢查核准、算術、外鍵及守恆。遇 40001、40P01 時整筆回滾並有限次重讀重試。結果未知先按原鍵查詢。
5. 應用系統以發布時的 artifact_ref 取回成品並驗證位元組摘要。run_archives.rule_hash 須等於該 sha256 十六進位值。來源摘要採 PG18-v1 的 JSONB 文字與固定排序，跨資料庫版本重編前須有相容性測試。模型或共同子模型發布後不可新增、修改、刪除或截斷，撤回只改變可選資格。

簽核紀錄綁定受控登入者與預期內容。資料庫無法替外部機構驗證文件真偽、保額來源、報價授權、編譯器或存放於外部的成品。資料庫登入授權不等同於跨機構的數位簽章。應於介接端完成簽章、時效、身分與重放檢查，並限制核准紀錄的查閱與保留期間。

## 金額與跨庫投遞

- [驗算測例](tests/reference/br84.py)採 NET-CAP-1。倍率上限依契約金額和最大倍率以 cap_scale 取整，作用於協調後淨額。不同順序的商品須定義其他版本，不能直接套用。比例採同順位最簡共同分母。
- FX-POSITIVE-1 適用於允許整單 HALF_UP、每個非零來源行須為正且限向下或向上取整的付款。先取下整與一單位的較大值，再按可增加行的小數餘額遞減分配。餘額相同時按已封存的 allocation_id 升序，同一分配內本金優先。來源鍵重建時要保留映射。三行 1、1、4 乘 0.7，付款精度 0，得到 1、1、2。沒有可行解就轉人工。
- 付款匯率最多六位小數，費用及準備金匯率最多十四位，不得先隱式取整。明細 UUIDv4 必須明示且只用於傳輸及追蹤。每次重試保留指示、冪等與明細鍵。
- 有採信契約的核定逐版送 `adjustment`，請款另送 `principal`。執行前確認決定、原幣本金、可付餘額及在途款，缺版或過期即拒絕。外部請款也要提供對應的理賠投影。利息及外幣實付分開核對。
- 整合服務只需 payment 的 USAGE 及 `payment.export84(uuid)` 的 EXECUTE。這是受信任的內部投遞帳號，對外 API 另做請款與租戶授權。請款表兼作待送來源。[財務驗收範例](tests/reference/finance_intake.py) 接收完整的十二欄資料列，以獨立連線原子寫入應付單、明細及 ACCEPTED。輸入來自驗證過的通道，UUID、帶時區時間、Decimal 須無損解碼。
- 回覆遺失可重送同一內容，順序不同仍回原回執。同鍵異文隔離，併發唯一衝突時回滾並重讀原單核對。逾時保留在途預占。收到明確失敗或撤單回覆才釋放。外部付款、訊息排程、重試與對帳作業由整合服務負責。

## 驗證與比較範圍

僅執行驗收時需要 Python 3.11+、PostgreSQL 18 的 initdb、pg_ctl。以一般 OS 使用者在本機執行，避免使用 Python 的 -O 選項。

```bash
python -m pip install -r tests/requirements.txt
python tests/data_only.py
python tests/verify.py
python tests/convergence.py
python tests/postgres18.py
python tests/boundaries.py
python tests/capabilities.py

# 選用本機 EVM 測試，不連公開鏈
npm install --prefix /tmp/insurance-evm --ignore-scripts solc@0.8.30 ethers@6.15.0 ganache@7.9.2
NODE_PATH=/tmp/insurance-evm/node_modules python tests/boundaries.py --evm
```

`verify.py` 使用 457 筆 Gherkin 規格檢查統一核心，另有 219 組 CHECK 真值案例。獨立的 `tests/convergence.py` 枚舉五案的 1,440 組到達順序和重審，逐案核對累計前額和淨額。`capabilities.py` 將五項能力的 32 種組合逐一安裝於 PG18 新庫。`postgres18.py` 驗證兩種能力組合的規則圖、金額、審批和財務。`boundaries.py` 讓相同業務流程在同庫、分庫各走一次，並比較外部映射安裝前後的欄位。加上 `--evm` 時編譯及部署本機合約，驗證聯合授權摘要與回執，另模擬失敗、未達終局與重組。

實庫測試建立僅監聽私有 Unix socket 的暫時叢集。跨域流程的出單、契變、保障確認、給付封存、分配、準備金、請款、財務撥款及再保核對使用一般登入者與啟用的防護。理賠中段部分案件、理算明細、既定核定和預占資料由測試管理員以 replica 模式在獨立交易載入。完整 457 案的端到端測試仍待補齊。新增的[自負額流程](tests/deductibles.py)從商品至理賠封存均使用一般登入與正常觸發器，包含跨案重算及兩個交易爭用同一順位。

小額網格採 2 或 3 行，每行 1 至 5、匯率 0.1 至 2.0、精度 0。兩種配置都逐一比對 SQL、Python 與獨立枚舉的最小絕對誤差解，另測小數精度 1 至 4。3,000 組中 2,601 組有解、399 組轉人工。16,000 次排列應保持業務行金額一致。

若要比較同業，建議以相同盲測案件、人工覆核量和硬體，比較更正後受影響給付的召回率、漏查金額、逐行重播一致率、錯付率、轉人工率、每案成本及 p99。這裡的合成反例只證明指定控制，尚無商用系統的同條件比較。
