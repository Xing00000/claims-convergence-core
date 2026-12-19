# 通用人身保險、財產保險與責任保險理賠模型 v0.1.9

PostgreSQL 18 · 本文件保留 v0.1.9 的設計推導與資料字典。舊版統計僅為歷史參考。請使用 [build_pg18.awk](build_pg18.awk) 組裝，實體資料表、授權和相依能力以[統一建庫說明](CAPABILITIES.md)為準。


[通用費用及分攤](#expense82) · [給付受領與反查](#recipients) · [實測後修訂](#retest) · [受益比例與請款](#rights-requests) · [本版修正與反證](#pc18) · [領域與選配](#domains17) · [最小化推導](#minimal16) · [收斂與反證](#audit15) · [理算、分配與付款](#money14) · [實際條款反推](#corpus13) · [保單、條款與保額](#contract12) · [多次認定與差額給付](#history11) · [保險專業詞彙](#terms) · [通用更新鎖](#locking) · [憑據串接](#evidence) · [保險標的](#subjects) · [給付範圍](#rules) · [組織與團險](#org) · [中英表名對照](#table-index) · [關係圖](#erd) · [逐欄字典](#fields) · [正規化](#fd) · [驗收案例](#checks) · [完整 DDL](#ddl)

[641 筆給付情境](tests/claims.feature) · [靜態驗證程式](tests/verify.py) · [歷次報告與條款來源](https://github.com/Xing00000/claims-convergence-core/tree/8ccc311a23135f1a666e01eac5b5c225a049d3f2/tests/v0_1_9)

## BR-84　計算與資料完整性

完整建庫請使用 [領域邊界與安裝指南](README.md)。核心內的 `claim.approvals84` 以 `(scope_code, subject_id)` 識別一次不可變驗算，保存預期內容 `expected`、資料庫登入身分 `verified_by` 及時間 `verified_at`。每個領域的驗算者與寫入者分離。發布與重播擴充在核心之後、首次發版之前安裝。

本文件是 v0.1.9 的 PostgreSQL 18 修訂草案。下文各項給付公式與金額反例由相應的服務驗收。SQL 比對獨立簽核、鍵、時序、版本及帳務守恆，並從契約或原始行交叉驗算倍率上限、比例、換匯與尾差。對帳加總、未付餘額與修訂差額供一致性檢查，不能當成新核賠的計算結果。參見[服務計算契約與算例](./claims_rule_definitions.md#service84)。

|權責服務|提交結果|資料庫拒絕條件|
|---|---|---|
|理算引擎|`claim_calculations.suggested_amount`、`run_award_bases.award_cap`、`run_expenses.converted_amount`、前項扣抵及利息明細|明細和調整不平、採用來源不符、契約倍率或換匯錯誤、超出上限或原幣分攤|
|權利分配|已通分比例、精度、各受益人權利額、抵押優先額|指定版本不符、分子總和錯誤、分配不平或超過未償額|
|準備金|`reserve_conversions.target_amount` 逐段目標幣金額|匯率證據缺漏、方向不一致或過帳不符|
|理賠請款|`payment_request_sources.line_amount` 每筆本金或利息的付款幣金額|漏行、錯誤來源、同幣預占不符或與整單總額不平|

服務先完成計算與覆核，再一次提交結果。每次重新試算使用新批次，調整後不可沿用舊的建議額。`run_archives.output_hash` 涵蓋建議額、費用換算、給付上限與明細。分配、準備金及請款分開保存其證據與原始結果，不得回填進已封存的理算。部署須限制各服務只寫其負責的表。上游報價真實性與條款適用性由獨立驗算者查證。服務無法驗證時不得送核。

新建庫採 PostgreSQL 18 支援中的修補版本。內部獨立 UUID 主鍵使用 `DEFAULT uuidv7()`。例如 `policies.policy_id`、`fact_changes.change_id`、`claim_calculations.run_id` 與 `claim_decisions.decision_id`。省略欄位或傳 DEFAULT 才會產生新鍵。歷程投影、子列先寫、匯入及重送須明確傳入原鍵。服務預先配發的內部識別也採 UUIDv7，既有識別不重編。`payment_instructions.instruction_id` 可由 `uuidv4()` 產生。請款服務送驗前須固定指示鍵及所有 `payment_request_sources.request_line_id`，後者限明示 UUIDv4。財務端的 `payables.request_id` 和 `payable_lines.request_line_id` 必須照收。外鍵、共用主鍵及複合主鍵不另發號。版本排序仍依生效及登錄時間。本次不強制變更歷史識別或建立期間互斥限制。

## BR-83　憑證、認列與停領的更正規則

1. `external_key` 由受理端依原件命名空間、字軌期別及票號正規化，同一原件跨通路沿用。無號憑證經人工判同後配穩定鍵。相同開立者與原件鍵不得另建憑證，含歷史版本。票面幣別更正須另審原件，禁止直接變更已建鍵的幣別。發票真偽、同業限制、正本資格及不同識別實為同一文件仍需權責服務判讀。
2. 每次理算以 `expense_item_id` 固定實際採用的申請項目，不得借用同一單元的其他項目。`run_expenses.recognized` 始終為憑證原幣。相同幣別四個換匯欄均空。異幣需完整登錄，證據在本批次且截止前收到。例 USD 100 乘 32 共 TWD 3200。由理算服務逐行取整後寫入 `converted_amount`，原幣與案件幣各自對帳。費用池以原幣核對。條款服務確認匯率日期、報價方向及精度，封存採用 UTC 截止日。付款換匯另計。
3. 分攤更正採同一原行的新序號，指向唯一未被取代的前版。零額僅限撤回。將 8000 調低為 7500 時，先以 7500 取代再改原行。新批次須重綁就醫、損失及證據。舊分攤仍供原批重播。核付前須處理同池仍有效的舊認列，涉及多案時先撤減再重核。服務以原行查找曾採用的批次並排入複查。
4. 立即撤銷唯一代理時追加 `suspended=true` 的空受領版本，必須有前版及原因。查最新版本表可辨識停領，權利人與未付本息不變。禁止沿用舊版新預占或送件。已送財務的指示須要求撤單並等待回報，停領本身不代表外部已取消。結清在途後再追加完整受領版本。
5. 受診物件採用指定診斷、量測或手術場次連到的就醫版本。必須是同一事故當事人、同一標的、獸醫類別且已採用物件證據。診斷與量測以 `care_encounter_id` 定位，手術沿用場次。就醫與損失模組須同時啟用。
6. 實付分攤指向損失時，同一申請項目須同時連到費用行、損失及審理單元，三條關係需在本次同一採用日存在。倉庫修理、車損及拖吊都不要求住院。

<a id="expense82"></a>

## BR-82　通用費用憑證與逐項認列

收據、發票、付款證明及明細清單的種類由共用的 `evidence_types` 管理。開立者可以是自然人或組織。車輛拖吊、喪葬、住宿和住院費共用同一套憑證與費用行。就醫類別由就醫事實提供。

[關係圖](#fig-16) · [欄位字典](#dict-16) · [鍵與相依](#nf-16) · [理算認列](#tbl-run_expenses) · [完整 DDL](#ddl)

```mermaid
flowchart TD
 E["多份原件與證據"] --> V["憑證版本與來源"]
 V --> D["費用憑證 expense_documents"]
 D --> L["原件費用行 expense_lines"]
 I["申請項目"] --> J["申請費用 item_expenses"]
 J --> L
 L --> S["原幣分攤 expense_allocations"]
 S -. "適用時" .-> M["就醫或其他專屬事實"]
 S --> R["各審理單元逐次認列 run_expenses"]
 R --> C["核賠決定"]
```

1. **建檔**　使用穩定的內部 `receipt_ref`，相同原件跨申請沿用原鍵。外部票號由來源系統與版本辨識，不能單獨作全域鍵。先登 `fact_changes` 和一至多筆 `change_sources`，再寫 `h_expense_documents`。同一來源可以佐證不同費用。`evidence.v_expense_evidence` 逐版逐份列出來源，用 `change_id` 取回理算時採用的版本。加總費用前先按費用行去重。受理服務查驗真偽與正規化識別，資料庫按開立者及原件識別判重。
2. **分攤**　原件每行只登一次 `line_amount`。申請項目透過 `item_expenses` 共用原行。按實際用途給行內序號 `split_no`，未拆分也登一筆。分攤總和不可超出原行。估價、已發生費用、已支付金額及條款認列額各有不同意義。證明實付的原件另連來源，不能用票面金額推定實付。
3. **就醫**　每筆分攤最多連一次就醫。同一行跨兩次住院時分兩筆，按各自金額連結。醫療商品要求逐筆就醫時，在 `rule_fact_inputs` 將 `expense_encounters` 設為不可缺。原件註記可保留供核對，未配對的行不能據此推定住院。一般費用無須建立就醫。停用 medical 保留通用費用、純實支及同池檢查。其他保險逐筆扣抵由 coordination 控制。
4. **理算**　以 `receipt_ref, line_no, split_no` 定位分攤。封存前在同一採用日綁定憑證、原行、申請行關聯與審理單元關聯的版本，同步保存採用證據。分攤金額是當次認列上限，同一契約費用池合併核對最新有效認列。不同池是否互抵由條款協調規則決定。依 BR-83 在原幣控額，逐分攤轉為案件幣核算。
5. **更正與移轉**　新增異動保留舊版，依 `run_fact_changes` 回放，透過 `v_impacted_units23` 清查已採用與關聯申請。分攤以新序號取代，先降分攤再降原行，依 BR-83 複核原採用案件。舊資料逐筆核實開立者、日期、原列金額、分攤和對應就醫。不得直接把舊自付額當作票面金額。這份 DDL 適用新建庫。

|反證案例|預期|
|---|---|
|停用醫療，喪葬費一行 30,000，兩項申請共用|可以逐項認列。同池 20,000 加 15,000 超額，應拒絕|
|一行 8,000 分兩段住院 5,000 與 3,000|各段獨立。第二段認列 3,001 應拒絕。就醫關聯未齊時禁止核付要求該關聯的商品|
|一張單附發票和付款證明|來源兩列、費用一行。憑證版本缺採用證據時拒絕封存|
|非醫療費用套用另一案件的申請行|審理單元與申請行不符，拒絕封存|
|更正原行後查舊決定|採用原版本，另列出需重審的單元，保留原決定及支付歷程|

通用版另有 [expense_losses　費用分攤與損失](#tbl-expense_losses) 及 [h_expense_losses　損失關聯歷程](#tbl-h_expense_losses)。車損、財物及責任損失共用一種關聯。要求損失的規則須指定 `expense_losses`，封存核對同一審理單元的損失及關聯版本。維修估價可作損失查證，實際修復費用才進入費用行。

<a id="recipients"></a>

## v0.1.9　給付受領與理賠明細

理賠人員可在請款前，按收款主體查到案件、審理單元、契約給付項次、核賠決定、權利人、期次、受領身分及未請款本息。改變代領人保留原受益權。財務庫沿用既有請款交換格式，不取得內部受領、事故或核賠資料。

[受領關係圖](#fig-24r) · [逐欄說明](#dict-24r) · [候選鍵](#nf-24r) · [理賠請款](#fig-26s) · [財務參考庫](#finance-reference)

```mermaid
flowchart TB
  A["核賠決定與給付項目"] --> B["權利人分配與給付期次"]
  B --> C["受領指定版本"]
  C --> D["有效版一至多筆，停領版零筆"]
  E["收款主體"] --> D
  F["監護、授權或其他憑證"] --> D
  B --> G["本息與扣項結算"]
  G --> H["理賠請款預占行"]
  D --> H
  H --> I["本金、利息請款明細"]
  I -. "對外明細鍵與受款代碼" .-> J["財務應付"]
```

### BR-81　核定受領人

1. 分配封存後，按 `allocation_id` 的期次與權利人建立受領指定。於同一 SERIALIZABLE 交易先寫 `benefit_recipients`，逐份寫 `recipient_evidence`，最後寫 `benefit_recipient_assignments` 封存。初版前版鍵留空，後續版本必須引用同一分配的最新版本並說明原因。原指派及付款只能追加。
2. 非停領版可有多位收款人，每人一列。本金和遲延利息按理賠幣分別核對當時未付餘額，分配比例只屬於受益權。SELF 本人必須等於受益人。GUARDIAN 法定代理、AGENT 授權代理、CREDITOR 債權人、OTHER 其他合法受領須與受益人不同且至少附一份認定時已收到的憑證。權責服務核實資格、授權範圍與有效期限。聯名票據的共同具名人仍依 BR-52 處理，不能重複計入受領額。
3. `instruction_lines.benefit_recipient_id` 必填。理賠預占時核對指定版本、分配鍵、付款指示收款主體、授權期限及該人可用本息。每張單只有一位主要受款人，多位受領人分單。同一人可以合併多筆不同權利人的給付。非本人受領的認定憑證是核心必備資料，選配 `collection_authorities` 可另記該次指示的補充授權。
4. 仍有在途款項時只允許停領，禁止重新指派。失敗或取消釋放預占，實付扣除已領金額。部分實付後換人只分配未付額。結算調整、舊版退匯或利息異動使本息不符時，`reconciled=false`，須重核餘額。舊版授權逾期後不得新請款，原付款回報仍按原行處理。付款到期、暫停及核准結算另依既有支付檢核。
5. `determined_at` 和 `submitted_at` 依 BR-79 由資料庫取時。隔離移轉角色使用來源時間，仍須核對請款當時的受領權限。上版資料移轉需取回原授權、指定時間及實付明細，補建當時的受領版本及逐行引用。未取得原始依據者列入人工核對。不得用今天的代理人或銀行帳戶反填歷史。第 6 節為新建庫 DDL。

### 依收款人查理賠明細

以收款人 `party_id` 代入 $1。查未請款前的明細使用第一個查詢。第二個查詢追溯已提出的請款，保留當次受領鍵。請款行可能拆成本金和利息，不可重複加總表頭或受領原額。

```postgresql
select policy_no, claim_id, review_unit_id, coverage_id, coverage_no, component_kind,
       benefit_ref, benefit_scheme, benefit_version, benefit_code, benefit_name, claim_decision_id, allocation_id,
       installment_no, beneficiary_id, payee_id, recipient_role, benefit_recipient_id,
       currency_code, principal_amount, interest_amount, principal_paid, interest_paid,
       principal_pending, interest_pending, principal_available, interest_available,
       reconciled, valid_until
from entitlement.v_recipient_benefits
where payee_id=$1 and is_current
order by claim_id, review_unit_id, installment_no, benefit_recipient_id;

select request_id, request_line_id, policy_no, claim_id, review_unit_id, coverage_no,
       benefit_ref, claim_decision_id, benefit_recipient_id, beneficiary_id, payee_id,
       benefit_scheme, benefit_version, benefit_code, benefit_name, component_code, currency_code, amount, state_code
from payment.v_payee_benefits
where payee_id=$1 and primary_name
order by submitted_at, request_line_id;
```

|反證|預期結果|
|---|---|
|未成年受益人甲應領身故 60 萬、意外身故 120 萬，皆由監護人乙代領，尚未請款|乙查到兩個給付項目共 180 萬，甲仍為兩項受益人。無監護憑證拒絕封存|
|同一分配 60 萬由乙領 40 萬、丙領 20 萬|乙請款 41 萬拒絕，即使整筆仍有 60 萬。兩人各依自己的受領鍵分單|
|乙已實付 15 萬後，由丁接手乙的剩餘權限|新版分配丁 25 萬、丙 20 萬。乙原實付仍指向舊版，舊鍵新請款拒絕|
|乙有 5 萬在途或同時兩人變更收款安排|先處理在途結果。兩筆換版只能有一個直接後繼。衝突後重讀與重試|
|本金 60 萬、利息 3,000，將全部填入本金|本息分別守恆，拒絕。部分付款或退匯按原受領鍵重算|
|同一人同時受領兩位受益人的給付|可合併請款，依受領鍵回查不同分配與受益人。僅聯名具名不得重複計額|



<a id="retest"></a>

## v0.1.7 實測後修訂與 v0.1.9 建置順序

本節補充 BR-06、22、54、55、70～73。以 `2a601fd` 的外部 PostgreSQL 16.16 實測報告為修正依據。舊版的 249 項既有測試及 172 項新測試通過，這些數字只描述舊版。下列調整改變資料寫入順序，適用空白庫。正式升級須另備來源對照、資料補登及切換程序。

|順序|規則|必須建立或核對的資料|
|---|---|---|
|1|BR-75 商品給付|每一 `benefit_rules` 版本發布前建立 [award_requirements](#tbl-award_requirements)，採信要求、上限形式及條款依據隨規則版凍結。變更另建規則版本|
|2|BR-77 收件及審理|先建案，案件第一事件 RECEIVED。建立審理單元後第一事件 OPENED。時間不得晚於理算、決定、分配。未結案仍可登錄其他中間狀態，結案與重開沿用既有檢查|
|3|BR-76 身故證據|同筆交易先寫 [death_finding_evidence](#tbl-death_finding_evidence) 後寫 [death_findings](#tbl-death_findings)，每次查證至少一份已收到的憑證，證據集隨即封存。更正或撤銷追加較晚查證|
|4|BR-78 額度|家庭 FAMILY 及團體 GROUP 先登實際成員、異動與資格證據，再按各採計日綁定 [run_memberships](#tbl-run_memberships)。保留款可先於立案建立，轉用前以 [hold_assignments](#tbl-hold_assignments) 指定審理單元|
|5|BR-79 理算|先提交來源，再以 SERIALIZABLE 建立理算。物化本次可見性，綁定事實、給付基礎、成員及憑證後才可封存。若觸發 40001，整筆交易重新讀取與重試|
|6|BR-75、76 核賠|封存前驗證給付依據，決定前驗算給付金額，封印前登錄採信的死亡及原因。拒賠可不採信死亡事實，有填仍須核對|
|7|BR-71 受益權|正額分配必填核定條件。偏離契約時需明確指出 [allocation_override_evidence](#tbl-allocation_override_evidence)，不得僅填原因。已付追收與同額更正另見下文|
|8|BR-81 受領|逐分配核定收款人、本息和代領依據。先確定[受領明細](#tbl-benefit_recipients)，再用受領明細鍵預占。|
|9|BR-74 請款|兩版共用[財務參考庫](#finance-reference)。請款核准、執行、實付及取消均由財務控制。理賠按對外事件序號核銷|

### 給付依據與死亡採信

- `MULTIPLE` 指定金額種類及最大倍率。封存前由 `run_award_bases` 選取本批次已綁定的給付條件。核定額不得大於同幣別契約基礎乘倍率。100 萬 × 1 不得核定 500 萬，100 萬 × 5 可進一步核對其他條件。規則服務負責驗證選到契約指定的金額層級、進位與給付公式。資料庫以 `cap_scale` 將契約基礎乘最大倍率取整後，比對 `award_cap`、建議額與核定額。
- `LIMIT` 必須有該項次及幣別的 NET 限額，逐帳戶檢查淨異動。`RULE` 僅用於無上述上限的給付，例如按事故次數議定的給付，需有條款依據。商品審核人員負責分類與覆核，不得以 RULE 作為缺資料的預設。無依據一律不得核定。
- `death_basis` 為 NONE、DEATH 或 ACCIDENTAL。標準 DEATH 及 ACC_DEATH 給付代碼另有最低檢核。其他商品代碼由商品版明訂。核准或部分核准須採用查證時間不晚於知識截止、同一承保人及本批事故的 CERTIFIED 或 DECLARED，來源須在 `run_evidence`。截至決定時已有後續查證就要重新取證，REPORTED 或 REVOKED 不得採用。
- 近因 PROXIMATE、促成 CONTRIBUTING、排除 EXCLUDED、不採信 NOT_ADOPTED 按原因逐筆記錄。意外身故須在同一事故至少一個採信近因，其他原因可排除。是否符合保單的意外定義由準則與核賠決定。查證後另有新資料，按人及事故找出既有採信並另案重審，舊決定不變。

### 限額、改判與移轉

- 每個 FAMILY／GROUP 的採計日，以同範圍和被保主體、當日有效且批次截止時已知的最後資格為準。同生效日按登錄時間取新版，退群追加 `eligible=false`。資格證據必須列入該次理算。若沒有適用成員、指錯群組或多綁版本，一律不得封存。群組識別、外部名冊真實性由契約服務核實。
- `POSTED` 僅供已有前次正額保留、已指派同一審理單元及同一限額帳戶的決定。指派及保留不得晚於理算截止，過帳不得早於決定。多筆轉入合計不可超過該決定正向異動。部分動用先調整保留數量再轉入。
- 同一核賠下有已付追收須用 RECOVERY，核賠改判仍用 REASSESSMENT。CORRECTION 須實際變更受益權、給付期次、核定條件或比例。僅改理由或重送原內容不產生新分配。更換順位或比例時，將採用的失權證明、放棄書或其他原件由分配證據再連到本次例外。授權人與證據效力由權責服務查證。

### 雙時間與可見性

`claim.as_of22` 供指定日期與登錄時間查詢。批次重播使用已封存的引用和 `claim.run_as_of79(run_id, day_on)`。建立理算當下記錄 PostgreSQL 交易快照與頂層交易鍵，排除當時尚未提交的其他交易，綁定、覆核、決定與病房核對採用相同條件。遲交版本仍進入影響分析。跨叢集還原不得將新庫的交易鍵套到舊快照，移轉時保留舊封存清單，重新建置新庫批次。

REISSUE 保留舊鍵供已封存外鍵使用。查現行資料以 `claim.v_projection_status` 的 CURRENT 連到型別歷程，SUPERSEDED、REVOKED、FUTURE 不能算現行。下例以主體為例，其他類型依同一異動鍵串接。

```postgresql
select h.party_id, h.party_kind, h.display_name
from claim.h_parties h join claim.v_projection_status s using(change_id)
where s.projection_status='CURRENT';
```

一般帳號登錄事實、契約指定、群組資格、規則版本及發布事件一律由伺服器取時。移轉限隔離空白庫，由 DBA 建立無登入的 `claims_history_import` 角色，僅短期授予受控匯入者 SET ROLE 及所需表權限。核實來源批號、雜湊、操作者與原始時區後，按來源提交順序分批重播。提供有限、非未來的原始 `recorded_at`。每批提交後比對原始筆數及版本清單，完成後撤銷角色成員資格與授權。未授權者不得藉自訂連線設定倒填。事實實際入庫時間另存於 `fact_transactions.ingested_at`，其餘移轉批號與稽核檔由移轉作業保存。

### BR-80　資料保護與索引

兩版在提交時核對 PERSON 與 persons 子表，ORG 不得有自然人列。主體及子表各自的型別歷程必須在同交易完成。全表清除由 BEFORE TRUNCATE 擋下，另須禁止業務帳號擁有資料表、停用觸發器或修改結構。檢視表依呼叫者權限讀取，部署時按角色授權。外鍵檢查採完整引用欄位作為索引前導欄位，已涵蓋者不重建。新增索引會提高寫入及儲存成本，上線前須按實際查詢計畫量測。

### 待實測反證

|情境|前置資料與驗收|
|---|---|
|四行請款|同一收款人、兩個審理單元分別核定身故 60 萬與意外身故 120 萬。各自完成分配、應付期限規則、文件齊備認定、付款期限及證據。分別寫入遲延利息計算與計息區段、授權、核定及結算調整，使用相同授權鍵，按累計差額入帳 3,000、6,000。先核准結算，兩筆分配各自核定同一收款人的本息，再引用兩個受領明細鍵以同一請款預占 603,000 與 1,206,000，利息欄各填 3,000 與 6,000。查兩端各四行合計 1,809,000，禁止直接繞過利息決定|
|改判後原單|先保存原單明細鍵、用途及金額。原 60 萬已付，同一人同一權利日重審改核 65 萬，引用原決定及原分配，按 REASSESSMENT 登錄累計權利 65 萬與相同期次義務，僅新增 5 萬給付及分配。新單 5 萬且原單逐鍵不變。另測同核賠未付重分與已付追收|
|併發|交易甲先寫事實更正但不提交，乙建立理算採用舊版並提交，再提交甲。乙後續封存、覆核仍採舊版，新理算可見更正，受影響清單能追到乙。另測取消與執行競爭、保留款重用|
|拒絕路徑|空事件、錯誤標的、遲到死亡證據、全數排除、無契約上限依據、錯誤群組、無變動更正、無關決定過帳、補寫已入帳平衡分錄、取消後付款、直接清空歷程都應失敗|



### 可重跑的驗收查詢

**理賠庫**　用已完成的四行請款識別代入 $1。檢查本息組合，不能只看合計。改判前後保留第二個查詢的排序結果，應逐欄相同，新的差額請款使用另一個鍵。查詢需要上表所列的真實流程資料。

```postgresql
select count(*)=4 and count(distinct request_line_id)=4
 and count(distinct (benefit_scheme, benefit_version, benefit_code))=2 and count(distinct payee_ref)=1
 and count(distinct currency_code)=1 and min(currency_code)='TWD'
 and sum(amount)=1809000 and min(requested_amount)=1809000
 and sum(amount) filter (where component_code='PRINCIPAL')=1800000
 and sum(amount) filter (where component_code='INTEREST')=9000
 and count(*) filter (where benefit_scheme='CORE' and benefit_version='1' and benefit_code='DEATH' and component_code='PRINCIPAL' and amount=600000)=1
 and count(*) filter (where benefit_scheme='CORE' and benefit_version='1' and benefit_code='DEATH' and component_code='INTEREST' and amount=3000)=1
 and count(*) filter (where benefit_scheme='CORE' and benefit_version='1' and benefit_code='ACC_DEATH' and component_code='PRINCIPAL' and amount=1200000)=1
 and count(*) filter (where benefit_scheme='CORE' and benefit_version='1' and benefit_code='ACC_DEATH' and component_code='INTEREST' and amount=6000)=1 as reconciled
from payment.v_request_export where request_id=$1;

select request_line_id,benefit_scheme, benefit_version, benefit_code,component_code,currency_code,amount
from payment.v_request_export where request_id=$1 order by request_line_id;
```

**獨立財務驗收庫**　以下交易以隨機鍵建立測試資料，最後回滾。任一負例未攔截、拒絕原因不符或正例失敗均應報錯。另需分兩條連線實測撤單與執行競爭。

[財務驗收交易](tests/finance_cases.sql)



<a id="rights-requests"></a>

## 契約指定、分配、請款與財務回報

適用新建庫。以下規則補充原有分配、付款及退匯章節。**有破壞性的寫入契約變更**。既有系統應先取得指定文件與認定依據，核對未結請款與外部交易鍵，再切換寫入端。不得從金額倒推歷史指定比例。

[契約指定圖](#fig-4s) · [分配比例圖](#fig-23s) · [受領關係圖](#fig-24r) · [請款圖](#fig-26s) · [獨立財務參考模型及 DDL](#finance-reference) · [理賠 DDL](#ddl)

```mermaid
flowchart TB
 subgraph C["理賠端"]
  A["契約指定版本與證據"] --> B["核定給付權利及分配比例"]
  R["封存核賠與理算金額"] --> B
  B --> S["按受益人及期次結算本金與利息"]
  S --> Q["受款人請款與餘額保留"]
  B --> H["核定收款人、身分與可領本息"]
  H --> Q
  T["付款回報、核銷與退匯對帳"]
 end
 subgraph F["獨立財務端"]
  P["應付單及給付用途明細"] --> D["財務核准、付款及入帳"]
 end
 Q -. "請款識別、受款代碼及逐項金額" .-> P
 D -. "事件序號及交易識別" .-> T
```

實線為本地作業，虛線為跨系統訊息。理賠庫的 `payment` 保留請款、預占與結果副本。`payment_instructions` 是理賠端的付款申請基礎，`instruction_lines` 是核准結算的預占明細，`payouts` 是收到的實付憑證。它們的外鍵只在理賠庫內有效。財務獨立管理應付、銀行帳戶、付款審批與總帳。兩庫無共用交易、跨庫外鍵或相互讀表需求。既有選配模組 `finance` 僅指理賠端匯率、抵銷等功能。

### BR-70　指定版本及適用範圍

一個範圍由險種或附約、給付項次與承保對象唯一定位，團險逐一適用。同一文件可連結多個範圍。以完整指定名單為版本，同交易先寫各順位成員及一份以上證據，最後寫表頭凍結。撤銷版保留證據且沒有成員。版本生效到下一生效日之前，同日更正取分配決定時已登錄的最後一版。採用封存批次的 `basis_on` 為判斷日，其他契約基準日須在商品導入前另行核定。固定額及優先額以該給付的理賠幣計。

### BR-71　核定分配

1. 每筆正額分配建立 `allocation_terms`，只在這筆依據上保存核定順位。有適用指定時必須綁定該版本，包括撤銷版。每位有正額的 `beneficiary_findings` 各有一筆 `beneficiary_shares`，失權、拋棄及純豁免不分正額。指定受益依據用 `DESIGNATED`，法定、自領等依據由權責服務核實。指定受益人、權利人、代領受款人及帳戶持有人各自識別。
2. 一次核定選一個順位。每順位用全員比例 PROPORTIONAL、全員均分 EQUAL，或固定額 FIXED、優先清償 PRIORITY 及至多一位餘額受領人 RESIDUAL。比例用正整數分子及分母，由服務化為最簡共同分母後寫入，分子合計須等於分母。超出整數欄位容量時轉人工，不得近似。均分毋須填比例。以最小幣別單位先向下取整，剩餘單位按餘數遞減、同餘數按受益人 UUID 遞增配置。若產生零額成員，須人工處理，不可默默刪除權利人。
3. 分配服務計算並驗證各人金額、精度及尾差。固定及優先給付由規則或人工先依證據認定可領金額，資料庫檢查原指定、分配總額、期次及差額。更換順位、成員、方法或偏離原指定須寫 `override_reason_code`，並將 `allocation_evidence` 中的例外依據逐份連至 `allocation_override_evidence`。授權、失權事由、清償順序及證據真實性由服務驗證。分配封存後只能另立新版。更正受益比例不必重建原核賠。
4. 受益人資格變動由保單介接服務按 `scope_id`、生效日及 `v_distribution_basis` 清查待重審分配，含原先沒有指定的案件。原分配沿用已綁定版本，禁止用新指定覆寫。

### BR-72　請款及受款人反查

依 [BR-81](#recipients) 先核定受領。請款時在同一 SERIALIZABLE 交易先建本地指示與逐筆引用受領明細的預占行，補齊適用的聯名及匯率資料，由服務先產生對外 UUIDv4 明細鍵，寫入 `payment_request_sources` 和各行 `line_amount`，最後寫 `payment_requests`。表頭沿用指示 UUID 作為對外 `request_id`，核對已寫入的請款來源鍵並產生 SUBMITTED。每個預占拆成非零本金 PRINCIPAL、遲延利息 INTEREST 各一行。給付項目取封存批次中採用的審理單元，付款用途不從診斷或匯款備註推測。補付另立新單，追回走追收流程，不輸出負的應付款。請款服務依 FX-POSITIVE-1 分攤尾差，同餘數按封存 allocation_id 升序、同一分配本金優先。沒有符合正額條件的解時轉人工，不可重抽鍵。

|角色|直接查詢入口|取得內容|
|---|---|---|
|請款前的理賠查詢|`entitlement.v_recipient_benefits` 依 `payee_id` 和 `is_current` 篩選|每位受領人可查各項給付、原受益人、核定本息、已付、預占和剩餘額。舊版另依受領鍵追查|
|請款後的理賠查詢|`payment.v_payee_benefits` 依 `payee_id` 篩選|本人、代領及聯名受款人的受益人、給付項目、款項性質、金額、最新狀態與來源分配鍵。聯名列不可跨人加總|
|整合服務|`payment.v_request_export` 依 `request_id` 讀整單|每個 `request_line_id` 一列。每單只取一次表頭金額。受款代碼由受款主檔核發，聯名時指向已驗證的整組收款安排|
|財務人員|財務本地 `finance.v_payee_purposes` 依 `payee_ref` 篩選|直接取得給付代碼、款項性質、幣別及逐行金額。給付名稱由雙方共用代碼表解讀，不需連回理賠|

受款代碼與本人或授權代領人、聯名名單及收款帳戶的對應由介接服務核驗。只送白名單欄位，排除內部案件鍵、受益人鍵、診斷、死因、審核意見及證據。給付代碼可能揭露敏感資訊，依財務職務限制查閱及匯出。

#### 受款人查詢範例

下列為參數化查詢，兩端各在自己的資料庫執行。理賠端的 `payee_id` 是內部主體鍵，財務端的 `payee_ref` 是收款安排代碼。查詢以每行金額為準。實付與否另看回報，退匯後的淨支出另依原交易對帳。

```postgresql
-- 理賠人員，可區分給付權利人與實際收款人
select request_id, request_line_id, claim_id, review_unit_id, benefit_recipient_id,
       primary_name, recipient_party_id, beneficiary_id, benefit_scheme, benefit_version, benefit_code, component_code,
       currency_code, amount, state_code
from payment.v_payee_benefits
where payee_id = $1
order by submitted_at desc, request_line_id;

-- 財務人員，可直接查到每筆請款的給付原因
select request_id, request_line_id, benefit_scheme, benefit_version, benefit_code, component_code,
       currency_code, amount, payment_ref, paid_on
from finance.v_payee_purposes
where payee_ref = $1
order by submitted_at desc, request_line_id;
```

|欄位來源及粒度|必要性|
|---|---|
|`entitlement.v_distribution_basis` 分配決定 × 理算基準日的封存審理單元|確定指定範圍及給付代碼。正額分配要求恰有一筆|
|`entitlement.v_recipient_items` 每筆受領明細一行|從保單、險種或附約、給付項目及核賠決定，查到每期受益人與實際收款人。保留已被取代的版本，歷史請款依原鍵取得|
|`entitlement.v_recipient_balances` 每筆受領明細一行|本金與利息各自扣除該明細的淨實付和在途款，整個受領版本再與同一分配核對|
|`entitlement.v_recipient_benefits` 每筆受領明細一行|整合給付來源與收款額度。查現行安排須加 `is_current`。金額只涵蓋該版，跨版本彙總實付時按原明細鍵逐筆計入|
|`payment.v_payee_benefits` 每個請款明細鍵與具名人一行|`payee_id` 是查詢的具名人。`recipient_party_id` 與 `recipient_role` 是該筆核定受領人及身分。統計金額只取 `primary_name` 為真的行|
|`payment.payment_request_lines` 每個請款明細鍵一行|由本地不可變預占及封存給付推得 `benefit_scheme`、`benefit_version`、`benefit_code`、`component_code`、`amount`，避免把可推導欄位再寫入來源表|
|`payment.payment_request_events` 每單每序號一行|合併狀態及回報識別。第 1 筆為理賠建立，無外部回報鍵|
|`finance.payable_lines` 財務收到的明細快照|一個給付代碼可以出現在不同請款及多個款項類別。財務獨立保存接收值，不接受改寫舊單|


### BR-73　回報與對帳

- 理賠端已提交的請款兼作待送清單。整合服務以同一 `request_id`、`idempotency_key`、明細鍵及內容重送，財務先比對整單，完全相同回覆原結果，同鍵異文隔離。未收到明確結果前保持預占，逾時查詢對方狀態。撤單請求須等財務確認 CANCELLED 才能釋放。
- 收到回報先驗來源、請款鍵、序號、幣別、金額及明細。先寫 `payment_events`，再寫 `payment_result_events`。本地序號 1 保留給 SUBMITTED，財務由 2 開始。SUBMITTED → ACCEPTED → PAID，付款前可 FAILED 或 CANCELLED。PAID 後可整筆 REVERSED 或逐次 RETURNED。失敗與取消需原因。回報亂序暫存重試，同鍵異文隔離，重複事件不重作金流。
- ACCEPTED、FAILED、CANCELLED 均沿用財務事件唯一鍵 `event_ref`。PAID、REVERSED、RETURNED 的 `result_ref` 分別使用全域唯一的 `payment_ref`、`reversal_ref`、`return_ref`。同交易寫實付及明細、沖銷或退匯及明細，提交時雙向核對。退匯依原請款明細鍵還原分配與本息。每單一次成功實付，部分支付先拆單，重付另立新單。日終按請款、明細、幣別與交易鍵核對預占、實付、退匯及待回報差異。傳輸、身分驗證、重試、外部入帳及對帳排程由整合服務負責。

### 反證與驗收預期

|測試|應有結果|
|---|---|
|100 萬按 3/5、2/5，寫成 50 萬、50 萬|總額雖相同，比例核對拒絕。60 萬、40 萬通過比例檢查|
|三人均分 100 元，精度 0|依鍵序分 34、33、33。比例和超過或不足 1 均拒絕|
|同保單身故給付及意外給付指定不同，或團險另一成員|錯用指定版本拒絕。順位遞補須留原因及依據|
|同一受款人收身故本金 60 萬、意外本金 120 萬、兩筆利息 3,000 及 6,000|財務單一受款查詢取得四行、兩個給付項目，合計 1,809,000。代領不得改受益人|
|改判後重送原請款、重複回報、先付後受理、撤單後實付、回報與憑證不同單|原行鍵與用途維持不變。重送不得再付，其餘異常不得入帳|
|單獨建財務庫或理賠庫|各自 DDL 不依賴另一庫。財務使用者無理賠庫權限亦可查給付用途|


<a id="terms"></a>

## 保險專業詞彙與適用範圍

**圖表導覽**　[流程總覽](#overview) · [契約與給付項目](#contract-map) · [分圖索引](#erd) · [欄位字典](#fields)

**詞彙基準 0.0.9，設計版 0.1.9**　兩版共用下表。讀取時先確定保險契約約定、法域與險種，再選對應概念。「模型」表示本系統為區分業務階段所採的名稱。詞典提供概念，資料表名稱及鍵由本模型定義。中文以台灣保險實務為主要讀者，個別法域規則不寫死在通用 DDL。

### 查證來源

|代號|來源及定位|採用範圍|
|---|---|---|
|N|[NAIC 保險辭典](https://content.naic.org/glossary-insurance-terms)，按下表英文詞頭查閱|美國保險術語。原文涵義隨險別而異|
|H|HealthCare.gov 保險詞彙 [Claim](https://www.healthcare.gov/glossary/claim/) 與 [Deductible](https://www.healthcare.gov/glossary/deductible/)|美國醫療保險的申請與費用分擔|
|T|台灣《保險法》[中文](https://law.moj.gov.tw/LawClass/LawAll.aspx?pcode=G0390002)及[英譯](https://law.moj.gov.tw/ENG/LawClass/LawAll.aspx?pcode=G0390002)，條號見下表|台灣法定角色、期限、代位及責任保險。適用時核對事故及契約當時有效版本|
|F|HL7 FHIR R4 4.0.1 [Claim.diagnosis](https://hl7.org/fhir/R4/claim-definitions.html#Claim.diagnosis)、[Claim.item](https://hl7.org/fhir/R4/claim-definitions.html#Claim.item)、[ClaimResponse.item.adjudication](https://hl7.org/fhir/R4/claimresponse-definitions.html#ClaimResponse.item.adjudication)|醫療交換格式中診斷、申請明細、審定結果、原因及金額的區別。此模型未宣告介接相容|
|W|[45 CFR §147.116(b)](https://www.law.cornell.edu/cfr/text/45/147.116) 及[加州保險局長照保險指南](https://www.insurance.ca.gov/01-consumers/105-type/95-guides/05-health/01-ltc/ltc-insurance.cfm) 的 Elimination Periods|用兩種商品情境辨識期間起算點與計日方式|

### 契約、事故及請求

|領域／適用|英文詞頭|模型中文|定義、舊稱與邊界|資料定位|依據|
|---|---|---|---|---|---|
|契約／共用|Insurance contract|保險契約|雙方權利義務。保單號碼識別契約文件，承保明細與條款記錄適用內容|policies|T §55、模型|
|契約／共用|Coverage|承保範圍|契約涵蓋的風險與條件。保單上的每筆投保明細稱承保項目，險種是分類|policy_coverages|N Policy Period、模型|
|契約／共用|Rider、Endorsement|附約、批單或附加條款|BASE 主約、RIDER 附約、ENDORSEMENT 契約變更或附加條款。先辨識是否增設給付或只修改條件|policy_coverages.component_kind、benefit_term_applications|N Rider、Endorsement，分類為模型約定|
|契約／共用|Benefit|保險給付項目|契約約定可請領的項目，與本次實際核給內容分開|coverage_benefits|模型|
|事實／共用|Reported incident|申報事故|收到的事件或疾病資料，尚待查明及判斷是否承保|incidents、diagnosis_versions|F、模型|
|事實／產險|Occurrence|條款約定的事故單位|依商品判斷是否合併事故。模型的 occurrence_ref 也可識別手術等審理事由|benefit_occurrences|N Occurrence、模型|
|風險／共用|Exposure|風險暴露|可能遭受損失的風險。舊表 `exposures` 實際保存的是理賠審理單元|本模型未另建風險暴露統計表|N Exposure|
|受理／共用|Claim|理賠請求|請求保險給付的行為。一份理賠申請可含多項請求，按保單受理後形成理賠案件|claim_submissions、submission_items、policy_claims|N Claim、H、模型|
|審查／共用|Claim review unit|理賠審理單元|一案內指向特定承保項目、給付項目、對象和事由，可單獨拒賠。下文簡稱審理單元|claim_review_units|模型|
|審查／共用|Benefit eligibility assessment|保險給付要件認定|以條款判準解讀醫療或損失事實。同一診斷可產生不同認定|benefit_eligibility_assessments|模型|
|審查／共用|Claim calculation|理賠理算|按已採信事實、規則及限額算出建議金額，含試算|claim_calculations|模型|
|審查／共用|Claim adjudication、claim decision|核賠、理賠決定|核賠是審核作業，理賠決定是其結果。核定可含核准、部分核准或拒賠。封存固定本次依據，仍可另版改判|claim_decisions、decision_seals|F、模型|
|損失／產險|Loss adjustment|損失理算|調查與估算受損程度。定損額以外還須考量承保、限額及自負額|通用版 decision_losses|N Adjuster、Loss，流程為模型約定|
|損失／損害填補型|Indemnity, Principle of|損害填補原則|依契約填補實際損失。定額給付另按約定金額計算|benefit_rules.expense_limited、run_expenses|N|
|費用／共用|Deductible|自負額|由契約約定自行負擔的金額。須區分金額與不給付期間|calculation_inputs、calculation_items|N、H|
|期間／團體健康險示例|Waiting period|等待期間|W 的團體健康計畫例指具資格後至保障生效前。疾病等待期間依個別契約定義|benefit_criteria|W、模型|
|期間／長照示例|Elimination period|給付免責期間|達給付資格後至開始給付前，可能也稱 waiting period。須辨別曆日或照護服務日|benefit_criteria、calculation_inputs|W|

### 關係人、給付與回收

|領域／適用|英文詞頭|模型中文|定義、舊稱與邊界|資料定位|依據|
|---|---|---|---|---|---|
|角色／共用|Insurer|保險人|承擔契約保險責任的組織|organizations、policy_roles|T §2|
|角色／共用|Proposer|要保人|台灣法英譯採 proposer，具有保險利益並申請訂約及負交付保費義務。外部 policyholder 需核對權利義務再映射|policy_roles|T §3|
|角色／共用|Insured|被保險人|契約承保的當事人，可與要保人相同。保險標的可另為財物或責任|policy_roles、benefit_subjects|N Insured、T §§4、55|
|角色／共用|Beneficiary|受益人|依約享有請求權者。候選人須經本次權利認定|beneficiary_designations、beneficiary_findings|N Beneficiary、T §5|
|角色／共用|Applicant、claimant|申請人、理賠請求人|送件人與主張請求權的人可不同。主張仍待審查|item_parties、review_unit_claimants|H、模型|
|角色／共用|Payee、authorized recipient|收款人、授權代領人|實際收款人與給付權利人分列，代領另附授權|benefit_recipients、recipient_evidence、payment_instructions|模型|
|責任保險／產險|Liability insurance|責任保險|被保險人對第三人的賠償責任與保險人的給付義務分開|通用版 subject_liabilities、liability_shares|T §90|
|給付／共用|Awarded benefit|核定給付內容|一次理賠決定核給的現金或保費豁免等履行方式|awarded_benefits|模型|
|給付／共用|Benefit obligation|保險給付義務|跨版識別同一項應履行事項。各版權利金額、期次及權利人分別保存|benefit_obligations、period_rights、benefit_allocations|模型|
|期限／共用|Claim deadline|理賠期限|區分審查與給付期限。實收、文件齊備、到期及起息是不同時點|claim_deadlines|T §34、模型|
|利息／共用|Default interest、late payment interest|遲延利息|舊稱延滯利息。T 英譯用 default interest。適用時須判斷歸責、日期與利率|late_interest_calculations、late_interest_decisions|T §34、模型|
|支付／共用|Payment approval、disbursement|核付、撥款|核付指付款授權，撥款指實際支付。加減款授權不涵蓋所有銀行付款核准|settlement_authorizations、payment_instructions、payouts|模型|
|準備金／共用|Loss reserve、case reserve|賠款準備金、個案賠款準備金|此處只記個案估列與異動，與壽險保單責任準備金分開|claim_reserve_lines、reserve_movements|N Loss Reserve、Policy Reserve，個案粒度為模型約定|
|回收／共用|Recovery、overpayment recovery|理賠回收、溢付追收|前者統稱各類回收，後者向溢領方追收。收款與分攤分列|claim_recoveries、recovery_receipts、recovery_applications|模型|
|回收／依適用法律|Subrogation|保險代位求償|保險人依法代位行使對第三人之請求權。台灣人壽保險受第 103 條限制|通用版 claim_recoveries|N Subrogation、T §§53、103|
|回收／產險|Salvage|殘值回收|損失後可回收的價值，實物稱殘餘物|通用版 claim_recoveries|N Salvage|
|回收／再保|Reinsurance recovery|再保攤回|依再保契約向再保險人攤回，與原被保險人請領分開|claim_recoveries，契約計算由來源系統保存|N Reinsurance、模型|

**台灣適用例**　《保險法》第 34 條區分交齊證明文件後的約定期限，與無約定時從接到通知起算的十五日。無約定時若通知早於齊件，應保存通知憑據並依通知日計算，不得直接將齊件日加十五天。現有 PAYMENT 期限需有齊備認定才可建立，齊備前應由期限服務監控並保留通知時點。是否因可歸責於保險人而發生遲延利息另行判斷。範例年率及其他市場的計日規則均不直接套用。


### 0.0.8 → 0.0.9 名稱對照

以下保留 0.0.9 的改名紀錄。0.0.10 僅校訂說明及圖表，沿用 0.0.9 的完整 DDL。全庫外鍵欄位 `exposure_id` 與原主鍵同步改為 `review_unit_id`，其餘業務欄位及列舉值保留。相關觸發器、索引與版本檢查函式依新名更新。既有資料庫須同步調整應用程式、函式中的表名判斷、報表與匯入對應。第 6 節為空白資料庫 建置腳本，本版沒有執行資料遷移。原先重複的 BR-22 已拆開，逐帳戶占用保留 BR-22，事實共用與逐項認定改用 BR-28。

|舊表名|新表名|業務名稱|
|---|---|---|
|`exposures`|`claim_review_units`|理賠審理單元|
|`item_exposures`|`item_review_units`|理賠請求與審理單元關聯|
|`exposure_claimants`|`review_unit_claimants`|理賠請求人|
|`exposure_events`|`review_unit_events`|審理單元狀態異動|
|`exposure_incidents`|`review_unit_incidents`|審理單元與申報事故關聯|
|`exposure_losses`|`review_unit_losses`|審理單元與損失關聯|
|`exposure_scopes`|`review_unit_scopes`|審理單元的限額歸屬|
|`decisions`|`claim_decisions`|理賠決定|
|`benefits`|`awarded_benefits`|核定給付內容|
|`obligations`|`benefit_obligations`|保險給付義務|
|`allocations`|`benefit_allocations`|給付權利人分配明細|
|`adjustments`|`settlement_adjustments`|給付結算調整|
|`calculation_runs`|`claim_calculations`|理賠理算|
|`contract_assessments`|`benefit_eligibility_assessments`|保險給付要件認定|
|`payment_deadlines`|`claim_deadlines`|理賠期限|
|`interest_calculations`|`late_interest_calculations`|遲延利息理算|
|`interest_decisions`|`late_interest_decisions`|遲延利息核定|
|`recoveries`|`claim_recoveries`|理賠回收|
|`reserve_lines`|`claim_reserve_lines`|個案賠款準備金明細|

<a id="rules"></a>

## 審查、付款與重審

**讀法**　以下金額是驗收資料。建庫只取第 6 節完整 DDL。兩版擇一。各項規則的日期、利率與文件要求由適用法域及條款決定。

### BR-25　重建當時看到的事實

同一診斷來源用穩定 fact_ref，確診日描述醫療事件，recorded_at 表示理賠系統得知該版的時點。病理報告更正時新增 diagnosis_versions，引用當版 diagnosis_sources。撤回使用 WITHDRAWN，其他醫院的平行意見另開來源。既有 diagnosis_evidence 保留基礎診斷的文件集合，判斷當時採用何版須查 assessment_diagnoses。服務確認來源鍵、病患與原件一致。手術及量測沿用已引用資料凍結與新紀錄流程。

同一判準可同時有不同意見。原認定經更正或撤銷後僅供追溯。病況演變的適用期間見 BR-29。每次理算在核定前寫 rule_conclusions，引用包含必要條件、任一符合、除外與判準結果的版本化評估紀錄。例外須先寫 decision_exceptions 並採用授權結果。資料庫查核結果一致性，授權權限與條款語義由規則服務驗證。候選手術重審沿用原鍵並追加 reviewed_at 及審查者，結案依截至當時的最新版本檢查。

### BR-26　先建期限，再核定

1. 每項審理單元分別建立 document_requirements。需求識別包括補件輪次。先列 MISSING，收到文件後追加 MET，接受替代件用 SUBSTITUTE，免附用 WAIVED 並連接核准依據。每版可引用多份證據。
2. completeness_assessments 以 assessed_at 截取各項要求當時最新結果。未齊備時 complete_on 留空，仍可建立 REVIEW 期限。條款允許無文件時由服務確認視為齊備日。PAYMENT 期限要求有齊備日。每次補件、撤回或更正應重判齊備及期限。主動追蹤採 v_current_deadlines，舊版不刪。行政審查期限若仍適用，在新快照重列。服務負責催辦及必要期限清單。
3. 收件、核定及受益人確認是不同事件。申請尚未核定或最後拒賠均可存期限。理賠決定已核准給付時，才把各受益人分配和期限一起交給 late_interest_calculations。每筆分配在結案前必須有獨立利息結論，無息也要寫零額。按時付清者可以截止於起息日前且沒有分段。其餘零息期間記載有依據的零率或停計。

### BR-27　義務及現金分開勾稽

每個審理單元 用 obligation_ref 識別可獨立改判的本金義務，首次建立 obligation_id 後跨版沿用。受益人及本金屬於本次決定的 period_rights。benefit_installments 表示本次應新增的履行期款，日期可變，同日可有不同義務。分配明細保留原 allocation_id。利息以該分配為計息單位，藉獨立核定版本、餘額與付款部分履行，避免另外複製保障、受益人和幣別。

- 指令行 reserved_amount 包含 interest_amount。純本金填零，純利息填全額。v_payment_parts 依原指令還原實付本金及利息，退匯按每筆 reversed_on 分別恢復本金與利息。不同義務可合併匯款。v_allocation_balance 分開保留 principal_available 及 interest_available，禁止任何一方超付。既有稅費及抵銷按本金側淨額處理，涉及利息扣繳的商品須另行配置分攤。
- 本金期款停止或取消時，只允許已授權、可用餘額足夠的純利息行繼續付款。原本金不因補息恢復。負利息改判造成實付超額時，interest_receivable 單獨列示，收回用 interest_returns。未收清不得結案。已結案先 ADMIN 重開。
- 多期本金合併追收時，每筆 recovery_receipts 與全部 recovery_applications 同交易提交。每個來源的原追收額扣除實收分攤與歷次沖銷才是 v_recovery_open.uncollected。無原付款的其他追償沿用既有流程。

### 反推驗收資料

|輸入情境|預期結果與檢查位置|
|---|---|
|A、B 共用診斷。B 等待期未滿，建議拒賠卻直接核准|review7 阻擋。合法例外須有事前授權。A 不變|
|1/05 齊備，1/20 到期，2/10 才核定|1/05 可存 PAYMENT，1/21 即可依 v_current_deadlines 查詢逾期，不需要 allocation|
|手術原排除，補證後歸入審理單元|追加 candidate_results，重審結案核對最新一筆|
|同日同人 A 從三萬降至兩萬，B 從兩萬升至三萬|按兩個 obligation_id 分別沖減或追收一萬、補付一萬。只入淨額零會失敗|
|本金十萬、已核息兩千，匯六萬含息兩千|實付本金五萬八千，後續本金上限四萬二千。純本金匯六萬時上限四萬|
|本金結清，尚無利息判斷|check_completion 阻擋。補零額結論或完成有息履行後再結案|
|已付利息兩千，改判一千五百|利息應收五百，本金不變。實收五百後應收歸零|
|七月追三萬、八月追兩萬，已收兩萬全歸七月|七月未收一萬、八月兩萬。撤銷八月只沖兩萬。若已收歸八月則不得再沖該來源，改判應補付兩萬|

**靜態驗證邊界**　資料庫檢查來源、區間與付款分拆上限。服務依契約重算利息、套用扣繳與捨入，驗證期限日曆、有效證據與規則授權。各例為預期行為，未執行交易測試。

## 0. 先分清事實、給付要件認定和給付決定

一份病理報告可以同時支持多個不同的條款結論。醫療分期留在原始診斷、量測與證據。契約分類由每個給付項目的判準決定。理賠員再綜合各判準作成核定。下表使用假設條款及金額，僅供驗收。

|同一診斷 D1|給付項目|採用的認定|本金核定|
|---|---|---|---|
|附約 A|初期癌症|A1 判為初期，A2 等待期通過|核准 100,000|
|附約 A|重度癌症|A3 未達重度定義|拒賠|
|附約 B|首次癌症|B1 符合首次，B2 等待期未滿|拒賠，保留 B1 符合的結論|
|附約 C|一次金|C1 符合舊版定義|核准 200,000|

B2 申訴改判時，新增 B2 認定與理算，沿用 B1，透過 prior_decision_id 串接原理賠決定。診斷 D1、A 和 C 全部維持原樣。待補件時保留未核定審理單元，不用拒賠代替。已確認的事實若更正，另存新來源版本並保留當時快照。

<a id="pc18"></a>
## v0.1.9　企業級邏輯資料模型定版

### 0.1.9　規則引擎整合文件

本版核心新增 BR-81 受領指定與請款核對。規則定義擴充至 15 張表，支援集合運算、子規則呼叫及批註覆寫。選用本核心後，可搭配[規則定義](./claims_rule_definitions.md)建立決策表與公式，另可搭配[執行來源及重播](./claims_rule_engine_review.md)保存理算依據。兩份擴充各自列出 DDL，不計入本檔表數。

本版以可回查的資料與規格檢查為驗收範圍。0.0.24 測試同筆數換錯版本，0.0.25 檢查契約與送達關係，0.0.26 補測沖正、改判及跨案追查。所有 DDL 用於空庫。舊資料沒有當時清單、授權或規則原件時須保留缺口，不能以今日資料回填當時判斷。

### 沿用 v0.1.5 條款反證的修正與回歸

**僅用於空庫建置。** 已有資料先核實每筆手術的原場次與部位、銀行退匯單、他保分攤及採用關係。無法證實的舊版應列為缺件，不能把今天的部位或歸屬套回舊決定。

|反證|更新後的寫入順序與查核|
|---|---|
|D1　首次他保給付|先登外部給付與憑證，按收據行登 other_payment_expenses。以 OTHER 和 payment_id 查 v_impacted_units23，涵蓋曾引用該費用的理算、申請行及其下游，未命中則查 v_unrouted23。部分命中仍須核對未配對行。由 [other_payment_reviews](#tbl-other_payment_reviews) 連回原決定。與 CHANGE 同時存在時 v_review_deltas22 仍每次複查一列。|
|D2　同一手術更正|同一交易先寫 fact_changes、change_sources，再按 change_id 寫 procedure_encounters 及 procedure_sites，最後寫 h_procedures。延後外鍵檢查到提交，版本完成後禁止補行。每版寫完整部位集合。原 procedure_id 不變，從 run_fact_changes 回查當次版本。修正場次或撤除側別都須另建版本。|
|D3　部分退匯|原付款保留。部分退匯只重開涉及的審理單元，未退回的其他分配不重開。整筆退匯可沿用 payout_reversals。逐次則同交易寫 [payment_returns](#tbl-payment_returns) 與 payment_return_lines，每次使用不同銀行憑證。兩途徑互斥。v_payment_parts 的一筆付款分配現在可能有多行，歷史查詢按實付日與各次退回日切分，當前淨額只加總 reversed_on 為空者。RETURN 以 return_id 追查受影響項目及利息。|
|D4　同費用扣抵|先登 run_expenses 與 run_other_payments，再寫 [run_payment_expenses](#tbl-run_payment_expenses)。兩端以同一收據行連接，按分攤保存收據原幣、他保原幣及案件幣。封存核對各幣上限及合計。同幣必須相等，異幣匯率、精度與換算仍須核實採用的匯兌證據。非費用型給付且沒有費用列時不要求虛構收據。|
|D5　非人身受診標的|啟用 medical 與 loss。就醫類別 VETERINARY 須先登 change_sources 及 [encounter_objects](#tbl-encounter_objects)，再寫 h_medical_encounters。標的取自 subject_properties。更正後以新舊版本找回原採用案和新標的候選。封存時核對就醫歸屬及審理單元，不能以同一飼主作為合併依據。|
|D6　抵押權優先|啟用 loss，理算前登 [mortgage_rules](#tbl-mortgage_rules) 的時區與兩種期限。每一登錄債權依分配版登 priority_settlements 與 mortgage_findings，清償完畢或不適用的債權按證據核定餘額。核對嚴格先後順位，保費未清時須在通知後約定期限內代繳才有優先額。重分配前先釐清舊版在途款。清償後用 mortgage_proofs 留證，v_mortgage_proof_status15 提供付款日、證明期限日數及收件時刻，由抵押權服務判斷期限與遲交。此規則限逐順位且無同順位比例分攤的商品。|

抵押代繳日期有誤時建立新的 allocation_decisions，指出 prior_allocation_decision_id，重登該版完整資格與分配。保留原實付。調整權利、追收與未付款分別處理。此檢核以登錄標的、抵押債權及證明真實為前提，外部清冊缺漏須另核對。

#### 條款情境與預期

[條款快照](https://github.com/Xing00000/Arcpoise/tree/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources)。編號 R01 至 R12 是此次反證順序。下列 Python 可獨立核對預期值，資料庫條件另以表鍵、觸發器與檢視表靜態檢查。未實際執行資料庫。

[測試範例 · regression](tests/examples/regression.py)

R06 仍須依契約核對應終止保障清冊，部分退匯不當然恢復契約效力。R09 的工作曆版本、R10 的報廢與回勘原件仍由外部權威提供。此處只檢查預期結果，未將其視為資料庫已完整驗證的條件。

### 0.1.1　逐表必要性與正規化

[中英索引](#table-index) 依流程列出責任、反證、移除風險、可推導性及直接外鍵引用數。引用數按相異子表計算，排除自參照。零引用仍可能是封存、查核或對外付款的終點。點選表名查必要欄位，再按章號對照[候選鍵與非主屬性](#normal)。

|檢核|判定方式|足以推翻設計的例子|
|---|---|---|
|3NF|每個非平凡函數相依的決定項是超鍵，或右側是主屬性。複合鍵另查部分相依。|若住院段可直接決定醫療機構，重複在病房明細存機構會引入相依。|
|BCNF|每個非平凡決定項都須是超鍵。單欄代理鍵仍須查業務決定項。可空唯一欄位須另查適用條件。|證件號可能重複，不能宣告它單獨決定主體。|
|4NF|逐列核對粒度。涉及多個父表時核對每個配對是否有獨立意義。非平凡多值相依的決定項須為超鍵。|一事故兩原因、三份文件不代表六筆證明關係。只保存有依據的連結。|

歷史版本與現況共存時，現況供外鍵與日常讀取，重建業務值不還原當時鎖號。歷史與核賠採用清單仍須保存。索引檢核以宣告鍵及現有業務規則為界，未宣告的函數相依與多值相依仍需領域驗證。

### 0.1.2　流程與時間反證

以實際發生時點排序。同一串流允許同時點，以連續序號定序。案件、單元及付款事件拒收無限時間。歷史補登應先還原事件順序。

|給定條件|嘗試|預期與原因|
|---|---|---|
|案件 09:00 開立、11:00 重開|單元事件 10:59|拒絕。單元不得早於本輪案件起點。|
|最後單元事件 14:00|案件 13:59 結案|拒絕。案件結案須涵蓋全部已登錄單元事件。|
|本金重審 15:00|沿用 15:00 決定結案|拒絕。跨串流同時點無先後證據，要求較晚的新決定。行政重開仍可沿用。|
|付款序號 1 在 16:00|序號 2 在 15:59|拒絕。序號正確仍不能倒填。|

此處約束作業事件，診斷、事故和條款的業務生效日可早於建案日。

### 0.1.3　改判、守恆與跨案影響

`v_review_deltas22` 只計同一複查的現金權利變動。所有 `REVISED` 結果均須有直接接續原決定的取代決定，於開案後或同時決定、結案前或同時封存。非申覆案件也不得掛入別案決定。拒賠改核給 100 為 +100，反向為 −100。沒有取代決定或缺乏可比金額時留空。

同幣別、無抵銷及利息的範例中，核給 100 分為甲 60、乙 40。甲單筆收到 60 後分次退回 15、5，乙收到 40。改判為 70，重分甲 42、乙 28。甲尚欠 2，乙溢付 12。合計溢付淨額 10 不能取代兩筆處置。追收須另立依據。延滯利息依項目與期間另算，不能併入本金差額。

事故更正命中 A，A 與 B 共用限額，B 與 C 共用自負額，D 採用 C 的既往給付。應列 A、B、C、D，排除無關 E。僅更正 D 時不得沿既往給付反向波及 C。候選清單供複查，原決定與已付紀錄均不改寫。

### 0.1.4　查詢簡化與效能風險

- `v_unit_edges23` 對同一限額或自負額群組只保留每個成員往返中繼點的邊。中繼點不代表先後或歸責。任兩成員最多經兩步互達，因此遞迴候選集合相同。**直接鄰接列與跳數已改變**。查實際共用關係仍須核對帳戶和自負額原始鍵。單群 10,000 個相異單元的有向邊從 99,990,000 降至 19,998，這是邊數推算。
- `as_of22` 先取已知且生效版本的前身，再遞迴排除全部祖先。`visible_fact15` 只檢查指定版本與後續鏈。中途即使有尚未生效的版本，仍須查更晚登錄、追溯生效的更正。撤銷仍占版本位置，採用時另排除。
- 增加既往核賠來源反查及主體證件、就醫、病房分段三個歷史鍵索引。保留指示及實付兩層明細，避免將銀行結果推定為原始指示。沒有新增業務表或欄位。
- 上線前應量測長版本鏈、巨型團險、關聯保單與同時結案的查詢計畫、暫存量、鎖等待及寫入成本。關聯保單仍可能大量展開，完整異動路徑查詢仍可能隨版本鏈長度平方成長。

### 0.1.5　定版驗收

本次同版勘誤更新實體、欄位、鍵、歷史採用關係與財務分層。前四節為同一版的審查歷程。既有資料移轉前先找出倒序事件、同時點重審與決定、未封存或跨案取代的複查，保留原件並交人工釐清。變更直接讀取 `v_unit_edges23` 的用戶端，使其按可達集合查詢。

下列 Python 規格可獨立執行。以五個單元枚舉兩種群組的全部成員組合及每個起點，對照完整配對與簡化後的可達集合。另以四版事實逐一枚舉查詢時點可見的版本組合，檢查回溯更正。這些規格驗證邏輯，資料庫的交易隔離、實際權限、執行計畫及外部原件完整性仍須另驗。

[測試範例 · release](tests/examples/release.py)

### 公開證據比較

|基準|公開可核對的能力|本版可查驗的差異與限制|
|---|---|---|
|[OMG P&C 1.0](https://www.omg.org/spec/PC/1.0/PDF) 第 8.3 至 8.7 節|產險概念、屬性及關係|本版增加理算輸入集合摘要、可執行的重算比對與遞迴複查查詢。概念模型不規範實際執行效能。未驗證全量無損交換。|
|[Guidewire ClaimCenter](https://docs.guidewire.com/cloud/cc/202411/cloudapibf/cloudAPI/topics/141-Framework/08_history-events/c_history-events.html)|案件事件時間、類型及操作人|可查明採用版本及重算結果。事件 API 未揭露完整內部實作。未核實保單仍在受理端，正式立案須有保單。|
|[Duck Creek Claims](https://www.duckcreek.com/product/claims-management-software/)|分流及支付稽核|保留決定、授權與付款依據。尚無自動分流成效及併發實測。|
|[FINEOS Claims](https://www.fineos.com/adminsuite/claims-management-software/)|失能與缺勤管理整合|支援團險、失能評估與分期。薪資及請假系統的端到端互通待驗證。|

公開資料未提供相同輸入與執行條件，未排名。驗收重點是原件遭替換時拒絕重播、覆核前排除錯版、候選可查回原案及尚未立項的給付。正式部署須以同一批授權案例核對精確率、漏查、重現一致率及查詢成本。

### 本版反證與寫入規則

**BR-60　送達。** 同一家庭共用電話，甲允許寄送決定，乙已撤回。僅憑電話或主體資料不能證明送達權。依 [聯絡點與偏好](#fig-2c) 的主體、端點及 DECISION 用途取發送時已知且已生效的最後授權，撤回後不得回退。每次[通知途徑](#fig-21n)保留實際發送時刻，不取代原通知憑據。偏好不授權。派送服務須在發送前獨立驗權並核對語言、通道及合法依據。此處登錄後驗證，不能攔截外部已發出的訊息。

**BR-61　[契約間關係](#fig-3r)。** 舊契約終止並轉換至新契約時，不能由兩張保單各自的附約反推轉換關係。policy_relationships 逐次追加，不改保單識別。v_related_policies25 為雙向歷史候選閉包，含自己、撤回及間接關聯，不推定保障有效。核賠按原方向與關係種類，以有效及登錄時間雙截止取末筆再判定 is_active。新舊有關係但無理賠案件，也要列入保障探索。聯絡與契約關係對應 OMG Communication Identity、Party Communication、Party Preference 及 Policy Relationship 的理賠用途。

**BR-62　[地點與風險評估](#fig-9g)。** 標的事故時位於甲地，查勘報告卻屬乙地，只有外部地點字串無法核對。Geographic Location、Location Address 與 Place Assessment 分別由地點版本、郵遞端點及場所評估表示。區域可無門牌。先建上級，再掛地點與地址。run_place_assessments 必須引用同地點、同理算已採位置及已知證據。PLACE 按 assessment_ref 反查採用該位置的單元。地理區域邊界及國別地址細節由原件保存，不宣稱可無損匯出。

**BR-63　原始集合核對。** 每類由獨立來源輸出清單並簽署，依 UUID 與業務日升序，每組以小寫標準 UUID、@、業務日距 2000-01-01 的有號整數日差串接，組間用半形逗號。UTF-8 取 SHA-256 小寫十六進位。USED 必有非空集合，其他狀態的 expected_hash 留空。不得從待驗資料反向製造預期值。重算報告不得早於核賠封存，原件收件時間不得早於重算時刻。報告輸出一致仍須查實原決定與例外核准。

**BR-64　跨案及付款異動。** REVERSAL 用原付款指示鍵追查一筆退匯的全部分配，REVISION 用新核賠決定鍵，OTHER 用他保首報或更正版本鍵，RETURN 用逐次退匯鍵，HOLD 用限額保留鍵。逐事件查 v_impacted_units23、v_interest_review23 及 v_candidates23。退匯後曾付款仍為真，先重算未付本金及利息，禁止按歷史付款總額再次撥款。保留異動須按同一鍵重查，不能依首次處理紀錄跳過後續異動。循環關係按事件與單元去重。沒有候選須覆查來源是否漏列。外部資料缺失及部分命中仍需人工核對。

### 原理算重現與跨項複查

**BR-57　[規則需求](#fig-6r)與[理算清單](#fig-19r)。** 每個規則版本在首次理算前列明所有會讀取的現況類別，必含 claim_review_units。允許缺件須由商品規則明訂。先寫 run_evidence、run_fact_changes 及 run_fact_checks，再寫 run_archives，最後才可覆核或核賠。封存後不可追加理算輸入，另案例外核准沿用獨立決策歷程。每類逐一比對，USED 的摘要按確切版本與適用日配對計算。ABSENT 代表查無資料，EXCLUDED 代表查得但排除，均須理由及當時查核清單，清單逐筆列出來源、查詢範圍及排除依據。允許缺件僅容許記錄該狀態，能否給付仍依條款判斷。

住院規則聲明 ward_segments 時須列出所採事件群組就診及各採用就診在該業務日已知的完整病房區段。區段納入重現資料後，再按保障期間篩選計費部分。服務須獨立從原始證據產生預期清單，核對內容及歸屬。資料庫能阻擋漏類、集合不符及已列就診漏段，無法辨識規則與來源清單共同漏列的事實。

**BR-58　[重算驗證](#fig-27r)。** 執行端在核賠前將原引擎映像與依賴、規則包、規範化輸入、原理算輸出分別以 SHA-256 留存於不可變物件庫。輸入包括時間截止、版本清單、原始憑據摘要、契約、歷史額度與自負額餘額、人工調整、日曆、時區、幣別、精度及外部查詢結果。輸出包含逐步計算、捨入及各項金額。重播禁止重新查現況，驗證器將原封存決定與重算報告分別留存。v_replay23 的 MATCH 表示理算輸出摘要一致，人工裁量、決定理由及付款仍由原始封存紀錄查證。報告由可信驗證服務簽署，資料庫未驗簽。缺原件或執行失敗記空摘要並停止自動改判。

以下函式接收可信儲存端按摘要載入的位元組與隔離執行器。載入器須檢查讀取權限，執行器只允許核准的映像與規則，錯誤須由呼叫端留下驗證報告。

[測試範例 · replay](tests/examples/replay.py)

**BR-59　影響候選。** 以 kind 及 event_id 一起查詢。CHANGE、DIAGNOSIS、INCIDENT 沿用原鍵。TERM 指承保條件，CLAUSE 指實際條款適用，ENROLLMENT 指加保，IDENTITY 指身分資料項，EVIDENCE 指憑據，COMPLETENESS 與 DEADLINE 分別指齊備及期限認定。

|查詢|用途與限制|
|---|---|
|v_unit_edges23|共用限額 L 與自負額 D 以群組內最小 UUID 為中繼點雙向追蹤，前項給付 PRIOR 單向追蹤。按單元遞迴去重，容許同帳戶不同日期被保守列入。|
|v_party_coverages23、v_policy_seeds23|從主體、識別歷程、團險及醫療來源尋找可能保單。相同證號只列候選，不合併身分。|
|v_impacted_units23、v_impacted_decisions22|含未決單元、拒賠、歷次核定及下游。缺件或排除後收到同類異動且找不到保單時跨案擴查。結果僅供候選，按版本、時間及證據另核實。|
|v_candidates23|從保單列出險種、附約下所有給付。案件或審理單元可空，已有同名項目也要重查是否新增事故或給付次數。無權據不得自動立案。|
|v_interest_review23|逐單元重查原齊備日、期限及利息。即使本金不變也須核對，缺期限或利息保留空列。不得把不同事件或歷次核定相加。|
|v_unrouted23|上述事件沒有任何候選時交人工核對，包含正常無關的來源。部分命中仍須核對外部契約與未建檔身分。|

先過濾事件再按單元、原決定及給付範圍去重。驗收例為年度限額 100 萬，A 從 80 改為 40 萬，B 可由 20 增至 60 萬，補償 B 差額的 C 由 40 減至零。A 與 B 只共用帳戶，B 與 C 只連前項給付，三項都須列入。先驗證原計算，再按契約順序另開理算、複查及差額流程。新增候選及重算不直接發款或追收。沿用空庫 DDL，舊版缺少原件不得事後以現值補造。

以下為跨案反證的獨立規格，金額單位為萬元。即使 B 原先未用盡其請求額，也要重查 C。

[測試範例 · impact](tests/examples/impact.py)

### 可重算的靜態驗收

以下對應[條款案例](#accept13)的明列假設，金額以整數單位表示。費用試算假設可給付且他保可扣抵，除外與例外須先判定。比較採兩種推導，保留失敗時的輸入。計數單位是參數組合，同一公式的變化不重複計為獨立業務條款。

[測試範例 · contracts](tests/examples/contracts.py)

### 異動後的金額與時間反證

以下以交易已確認、全額退匯、無其他抵銷為前提。逐筆重算與每日彙總相互比對。已付後退匯當日重新出現未付額。是否補息另查起息日、停止期間與契約。範例以整數金額及固定順序驗證，不涵蓋實際鎖競爭。

[測試範例 · changes](tests/examples/changes.py)

### 事實更正、版本採用與影響分析

**BR-54　[異動](#fig-2h)與現況分離。** 每個 h_ 表保存其對應實體每次完整的強型別內容。原表供既有查詢、外鍵及業務檢核使用，僅投影最近登錄的內容。保單、案件、憑據來源及憑據類型不建立這套歷程。保單號碼與條款版本維持原規則。診斷與事故認定沿用 diagnosis_versions 及 incident_revisions。財務更正仍須另立差額或沖正。

|順序|SERIALIZABLE 交易內的操作與拒絕條件|
|---|---|
|一|先寫 fact_changes，entity_name 填原表名。ASSERT 初登無前版。其餘指定唯一前版，禁止分叉。登錄時間由資料庫覆寫，actor_ref 應由身分驗證服務提供。|
|二|同交易寫 change_sources。除初登外至少一份依據，不能晚於異動。內容寫入後禁止補掛。|
|三|再寫同鍵 h_ 明細。CORRECT 保持原主鍵，REISSUE 用於同一事實換發新鍵，例如已引用的量測改由新評估鍵重發。新一次實際評估應另行 ASSERT。舊列保留外鍵，業務讀取依 BR-79 的 v_projection_status 取 CURRENT。|
|四|關聯按完整欄位 REVOKE 或 RESTORE，不可覆寫。改掛先撤舊再建新。歷程永不刪除，撤銷僅移除現況投影。已凍結的審理範圍改開替代單元，已分攤收據另發新憑證及分攤，維持舊外鍵。|
|五|資料庫檢查前版、內容類別、現況規則及完整性。衝突整筆回滾，重新讀取後重試。一般服務禁止建觸發器、停用約束、TRUNCATE 及直接變更投影。觸發深度防誤寫，權限另由部署控管。|

**BR-55　[雙時間與採用](#fig-19h)。** claim.as_of22(業務日, 知識截止) 每條鏈取兩個截止點都符合的最後一版，REVOKE 表示當時已撤銷，取有效清單須在選版後排除。effective_on 是這次異動開始影響的日期，更正原有錯誤須追溯至受影響的最早日期。若更動起日涉及多個原有效區段，逐段補登。住院起訖等事實期間仍依內容欄位判斷。一般登錄由伺服器取時。另以 BR-79 保存理算時的交易可見性。精確重現以已封存的引用為準。

先登 run_evidence，再以 run_fact_changes 逐項固定已採用的異動與適用日。首次覆核或決定後禁止追加。授權與核賠必查單元及基準日有效的單元求償人、事故、到期事件和申請配對。費用須能在同一採用日查得憑證、費用行、申請關聯及適用的就醫或損失配對。採用量測或處置須有對應版本。其他依條款選取的身分、病房、標的及間接來源由服務列足，禁止用今天的投影重播。

**BR-56　[影響分析](#fig-27h)。** claim.v_impacted_decisions22 由異動反查採用各前版的核賠，再沿 calculation_prior_awards 遞迴查找引用原決定的下游項目。診斷及事故新版本也列出候選。未曾被舊案採用的新證據由承辦人登錄 change_scopes，納入當時尚未知悉的舊理算。清單供複查，包含被取代與未封存決定。ever_paid 表示曾有實付行，沖正後仍為真。

CHANGE 候選經 review_cases、review_decisions、change_reviews 交辦，診斷及事故沿用 review_evidence。重審另建理算及決定，利息逐項重算。claim.v_review_deltas22 每次異動複查一列，取代決定減原決定的現金權利，拒賠按零計，其餘缺金額或無取代決定保留空值。應付與溢付另查 v_allocation_balance、退匯及抵銷，負差額須另審追收權。相同決定涉及多次複查不可累加差額。

### 靜態驗收案例

- 1 月 10 日登錄住院 5 日，20 日追溯更正為 8 日。15 日理算仍採 5 日，25 日可採 8 日。每日 1,000 元時權利差額為 3,000 元。原付款保留。
- 收據從甲院改掛乙院，先撤甲再建乙。撤甲須列原配對，不能以乙的鍵撤甲。撤銷空窗無有效配對。原分攤及核定的歷史關聯保留。
- 同一事實兩次更正，直接採用原版的 A 及引用 A 的 B 都要列入。兩個項目共用的原始證據不代表兩者必然改判。兩次更正合併複查仍只計一次差額。
- 空庫建置。舊版缺少前值時依原始憑據重建可證明的版本，無依據的舊案保留原快照並標註缺口，不偽造登錄時刻。歷史回灌須另設受控移轉程序。

以下規格可獨立驗證，版本順序依登錄時間，撤銷後不回退至已失效的舊版。

[測試範例 · as_of](tests/examples/as_of.py)

### 聯名付款、準備金送核與歷史重現

**BR-51　求償日期反證。** 同一求償在 1 月 3 日及 9 日有兩筆 DEMAND，兩筆均已知。只採後者不得授權。兩筆都有效時最早日是 3 日。若 3 日那筆代理權無效，先採有效行為，再以 run_act_exclusions 連結本次 run_evidence 及理由，最早日才可改為 9 日。全排除仍不符合必備條件。NOTICE、RECEIPT 分開核對。

claim.v_act_candidates21 以單元已列求償為界，納入規則要求或同筆求償實際採用的上述類別，發生及登錄時點均不得晚於理算知識截止。首次覆核前逐筆擇一採用或排除。授權與核賠重驗，封存後拒絕倒填改變集合。補件按真正登錄時間另開理算。範圍以外的求償、未登錄資料、排除理由的法律效力仍須由服務及覆核人查證。

**BR-52　[聯名付款](#fig-26b)。** [Guidewire 支票具名人清單](https://docs.guidewire.com/cloud/cc/202411/cloudapibf/cloudAPI/topics/112-CCFin/02-check-creating/c_POSTing-checks.html) 用於比對收款人與角色。理算、權利分配與付款仍各自獨立。同一張 100 萬元票據列甲及乙，付款指示與實付的 payee_id 均為首位甲，joint_instruments 記甲的角色，instrument_copayees 列乙與其角色和依據。payment.v_named_payees21 查得兩人。實付仍只合計 payouts 一筆 100 萬，禁止展開名單後再加總。代收授權照原規則逐分配核對。

單人指示不用新增聯名資料。聯名表頭與至少一位其他具名人同交易寫入，先於首筆付款事件及實付。重複列甲或事件後增列丙均拒絕。支付服務送出前須先封存事件並核對全員資格、簽章與銀行回覆，聯名本身不授予代收權。

**BR-53　[準備金送核](#fig-13b)。** 參照 [Guidewire 多幣別案例](https://docs.guidewire.com/cloud/cc/202411/cloudapibf/cloudAPI/topics/112-CCFin/06-multicurrency/c_POSTing-multicurrency-information.html) 與[共同送核](https://docs.guidewire.com/cloud/cc/202411/cloudapibf/cloudAPI/topics/112-CCFin/01-reserves/c_overview-of-reserves-in-ClaimCenter.html)。以下為本模型的實作約定。

1. 同一審理單元及類別固定一種準備金幣。以 SERIALIZABLE 交易寫批次、全部提案與逐段匯率。外部筆數必須吻合，每一異幣段恰一筆有來源的匯率，同幣段不得輸入匯率。準備金服務逐段以十進位四捨五入，中點遠離零，填入 target_amount。claim.v_reserve_amounts21 僅讀取已提交金額。例以 10,000 JPY 乘 0.00625 得 62.50 EUR，再乘 1.10 得 68.75 USD。過帳 delta_amount 以案件幣記帳。嚴禁無來源回填等值匯率。
2. 核定人須與送核人不同。使用決議時有效的單案授權版本，核准上限按案件幣各行絕對值合計。增加 100 且釋放 90 需 190 的權限。退回不過帳，修改後另送。來源服務負責授權撤銷、身分驗證及外部批次內容比對。
3. 取得成功回執後，同一交易先寫回執，再依過帳鍵寫全部異動。所有行同一入帳日且不早於回執 UTC 日。漏行、錯行、金額不合或重複回執均拒絕。失敗重試由外部傳輸紀錄追蹤。此處保證本庫整批一致，跨系統仍須冪等傳送及對帳。
4. 兩種餘額按日不得負數且須同步歸零。沖正須反向匹配三幣，釋放採帳面成本。匯兌損益另由會計處理。歷史資料無送核、匯率或回執證明時保留於來源待核，不虛構核准人。

以下為可獨立重算的規格案例。它只測預期結果，資料庫約束仍須另以交易測試。

[測試範例 · conversion](tests/examples/conversion.py)

### 既有事故原因及入帳歷史

**BR-47　事故原因只採一個來源。** 原始通報作為來源憑據保存。每次事故版本可登錄多個 revision_causes。核賠的 decision_causes 直接指向版本與原因，封存時再驗證該版本屬於此次 run_incidents。判斷結果仍各自屬於核賠決定，不把條款結論回填事故事實。舊版事故層成因清單不再單獨維護。遷移按原決定、已採事故版本與原因碼配對，唯一命中才可自動轉入。沒有原始版本依據或多筆命中時保留來源並人工判讀，不取最新版本。

**BR-48　正式入帳歷史。** claim.v_posted_balance20 將限額實際異動（L）與自負額封存及取代（D）轉為同一格式，按帳別、帳戶鍵、封存時點彙總再累加。兩種帳戶不互抵，帳戶本身決定幣別或量綱。延遲至交易結束檢查受影響帳戶的每個歷史餘額。未入帳保留仍由限額保留規則檢查，未追溯模擬歷史暫占。

**BR-46　[必要事實](#fig-6p)。** 啟用 loss 的完整部署在首次理算前必須設定每個規則版本。NONE 只表示沒有額外產險事實要求，與其他要求互斥。既有版本須由商品人員逐版審查，不得批次預填 NONE。授權覆核及核賠均查完整集合，資料不足時應先補件。規則若可依缺件拒賠，須另定合法的拒賠路徑並經版本審核，不得在同一規則放寬已聲明條件。

|要求|每一筆均須滿足|
|---|---|
|DEMAND、NOTICE、RECEIPT|單元所列每筆求償在本次理算各有對應類別行為，不能以同人另一請求替代|
|CATASTROPHE|每個採用事故至少一個仍有效的巨災歸屬|
|POSITION、COMPONENT|每個採用事故的直接財物標的與已列具物件的相關損失逐一核對有效位置或上層物件，解除紀錄不能作為肯定證明|

**BR-49　個別求償範圍。** 先建正式審理單元及已知請求人，再建立 unit_demands。此關係限制到同案且符合單元指定的請求人。未指定請求人時仍逐筆列明，服務確認適格性。單一單元可涵蓋多筆，跨單元共用同一求償須分別明列。首次理算後凍結，新增審理範圍另開單元，不能更改舊理算。只要採用法律行為，包含 NONE 規則也必須精確配對。共用文件只連來源，不自動核准其他請求。規則檢查不能自行發現從未登錄的事故、標的或請求，服務須核實來源全集。

**BR-50　代理歷史。** 代理連結只記錄誰依哪份授權作成，驗證主體、行為種類與約定任期。撤回分別按生效時間與知悉時間，在採信、授權覆核與核賠判斷。先載撤回再補登行為不影響原知識時點。先前已封存理算不覆寫。撤回是授權本身的異動，不是要約撤回。遷移時必須先還原代理連結、完整撤回與原始憑據，再依知識時間重播理算。

共用產險事實鍵 pc_facts 及其來源改歸 evidence，採信及標的時點歸 adjudication。這些表仍由 loss 控制，避免獨立法律程序歸財物模組維護。停用 loss 僅能放行已確認不依賴上述檢核的規則。由 0.0.19 移轉須先核對舊的每筆採信所屬求償，不能把同案全部求償自動配給各單元。

**BR-41　[公司案號與子案](#fig-8n)。** 兩版使用內部 claim_id，不要求受理時即取得公司案號。正式案號保留前置零，以公司與發號範圍區分。子案也是 policy_claims，可有自己的正式號碼。每個子案最多一個父案，同一父案的子案號不得重用。延遲檢查循環，允許多層。分拆、合併與轉案另用 claim_links。公司名稱與保單號不可當作發號範圍。

**BR-37　約定、理算、封存。** 先依契約建立[帳戶與適用範圍](#fig-6d)，再將每筆共用金額自負額以負數 `SHARED_DEDUCTIBLE` 寫入 calculation_items，於覆核前建立[扣抵行](#fig-20d)。核定時須屬同保單、幣別、適用日、承保項次及採用條件。拒賠不列扣抵，明列零元核給且有共用扣抵時仍可累計及封存空分配，不能產生虛構付款。舊單次自負額不自動轉成共用扣抵。

以 SERIALIZABLE 同交易封存並核對帳戶上限，序列化失敗整筆重試。BR-42 將受影響帳戶各封存點記正數、取代點記負數，同一時點先淨額相抵，再依時間累加。任何歷史區間超過上限或低於零，整筆拒絕。即使今日餘額正常，仍檢查補登影響。`claim.v_deductible_history` 依封存時間查 `sealed_at <= T AND (replaced_at IS NULL OR T < replaced_at)`。重審採完整重算，原核定僅在新核定封存後退出。新核定無扣抵即全額沖回。付款失敗並不改變已核扣抵。需同步重分的案件在同一交易封存，延遲檢查保留至提交。

**責任邊界。** 帳戶的 scope_key 是外部穩定識別，按約定版本及實際範圍唯一發號。服務驗證事故、年度、對象、比例與先後次序，確定原始約定上限及匯入一致性。資料庫核對已標記行的歸屬與合計，不能發現規則漏列扣抵或為同一範圍另發第二個鍵。限額與自負額分帳。時間自負及等待期依既有期間規則認定，不能折成金額寫入。

**BR-38　[標的與巨災](#fig-9p)。** 每個 pc_facts 鍵同交易恰有一個子型及至少一份來源。物件的位置與直接組成各自按有效時點分流，單一時點各取一筆。先限 recorded_at 不晚於查詢知識時間及 effective_at 不晚於事故時間，再按 effective_at、recorded_at、fact_id 降序取首列。空上層或地點代表解除。地點版本由外部地理主檔供應。資料庫在目前已知的變動時點查循環，服務須控管真實登錄順序，禁止倒填知識時間。巨災可有公司及業界不同編號，同一災害與事故依 recorded_at、fact_id 取最新歸屬。撤銷保留舊證據。條款的事故合併仍用 benefit_event_groups，不能由巨災鍵直接決定。

**BR-39　[索賠提出與法律程序](#fig-10p)。** 依採用的 coverage_terms 分別記 ENTRY、RETROACTIVE、EXTENDED_FROM 及 EXTENDED_UNTIL。契約時區換算後採左閉右開，服務驗證成對界線與順序。求償提出 DEMAND、通知 NOTICE、收件 RECEIPT 分列，首次提出依指定請求的可採信行為取最早時點，不以事故或收件日替代。多程序可關聯同一案。OFFER、COUNTER、ACCEPT、REJECT、WITHDRAW、SETTLEMENT、AWARD、JUDGMENT 各自保存行為及來源。回應限同一程序較早的行為，反要約或接受、拒絕須由原收受方作成。條件原文沿多份憑據查閱，程序任期、代理授權及回應互斥見 BR-43。判決不直接產生付款。

**BR-43　案件、求償與代理。** 每個 liability_demands 只屬一案。同一請求人可有多筆請求。每個 legal_acts 只屬一筆請求及一個程序，案件必須出現在 matter_claims。共同判決按求償分行，共用原判決憑據，不重複加總全文金額。claim.v_demand_filings 按理算及求償分開求最早已採 DEMAND，服務確認採用集合完整並套用追溯、通知、延長通報等各自條件。零筆表示未知。原案證據不足時不得自動配對。

actor_id 是本人或機關，recipient_id 為相對人本人。代理時先登記 matter_roles 與 legal_mandates，再由 act_mandates 指明實際代理授權，最後寫入理算。DB 檢查同案、程序、本人、行為種類、任期及授權左閉右開區間。後知撤回依理算知識時點及行為時點判斷，保留先前理算。代理授權書也須列入 run_evidence。服務確認簽署人身分、授權書真實性、金額上限及合法性，不得省略代理關聯假冒本人。撤回再授權須另發鍵。

**BR-44　要約。** 出價與反要約可只列非金錢條件，仍須指定相對人。有金額時幣別必填。ACCEPT、REJECT、COUNTER 僅由收受方作成，WITHDRAW 僅由原出價方作成。限同一求償及程序，嚴格晚於原要約，直接回應最多一次。設計假設反要約終結上一報價，並可成為下一輪的標的。重新出價另立行為。協商期限、要約效力及同一請求的平行要約由服務確認。

**BR-45　雙時間選取。** 巨災僅可採用指定災害與事故在知識截止前最新且歸入的紀錄。依事實登錄時間及鍵排序，先選最新再判斷撤銷。標的事實另在同一交易、覆核前以 run_object_dates 指向已採事故版本，按 incident_windows.started_at 取當時已生效且理算時已知的最後位置或組成。缺確切事故時間時拒絕採用，不以收件日代填。停用 extensions 時此介面為空，不能核准依賴標的時點的規則。回填歷史須先載入全部已知來源，服務禁止事後倒填 recorded_at 改變既有查詢。事實採用檢核只保障已送驗的行，未採用的重要事實另由服務做完整性查核。

**BR-40　[理算引用](#fig-19p)。** 先寫 run_evidence、run_incidents，再於覆核前寫 run_pc_facts。觸發器核對知識時間、全份來源及關聯案件、已採事故或直接承保與受損物件。跨層位置由服務沿同時點組成鏈驗證並存理算快照。服務核對應採集合完整、撤銷、更正與適用時窗。停用 loss 時連同本節專屬表與函式移除，相關規則不得列入精簡版核准清單。

**轉換與驗收。** 本版為空庫 DDL。從 0.0.18 移轉時按發號來源重建父子案，缺正式號可保留內部鍵。通用版的舊法律行為須由憑據逐筆辨認案件及求償，不能把程序下所有案件作笛卡兒配對。核對代理任期及要約回應重複，補登標的適用的事故版本。移轉須對照原始約定與已封存明細，按歷史版本回放，缺來源時停止轉換。下列 Python 是業務條件示例，僅驗算預期值，不連線資料庫。

[測試範例 · consumption](tests/examples/consumption.py)

<a id="domains17"></a>
## BR-36　商品規則、契約與部署邊界

### 一份規則如何服務多張保單

兩張保單投保同一商品、同版條款與同一給付種類，可共用一份規則及判準。保額、效期、加批條款和已給付歷史仍沿各自的承保項次讀取。商品代碼由商品主檔在本部署內唯一發號。

|相依與責任|核對方式|
|---|---|
|`benefit_rules` 的規則版本決定商品、條款版本、給付種類與實支限制|一版本只綁一組定義。多種給付共用程式時分別發版本鍵。三個比對欄位允許多個候選，不能用最新一筆自動取代歷史。|
|`rule_modifiers` 與 `benefit_criteria` 以版本加修改條款版本或判準構成完整鍵|集合成員各存一列。核給時逐一核對實際採用與要求的版本，漏用、多用都應拒絕。個別批改改變規則時另發版本，保留原保單的引用。|
|`benefit_coordination_rules` 由版本決定協調方式|`benefit_dependencies` 保留實際目標、規則與來源項次的關聯。兩張保單即使共用同一規則，也不能借用對方的前次給付。|
|`v_coverage_rules` 依商品、主條款識別與給付種類找候選|服務按適用日與批改選版，理算鎖定版本，核給再核對採用的精確條款版本。失效拒賠保留審查依據。事故事實可跨項共用，逐項認定與重審各自留存。|

移轉前按舊版規則、給付、判準、修改條款及協調方式分組。內容不一致時拆版，建立舊理算到新版本的逐筆對照。缺少原始採用紀錄時送人工查證。保單 UUID、保單號碼與承保項次不隨規則改版。

### 資料所有權與交易

[逐表索引](#table-index) 的領域欄列出實體 schema 與選配模組。責任代碼說明資料來自哪裡，schema 表示本地維護範圍。所有領域在同一 PostgreSQL 資料庫，保留跨域外鍵與交易。未建立登入角色或授權。部署者須限制各 schema 的 CREATE 權限，函式固定使用建置時的搜尋路徑，應用程式以限定名稱讀寫。

|領域|業務責任與提交點|
|---|---|
|party 主體、policy 契約、product 商品|同步外部主檔與歷史版本，保留法人、團險單位及被保資格。發布一版規則時同時寫入完整判準與修改條款，先於理算完成。|
|evidence 共用憑證|S 管理來源、類別、憑證。出具者仍參照主體。各業務各自連結多份憑證。外部投影無須直接指向核心表，共用資料仍有外鍵。|
|claim 受理與事實、medical 醫療|核實事實與來源後提交。一次事故可有多段住院，憑證按實際費用串接。|
|property 財損、liability 責任|逐標的保留估損及權利人，按責任分攤核對給付。|
|adjudication 審理、entitlement 給付權利|核賠生效時一併核對額度與占用。分配另以生效核定為依據，權利移轉須同時核對兩端餘額。|
|settlement 結算、payment 請款及回報|利息逐項計算。結算與抵銷同步核對債權占用。指令先保留可付額再送出，回報另筆交易依原指令核銷。|
|recovery 追償、外部會計介接|退回、追回與沖銷保留來源鏈。會計分錄移至獨立財務參考庫，重送須核對原交易。|

以上為服務提交契約。多筆寫入依既有隔離規則採 SERIALIZABLE，序列化失敗重試整筆，外部撥款須另做冪等。跨庫拆分將失去本地交易保證。

### 選配部署與反證

統一使用 [單一核心與能力選配](CAPABILITIES.md)。[實庫矩陣](tests/capabilities.py)逐一建置所有組合，測試停用能力後對應實體表不存在，以及不相容的產品無法發布至該庫。

### 規則重用反證

下例以短代碼代替鍵值，獨立演算核給條件的一部分。甲、乙保單均符合，換商品、換版、換給付、漏列或多列修改條款、跨保單扣抵均須擋下。

[測試範例 · rule_matching](tests/examples/rule_matching.py)

<a id="minimal16"></a>

### BR-35　從業務事實反推必要實體

**先看一筆給付，再看哪些事實不能丟。** [逐表索引](#table-index) 的責任欄採 K 理賠核心、S 共用憑證、E 外部權威的本地投影、O 依商品啟用。反證欄數字對應[條款案例](#accept13)，表示該情境要能追查資料，條文並未指定表名。文字標籤代表業務控制或延伸情境，未取得直接條款依據時不得視為保單要求。

|層次|推導假設|表數|
|---|---|---|
|起點|主體、保單、承保、給付項次、事故、申請、審理、認定、理算、核賠、分配、結算行與實付行|13|
|前置|從起點反覆沿所有欄位皆必填的外鍵反查父表，直到沒有新表。以下只計新增部分|19|
|關聯|保留其餘有子表或在函式、檢視表出現的實體|272|
|端點|其餘沒有外部子表且未被上述 SQL 內文直接點名的表，優先盤點實際讀取端|49|

起點為 `parties`、`policies`、`policy_coverages`、`coverage_benefits`、`claim_submissions`、`incidents`、`claim_review_units`、`benefit_eligibility_assessments`、`claim_calculations`、`claim_decisions`、`allocation_decisions`、`settlement_items`、`payout_lines`。

前置為 `evidence_sources`、`evidence_types`、`evidence_records`、`insured_subjects`、`coverage_subjects`、`benefit_types`、`clauses`、`benefit_subjects`、`calculation_rule_versions`、`policy_claims`、`benefit_occurrences`、`assessment_cases`、`benefit_obligations`、`awarded_benefits`、`benefit_installments`、`benefit_allocations`、`settlements`、`payment_instructions`、`payouts`。

只看外鍵會漏掉由子表連接兩端的事實。例如一張申請與事故各自存在，並不能證明該項申請引用哪個事故。再指定 `claim_item_assignments`、`item_review_units`、`review_unit_incidents`、`run_incidents`、`run_assessments`、`decision_seals`、`allocation_seals`、`beneficiary_findings`、`period_rights`、`benefit_allocations`、`instruction_lines`、`payouts`，沿同一路徑擴展後涉及 44 張。這仍是結構推導。個別條款、觸發器、狀態前提、核身及原件都可能要求更多資料，不能直接拿這些表單獨建置。

#### 合併判斷與反例

|候選|若不獨立存放，會發生什麼|處置|
|---|---|---|
|團險資格排除與採認|同一理算只容許一個結果，兩邊同時出現本來就不能核賠|合併為 [團險理算依據](#tbl-run_group_basis)。先選 GROUP 基準日。未決不建列，團險核定必須有一列，個險核定必須無列。排除仍須提供憑據並拒賠。|
|原始輸入與前步引用|同一運算位置不能有兩個來源。兩表交叉查重會把單一唯一性分散到交易檢查|合併為 [理算運算元](#tbl-step_operands)。位置由複合主鍵唯一約束，允許同一值用在不同位置。封存沿用 guard_run。|
|事由與審理單元|待處理事由尚無單元，合併會失去漏審清單|保留清冊及認領，服務可重新產生待辦。|
|核賠與分配封存|受益人尚待確認仍要先核定金額，失權重分也不應重核|分開。封存時間及建立後禁止追加屬持久控制。|
|收據就醫與費用分攤|同張收據可同時含住院與門診，先分攤再連結實際就醫|分開。照護類型彙總沿用 v_receipt_care。|
|核定生效與實付生效|第 10 案在實際給付後才終止，付款失敗時核定仍存在|分開。不得推定兩個來源永遠互斥。|
|組織、單位與團員|移除組織子型會讓單位失去型別約束。員工轉調後不能以今日單位回推事故日|外部維護，理賠保留當時版本鍵。|
|期限、餘額與在途|同一額度可有已付、應付及尚未申請三種金額|期限認定、保留及實際過帳存檔，現況由檢視表計算，不加狀態副本。|

**淘汰候選，暫不刪除。** `diagnosis_evidence` 若只重複 `diagnosis_sources`，須先驗證每一件診斷憑據都能從版本回推，且無先收原件後歸版的時間差。`fund_redemptions` 若由交易系統完整留存交易鍵、單位、估值日、款項及當時核定，可移出本地。`incident_links` 若只用於分組，須先證明跨事故關係類型與方向可還原。以上三項均未取得足以刪除的業務證據。端點只反映文字與外鍵結構，不能證明使用頻率。

**鍵與還原。** `run_id` 決定任職、加保與排除理由。`(run_id, step_no, operand_no)` 決定引用的前步或原始輸入。按這兩組相依，決定項都是候選鍵，符合 3NF 及 BCNF。空值只代表另一分支不適用。共用鍵不重疊且原外鍵有效時，可按理由或前步是否為空篩選，再投影回原欄位，兩個方向均不增加或遺失資料。禁止用內連接合併互斥分支。舊資料如有雙重結果或位置重複，須停下核對原件。其餘表沿用逐表列出的業務假設，未證實全域相依完備。

**靜態驗收。** 下列 Python 3 例子枚舉兩個三欄組合、測試還原、重複鍵與前步邊界。另見 [BR-34 條款試算](#audit15)。不執行資料庫。

[測試範例 · combinations](tests/examples/combinations.py)

<a id="audit15"></a>

### BR-34　審計修正與條款反證

**從條款版本查到實際入帳。** [規則](#tbl-benefit_rules) → [理算](#tbl-claim_calculations) → [核賠](#tbl-claim_decisions) → [分配](#tbl-allocation_decisions) → [結算行](#tbl-settlement_items) → [指令行](#tbl-instruction_lines) → [實付行](#tbl-payout_lines)。項次核賠可先完成。重分沿用核賠，匯款失敗沿用分配。

|控制點|輸入及拒絕條件|
|---|---|
|純實支|每個商品給付規則版本必填 `benefit_rules.expense_limited`。純實支為真，定額或混合為假。未知須補查，禁止默認。純實支核定不得超過認列費用。跨版本更正須按原條款逐版核對，舊標記無法推知全部歷史。|
|文件|`requirement_ref` 是單元內的請求序號，兩位權利人的同一種文件各有序號。共同需求影響所有採用者，個人需求只影響本人。兩人可同時齊備，同人同時點及共同範圍重送均拒絕。|
|分配|`allocation_decision_id` 識別分配，`claim_decision_id` 引用核賠的 `decision_id`。首次 INITIAL。核賠鍵改變用 REASSESSMENT。原核賠下未付移轉 TRANSFER、未付失權重分 DISQUALIFICATION 逐筆配對。已付追收用 RECOVERY，其他更正用 CORRECTION。服務核對原因與原件。|
|結算|先配置批次 UUID，在同一交易寫入所有明細，明細對主檔的外鍵延至提交檢查。再用獨立的 INSERT 寫入核准主檔，此時逐行重讀餘額，確認無在途款、分配最新且已封存。空批次、缺主檔或核准後補行均拒絕。之後另發指令，付款再驗最新批次與餘額。|
|外鍵|移除 8 條已由非空複合鍵保障的直接引用，涉及審理單元、量表觀察、候選手術結果、逐期權利、付款指令行及追收釋放。候選手術一旦指派，須當下符合相同案件與給付項次。|

**部署責任**　DDL 末尾的 manifest 逐表列出 K 核心 174、S 共用憑證 3、E 外部權威的本地投影 58、O 依商品啟用 118。保單、主體、規則及總帳的歷史鍵留在本地，團險保留組織與單位。預設建置完整模型，精簡部署依 BR-36 產出新建腳本。寫入鎖與單純新增時的隔離檢查共用清單產生，特殊事件另列。新建請在空白資料庫 依序完整執行，既有資料庫另需遷移。

**反證範圍**　下方 Python 3 範例對應[原條款案例](#accept13)，共 15 組及四個移轉、抵銷與更正情境。固定樣例核對公式與邊界，詳見各案例的原文、假設及人工判斷。條款服務仍須驗證適用對象、等待期、憑據、除外與時序。靜態驗算未連線資料庫，不能證明併發、觸發器執行或服務整合通過。

[測試範例 · clauses](tests/examples/clauses.py)

<a id="money14"></a>

### BR-33　理算、核賠、分配、結算與付款

**核定 1,000 萬元後，受益人失權只改分配。** 原判、利率依據及實付紀錄可分別追溯。申請人、受益人與實際收款人分開識別，代理人代領須有 `recipient_evidence`。`collection_authorities` 可補充當次請款授權。

```mermaid
flowchart TD
 R["claim_calculations 理算"] --> D["claim_decisions 核賠"]
 D -->|同一核定可分配多次| A["allocation_decisions 分配決定"]
 A --> F["beneficiary_findings 受益權認定"]
 F --> O["period_rights 逐期權利全額"]
 O -->|只過帳差額| B["benefit_allocations 新增本金"]
 B --> J["settlement_adjustments 利息與扣項"]
 J --> S["settlement_items 結算明細"]
 B --> S
 B --> W["benefit_recipients 給付受領明細"]
 W --> L["instruction_lines 付款指令行"]
 S --> L
 L --> P["payout_lines 銀行實付行"]
 P --> V["payout_reversals 退匯沖正"]
```

|要回答的問題|資料與交易邊界|
|---|---|
|依條款應給多少|[理算](#fig-20b)保留算式及採用版本。[核賠](#fig-22)決定每個項次的累計本金。已知總額即可封存，待查受益人不阻塞核賠。|
|誰有權領取|[分配決定](#fig-22b)以 `claim_decision_id` 引用核賠。分配及下游的 `allocation_decision_id` 指分配鍵，跨層必須經 `claim_decision_id`。每次引用至少一份證據，再寫完整候選結論、逐期權利、差額與封存。首次拒賠可無分配，原已給付後改拒賠須清理舊帳。|
|如何改分|沿用同一審理單元的上一分配鍵。`v_allocation_delta` 比較兩次分配所依核定額，純重分為零。逐人及逐義務核對增減。已付溢款另走追收。結案後先行政重開，核賠金額改變才重走本金理算與核賠流程。|
|誰能實際收款|核定[受領明細](#fig-24r)，以收款人主體鍵反查每筆給付與未請款本息。換人只核定剩餘款項，原受益權不變。|
|現在可付多少|[抵銷及結算](#fig-25a)在無在途預占時保存本金、利息兩個餘額快照。同一交易先寫全部明細，再以主檔核准，最後才可發指令。付款須符合最新分配、結算及餘額。部分付款後餘額改變須重新結算。全數抵銷不發零元指令。|
|實際付了多少|[付款](#fig-26)可合併多筆結算行，同一分配可分次付款。失敗釋放預占，銀行退匯再沖正實付。重新匯款保留原權利及歷次指令，另用新指令鍵。|

**正規化與控制**　每次分配屬一個核賠，透過檢視表取得理算鍵及核定額。分配快照、差額過帳、結算時點的核准餘額和銀行實付各有獨立鍵。每次寫入採 SERIALIZABLE，衝突整筆重試。服務負責查核授權、法律上可否抵銷、移轉原因、通知對象及結算批次完整性。禁止補寫已核准批次，金額有變另開批次。

#### 反推案例與拒絕條件

以下數字為示例。引用條款只適用於該商品。各列是靜態驗收規格。

|情境|應取得的資料及控制|
|---|---|
|[失權後重分，第 25 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/富邦人壽憶心相守終身健康保險_條款.txt#L298-L306)|原分甲、乙、丙各 500、300、200 萬，尚未付款。甲失權後乙、丙按 3 比 2 取得 600、400 萬。保留一次核賠及兩次分配。DISQUALIFICATION 沖減甲 500 萬，新增乙 300 萬、丙 200 萬，以[移轉明細](#fig-27a)配對。|
|[未領款移轉，第 32 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/富邦人壽憶心相守終身健康保險_條款.txt#L347-L350)|失智保險金原權利 100 萬，已付本人 40 萬。TRANSFER 版保留本人 40 萬，另列身故受益人 60 萬。僅沖減並移轉同一義務未付的 60 萬。移轉 100 萬、跨義務或來源與去向不平應拒絕。|
|兩人補件不同日|共同文件加各自文件，分別建立齊備及付款期限。甲 1 月 5 日齊備，乙 1 月 12 日齊備。乙的補件不得使甲的期限消失。有個別文件要求時不可回退採用共同期限。各分配分別核息。|
|[同一借款跨兩給付抵銷，第 26 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/富邦人壽憶心相守終身健康保險_條款.txt#L307-L310)|本金、利息、欠費各建債權行。欠款 8 萬，第一項抵 5 萬，第二項最多抵 3 萬。每筆 OFFSET 對一筆債權，按生效日切分計息本金。晚到抵銷由服務重提受影響的利息決定。|
|跨週年 6 晚|主理算保留基準日，另按 4 晚及 2 晚建兩個步驟和期間，分別取承保條件。日額 1,000 與 1,500 時合計 7,000。期間越界拒絕，服務核對條文、適用優先序及是否重疊或漏算。|
|增額另起等待期|此為假設測試。若原件明訂，依不同承保條件和日期分步判斷。未取得依據時不得自動新增等待期。|
|[年齡追溯更正，第 31 條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/富邦人壽憶心相守終身健康保險_條款.txt#L332-L345)|同一更正原件可跨險種引用。各理算以 run_corrections 留存所涉條件與處理方式。事故後始發現因保險公司錯誤而溢繳保費時，依保費比例調額的示例為 100 萬乘 12,000 除 10,000 得 120 萬。僅退費的條款不得套用同一調額公式。|
|他保通報撤銷|契約查證版本變更仍沿用 [external_payment_events](#fig-18d)。原報 5 萬後更正為零，舊理算維持原值，新理算可明列採用零。拒絕採用當時已被更正的版本、同幣超認及異幣正額無換算憑據。|

**產品對照範圍**　[FHIR ClaimResponse](https://hl7.org/fhir/R4/claimresponse.html) 可表達項目審定與付款摘要，[PaymentReconciliation.detail](https://hl7.org/fhir/R4/paymentreconciliation-definitions.html#PaymentReconciliation.detail) 可追溯付款分攤明細。這些是交換規格。本文件另設受益權分配版本及封存，須以實際產品測試確認各廠商支援範圍。

<a id="corpus13"></a>

### BR-32　從實際條款反查理賠依據

[案例與判定標準](#accept13) 連回 Arcpoise 的條款擷取文字。下表按業務時序列出新資料何時建立、何時採用。條款範例中的天數、比率及金額隨商品版本管理。核心資料表不設特定疾病、商品或法域專用欄位。

```mermaid
flowchart TD
 A["投保計畫、效期與繳費條件"] --> B["查核承保對象及事故時點"]
 F["事故、住院、處置及部位"] --> G["依條款版本和目的分組"]
 B --> R["建立理算並固定採用依據"]
 G --> R
 H["持續資格、選擇及他保查證"] --> R
 R --> S["逐步理算與核對限額"]
 T["尚未申請的應付權利"] --> U["保留額度"]
 U --> S
 S --> D["核賠決定"]
 D --> A14["分配決定與逐期權利"]
 A14 --> B14["結算與支付"]
 D --> V["正式占用並結清保留"]
 D --> E["依履行結果記錄保額與效力異動"]
```

**讀圖方式**　實際事故只登錄一次。保險契約決定哪些事實合併計算。給付選擇可能早於任何決定，額度保留也可能早於申請。各圖英文表名可連到必要欄位及外鍵。

|階段|寫入與驗證|
|---|---|
|[期間與效力](#fig-4b)|`policy_periods` 固定週年基準，`coverage_periods` 記首次、續保及展期。`premium_payment_terms` 和 `contract_value_records` 各自追加。理算採用 `run_periods`、`run_contract_values`。服務按週年、繳費期及條款指定日期選當時已知版本，處理寬限、等待、復效及閏日。保額批改不重設保單年度|
|[計畫與單位](#fig-4c)|先建立計畫版本及各範圍標準條件，再以 `coverage_plan_selections` 連結承保條件和投保單位。scope_code 用計畫內的給付代碼或全計畫代碼。標準值、個別特約及團險單位資格分開。服務依適用條款決定覆蓋順序，相同條件不重複累加。首次選用後不准補寫該版標準條件|
|[時間與場次](#fig-15a)|只有日期時沿用事故修訂日，知道確切時刻或區間才寫 `incident_windows`。`run_coverage_clocks` 存精確判斷時點及契約時區，換算後須等於保障基準日。同日有日內異動且時刻不明時停止自動核定，不猜測午夜。時區使用所在地的 IANA 名稱，日光節約重複時段或跨界區間交人工查證。條款適用及金額仍按契約日取值|
|個別效力|`coverage_status` 先依已知截止時間篩選，再按當地日期、日內時間及登錄順序取值。整日事件先於當日日內事件。整體停效或終止時禁止核給，整體有效時再套用個別對象異動。未有個別異動者沿用整體狀態。團險仍須另外查加保及成員資格。不可將主約終止直接推定為全體附約終止|
|[事件及持續資格](#fig-18a)|同一事件可分屬多種判準。先列事故版本，再掛就醫及處置，採用後凍結名單。服務核對同人、同院、病因、場次、部位、側別與時間窗邊界。每段資格連向認定，記中斷與重新起算，重評另建版本。服務逐日檢查資格連續性及屆滿日生存證明|
|[選擇與互斥](#fig-18b)|先登錄共同範圍與所有候選單元，再追加選擇、撤回或條款互斥裁定。相同選項可以包含多個給付項目。撤回時選項留空。核給須採有效選擇，其他選項若已有未被改判的核給則擋下。改選先處理原決定及款項。服務驗證代理權、可否改選與候選清單完整性。純互斥且沒有已核給來源時也要建立範圍|
|[其他保險](#fig-18c)|同一保單依 BR-30 核對前項權利。跨保單、跨公司依 `other_insurance_coverages` 查證契約及要保時間，同公司可另連承保鍵。已付通報按同一來源逐版追加，撤銷記零。保留憑據及費用分攤。服務確認收據正副本、法定例外、同人同費用、匯率與防重。不得同時扣抵同一筆內部決定與外部通報|
|[理算依據](#fig-19a) 與 [運算](#fig-20a)|採用表按需要連回原版本。`coordination_shares` 保存順位、分攤及超額退費。`calculation_steps` 的運算代碼和進位方式由本次規則包解讀，運算元依序指向較早步驟或原始輸入。只把實際入總額的輸出連到理算行，避免中間結果再次計入。服務重算公式、驗證運算元完整及檢查例外|
|[限額與保額](#fig-22a)|尚未申請但已知的應付事由可先預占或保留。每筆保留採最後狀態，釋放或轉正式後不得重啟。轉正式時在同一交易登錄正額異動並將保留歸零。`v_limit_availability` 可用量為 ceiling 減 used_qty 及 held_qty。服務核對轉正式的金額、事由及帳戶，按規則回溯遲到資料。準備金獨立估列|
|保額異動|`v_coverage_balances` 顯示各原約定金額加全部過帳的餘額。歷史查詢須另按生效時間和登錄截止時間篩選異動。理賠耗用連已採用的條件，恢復或調整須附證。更換條件時由服務核對期初餘額及移轉，禁止重複耗用。`decision_effects` 可在封存前連到因核定而發生的承保效力異動。須待實際給付才終止者，由 [實付異動](#fig-26a) 連到付款行及同一保單的效力事件。退匯後由服務依約追認效力，追加更正事件|

**交易界線**　完整性檢查以 SERIALIZABLE 交易為前提，序列化衝突要重新讀取並重試。寫入端先建立候選範圍、來源及證據，再建立理算和採用集合，最後覆核、核定、過帳與封存。受理服務要確保同一風險共用穩定的範圍參照。資料庫只能驗證已登錄的事實與關係。漏報的他保、互斥範圍、未知事故或缺乏證據的時間不得視為已查明。時間或條文有歧義時保留爭點及採信理由，再交覆核。

**轉換**　舊資料未附精確時刻時保留日期精度。按原件核實保單週年、個別效力及投保計畫，將歷史占用與保留分開對帳。舊的 occurrence_ref 只能用來定位候選事件，不能自動決定條款分組。

<a id="contract12"></a>

### BR-31　保單識別、條款適用與承保金額

**同一張保單下，主約、附約可分別生效及終止。** 條文修訂、個別保障的投保金額變更、契約關係人異動各有自己的歷程。增額時沿用保單、承保項目和原條款版本。只有適用條文改變時才另行指定條款版本。

```mermaid
flowchart TD
 P["policies 保單"] --> C["policy_coverages 承保項目"]
 P --> K["policy_claims 理賠案件"]
 C --> A["coverage_clauses 適用條款與效期"]
 V["clause_versions 條款版本"] --> A
 V --> B["clause_benefits 條款給付種類"]
 C --> F["coverage_benefits 實際投保給付項次"]
 C --> T["coverage_terms 承保條件歷程"]
 T --> M["coverage_amounts 承保金額"]
 K --> U["claim_review_units 理賠審理單元"]
 F --> U
 U --> R["claim_calculations 理算"]
 A --> S["run_clauses 採用條款"]
 T --> H["run_coverage_terms 採用條件"]
 R --> S
 R --> H
 B -.核對給付種類.-> F
```

**讀圖方式**　實線表示業務上的查詢方向，虛線表示核定前的核對。外鍵與基數見 [圖 3](#fig-3)、[圖 4](#fig-4)、[圖 4a](#fig-4a) 及 [圖 19](#fig-19)。

|要回答的問題|資料來源與規則|
|---|---|
|哪張保單|`policies.policy_id` 是固定 UUID 主鍵。`policy_no` 為文字唯一鍵，保留前導零。此設計假設單一發號範圍。多家保險人可能重號時，應於匯入前分區或改用保險人加保單號碼的複合唯一鍵。`lock_version` 只控制並行更新|
|誰在當時擔任契約角色|`policy_roles` 依保單、主體、角色挑選基準日以前且截止時已知的最新生效點，同日取最後登錄，再判斷 is_active。變更要保人時同交易解除舊角色並登錄新角色|
|投保哪一項|`coverage_no` 在保單內唯一。同一商品可投保多次，每次建立獨立 `coverage_id`。`coverage_effectivity` 處理生效、停效、復效及終止，`coverage_relations` 維護主附約與批單關係|
|哪一版條文|`clauses` 管理條款識別，`clause_versions` 指向不可變條文原件。先登錄該版給付種類，再由 `coverage_clauses` 記錄個別承保項目採用的期間及批改證明。已引用的版本不得補掛給付。商品發行新版不自動變更舊契約|
|哪個項目可給付|`coverage_benefits` 指定給付項次、主給付條款及種類。核給時必須由當期同一條款版本的 `clause_benefits` 支持該種類。`benefit_rules` 依商品與條款給付定義規則，`v_coverage_rules` 將規則候選對應到契約項次。`benefit_criteria` 依規則版本選取判準，條款修訂時另建對應規則。其他附加或限制條款一併固定，條款服務判讀適用性與優先順序|
|哪筆約定金額|`coverage_terms` 的範圍由承保項目及選填的條款、承保對象、給付項次共同決定。每個範圍獨立變動，空值代表共用。`coverage_amounts` 依金額類別分列，例如保額、日額、每次限額、自負額。沒有固定金額的豁免保障可只存條件及憑據|
|核賠實際引用什麼|`run_clauses` 和 `run_coverage_terms` 固定條款及條件集合。歷史核定沿理算鍵回查這兩表。批改後新增理算，不回填已決定的理算|

#### 日期與批改

1. `basis_on` 是理算預設基準日。`run_basis_dates` 的 COVERAGE、CLAUSE、AMOUNT、ASSESSMENT、GROUP 分別控制保障效力、條文、金額、認定、團險資格。每一目的至多一日，未指定時沿用預設值。依條文決定是否使用確診日、加重日或其他日期，另附憑據。`knowledge_at` 控制當次已知資料。
2. `v_contract_scope` 包含本項及 `run_terms` 判定 APPLIED 的批單。`v_applicable_clauses` 按承保項目和條款識別分組，`v_applicable_terms` 按承保條件範圍分組。先篩選當時已登錄且起日已到的紀錄，取最近起日、同日起日取最後登錄，再檢查迄日。起日含當日，迄日不含。已到期的新段不會讓舊段自行恢復。暫時批改結束後若恢復原條件，須明確登錄恢復段。
3. 每次異動追加受影響範圍的完整條件與金額集合。追溯更正沿用原起日、另記登錄時間。提前截止可追加相同起日及修正後的迄日。若影響以後已登錄的區段，逐段更正。條款及批改憑據須在登錄前取得。服務須防止倒填登錄時間，並核對變更權限及來源順序。
4. 核定前將兩個適用檢視表對應的鍵分別寫入兩張採用表。資料庫比對完整集合，包含拒賠。核給另須有主給付條文、適用承保條件及每項採用批單的有效條文。未生效或已終止時可按事證拒賠。服務依條款選定各範圍的適用數值，將結果與憑據列入理算輸入。同一金額類別同時有共用值和特約值時禁止直接加總，優先序不明時停止核給。金額完整性、增額等待期、分層給付及匯率由規則服務核對。
5. 團險按成員及給付項次維護個別約定，搭配加保資格與單位方案。採用批單的金額以該批單的共用、條款或標的層級保存。專屬某給付的改額登錄於被修改的承保項目。相同保單的跨項扣抵沿用穩定事由及承保對象，仍須驗證來源決定、幣別與條款。不同保單的責任與已付金額走 BR-32 的他保查證。

**資料轉換**　0.1.9 是新建腳本。移轉舊資料時先按發號範圍核對保單號碼，再建立保單 UUID 與原各版的對照。依原始投保及批改明細確認承保項次與條款沿革，再補登效期、保額、憑據及歷史理算引用。舊資料只有約定參照時不能推算保額，缺失部分須回查原件。舊理算結果以當時採用的內容為準。

**設計參考**　[Oracle OIPA 保單](https://docs.oracle.com/cd/F57435_01/service_layer/rest_api_doc/service_layer/op-policies-get.html) 與 [保單下的承保明細](https://docs.oracle.com/cd/F57435_01/service_layer/rest_api_doc/service_layer/op-policies-policyid-segments-get.html) 展示識別與明細間的關係。[Guidewire PolicyCenter](https://docs.guidewire.com/cloud/pc/202411/cloudapibf/cloudAPI/topics/121-PCaccts/03-managing-bound-policies/c_querying_for_policies.html) 區分保單及期間資料。[台灣保險法第 43、55 條](https://law.fsc.gov.tw/LawContent.aspx?id=FL006746) 涉及契約文件、保險期間與金額。資料表拆分及唯一鍵由本模型決定。

<a id="history11"></a>

### BR-29　同一事由的多次認定

**同一罹癌日可以先認定輕度，後認定重度。** 先查明第二次判斷回答的問題。若後續病理資料證明初診當日已是重度，重度適用日回到初診日。若病況後來才加重，保留原確診日，另記加重的適用日。兩種情形都保留第一次理賠決定及其依據。

```mermaid
flowchart TD
  A["同一事故與確診紀錄"] --> B["首次認定輕度"]
  A --> C["後次認定重度"]
  B --> D["第一版理算與核定"]
  C --> E{"後次認定的理由"}
  E -->|原先判斷有誤| F["更正原認定，追溯適用"]
  E -->|後續加重| G["保留原期間，另記加重日"]
  E -->|不同附約| H["依另一給付項次獨立審理"]
  F --> I["同項重算，核對前版差額"]
  G --> I
  D --> I
  H --> J["依條款查核跨項扣抵或獨立給付"]
```

**讀圖方式**　先辨識給付項目，再判斷歷次認定的關係。不同附約各自引用診斷和憑據。重度若屬同一附約的另一給付項次，也走右側的跨項流程。

1. **定位標的。** 同一契約給付、承保對象及事由沿用原審理單元。後續申請透過案件關聯追到原單元，必要時重開。`assessment_cases` 依單元、判準版本和標的參照區分左右肢、不同病灶或其他評估對象。每個判準只有一個標的時使用穩定的整體參照。不同單元可共用憑據及診斷版本，各自判斷。判準版本變更須重新對應，禁止直接串接不同判準。
2. **分清日期。** `confirmed_on` 是診斷事實，`effective_on` 是條款認定適用日，`assessed_at` 是認定作成時點，`decided_at` 是核賠時點。`v_assessments` 由標的鍵取得單元與判準。僅診斷事實本身有誤時才更正診斷版本。每次認定另掛一至多份來源憑據。
3. **選擇依據。** 理算以 `knowledge_at` 截止已知資料，採 `run_basis_dates` 的 ASSESSMENT 日期，省略時沿用 `basis_on`。每個適用判準至少有一個標的，每個當時已有適用認定的標的恰選一筆 CURRENT。PRIOR 表示前次，BASELINE 表示比較基準，兩者須早於本次作成。COMPARATIVE 可記同時的其他意見。歷史依據不能單獨支持核賠。標的所需清單、評估人授權及意見衝突的裁決由審查服務核實。
4. **保留歷程。** `assessment_relations` 從前次指向作成時間較晚的認定，先建立關係再採用後次結果。相同時刻的平行意見各自留存，可由稍後的裁決分別引用。審查服務須按實際登錄時點控管補登、拒絕倒填已知時間，並在新資料到達後重審受影響的決定。

|關係|適用情形|採信規則|
|---|---|---|
|PROGRESSION|病況加重，例如失能等級變動|新適用日前可採原認定，同日變動靠作成時點區別|
|REASSESSMENT|定期重評、改善、復發|自新適用日起重評，另一次獨立事故使用新事由|
|CORRECTION|補件證實原判斷有誤|更正已知後原判斷退出本次採信，可追溯適用|
|REVOCATION|原結論撤銷|後次使用判準預先登錄的 REVOKED，必須另有有效結果才能核賠，包括不符合的判斷|
|CONFIRMATION|維持原結果|須同一結果，可保留原判斷|
|COMPARISON|比較其他意見|保留兩者，服務決定採信理由|

### BR-30　同項改判與跨項給付

|條款與算例|本次處理|累計核定本金|
|---|---|---|
|同一項由 10 萬改為 100 萬|新決定記 100 萬，`prior_decision_id` 指向原決定，`v_decision_delta` 算出增額 90 萬|100 萬|
|不同項，條款要求差額給付|重度項列 100 萬與 −10 萬，引用輕度項的封存決定，重度項核定 90 萬|100 萬|
|不同項，條款獨立給付|不設定協調規則，重度項另核 100 萬|110 萬|
|不同項，先給付即互斥或終止|保留前項決定，後項拒賠並說明理由|10 萬|

以上金額僅示範條款差異。核定、實付、未付及遲延利息分別核對。協調規則隨目標給付的理算規則版本固定，`benefit_dependencies` 逐筆列出來源給付。`v_prior_awards` 僅納入同一保單、對象、共用事由參照且截至理算已知時點最新已封存的正額現金核定。跨項須由受理服務為同一事由配置相同 `occurrence_ref` 並核對事故，禁止僅按日期或證號配對。不同幣別須另行處理。

- DIFFERENCE 按來源核定本金合計扣抵，上限為本次扣前額。HIGHEST 支援一筆前項與本次擇高，超過一筆前項時停止核定。每個來源只引用一次，有扣抵才連到一筆負額 PRIOR_AWARD 行。前項較高時本次增額為零。EXCLUSIVE 與 TERMINATED 遇符合來源的正額給付須拒賠，均不產生扣抵行。
- 條款服務負責確認扣前額、終止範圍、先後次序及禁止循環設定。此處限以核定本金為基準。跨保單與實付扣抵依 BR-32 取得憑據及分攤，服務另驗算多人共用上限與多項擇高。前項改判或晚到時由服務反查依賴項目並重新理算，封存紀錄仍按原時點查閱。

**版本銜接**　0.1.9 提供空白資料庫建置 DDL。舊版轉換須逐筆核實標的、適用日、採用角色及取代原因。原時間戳無法推斷病況何時加重。圖、欄位字典與相依表依業務順序編排，壽險版略過財損專章並保留圖號。DDL 優先滿足外鍵相依。

### BR-28　事實共用，認定逐項保存

- 每個審理單元 固定一個保障、給付項目、承保對象及發生單位。benefit_criteria 列出該版項目必審的判準。判準引用不可變版本，criterion_outcomes 限定可用代碼。分類、等待期間、除外及因果關係分列。不同結果均保存為資料。
- 先按 assessment_cases 建立認定標的，再寫 benefit_eligibility_assessments，再掛多份 assessment_evidence 與適用的診斷、手術、量測。determination_id 是給付要件認定鍵，assessment_id 是既有量測鍵。核定及拒賠都須逐判準、逐適用標的指定一筆本次認定，可附多筆歷史依據。claim_decisions.run_id 唯一，故可直接查核定採用的認定，不重複建相同連結。原有專項查證仍保存查證來源。
- 核定前檢查選用的審理單元、判準、事故、人員、證據收件時點。服務核對判準版本的法律適用性、必要的事實種類、身分角色是否齊備及各判準如何共同影響結果。變更商品定義須另建保障版本，既有判準清單不得補改。
- 跨案件以 policy_id、coverage_no、benefit_ref、承保對象及 occurrence_ref 識別契約審理單元。服務需跨批改維持穩定鍵，發生鍵涵蓋實際事件、請求權對象與契約週期。不同附約可共用事實。相同單位已有決定時，後件以 DUPLICATE 或 TRANSFERRED 分流，補件回原審理單元重審。不同代碼指向同一事實仍需來源比對。
- review_candidates 由獨立的手術清冊與保障規則產生。每筆 candidate_results 須綁定同案同項審理單元或列排除理由。合併計算可多筆指向同一審理單元。清冊完整性及對象、事故、手術對應仍須由服務與原件核對。

### BR-23　逐項期限與遲延利息

期限透過 completeness_id 回查 審理單元。理算前即可追蹤。利息試算才引用 allocation_id。benefit_installments.due_on 是契約期款到期日。claim_deadlines.due_on 是考量文件齊備與契約或法令後認定的付款期限。文件實收日、該項齊備日、起息日與實付日分開保存。每一版期限可選多份文件。

|分配|齊備日|付款期限|起息日|年率假設|本金|
|---|---|---|---|---:|---:|
|A 初期癌症|1/05|1/20|1/21|10%|100,000|
|C 一次金|1/10|1/25|1/26|5%|200,000|

同一受益人可以合併匯款，須保留分配明細。假設按實際日數除以 365、區間含首不含尾，各段四捨五入至小數四位。A 在 1/31 付本金 40,000，2/02 至 2/04 停計，2/07 結清。C 在 1/30 結清。

|分配與期間|天數|計息本金|本段利息|
|---|---:|---:|---:|
|A 1/21 至 1/31|10|100,000|273.9726|
|A 1/31 至 2/02|2|60,000|32.8767|
|A 2/02 至 2/04|2|停計|0|
|A 2/04 至 2/07|3|60,000|49.3151|
|C 1/26 至 1/30|4|200,000|109.5890|

A 累計 356.1644，若已核 273.9726，本次只新增 82.1918。C 獨立核付 109.5890。這些天數、日曆及年率均非系統預設或特定司法管轄區的法定結論。

1. 以 benefit_deadline_rules 選定不可變的規則版本。規則服務根據法源、契約、歸責、時區、假日、階段利率、付款分配及退匯重建本金與日數，將輸入清冊封存於試算憑據。服務逐段重算，資料庫檢查區間連續、上限及差額。完整試算由起息日覆蓋至截止界線。利率或本金改變時拆段，停計另存原因和憑據。
2. late_interest_decisions 可在本金核定後獨立產生。金額為累計核定額，與試算不符須列原因。先準備授權，再寫核定和同鍵調整，以同一 SERIALIZABLE 交易提交一個分配的一版核定。零差額不建授權，非零差額須精確相符。負差額授權引用原理賠決定期間，先沖減未付利息，已付超額轉為獨立應收，收回時登錄 interest_returns。已關閉審理單元先行政重開，單獨補息無須改本金。
3. 計息明細不得當作給付本金或重占保障限額。利息結果按核定時間追加，重送同一試算由主鍵攔截。資料庫核對付款分拆及本息各自可用額度，避免利滾利。資料庫未自動執行法域規則、法定利率更新或已付溢息的自動追收。

### BR-24　改判、限額及結案

- period_rights 是本版完整本金分布，按受益人及 obligation_id 勾稽，同日不同義務分列。一次金也填權利日。零額省略。v_period_postings 按期對照差額，v_right_changes 再核對受益人總額。七月追收一萬、八月補一萬須分別入帳。同一期先沖未付，再追已付。十萬已付改判六萬再恢復十萬時，尚未收回的四萬以 recovery_releases 沖銷。已收一萬則沖三萬並補一萬。合併多期追收須以 recovery_applications 指明實收歸屬。
- limit_bases 逐計畫、憑據及來源行分配日期和用量。服務依來源拆期並核實日期，資料庫按帳戶勾稽來源總量。兩年各認列一萬、四萬時，零與五萬的帳戶分配應失敗。PERSON 使用統一對象，額度由計畫及期間區分。純實支在 benefit_rules.expense_limited 登錄，定額及混合給付另由規則核算。
- 撤件與移轉採最新 coverage_assessments，v_active_links 保留歷史且只取有效申請。未決且無其他有效申請的試算可用 NOT_APPLICABLE 加原因終止。有決定時須處理既有義務。涉及實體重審的 REOPENED 須選 reopen_kind = REASSESS，重新結案須有重開後的最新核定封存。行政重開仍可沿用本金決定。

- 責任險以 affected_parties 明列該審理單元涵蓋的受傷者，對應事故及實際就醫者。僅法律責任標的可使用此路徑，服務核對求償資格及因果關係。

<a id="overview"></a>

### 核心關聯與操作順序

**圖 A　從申報事實到理賠決定**  
同一份診斷可同時供多個審理單元採用。沿兩條分支閱讀，可看出「初期癌症」是附約 A 的給付要件認定。附約 B 不符合定義時，申報事實仍然保留。

```mermaid
flowchart TD
  F["診斷版本與病理報告"] --> A["附約 A 的審理單元"]
  F --> B["附約 B 的審理單元"]
  A --> C["符合初期癌症定義"]
  B --> D["未符合該附約定義"]
  C --> E["理算與覆核"]
  D --> G["審查拒賠依據"]
  E --> H["理賠決定：核准給付"]
  G --> I["理賠決定：拒賠"]
```

**圖 B　從收件到期限管理**  
每個審理單元分別核對文件。收到原件後仍須判斷是否齊備，補件後追加認定版本。兩種期限的起算依據見[圖 12](#fig-12) 及適用規則。

```mermaid
flowchart TD
  U["理賠審理單元"] --> R["列出應備文件"]
  R --> V["逐項審查原件、替代或免附證明"]
  V --> C{"文件是否齊備？"}
  C -->|尚缺文件| M["追蹤審查期限與補件"]
  M -->|補件或更正| V
  C -->|已齊備| S["記錄齊備日及認定依據"]
  S --> D["依適用規則認定給付期限"]
  S --> T["重列適用的審查期限"]
```

**圖 C　從核賠到本息結清**  
本金與遲延利息可以合併撥款，核對時須分開計算。圖中回到計息的箭頭表示部分付款後重算剩餘本金的利息。實際關聯見[圖 23 至圖 27](#fig-23)。

```mermaid
flowchart TD
  D["理賠決定"] --> O["逐筆給付義務與期次"]
  O --> A["給付權利人分配"]
  A --> P["本金付款部分"]
  A --> C["遲延利息理算"]
  T["給付期限與停計依據"] --> C
  C --> I["遲延利息核定（可為零）"]
  I -->|有應付利息| L["利息付款部分"]
  P --> S14["核准結算"]
  L --> S14
  S14 --> X["理賠請款與實付回報"]
  X -->|部分付款或退匯| C
  X --> Y["核對未付本金、未付利息與應收溢息"]
```

**版本範圍**　本檔涵蓋單一版本完整建庫 DDL。兩版各用獨立空白資料庫，請勿在既有庫重跑。從 0.0.7 升級需先回填義務鍵、事實版本、文件判斷、期限引用、實付本息與收回分攤，再啟用新檢核。無法從舊資料判定時須人工查證。下方既有案例均須補齊本節的核定前置條件。

**業界可核對範圍**　[Oracle Health Insurance 4.24.1](https://docs.oracle.com/en/industries/insurance/health-insurance-components/claims-4.24.1/operations/claims-flow/benefits/select-benefit-specifications.html) 說明逐明細選擇適用給付規格。[HL7 FHIR R4 ClaimResponse](https://hl7.org/fhir/R4/claimresponse-definitions.html#ClaimResponse.item.adjudication) 定義明細審定類別、原因及金額。前者限該產品及版本，後者為交換規格。兩項來源均不足以證實本節跨保單、改判與分段計息的整套流程。評選產品時應要求供應商用同一組輸入示範標準功能、設定與客製範圍，交付歷史結果及分錄供核對。

## 1. 從審理單元決定需要的資料

<a id="org"></a>

### 先列出應審事實，再逐項核定

同一張保單的手術附約按每次手術給付，傷害附約按同一事故合併給付。一次車禍中有三次手術，應列四個審理單元。若第二次手術仍待補件，第三次手術已經核定，不能因給付種類相同而把第二次從待辦移除。

|契約項次|條款的判斷單位|發生鍵示例|目前狀態|理賠員下一步|
|---|---|---|---|---|
|手術附約 03|第一次手術|S01|核准|按已核金額給付|
|手術附約 03|第二次手術|S02|待補件|核對病歷|
|手術附約 03|第三次手術|S03|部分核准|通知核減理由|
|傷害附約 01|整次事故|A01|尚未建立審理單元|建立本次事故的審理單元|

**BR-20　清單與事實。** 收到一份申請先逐項記入 submission_items。每一應處理案件都先建立 claim_item_assignments，再做保障比對。未找到保單者留在 v_unassigned_items，由受理端處理。撤回、轉送另記 WITHDRAWN 或 TRANSFERRED，拆併或轉案用 claim_links 及目的案分派，舊紀錄保留。已成立的審理單元仍需按實際處理結果完成，不能用撤案掩蓋已付款。

1. 按 claim_targets 展開投保清單。依條款和原件建立 benefit_occurrences。一個發生鍵識別一次可獨立審理事實，包含必要的事故、期別、手術、請求人等來源識別，不含明文個資。basis_id 指向可回查的不可變清單。相同事實重送必須沿用原鍵，服務負責從完整來源重建清單、比較項數及判斷合併或拆分。僅有契約項次仍不足以知道實際發生次數。
2. 每個審理單元 只能認領一筆清單事實，同一事實至多一筆審理單元。配對申請與事故，建立個人或群體資格、到期給付、額度歸屬後才開始理算。多人求償分鍵，共同受益於核定後分配。完全不適用的候選，以具證據的篩選單位記載理由，明確未投保的申請可直接作負向比對。
3. v_unreviewed_benefits 中 occurrence_ref 為空代表對象及項次尚未展開，非空代表該次尚未建立審理單元。已建立審理單元而未審完的項目由 v_item_decisions 查閱。兩者都要清理。若來源從未登錄第三次手術，資料庫無法從前兩次自動猜出第三次，須以受理清單和證據交叉核對。
4. 用 claim_calculations.basis_on 選擇規則包。run_basis_dates 可另列 COVERAGE、GROUP、CLAUSE、AMOUNT、ASSESSMENT 日期，限額改由 limit_bases 分計畫列出。各目的未列時沿用主要基準日，GROUP 日期必須先於資格配對。效力、資格、額度分別驗證。若同一項次跨多個保障效力區間且判斷不同，按契約分開審理，單一理算內可用多個額度歸屬日。
5. 修改條款須逐項列在 run_terms。採用項次對應的修改條款版本須與 rule_modifiers 雙向吻合，已停效的條款不得採用。服務依條款確定排除理由及優先序。團險有資格者依單位方案查 plan_benefits，無資格者依查證結果拒賠。未具名對象無法建立審理單元時，保留申請層負向比對及查證原件。

**BR-21　查證、申覆與履行。** snapshot_id 指向當次不可變事實包，應含來源版本、採用值、日期、資格與完整清單，儲存端須能驗證內容及防覆寫。案件已存在截止日前的身分查證裁定時須明選採用版本，逐筆列入 run_identities，理算輸入須由 input_evidence 對應 run_evidence。每個 required_reviews 關卡取最後一次結論，經辦不得授權自己的理算。提交後更正另立版本，禁止覆寫過去採用的事實包。

- 核定送達或依法免通知的原件逐一連 decision_notices。資料庫驗證每次核定至少有一筆及時間順序，服務驗證所有應通知人、法定期限與免通知理由。申覆先關聯原判及 review_evidence，UPHELD 維持原判，REVISED 需有申覆後直接取代原判且已封存的新核定。履行後才可關閉。
- 逐期權利增加且扣除未收追收款後仍有差額才列新增分配。減少時先解決在途款、沖減未付，再對原實付追收。同一受益人同一義務不得用同額補付及追收抵銷。重匯沿用原義務，不另造權利。
- REVISION 限負向改判沖減，其他加減款須先有 settlement_authorizations 授權，調整鍵填授權交易鍵。部署時應僅授權獨立服務建立授權紀錄，建置 DDL 未授予角色權限。利息採起含迄不含，遇停計須拆行，計息分段及停計明細依 BR-23 保存。稅費及抵銷只能扣減。跨幣指令同交易建立 fx_confirmations，依理賠幣合計乘匯率後取指定小數位。不得在本表任意改變給付本金。
- installment_events 控制單一期款，HELD 暫停、RELEASED 恢復、CANCELLED 永久取消。取消前須已處理餘額及在途款。新預占及實付重查最新核定期間與停付狀態。若在途結果未知，暫停後續送款，先對帳。豁免以 waiver_events 登錄實際執行、暫停、恢復或撤銷。

**BR-22　逐帳戶占用。** limit_programs 定義金額、日數、次數或其他計量，僅金額有幣別。limit_scopes 區分個人、標的、事故或由契約端識別的家庭、團體及保單。每一制度依 review_unit_scopes 選定一個共享範圍，再從不重疊的帳戶期間選取。個人、標的及事故比對內部鍵，FAMILY 及 GROUP 依 BR-78 核對成員版本，原件真實性由服務核實。每個範圍須沿用契約端唯一識別，不能為同一共享對象另造額度。

|同一事故更正歸屬年|前版占用|本版占用|本次過帳|
|---|---:|---:|---:|
|前年度|100,000|0|−100,000|
|新年度|0|100,000|+100,000|

有額度限制時先放入各計畫的 limit_bases。v_required_accounts 列出理算、制度與適用帳戶，run_limits 按帳戶記完整目標量，同一制度每期只記一次。NET 制度各期合計須等於本版權利，RULE 由引擎依條款及證據核實用量，拒賠當期用量為零。v_required_movements 以核定、帳戶列出新占用減前版占用，前版獨有的帳戶須負向釋放。所有差額包括零均須提交。不跨審理單元抵銷。額度對象若更正，原審理單元先撤銷及釋放，再立正確歸屬。

<a id="contract-map"></a>

### 契約項次與獨立審理

**一筆 claim_review_units 代表本案中一個可單獨決定的契約給付項次及對象。** 同一項次若有獨立事故或求償人，可再分審理單元。申請人說「車禍住院」時，先保留原件與申請分類。理賠員比對保單後，才知道應審哪些給付。下例為同案同一人的審理畫面，金額為示例。

|投保項次|契約給付項次|承保內容|處理狀態|最新核定|本版權利總額|
|---|---|---|---|---|---:|
|B 醫療附約|01|住院日額|已核定|核准|20,000|
|B 醫療附約|02|加護病房|已核定|拒賠|0|
|B 醫療附約|03|手術|已核定|部分核准|30,000|
|B 醫療附約|04|出院療養|待補件|尚無|—|
|C 傷害附約|01|手術|申覆重審|原核准|10,000|
|D 附加條款|01|特定疾病額外給付|審查中|尚無|—|

B03 與 C01 的給付種類可以相同，各自引用條款與規則，拒賠或重核其中一項不改動另一項。若條款 E 只使 B01 加倍，記入 benefit_term_applications，不再建立另一筆日額。若 E 同時創設獨立請求權，才另列該項次。

**圖 D　承保項目如何對應理賠請求**  
由上往下對照保險契約及送件內容。承保比對成功後才進入逐項審理。只調整日額倍數的條款沿用原給付項目，有獨立請求權的項目則分開核賠。

```mermaid
flowchart TD
  P["保單"] --> C["承保項目（主約、附約、批單）"]
  C --> B["保險給付項目"]
  C --> M["修改條款"] -->|調整既有給付| B
  B --> S["給付適用對象與審理事由"]
  S --> A{"承保比對"}
  R["理賠請求項目"] --> A
  A -->|符合| E["建立理賠審理單元"]
  A -->|未承保| N["記錄比對結果與理由"]
  E --> U["給付要件認定、理算及覆核"]
  U --> D["理賠決定"]
  D -->|核給| F["確認權利人及給付內容"]
  D -->|拒賠| H["記錄拒賠理由並通知"]
```

**BR-17　契約。** 保單內的 coverage_no 識別投保項次。component_kind 區分 BASE、RIDER、ENDORSEMENT。product_ref 指向商品，條款原件、效期及承保金額見 BR-31。coverage_relations 限同一保單，ATTACHED 表依附，MODIFIES 表修改，禁止循環。coverage_benefits 的鍵是承保項目加給付項次，同一種類可重複。benefit_subjects 明列適用對象並以兩組複合外鍵防止跨保障錯配。保障從生效、停效、復效至終止均追加效力點。coverage_status 先以資料截止時間篩選，再取基準日當時最近的生效點，同日按生效時間及登錄時間排序，細節見 BR-32。未知須補查，非有效僅能拒賠。主約停效是否連動附約由承保端依條款展開各項效力，不能一律推定。修改條款適用時，服務須依當時效力及優先順序選用完整規則包。

**BR-18　受理與審理。** 同號證件可並存，claim_identities 連到案件採用的身分查證版本。request_scheme、request_version、request_code 須同時填寫或同時留空。保單已識別但無適用項目時，在 coverage_assessments 留存負向結論、審查人及理由。保單尚未識別時留在受理端，不得虛構案件。每案先登記 claim_targets，再按契約展開候選並登錄發生清單，對可能適用的項目逐一建立審理單元。item_review_units 保留多對多，直接請求不得以 NOT_APPLICABLE 略過裁定。純篩選候選若不適用，登錄 NOT_APPLICABLE 及理由。申請補充採新原件及新評估，已採用之配對不得回填。每份申請是否已送達所有應比對的保單仍由受理端核對。

**BR-19　費用與額度。** expense_allocations 保存原幣分項。run_expenses 使用契約指定的 expense_pool，不得自行分池。實支須有費用分攤、申請行與採用版本，醫療分攤另核對就醫者及事故，定額不登實支耗用。v_current_expenses 列出最新有效裁定的採用行。共用池必須由承保端配置，實支正額核給必須列明認列費用。服務核對實際認列、匯率與支付條件。額度見 BR-22。

#### 理賠員查詢

v_unreviewed_benefits 列出已登錄案件對象在本保單下尚未建立審理單元的給付。v_item_decisions 每筆審理單元一列，保留尚無核定的項目，分列最新流程狀態、核定結果、人員、時間及金額。同時核對未分派申請。$1 是案件鍵，$2 是送件鍵。下列為參數化查詢範例，完整建置腳本在第 6 節。

```sql
select * from v_unassigned_items where submission_id=$2;
select * from v_unreviewed_benefits where claim_id=$1;
select * from v_item_decisions where claim_id=$1
order by coverage_no,benefit_ref,occurrence_ref,review_unit_id;
```

#### 核定、付款與結案的交易順序

1. 先匯入完整契約、效力、規則、對象與額度配置，再受理和建立審理單元。團險核給須有有效 run_group_basis。已確認無資格可用 run_group_basis.exclusion_code 加 run_evidence 正式拒賠。兩種依據互斥，待查時皆不核定。若根本不在承保對象清單，改記申請比對結果。
2. 每次事件認定先登記 incident_revisions，同交易補齊 revision_evidence 及 revision_causes，再交由 run_incidents 引用。採用後不得補掛。理算固定當時的規則、資料截止時間、身分查證及醫療證據。artifact_ref 為 sha256 加冒號及 64 位小寫十六進位摘要，服務須保存並驗算包含引擎、條款與進位方式的規則包。名稱、身分證號、生日或性別都不能取代主體鍵。
3. 依序登錄理算明細、人工調整、資格期間、run_limits 和 run_reviews。最後一關必須為核定人本人的 AUTHORIZED，授權政策、額度及職務分離由服務查核。第一筆授權後即停止補寫理算依據，重算另開理算。現金核定保存本版權利總額，必須等於理算合計，差異先以具理由及經辦人的調整說明。純豁免或無現金拒賠可不填金額。填零時應有合計為零的計算。
4. 核賠交易寫入 claim_decisions、核賠依據及額度過帳，最後以 decision_seals 封存。另以 SERIALIZABLE 交易完成分配及其封存，依 BR-33 獨立結算和支付。後續證據及申覆另開 review_cases，APPEAL 連回原判。後續改判指向同一審理單元最後一版，不能回寫舊判。
5. v_decision_delta 只顯示總額差。v_right_changes 以分配決定及受益人比較本版與前版權利差 right_delta 和實際入帳差 booked_delta，增加建新期款，減少先用 REVISION 沖減未付本金，已支付才用 OVERPAYMENT 配對 recovery_sources。原實付未沖正、同一審理單元且不能重複追收。依 BR-24 分期勾稽，服務另外核對退還義務人、稅費及利息、在途款與匯率。v_current_expenses 列出未被取代且獲核給的理算所用費用。
6. 持續給付複查另開理算，以半開期間 [起日, 迄日) 登錄 FULL、PARTIAL 或 SUSPENDED。曾採用期間的審理單元重核時須重列完整期間。已登錄期間時新期款須以 entitlement_on 落於可付期間。復工比例、所得抵減由既有輸入與規則處理。服務確認應建期間齊全，跨期先拆分。實際付款日、契約應付日及歸屬日各自獨立。
7. 先核定每筆受領明細，再建立指令及所有預占行，提交請款後交由財務端執行付款。FAILED 或 CANCELLED 才釋放失敗預占。逾時保留，成功以實付及明細同交易入帳。v_allocation_posted 依分配顯示應付、實付及未付，v_allocation_balance 再扣在途 in_transit 得可用 available。全額退匯按原交易沖回，已追收者禁止再全額退匯。服務驗證代領授權範圍、有效期及換匯原件。
8. 審理結束可先登錄審理完成狀態，CLOSED 保留給最終結清。逐項清理待辦、準備金及未付與在途金額，再關閉審理單元和案件。獨立追收移交後可繼續。重開按案件、審理單元順序寫 REOPENED 和理由。案件外通知、訴訟移交及跨保單漏件由服務檢查。資料庫只對已匯入的契約、已列對象及申請比對紀錄驗證完整性。

**交易契約。** 採 SERIALIZABLE，按固定順序鎖定案件、審理單元、額度與分配。延後約束留至提交。遇 40001 或 40P01 回滾整筆，重新讀取後以同一冪等鍵有限次重試。提交結果未知先查原鍵。限制直接寫入和 TRUNCATE，禁止事後增補已生效的契約依據或回填虛假登錄時間。

### 組織、團險與理賠派案

**同一位員工可以在出險後調職，理賠也可以轉派其他分公司。** 前者影響團險資格與方案，後者決定誰處理案件。兩條歷程分開記載。通用版與壽險精簡版共用第 15、16 組的 11 張表。

|查詢目的|依據|不能直接推定的事項|
|---|---|---|
|誰是保險公司、團體要保人或經代公司|parties 的 ORG 子型 organizations，加上 party_roles 與特定契約的 policy_roles|企業有業務角色不代表是每張保單的要保人|
|事故當日隸屬哪個單位|party_assignments → organization_units → organizations|目前所屬單位不能替代當時任職|
|當時的單位名稱、分公司及管理層級|unit_names 與 organization_unit_relations|更名不產生新單位，跨法人移轉需新建單位|
|哪些人適用何種方案|group_coverage_units、group_enrollments、enrollment_evidence|任職、具備加保資格及已加保是三項不同事實|
|哪個單位收件、審查及核決|claim_unit_assignments 按 (duty_scheme, duty_code) 分別查詢|不以客戶雇主的部門推定保險公司的承辦單位|

**BR-15　組織與時間。** 組織有自己的主體鍵，單位代碼只在組織內唯一且禁止重用。組織本身不需要另造一個總公司單位。組織為自己擔任業務角色時，可在 party_roles 以自身作為角色所屬組織。只有實際隸屬某單位才新增 party_assignments。單位不重複保存公司名稱、上級名稱或層級深度。直屬關係採單一上級，矩陣式多重管理不在此版本。

- 單位名稱與直接上級採生效點。查詢時只看在資料截止時間前已登錄且已生效的紀錄，依生效日、登錄時間降冪取第一列。上級空值代表已確認為根，無資料則表示未知。以相同基準遞迴取得上級。資料庫拒絕自指及跨組織直接隸屬。服務須鎖定所屬組織，檢查受影響的所有生效區間，拒絕間接循環。
- 任職、角色與加保以起日含、迄日不含處理。當期查詢先取各業務鍵及起日下已知的最新記載，再檢查日期。迄日等於起日表示撤銷錯誤期間。修改起日時，先撤銷舊起日，再另建新期間。禁止更新歷史列，版本鍵須保留。不同單位可兼任，但相同業務鍵下生效期間不可重疊，由服務在同一交易檢查。

**BR-16　團險及派案。** 每張保單的保障與單位配對限定一個方案。部門若繼承上級方案，承保時展開實際適用的單位清單，單位調整時依條款建立新版本。正向資格每次理算只採一個加保版本及一個任職版本。本人加保時 member_id 與 insured_id 相同，眷屬加保時前者是提供資格的員工，後者是實際被保人。證明文件透過 enrollment_evidence 逐份關聯。

- 團險採認時在 run_group_basis 留存兩個版本鍵，排除時只記明理由。其觸發器按 GROUP 日期（未另指定時用 claim_calculations.basis_on）與 knowledge_at 檢查保障、被保險人、資格成員、適用單位、有效期間與較新更正。按事故日判定的保障使用採認的事故日。服務須核對團體要保關係、任職性質、眷屬資格與憑據時效。符合單位方案的團險核給前必須有對應依據，無資格或缺件時可保留待查或拒賠結果。一般個人保單不必建立任何單位或加保關係。
- 保險公司的收件、審查、核決用不同的 (duty_scheme, duty_code)。對每案每項職責，以派案生效時刻及當時已知的登錄時間取最新列，空單位表示撤派。服務應驗證單位屬於獲授權的承辦機構，並依實際核決時點檢查承辦人任職和授權。未完成派案前的單純收件仍由送件紀錄保留。

**靜態案例。** 員工甲 3 月 1 日由 A 部轉調 B 部。其眷屬乙 2 月 20 日出險，4 月 10 日申請。理算使用乙的加保紀錄與甲在 A 部的有效任職，採 A 部方案。若退保日正好是 2 月 20 日，當日已不在該段保障內。案件 4 月 12 日由北區改派南區，原理賠決定的團險方案不受影響。若 5 月追溯更正 2 月任職，保留原 run_group_basis 並重新理算，不覆寫原紀錄。

**從 v0.0.2 移轉。** 由已確認的 ORG 主體建立組織。原通用版 party_role_history 可按組織及有效期間移入 party_roles，只有取得歷史單位證據後才能建立任職。壽險版須補登歷史名冊與當時方案。兩版均不可依現職倒填歷史。新增歷史表採追加列與業務期間，不另加更新鎖。

### 審理單元與核定流程

**一個案件可以同時有已賠、待補件和拒賠的審理單元。** 例如一份申請涉及住院、手術、失能三項保障，可以共用一次事故及原件。住院已付款，手術仍待補件，失能可另行申覆。每項審理單元分別估列準備金、理算、核定及追蹤，只有全部審理單元和未清款項都已處理才可結案。

|資料粒度|何時新增|保留的依據|
|---|---|---|
|案件 policy_claims|按保單受理|案件幣別、更新鎖及獨立歷程|
|審理單元 claim_review_units|某項保障對特定承保對象需獨立處理|理賠請求項目、主張人、事故、準備金及適用保障。最終權利人另由分配決定確認|
|理算 claim_calculations|試算、正式計算或重新評估|規則版本、資料截止時間、採用的事件版本、原件、輸入值及各步金額|
|核定 claim_decisions|審核者採納一次理算|一次理算最多作成一次核定。改判即使數字相同仍需新建理算，舊核定不可覆寫|
|給付 awarded_benefits|核准或部分核准後建立履行義務|一次分配可各有一項現金及豁免義務。現金分期再分人，豁免分保費項目及期間|
|請款與實付回報 payment_requests → payouts|依結算明細預占分配，再記銀行實際入帳|重送沿用冪等鍵。失敗僅留事件，成功才有實付。退匯新增沖正，不刪原交易|

### 設計規則與驗收

**BR-11　理算與時間。** 事件表的 reported_on_date 是首報所載日期。正式理算必須引用當時可知的 incident_revisions，effective_on 表示業務日期，recorded_at 表示登錄時間。每事件同一登錄時刻只能有一筆。以資料截止點落在 [recorded_at, known_until) 的版本為準，空上限表示仍是目前所知。若 1 月 10 日登錄身故日 1 月 1 日，2 月 10 日更正為去年 12 月 31 日，回查 1 月 15 日仍應取得原認定。更正後須重選承保項目及規則，必要時另建對應版本的案件。這種時間追蹤只涵蓋已建模的事實。

規則包按業務有效區間及登錄時點判定，包內容與計算引擎版本由不可變原件追溯。每個輸入項目保存數值或代碼其一，單位由規則定義。相同規則版本可供多次理算使用。服務應在核定前封存輸入和明細集合，拒絕跨審理單元、未來憑據、使用同一事件兩版或核定後追加明細。拒賠和純豁免仍有資格審查紀錄，但可無金額行。

|步驟|理賠幣增減額|理算依據|
|---|---:|---|
|住院|20,000|10 日乘以日額 2,000|
|加護加成|6,000|3 日乘以加成 2,000|
|手術|30,000|按當時手術表|
|自負額|−3,000|同次事故扣一次|
|超限扣減|−5,000|按已用額及剩餘上限|

範例試算為 48,000。原始步驟各一列，人工差額另列並留人員及理由。理算觸發器驗證規則有效期、當時可得憑據及所選事件認定。服務須禁止回填虛假的登錄時間，核定前禁止更換審理單元基礎資料，首次理算後凍結審理單元、事件對應及原始日期。當多個核定時間相同時，服務拒絕同一審理單元的重複時間。每次採用的共享限額與已用額必須鎖定後再核對，規則包應指出限額歸屬。理算建議是核定的依據，不能直接當成已付金。

**BR-12　歷程與給付。** 每一管理對象各自從事件 1 起，按事件序號遞增。服務先鎖父列再讀取最後序號和狀態，同一交易檢查轉移並附加新事件。鍵值防重，轉移規則由服務保護。作廢、失敗及重啟必填理由。案件與審理單元分開判定，給付碼不能推定目前狀態。

|對象|可行路徑範例|必須阻止|
|---|---|---|
|案件|受理 → 審查中 → 部分完成 → 結案 → 重啟|仍有未結審理單元直接結案|
|審理單元|待查 → 補件 → 理算 → 核定 → 部分支付 → 結清，或拒賠後申覆重啟|已拒賠的核定產生給付，豁免義務產生現金期款|
|支付|建立 → 送出 → 成功，或失敗後重新送出|重複入帳、失敗後繼續占用、成功後直接刪款|

**BR-13　支付、沖正及回收。** 每筆指令指定一位主要實收人，各行引用 [BR-81](#recipients) 的受領明細。按理賠幣分別核對分配和受領人兩層的本金、利息可用額，均需扣除淨實付和在途預占。服務須鎖定分配，逐項核對實付和指令完整對應、代領權、換匯、金額與冪等鍵。銀行回報不符時保留差異並暫停後續支付。全額退匯按原支付唯一沖正，部分溢付另建應收及分次回收，不能同時全額沖回。準備金沖正增加反向過帳及唯一配對，服務禁止循環或重複扮演原筆與反向筆。回收款獨立對帳，不從原核准額扣回。

### 新增檢視表字典

|檢視表|輸出與用途|
|---|---|
|v_incident_history|revision_id 定位版本，incident_id 定位事件，effective_on 保存當時認定日期，recorded_at 與 known_until 界定認知區間|
|v_calculation_totals|run_id 定位試算，line_total 為步驟合計，manual_total 為人工調整，suggested_amount 直接讀取服務結果，明細合計只供對帳|
|v_allocation_balance|allocation_id 定位分配，payable 為含加減款應付，paid 為扣除整筆沖正及逐次退回後的已付，outstanding 為本金及利息未付合計，溢息另記 interest_receivable，in_transit 為在途預占，available 為可再支付。只顯示各筆分配，重審時不得將不同版次直接加總|

### 歷史資料整理

舊 subclaims 需逐案辨識可獨立核賠的項目。1 對 1 時可沿用鍵，多審理單元須先分攤準備金及既付款，禁止複製合計。舊決定需先追查原理算、規則版本與當時輸入。按原期款或豁免建立履行義務，付款須對上原支付指令。缺證資料留在受控暫存區待補，禁止捏造查核時點。按案件及幣別核對準備金、應付、已付、退匯與回收，再切換。以下是空白資料庫 的建置文件，不提供原地升級腳本。

**BR-14　通用版擴充。** review_unit_losses 明列審理單元採用的損失，定損及分攤必須屬於此集合。每一調查、補件、申覆或訴訟各一列，終結前可無結果。服務確認終結時間不早於受理，停計按法域合併重疊區間。每筆過帳以唯一來源鍵回查原交易，傳票與借貸分錄同交易建立，延後觸發器按幣別驗證非空且借貸平衡。傳票封存後應禁止追加行。

### 給付場景

理賠從保單案件和審理單元開始。事故申請透過理賠請求項目連到事件。依約到期可直接建立審理單元，無須虛構事故、就醫紀錄或送件。每一審理單元獨立核定。**下列非醫療給付均可在住院、病房、診斷、手術、量表及收據表完全空白時完成核定。**

|給付情境|要保存的獨立事實|核定與執行|
|---|---|---|
|一般身故、宣告死亡、喪葬費用|事件記死亡日，`death_findings` 逐次登錄通報、證明或宣告及撤銷。宣告所定死亡日與查證時間分開|用 `decision_deaths` 指定採信版本。喪葬若依實支核付，費用證明與限額計算回查理算來源|
|意外身故或傷害|受傷和死亡可分兩個日期，`incident_links` 串聯事件，`revision_causes` 逐筆記成因|不同保障分案，`decision_causes` 分別記各原因是否採信，不能由身故分類直接推定意外責任|
|失能、加重、工作能力喪失|用 `functional_findings` 逐項記版本化判準、等級或能力結果、生效日及憑據|用 `decision_findings` 分別指向既往及本次認定，補差額以本次核定為準|
|長期照護、失能扶助|保存起始資格與複評，每次複評可有多項結果|每期以 `installment_findings` 連結實際採用的複評，未達續付條件不可撥款|
|滿期、生存、祝壽|用 `benefit_due_events` 保存條款到期日和受查人。需要生存條件時以 `survival_checks` 留證|用 `decision_survival` 鎖定核定時證明，核准後按權利人分配|
|年金、分期保險金|一個起領審理單元，`benefit_installments` 每期一列|保證期與需查生存的期次依條款分開處理。`installment_survival` 保存當期查核|
|保費豁免|用 `premium_waivers` 逐筆記錄免繳的主附約保費項目與期間|核准後通知保費系統。不建立零元本金、分配或銀行交易|
|團險、眷屬保障|用 `policy_roles` 區別要保單位與成員，`member_eligibility` 定位個別憑證與適用保障期間|與身故、失能等審理單元組合。禁止直接拿團體保單期間取代個人資格|
|投資型保單|用 `fund_redemptions` 逐筆記成交、評價日、標的、單位及淨額|投資部位可與保證給付併存，不能將贖回淨額直接當成總保險金|
|重大疾病、住院、手術、實支實付|依給付需要選用第 15、16 組資料。重大疾病可只有確診，不要求住院|同一事故可多次住院，病房按期間登錄。按理賠請求項目指定住院及收據費用行|
|車體、火災、財物損害|同一事故下按受損主體及財物分列損失。保單列明標的與他人受損財物分開記錄|按保障核損，再按自負額、限額及條款決定實賠|
|第三人責任、人傷及營業損失|同一事故可同時有法人、自然人、多個受損物及多位責任方|逐項核損並判定責任比例。人傷可引用第 15、16 組醫療資料，純財損不建任何醫療列|

**金額只保存在有獨立依據的層級。** 一次金是一個期次。核定額按期保存，受益人分配保存個別本金，實付金額以銀行回報為準。拒賠沒有應付期次。到期日是契約條件，應付日是履行期限，付款日是實際交易日，三者可不同。

### 業務規則與設計假設

- **BR-01　身分查證。** 已確認自然人與組織共用識別，同號可以並存。假設本庫只保留目前核實的身分、來源申報及覆核決定。識別制度碼由管理目錄配發，範圍涵蓋法域、核發者及種類。證號單獨或加上生日與性別都不能作唯一鍵。
- **BR-02　收件。** 已確認一份可申請多項，一次事故可有多種性質及成因。項目可重複，每項可跨事故和審理單元。申請角色只記在項目層。一次事故可有零至多名已辨識當事人，透過 incident_parties 及 incident_roles 記錄各方。原件申請人與事故責任方是不同事實。假設送件及項目鍵在首次匯入時固定，重送沿用原鍵。
- **BR-03　事件證據。** 每一身故查證以事故關係人及查證時間識別。功能認定和生存查核均可多次作成。前後事件關係只說明事實次序，契約因果另由裁定記錄。
- **BR-04　醫療。** 已確認一次事故可有多次住院，無須追蹤轉診流程。住院、評估及處置各自定位就醫者。費用依分攤對應就醫。量表版次只在量表內唯一，指標碼只在特定版本內有意義。數值的單位由該版指標規範決定。
- **BR-05　契約與核定。** 每一案件適用一張保單，個案可另約理賠幣別。契約內一個保障可含多種給付。申請的給付與實際建立的審理單元可不同。同一審理單元限一個到期基準及一個適用成員期間，有多段資格需分案。成員憑證可跨多段期間。同一理算至多一筆裁定，改判新增裁定。
- **BR-06　採信及履行。** 每次核定至多採信一份最終死亡查證及一份到期生存查核。兩位受查人應分案。成因、失能、長照、保費項目與投資成交均可多筆。單一成交限歸屬一次裁定。
- **BR-07　受益與支付。** 同一次裁定對每位權利人作一項最終資格認定。每一期對同一權利人一筆分配。已核定期款可分次撥付或合併撥付，單筆支付只有一名實收人。調整明細鍵僅在個別分配下唯一。

- **BR-08　產險。** 受損者與責任方各自使用主體鍵。每項損失只屬一位受損者，至多指定一件受損財物。同一財物可有不同權利人的損失。列明標的由保單下各項保障的承保關聯取得，實際保障與除外條款仍以契約核對。核損額使用案件理賠幣別。

- **BR-09　保險標的。** 每一項保障屬於一張保單，保單內的保障項次唯一。每一標的恰有一個子型，可跨多個保障沿用。同一具名主體或財物只登錄一個相應的直接標的。責任範圍與利益參照只在所屬主體內唯一。群體規則鍵識別完整且不可變的資格定義。每一審理單元核定一個保障、標的與給付項目組合，同一組合可有多個審理單元。

- **BR-10　多來源憑據。** 每份文件、訊息或通報按來源及版次獨立登錄。每筆查證可引用多份憑據，每份憑據也可支持多項事實。以下採用「來源、外部紀錄鍵、版本鍵」共同識別一份原件版本的假設，外部紀錄鍵只需在該來源內能定位文件。版本鍵只在該文件內有意義。

<a id="locking"></a>

### 通用更新鎖與業務版次

|欄位|用途|何時變更|
|---|---|---|
|lock_version|同一列的樂觀鎖，bigint 必填，預設 1|每次成功更新加一，無須也不可用它辨識歷史文件|
|evidence_records.version_ref|來源原件版本|收到更正版本時新增憑據|
|clause_versions.version_code|條款版次|條文修訂建新版，保額變動另記承保條件|
|assessment_metrics.version_code|量表計分標準版次|量表規則改版時登錄新版指標|

**按寫入方式配置。** 以下列出可更新表。原 373 張表的寫入規則見第 3 節，簽核表另見 BR-84。

|方式|適用對象|資料庫與寫入端的責任|
|---|---|---|
|更新鎖，22 表|policies、parties、persons、evidence_sources、evidence_types、claim_submissions、submission_items、incidents、incident_parties、medical_encounters、ward_segments、procedures、assessments、assessment_results、expense_documents、expense_lines、risk_objects、policy_claims、claim_review_units、benefit_due_events、member_eligibility、losses|其中 18 表由歷程投影，只允許直接遞增鎖。資料庫檢查初值及遞增值並禁止直接刪除。寫入端比對原版次、禁止修改識別鍵，結案後不得改寫已採信事實|
|配對投影，15 表|以第 3 節列明的父列為準|只許透過歷程投影建立或撤銷。改掛涉及兩個父列時，依鍵排序並檢查兩者。incident_links 以 prior_id 對應的事故為管理端|
|僅新增，327 表|來源版本、查證及核定歷程、契約依據、準備金異動、已核定款項及支付等|拒絕 UPDATE 和 DELETE。改判或改版須建立新紀錄，已定案的引用集合也不得任意補掛。舊交易的更正依業務沖正或外部帳務更正程序處理|

<a id="evidence"></a>

### 從查證結果追到多份來源

以身故為例，`death_findings` 保存一次查證的結果，`death_finding_evidence` 保存該次查證引用的各份文件，`evidence_records` 指向可回查的原件版本。關聯表同時參照當事人與查證時間，避免日後補件改寫先前查證。第 2 組列出原件，各階段分列憑據關聯。

|查證|引用的憑據|保存方式|
|---|---|---|
|第一次收到公會通報|E1 公會通報|查證結果 REPORTED，一列引用|
|同一人完成複核|E1 公會通報、E2 醫院診斷書、E3 死亡證明書|另建一次查證，新增三列引用。E1 沿用原鍵|
|同一份診斷書也支持確診|E2 醫院診斷書|由 diagnosis_evidence 連到實際確診，不再登錄一次 E2|
|補發修正版|E4 為 E3 的新版|同一來源與外部紀錄鍵，使用新版本鍵。新查證引用 E4，舊查證仍指 E3|

上例 E1 至 E4 為簡寫。通報與診斷書可提供線索，確認死亡仍須符合適用的查證規則。查證結果碼不代表文件類型，也不因收到某類文件自動轉為已確認。

**來源、內容與出具者分開。** `evidence_sources` 表示可以回查的通報或歸檔管道，`evidence_types` 表示文件或訊息的內容種類。公會系統轉送醫院出具的診斷書時，來源是公會管道，類型是診斷書，出具者是醫院。公會自行發出通報時則記通報類型。來源及類型均由目錄新增資料，不必修改表結構或枚舉值。

**收件與採信分開。** `item_evidence` 記申請附了哪些文件，查證關聯記各次認定使用了哪些文件。裁定透過已採用的查證關係追溯原件，`decision_evidence` 只記裁定另行直接引用的證明。憑據可在申請前先收到。批次通報中每一項身分申報由原件版本與項次唯一定位，覆核另查的證明記入 `identity_review_evidence`。

**串接方式。** 收件端按來源、紀錄鍵、版本鍵查找或新增憑據，重送沿用同一個 evidence_id，再以業務表的完整主鍵逐列關聯。原件由授權儲存庫保存。紙本先歸檔取得可查的紀錄及版本鍵。無法保證版本可回查的來源須先保存不可變副本。不同來源轉送同一文件時保留各自的傳遞紀錄，不以檔名合併，覆核時也不可當成兩項獨立佐證。

<a id="subjects"></a>

### 一份保單如何承保不同標的

`policies` → `policy_coverages` → `coverage_subjects` → `insured_subjects`。完整分圖及字典見第 3、4 組，審理單元及群體資格見第 5、10、11 組。

|同一版汽車保單的保障|保險標的|子型記錄|
|---|---|---|
|車體損失|車輛 A|PROPERTY，`subject_properties.object_id` 指向該車|
|具名駕駛傷害|駕駛 B 本人|PARTY，`subject_parties.party_id` 直接指向既有主體|
|第三人責任|公司 C 就指定車輛使用所負的法律責任|LIABILITY，`subject_liabilities` 指定 C 與責任範圍|
|乘客傷害|符合該車乘客資格條款的人|GROUP，`subject_groups.rule_ref` 指向完整條件版本|

營業中斷可另以 INTEREST 及 `subject_interests` 表達公司 C 某營業場所的收益利益。C 的直接標的、法律責任及經濟利益使用不同標的鍵。要保人、受益人及代理人等契約或支付角色本身不會建立承保關係。人身保障仍須依商品條款核對自然人資格。

**從申請到核定。** 一份申請涉及車體和第三人責任時，可在同一案件建立兩個審理單元。每個審理單元直接填一組 `(coverage_id, subject_id)`，由複合外鍵對應承保清單。第三人受損財物仍由 `losses.object_id` 記錄，無須把受損物掛入責任保障。多個受損物可以在同一審理單元分項定損。若同一請求涉及多個須分別審定的標的，用 `item_review_units` 連至多個審理單元。合併限額與自負額仍須按條款共用，不可因拆案重複計算。

**未具名群體。** 承保時只記規則，無須虛構乘客或預建全員名冊。受理後透過 `member_eligibility.party_id` 指定實際成員，證明由 `member_eligibility_evidence` 逐份關聯。按事件核對者可不填加退保日，按期間核對者必須提供生效日。同一群體不同成員分案。具名成員直接引用 PARTY 標的。

### 收據如何定位住院

費用明細可拆成多筆分攤，每筆可依實際情況連結就醫。照護類別取自就醫紀錄，原件註記留在來源證據。

**檢視表 v_receipt_care** 每張費用憑證一列，以下均為查詢輸出。

|欄位|型別|必要性|
|---|---|---|
|receipt_ref|text|定位原收據|
|care_scope|text|INPATIENT、NON_INPATIENT、MIXED、UNKNOWN，辨別純住院、純非住院、兩者兼有及待查。已有兩類證據即為混合，其餘有未知行則待查|
|stay_count|bigint|不同已連住院數，避免把同次住院的多筆費用重複計數|
|unresolved_lines|bigint|未連實際就醫的費用行數。空收據為零行且分類未知|

### 事故、主體與財物

`incidents` 僅保存事故鍵與日期。`incident_parties.party_id` 參照 `parties.party_id`，允許個人和組織同時參與。醫療、身故與失能引用 `incident_party_id` 來識別事件中的特定人。生存查核以同名 `party_id` 參照自然人子表。契約到期對象則參照通用主體。車、建物及貨物在 `risk_objects`，不可編成虛構法人。

例如公司甲的車撞壞公司乙的倉庫並造成一人受傷。事故一列，兩家公司與傷者各一列事故關係人，另記所涉駕駛。車與倉庫各有一筆財物。車損、倉庫受損、人傷各建一筆損失。第三人倉庫無須列入甲的承保清單。倉庫估價作核損依據。倉庫維修發票與傷者實支共用費用行，前者按分攤連至倉庫損失，後者按分攤連至就醫。



<a id="erd"></a>

## 2. 關係圖

**讀圖方式**　每個圖框同時顯示英文表名與繁體中文名稱，圖下的英文表名可直接開啟欄位字典。框內依序列出資料型別、英文欄位、鍵別及中文用途。只顯示名稱的方框代表其他分圖詳列的關聯表。每條線由被參照表連至持有外鍵的表，線上的中文標籤指出關聯依據。

|圖例|讀法|
|---|---|
|PK、FK、UK|主鍵、外鍵、唯一鍵。多欄可能共同成鍵，完整組合見第 3 節|
|雙直線、圓圈加直線、圓圈加分叉|恰好一筆、零或一筆、零或多筆|
|實線、虛線|外鍵全部屬於子表主鍵時畫實線，其他外鍵畫虛線。是否必填看端點及字典|


|業務順序|資料字典|相依檢核|
|---|---|---|
|[1　主體與組織](#fig-1)|[欄位](#dict-1)|[鍵](#nf-1)|
|[2　憑據與身分查證](#fig-2)|[欄位](#dict-2)|[鍵](#nf-2)|
|[2p　事實寫入交易](#fig-2p)|[欄位](#dict-2p)|[候選鍵](#nf-2p)|
|[2h　事實與關聯更正](#fig-2h)|[欄位](#dict-2h)|[鍵](#nf-2h)|
|[2a1　主體版本明細 1](#fig-2a1)|[欄位](#dict-2a1)|[鍵](#nf-2a1)|
|[2c　聯絡點與送達偏好](#fig-2c)|[逐欄說明](#dict-2c)|[候選鍵](#nf-2c)|
|[3　契約與承保對象](#fig-3)|[欄位](#dict-3)|[鍵](#nf-3)|
|[3r　契約間關係](#fig-3r)|[逐欄說明](#dict-3r)|[候選鍵](#nf-3r)|
|[4　險種、附約與給付項目](#fig-4)|[欄位](#dict-4)|[鍵](#nf-4)|
|[4s　契約受益人指定](#fig-4s)|[逐欄說明](#dict-4s)|[候選鍵](#nf-4s)|
|[4a　條款適用、承保效期與金額](#fig-4a)|[欄位](#dict-4a)|[鍵](#nf-4a)|
|[4b　契約期間與承保對象效力](#fig-4b)|[欄位](#dict-4b)|[鍵](#nf-4b)|
|[4c　計畫版本與投保選擇](#fig-4c)|[欄位](#dict-4c)|[鍵](#nf-4c)|
|[5　團險與方案](#fig-5)|[欄位](#dict-5)|[鍵](#nf-5)|
|[5h1　財物版本明細 1](#fig-5h1)|[欄位](#dict-5h1)|[鍵](#nf-5h1)|
|[5p　條款給付約束](#fig-5p)|[欄位](#dict-5p)|[候選鍵](#nf-5p)|
|[6　給付規則與判準](#fig-6)|[欄位](#dict-6)|[鍵](#nf-6)|
|[6d　自負額約定與共用範圍](#fig-6d)|[欄位](#dict-6d)|[鍵](#nf-6d)|
|[6p　必要產險事實](#fig-6p)|[欄位](#dict-6p)|[鍵](#nf-6p)|
|[6r　規則需要的資料](#fig-6r)|[欄位](#dict-6r)|[鍵](#nf-6r)|
|[7　限額設定](#fig-7)|[欄位](#dict-7)|[鍵](#nf-7)|
|[8　受理與分案](#fig-8)|[欄位](#dict-8)|[鍵](#nf-8)|
|[8n　公司案號與子案](#fig-8n)|[欄位](#dict-8n)|[鍵](#nf-8n)|
|[9　事故與成因](#fig-9)|[欄位](#dict-9)|[鍵](#nf-9)|
|[9p　產險事實、標的與巨災](#fig-9p)|[欄位](#dict-9p)|[鍵](#nf-9p)|
|[9g　地點與風險評估](#fig-9g)|[逐欄說明](#dict-9g)|[候選鍵](#nf-9g)|
|[10　審理單元與派案](#fig-10)|[欄位](#dict-10)|[鍵](#nf-10)|
|[10p　索賠提出與法律程序](#fig-10p)|[欄位](#dict-10p)|[鍵](#nf-10p)|
|[11　承保效力與資格](#fig-11)|[欄位](#dict-11)|[鍵](#nf-11)|
|[10m　共享限額成員資格、保留款指派](#fig-10m)|[欄位](#dict-10m)|[候選鍵](#nf-10m)|
|[12　補件與給付期限](#fig-12)|[欄位](#dict-12)|[鍵](#nf-12)|
|[12s　補件影響範圍](#fig-12s)|[欄位](#dict-12s)|[鍵](#nf-12s)|
|[12h1　案件版本明細 1](#fig-12h1)|[欄位](#dict-12h1)|[鍵](#nf-12h1)|
|[12h2　案件版本明細 2](#fig-12h2)|[欄位](#dict-12h2)|[鍵](#nf-12h2)|
|[12h3　案件版本明細 3](#fig-12h3)|[欄位](#dict-12h3)|[鍵](#nf-12h3)|
|[12h4　案件版本明細 4](#fig-12h4)|[欄位](#dict-12h4)|[鍵](#nf-12h4)|
|[13　準備金](#fig-13)|[欄位](#dict-13)|[鍵](#nf-13)|
|[13b　準備金送核與換算](#fig-13b)|[欄位](#dict-13b)|[鍵](#nf-13b)|
|[14　專項查證](#fig-14)|[欄位](#dict-14)|[鍵](#nf-14)|
|[15　診療及臨床事實](#fig-15)|[欄位](#dict-15)|[鍵](#nf-15)|
|[15a　事故時點、治療場次與部位](#fig-15a)|[欄位](#dict-15a)|[鍵](#nf-15a)|
|[15r　非人身標的受診歸屬](#fig-15r)|[逐欄說明](#dict-15r)|[候選鍵](#nf-15r)|
|[16　通用費用憑證與分攤](#fig-16)|[欄位](#dict-16)|[鍵](#nf-16)|
|[16h1　醫療版本明細 1](#fig-16h1)|[欄位](#dict-16h1)|[鍵](#nf-16h1)|
|[16h2　費用與就醫關聯歷程](#fig-16h2)|[欄位](#dict-16h2)|[鍵](#nf-16h2)|
|[17　損失與責任](#fig-17)|[欄位](#dict-17)|[鍵](#nf-17)|
|[18　給付要件認定](#fig-18)|[欄位](#dict-18)|[鍵](#nf-18)|
|[18a　契約給付事件與持續資格](#fig-18a)|[欄位](#dict-18a)|[鍵](#nf-18a)|
|[18b　給付選擇與互斥範圍](#fig-18b)|[欄位](#dict-18b)|[鍵](#nf-18b)|
|[18c　跨保單分攤與其他保險給付](#fig-18c)|[欄位](#dict-18c)|[鍵](#nf-18c)|
|[18d　他保付款事件](#fig-18d)|[欄位](#dict-18d)|[鍵](#nf-18d)|
|[19v　核定金額基礎、理算採用成員資格、理算交易快照](#fig-19v)|[欄位](#dict-19v)|[候選鍵](#nf-19v)|
|[19　理算基準與採信](#fig-19)|[欄位](#dict-19)|[鍵](#nf-19)|
|[19a　理算採用的契約與事件依據](#fig-19a)|[欄位](#dict-19a)|[鍵](#nf-19a)|
|[19p　理算採用產險事實](#fig-19p)|[欄位](#dict-19p)|[鍵](#nf-19p)|
|[19h　理算採用事實歷程](#fig-19h)|[欄位](#dict-19h)|[鍵](#nf-19h)|
|[19r　事實核對與重算封存](#fig-19r)|[欄位](#dict-19r)|[鍵](#nf-19r)|
|[20　理算與前項給付](#fig-20)|[欄位](#dict-20)|[鍵](#nf-20)|
|[20a　分攤與理算步驟](#fig-20a)|[欄位](#dict-20a)|[鍵](#nf-20a)|
|[20b　分段理算與契約更正](#fig-20b)|[欄位](#dict-20b)|[鍵](#nf-20b)|
|[20d　自負額扣抵](#fig-20d)|[欄位](#dict-20d)|[鍵](#nf-20d)|
|[21　覆核與例外](#fig-21)|[欄位](#dict-21)|[鍵](#nf-21)|
|[21n　通知送達途徑](#fig-21n)|[逐欄說明](#dict-21n)|[候選鍵](#nf-21n)|
|[22　核賠與通知](#fig-22)|[欄位](#dict-22)|[鍵](#nf-22)|
|[22a　額度保留、履行與承保異動](#fig-22a)|[欄位](#dict-22a)|[鍵](#nf-22a)|
|[22b　受益權分配決定與封存](#fig-22b)|[欄位](#dict-22b)|[鍵](#nf-22b)|
|[23　給付權利與義務](#fig-23)|[欄位](#dict-23)|[鍵](#nf-23)|
|[23s　核定分配方法與比例](#fig-23s)|[逐欄說明](#dict-23s)|[候選鍵](#nf-23s)|
|[23a　擔保權與清償順位](#fig-23a)|[欄位](#dict-23a)|[鍵](#nf-23a)|
|[20r　他保費用採用與複查](#fig-20r)|[逐欄說明](#dict-20r)|[候選鍵](#nf-20r)|
|[23r　抵押債權優先資格](#fig-23r)|[逐欄說明](#dict-23r)|[候選鍵](#nf-23r)|
|[23p　分配例外憑證](#fig-23p)|[欄位](#dict-23p)|[候選鍵](#nf-23p)|
|[24　分期與分配](#fig-24)|[欄位](#dict-24)|[鍵](#nf-24)|
|[24r　給付受領指定、給付受領明細、受領依據](#fig-24r)|[欄位](#dict-24r)|[候選鍵](#nf-24r)|
|[25　遲延利息](#fig-25)|[欄位](#dict-25)|[鍵](#nf-25)|
|[25a　債權抵銷與付款前結算](#fig-25a)|[欄位](#dict-25a)|[鍵](#nf-25a)|
|[26　付款與退匯](#fig-26)|[欄位](#dict-26)|[鍵](#nf-26)|
|[26s　理賠請款與財務回報](#fig-26s)|[逐欄說明](#dict-26s)|[候選鍵](#nf-26s)|
|[26a　實付與承保效力](#fig-26a)|[欄位](#dict-26a)|[鍵](#nf-26a)|
|[26b　聯名支付工具](#fig-26b)|[欄位](#dict-26b)|[鍵](#nf-26b)|
|[26r　銀行逐次退匯](#fig-26r)|[逐欄說明](#dict-26r)|[候選鍵](#nf-26r)|
|[27　追收與抵銷](#fig-27)|[欄位](#dict-27)|[鍵](#nf-27)|
|[27a　未付權利移轉](#fig-27a)|[欄位](#dict-27a)|[鍵](#nf-27a)|
|[27h　異動影響複查](#fig-27h)|[欄位](#dict-27h)|[鍵](#nf-27h)|
|[27r　重算比對](#fig-27r)|[欄位](#dict-27r)|[鍵](#nf-27r)|
|[28　結案後複查](#fig-28)|[欄位](#dict-28)|[鍵](#nf-28)|

<a id="fig-1"></a>

### 1　主體與組織

辨識自然人與法人，還原單位沿革。 [查閱欄位](#dict-1)

```mermaid
erDiagram
  direction TB
  parties["parties　主體"] {
    uuid party_id PK "主體鍵"
    text party_kind "主體類別"
    text display_name "登錄名稱"
    bigint lock_version "更新鎖版次"
  }
  persons["persons　自然人"] {
    uuid party_id PK, FK "自然人鍵"
    date birth_date "出生日期"
    text gender_scheme "代碼表識別"
    text gender_code "證載性別碼"
    bigint lock_version "更新鎖版次"
  }
  party_identifiers["party_identifiers　主體識別資料"] {
    uuid party_id PK, FK "持有人"
    text identifier_scheme PK "證件制度碼"
    text identifier_number PK "標準化識別號碼"
  }
  organizations["organizations　組織"] {
    uuid party_id PK, FK "組織鍵"
  }
  organization_units["organization_units　組織單位"] {
    uuid unit_id PK "單位鍵"
    uuid organization_id FK, UK "所屬組織"
    text unit_code UK "組織內代碼"
  }
  unit_names["unit_names　單位名稱"] {
    uuid unit_id PK, FK "單位鍵"
    date valid_from PK "名稱生效日"
    timestamptz recorded_at PK "登錄時間"
    text unit_name "單位名稱"
  }
  organization_unit_relations["organization_unit_relations　單位關聯"] {
    uuid child_unit_id PK, FK "下級單位"
    date valid_from PK "異動生效日"
    timestamptz recorded_at PK "登錄時間"
    uuid parent_unit_id FK "直接上級"
  }
  party_roles["party_roles　組織角色"] {
    uuid party_id PK, FK "角色持有人"
    uuid organization_id PK, FK "角色所屬組織"
    text role_scheme PK "代碼表識別"
    text role_code PK "業務角色"
    date valid_from PK "起始日"
    timestamptz recorded_at PK "登錄時間"
    date valid_until "終止首日"
  }
  party_assignments["party_assignments　任職及成員歸屬"] {
    uuid assignment_id PK "任職版本鍵"
    uuid party_id FK, UK "人員鍵"
    uuid unit_id FK, UK "所屬單位"
    text assignment_scheme UK "代碼表識別"
    text assignment_code UK "任職性質"
    date valid_from UK "生效日"
    timestamptz recorded_at UK "登錄時間"
    date valid_until "離任首日"
  }
  parties ||--o| persons : "自然人鍵"
  parties ||--o{ party_identifiers : "持有人"
  parties ||--o| organizations : "組織鍵"
  organizations ||..o{ organization_units : "所屬組織"
  organization_units ||--o{ unit_names : "單位鍵"
  organization_units ||--o{ organization_unit_relations : "下級單位"
  organization_units |o..o{ organization_unit_relations : "直接上級"
  parties ||--o{ party_roles : "角色持有人"
  organizations ||--o{ party_roles : "角色所屬組織"
  persons ||..o{ party_assignments : "人員鍵"
  organization_units ||..o{ party_assignments : "所屬單位"
```



<a id="fig-2"></a>

### 2　憑據與身分查證

由原件記載查到候選主體與查證依據。 [查閱欄位](#dict-2)

```mermaid
erDiagram
  direction TB
  parties["parties　主體"]
  evidence_sources["evidence_sources　憑據來源"] {
    text source_code PK "來源代碼"
    text source_name "來源名稱"
    bigint lock_version "更新鎖版次"
  }
  evidence_types["evidence_types　憑據類別"] {
    text type_scheme PK "代碼表識別"
    text type_version PK "代碼表版本"
    text type_code PK "類型碼"
    text type_name "類型名稱"
    bigint lock_version "更新鎖版次"
  }
  evidence_records["evidence_records　來源憑據"] {
    uuid evidence_id PK "來源憑據鍵"
    text source_code FK, UK "來源代碼"
    text source_ref UK "外部紀錄鍵"
    text version_ref UK "來源版本鍵"
    text type_scheme FK "代碼表識別"
    text type_version FK "代碼表版本"
    text type_code FK "內容類型"
    uuid issuer_party_id FK "出具主體"
    timestamptz received_at "首次收件時間"
  }
  identity_evidence["identity_evidence　待查證身分記載"] {
    uuid identity_entry_id PK "身分記載鍵"
    uuid evidence_id FK, UK "來源憑據鍵"
    integer entry_no UK "來源項次"
    text party_kind "來源申報類別"
    text identifier_scheme "來源證件制度"
    text identifier_number "來源號碼比對值"
    date birth_date "來源所載生日"
    text gender_scheme "代碼表識別"
    text gender_code "來源所載性別"
  }
  identity_reviews["identity_reviews　身分查證結果"] {
    uuid identity_entry_id PK, FK "來源鍵"
    timestamptz reviewed_at PK "裁定時間"
    uuid party_id FK "核定主體"
    text reviewer_ref "覆核人"
    text reason_code "裁定依據"
  }
  identity_review_evidence["identity_review_evidence　身分查證憑據"] {
    uuid identity_entry_id PK, FK "身分記載鍵"
    timestamptz reviewed_at PK, FK "裁定時間"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  evidence_sources ||..o{ evidence_records : "來源代碼"
  evidence_types ||..o{ evidence_records : "內容類型"
  parties |o..o{ evidence_records : "出具主體"
  evidence_records ||..o{ identity_evidence : "來源憑據鍵"
  identity_evidence ||--o{ identity_reviews : "來源鍵"
  parties |o..o{ identity_reviews : "核定主體"
  evidence_records ||--o{ identity_review_evidence : "來源憑據鍵"
  identity_reviews ||--o{ identity_review_evidence : "身分查證結果複合鍵"
```



<a id="fig-2p"></a>

### 2p　事實寫入交易

[欄位](#dict-2p) · [正規化](#nf-2p) · [業務規則](#retest)

```mermaid
erDiagram
  direction TB
  fact_transactions["fact_transactions　事實寫入交易"] {
    uuid change_id PK, FK "事實異動鍵"
    xid8 writer_xid "來源頂層交易鍵"
    timestamptz ingested_at "實際入庫時間"
  }
  fact_changes ||--o| fact_transactions : "事實異動鍵"
```

<a id="fig-2h"></a>

### 2h　事實與關聯更正

BR-54　每筆異動保留前版、業務起日、登錄時間、登錄人及來源。 [欄位](#dict-2h) · [相依](#nf-2h)

```mermaid
erDiagram
  direction TB
  evidence_records["evidence_records　來源憑據"]
  fact_changes["fact_changes　事實異動"] {
    uuid change_id PK "異動鍵"
    text entity_name  "指定唯一內容表"
    uuid prior_id FK "前一版且不得分叉"
    text operation  "區分初登更正重發撤銷及恢復"
    date effective_on  "業務適用起日"
    timestamptz recorded_at  "資料庫登錄時間"
    text actor_ref  "責任人或服務"
    text change_note  "說明異動理由"
  }
  change_sources["change_sources　異動依據"] {
    uuid change_id PK,FK "指定異動"
    uuid evidence_id PK,FK "固定來源版本"
  }
  fact_changes |o..o| fact_changes : "前一版且不得分叉"
  fact_changes ||--o{ change_sources : "指定異動"
  evidence_records ||--o{ change_sources : "固定來源版本"
```

<a id="fig-2a1"></a>

### 2a1　主體版本明細 1

BR-54　版本內容與現況共用欄位語意，異動鍵固定各次紀錄。 [欄位](#dict-2a1) · [相依](#nf-2a1)

```mermaid
erDiagram
  direction TB
  fact_changes["fact_changes　事實異動"]
  parties["parties　主體"]
  h_parties["h_parties　主體歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid party_id  "主體鍵"
    text party_kind  "主體類別"
    text display_name  "登錄名稱"
  }
  h_persons["h_persons　自然人歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid party_id FK "自然人鍵"
    date birth_date  "出生日期"
    text gender_scheme "代碼表識別"
    text gender_code  "證載性別碼"
  }
  h_party_identifiers["h_party_identifiers　主體識別資料歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid party_id FK "持有人"
    text identifier_scheme  "證件制度碼"
    text identifier_number  "標準化識別號碼"
  }
  fact_changes ||--o| h_parties : "唯一異動"
  fact_changes ||--o| h_persons : "唯一異動"
  parties ||..o{ h_persons : "自然人鍵"
  fact_changes ||--o| h_party_identifiers : "唯一異動"
  parties ||..o{ h_party_identifiers : "持有人"
```

<a id="fig-2c"></a>

### 2c　聯絡點與送達偏好

BR-60　聯絡點可以共用，授權及偏好按主體與用途分開。 [欄位](#dict-2c) · [相依](#nf-2c)

```mermaid
erDiagram
  direction TB
  evidence_records["evidence_records　來源憑據"]
  parties["parties　主體"]
  contact_points["contact_points　聯絡點"] {
    uuid contact_id PK "固定聯絡點"
    text channel UK "通道類別"
    text endpoint_ref UK "受控聯絡資料庫的端點版本鍵"
  }
  party_contacts["party_contacts　主體聯絡用途"] {
    uuid party_id PK,FK "授權主體"
    uuid contact_id PK,FK "可共用端點"
    text purpose PK "限定用途"
    timestamptz effective_at PK "授權效力起點"
    timestamptz recorded_at PK "登錄時間"
    boolean permitted  "允許或撤銷"
    uuid evidence_id FK "授權版本證明"
  }
  party_preferences["party_preferences　主體偏好"] {
    uuid party_id PK,FK "偏好主體"
    text purpose PK "適用流程"
    text preference_scheme PK "代碼表識別"
    text preference_code PK "偏好類別如語言"
    text selection_code  "選項或撤回"
    timestamptz effective_at PK "生效時間"
    timestamptz recorded_at PK "登錄時間"
    uuid evidence_id FK "原始指示"
  }
  parties ||--o{ party_contacts : "授權主體"
  contact_points ||--o{ party_contacts : "可共用端點"
  evidence_records ||..o{ party_contacts : "授權版本證明"
  parties ||--o{ party_preferences : "偏好主體"
  evidence_records ||..o{ party_preferences : "原始指示"
```

<a id="fig-3"></a>

### 3　契約與承保對象

先確定保單、契約關係人及承保對象。 [查閱欄位](#dict-3)

```mermaid
erDiagram
  direction TB
  parties["parties　主體"]
  policies["policies　保單"] {
    uuid policy_id PK "保單識別鍵，跨批改串接同一保單"
    text policy_no UK "保單號碼，供業務查找及排重"
    bigint lock_version "更新鎖版次"
  }
  policy_roles["policy_roles　保險契約關係人"] {
    uuid policy_id PK, FK "保單識別鍵，跨批改串接同一保單"
    uuid party_id PK, FK "主體鍵"
    text role_scheme PK "代碼表識別"
    text role_code PK "契約角色，區分要保人等不同身分"
    date effective_on PK "角色異動生效日"
    timestamptz recorded_at PK "登錄時間"
    boolean is_active "角色是否生效，記錄解除與恢復"
  }
  risk_objects["risk_objects　實體財物"] {
    uuid object_id PK "財物鍵"
    text object_kind UK "財物類別"
    text object_ref UK "類別內的財物識別"
    bigint lock_version "更新鎖版次"
  }
  insured_subjects["insured_subjects　保險標的"] {
    uuid subject_id PK "標的鍵"
    text subject_type "標的類別"
  }
  subject_parties["subject_parties　主體標的"] {
    uuid subject_id PK, FK "標的鍵"
    uuid party_id FK, UK "主體鍵"
  }
  subject_properties["subject_properties　財物標的"] {
    uuid subject_id PK, FK "標的鍵"
    uuid object_id FK, UK "財物鍵"
  }
  subject_liabilities["subject_liabilities　法律責任標的"] {
    uuid subject_id PK, FK "標的鍵"
    uuid party_id FK, UK "賠償責任主體"
    text scope_ref UK "責任範圍參照"
  }
  subject_interests["subject_interests　經濟利益標的"] {
    uuid subject_id PK, FK "標的鍵"
    uuid party_id FK, UK "利益持有人"
    text interest_ref UK "利益參照"
  }
  subject_groups["subject_groups　群體標的"] {
    uuid subject_id PK, FK "標的鍵"
    text rule_ref UK "資格規則版本鍵"
  }
  policies ||--o{ policy_roles : "保單識別鍵，跨批改串接同一保單"
  parties ||--o{ policy_roles : "主體鍵"
  insured_subjects ||--o| subject_parties : "標的鍵"
  parties ||..o| subject_parties : "主體鍵"
  insured_subjects ||--o| subject_properties : "標的鍵"
  risk_objects ||..o| subject_properties : "財物鍵"
  insured_subjects ||--o| subject_liabilities : "標的鍵"
  parties ||..o{ subject_liabilities : "賠償責任主體"
  insured_subjects ||--o| subject_interests : "標的鍵"
  parties ||..o{ subject_interests : "利益持有人"
  insured_subjects ||--o| subject_groups : "標的鍵"
```



<a id="fig-3r"></a>

### 3r　契約間關係

BR-61　跨保單的續保或替代關係有方向及效期。 [欄位](#dict-3r) · [相依](#nf-3r)

```mermaid
erDiagram
  direction TB
  evidence_records["evidence_records　來源憑據"]
  policies["policies　保單"]
  policy_relationships["policy_relationships　契約關係沿革"] {
    uuid source_id PK,FK "前契約"
    uuid target_id PK,FK "後契約"
    text relation_scheme PK "代碼表識別"
    text relation_code PK "關係種類"
    timestamptz effective_at PK "關係生效時刻"
    timestamptz recorded_at PK "登錄時間"
    boolean is_active  "建立或終止"
    uuid evidence_id FK "契約異動證明"
  }
  policies ||--o{ policy_relationships : "前契約"
  policies ||--o{ policy_relationships : "後契約"
  evidence_records ||..o{ policy_relationships : "契約異動證明"
```

<a id="fig-4"></a>

### 4　險種、附約與給付項目

由契約組成查到適用條款、承保對象與給付項次。 [查閱欄位](#dict-4)

```mermaid
erDiagram
  direction TB
  clauses["clauses　保險條款"]
  insured_subjects["insured_subjects　保險標的"]
  policies["policies　保單"]
  policy_coverages["policy_coverages　承保項目"] {
    uuid coverage_id PK "承保項目鍵"
    uuid policy_id FK, UK "保單識別鍵，跨批改串接同一保單"
    text coverage_scope "承保範圍，判斷是否另查團險資格"
    text coverage_no UK "保單內承保項次"
    text component_kind "契約組成類型"
    text product_ref "商品參照，用於查詢投保商品"
  }
  coverage_subjects["coverage_subjects　承保對象"] {
    uuid coverage_id PK, FK "承保項目鍵"
    uuid subject_id PK, FK "標的鍵"
  }
  coverage_relations["coverage_relations　承保項目關聯"] {
    uuid coverage_id PK, FK "承保項目鍵"
    uuid related_coverage_id PK, FK "被作用項次"
    text relation_code PK "關係種類"
  }
  coverage_effectivity["coverage_effectivity　承保效力異動"] {
    time effective_time "日內生效時間，整日適用時留空"
    uuid coverage_id PK, FK "承保項目鍵"
    date effective_on PK "契約當地生效日"
    timestamptz recorded_at PK "異動登錄時間"
    text status_code "有效、停效或終止"
  }
  benefit_types["benefit_types　給付種類"] {
    text benefit_scheme PK "代碼表識別"
    text benefit_version PK "代碼表版本"
    text benefit_code PK "給付種類碼"
    text benefit_name "顯示名稱"
  }
  coverage_benefits["coverage_benefits　保險給付項目"] {
    uuid clause_id FK "條款識別鍵，串接不同版次"
    uuid coverage_id PK, FK "承保項目鍵"
    text benefit_ref PK "給付項次"
    text benefit_scheme FK "代碼表識別"
    text benefit_version FK "代碼表版本"
    text benefit_code FK "給付種類"
    text expense_pool "費用池，實支實付共用費用時指定"
  }
  benefit_term_applications["benefit_term_applications　給付條款適用"] {
    uuid coverage_id PK, FK "承保項目鍵"
    text benefit_ref PK, FK "給付項次"
    uuid modifier_id PK, FK "修改條款"
  }
  benefit_subjects["benefit_subjects　給付適用對象"] {
    uuid coverage_id PK, FK "承保項目鍵"
    text benefit_ref PK, FK "給付項次"
    uuid subject_id PK, FK "標的鍵"
  }
  policies ||..o{ policy_coverages : "保單識別鍵，跨批改串接同一保單"
  policy_coverages ||--o{ coverage_subjects : "承保項目鍵"
  insured_subjects ||--o{ coverage_subjects : "標的鍵"
  policy_coverages ||--o{ coverage_relations : "承保項目鍵"
  policy_coverages ||--o{ coverage_relations : "被作用項次"
  policy_coverages ||--o{ coverage_effectivity : "承保項目鍵"
  clauses ||..o{ coverage_benefits : "條款識別鍵，串接不同版次"
  policy_coverages ||--o{ coverage_benefits : "承保項目鍵"
  benefit_types ||..o{ coverage_benefits : "給付種類"
  policy_coverages ||--o{ benefit_term_applications : "修改條款"
  coverage_benefits ||--o{ benefit_term_applications : "保險給付項目複合鍵"
  coverage_subjects ||--o{ benefit_subjects : "承保對象複合鍵"
  coverage_benefits ||--o{ benefit_subjects : "保險給付項目複合鍵"
```



<a id="fig-4s"></a>

### 4s　契約受益人指定

[逐欄說明](#dict-4s) · [候選鍵](#nf-4s) · [業務與驗收](#rights-requests)

```mermaid
erDiagram
  direction TB
  beneficiary_designation_scopes["beneficiary_designation_scopes　受益人指定範圍"] {
    uuid scope_id PK "指定範圍鍵"
    uuid coverage_id FK "承保險種或附約鍵"
    text benefit_ref FK "契約給付項次"
    uuid subject_id FK "承保標的鍵"
  }
  beneficiary_designations["beneficiary_designations　受益人指定版本"] {
    uuid designation_id PK "完整指定版本鍵"
    uuid scope_id FK "指定範圍鍵"
    date effective_on "指定生效日"
    timestamptz recorded_at "資料庫登錄時點"
    boolean withdrawn "是否撤銷指定"
  }
  beneficiary_designation_members["beneficiary_designation_members　指定受益人明細"] {
    uuid designation_id PK, FK "完整指定版本鍵"
    integer priority_no PK "受益順位"
    uuid beneficiary_id PK, FK "受益主體鍵"
    text allocation_method "分配方式"
    integer share_numerator "比例分子"
    integer share_denominator "比例分母"
    numeric fixed_amount "契約固定或優先給付額"
  }
  beneficiary_designation_evidence["beneficiary_designation_evidence　指定受益人憑證"] {
    uuid designation_id PK, FK "完整指定版本鍵"
    uuid evidence_id PK, FK "憑證鍵"
  }
  benefit_subjects ||..o| beneficiary_designation_scopes : "承保險種或附約鍵"
  beneficiary_designation_scopes ||..o{ beneficiary_designations : "指定範圍鍵"
  beneficiary_designations ||--o{ beneficiary_designation_members : "完整指定版本鍵"
  parties ||--o{ beneficiary_designation_members : "受益主體鍵"
  beneficiary_designations ||--o{ beneficiary_designation_evidence : "完整指定版本鍵"
  evidence_records ||--o{ beneficiary_designation_evidence : "憑證鍵"
```

<a id="fig-4a"></a>

### 4a　條款適用、承保效期與金額

從投保項目查適用條款，再依條款、對象和給付範圍查當期約定金額。 [查閱欄位](#dict-4a)

```mermaid
erDiagram
  direction TB
  benefit_subjects["benefit_subjects　給付適用對象"]
  benefit_types["benefit_types　給付種類"]
  coverage_benefits["coverage_benefits　保險給付項目"]
  coverage_subjects["coverage_subjects　承保對象"]
  evidence_records["evidence_records　來源憑據"]
  policy_coverages["policy_coverages　承保項目"]
  clauses["clauses　保險條款"] {
    uuid clause_id PK "條款識別鍵，串接不同版次"
    text clause_scheme UK "代碼表識別"
    text clause_code UK "條款代碼，供條款目錄比對"
    text clause_name "條款名稱，供業務辨識"
  }
  clause_versions["clause_versions　保險條款版本"] {
    uuid clause_version_id PK "條款版本鍵，固定所依條文"
    uuid clause_id FK, UK "條款識別鍵，串接不同版次"
    text version_code UK "條款版次，區別同條款的修訂"
    uuid document_id FK "條款原件鍵，回查完整條文"
  }
  clause_benefits["clause_benefits　條款給付項目"] {
    uuid clause_version_id PK, FK "條款版本鍵，固定所依條文"
    text benefit_scheme PK, FK "代碼表識別"
    text benefit_version PK, FK "代碼表版本"
    text benefit_code PK, FK "給付種類"
  }
  coverage_clauses["coverage_clauses　承保項目適用條款"] {
    uuid coverage_clause_id PK "條款適用紀錄鍵"
    uuid coverage_id FK, UK "承保項目鍵"
    uuid clause_version_id FK, UK "條款版本鍵，固定所依條文"
    date valid_from UK "生效起日，含當日"
    date valid_until "保障截止界線"
    timestamptz recorded_at UK "登錄時間"
    uuid evidence_id FK "來源憑據鍵"
  }
  coverage_terms["coverage_terms　承保條件歷程"] {
    uuid coverage_term_id PK "承保條件鍵，固定當期金額集合"
    uuid coverage_id FK "承保項目鍵"
    uuid clause_id FK "限定特定條款，留空時共用"
    uuid subject_id FK "限定特定承保對象"
    text benefit_ref FK "給付項次"
    date valid_from "生效起日，含當日"
    date valid_until "保障截止界線"
    timestamptz recorded_at "登錄時間"
    uuid evidence_id FK "來源憑據鍵"
  }
  coverage_amounts["coverage_amounts　承保金額"] {
    uuid coverage_term_id PK, FK "承保條件鍵，固定當期金額集合"
    text amount_type PK "金額類別"
    numeric amount "約定金額，還原該期理算基礎"
    text currency_code "幣別，避免不同貨幣直接加總"
  }
  clauses ||..o{ clause_versions : "條款識別鍵，串接不同版次"
  evidence_records ||..o{ clause_versions : "條款原件鍵，回查完整條文"
  clause_versions ||--o{ clause_benefits : "條款版本鍵，固定所依條文"
  benefit_types ||--o{ clause_benefits : "給付種類"
  policy_coverages ||..o{ coverage_clauses : "承保項目鍵"
  clause_versions ||..o{ coverage_clauses : "條款版本鍵，固定所依條文"
  evidence_records ||..o{ coverage_clauses : "來源憑據鍵"
  policy_coverages ||..o{ coverage_terms : "承保項目鍵"
  clauses |o..o{ coverage_terms : "限定特定條款，留空時共用"
  coverage_subjects |o..o{ coverage_terms : "承保對象複合鍵"
  coverage_benefits |o..o{ coverage_terms : "保險給付項目複合鍵"
  benefit_subjects |o..o{ coverage_terms : "給付適用對象複合鍵"
  evidence_records ||..o{ coverage_terms : "來源憑據鍵"
  coverage_terms ||--o{ coverage_amounts : "承保條件鍵，固定當期金額集合"
```



<a id="fig-4b"></a>

### 4b　契約期間與承保對象效力

契約週年、續保、繳費約定與個別對象的效力分開記錄。 [查閱欄位](#dict-4b)

```mermaid
erDiagram
  direction TB
  coverage_subjects["coverage_subjects　承保對象"]
  evidence_records["evidence_records　來源憑據"]
  policies["policies　保單"]
  policy_coverages["policy_coverages　承保項目"]
  policy_periods["policy_periods　保險契約期間"] {
    uuid period_id PK "契約期間鍵"
    uuid policy_id FK, UK "保單識別鍵"
    date anniversary_on "週年起算基準，批改時保留原基準"
    date valid_from UK "起日，含當日"
    date valid_until "迄日，不含當日"
    timestamptz recorded_at UK "登錄時間，還原當時已知內容"
    uuid evidence_id FK "來源憑據鍵"
  }
  coverage_periods["coverage_periods　承保期間"] {
    uuid span_id PK "承保期間鍵"
    uuid coverage_id FK, UK "承保項目鍵"
    uuid period_id FK "對應契約期間"
    text span_kind "區分首次承保、續保及展期"
    date valid_from UK "起日，含當日"
    date valid_until "迄日，不含當日"
    timestamptz recorded_at UK "登錄時間，還原當時已知內容"
    uuid evidence_id FK "來源憑據鍵"
  }
  premium_payment_terms["premium_payment_terms　保費繳付約定"] {
    uuid schedule_id PK "繳費約定鍵"
    uuid coverage_id FK, UK "承保項目鍵"
    date payment_until "繳費期滿界線，區分繳費中與期滿"
    text payment_mode "繳費方式，含減額繳清"
    date valid_from UK "起日，含當日"
    date valid_until "迄日，不含當日"
    timestamptz recorded_at UK "登錄時間，還原當時已知內容"
    uuid evidence_id FK "來源憑據鍵"
  }
  contract_value_records["contract_value_records　契約價值紀錄"] {
    uuid measure_id PK "契約價值紀錄鍵"
    uuid coverage_id FK, UK "承保項目鍵"
    text measure_kind UK "區分年繳保費總和"
    date as_of_on UK "價值評估基準日"
    timestamptz recorded_at UK "登錄時點，保留更正歷程"
    numeric quantity "適用價值或費率"
    text unit_scheme "代碼表識別"
    text unit_code "幣別或比率單位"
    uuid evidence_id FK "來源憑據鍵"
  }
  coverage_subject_effectivity["coverage_subject_effectivity　承保對象效力歷程"] {
    uuid coverage_id PK, FK "承保項目鍵"
    uuid subject_id PK, FK "承保對象鍵，允許個別終止"
    date effective_on PK "契約當地生效日"
    time effective_time "已知時記錄日內生效時間"
    timestamptz recorded_at PK "異動登錄時點"
    text status_code "有效、停效或終止"
    uuid evidence_id FK "來源憑據鍵"
  }
  policies ||..o{ policy_periods : "保單識別鍵"
  evidence_records ||..o{ policy_periods : "來源憑據鍵"
  policy_coverages ||..o{ coverage_periods : "承保項目鍵"
  policy_periods ||..o{ coverage_periods : "對應契約期間"
  evidence_records ||..o{ coverage_periods : "來源憑據鍵"
  policy_coverages ||..o{ premium_payment_terms : "承保項目鍵"
  evidence_records ||..o{ premium_payment_terms : "來源憑據鍵"
  policy_coverages ||..o{ contract_value_records : "承保項目鍵"
  evidence_records ||..o{ contract_value_records : "來源憑據鍵"
  evidence_records ||..o{ coverage_subject_effectivity : "來源憑據鍵"
  coverage_subjects ||--o{ coverage_subject_effectivity : "承保對象複合鍵"
```



<a id="fig-4c"></a>

### 4c　計畫版本與投保選擇

計畫定義標準條件。保戶選擇及投保單位沿用承保條件的範圍與期間。 [查閱欄位](#dict-4c)

```mermaid
erDiagram
  direction TB
  coverage_terms["coverage_terms　承保條件歷程"]
  evidence_records["evidence_records　來源憑據"]
  benefit_plans["benefit_plans　給付計畫"] {
    uuid plan_id PK "給付計畫鍵"
    text plan_scheme UK "代碼表識別"
    text plan_code UK "商品目錄內唯一計畫代碼"
  }
  benefit_plan_versions["benefit_plan_versions　給付計畫版本"] {
    uuid plan_version_id PK "計畫版本鍵"
    uuid plan_id FK, UK "給付計畫鍵"
    text version_code UK "同一計畫的修訂版次"
    uuid evidence_id FK "來源憑據鍵"
  }
  plan_benefit_terms["plan_benefit_terms　計畫給付條件"] {
    uuid plan_version_id PK, FK "計畫版本鍵"
    text scope_code PK "全計畫或特定給付範圍"
    text term_code PK "條件代碼"
    numeric quantity "約定數值"
    text unit_scheme "代碼表識別"
    text unit_code "幣別、次數、日數或比例單位"
  }
  coverage_plan_selections["coverage_plan_selections　承保計畫選擇歷程"] {
    uuid coverage_term_id PK, FK "承保條件鍵，決定適用範圍及效期"
    uuid plan_version_id FK "實際選用計畫版本"
    numeric units "投保單位數，供按單位給付換算"
  }
  benefit_plans ||..o{ benefit_plan_versions : "給付計畫鍵"
  evidence_records ||..o{ benefit_plan_versions : "來源憑據鍵"
  benefit_plan_versions ||--o{ plan_benefit_terms : "計畫版本鍵"
  coverage_terms ||--o| coverage_plan_selections : "承保條件鍵，決定適用範圍及效期"
  benefit_plan_versions ||..o{ coverage_plan_selections : "實際選用計畫版本"
```



<a id="fig-5"></a>

### 5　團險與方案

由單位及加保紀錄核對方案資格與排除條件。 [查閱欄位](#dict-5)

```mermaid
erDiagram
  direction TB
  claim_calculations["claim_calculations　理賠理算"]
  coverage_benefits["coverage_benefits　保險給付項目"]
  evidence_records["evidence_records　來源憑據"]
  organization_units["organization_units　組織單位"]
  persons["persons　自然人"]
  policy_coverages["policy_coverages　承保項目"]
  group_coverage_units["group_coverage_units　團險承保單位"] {
    uuid coverage_id PK, FK "承保項目鍵"
    uuid unit_id PK, FK "承保單位"
    text plan_ref "單位方案參照"
  }
  group_enrollments["group_enrollments　團險加退保"] {
    uuid enrollment_id PK "加保版本鍵"
    uuid coverage_id FK, UK "承保項目鍵"
    uuid insured_id FK, UK "被保險人"
    uuid member_id FK, UK "資格成員"
    date valid_from UK "加保日"
    timestamptz recorded_at UK "登錄時間"
    date valid_until "退保首日"
  }
  enrollment_evidence["enrollment_evidence　加退保憑據"] {
    uuid enrollment_id PK, FK "加保版本鍵"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  plan_benefits["plan_benefits　團險方案給付"] {
    text plan_ref PK "方案版本"
    uuid coverage_id PK, FK "承保項目鍵"
    text benefit_ref PK, FK "給付項次"
  }
  policy_coverages ||--o{ group_coverage_units : "承保項目鍵"
  organization_units ||--o{ group_coverage_units : "承保單位"
  policy_coverages ||..o{ group_enrollments : "承保項目鍵"
  persons ||..o{ group_enrollments : "被保險人"
  persons ||..o{ group_enrollments : "資格成員"
  group_enrollments ||--o{ enrollment_evidence : "加保版本鍵"
  evidence_records ||--o{ enrollment_evidence : "來源憑據鍵"
  coverage_benefits ||--o{ plan_benefits : "保險給付項目複合鍵"
```



<a id="fig-5h1"></a>

### 5h1　財物版本明細 1

BR-54　版本內容與現況共用欄位語意，異動鍵固定各次紀錄。 [欄位](#dict-5h1) · [相依](#nf-5h1)

```mermaid
erDiagram
  direction TB
  fact_changes["fact_changes　事實異動"]
  h_risk_objects["h_risk_objects　實體財物歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid object_id  "財物鍵"
    text object_kind  "財物類別"
    text object_ref  "類別內的財物識別"
  }
  fact_changes ||--o| h_risk_objects : "唯一異動"
```

<a id="fig-5p"></a>

### 5p　條款給付約束

[欄位](#dict-5p) · [正規化](#nf-5p) · [業務規則](#retest)

```mermaid
erDiagram
  direction TB
  award_requirements["award_requirements　條款給付約束"] {
    uuid rule_version_id PK, FK "規則版鍵"
    text death_basis "死亡採信要求"
    text amount_mode "上限形式"
    text amount_type "契約金額種類"
    numeric maximum_factor "允許的最大倍率"
    integer cap_scale "上限取整位數"
    text basis_ref "條款段落或準則識別"
  }
  benefit_rules ||--o| award_requirements : "規則版鍵"
```

<a id="fig-6"></a>

### 6　給付規則與判準

沿目標項目及規則版本找出應查的前項給付。 [查閱欄位](#dict-6)

```mermaid
erDiagram
  direction TB
  clause_versions["clause_versions　保險條款版本"]
  coverage_benefits["coverage_benefits　保險給付項目"]
  clause_benefits["clause_benefits　條款給付項目"]
  calculation_rule_versions["calculation_rule_versions　理算規則版本"] {
    uuid rule_version_id PK "規則版本鍵"
    text rule_scheme UK "代碼表識別"
    text rule_code UK "規則碼"
    text version_code UK "規則版次"
    date valid_from "生效首日"
    date valid_until "失效首日"
    timestamptz recorded_at "登錄時點"
    text artifact_ref "規則原件參照"
  }
  benefit_rules["benefit_rules　保險給付規則"] {
    uuid rule_version_id PK, FK "規則版本鍵，跨投保項次共用"
    text product_ref "商品代碼，與條款給付項目核對"
    uuid clause_version_id FK "主給付條款的不可變版本"
    text benefit_scheme FK "代碼表識別"
    text benefit_version FK "代碼表版本"
    text benefit_code FK "該條款的給付種類"
    boolean expense_limited "限定純實支時為真，禁止超過認列費用"
  }
  rule_modifiers["rule_modifiers　規則包修改條款"] {
    uuid rule_version_id PK, FK "給付規則版本鍵"
    uuid modifier_clause_version_id PK, FK "應套用的修改條款版本，跨保單重用"
  }
  benefit_criteria["benefit_criteria　給付要件"] {
    uuid rule_version_id PK, FK "給付規則版本鍵"
    text criterion_ref PK "必要判準及版本，核對逐項認定"
  }
  criterion_outcomes["criterion_outcomes　判準允許結果"] {
    text criterion_ref PK "不可變的條款判準版本"
    text result_code PK "分類或符合性代碼"
    text result_name "給人閱讀的結果名稱"
  }
  benefit_coordination_rules["benefit_coordination_rules　給付項目協調規則"] {
    uuid rule_version_id PK, FK "目標商品給付規則版本"
    text mode_code "差額、擇高、互斥或終止的判斷方式"
  }
  benefit_dependencies["benefit_dependencies　給付項目間的扣抵與互斥"] {
    uuid coverage_id PK, FK "目標實際條款給付項目"
    text benefit_ref PK, FK "目標契約給付項次"
    uuid rule_version_id PK, FK "該項採用的共用協調規則版本"
    uuid source_coverage_id PK, FK "同保單的來源條款給付項目"
    text source_benefit_ref PK, FK "實際扣抵來源給付項次"
  }
  benefit_deadline_rules["benefit_deadline_rules　給付期限規則"] {
    uuid coverage_id PK, FK "條款給付項目鍵"
    text benefit_ref PK, FK "給付項次"
    text rule_ref PK "含法域"
  }
  required_reviews["required_reviews　必要覆核"] {
    uuid rule_version_id PK, FK "規則包"
    text stage_code PK "關卡碼"
  }
  coverage_benefits ||--o{ benefit_deadline_rules : "保險給付項目複合鍵"
  calculation_rule_versions ||--o{ required_reviews : "規則包"
  calculation_rule_versions ||--o| benefit_rules : "商品給付版本"
  clause_benefits ||..o{ benefit_rules : "主條款版本與給付種類"
  benefit_rules ||--o{ rule_modifiers : "規則所需修改條款"
  clause_versions ||--o{ rule_modifiers : "修改條款版本"
  benefit_rules ||--o{ benefit_criteria : "給付要件"
  benefit_rules ||--o| benefit_coordination_rules : "跨項協調"
  benefit_coordination_rules ||--o{ benefit_dependencies : "契約採用"
  coverage_benefits ||--o{ benefit_dependencies : "目標項次"
  coverage_benefits ||--o{ benefit_dependencies : "來源項次"
```



<a id="fig-6d"></a>

### 6d　自負額約定與共用範圍

BR-37　按保單、約定及實際累計範圍建立一個金額帳戶。 [欄位](#dict-6d) · [相依](#nf-6d)

```mermaid
erDiagram
  direction TB
  coverage_terms["coverage_terms　承保條件歷程"]
  policies["policies　保單"]
  deductible_accounts["deductible_accounts　自負額帳戶"] {
    uuid deductible_id PK "帳戶鍵供跨案件共用"
    uuid policy_id UK,FK "限制同一保單"
    text scope_key UK "約定版本與適用對象及期間的穩定來源鍵"
    text basis_code  "辨識每事故或年度等適用基礎"
    date valid_from  "起日含"
    date valid_until  "迄日不含"
    text currency_code  "扣抵幣別"
    numeric ceiling  "本範圍最高自負金額"
  }
  deductible_terms["deductible_terms　共用自負額適用約定"] {
    uuid deductible_id PK,FK "指定累計帳戶"
    uuid coverage_term_id PK,FK "辨認條款適用範圍及憑據"
  }
  policies ||..o{ deductible_accounts : "限制同一保單"
  deductible_accounts ||--o{ deductible_terms : "指定累計帳戶"
  coverage_terms ||--o{ deductible_terms : "辨認條款適用範圍及憑據"
```

<a id="fig-6p"></a>

### 6p　必要產險事實

BR-46　商品給付規則在首次使用前明列必備事實。 [欄位](#dict-6p) · [相依](#nf-6p)

```mermaid
erDiagram
  direction TB
  benefit_rules["benefit_rules　保險給付規則"]
  pc_rule_requirements["pc_rule_requirements　產險事實要求"] {
    uuid rule_version_id PK,FK "所屬商品給付規則"
    text fact_kind PK "決定理算必備資料範圍"
  }
  benefit_rules ||--o{ pc_rule_requirements : "所屬商品給付規則"
```

<a id="fig-6r"></a>

### 6r　規則需要的資料

BR-57　按給付規則版本先定義所需的事實類別。 [欄位](#dict-6r) · [相依](#nf-6r)

```mermaid
erDiagram
  direction TB
  benefit_rules["benefit_rules　保險給付規則"]
  rule_fact_inputs["rule_fact_inputs　規則事實需求"] {
    uuid rule_version_id PK,FK "固定商品規則"
    text entity_name PK "現況表名對應具型別歷程"
    boolean allow_absence  "允許記缺件或排除"
  }
  benefit_rules ||--o{ rule_fact_inputs : "固定商品規則"
```

<a id="fig-7"></a>

### 7　限額設定

核對給付項目共用的帳戶與適用期間。 [查閱欄位](#dict-7)

```mermaid
erDiagram
  direction TB
  coverage_benefits["coverage_benefits　保險給付項目"]
  incidents["incidents　申報事故"]
  insured_subjects["insured_subjects　保險標的"]
  parties["parties　主體"]
  limit_programs["limit_programs　限額制度"] {
    text program_ref PK "規則版本"
    text scope_kind "歸屬種類"
    text unit_code "耗用單位"
    text currency_code "幣別"
    text mode_code "核對方式"
  }
  limit_scopes["limit_scopes　限額歸屬範圍"] {
    text scope_ref PK "範圍鍵"
    text scope_kind "對象類別"
    uuid party_id FK "對象"
    uuid incident_id FK "事故鍵"
    uuid subject_id FK "標的鍵"
  }
  limit_accounts["limit_accounts　限額帳戶"] {
    text account_ref PK "額度交易帳號"
    text program_ref FK, UK "制度鍵"
    text scope_ref FK, UK "範圍鍵"
    date valid_from UK "起日"
    date valid_until "迄日不含"
    numeric ceiling "上限"
  }
  coverage_limits["coverage_limits　給付適用限額"] {
    uuid coverage_id PK, FK "承保項目鍵"
    text benefit_ref PK, FK "給付項次"
    text program_ref PK, FK "制度鍵"
  }
  parties |o..o{ limit_scopes : "對象"
  incidents |o..o{ limit_scopes : "事故鍵"
  insured_subjects |o..o{ limit_scopes : "標的鍵"
  limit_programs ||..o{ limit_accounts : "制度鍵"
  limit_scopes ||..o{ limit_accounts : "範圍鍵"
  limit_programs ||--o{ coverage_limits : "制度鍵"
  coverage_benefits ||--o{ coverage_limits : "保險給付項目複合鍵"
```



<a id="fig-8"></a>

### 8　受理與分案

將多項請求、關係人和文件分派至對應契約案件。 [查閱欄位](#dict-8)

```mermaid
erDiagram
  direction TB
  evidence_records["evidence_records　來源憑據"]
  identity_reviews["identity_reviews　身分查證結果"]
  insured_subjects["insured_subjects　保險標的"]
  parties["parties　主體"]
  policies["policies　保單"]
  claim_submissions["claim_submissions　理賠申請"] {
    uuid submission_id PK "送件鍵"
    timestamptz received_at "收件時間"
    bigint lock_version "更新鎖版次"
  }
  submission_items["submission_items　理賠請求項目"] {
    uuid item_id PK "理賠請求項目鍵"
    uuid submission_id FK "送件鍵"
    text request_scheme "代碼表識別"
    text request_version "代碼表版本"
    text request_code "申請分類"
    bigint lock_version "更新鎖版次"
  }
  item_parties["item_parties　請求項目關係人"] {
    uuid item_id PK, FK "理賠請求項目鍵"
    uuid party_id PK, FK "主體鍵"
    text role_scheme PK "代碼表識別"
    text role_code PK "申請角色"
  }
  item_evidence["item_evidence　請求項目憑據"] {
    uuid item_id PK, FK "理賠請求項目鍵"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  policy_claims["policy_claims　理賠案件"] {
    uuid claim_id PK "案件鍵，同張保單可多次受理"
    uuid policy_id FK "保單識別鍵，跨批改串接同一保單"
    text currency_code "幣別，避免不同貨幣直接加總"
    bigint lock_version "更新鎖版次"
  }
  claim_item_assignments["claim_item_assignments　請求項目分案"] {
    uuid claim_id PK, FK "案件鍵"
    uuid item_id PK, FK "理賠請求項目鍵"
    timestamptz assigned_at "分派時間"
  }
  claim_links["claim_links　案件關聯"] {
    uuid claim_id PK, FK "原案"
    uuid related_id PK, FK "目的案"
    text link_code "關係"
  }
  claim_identities["claim_identities　案件採用身分查證"] {
    uuid claim_id PK, FK "案件鍵"
    uuid identity_entry_id PK, FK "申報鍵"
    timestamptz reviewed_at PK, FK "覆核時點"
  }
  claim_targets["claim_targets　案件比對對象"] {
    uuid claim_id PK, FK "案件鍵"
    uuid subject_id PK, FK "標的鍵"
  }
  claim_events["claim_events　案件狀態異動"] {
    uuid claim_id PK, FK "管理對象"
    integer event_no PK "事件序號"
    text state_code "轉入狀態"
    timestamptz occurred_at "發生時間"
    text actor_ref "執行者"
    text reason_code "原因"
  }
  claim_submissions ||..o{ submission_items : "送件鍵"
  submission_items ||--o{ item_parties : "理賠請求項目鍵"
  parties ||--o{ item_parties : "主體鍵"
  submission_items ||--o{ item_evidence : "理賠請求項目鍵"
  evidence_records ||--o{ item_evidence : "來源憑據鍵"
  policies ||..o{ policy_claims : "保單識別鍵，跨批改串接同一保單"
  policy_claims ||--o{ claim_item_assignments : "案件鍵"
  submission_items ||--o{ claim_item_assignments : "理賠請求項目鍵"
  policy_claims ||--o{ claim_links : "原案"
  policy_claims ||--o{ claim_links : "目的案"
  policy_claims ||--o{ claim_identities : "案件鍵"
  identity_reviews ||--o{ claim_identities : "身分查證結果複合鍵"
  policy_claims ||--o{ claim_targets : "案件鍵"
  insured_subjects ||--o{ claim_targets : "標的鍵"
  policy_claims ||--o{ claim_events : "管理對象"
```



<a id="fig-8n"></a>

### 8n　公司案號與子案

BR-41　公司案號依發號範圍唯一，子案號只在父案內唯一。 [欄位](#dict-8n) · [相依](#nf-8n)

```mermaid
erDiagram
  direction TB
  policy_claims["policy_claims　理賠案件"]
  claim_numbers["claim_numbers　公司案號"] {
    uuid claim_id PK,FK "對應內部案件"
    text issuer_scope PK,UK "公司及發號範圍"
    text claim_no UK "保留原業務號及前置零"
  }
  claim_children["claim_children　案件父子關係"] {
    uuid child_id PK,FK "子案"
    uuid parent_id UK,FK "所屬父案"
    text subclaim_no UK "父案內的子案號"
  }
  policy_claims ||--o{ claim_numbers : "對應內部案件"
  policy_claims ||--o| claim_children : "子案"
  policy_claims ||..o{ claim_children : "所屬父案"
```

<a id="fig-9"></a>

### 9　事故與成因

沿請求查多起事故，再查關係人、原因及歷次修訂。 [查閱欄位](#dict-9)

```mermaid
erDiagram
  direction TB
  evidence_records["evidence_records　來源憑據"]
  parties["parties　主體"]
  submission_items["submission_items　理賠請求項目"]
  incidents["incidents　申報事故"] {
    uuid incident_id PK "事故鍵"
    date reported_on_date "首報所載事件日"
    bigint lock_version "更新鎖版次"
  }
  incident_parties["incident_parties　事故關係人"] {
    uuid incident_party_id PK "事故關係人鍵"
    uuid incident_id FK, UK "事故鍵"
    uuid party_id FK, UK "主體鍵"
    bigint lock_version "更新鎖版次"
  }
  incident_roles["incident_roles　事故角色"] {
    uuid incident_party_id PK, FK "事故關係人鍵"
    text role_scheme PK "代碼表識別"
    text role_code PK "事故角色"
  }
  incident_categories["incident_categories　事故類別"] {
    uuid incident_id PK, FK "事故鍵"
    text category_scheme PK "代碼表識別"
    text category_version PK "代碼表版本"
    text category_code PK "性質碼"
  }
  item_incidents["item_incidents　請求項目與事故"] {
    uuid item_id PK, FK "理賠請求項目鍵"
    uuid incident_id PK, FK "事故鍵"
  }
  incident_links["incident_links　事故關聯"] {
    uuid prior_id PK, FK "先行事件"
    uuid subsequent_id PK, FK "後續事件"
  }
  incident_revisions["incident_revisions　事故版本"] {
    uuid revision_id PK "認定鍵"
    uuid incident_id FK, UK "事件鍵"
    date effective_on "事實發生日"
    timestamptz recorded_at UK "入庫時點"
  }
  revision_causes["revision_causes　事故版本原因"] {
    uuid revision_id PK, FK "版本鍵"
    text cause_scheme PK "代碼表識別"
    text cause_version PK "代碼表版本"
    text cause_code PK "原因碼"
  }
  revision_evidence["revision_evidence　事故版本憑據"] {
    uuid revision_id PK, FK "認定鍵"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  incidents ||..o{ incident_parties : "事故鍵"
  parties ||..o{ incident_parties : "主體鍵"
  incident_parties ||--o{ incident_roles : "事故關係人鍵"
  incidents ||--o{ incident_categories : "事故鍵"
  submission_items ||--o{ item_incidents : "理賠請求項目鍵"
  incidents ||--o{ item_incidents : "事故鍵"
  incidents ||--o{ incident_links : "先行事件"
  incidents ||--o{ incident_links : "後續事件"
  incidents ||..o{ incident_revisions : "事件鍵"
  incident_revisions ||--o{ revision_causes : "版本鍵"
  incident_revisions ||--o{ revision_evidence : "認定鍵"
  evidence_records ||--o{ revision_evidence : "來源憑據鍵"
```



<a id="fig-9p"></a>

### 9p　產險事實、標的與巨災

BR-38　憑據可支持多項事實。關係異動依生效時點及當時已知版本還原。 [欄位](#dict-9p) · [相依](#nf-9p)

```mermaid
erDiagram
  direction TB
  evidence_records["evidence_records　來源憑據"]
  incidents["incidents　申報事故"]
  risk_objects["risk_objects　實體財物"]
  pc_facts["pc_facts　產險事實紀錄"] {
    uuid fact_id PK "不可重用的事實鍵"
    timestamptz recorded_at  "本次取得時間供歷史回放"
  }
  pc_fact_evidence["pc_fact_evidence　產險事實憑據"] {
    uuid fact_id PK,FK "被證明事實"
    uuid evidence_id PK,FK "指定原件版本"
  }
  object_positions["object_positions　標的所在位置沿革"] {
    uuid fact_id PK,FK "異動與來源"
    uuid object_id FK "移動的物件"
    timestamptz effective_at  "實際生效時點"
    text location_ref FK "外部地點版本鍵，空值表示解除位置"
  }
  object_components["object_components　標的組成沿革"] {
    uuid fact_id PK,FK "組成異動"
    uuid object_id FK "組件鍵"
    timestamptz effective_at  "組合生效時點"
    uuid parent_id FK "上層物件，空值表示拆離"
  }
  catastrophes["catastrophes　巨災"] {
    uuid catastrophe_id PK "跨事故共同識別"
  }
  catastrophe_codes["catastrophe_codes　巨災外部識別"] {
    text scheme_code PK "發號機構與編碼範圍"
    text disaster_ref PK "來源災害編號"
    uuid catastrophe_id FK "同一災害歸戶"
  }
  catastrophe_links["catastrophe_links　巨災事故歸屬"] {
    uuid fact_id PK,FK "歸屬及憑證"
    uuid catastrophe_id FK "災害鍵"
    uuid incident_id FK "事故鍵"
    boolean included  "是否仍歸入"
  }
  pc_facts ||--o{ pc_fact_evidence : "被證明事實"
  evidence_records ||--o{ pc_fact_evidence : "指定原件版本"
  geographic_locations["geographic_locations　地理位置版本"]
  geographic_locations |o..o{ object_positions : "物件所在位置"
  pc_facts ||--o| object_positions : "異動與來源"
  risk_objects ||..o{ object_positions : "移動的物件"
  pc_facts ||--o| object_components : "組成異動"
  risk_objects ||..o{ object_components : "組件鍵"
  risk_objects |o..o{ object_components : "上層物件，空值表示拆離"
  catastrophes ||..o{ catastrophe_codes : "同一災害歸戶"
  pc_facts ||--o| catastrophe_links : "歸屬及憑證"
  catastrophes ||..o{ catastrophe_links : "災害鍵"
  incidents ||..o{ catastrophe_links : "事故鍵"
```

<a id="fig-9g"></a>

### 9g　地點與風險評估

BR-62　地址與地理區域分離。地點版本可由多項標的共用。 [欄位](#dict-9g) · [相依](#nf-9g)

```mermaid
erDiagram
  direction TB
  contact_points["contact_points　聯絡點"]
  evidence_records["evidence_records　來源憑據"]
  run_pc_facts["run_pc_facts　理算採用產險事實"]
  geographic_locations["geographic_locations　地理位置版本"] {
    text location_ref PK "不可變區域鍵"
    text kind  "地理類別"
    text parent_ref FK "上級區域版本"
  }
  location_addresses["location_addresses　地點地址"] {
    text location_ref PK,FK "地點版本"
    uuid contact_id PK,FK "郵遞端點版本"
  }
  place_assessments["place_assessments　場所風險評估"] {
    uuid assessment_ref PK "評估版本鍵"
    text location_ref FK "受評地點"
    timestamptz assessed_at  "評估時刻"
    text peril_scheme "代碼表識別"
    text peril_version "代碼表版本"
    text peril_code  "風險類別"
    text result_scheme "代碼表識別"
    text result_code  "風險結論"
    uuid evidence_id FK "查勘來源版本"
  }
  run_place_assessments["run_place_assessments　理算採信場所評估"] {
    uuid run_id PK,FK "理算鍵"
    uuid fact_id PK,FK "採信位置事實"
    uuid assessment_ref PK,FK "評估版本"
  }
  geographic_locations |o..o{ geographic_locations : "上級區域版本"
  geographic_locations ||--o{ location_addresses : "地點版本"
  contact_points ||--o{ location_addresses : "郵遞端點版本"
  geographic_locations ||..o{ place_assessments : "受評地點"
  evidence_records ||..o{ place_assessments : "查勘來源版本"
  place_assessments ||--o{ run_place_assessments : "評估版本"
  run_pc_facts ||--o{ run_place_assessments : "理算鍵"
```

<a id="fig-10"></a>

### 10　審理單元與派案

依承保項目、對象、給付項次及事由建立單元並指派。 [查閱欄位](#dict-10)

```mermaid
erDiagram
  direction TB
  benefit_subjects["benefit_subjects　給付適用對象"]
  evidence_records["evidence_records　來源憑據"]
  incident_parties["incident_parties　事故關係人"]
  incidents["incidents　申報事故"]
  limit_programs["limit_programs　限額制度"]
  limit_scopes["limit_scopes　限額歸屬範圍"]
  organization_units["organization_units　組織單位"]
  parties["parties　主體"]
  policy_claims["policy_claims　理賠案件"]
  submission_items["submission_items　理賠請求項目"]
  benefit_occurrences["benefit_occurrences　給付審理事由"] {
    uuid claim_id PK, FK "案件鍵"
    uuid coverage_id PK, FK "承保項目鍵"
    text benefit_ref PK, FK "給付項次"
    uuid subject_id PK, FK "標的鍵"
    text occurrence_ref PK "條款定義的發生鍵"
    uuid basis_id FK "事實清單原件"
  }
  claim_review_units["claim_review_units　理賠審理單元"] {
    uuid review_unit_id PK "審理單元鍵"
    uuid claim_id FK, UK "案件鍵"
    uuid coverage_id FK, UK "承保項目鍵"
    uuid subject_id FK, UK "適用標的"
    text benefit_ref FK, UK "給付項次"
    text occurrence_ref FK, UK "發生鍵"
    bigint lock_version "更新鎖版次"
  }
  item_review_units["item_review_units　請求與審理單元"] {
    uuid item_id PK, FK "理賠請求項目鍵"
    uuid review_unit_id PK, FK "審理單元鍵"
  }
  review_unit_claimants["review_unit_claimants　理賠請求人"] {
    uuid review_unit_id PK, FK "審理單元鍵"
    uuid party_id FK "主張人"
  }
  review_unit_incidents["review_unit_incidents　審理單元與事故"] {
    uuid review_unit_id PK, FK "審理單元鍵"
    uuid incident_id PK, FK "事件鍵"
  }
  affected_parties["affected_parties　第三人傷者"] {
    uuid review_unit_id PK, FK "審理單元鍵"
    uuid incident_party_id PK, FK "就醫者及事故"
  }
  benefit_due_events["benefit_due_events　到期給付基準"] {
    uuid review_unit_id PK, FK "審理單元鍵"
    date due_on "約定到期日"
    uuid party_id FK "契約對象"
    bigint lock_version "更新鎖版次"
  }
  claim_unit_assignments["claim_unit_assignments　案件承辦單位"] {
    uuid claim_id PK, FK "案件鍵"
    text duty_scheme PK "代碼表識別"
    text duty_code PK "職責"
    timestamptz effective_at PK "生效時刻"
    timestamptz recorded_at PK "記錄時刻"
    uuid unit_id FK "承辦單位"
  }
  review_unit_events["review_unit_events　審理單元狀態異動"] {
    uuid review_unit_id PK, FK "審理單元鍵"
    integer event_no PK "事件序號"
    text state_code "轉入狀態"
    timestamptz occurred_at "發生時間"
    text actor_ref "執行者"
    text reason_code "原因"
    text reopen_kind "重開目的"
  }
  review_unit_scopes["review_unit_scopes　審理單元限額歸屬"] {
    uuid review_unit_id PK, FK "審理單元鍵"
    text program_ref PK, FK "制度鍵"
    text scope_ref FK "實際範圍"
    uuid evidence_id FK "來源憑據鍵"
  }
  policy_claims ||--o{ benefit_occurrences : "案件鍵"
  evidence_records ||..o{ benefit_occurrences : "事實清單原件"
  benefit_subjects ||--o{ benefit_occurrences : "給付適用對象複合鍵"
  benefit_occurrences ||..o| claim_review_units : "給付審理事由複合鍵"
  submission_items ||--o{ item_review_units : "理賠請求項目鍵"
  claim_review_units ||--o{ item_review_units : "審理單元鍵"
  claim_review_units ||--o| review_unit_claimants : "審理單元鍵"
  parties ||..o{ review_unit_claimants : "主張人"
  claim_review_units ||--o{ review_unit_incidents : "審理單元鍵"
  incidents ||--o{ review_unit_incidents : "事件鍵"
  claim_review_units ||--o{ affected_parties : "審理單元鍵"
  incident_parties ||--o{ affected_parties : "就醫者及事故"
  claim_review_units ||--o| benefit_due_events : "審理單元鍵"
  parties ||..o{ benefit_due_events : "契約對象"
  policy_claims ||--o{ claim_unit_assignments : "案件鍵"
  organization_units |o..o{ claim_unit_assignments : "承辦單位"
  claim_review_units ||--o{ review_unit_events : "審理單元鍵"
  claim_review_units ||--o{ review_unit_scopes : "審理單元鍵"
  limit_programs ||--o{ review_unit_scopes : "制度鍵"
  limit_scopes ||..o{ review_unit_scopes : "實際範圍"
  evidence_records ||..o{ review_unit_scopes : "來源憑據鍵"
```



<a id="fig-10p"></a>

### 10p　索賠提出與法律程序

BR-39　契約時窗、請求、協商及司法行為各自留存。 [欄位](#dict-10p) · [相依](#nf-10p)

```mermaid
erDiagram
  direction TB
  claim_review_units["claim_review_units　理賠審理單元"]
  coverage_terms["coverage_terms　承保條件歷程"]
  evidence_records["evidence_records　來源憑據"]
  parties["parties　主體"]
  pc_facts["pc_facts　產險事實紀錄"]
  policy_claims["policy_claims　理賠案件"]
  claims_made_terms["claims_made_terms　索賠提出制條件"] {
    uuid coverage_term_id PK,FK "取效期及版本憑據"
    text boundary_code PK "加入、追溯或延長通報起迄"
    timestamptz boundary_at  "已按契約時區換算的界線"
  }
  legal_matters["legal_matters　求償與法律程序"] {
    uuid matter_id PK "程序鍵"
    text matter_kind UK "辨認程序類別"
    text matter_ref UK "含管轄或內部發號範圍的案號"
  }
  matter_claims["matter_claims　程序關聯理賠案件"] {
    uuid matter_id PK,FK "程序鍵"
    uuid claim_id PK,FK "受影響的案件"
  }
  liability_demands["liability_demands　個別求償"] {
    uuid demand_id PK "求償鍵"
    uuid claim_id UK,FK "唯一所屬案件"
    uuid claimant_id FK "求償人"
    text demand_ref UK "案內請求識別以區分同人多筆求償"
  }
  unit_demands["unit_demands　審理單元採審求償"] {
    uuid review_unit_id PK,FK "限定給付審理範圍"
    uuid demand_id PK,FK "精確指定請求"
  }
  matter_roles["matter_roles　程序當事人任期"] {
    uuid role_id PK "任期鍵"
    uuid matter_id UK,FK "程序鍵"
    uuid claim_id UK,FK "案件鍵"
    uuid party_id UK,FK "當事人"
    text role_scheme UK "代碼表識別"
    text role_code UK "程序角色"
    timestamptz starts_at UK "任期起點"
    timestamptz ends_at  "終點不含，未定可空"
  }
  legal_mandates["legal_mandates　法律代理權"] {
    uuid mandate_id PK "代理授權識別"
    uuid role_id UK,FK "授權人及案件程序"
    uuid agent_id UK,FK "實際代理人"
    text act_code UK "獲授權的行為"
    timestamptz starts_at UK "授權生效"
    timestamptz ends_at  "期滿不含"
    uuid evidence_id FK "授權書版本"
  }
  mandate_revocations["mandate_revocations　代理權撤回"] {
    uuid mandate_id PK,FK "原授權"
    timestamptz revoked_at  "撤回生效"
    timestamptz recorded_at  "取得撤回資訊"
    uuid evidence_id FK "撤回依據"
  }
  legal_acts["legal_acts　求償與法律行為"] {
    uuid fact_id PK,FK "事實與條件原文"
    uuid demand_id FK "唯一求償及案件"
    uuid matter_id FK "所屬程序"
    text act_code  "行為類別"
    timestamptz occurred_at  "行為發生時間"
    uuid actor_id FK "本人或裁判機關"
    uuid recipient_id FK "有特定相對人時記錄"
    uuid responds_to FK "回應的原行為"
    text provision  "要約條件或非金錢給付內容"
    numeric amount  "有金額時逐筆留存"
    text currency_code  "有金額必填幣別"
  }
  act_mandates["act_mandates　行為採用代理權"] {
    uuid fact_id PK,FK "被代理行為"
    uuid mandate_id FK "實際採用的授權"
  }
  coverage_terms ||--o{ claims_made_terms : "取效期及版本憑據"
  legal_matters ||--o{ matter_claims : "程序鍵"
  policy_claims ||--o{ matter_claims : "受影響的案件"
  policy_claims ||..o{ liability_demands : "唯一所屬案件"
  parties ||..o{ liability_demands : "求償人"
  claim_review_units ||--o{ unit_demands : "限定給付審理範圍"
  liability_demands ||--o{ unit_demands : "精確指定請求"
  parties ||..o{ matter_roles : "當事人"
  matter_claims ||..o{ matter_roles : "程序鍵"
  matter_roles ||..o{ legal_mandates : "授權人及案件程序"
  parties ||..o{ legal_mandates : "實際代理人"
  evidence_records ||..o{ legal_mandates : "授權書版本"
  legal_mandates ||--o| mandate_revocations : "原授權"
  evidence_records ||..o{ mandate_revocations : "撤回依據"
  pc_facts ||--o| legal_acts : "事實與條件原文"
  liability_demands ||..o{ legal_acts : "唯一求償及案件"
  legal_matters ||..o{ legal_acts : "所屬程序"
  parties ||..o{ legal_acts : "本人或裁判機關"
  parties |o..o{ legal_acts : "有特定相對人時記錄"
  legal_acts |o..o{ legal_acts : "回應的原行為"
  legal_acts ||--o| act_mandates : "被代理行為"
  legal_mandates ||..o{ act_mandates : "實際採用的授權"
```

<a id="fig-11"></a>

### 11　承保效力與資格

核對案件適用的承保效力和成員資格。 [查閱欄位](#dict-11)

```mermaid
erDiagram
  direction TB
  claim_review_units["claim_review_units　理賠審理單元"]
  evidence_records["evidence_records　來源憑據"]
  parties["parties　主體"]
  policy_claims["policy_claims　理賠案件"]
  submission_items["submission_items　理賠請求項目"]
  coverage_assessments["coverage_assessments　承保比對結果"] {
    uuid claim_id PK, FK "案件鍵"
    uuid item_id PK, FK "理賠請求項目"
    timestamptz assessed_at PK "評估時間"
    text result_code "比對結論"
    text reviewer_ref "審理人"
    text reason_code "未配對原因碼"
  }
  member_eligibility["member_eligibility　成員承保資格"] {
    uuid review_unit_id PK, FK "審理單元鍵"
    uuid party_id FK "實際成員"
    date covered_from "加保生效日"
    date covered_until "退保生效日"
    bigint lock_version "更新鎖版次"
  }
  member_eligibility_evidence["member_eligibility_evidence　成員資格憑據"] {
    uuid review_unit_id PK, FK "審理單元鍵"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  policy_claims ||--o{ coverage_assessments : "案件鍵"
  submission_items ||--o{ coverage_assessments : "理賠請求項目"
  claim_review_units ||--o| member_eligibility : "審理單元鍵"
  parties ||..o{ member_eligibility : "實際成員"
  member_eligibility ||--o{ member_eligibility_evidence : "審理單元鍵"
  evidence_records ||--o{ member_eligibility_evidence : "來源憑據鍵"
```



<a id="fig-10m"></a>

### 10m　共享限額成員資格、保留款指派

[欄位](#dict-10m) · [正規化](#nf-10m) · [業務規則](#retest)

```mermaid
erDiagram
  direction TB
  limit_memberships["limit_memberships　共享限額成員資格"] {
    uuid membership_id PK "成員資格版本鍵"
    text scope_ref FK "共享範圍鍵"
    uuid party_id FK "成員主體鍵"
    date effective_on "資格生效日"
    timestamptz recorded_at "登錄時間"
    boolean eligible "是否具成員資格"
    uuid evidence_id FK "證據鍵"
  }
  hold_assignments["hold_assignments　保留款指派"] {
    uuid hold_id PK, FK "額度保留鍵"
    uuid review_unit_id FK "指定審理單元"
    uuid evidence_id FK "證據鍵"
    timestamptz assigned_at "指派登錄時間"
  }
  limit_scopes ||..o{ limit_memberships : "共享範圍鍵"
  parties ||..o{ limit_memberships : "成員主體鍵"
  evidence_records ||..o{ limit_memberships : "證據鍵"
  limit_holds ||--o| hold_assignments : "額度保留鍵"
  claim_review_units ||..o{ hold_assignments : "指定審理單元"
  evidence_records ||..o{ hold_assignments : "證據鍵"
```

<a id="fig-12"></a>

### 12　補件與給付期限

逐項追蹤文件、齊備判斷及起算憑據。 [查閱欄位](#dict-12)

```mermaid
erDiagram
  direction TB
  claim_review_units["claim_review_units　理賠審理單元"]
  evidence_records["evidence_records　來源憑據"]
  parties["parties　主體"]
  document_requirements["document_requirements　理賠應備文件"] {
    uuid requirement_id PK "追溯同一項要求"
    uuid review_unit_id FK, UK "審理單元鍵"
    text requirement_ref UK "在審理單元內識別需求與補件輪次"
    timestamptz requested_at "確定本次補件何時提出"
    uuid beneficiary_id FK "權利人鍵，留空代表全項共用"
  }
  requirement_assessments["requirement_assessments　文件需求審查"] {
    uuid finding_id PK "串接該次文件判斷的依據"
    uuid requirement_id FK, UK "追溯同一項要求"
    timestamptz assessed_at UK "按時間取得當時有效認定"
    text result_code "欠缺、滿足、替代或免附"
    text reviewer_ref "誰處理這次審查"
  }
  requirement_evidence["requirement_evidence　文件審查憑據"] {
    uuid finding_id PK, FK "串接該次文件判斷的依據"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  completeness_assessments["completeness_assessments　文件齊備認定"] {
    uuid completeness_id PK "固定期限引用的齊備快照"
    uuid review_unit_id FK, UK "審理單元鍵"
    timestamptz assessed_at UK "按時間取得當時有效認定"
    date complete_on "視為齊備之日，空值表示尚未齊備"
    text assessor_ref "認定人或規則服務"
    uuid beneficiary_id FK, UK "權利人鍵，留空代表全項共用"
  }
  claim_deadlines["claim_deadlines　理賠期限"] {
    uuid deadline_id PK "固定計息採用的期限版本"
    uuid completeness_id FK, UK "固定期限引用的齊備快照"
    text rule_ref "不可變的期限與利率規則版本"
    text purpose UK "區分審查期限及給付期限"
    date due_on "到期日，可在核定前預警"
    date starts_on "計息或審查逾期起日"
    timestamptz assessed_at UK "按時間取得當時有效認定"
    text assessor_ref "認定人或規則服務"
  }
  deadline_evidence["deadline_evidence　期限認定憑據"] {
    uuid deadline_id PK, FK "適用的期限版本"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  parties |o..o{ document_requirements : "權利人鍵，留空代表全項共用"
  claim_review_units ||..o{ document_requirements : "審理單元鍵"
  document_requirements ||..o{ requirement_assessments : "追溯同一項要求"
  requirement_assessments ||--o{ requirement_evidence : "串接該次文件判斷的依據"
  evidence_records ||--o{ requirement_evidence : "來源憑據鍵"
  parties |o..o{ completeness_assessments : "權利人鍵，留空代表全項共用"
  claim_review_units ||..o{ completeness_assessments : "審理單元鍵"
  completeness_assessments ||..o{ claim_deadlines : "固定期限引用的齊備快照"
  claim_deadlines ||--o{ deadline_evidence : "適用的期限版本"
  evidence_records ||--o{ deadline_evidence : "來源憑據鍵"
```



<a id="fig-12s"></a>

### 12s　補件影響範圍

BR-56　新發現且舊理算未採用的資料，逐單元指定影響範圍。 [欄位](#dict-12s) · [相依](#nf-12s)

```mermaid
erDiagram
  direction TB
  claim_review_units["claim_review_units　理賠審理單元"]
  fact_changes["fact_changes　事實異動"]
  change_scopes["change_scopes　異動影響單元"] {
    uuid change_id PK,FK "指定更正或新事實"
    uuid review_unit_id PK,FK "定位可能受影響的原案"
  }
  fact_changes ||--o{ change_scopes : "指定更正或新事實"
  claim_review_units ||--o{ change_scopes : "定位可能受影響的原案"
```

<a id="fig-12h1"></a>

### 12h1　案件版本明細 1

BR-54　版本內容與現況共用欄位語意，異動鍵固定各次紀錄。 [欄位](#dict-12h1) · [相依](#nf-12h1)

```mermaid
erDiagram
  direction TB
  claim_submissions["claim_submissions　理賠申請"]
  fact_changes["fact_changes　事實異動"]
  incidents["incidents　申報事故"]
  parties["parties　主體"]
  submission_items["submission_items　理賠請求項目"]
  h_claim_submissions["h_claim_submissions　理賠申請歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid submission_id  "送件鍵"
    timestamptz received_at  "收件時間"
  }
  h_submission_items["h_submission_items　理賠請求項目歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid item_id  "理賠請求項目鍵"
    uuid submission_id FK "送件鍵"
    text request_scheme "代碼表識別"
    text request_version "代碼表版本"
    text request_code  "申請分類"
  }
  h_item_parties["h_item_parties　請求項目關係人歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid item_id FK "理賠請求項目鍵"
    uuid party_id FK "當事人"
    text role_scheme "代碼表識別"
    text role_code  "申請角色"
  }
  h_incidents["h_incidents　申報事故歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid incident_id  "事故鍵"
    date reported_on_date  "首報所載事件日"
  }
  h_incident_parties["h_incident_parties　事故關係人歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid incident_party_id  "事故關係人鍵"
    uuid incident_id FK "事故鍵"
    uuid party_id FK "主體鍵"
  }
  fact_changes ||--o| h_claim_submissions : "唯一異動"
  fact_changes ||--o| h_submission_items : "唯一異動"
  claim_submissions ||..o{ h_submission_items : "送件鍵"
  fact_changes ||--o| h_item_parties : "唯一異動"
  submission_items ||..o{ h_item_parties : "理賠請求項目鍵"
  parties ||..o{ h_item_parties : "當事人"
  fact_changes ||--o| h_incidents : "唯一異動"
  fact_changes ||--o| h_incident_parties : "唯一異動"
  incidents ||..o{ h_incident_parties : "事故鍵"
  parties ||..o{ h_incident_parties : "主體鍵"
```

<a id="fig-12h2"></a>

### 12h2　案件版本明細 2

BR-54　版本內容與現況共用欄位語意，異動鍵固定各次紀錄。 [欄位](#dict-12h2) · [相依](#nf-12h2)

```mermaid
erDiagram
  direction TB
  benefit_occurrences["benefit_occurrences　給付審理事由"]
  fact_changes["fact_changes　事實異動"]
  incident_parties["incident_parties　事故關係人"]
  incidents["incidents　申報事故"]
  submission_items["submission_items　理賠請求項目"]
  h_incident_roles["h_incident_roles　事故角色歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid incident_party_id FK "事故關係人鍵"
    text role_scheme "代碼表識別"
    text role_code  "事故角色"
  }
  h_incident_categories["h_incident_categories　事故類別歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid incident_id FK "事故鍵"
    text category_scheme "代碼表識別"
    text category_version "代碼表版本"
    text category_code  "性質碼"
  }
  h_item_incidents["h_item_incidents　請求項目與事故歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid item_id FK "理賠請求項目鍵"
    uuid incident_id FK "事故鍵"
  }
  h_incident_links["h_incident_links　事故關聯歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid prior_id FK "先行事件"
    uuid subsequent_id FK "後續事件"
  }
  h_claim_review_units["h_claim_review_units　理賠審理單元歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid review_unit_id  "審理單元鍵"
    uuid claim_id FK "案件鍵"
    uuid coverage_id FK "承保項目鍵"
    uuid subject_id FK "適用標的"
    text benefit_ref FK "契約給付項次"
    text occurrence_ref FK "發生鍵"
  }
  fact_changes ||--o| h_incident_roles : "唯一異動"
  incident_parties ||..o{ h_incident_roles : "事故關係人鍵"
  fact_changes ||--o| h_incident_categories : "唯一異動"
  incidents ||..o{ h_incident_categories : "事故鍵"
  fact_changes ||--o| h_item_incidents : "唯一異動"
  submission_items ||..o{ h_item_incidents : "理賠請求項目鍵"
  incidents ||..o{ h_item_incidents : "事故鍵"
  fact_changes ||--o| h_incident_links : "唯一異動"
  incidents ||..o{ h_incident_links : "先行事件"
  incidents ||..o{ h_incident_links : "後續事件"
  fact_changes ||--o| h_claim_review_units : "唯一異動"
  benefit_occurrences ||..o{ h_claim_review_units : "案件鍵"
```

<a id="fig-12h3"></a>

### 12h3　案件版本明細 3

BR-54　版本內容與現況共用欄位語意，異動鍵固定各次紀錄。 [欄位](#dict-12h3) · [相依](#nf-12h3)

```mermaid
erDiagram
  direction TB
  claim_review_units["claim_review_units　理賠審理單元"]
  fact_changes["fact_changes　事實異動"]
  incidents["incidents　申報事故"]
  parties["parties　主體"]
  submission_items["submission_items　理賠請求項目"]
  h_item_review_units["h_item_review_units　請求與審理單元歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid item_id FK "理賠請求項目鍵"
    uuid review_unit_id FK "審理單元鍵"
  }
  h_benefit_due_events["h_benefit_due_events　到期給付基準歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid review_unit_id FK "審理單元鍵"
    date due_on  "約定到期日"
    uuid party_id FK "契約對象"
  }
  h_member_eligibility["h_member_eligibility　成員承保資格歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid review_unit_id FK "審理單元鍵"
    uuid party_id FK "實際成員"
    date covered_from  "加保生效日"
    date covered_until  "退保生效日"
  }
  h_review_unit_claimants["h_review_unit_claimants　理賠請求人歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid review_unit_id FK "審理單元鍵"
    uuid party_id FK "主張人"
  }
  h_review_unit_incidents["h_review_unit_incidents　審理單元與事故歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid review_unit_id FK "審理單元鍵"
    uuid incident_id FK "事件鍵"
  }
  fact_changes ||--o| h_item_review_units : "唯一異動"
  submission_items ||..o{ h_item_review_units : "理賠請求項目鍵"
  claim_review_units ||..o{ h_item_review_units : "審理單元鍵"
  fact_changes ||--o| h_benefit_due_events : "唯一異動"
  claim_review_units ||..o{ h_benefit_due_events : "審理單元鍵"
  parties ||..o{ h_benefit_due_events : "契約對象"
  fact_changes ||--o| h_member_eligibility : "唯一異動"
  claim_review_units ||..o{ h_member_eligibility : "審理單元鍵"
  parties ||..o{ h_member_eligibility : "實際成員"
  fact_changes ||--o| h_review_unit_claimants : "唯一異動"
  claim_review_units ||..o{ h_review_unit_claimants : "審理單元鍵"
  parties ||..o{ h_review_unit_claimants : "主張人"
  fact_changes ||--o| h_review_unit_incidents : "唯一異動"
  claim_review_units ||..o{ h_review_unit_incidents : "審理單元鍵"
  incidents ||..o{ h_review_unit_incidents : "事件鍵"
```

<a id="fig-12h4"></a>

### 12h4　案件版本明細 4

BR-54　版本內容與現況共用欄位語意，異動鍵固定各次紀錄。 [欄位](#dict-12h4) · [相依](#nf-12h4)

```mermaid
erDiagram
  direction TB
  claim_review_units["claim_review_units　理賠審理單元"]
  evidence_records["evidence_records　來源憑據"]
  fact_changes["fact_changes　事實異動"]
  incident_parties["incident_parties　事故關係人"]
  losses["losses　損失"]
  risk_objects["risk_objects　實體財物"]
  submission_items["submission_items　理賠請求項目"]
  h_losses["h_losses　損失歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid loss_id  "損失鍵"
    uuid incident_party_id FK "受損當事人"
    uuid object_id FK "受損財物"
    text loss_kind  "損失種類"
  }
  h_item_losses["h_item_losses　請求項目與損失歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid item_id FK "項目鍵"
    uuid loss_id FK "損失鍵"
  }
  h_item_evidence["h_item_evidence　請求項目憑據歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid item_id FK "理賠請求項目鍵"
    uuid evidence_id FK "憑據鍵"
  }
  h_review_unit_losses["h_review_unit_losses　審理單元與損失歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid review_unit_id FK "審理單元鍵"
    uuid loss_id FK "損失鍵"
  }
  fact_changes ||--o| h_losses : "唯一異動"
  incident_parties ||..o{ h_losses : "受損當事人"
  risk_objects |o..o{ h_losses : "受損財物"
  fact_changes ||--o| h_item_losses : "唯一異動"
  submission_items ||..o{ h_item_losses : "項目鍵"
  losses ||..o{ h_item_losses : "損失鍵"
  fact_changes ||--o| h_item_evidence : "唯一異動"
  submission_items ||..o{ h_item_evidence : "理賠請求項目鍵"
  evidence_records ||..o{ h_item_evidence : "憑據鍵"
  fact_changes ||--o| h_review_unit_losses : "唯一異動"
  claim_review_units ||..o{ h_review_unit_losses : "審理單元鍵"
  losses ||..o{ h_review_unit_losses : "損失鍵"
```

<a id="fig-13"></a>

### 13　準備金

由估列用途追查各筆增減及沖回。 [查閱欄位](#dict-13)

```mermaid
erDiagram
  direction TB
  claim_review_units["claim_review_units　理賠審理單元"]
  reserve_categories["reserve_categories　準備金類別"] {
    text category_scheme PK "代碼表識別"
    text category_version PK "代碼表版本"
    text category_code PK "準備金分類"
    text cost_type "成本性質"
  }
  claim_reserve_lines["claim_reserve_lines　個案賠款準備金明細"] {
    uuid reserve_line_id PK "準備金明細鍵"
    uuid review_unit_id FK, UK "審理單元鍵"
    text category_scheme FK, UK "代碼表識別"
    text category_version FK, UK "代碼表版本"
    text category_code FK, UK "成本分類"
  }
  reserve_movements["reserve_movements　準備金異動"] {
    text posting_ref PK "過帳鍵"
    uuid reserve_line_id FK "準備金明細鍵"
    date posted_on "入帳日"
    numeric delta_amount "增減金額"
  }
  reserve_reversals["reserve_reversals　準備金沖正"] {
    text original_ref PK, FK "原過帳鍵"
    text reversing_ref FK, UK "對沖過帳鍵"
  }
  claim_review_units ||..o{ claim_reserve_lines : "審理單元鍵"
  reserve_categories ||..o{ claim_reserve_lines : "成本分類"
  claim_reserve_lines ||..o{ reserve_movements : "準備金明細鍵"
  reserve_movements ||--o| reserve_reversals : "原過帳鍵"
  reserve_movements ||..o| reserve_reversals : "對沖過帳鍵"
```



<a id="fig-13b"></a>

### 13b　準備金送核與換算

BR-53　同一案件分行估列，一批一次核准並整批回執。 [欄位](#dict-13b) · [相依](#nf-13b)

```mermaid
erDiagram
  direction TB
  claim_reserve_lines["claim_reserve_lines　個案賠款準備金明細"]
  evidence_records["evidence_records　來源憑據"]
  parties["parties　主體"]
  policy_claims["policy_claims　理賠案件"]
  reserve_denominations["reserve_denominations　準備金計價"] {
    uuid reserve_line_id PK,FK "固定估列範圍"
    text currency_code  "保留準備金幣別"
  }
  reserve_batches["reserve_batches　準備金送核批次"] {
    uuid batch_id PK "防重送"
    uuid claim_id FK "限制同案"
    timestamptz submitted_at  "固定換算及授權基準"
    uuid submitted_by FK "送核人"
    integer line_count  "核對送件清單筆數"
  }
  reserve_proposals["reserve_proposals　準備金提案行"] {
    text posting_ref PK "核對回執與入帳唯一鍵"
    uuid batch_id FK "整批決議"
    uuid reserve_line_id FK "固定計價明細"
    text tx_currency  "原交易幣別"
    numeric tx_amount  "原幣增減額"
  }
  reserve_conversions["reserve_conversions　準備金換算步驟"] {
    numeric target_amount "準備金服務逐段換算的有號目標幣金額，保留沖銷方向"
    text posting_ref PK,FK "辨認提案"
    integer leg PK "第一段原幣至準備金幣第二段至案件幣"
    numeric rate  "每單位來源幣兌目標幣"
    integer rounding_scale  "目標幣入帳精度"
    timestamptz quoted_at  "還原取價時點"
    uuid evidence_id FK "追溯匯率版本"
  }
  reserve_authorities["reserve_authorities　準備金審批授權"] {
    uuid authority_id PK "授權版本鍵"
    uuid claim_id FK "限定案件"
    uuid approver_id FK "取得權限者"
    timestamptz valid_from  "生效含"
    timestamptz valid_until  "失效不含"
    numeric ceiling  "單批核准上限"
    uuid evidence_id FK "授權版本憑據"
  }
  reserve_rulings["reserve_rulings　準備金批次決議"] {
    uuid batch_id PK,FK "鎖定整批"
    uuid authority_id FK "追溯核定人及權限"
    timestamptz decided_at  "核對時序與有效期"
    boolean approved  "決定全核或全退"
  }
  reserve_receipts["reserve_receipts　準備金批次回執"] {
    uuid batch_id PK,FK "連結核准決議"
    text receipt_ref UK "外部確認防重"
    timestamptz received_at  "回執到達時間"
  }
  claim_reserve_lines ||--o| reserve_denominations : "固定估列範圍"
  policy_claims ||..o{ reserve_batches : "限制同案"
  parties ||..o{ reserve_batches : "送核人"
  reserve_batches ||..o{ reserve_proposals : "整批決議"
  reserve_denominations ||..o{ reserve_proposals : "固定計價明細"
  reserve_proposals ||--o{ reserve_conversions : "辨認提案"
  evidence_records ||..o{ reserve_conversions : "追溯匯率版本"
  policy_claims ||..o{ reserve_authorities : "限定案件"
  parties ||..o{ reserve_authorities : "取得權限者"
  evidence_records ||..o{ reserve_authorities : "授權版本憑據"
  reserve_batches ||--o| reserve_rulings : "鎖定整批"
  reserve_authorities ||..o{ reserve_rulings : "追溯核定人及權限"
  reserve_rulings ||--o| reserve_receipts : "連結核准決議"
```

<a id="fig-14"></a>

### 14　專項查證

從查證紀錄回查所依事故和文件。 [查閱欄位](#dict-14)

```mermaid
erDiagram
  direction TB
  evidence_records["evidence_records　來源憑據"]
  incident_parties["incident_parties　事故關係人"]
  persons["persons　自然人"]
  death_findings["death_findings　身故查證"] {
    uuid incident_party_id PK, FK "身故當事人"
    timestamptz checked_at PK "查證時點"
    text finding_code "查證結果"
  }
  death_finding_evidence["death_finding_evidence　身故查證憑據"] {
    uuid incident_party_id PK, FK "身故當事人"
    timestamptz checked_at PK, FK "查證時點"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  functional_findings["functional_findings　失能及長照認定"] {
    uuid finding_id PK "認定鍵"
    uuid incident_party_id FK "事件鍵"
    text criterion_ref FK "版本化判準"
    text result_code FK "認定結果碼"
    date effective_on "狀態生效日"
  }
  functional_finding_evidence["functional_finding_evidence　失能及長照認定憑據"] {
    uuid finding_id PK, FK "認定鍵"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  survival_checks["survival_checks　生存查證"] {
    uuid check_id PK "查核鍵"
    uuid party_id FK "查核對象"
    date as_of_date "生存基準日"
    text result_code "查核結論"
  }
  survival_check_evidence["survival_check_evidence　生存查證憑據"] {
    uuid check_id PK, FK "查核鍵"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  incident_parties ||--o{ death_findings : "身故當事人"
  evidence_records ||--o{ death_finding_evidence : "來源憑據鍵"
  death_findings ||--o{ death_finding_evidence : "身故查證複合鍵"
  incident_parties ||..o{ functional_findings : "事件鍵"
  criterion_outcomes ||..o{ functional_findings : "限定結果碼"
  functional_findings ||--o{ functional_finding_evidence : "認定鍵"
  evidence_records ||--o{ functional_finding_evidence : "來源憑據鍵"
  persons ||..o{ survival_checks : "查核對象"
  survival_checks ||--o{ survival_check_evidence : "查核鍵"
  evidence_records ||--o{ survival_check_evidence : "來源憑據鍵"
```



<a id="fig-15"></a>

### 15　診療及臨床事實

一次事故可多次就醫，診斷版本和量測結果分別留存。 [查閱欄位](#dict-15)

```mermaid
erDiagram
  direction TB
  evidence_records["evidence_records　來源憑據"]
  incident_parties["incident_parties　事故關係人"]
  submission_items["submission_items　理賠請求項目"]
  medical_encounters["medical_encounters　就醫紀錄"] {
    uuid encounter_id PK "就醫鍵"
    uuid incident_party_id FK "事故鍵"
    text encounter_type "就醫類別"
    text facility_ref "院所參照"
    date started_on "就醫起日"
    date ended_on "就醫迄日"
    bigint lock_version "更新鎖版次"
  }
  ward_segments["ward_segments　病房區段"] {
    uuid encounter_id PK, FK "住院鍵"
    timestamptz started_at PK "入房時間"
    timestamptz ended_at "離房時間"
    text ward_scheme "代碼表識別"
    text ward_version "代碼表版本"
    text ward_code "病房類別"
    bigint lock_version "更新鎖版次"
  }
  item_stays["item_stays　請求項目與住院"] {
    uuid item_id PK, FK "理賠請求項目鍵"
    uuid encounter_id PK, FK "住院鍵"
  }
  diagnoses["diagnoses　診斷"] {
    uuid incident_party_id PK, FK "事故鍵"
    text diagnosis_scheme PK "代碼表識別"
    text diagnosis_version PK "代碼表版本"
    text diagnosis_code PK "診斷碼"
    date confirmed_on PK "確診日"
  }
  diagnosis_evidence["diagnosis_evidence　診斷憑據"] {
    uuid incident_party_id PK, FK "事故關係人鍵"
    text diagnosis_scheme PK, FK "代碼表識別"
    text diagnosis_version PK, FK "代碼表版本"
    text diagnosis_code PK, FK "診斷碼"
    date confirmed_on PK, FK "確診日"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  diagnosis_versions["diagnosis_versions　診斷版本"] {
    uuid care_encounter_id "受診就醫鍵，物件型核付須連到所採獸醫就醫"
    uuid fact_version_id PK "固定當時採信的診斷版本"
    text fact_ref UK "同一診斷歷次更正共用來源鍵"
    uuid incident_party_id FK "定位事故關係人"
    text diagnosis_scheme FK "代碼表識別"
    text diagnosis_version FK "代碼表版本"
    text diagnosis_code FK "回查當時醫療診斷"
    date confirmed_on FK "定位確診日期"
    timestamptz recorded_at UK "限制可採用的知悉時點"
    text state_code "區分有效聲明與撤回"
  }
  diagnosis_sources["diagnosis_sources　診斷版本來源"] {
    uuid fact_version_id PK, FK "固定當時採信的診斷版本"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  procedures["procedures　手術及處置"] {
    uuid procedure_id PK "處置鍵"
    uuid incident_party_id FK "事故鍵"
    text procedure_scheme "代碼表識別"
    text procedure_version "代碼表版本"
    text procedure_code "處置碼"
    date performed_on "實施日"
    bigint lock_version "更新鎖版次"
  }
  assessments["assessments　臨床評估"] {
    uuid care_encounter_id "受診就醫鍵，物件型核付須連到所採獸醫就醫"
    uuid assessment_id PK "評估鍵"
    uuid incident_party_id FK "事故鍵"
    date assessed_on "評估日"
    bigint lock_version "更新鎖版次"
  }
  assessment_metrics["assessment_metrics　量表指標"] {
    text instrument_scheme PK "代碼表識別"
    text instrument_code PK "量表碼"
    text version_code PK "版次"
    text metric_code PK "指標碼"
  }
  assessment_results["assessment_results　量測結果"] {
    uuid assessment_id PK, FK "評估鍵"
    text instrument_scheme PK, FK "代碼表識別"
    text instrument_code PK, FK "量表碼"
    text version_code PK, FK "版次"
    text metric_code PK, FK "指標碼"
    numeric measurement "實測數值"
    bigint lock_version "更新鎖版次"
  }
  incident_parties ||..o{ medical_encounters : "事故鍵"
  medical_encounters ||--o{ ward_segments : "住院鍵"
  submission_items ||--o{ item_stays : "理賠請求項目鍵"
  medical_encounters ||--o{ item_stays : "住院鍵"
  incident_parties ||--o{ diagnoses : "事故鍵"
  evidence_records ||--o{ diagnosis_evidence : "來源憑據鍵"
  diagnoses ||--o{ diagnosis_evidence : "診斷複合鍵"
  diagnoses ||..o{ diagnosis_versions : "診斷複合鍵"
  diagnosis_versions ||--o{ diagnosis_sources : "固定當時採信的診斷版本"
  evidence_records ||--o{ diagnosis_sources : "來源憑據鍵"
  incident_parties ||..o{ procedures : "事故鍵"
  incident_parties ||..o{ assessments : "事故鍵"
  assessments ||--o{ assessment_results : "評估鍵"
  assessment_metrics ||--o{ assessment_results : "量表指標複合鍵"
```



<a id="fig-15a"></a>

### 15a　事故時點、治療場次與部位

保留事故原始時間精度，同次治療可有多個處置及多個部位。 [查閱欄位](#dict-15a)

```mermaid
erDiagram
  direction TB
  incident_revisions["incident_revisions　事故版本"]
  medical_encounters["medical_encounters　就醫紀錄"]
  procedures["procedures　手術及處置"]
  incident_windows["incident_windows　事故時間區間"] {
    uuid revision_id PK, FK "事故修訂鍵"
    timestamptz started_at "發生時點或已知下界"
    timestamptz ended_at "發生上界，確切單一時點留空"
    text zone_name "來源所在地時區，重建當地日期"
  }
  procedure_sessions["procedure_sessions　診療場次"] {
    uuid session_id PK "同次診療識別鍵"
    uuid encounter_id FK, UK "對應實際就醫"
    integer session_no UK "同次就醫內的場次序號"
  }
  h_procedures["h_procedures　處置版本"]
  procedure_encounters["procedure_encounters　處置場次歸屬"] {
    uuid change_id PK, FK "處置版本鍵，固定當次場次"
    uuid session_id FK "由場次回查就醫"
  }
  procedure_sites["procedure_sites　處置部位"] {
    uuid change_id PK, FK "處置版本鍵"
    text site_scheme PK "代碼表識別"
    text site_version PK "代碼表版本"
    text site_code PK "解剖部位代碼"
    text side_code PK "側別代碼，未知與不適用分列"
  }
  incident_revisions ||--o| incident_windows : "事故修訂鍵"
  medical_encounters ||..o{ procedure_sessions : "對應實際就醫"
  h_procedures ||--o| procedure_encounters : "處置版本鍵"
  procedure_sessions ||..o{ procedure_encounters : "由場次回查就醫"
  h_procedures ||--o{ procedure_sites : "處置版本鍵"
```



<a id="fig-15r"></a>

### 15r　非人身標的受診歸屬

事故關係人仍是飼主或其他主體，受診標的隨就醫版本保存。 [欄位](#dict-15r) · [相依](#nf-15r)

```mermaid
erDiagram
  direction TB
  evidence_records["evidence_records　來源憑據"]
  h_medical_encounters["h_medical_encounters　就醫紀錄歷程"]
  subject_properties["subject_properties　財物標的"]
  encounter_objects["encounter_objects　就醫版本受診標的"] {
    uuid change_id PK,FK "採用的就醫版本"
    uuid subject_id FK "實際受診的承保物件"
    uuid evidence_id FK "證明標的身分的診療憑證"
  }
  h_medical_encounters ||--o| encounter_objects : "採用的就醫版本"
  subject_properties ||..o{ encounter_objects : "實際受診的承保物件"
  evidence_records ||..o{ encounter_objects : "證明標的身分的診療憑證"
```

<a id="fig-16"></a>

### 16　通用費用憑證與分攤

逐行核對費用及分攤，視業務需要連結就醫或損失。 [查閱欄位](#dict-16)

```mermaid
erDiagram
  direction TB
  incident_parties["incident_parties　事故關係人"]
  medical_encounters["medical_encounters　就醫紀錄"]
  submission_items["submission_items　理賠請求項目"]
  expense_documents["expense_documents　費用憑證"] {
    text external_key "開立者範圍的原件識別，跨通路共用"
    text receipt_ref PK "憑證鍵"
    uuid issuer_party_id FK "開立主體鍵"
    date issued_on  "開立日"
    text currency_code  "原幣"
    bigint lock_version  "樂觀鎖版次"
  }
  expense_lines["expense_lines　費用明細"] {
    text receipt_ref PK, FK "憑證鍵"
    integer line_no PK "原件行號"
    text expense_scheme "代碼表識別"
    text expense_version "代碼表版本"
    text expense_code  "費用分類碼"
    numeric line_amount  "原列金額"
    bigint lock_version  "樂觀鎖版次"
  }
  expense_losses["expense_losses　費用分攤與損失"] {
    text receipt_ref PK, FK "憑證鍵"
    integer line_no PK, FK "原件行號"
    integer split_no PK, FK "行內分攤序號"
    uuid loss_id FK "損失鍵"
  }
  losses ||..o{ expense_losses : "損失鍵"
  expense_allocations ||--o| expense_losses : "費用分攤"
  expense_encounters["expense_encounters　費用分攤與就醫"] {
    text receipt_ref PK, FK "憑證鍵"
    integer line_no PK, FK "原件行號"
    integer split_no PK, FK "行內分攤序號"
    uuid encounter_id FK "就醫鍵"
  }
  item_expenses["item_expenses　申請項目與費用明細"] {
    uuid item_id PK, FK "申請項目鍵"
    text receipt_ref PK, FK "憑證鍵"
    integer line_no PK, FK "原件行號"
  }
  expense_allocations["expense_allocations　費用分攤"] {
    integer replaces_split "同一行被取代的分攤序號，首次留空"
    text replacement_code "更正或撤回時必填"
    text receipt_ref PK, FK "憑證鍵"
    integer line_no PK, FK "原件行號"
    integer split_no PK "行內分攤序號"
    numeric amount  "分攤原幣額"
  }
  parties ||..o{ expense_documents : "開立主體鍵"
  expense_documents ||--o{ expense_lines : "憑證鍵"
  medical_encounters ||..o{ expense_encounters : "就醫鍵"
  expense_allocations ||--o| expense_encounters : "費用分攤"
  submission_items ||--o{ item_expenses : "理賠請求項目鍵"
  expense_lines ||--o{ item_expenses : "費用明細複合鍵"
  expense_lines ||--o{ expense_allocations : "原件費用行"
```



<a id="fig-16h1"></a>

### 16h1　醫療版本明細 1

BR-54　版本內容與現況共用欄位語意，異動鍵固定各次紀錄。 [欄位](#dict-16h1) · [相依](#nf-16h1)

```mermaid
erDiagram
  direction TB
  fact_changes["fact_changes　事實異動"]
  incident_parties["incident_parties　事故關係人"]
  medical_encounters["medical_encounters　就醫紀錄"]
  submission_items["submission_items　理賠請求項目"]
  h_medical_encounters["h_medical_encounters　就醫紀錄歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid encounter_id  "就醫鍵"
    uuid incident_party_id FK "事故鍵"
    text encounter_type  "就醫類別"
    text facility_ref  "院所參照"
    date started_on  "就醫起日"
    date ended_on  "就醫迄日"
  }
  h_ward_segments["h_ward_segments　病房區段歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid encounter_id FK "住院鍵"
    timestamptz started_at  "入房時間"
    timestamptz ended_at  "離房時間"
    text ward_scheme "代碼表識別"
    text ward_version "代碼表版本"
    text ward_code  "病房類別"
  }
  h_item_stays["h_item_stays　請求項目與住院歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid item_id FK "理賠請求項目鍵"
    uuid encounter_id FK "住院鍵"
  }
  h_procedures["h_procedures　手術及處置歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid procedure_id  "處置鍵"
    uuid incident_party_id FK "事故鍵"
    text procedure_scheme "代碼表識別"
    text procedure_version "代碼表版本"
    text procedure_code  "處置碼"
    date performed_on  "實施日"
  }
  h_assessments["h_assessments　臨床評估歷程"] {
    uuid care_encounter_id "受診就醫鍵，物件型核付須連到所採獸醫就醫"
    uuid change_id PK,FK "唯一異動"
    uuid assessment_id  "評估鍵"
    uuid incident_party_id FK "事故鍵"
    date assessed_on  "評估日"
  }
  fact_changes ||--o| h_medical_encounters : "唯一異動"
  incident_parties ||..o{ h_medical_encounters : "事故鍵"
  fact_changes ||--o| h_ward_segments : "唯一異動"
  medical_encounters ||..o{ h_ward_segments : "住院鍵"
  fact_changes ||--o| h_item_stays : "唯一異動"
  submission_items ||..o{ h_item_stays : "理賠請求項目鍵"
  medical_encounters ||..o{ h_item_stays : "住院鍵"
  fact_changes ||--o| h_procedures : "唯一異動"
  incident_parties ||..o{ h_procedures : "事故鍵"
  fact_changes ||--o| h_assessments : "唯一異動"
  incident_parties ||..o{ h_assessments : "事故鍵"
```

<a id="fig-16h2"></a>

### 16h2　費用與就醫關聯歷程

BR-54　版本內容與現況共用欄位語意，異動鍵固定各次紀錄。 [欄位](#dict-16h2) · [相依](#nf-16h2)

```mermaid
erDiagram
  direction TB
  assessment_metrics["assessment_metrics　量表指標"]
  assessments["assessments　臨床評估"]
  fact_changes["fact_changes　事實異動"]
  incident_parties["incident_parties　事故關係人"]
  medical_encounters["medical_encounters　就醫紀錄"]
  expense_documents["expense_documents　費用憑證"]
  expense_lines["expense_lines　費用明細"]
  submission_items["submission_items　理賠請求項目"]
  h_assessment_results["h_assessment_results　量測結果歷程"] {
    uuid change_id PK,FK "唯一異動"
    uuid assessment_id FK "評估鍵"
    text instrument_scheme FK "代碼表識別"
    text instrument_code FK "量表碼"
    text version_code FK "版次"
    text metric_code FK "指標碼"
    numeric measurement  "實測數值"
  }
  h_expense_documents["h_expense_documents　費用憑證歷程"] {
    text external_key "開立者範圍的原件識別，跨通路共用"
    uuid change_id PK, FK "異動鍵"
    text receipt_ref  "憑證鍵"
    uuid issuer_party_id FK "開立主體鍵"
    date issued_on  "開立日"
    text currency_code  "原幣"
  }
  h_expense_lines["h_expense_lines　費用明細歷程"] {
    uuid change_id PK, FK "異動鍵"
    text receipt_ref FK "憑證鍵"
    integer line_no  "原件行號"
    text expense_scheme "代碼表識別"
    text expense_version "代碼表版本"
    text expense_code  "費用分類碼"
    numeric line_amount  "原列金額"
  }
  h_expense_losses["h_expense_losses　費用分攤與損失歷程"] {
    uuid change_id PK, FK "異動鍵"
    text receipt_ref FK "憑證鍵"
    integer line_no FK "原件行號"
    integer split_no FK "行內分攤序號"
    uuid loss_id FK "損失鍵"
  }
  losses ||..o{ h_expense_losses : "損失鍵"
  expense_allocations ||..o{ h_expense_losses : "費用分攤"
  fact_changes ||--o| h_expense_losses : "異動鍵"
  h_expense_encounters["h_expense_encounters　費用分攤與就醫歷程"] {
    uuid change_id PK, FK "異動鍵"
    text receipt_ref FK "憑證鍵"
    integer line_no FK "原件行號"
    integer split_no FK "行內分攤序號"
    uuid encounter_id FK "就醫鍵"
  }
  h_item_expenses["h_item_expenses　申請項目與費用明細歷程"] {
    uuid change_id PK, FK "異動鍵"
    uuid item_id FK "申請項目鍵"
    text receipt_ref FK "憑證鍵"
    integer line_no FK "原件行號"
  }
  fact_changes ||--o| h_assessment_results : "唯一異動"
  assessments ||..o{ h_assessment_results : "評估鍵"
  assessment_metrics ||..o{ h_assessment_results : "量表碼"
  fact_changes ||--o| h_expense_documents : "唯一異動"
  parties ||..o{ h_expense_documents : "開立主體鍵"
  fact_changes ||--o| h_expense_lines : "唯一異動"
  expense_documents ||..o{ h_expense_lines : "憑證鍵"
  fact_changes ||--o| h_expense_encounters : "唯一異動"
  medical_encounters ||..o{ h_expense_encounters : "就醫鍵"
  expense_allocations ||..o{ h_expense_encounters : "費用分攤"
  fact_changes ||--o| h_item_expenses : "唯一異動"
  submission_items ||..o{ h_item_expenses : "理賠請求項目鍵"
  expense_lines ||..o{ h_item_expenses : "憑證鍵"
```

<a id="fig-17"></a>

### 17　損失與責任

從請求查損害標的、查勘證據和責任比例。 [查閱欄位](#dict-17)

```mermaid
erDiagram
  direction TB
  claim_review_units["claim_review_units　理賠審理單元"]
  decision_losses["decision_losses　核定損失"]
  evidence_records["evidence_records　來源憑據"]
  incident_parties["incident_parties　事故關係人"]
  parties["parties　主體"]
  risk_objects["risk_objects　實體財物"]
  submission_items["submission_items　理賠請求項目"]
  losses["losses　損失"] {
    uuid loss_id PK "損失鍵"
    uuid incident_party_id FK "受損當事人"
    uuid object_id FK "受損財物"
    text loss_kind "損失種類"
    bigint lock_version "更新鎖版次"
  }
  item_losses["item_losses　請求項目與損失"] {
    uuid item_id PK, FK "項目鍵"
    uuid loss_id PK, FK "損失鍵"
  }
  review_unit_losses["review_unit_losses　審理單元與損失"] {
    uuid review_unit_id PK, FK "審理單元鍵"
    uuid loss_id PK, FK "損失鍵"
  }
  loss_assessment_evidence["loss_assessment_evidence　定損憑據"] {
    uuid decision_id PK, FK "理賠決定鍵"
    uuid loss_id PK, FK "損失鍵"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  liability_shares["liability_shares　賠償責任分攤"] {
    uuid decision_id PK, FK "理賠決定鍵"
    uuid loss_id PK, FK "損失鍵"
    uuid party_id PK, FK "責任方"
    numeric share_ratio "認定責任比例"
  }
  incident_parties ||..o{ losses : "受損當事人"
  risk_objects |o..o{ losses : "受損財物"
  submission_items ||--o{ item_losses : "項目鍵"
  losses ||--o{ item_losses : "損失鍵"
  claim_review_units ||--o{ review_unit_losses : "審理單元鍵"
  losses ||--o{ review_unit_losses : "損失鍵"
  evidence_records ||--o{ loss_assessment_evidence : "來源憑據鍵"
  decision_losses ||--o{ loss_assessment_evidence : "核定損失複合鍵"
  parties ||--o{ liability_shares : "責任方"
  decision_losses ||--o{ liability_shares : "核定損失複合鍵"
```



<a id="fig-18"></a>

### 18　給付要件認定

同一標的可有多次認定，每次可採多份證據，前後關係指出變化或更正。 [查閱欄位](#dict-18)

```mermaid
erDiagram
  direction TB
  assessment_results["assessment_results　量測結果"]
  assessments["assessments　臨床評估"]
  claim_review_units["claim_review_units　理賠審理單元"]
  diagnosis_versions["diagnosis_versions　診斷版本"]
  evidence_records["evidence_records　來源憑據"]
  procedures["procedures　手術及處置"]
  assessment_cases["assessment_cases　給付要件認定標的"] {
    uuid assessment_case_id PK "跨次認定共用的標的鍵"
    uuid review_unit_id FK, UK "審理單元鍵"
    text criterion_ref UK "固定適用判準版本"
    text assessment_ref UK "區別同判準下不同病灶"
  }
  benefit_eligibility_assessments["benefit_eligibility_assessments　保險給付要件認定"] {
    uuid determination_id PK "區分同日甚至同時的判斷"
    uuid assessment_case_id FK "回查標的及判準"
    date effective_on "此次結果適用起日"
    text result_code "由判準結果字典限定的本次結論"
    timestamptz assessed_at "記錄何時作成判斷"
    text assessor_ref "追溯審查者或規則引擎"
  }
  assessment_relations["assessment_relations　認定前後關係"] {
    uuid previous_id PK, FK "原認定鍵，保留歷史依據"
    uuid replacement_id PK, FK "後次認定鍵"
    text relation_type "區分演變"
    text reason_code "說明判斷變更或比較理由"
  }
  assessment_evidence["assessment_evidence　給付要件認定憑據"] {
    uuid determination_id PK, FK "引用認定版本"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  assessment_diagnoses["assessment_diagnoses　採信診斷"] {
    uuid determination_id PK, FK "引用條款認定"
    uuid fact_version_id PK, FK "固定當時採信的診斷版本"
  }
  assessment_procedures["assessment_procedures　採信手術"] {
    uuid determination_id PK, FK "引用認定版本"
    uuid procedure_id PK, FK "區分同次事故多次手術"
  }
  assessment_observations["assessment_observations　採信量測"] {
    uuid determination_id PK, FK "引用認定版本"
    uuid assessment_id PK, FK "原量測紀錄"
    text instrument_scheme PK, FK "代碼表識別"
    text instrument_code PK, FK "量表"
    text version_code PK, FK "量表版本"
    text metric_code PK, FK "量測項目"
  }
  claim_review_units ||..o{ assessment_cases : "審理單元鍵"
  assessment_cases ||..o{ benefit_eligibility_assessments : "回查標的及判準"
  benefit_eligibility_assessments ||--o{ assessment_relations : "原認定鍵，保留歷史依據"
  benefit_eligibility_assessments ||--o{ assessment_relations : "後次認定鍵"
  benefit_eligibility_assessments ||--o{ assessment_evidence : "引用認定版本"
  evidence_records ||--o{ assessment_evidence : "來源憑據鍵"
  benefit_eligibility_assessments ||--o{ assessment_diagnoses : "引用條款認定"
  diagnosis_versions ||--o{ assessment_diagnoses : "固定當時採信的診斷版本"
  benefit_eligibility_assessments ||--o{ assessment_procedures : "引用認定版本"
  procedures ||--o{ assessment_procedures : "區分同次事故多次手術"
  benefit_eligibility_assessments ||--o{ assessment_observations : "引用認定版本"
  assessment_results ||--o{ assessment_observations : "量測結果複合鍵"
```



<a id="fig-18a"></a>

### 18a　契約給付事件與持續資格

同一事故或住院可依不同條款及目的分組。每次重審另建群組並固定來源。 [查閱欄位](#dict-18a)

```mermaid
erDiagram
  direction TB
  benefit_eligibility_assessments["benefit_eligibility_assessments　保險給付要件認定"]
  clause_versions["clause_versions　保險條款版本"]
  evidence_records["evidence_records　來源憑據"]
  incident_revisions["incident_revisions　事故版本"]
  medical_encounters["medical_encounters　就醫紀錄"]
  procedures["procedures　手術及處置"]
  benefit_event_groups["benefit_event_groups　給付事件認定群組"] {
    uuid event_group_id PK "本次分組鍵"
    uuid clause_version_id FK "適用條款版本"
    text purpose "分組目的"
    timestamptz window_start "時間窗起點，僅計時條件需要"
    timestamptz window_end "時間窗終點，與起點成對"
    timestamptz determined_at "作成分組的時點"
    uuid evidence_id FK "來源憑據鍵"
  }
  benefit_event_encounters["benefit_event_encounters　群組就醫明細"] {
    uuid event_group_id PK, FK "給付事件認定群組鍵"
    uuid encounter_id PK, FK "固定納入的就醫紀錄"
  }
  benefit_event_incidents["benefit_event_incidents　群組事故明細"] {
    uuid event_group_id PK, FK "給付事件認定群組鍵"
    uuid revision_id PK, FK "固定納入的事故紀錄"
  }
  benefit_event_procedures["benefit_event_procedures　群組處置明細"] {
    uuid event_group_id PK, FK "給付事件認定群組鍵"
    uuid procedure_id PK, FK "固定納入的處置紀錄"
  }
  qualification_intervals["qualification_intervals　持續資格認定期間"] {
    uuid interval_id PK "資格認定區段鍵"
    uuid determination_id FK "所依條款認定"
    text purpose "等待、免責或持續資格"
    date threshold_on "條款計算的屆滿日"
    text result_code "持續、未滿期或中斷"
    date valid_from "起日，含當日"
    date valid_until "迄日，不含當日"
    timestamptz recorded_at "登錄時間，還原當時已知內容"
    uuid evidence_id FK "來源憑據鍵"
  }
  clause_versions ||..o{ benefit_event_groups : "適用條款版本"
  evidence_records ||..o{ benefit_event_groups : "來源憑據鍵"
  benefit_event_groups ||--o{ benefit_event_encounters : "給付事件認定群組鍵"
  medical_encounters ||--o{ benefit_event_encounters : "固定納入的就醫紀錄"
  benefit_event_groups ||--o{ benefit_event_incidents : "給付事件認定群組鍵"
  incident_revisions ||--o{ benefit_event_incidents : "固定納入的事故紀錄"
  benefit_event_groups ||--o{ benefit_event_procedures : "給付事件認定群組鍵"
  procedures ||--o{ benefit_event_procedures : "固定納入的處置紀錄"
  benefit_eligibility_assessments ||..o{ qualification_intervals : "所依條款認定"
  evidence_records ||..o{ qualification_intervals : "來源憑據鍵"
```



<a id="fig-18b"></a>

### 18b　給付選擇與互斥範圍

同一互斥範圍內，一個選項可含多個給付項次。保留選擇、撤回或條款強制適用的依據。 [查閱欄位](#dict-18b)

```mermaid
erDiagram
  direction TB
  claim_review_units["claim_review_units　理賠審理單元"]
  evidence_records["evidence_records　來源憑據"]
  parties["parties　主體"]
  election_scopes["election_scopes　互斥給付範圍"] {
    uuid scope_id PK "互斥判斷鍵"
    text scope_ref UK "由契約"
    uuid evidence_id FK "來源憑據鍵"
  }
  benefit_election_items["benefit_election_items　給付選項明細"] {
    uuid scope_id PK, FK "互斥範圍鍵"
    uuid review_unit_id PK, FK "審理單元鍵"
    text option_code "同一選項可共同核給的項次分組"
  }
  benefit_elections["benefit_elections　給付選擇歷程"] {
    uuid election_id PK "選擇版本鍵"
    uuid scope_id FK, UK "互斥範圍鍵"
    uuid actor_id FK "選擇者或條款裁定機構"
    uuid principal_id FK "選擇權人，純條款互斥可省略"
    text chosen_option "有效選項，撤回時留空"
    timestamptz chosen_at UK "選擇或撤回作成時間"
    uuid evidence_id FK "來源憑據鍵"
  }
  evidence_records ||..o{ election_scopes : "來源憑據鍵"
  election_scopes ||--o{ benefit_election_items : "互斥範圍鍵"
  claim_review_units ||--o{ benefit_election_items : "審理單元鍵"
  election_scopes ||..o{ benefit_elections : "互斥範圍鍵"
  parties ||..o{ benefit_elections : "選擇者或條款裁定機構"
  parties |o..o{ benefit_elections : "選擇權人，純條款互斥可省略"
  evidence_records ||..o{ benefit_elections : "來源憑據鍵"
```



<a id="fig-18c"></a>

### 18c　跨保單分攤與其他保險給付

依原件記錄其他保單及實際給付。順位、收據及分攤金額可逐筆回查。 [查閱欄位](#dict-18c)

```mermaid
erDiagram
  direction TB
  evidence_records["evidence_records　來源憑據"]
  external_payment_events["external_payment_events　他保付款事件"]
  organizations["organizations　組織"]
  parties["parties　主體"]
  policy_coverages["policy_coverages　承保項目"]
  expense_lines["expense_lines　費用明細"]
  other_insurance_coverages["other_insurance_coverages　其他保險承保資料"] {
    uuid other_id PK "他保查證版本鍵"
    uuid insurer_id FK "承保機構主體鍵"
    text contract_ref "來源契約及承保項次參照"
    uuid local_coverage_id FK "同公司其他契約的內部承保鍵"
    uuid insured_id FK "受保或權益主體"
    timestamptz applied_at "已查明的要保時間，未知留空"
    numeric insured_amount "查明的承保金額"
    text currency_code "原契約幣別"
    timestamptz recorded_at "查證登錄時間"
    uuid evidence_id FK "來源憑據鍵"
  }
  other_insurance_payments["other_insurance_payments　其他保險給付紀錄"] {
    uuid payment_id PK "給付通報版本鍵"
    uuid other_id FK "他保查證鍵"
    uuid external_event_id FK, UK "固定付款事件鍵，更正不換鍵"
    numeric paid_amount "原幣給付，撤銷版為零"
    timestamptz recorded_at UK "本版登錄時間"
    text proof_kind "正本、副本或法定例外等類型"
  }
  other_payment_evidence["other_payment_evidence　其他給付憑據"] {
    uuid payment_id PK, FK "他保給付通報鍵"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  other_payment_expenses["other_payment_expenses　他保給付費用分攤"] {
    uuid payment_id PK, FK "他保給付通報鍵"
    text receipt_ref PK, FK "收據參照"
    integer line_no PK, FK "收據行次"
    numeric amount "分攤至該費用行的原幣金額"
  }
  organizations ||..o{ other_insurance_coverages : "承保機構主體鍵"
  policy_coverages |o..o{ other_insurance_coverages : "同公司其他契約的內部承保鍵"
  parties ||..o{ other_insurance_coverages : "受保或權益主體"
  evidence_records ||..o{ other_insurance_coverages : "來源憑據鍵"
  other_insurance_coverages ||..o{ other_insurance_payments : "他保查證鍵"
  external_payment_events ||..o{ other_insurance_payments : "固定付款事件鍵，更正不換鍵"
  other_insurance_payments ||--o{ other_payment_evidence : "他保給付通報鍵"
  evidence_records ||--o{ other_payment_evidence : "來源憑據鍵"
  other_insurance_payments ||--o{ other_payment_expenses : "他保給付通報鍵"
  expense_lines ||--o{ other_payment_expenses : "費用明細複合鍵"
```



<a id="fig-18d"></a>

### 18d　他保付款事件

同一外部付款的通報、更正及撤銷共用一個事件鍵，獨立於他保契約查證版本。 [查閱欄位](#dict-18d)

```mermaid
erDiagram
  direction TB
  external_payment_events["external_payment_events　他保付款事件"] {
    uuid external_event_id PK "跨版本固定付款事件鍵"
    text issuer_ref UK "來源系統識別，區隔不同通報者"
    text source_ref UK "該來源內固定的原始付款識別"
  }
```



<a id="fig-19v"></a>

### 19v　核定金額基礎、理算採用成員資格、理算交易快照

[欄位](#dict-19v) · [正規化](#nf-19v) · [業務規則](#retest)

```mermaid
erDiagram
  direction TB
  run_award_bases["run_award_bases　核定金額基礎"] {
    numeric award_cap "規則引擎依本次契約金額與倍率輸出的案件幣上限"
    uuid run_id PK, FK "理算批次鍵"
    uuid coverage_term_id FK "本次已採用的承保條件鍵"
  }
  run_memberships["run_memberships　理算採用成員資格"] {
    uuid run_id PK, FK "理算批次鍵"
    text program_ref PK, FK "限額制度鍵"
    date basis_on PK "採計日"
    uuid membership_id FK "成員資格版本鍵"
  }
  run_visibility["run_visibility　理算交易快照"] {
    uuid run_id PK, FK "理算批次鍵"
    xid8 reader_xid "理算頂層交易鍵"
    pg_snapshot read_snapshot "讀取快照"
  }
  run_coverage_terms ||..o{ run_award_bases : "理算批次鍵"
  claim_calculations ||--o{ run_memberships : "理算批次鍵"
  limit_programs ||--o{ run_memberships : "限額制度鍵"
  limit_memberships ||..o{ run_memberships : "成員資格版本鍵"
  claim_calculations ||--o| run_visibility : "理算批次鍵"
```

<a id="fig-19"></a>

### 19　理算基準與採信

由理算查回本次與歷史認定、適用日、事故版本及團險依據。 [查閱欄位](#dict-19)

```mermaid
erDiagram
  direction TB
  benefit_eligibility_assessments["benefit_eligibility_assessments　保險給付要件認定"]
  calculation_rule_versions["calculation_rule_versions　理算規則版本"]
  claim_review_units["claim_review_units　理賠審理單元"]
  coverage_clauses["coverage_clauses　承保項目適用條款"]
  coverage_terms["coverage_terms　承保條件歷程"]
  evidence_records["evidence_records　來源憑據"]
  group_enrollments["group_enrollments　團險加退保"]
  identity_reviews["identity_reviews　身分查證結果"]
  incident_revisions["incident_revisions　事故版本"]
  party_assignments["party_assignments　任職及成員歸屬"]
  policy_coverages["policy_coverages　承保項目"]
  claim_calculations["claim_calculations　理賠理算"] {
    numeric suggested_amount "理算服務含核准調整的案件幣建議額，無金額時留空"
    uuid run_id PK "理算版本鍵"
    uuid review_unit_id FK "審理單元鍵"
    uuid rule_version_id FK "規則版本鍵"
    date basis_on "規則適用基準日"
    timestamptz knowledge_at "資料截止時點"
    timestamptz calculated_at "實算時點"
    uuid snapshot_id FK "不可變採用事實包"
    text prepared_by "經辦人"
  }
  run_basis_dates["run_basis_dates　理算基準日"] {
    uuid run_id PK, FK "理算版本鍵"
    text purpose PK "用途"
    date basis_on PK "日期"
    uuid evidence_id FK "來源憑據鍵"
  }
  run_coverage_terms["run_coverage_terms　理算採用承保條件"] {
    uuid run_id PK, FK "理算版本鍵"
    uuid coverage_term_id PK, FK "承保條件鍵，固定當期金額集合"
  }
  run_clauses["run_clauses　理算採用條款"] {
    uuid run_id PK, FK "理算版本鍵"
    uuid coverage_clause_id PK, FK "條款適用紀錄鍵"
  }
  run_terms["run_terms　修改條款判斷"] {
    uuid run_id PK, FK "理算版本鍵"
    uuid modifier_id PK, FK "條款鍵"
    text result_code "結論"
    text reason_code "取捨原因"
  }
  run_group_basis["run_group_basis　團險理算依據"] {
    uuid run_id PK, FK "理算版本鍵"
    uuid assignment_id FK "任職版本鍵"
    uuid enrollment_id FK "加保版本鍵，採認必填"
    text exclusion_code "排除時必填，與雙版本鍵互斥"
  }
  run_identities["run_identities　理算採用身分查證"] {
    uuid run_id PK, FK "理算版本鍵"
    uuid identity_entry_id PK, FK "申報鍵"
    timestamptz reviewed_at PK, FK "裁定時間"
  }
  run_incidents["run_incidents　理算採用事故"] {
    uuid run_id PK, FK "理算版本鍵"
    uuid revision_id PK, FK "事件認定鍵"
  }
  run_evidence["run_evidence　理算憑據"] {
    uuid run_id PK, FK "理算版本鍵"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  run_assessments["run_assessments　理算採信認定"] {
    text basis_role "區分本次、前次、基準與比較"
    uuid run_id PK, FK "理算版本鍵"
    uuid determination_id PK, FK "固定理算實際採用的認定"
  }
  claim_review_units ||..o{ claim_calculations : "審理單元鍵"
  calculation_rule_versions ||..o{ claim_calculations : "規則版本鍵"
  evidence_records ||..o{ claim_calculations : "不可變採用事實包"
  claim_calculations ||--o{ run_basis_dates : "理算版本鍵"
  evidence_records ||..o{ run_basis_dates : "來源憑據鍵"
  claim_calculations ||--o{ run_coverage_terms : "理算版本鍵"
  coverage_terms ||--o{ run_coverage_terms : "承保條件鍵，固定當期金額集合"
  claim_calculations ||--o{ run_clauses : "理算版本鍵"
  coverage_clauses ||--o{ run_clauses : "條款適用紀錄鍵"
  claim_calculations ||--o{ run_terms : "理算版本鍵"
  policy_coverages ||--o{ run_terms : "條款鍵"
  claim_calculations ||--o| run_group_basis : "理算版本鍵"
  party_assignments |o..o{ run_group_basis : "任職版本鍵"
  group_enrollments |o..o{ run_group_basis : "加保版本鍵"
  claim_calculations ||--o{ run_identities : "理算版本鍵"
  identity_reviews ||--o{ run_identities : "身分查證結果複合鍵"
  claim_calculations ||--o{ run_incidents : "理算版本鍵"
  incident_revisions ||--o{ run_incidents : "事件認定鍵"
  claim_calculations ||--o{ run_evidence : "理算版本鍵"
  evidence_records ||--o{ run_evidence : "來源憑據鍵"
  claim_calculations ||--o{ run_assessments : "理算版本鍵"
  benefit_eligibility_assessments ||--o{ run_assessments : "固定理算實際採用的認定"
```



<a id="fig-19a"></a>

### 19a　理算採用的契約與事件依據

以理算鍵固定條款服務選取的時間、期間、分組及選擇版本。 [查閱欄位](#dict-19a)

```mermaid
erDiagram
  direction TB
  benefit_elections["benefit_elections　給付選擇歷程"]
  benefit_event_groups["benefit_event_groups　給付事件認定群組"]
  claim_calculations["claim_calculations　理賠理算"]
  contract_value_records["contract_value_records　契約價值紀錄"]
  coverage_periods["coverage_periods　承保期間"]
  evidence_records["evidence_records　來源憑據"]
  premium_payment_terms["premium_payment_terms　保費繳付約定"]
  qualification_intervals["qualification_intervals　持續資格認定期間"]
  run_coverage_clocks["run_coverage_clocks　理算保障時點"] {
    uuid run_id PK, FK "理算版本鍵"
    timestamptz basis_at "條款指定的精確效力判斷時點"
    text zone_name "契約當地時區"
    uuid evidence_id FK "來源憑據鍵"
  }
  run_periods["run_periods　理算契約期間"] {
    uuid run_id PK, FK "理算版本鍵"
    uuid span_id FK "對應承保期間及契約週年"
    uuid schedule_id FK "繳費條件影響給付時指定"
  }
  run_contract_values["run_contract_values　理算契約價值"] {
    uuid run_id PK, FK "理算版本鍵"
    uuid measure_id PK, FK "固定當次採用的契約價值鍵"
  }
  run_event_groups["run_event_groups　理算事件分組"] {
    uuid run_id PK, FK "理算版本鍵"
    uuid event_group_id PK, FK "固定當次採用的事件分組鍵"
  }
  run_qualifications["run_qualifications　理算持續資格"] {
    uuid run_id PK, FK "理算版本鍵"
    uuid interval_id PK, FK "固定當次採用的持續資格鍵"
  }
  run_elections["run_elections　理算給付選擇"] {
    uuid run_id PK, FK "理算版本鍵"
    uuid election_id PK, FK "固定當次採用的給付選擇鍵"
  }
  claim_calculations ||--o| run_coverage_clocks : "理算版本鍵"
  evidence_records ||..o{ run_coverage_clocks : "來源憑據鍵"
  claim_calculations ||--o| run_periods : "理算版本鍵"
  coverage_periods ||..o{ run_periods : "對應承保期間及契約週年"
  premium_payment_terms |o..o{ run_periods : "繳費條件影響給付時指定"
  claim_calculations ||--o{ run_contract_values : "理算版本鍵"
  contract_value_records ||--o{ run_contract_values : "固定當次採用的契約價值鍵"
  claim_calculations ||--o{ run_event_groups : "理算版本鍵"
  benefit_event_groups ||--o{ run_event_groups : "固定當次採用的事件分組鍵"
  claim_calculations ||--o{ run_qualifications : "理算版本鍵"
  qualification_intervals ||--o{ run_qualifications : "固定當次採用的持續資格鍵"
  claim_calculations ||--o{ run_elections : "理算版本鍵"
  benefit_elections ||--o{ run_elections : "固定當次採用的給付選擇鍵"
```



<a id="fig-19p"></a>

### 19p　理算採用產險事實

BR-40　保留每次理算實際使用的事實版本。 [欄位](#dict-19p) · [相依](#nf-19p)

```mermaid
erDiagram
  direction TB
  claim_calculations["claim_calculations　理賠理算"]
  legal_acts["legal_acts　求償與法律行為"]
  pc_facts["pc_facts　產險事實紀錄"]
  run_evidence["run_evidence　理算憑據"]
  run_incidents["run_incidents　理算採用事故"]
  run_pc_facts["run_pc_facts　理算採用產險事實"] {
    uuid run_id PK,FK "重現指定理算"
    uuid fact_id PK,FK "鎖定採用版本"
  }
  run_act_exclusions["run_act_exclusions　理算排除法律行為"] {
    uuid run_id PK,FK "固定理算知識時點"
    uuid fact_id PK,FK "辨認被排除的行為"
    text reason_code  "說明不適用原因"
    uuid evidence_id FK "指定本次採信的排除依據"
  }
  run_object_dates["run_object_dates　標的採用事故時點"] {
    uuid run_id PK,FK "指定採用理算"
    uuid fact_id PK,FK "位置或組成事實"
    uuid revision_id PK,FK "已採事故版本以取得發生時點"
  }
  claim_calculations ||--o{ run_pc_facts : "重現指定理算"
  pc_facts ||--o{ run_pc_facts : "鎖定採用版本"
  legal_acts ||--o{ run_act_exclusions : "辨認被排除的行為"
  run_evidence ||..o{ run_act_exclusions : "固定理算知識時點"
  run_pc_facts ||--o{ run_object_dates : "指定採用理算"
  run_incidents ||--o{ run_object_dates : "指定採用理算"
```

<a id="fig-19h"></a>

### 19h　理算採用事實歷程

BR-55　同一次理算可以比較多個業務基準日。 [欄位](#dict-19h) · [相依](#nf-19h)

```mermaid
erDiagram
  direction TB
  claim_calculations["claim_calculations　理賠理算"]
  fact_changes["fact_changes　事實異動"]
  run_fact_changes["run_fact_changes　理算事實版本"] {
    uuid run_id PK,FK "鎖定理算知識截止"
    uuid change_id PK,FK "指向確切內容"
    date used_on PK "判定業務有效版本"
  }
  claim_calculations ||--o{ run_fact_changes : "鎖定理算知識截止"
  fact_changes ||--o{ run_fact_changes : "指向確切內容"
```

<a id="fig-19r"></a>

### 19r　事實核對與重算封存

BR-57　核對採用數量、缺件或排除理由並凍結執行依據。 [欄位](#dict-19r) · [相依](#nf-19r)

```mermaid
erDiagram
  direction TB
  claim_calculations["claim_calculations　理賠理算"]
  run_evidence["run_evidence　理算憑據"]
  run_fact_checks["run_fact_checks　理算事實核對"] {
    uuid run_id PK,FK "指定理算"
    text entity_name PK "對應該規則需要的類別"
    text status_code  "採用缺少或排除"
    text expected_hash  "採用集合摘要，缺件或排除時留空"
    text reason_code  "缺件或排除的具體理由"
    uuid evidence_id FK "固定採用清單或查核證據"
  }
  run_archives["run_archives　理算重現封存"] {
    uuid run_id PK,FK "連接原始快照及規則"
    text engine_hash  "引擎與依賴映像"
    text rule_hash  "實際載入的規則組"
    text input_hash  "完整輸入與版本清單"
    text output_hash  "含人工調整理算結果"
  }
  run_evidence ||..o{ run_fact_checks : "指定理算"
  claim_calculations ||--o| run_archives : "連接原始快照及規則"
```

<a id="fig-20"></a>

### 20　理算與前項給付

由理算明細查回其他給付的封存決定，核對扣抵與限額。 [查閱欄位](#dict-20)

```mermaid
erDiagram
  direction TB
  claim_calculations["claim_calculations　理賠理算"]
  decision_seals["decision_seals　理賠決定封存"]
  evidence_records["evidence_records　來源憑據"]
  expense_allocations["expense_allocations　費用分攤"]
  limit_accounts["limit_accounts　限額帳戶"]
  limit_programs["limit_programs　限額制度"]
  run_evidence["run_evidence　理算憑據"]
  calculation_inputs["calculation_inputs　理算輸入"] {
    uuid run_id PK, FK "理算版本鍵"
    text input_code PK "輸入項目"
    integer item_no PK "同項次序"
    numeric numeric_input "數值"
    text coded_input "類別值"
  }
  input_evidence["input_evidence　理算輸入憑據"] {
    uuid run_id PK, FK "理算版本鍵"
    text input_code PK, FK "輸入碼"
    integer item_no PK, FK "次序"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  calculation_items["calculation_items　理算明細"] {
    uuid run_id PK, FK "理算版本鍵"
    integer line_no PK "步驟序號"
    text component_code "金額項目"
    numeric amount "理賠幣增減額"
  }
  calculation_prior_awards["calculation_prior_awards　理算引用的其他項目核定"] {
    uuid run_id PK, FK, UK "理算版本鍵"
    uuid source_decision_id PK, FK "固定其他項目已封存的核定版本"
    integer line_no FK, UK "有扣抵時追到負額理算行"
  }
  calculation_adjustments["calculation_adjustments　理算調整"] {
    uuid run_id PK, FK "理算版本鍵"
    integer adjustment_no PK "調整序號"
    numeric delta_amount "理賠幣差額"
    text reason_code "修正理由"
    text actor_ref "經辦人"
  }
  run_expenses["run_expenses　理算認列費用"] {
    numeric converted_amount "異幣必填，理算服務逐分攤換算的案件幣金額，同幣留空"
    uuid expense_item_id FK "本次採認的申請項目"
    numeric expense_rate "異幣必填，每單位原幣可換案件幣金額"
    date rate_on "異幣匯率適用日"
    integer rate_scale "異幣換算後保留零至四位小數"
    uuid rate_evidence_id "異幣匯率來源，須由同批次採用"
    uuid run_id PK, FK "理算鍵"
    text receipt_ref PK, FK "憑證鍵"
    integer line_no PK, FK "原件行號"
    integer split_no PK, FK "行內分攤序號"
    numeric recognized  "認列額"
  }
  benefit_eligibility_periods["benefit_eligibility_periods　持續給付資格期間"] {
    uuid run_id PK, FK "理算版本鍵"
    date valid_from PK "資格起日"
    date valid_until "資格迄日不含"
    text state_code "資格結果"
  }
  run_limits["run_limits　理算限額用量"] {
    uuid run_id PK, FK "理算版本鍵"
    text account_ref PK, FK "帳戶鍵"
    numeric target_usage "本版絕對占用量"
    text basis_ref "計算依據"
  }
  limit_bases["limit_bases　限額分攤依據"] {
    uuid run_id PK, FK "理算版本鍵"
    text program_ref PK, FK "適用限額計畫"
    date basis_on "決定帳戶期間"
    uuid evidence_id PK, FK "來源憑據鍵"
    text source_line PK "來源內明細識別"
    numeric usage_qty "該明細按規則認列的用量"
  }
  claim_calculations ||--o{ calculation_inputs : "理算版本鍵"
  calculation_inputs ||--o{ input_evidence : "理算輸入複合鍵"
  run_evidence ||--o{ input_evidence : "理算憑據複合鍵"
  claim_calculations ||--o{ calculation_items : "理算版本鍵"
  claim_calculations ||--o{ calculation_prior_awards : "理算版本鍵"
  decision_seals ||--o{ calculation_prior_awards : "固定其他項目已封存的核定版本"
  calculation_items |o..o| calculation_prior_awards : "理算明細複合鍵"
  claim_calculations ||--o{ calculation_adjustments : "理算版本鍵"
  claim_calculations ||--o{ run_expenses : "理算版本鍵"
  expense_allocations ||--o{ run_expenses : "費用分攤複合鍵"
  claim_calculations ||--o{ benefit_eligibility_periods : "理算版本鍵"
  claim_calculations ||--o{ run_limits : "理算版本鍵"
  limit_accounts ||--o{ run_limits : "帳戶鍵"
  claim_calculations ||--o{ limit_bases : "理算版本鍵"
  limit_programs ||--o{ limit_bases : "適用限額計畫"
  evidence_records ||--o{ limit_bases : "來源憑據鍵"
```



<a id="fig-20a"></a>

### 20a　分攤與理算步驟

先核對他保順位與已付，再由運算明細及相依行還原計算順序。 [查閱欄位](#dict-20a)

```mermaid
erDiagram
  direction TB
  calculation_inputs["calculation_inputs　理算輸入"]
  calculation_items["calculation_items　理算明細"]
  claim_calculations["claim_calculations　理賠理算"]
  evidence_records["evidence_records　來源憑據"]
  other_insurance_coverages["other_insurance_coverages　其他保險承保資料"]
  other_insurance_payments["other_insurance_payments　其他保險給付紀錄"]
  run_other_payments["run_other_payments　理算採用他保給付"] {
    uuid run_id PK, FK "理算版本鍵"
    uuid payment_id PK, FK "他保給付通報鍵"
    numeric recognized "換算案件幣別後實際納入的金額"
    uuid exchange_evidence_id FK "異幣換算憑據，同幣時留空"
  }
  coordination_shares["coordination_shares　跨契約責任分攤"] {
    uuid run_id PK, FK "理算版本鍵"
    uuid other_id PK, FK "參與分攤的契約版本鍵"
    integer priority_no "要保順位"
    numeric share_amount "案件幣別分攤責任"
    numeric refund_amount "應退還的超額保費"
    uuid evidence_id FK "來源憑據鍵"
  }
  calculation_steps["calculation_steps　理算運算步驟"] {
    uuid run_id PK, FK "理算版本鍵"
    integer step_no PK "運算順序"
    text operation_code "規則包定義的運算"
    text rounding_code "進位規則或不進位"
    numeric step_result "步驟結果，供下游引用"
    integer line_no FK "計入總額時對應的理算行"
  }
  step_operands["step_operands　理算運算元"] {
    uuid run_id PK, FK "本次理算"
    integer step_no PK, FK "使用此值的步驟"
    integer operand_no PK "運算位置"
    integer prior_step FK "引用較早步驟"
    text input_code FK "原始輸入代碼"
    integer item_no FK "輸入項次"
  }
  evidence_records |o..o{ run_other_payments : "異幣換算憑據，同幣時留空"
  claim_calculations ||--o{ run_other_payments : "理算版本鍵"
  other_insurance_payments ||--o{ run_other_payments : "他保給付通報鍵"
  claim_calculations ||--o{ coordination_shares : "理算版本鍵"
  other_insurance_coverages ||--o{ coordination_shares : "參與分攤的契約版本鍵"
  evidence_records ||..o{ coordination_shares : "來源憑據鍵"
  claim_calculations ||--o{ calculation_steps : "理算版本鍵"
  calculation_items |o..o{ calculation_steps : "理算明細複合鍵"
  calculation_steps ||--o{ step_operands : "理算運算步驟複合鍵"
  calculation_steps |o..o{ step_operands : "引用較早步驟"
  calculation_inputs |o..o{ step_operands : "引用原始輸入"
```



<a id="fig-20b"></a>

### 20b　分段理算與契約更正

每段可另選契約年度、承保條件與計算步驟。追溯更正保留原件及各理算採用的處理方式。 [查閱欄位](#dict-20b)

```mermaid
erDiagram
  direction TB
  calculation_steps["calculation_steps　理算運算步驟"]
  claim_calculations["claim_calculations　理賠理算"]
  coverage_periods["coverage_periods　承保期間"]
  coverage_terms["coverage_terms　承保條件歷程"]
  evidence_records["evidence_records　來源憑據"]
  calculation_segments["calculation_segments　理算期間明細"] {
    uuid run_id PK, FK "理算版本鍵"
    integer step_no PK, FK "本段對應的計算步驟"
    uuid span_id FK "本段所屬承保期間"
    uuid coverage_term_id FK "分段採用的承保條件版本"
    date from_on "起算日，包含"
    date until_on "截止日，不包含"
  }
  run_corrections["run_corrections　理算採用更正"] {
    uuid run_id PK, FK "理算版本鍵"
    uuid coverage_term_id PK, FK "更正涉及的承保條件"
    text impact_code "本項採用的處理"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  coverage_periods ||..o{ calculation_segments : "本段所屬承保期間"
  coverage_terms ||..o{ calculation_segments : "分段採用的承保條件版本"
  calculation_steps ||--o| calculation_segments : "理算運算步驟複合鍵"
  claim_calculations ||--o{ run_corrections : "理算版本鍵"
  coverage_terms ||--o{ run_corrections : "更正涉及的承保條件"
  evidence_records ||--o{ run_corrections : "來源憑據鍵"
```



<a id="fig-20d"></a>

### 20d　自負額扣抵

BR-37　按封存決定的有效版本計入扣抵，不重複儲存金額。 [欄位](#dict-20d) · [相依](#nf-20d)

```mermaid
erDiagram
  direction TB
  calculation_items["calculation_items　理算明細"]
  deductible_accounts["deductible_accounts　自負額帳戶"]
  run_deductibles["run_deductibles　自負額理算行"] {
    uuid run_id PK,FK "與行號共同識別理算"
    integer line_no PK,FK "取原明細的負金額"
    uuid deductible_id FK "計入的帳戶"
  }
  deductible_accounts ||..o{ run_deductibles : "計入的帳戶"
  calculation_items ||--o| run_deductibles : "與行號共同識別理算"
```

<a id="fig-21"></a>

### 21　覆核與例外

追查應審項目、規則結論及例外授權。 [查閱欄位](#dict-21)

```mermaid
erDiagram
  direction TB
  claim_calculations["claim_calculations　理賠理算"]
  claim_review_units["claim_review_units　理賠審理單元"]
  coverage_benefits["coverage_benefits　保險給付項目"]
  evidence_records["evidence_records　來源憑據"]
  policy_claims["policy_claims　理賠案件"]
  procedures["procedures　手術及處置"]
  review_candidates["review_candidates　候選手術"] {
    uuid claim_id PK, FK "所屬案件"
    uuid coverage_id PK, FK "承保項目鍵"
    text benefit_ref PK, FK "給付項次"
    uuid procedure_id PK, FK "待審手術"
    uuid evidence_id FK "來源憑據鍵"
  }
  candidate_results["candidate_results　候選手術處理結果"] {
    uuid claim_id PK, FK "候選手術所屬案件"
    uuid coverage_id PK, FK "承保項目鍵"
    text benefit_ref PK, FK "給付項次"
    uuid procedure_id PK, FK "定位原手術紀錄"
    uuid review_unit_id FK "審理單元鍵"
    text reason_code "排除原因碼"
    timestamptz reviewed_at PK "區分重審並還原當時處理結果"
    text reviewer_ref "誰處理這次審查"
  }
  run_reviews["run_reviews　理算覆核"] {
    uuid run_id PK, FK "理算版本鍵"
    integer step_no PK "順序"
    text stage_code "關卡"
    text actor_ref "執行人"
    timestamptz reviewed_at "審查時間"
    text authority_ref "授權政策版本"
    text result_code "結果"
  }
  rule_conclusions["rule_conclusions　規則建議結果"] {
    uuid run_id PK, FK "理算版本鍵"
    text outcome "保存原始建議結果"
    text reason_code "部分核給或拒賠的原因碼"
    uuid evidence_id FK "來源憑據鍵"
  }
  decision_exceptions["decision_exceptions　例外核准"] {
    uuid run_id PK, FK "理算版本鍵"
    text approved_code "經例外授權的最終決定"
    text authority_ref "回查核准人與權限"
    text exception_code "偏離建議的依據"
    text reason_code "改判後的原因碼"
    uuid evidence_id FK "來源憑據鍵"
  }
  policy_claims ||--o{ review_candidates : "所屬案件"
  procedures ||--o{ review_candidates : "待審手術"
  evidence_records ||..o{ review_candidates : "來源憑據鍵"
  coverage_benefits ||--o{ review_candidates : "保險給付項目複合鍵"
  claim_review_units |o..o{ candidate_results : "審理單元鍵"
  review_candidates ||--o{ candidate_results : "候選手術複合鍵"
  claim_calculations ||--o{ run_reviews : "理算版本鍵"
  claim_calculations ||--o| rule_conclusions : "理算版本鍵"
  evidence_records ||..o{ rule_conclusions : "來源憑據鍵"
  rule_conclusions ||--o| decision_exceptions : "理算版本鍵"
  evidence_records ||..o{ decision_exceptions : "來源憑據鍵"
```



<a id="fig-21n"></a>

### 21n　通知送達途徑

BR-60　逐次記錄通道及實際發送時刻。 [欄位](#dict-21n) · [相依](#nf-21n)

```mermaid
erDiagram
  direction TB
  contact_points["contact_points　聯絡點"]
  decision_notices["decision_notices　理賠決定通知"]
  notice_routes["notice_routes　決定通知途徑"] {
    uuid decision_id PK,FK "所涉決定"
    uuid recipient_id PK,FK "實際受通知人"
    uuid evidence_id PK,FK "原通知憑據"
    uuid contact_id PK,FK "本次端點"
    timestamptz sent_at PK "查核當時授權"
  }
  contact_points ||--o{ notice_routes : "本次端點"
  decision_notices ||--o{ notice_routes : "所涉決定"
```

<a id="fig-22"></a>

### 22　核賠與通知

由每次決定查回採信內容、封存及通知。 [查閱欄位](#dict-22)

```mermaid
erDiagram
  direction TB
  claim_calculations["claim_calculations　理賠理算"]
  death_findings["death_findings　身故查證"]
  evidence_records["evidence_records　來源憑據"]
  functional_findings["functional_findings　失能及長照認定"]
  revision_causes["revision_causes　事故版本原因"]
  limit_accounts["limit_accounts　限額帳戶"]
  losses["losses　損失"]
  parties["parties　主體"]
  survival_checks["survival_checks　生存查證"]
  claim_decisions["claim_decisions　理賠決定"] {
    uuid decision_id PK "理賠決定鍵"
    numeric cash_entitlement "裁定現金權利總額"
    uuid prior_decision_id FK "前次核定鍵"
    uuid run_id FK, UK "理算版本鍵"
    timestamptz decided_at "核定時間"
    text decision_code "裁定結果"
    text reason_code "裁定理由"
    text reviewer_ref "核定人"
  }
  decision_evidence["decision_evidence　理賠決定憑據"] {
    uuid decision_id PK, FK "理賠決定鍵"
    uuid evidence_id PK, FK "來源憑據鍵"
    text weight_code "採信結果"
    text reason_code "取捨原因"
  }
  decision_deaths["decision_deaths　核賠採用身故查證"] {
    uuid decision_id PK, FK "理賠決定鍵"
    uuid incident_party_id FK "身故當事人"
    timestamptz checked_at FK "查證時點"
  }
  decision_causes["decision_causes　核賠採用事故原因"] {
    uuid decision_id PK, FK "理賠決定鍵"
    uuid revision_id PK, FK "採用的事故版本鍵"
    text cause_scheme PK, FK "代碼表識別"
    text cause_version PK, FK "代碼表版本"
    text cause_code PK, FK "成因碼"
    text finding_code "判斷結果"
  }
  decision_findings["decision_findings　核賠採用失能與長照認定"] {
    uuid decision_id PK, FK "理賠決定鍵"
    uuid finding_id PK, FK "認定鍵"
    text basis_role "採用方式"
  }
  decision_survival["decision_survival　核賠採用生存查證"] {
    uuid decision_id PK, FK "理賠決定鍵"
    uuid check_id FK "查核鍵"
  }
  decision_losses["decision_losses　核定損失"] {
    uuid decision_id PK, FK "理賠決定鍵"
    uuid loss_id PK, FK "損失鍵"
    numeric assessed_amount "核損額"
    text liability_mode "歸責方式"
  }
  decision_seals["decision_seals　理賠決定封存"] {
    uuid decision_id PK, FK "理賠決定鍵"
    timestamptz sealed_at "封存時間"
  }
  decision_notices["decision_notices　理賠決定通知"] {
    uuid decision_id PK, FK "理賠決定鍵"
    uuid recipient_id PK, FK "對象"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  limit_movements["limit_movements　限額異動"] {
    uuid decision_id PK, FK "理賠決定鍵"
    text account_ref PK, FK "額度鍵"
    numeric delta_amount "依制度單位的有號異動"
  }
  claim_calculations ||..o| claim_decisions : "理算版本鍵"
  claim_decisions |o..o{ claim_decisions : "前次核定鍵"
  claim_decisions ||--o{ decision_evidence : "理賠決定鍵"
  evidence_records ||--o{ decision_evidence : "來源憑據鍵"
  claim_decisions ||--o| decision_deaths : "理賠決定鍵"
  death_findings ||..o{ decision_deaths : "身故查證複合鍵"
  claim_decisions ||--o{ decision_causes : "理賠決定鍵"
  revision_causes ||--o{ decision_causes : "事故版本與原因複合鍵"
  claim_decisions ||--o{ decision_findings : "理賠決定鍵"
  functional_findings ||--o{ decision_findings : "認定鍵"
  claim_decisions ||--o| decision_survival : "理賠決定鍵"
  survival_checks ||..o{ decision_survival : "查核鍵"
  claim_decisions ||--o{ decision_losses : "理賠決定鍵"
  losses ||--o{ decision_losses : "損失鍵"
  claim_decisions ||--o| decision_seals : "理賠決定鍵"
  claim_decisions ||--o{ decision_notices : "理賠決定鍵"
  parties ||--o{ decision_notices : "對象"
  evidence_records ||--o{ decision_notices : "來源憑據鍵"
  claim_decisions ||--o{ limit_movements : "理賠決定鍵"
  limit_accounts ||--o{ limit_movements : "額度鍵"
```



<a id="fig-22a"></a>

### 22a　額度保留、履行與承保異動

正式占用與申請前保留分開核對。賠款耗用、復額及給付造成的效力變化各保留原件。 [查閱欄位](#dict-22a)

```mermaid
erDiagram
  direction TB
  claim_decisions["claim_decisions　理賠決定"]
  coverage_amounts["coverage_amounts　承保金額"]
  coverage_effectivity["coverage_effectivity　承保效力異動"]
  evidence_records["evidence_records　來源憑據"]
  limit_accounts["limit_accounts　限額帳戶"]
  limit_holds["limit_holds　額度預占與保留"] {
    uuid hold_id PK "保留識別鍵"
    text account_ref FK, UK "共用限額帳戶"
    text entitlement_ref UK "尚未立案也可識別的應給付事由"
    uuid evidence_id FK "來源憑據鍵"
  }
  limit_hold_events["limit_hold_events　額度保留異動"] {
    uuid hold_id PK, FK "保留識別鍵"
    timestamptz recorded_at PK "本次狀態登錄時間"
    text state_code "預占、保留、釋放或轉正式占用"
    numeric held_qty "本版仍占用數量，結束時為零"
    uuid decision_id FK "理賠決定鍵"
    uuid evidence_id FK "來源憑據鍵"
  }
  coverage_amount_movements["coverage_amount_movements　承保金額異動"] {
    uuid movement_id PK "保額過帳鍵"
    uuid coverage_term_id FK "原承保條件鍵"
    text amount_type FK "對應原約定金額類別"
    text movement_kind "耗用、恢復、調整或沖回"
    numeric delta_amount "同原幣別的有號異動額"
    timestamptz effective_at "保額變動生效時點"
    timestamptz recorded_at "異動登錄時間"
    uuid decision_id FK "理賠決定鍵"
    uuid evidence_id FK "來源憑據鍵"
  }
  decision_effects["decision_effects　給付引致承保效力異動"] {
    uuid coverage_id PK, FK "承保項目鍵"
    date effective_on PK, FK "被引用的效力生效日"
    timestamptz recorded_at PK, FK "固定該效力登錄版本"
    uuid decision_id FK "理賠決定鍵"
    uuid evidence_id FK "來源憑據鍵"
  }
  limit_accounts ||..o{ limit_holds : "共用限額帳戶"
  evidence_records ||..o{ limit_holds : "來源憑據鍵"
  limit_holds ||--o{ limit_hold_events : "保留識別鍵"
  claim_decisions |o..o{ limit_hold_events : "理賠決定鍵"
  evidence_records ||..o{ limit_hold_events : "來源憑據鍵"
  claim_decisions |o..o{ coverage_amount_movements : "理賠決定鍵"
  evidence_records ||..o{ coverage_amount_movements : "來源憑據鍵"
  coverage_amounts ||..o{ coverage_amount_movements : "承保金額複合鍵"
  claim_decisions ||..o{ decision_effects : "理賠決定鍵"
  evidence_records ||..o{ decision_effects : "來源憑據鍵"
  coverage_effectivity ||--o| decision_effects : "承保效力異動複合鍵"
```



<a id="fig-22b"></a>

### 22b　受益權分配決定與封存

每次分配引用已封存核賠。分配可獨立更正，保留歷次權利人、期別和差額。 [查閱欄位](#dict-22b)

```mermaid
erDiagram
  direction TB
  claim_decisions["claim_decisions　理賠決定"]
  evidence_records["evidence_records　來源憑據"]
  allocation_decisions["allocation_decisions　分配決定"] {
    uuid allocation_decision_id PK "分配決定鍵"
    uuid claim_decision_id FK "已核定給付的理賠決定鍵"
    uuid prior_allocation_decision_id FK "前次分配鍵，首次留空"
    timestamptz decided_at "判定時間，控制先後與證據截點"
    text reviewer_ref "分配審核人，供覆核追蹤"
    text reason_code "首次分配"
  }
  allocation_evidence["allocation_evidence　分配決定憑據"] {
    uuid allocation_decision_id PK, FK "分配決定鍵"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  allocation_seals["allocation_seals　分配封存"] {
    uuid allocation_decision_id PK, FK "分配決定鍵"
    timestamptz sealed_at "封存時間，禁止事後追加明細"
  }
  claim_decisions ||..o{ allocation_decisions : "已核定給付的理賠決定鍵"
  allocation_decisions |o..o{ allocation_decisions : "前次分配鍵，首次留空"
  allocation_decisions ||--o{ allocation_evidence : "分配決定鍵"
  evidence_records ||--o{ allocation_evidence : "來源憑據鍵"
  allocation_decisions ||--o| allocation_seals : "分配決定鍵"
```



<a id="fig-23"></a>

### 23　給付權利與義務

由給付義務追查每版權利與不同給付方式。 [查閱欄位](#dict-23)

```mermaid
erDiagram
  direction TB
  allocation_decisions["allocation_decisions　分配決定"]
  claim_decisions["claim_decisions　理賠決定"]
  claim_review_units["claim_review_units　理賠審理單元"]
  evidence_records["evidence_records　來源憑據"]
  parties["parties　主體"]
  beneficiary_findings["beneficiary_findings　給付權利人認定"] {
    uuid allocation_decision_id PK, FK "分配決定鍵"
    uuid beneficiary_id PK, FK "候選權利人"
    text basis_code "取得權利依據"
    text result_code "權利結論"
    numeric right_amount "本版現金權利本金"
  }
  beneficiary_finding_evidence["beneficiary_finding_evidence　給付權利認定憑據"] {
    uuid allocation_decision_id PK, FK "分配決定鍵"
    uuid beneficiary_id PK, FK "候選權利人"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  benefit_obligations["benefit_obligations　保險給付義務"] {
    uuid obligation_id PK "給付義務鍵"
    uuid review_unit_id FK, UK "審理單元鍵"
    text obligation_ref UK "審理單元內穩定的業務識別"
  }
  period_rights["period_rights　各版給付權利"] {
    uuid allocation_decision_id PK, FK "分配決定鍵"
    uuid beneficiary_id PK, FK "核對各受益人的權利份額"
    uuid obligation_id PK, FK "給付義務鍵"
    numeric amount "本筆理賠幣金額，用於逐筆平衡"
  }
  awarded_benefits["awarded_benefits　核定給付內容"] {
    uuid benefit_id PK "給付鍵，連到現金期款或保費豁免"
    uuid allocation_decision_id FK, UK "分配決定鍵"
    text benefit_kind UK "履行方式，決定是否產生現金支付"
  }
  premium_waivers["premium_waivers　保費豁免"] {
    uuid benefit_id PK, FK "給付鍵"
    text premium_ref PK "保費項目"
    date starts_on PK "首個免繳日"
    date ends_before "恢復繳費日"
  }
  waiver_events["waiver_events　豁免狀態異動"] {
    uuid benefit_id PK, FK "義務鍵"
    text premium_ref PK, FK "費項"
    date starts_on PK, FK "原起日"
    date effective_on PK "異動生效日"
    text state_code "履行狀態"
    uuid evidence_id FK "來源憑據鍵"
  }
  fund_redemptions["fund_redemptions　基金贖回"] {
    text trade_ref PK "成交識別"
    uuid decision_id FK "理賠決定鍵"
    text fund_ref "標的鍵"
    date valuation_on "評價日"
    numeric units "贖回單位"
    numeric proceeds "理賠幣實際淨額"
  }
  allocation_decisions ||--o{ beneficiary_findings : "分配決定鍵"
  parties ||--o{ beneficiary_findings : "候選權利人"
  evidence_records ||--o{ beneficiary_finding_evidence : "來源憑據鍵"
  beneficiary_findings ||--o{ beneficiary_finding_evidence : "給付權利人認定複合鍵"
  claim_review_units ||..o{ benefit_obligations : "審理單元鍵"
  benefit_obligations ||--o{ period_rights : "給付義務鍵"
  beneficiary_findings ||--o{ period_rights : "給付權利人認定複合鍵"
  allocation_decisions ||..o{ awarded_benefits : "分配決定鍵"
  awarded_benefits ||--o{ premium_waivers : "給付鍵"
  evidence_records ||..o{ waiver_events : "來源憑據鍵"
  premium_waivers ||--o{ waiver_events : "保費豁免複合鍵"
  claim_decisions ||..o{ fund_redemptions : "理賠決定鍵"
```



<a id="fig-23a"></a>

### 23a　擔保權與清償順位

按擔保標的、債權及核定時未償額核對優先清償。 [查閱欄位](#dict-23a)

```mermaid
erDiagram
  direction TB
  allocation_decisions["allocation_decisions　分配決定"]
  evidence_records["evidence_records　來源憑據"]
  insured_subjects["insured_subjects　保險標的"]
  parties["parties　主體"]
  security_interests["security_interests　標的擔保權"] {
    uuid interest_id PK "擔保權鍵"
    uuid subject_id FK "擔保標的鍵"
    uuid creditor_id FK "優先受償的債權人"
    uuid debtor_id FK "債務人鍵"
    uuid evidence_id FK "來源憑據鍵"
  }
  priority_settlements["priority_settlements　優先清償明細"] {
    uuid allocation_decision_id PK, FK "分配決定鍵"
    uuid interest_id PK, FK "擔保權鍵"
    integer priority_no "清償順位"
    numeric outstanding "核定時查證未償額"
    numeric allocated "案件幣別優先清償額"
    uuid evidence_id FK "來源憑據鍵"
  }
  insured_subjects ||..o{ security_interests : "擔保標的鍵"
  parties ||..o{ security_interests : "優先受償的債權人"
  parties ||..o{ security_interests : "債務人鍵"
  evidence_records ||..o{ security_interests : "來源憑據鍵"
  allocation_decisions ||--o{ priority_settlements : "分配決定鍵"
  security_interests ||--o{ priority_settlements : "擔保權鍵"
  evidence_records ||..o{ priority_settlements : "來源憑據鍵"
```



<a id="fig-20r"></a>

### 20r　他保費用採用與複查

給付版本、費用行、分攤與本次採用金額必須可核對。 [欄位](#dict-20r) · [相依](#nf-20r)

```mermaid
erDiagram
  direction TB
  other_insurance_payments["other_insurance_payments　其他保險給付紀錄"]
  other_payment_expenses["other_payment_expenses　他保給付費用分攤"]
  review_decisions["review_decisions　審查所涉原決定"]
  run_expenses["run_expenses　理算認列費用"]
  run_other_payments["run_other_payments　理算採用他保給付"]
  run_payment_expenses["run_payment_expenses　他保費用採用明細"] {
    uuid run_id PK, FK "理算鍵"
    uuid payment_id PK, FK "他保給付鍵"
    text receipt_ref PK, FK "憑證鍵"
    integer line_no PK, FK "原件行號"
    integer split_no PK, FK "行內分攤序號"
    numeric receipt_amount  "原憑證幣別扣抵額"
    numeric original_amount  "他保原幣額"
    numeric recognized  "認列額"
  }
  other_payment_reviews["other_payment_reviews　他保給付複查來源"] {
    uuid review_id PK,FK "被複查的原決定所屬事項"
    uuid payment_id PK,FK "觸發複查的首報或更正版本"
  }
  run_other_payments ||--o{ run_payment_expenses : "採用此明細的理算"
  other_payment_expenses ||--o{ run_payment_expenses : "原他保給付版本"
  run_expenses ||--o{ run_payment_expenses : "採用此明細的理算"
  review_decisions ||--o{ other_payment_reviews : "被複查的原決定所屬事項"
  other_insurance_payments ||--o{ other_payment_reviews : "觸發複查的首報或更正版本"
```

<a id="fig-23r"></a>

### 23r　抵押債權優先資格

按採用條款規則和分配決定留存資格、通知、代繳及履行證明。 [欄位](#dict-23r) · [相依](#nf-23r)

```mermaid
erDiagram
  direction TB
  calculation_rule_versions["calculation_rule_versions　理算規則版本"]
  evidence_records["evidence_records　來源憑據"]
  payouts["payouts　實際付款"]
  priority_settlements["priority_settlements　優先清償明細"]
  mortgage_rules["mortgage_rules　抵押優先給付規則"] {
    uuid rule_version_id PK,FK "適用的不可變理算規則"
    text zone_name  "通知與繳付適用時區"
    integer cure_days  "通知後可代繳日數"
    integer proof_days  "清償後繳款證明期限日數"
  }
  mortgage_findings["mortgage_findings　抵押權保費資格認定"] {
    uuid allocation_decision_id PK,FK "本次分配版"
    uuid interest_id PK,FK "受償抵押權"
    boolean premium_current  "保費是否原已繳清"
    uuid evidence_id FK "本次保費狀態依據"
    date notified_on  "欠費時通知抵押權人日"
    uuid notice_id FK "已通知時的送達證明"
    date paid_on  "抵押權人代繳日"
    uuid payment_id FK "已代繳時的收款證明"
  }
  mortgage_proofs["mortgage_proofs　抵押清償繳款證明"] {
    uuid allocation_decision_id PK,FK "分配版"
    uuid interest_id PK,FK "受償權"
    text payment_ref PK,FK "清償實付鍵"
    uuid evidence_id FK "收到的繳款證明"
  }
  calculation_rule_versions ||--o| mortgage_rules : "適用的不可變理算規則"
  evidence_records ||..o{ mortgage_findings : "本次保費狀態依據"
  evidence_records |o..o{ mortgage_findings : "已通知時的送達證明"
  evidence_records |o..o{ mortgage_findings : "已代繳時的收款證明"
  priority_settlements ||--o| mortgage_findings : "本次分配版"
  evidence_records ||..o{ mortgage_proofs : "收到的繳款證明"
  payouts ||--o{ mortgage_proofs : "清償實付鍵"
  mortgage_findings ||--o{ mortgage_proofs : "分配版"
```

<a id="fig-23s"></a>

### 23s　核定分配方法與比例

[逐欄說明](#dict-23s) · [候選鍵](#nf-23s) · [業務與驗收](#rights-requests)

```mermaid
erDiagram
  direction TB
  allocation_terms["allocation_terms　核定分配依據"] {
    uuid allocation_decision_id PK, FK "分配決定鍵"
    uuid designation_id FK "完整指定版本鍵"
    integer priority_no "受益順位"
    integer rounding_scale "最小支付精度"
    text override_reason_code "偏離指定時必填"
  }
  beneficiary_shares["beneficiary_shares　核定受益份額"] {
    uuid allocation_decision_id PK, FK "分配決定鍵"
    uuid beneficiary_id PK, FK "受益主體鍵"
    text allocation_method "分配方式"
    integer share_numerator "比例分子"
    integer share_denominator "比例分母"
  }
  allocation_decisions ||--o| allocation_terms : "分配決定鍵"
  beneficiary_designations |o..o{ allocation_terms : "完整指定版本鍵"
  allocation_terms ||--o{ beneficiary_shares : "分配決定鍵"
  beneficiary_findings ||--o| beneficiary_shares : "分配決定鍵"
```

<a id="fig-23p"></a>

### 23p　分配例外憑證

[欄位](#dict-23p) · [正規化](#nf-23p) · [業務規則](#retest)

```mermaid
erDiagram
  direction TB
  allocation_override_evidence["allocation_override_evidence　分配例外憑證"] {
    uuid allocation_decision_id PK, FK "分配決定鍵"
    uuid evidence_id PK, FK "證據鍵"
  }
  allocation_terms ||--o{ allocation_override_evidence : "分配決定鍵"
  allocation_evidence ||--o| allocation_override_evidence : "分配決定鍵"
```

<a id="fig-24"></a>

### 24　分期與分配

核對各期資格、權利人及應付分配。 [查閱欄位](#dict-24)

```mermaid
erDiagram
  direction TB
  awarded_benefits["awarded_benefits　核定給付內容"]
  benefit_obligations["benefit_obligations　保險給付義務"]
  evidence_records["evidence_records　來源憑據"]
  functional_findings["functional_findings　失能及長照認定"]
  parties["parties　主體"]
  survival_checks["survival_checks　生存查證"]
  benefit_installments["benefit_installments　保險給付期次"] {
    uuid installment_id PK "應付鍵"
    uuid benefit_id FK, UK "給付鍵"
    integer installment_no UK "期次"
    date due_on "應付日"
    numeric approved_amount "本期核定額"
    date entitlement_on "給付歸屬日"
    uuid obligation_id FK "給付義務鍵"
  }
  installment_survival["installment_survival　期次生存查證"] {
    uuid installment_id PK, FK "應付鍵"
    uuid check_id PK, FK "生存查核"
  }
  installment_findings["installment_findings　期次失能與長照認定"] {
    uuid installment_id PK, FK "應付鍵"
    uuid finding_id PK, FK "功能認定"
  }
  installment_events["installment_events　期次付款管制"] {
    uuid installment_id PK, FK "期款鍵"
    integer event_no PK "順序"
    text state_code "管制結果"
    uuid evidence_id FK "來源憑據鍵"
  }
  benefit_allocations["benefit_allocations　給付權利人分配明細"] {
    uuid allocation_id PK "權利人分配鍵"
    uuid installment_id FK, UK "應付鍵"
    uuid beneficiary_id FK, UK "權利人"
    numeric principal "分得本金"
  }
  settlement_adjustments["settlement_adjustments　給付結算調整"] {
    uuid allocation_id PK, FK "權利人分配鍵"
    text adjustment_ref PK "結算明細鍵"
    text adjustment_code "加減款類別"
    numeric amount "有號金額"
  }
  benefit_obligations ||..o{ benefit_installments : "給付義務鍵"
  awarded_benefits ||..o{ benefit_installments : "給付鍵"
  benefit_installments ||--o{ installment_survival : "應付鍵"
  survival_checks ||--o{ installment_survival : "生存查核"
  benefit_installments ||--o{ installment_findings : "應付鍵"
  functional_findings ||--o{ installment_findings : "功能認定"
  benefit_installments ||--o{ installment_events : "期款鍵"
  evidence_records ||..o{ installment_events : "來源憑據鍵"
  benefit_installments ||..o{ benefit_allocations : "應付鍵"
  parties ||..o{ benefit_allocations : "權利人"
  benefit_allocations ||--o{ settlement_adjustments : "權利人分配鍵"
```



<a id="fig-24r"></a>

### 24r　給付受領指定、給付受領明細、受領依據

[欄位](#dict-24r) · [正規化](#nf-24r) · [業務規則](#recipients)

```mermaid
erDiagram
  direction TB
  benefit_recipient_assignments["benefit_recipient_assignments　給付受領指定"] {
    boolean suspended "停領時不指定收款人，預設否"
    uuid assignment_id PK "受領版本鍵"
    uuid allocation_id FK "分配鍵"
    uuid prior_assignment_id FK "前一受領版本鍵"
    timestamptz determined_at "受領核定時刻"
    text determined_by "受領核定人識別"
    text reason_code "改派原因"
  }
  benefit_recipients["benefit_recipients　給付受領明細"] {
    uuid benefit_recipient_id PK "受領明細鍵"
    uuid assignment_id FK "受領版本鍵"
    uuid party_id FK "實際收款主體鍵"
    text recipient_role "受領身分"
    numeric principal_amount "核定受領本金"
    numeric interest_amount "核定受領利息"
    timestamptz valid_until "受領期限"
  }
  recipient_evidence["recipient_evidence　受領依據"] {
    uuid benefit_recipient_id PK, FK "受領明細鍵"
    uuid evidence_id PK, FK "受領依據鍵"
  }
  benefit_allocations ||..o{ benefit_recipient_assignments : "分配鍵"
  benefit_recipient_assignments |o..o| benefit_recipient_assignments : "前一受領版本鍵"
  benefit_recipient_assignments ||..o{ benefit_recipients : "受領版本鍵"
  parties ||..o{ benefit_recipients : "實際收款主體鍵"
  benefit_recipients ||--o{ recipient_evidence : "受領明細鍵"
  evidence_records ||--o{ recipient_evidence : "受領依據鍵"
```

<a id="fig-25"></a>

### 25　遲延利息

按給付拆分本金期間、停計事由與利息核定。 [查閱欄位](#dict-25)

```mermaid
erDiagram
  direction TB
  benefit_allocations["benefit_allocations　給付權利人分配明細"]
  claim_deadlines["claim_deadlines　理賠期限"]
  evidence_records["evidence_records　來源憑據"]
  settlement_authorizations["settlement_authorizations　結算調整授權"]
  late_interest_calculations["late_interest_calculations　遲延利息理算"] {
    uuid calculation_id PK "追蹤獨立試算與核定"
    uuid deadline_id FK "固定計息採用的期限版本"
    uuid allocation_id FK, UK "權利人分配鍵"
    date until_on "試算截止日，不含當日"
    timestamptz calculated_at UK "固定試算知悉時點"
    uuid evidence_id FK "來源憑據鍵"
  }
  interest_suspensions["interest_suspensions　停計期間"] {
    uuid calculation_id PK, FK "計息試算版本"
    date from_on PK "區間首日含當日"
    date until_on "區間終點不含當日"
    text reason_scheme "代碼表識別"
    text reason_code "停計依據"
    uuid evidence_id FK "來源憑據鍵"
  }
  interest_segments["interest_segments　計息區段"] {
    uuid calculation_id PK, FK "計息試算版本"
    date from_on PK "區間首日含當日"
    date until_on "區間終點不含當日"
    numeric principal "該段未付計息本金"
    numeric annual_rate "年利率比例值如0.05"
    numeric amount "規則捨入後的本段利息"
  }
  late_interest_decisions["late_interest_decisions　遲延利息核定"] {
    uuid calculation_id PK, FK "計息試算版本"
    timestamptz decided_at "核定先後順序"
    text reviewer_ref "核定人員"
    numeric amount "核定後累計應計利息"
    text reason_code "調整或否決時必填"
    text authorization_ref FK, UK "有差額才連結入帳授權"
  }
  benefit_allocations ||..o{ late_interest_calculations : "權利人分配鍵"
  claim_deadlines ||..o{ late_interest_calculations : "固定計息採用的期限版本"
  evidence_records ||..o{ late_interest_calculations : "來源憑據鍵"
  late_interest_calculations ||--o{ interest_suspensions : "計息試算版本"
  evidence_records ||..o{ interest_suspensions : "來源憑據鍵"
  late_interest_calculations ||--o{ interest_segments : "計息試算版本"
  late_interest_calculations ||--o| late_interest_decisions : "計息試算版本"
  settlement_authorizations |o..o| late_interest_decisions : "有差額才連結入帳授權"
```



<a id="fig-25a"></a>

### 25a　債權抵銷與付款前結算

同一債權按來源共用額度。結算逐筆固定可付本金與利息，保留付款前的核准依據。 [查閱欄位](#dict-25a)

```mermaid
erDiagram
  direction TB
  benefit_allocations["benefit_allocations　給付權利人分配明細"]
  evidence_records["evidence_records　來源憑據"]
  parties["parties　主體"]
  settlement_adjustments["settlement_adjustments　給付結算調整"]
  offset_debts["offset_debts　可抵銷債權"] {
    uuid debt_id PK "債權鍵，跨理賠項目共用"
    uuid debtor_id FK "債務人鍵，核對抵銷對象"
    text debt_ref UK "來源帳務系統唯一債權明細號"
    text debt_kind "借款本金"
    text currency_code "債權計價幣別"
    numeric amount "可抵銷原額上限"
    uuid evidence_id FK "來源憑據鍵"
  }
  offset_applications["offset_applications　債權抵銷明細"] {
    uuid allocation_id PK, FK "權利人分配鍵"
    text adjustment_ref PK, FK "已核准抵銷調整行，金額取自該行"
    uuid debt_id FK "實際清償的債權鍵"
    date effective_on "抵銷生效日，切分計息本金"
  }
  settlements["settlements　結算核准"] {
    uuid settlement_id PK "一次核准批次鍵"
    timestamptz approved_at "結算核准時點"
    text approver_ref "核准人識別，追溯責任"
  }
  settlement_items["settlement_items　結算明細"] {
    uuid settlement_id PK, FK "結算批次鍵"
    uuid allocation_id PK, FK "權利人分配鍵"
    numeric principal_open "核准時未付本金快照"
    numeric interest_open "核准時未付利息快照，獨立於本金"
  }
  parties ||..o{ offset_debts : "債務人鍵，核對抵銷對象"
  evidence_records ||..o{ offset_debts : "來源憑據鍵"
  offset_debts ||..o{ offset_applications : "實際清償的債權鍵"
  settlement_adjustments ||--o| offset_applications : "給付結算調整複合鍵"
  settlements ||--o{ settlement_items : "結算批次鍵"
  benefit_allocations ||--o{ settlement_items : "權利人分配鍵"
```



<a id="fig-26"></a>

### 26　付款與退匯

從指示行追到實付、退匯及利息返還。 [查閱欄位](#dict-26)

```mermaid
erDiagram
  direction TB
  benefit_allocations["benefit_allocations　給付權利人分配明細"]
  evidence_records["evidence_records　來源憑據"]
  parties["parties　主體"]
  settlement_items["settlement_items　結算明細"]
  settlement_authorizations["settlement_authorizations　結算調整授權"] {
    text authorization_ref PK "授權交易鍵"
    uuid allocation_id FK "權利人分配鍵"
    text adjustment_code "項目"
    numeric amount "核准有號額"
    text approver_ref "授權人"
    uuid evidence_id FK "來源憑據鍵"
    date accrual_from "起息日"
    date accrual_until "止息首日"
  }
  fx_confirmations["fx_confirmations　匯率確認"] {
    uuid instruction_id PK, FK "指令鍵"
    numeric rate "匯率"
    integer rounding_scale "小數位"
    uuid evidence_id FK "來源憑據鍵"
  }
  payment_instructions["payment_instructions　付款指示"] {
    uuid instruction_id PK "指令鍵"
    text idempotency_key UK "冪等鍵"
    uuid payee_id FK "指定收款人（聯名時為首位）"
    text currency_code "指令幣別"
    numeric requested_amount "指令金額"
  }
  benefit_recipients["benefit_recipients　給付受領明細"]
  instruction_lines["instruction_lines　付款指示明細"] {
    uuid benefit_recipient_id FK "受領明細鍵"
    uuid instruction_id PK, FK "指令鍵，付款前辨認已送出的請求"
    uuid allocation_id PK, FK "權利人分配鍵"
    numeric reserved_amount "理賠幣占用額"
    numeric interest_amount "預占中的利息部分"
    uuid settlement_id FK "付款採用的結算批次"
  }
  payment_events["payment_events　付款狀態異動"] {
    uuid instruction_id PK, FK "管理對象"
    integer event_no PK "事件序號"
    text state_code "轉入狀態"
    timestamptz occurred_at "發生時間"
    text actor_ref "執行者"
    text reason_code "原因"
  }
  payouts["payouts　實際付款"] {
    text payment_ref PK "支付交易鍵"
    uuid instruction_id FK, UK "支付指令"
    uuid payee_id FK "實收人"
    date paid_on "實付日"
    text currency_code "實付幣別"
    numeric paid_amount "實付總額"
  }
  payout_lines["payout_lines　實付明細"] {
    text payment_ref PK, FK "支付鍵"
    uuid allocation_id PK, FK "權利人分配鍵"
    numeric settled_amount "理賠幣沖銷額"
  }
  payout_reversals["payout_reversals　付款沖正"] {
    text payment_ref PK, FK "原支付鍵"
    text reversal_ref UK "退匯交易鍵"
    date reversed_on "沖正入帳日"
    text reason_code "原因"
  }
  interest_returns["interest_returns　溢付利息收回"] {
    text receipt_ref PK "識別退回的利息交易，防重送"
    uuid allocation_id FK "權利人分配鍵"
    date received_on "收回入帳日"
    numeric amount "本筆理賠幣金額，用於逐筆平衡"
  }
  benefit_allocations ||..o{ settlement_authorizations : "權利人分配鍵"
  evidence_records ||..o{ settlement_authorizations : "來源憑據鍵"
  payment_instructions ||--o| fx_confirmations : "指令鍵"
  evidence_records ||..o{ fx_confirmations : "來源憑據鍵"
  parties ||..o{ payment_instructions : "指定收款人（聯名時為首位）"
  benefit_recipients ||..o{ instruction_lines : "本次受領人及版本"
  settlement_items ||..o{ instruction_lines : "結算明細複合鍵"
  payment_instructions ||--o{ instruction_lines : "指令鍵，付款前辨認已送出的請求"
  payment_instructions ||--o{ payment_events : "管理對象"
  payment_instructions ||..o| payouts : "支付指令"
  parties ||..o{ payouts : "實收人"
  payouts ||--o{ payout_lines : "支付鍵"
  benefit_allocations ||--o{ payout_lines : "權利人分配鍵"
  payouts ||--o| payout_reversals : "原支付鍵"
  benefit_allocations ||..o{ interest_returns : "權利人分配鍵"
```



<a id="fig-26s"></a>

### 26s　理賠請款與財務回報

[逐欄說明](#dict-26s) · [候選鍵](#nf-26s) · [業務與驗收](#rights-requests)

```mermaid
erDiagram
  direction TB
  payment_requests["payment_requests　理賠請款單"] {
    uuid instruction_id PK, FK "本地指示鍵"
    text payee_ref "外部受款代碼"
    timestamptz submitted_at "請款提交時點"
  }
  payment_request_sources["payment_request_sources　請款明細來源"] {
    numeric line_amount "請款服務已分攤尾差的付款幣金額，逐行對應預占來源"
    uuid request_line_id PK "跨系統明細鍵"
    uuid instruction_id FK "本地指示鍵"
    uuid allocation_id FK "來源分配鍵"
    text component_code "款項性質"
  }
  payment_result_events["payment_result_events　財務回報識別"] {
    text result_ref PK "全域唯一財務回報鍵"
    uuid instruction_id FK "本地指示鍵"
    integer event_no FK "單內事件序號"
  }
  payment_instructions ||--o| payment_requests : "本地指示鍵"
  instruction_lines ||..o{ payment_request_sources : "本地指示鍵"
  payment_requests ||..o{ payment_request_sources : "本地指示鍵"
  payment_requests ||..o{ payment_result_events : "本地指示鍵"
  payment_events ||..o| payment_result_events : "本地指示鍵"
```

<a id="fig-26a"></a>

### 26a　實付與承保效力

實際付款後才終止的給付，由付款行追到承保效力事件。 [查閱欄位](#dict-26a)

```mermaid
erDiagram
  direction TB
  coverage_effectivity["coverage_effectivity　承保效力異動"]
  evidence_records["evidence_records　來源憑據"]
  payout_lines["payout_lines　實付明細"]
  payout_effects["payout_effects　實付引致承保效力異動"] {
    uuid coverage_id PK, FK "承保項目鍵"
    date effective_on PK, FK "效力異動日期"
    timestamptz recorded_at PK, FK "效力事件登錄時點"
    text payment_ref FK "實付參照"
    uuid allocation_id FK "權利人分配鍵"
    uuid evidence_id FK "來源憑據鍵"
  }
  evidence_records ||..o{ payout_effects : "來源憑據鍵"
  coverage_effectivity ||--o| payout_effects : "承保效力異動複合鍵"
  payout_lines ||..o{ payout_effects : "實付明細複合鍵"
```



<a id="fig-26b"></a>

### 26b　聯名支付工具

BR-52　單一付款指示的全體具名收款人共用同一實付。 [欄位](#dict-26b) · [相依](#nf-26b)

```mermaid
erDiagram
  direction TB
  evidence_records["evidence_records　來源憑據"]
  parties["parties　主體"]
  payment_instructions["payment_instructions　付款指示"]
  joint_instruments["joint_instruments　聯名支付工具"] {
    uuid instruction_id PK,FK "連結唯一付款指示"
    text primary_role_scheme "代碼表識別"
    text primary_role  "首位具名人身分"
    text instrument_ref UK "機構及票據唯一識別"
  }
  instrument_copayees["instrument_copayees　共同收款人"] {
    uuid instruction_id PK,FK "指定同一工具"
    uuid party_id PK,FK "個人或機構"
    text role_scheme "代碼表識別"
    text role_code  "收款身分"
    uuid evidence_id FK "聯名指定依據"
  }
  payment_instructions ||--o| joint_instruments : "連結唯一付款指示"
  joint_instruments ||--o{ instrument_copayees : "指定同一工具"
  parties ||--o{ instrument_copayees : "個人或機構"
  evidence_records ||..o{ instrument_copayees : "聯名指定依據"
```

<a id="fig-26r"></a>

### 26r　銀行逐次退匯

按銀行憑證保存實退日與逐分配本金、利息。整筆沖正與逐次退匯互斥。 [欄位](#dict-26r) · [相依](#nf-26r)

```mermaid
erDiagram
  direction TB
  benefit_allocations["benefit_allocations　給付權利人分配明細"]
  payouts["payouts　實際付款"]
  payment_returns["payment_returns　銀行退匯憑證"] {
    uuid return_id PK "退匯事件鍵供逐筆追查"
    text payment_ref FK "原實付交易鍵"
    text return_ref UK "銀行退匯憑證唯一號避免重送"
    date returned_on  "退回生效日供重算利息"
    numeric returned_amount  "銀行憑證折算至分配幣別的退回總額供逐行核對"
  }
  payment_return_lines["payment_return_lines　退匯分配明細"] {
    uuid return_id PK,FK "本次銀行退匯"
    uuid allocation_id PK,FK "原受款分配"
    numeric principal  "退回本金不含利息"
    numeric interest  "退回利息不含本金"
  }
  payouts ||..o{ payment_returns : "原實付交易鍵"
  payment_returns ||--o{ payment_return_lines : "本次銀行退匯"
  benefit_allocations ||--o{ payment_return_lines : "原受款分配"
```

<a id="fig-27"></a>

### 27　追收與抵銷

核對改判後的追收來源、授權及實收分攤。 [查閱欄位](#dict-27)

```mermaid
erDiagram
  direction TB
  allocation_decisions["allocation_decisions　分配決定"]
  benefit_allocations["benefit_allocations　給付權利人分配明細"]
  claim_review_units["claim_review_units　理賠審理單元"]
  evidence_records["evidence_records　來源憑據"]
  instruction_lines["instruction_lines　付款指示明細"]
  parties["parties　主體"]
  payout_lines["payout_lines　實付明細"]
  settlement_adjustments["settlement_adjustments　給付結算調整"]
  claim_recoveries["claim_recoveries　理賠回收"] {
    uuid recovery_id PK "理賠回收鍵"
    uuid review_unit_id FK "審理單元鍵"
    text recovery_kind "回收類別"
    uuid counterparty_id FK "相對人"
    text basis_ref "權源參照"
    numeric expected_amount "應收本金"
  }
  decision_recoveries["decision_recoveries　改判追收"] {
    uuid recovery_id PK, FK "應收鍵"
    uuid allocation_decision_id FK "分配決定鍵"
  }
  recovery_sources["recovery_sources　追收來源"] {
    uuid recovery_id PK, FK "應收鍵"
    text payment_ref PK, FK "支付鍵"
    uuid allocation_id PK, FK "權利人分配鍵"
    numeric amount "歸屬本金"
  }
  decision_offsets["decision_offsets　改判沖減"] {
    uuid allocation_id PK, FK "權利人分配鍵"
    text adjustment_ref PK, FK "沖減明細鍵"
    uuid allocation_decision_id FK "分配決定鍵"
  }
  collection_authorities["collection_authorities　代領授權"] {
    uuid instruction_id PK, FK "指令鍵"
    uuid allocation_id PK, FK "權利人分配鍵"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  recovery_releases["recovery_releases　追收沖銷"] {
    uuid allocation_decision_id PK, FK "分配決定鍵"
    uuid recovery_id PK, FK "原追收"
    text payment_ref PK, FK "原付款"
    uuid allocation_id PK, FK "權利人分配鍵"
    numeric amount "本次減免債權金額"
  }
  recovery_receipts["recovery_receipts　理賠回收款實收"] {
    text receipt_key PK "入帳明細鍵"
    uuid recovery_id FK "理賠回收鍵"
    date received_on "收回日"
    numeric amount "理賠幣實收額"
  }
  recovery_applications["recovery_applications　回收款分攤"] {
    text receipt_key PK, FK "定位實收款及其追收債權"
    text payment_ref PK, FK "指定原付款，與分配鍵共同定位"
    uuid allocation_id PK, FK "權利人分配鍵"
    numeric amount "本筆理賠幣金額，用於逐筆平衡"
  }
  claim_review_units ||..o{ claim_recoveries : "審理單元鍵"
  parties ||..o{ claim_recoveries : "相對人"
  claim_recoveries ||--o| decision_recoveries : "應收鍵"
  allocation_decisions ||..o{ decision_recoveries : "分配決定鍵"
  claim_recoveries ||--o{ recovery_sources : "應收鍵"
  payout_lines ||--o{ recovery_sources : "實付明細複合鍵"
  allocation_decisions ||..o{ decision_offsets : "分配決定鍵"
  settlement_adjustments ||--o| decision_offsets : "給付結算調整複合鍵"
  evidence_records ||--o{ collection_authorities : "來源憑據鍵"
  instruction_lines ||--o{ collection_authorities : "付款指示明細複合鍵"
  allocation_decisions ||--o{ recovery_releases : "分配決定鍵"
  benefit_allocations ||--o{ recovery_releases : "權利人分配鍵"
  recovery_sources ||--o{ recovery_releases : "追收來源複合鍵"
  claim_recoveries ||..o{ recovery_receipts : "理賠回收鍵"
  recovery_receipts ||--o{ recovery_applications : "定位實收款及其追收債權"
  payout_lines ||--o{ recovery_applications : "實付明細複合鍵"
```



<a id="fig-27a"></a>

### 27a　未付權利移轉

逐行配對原分配的未付沖減及新取得的本金，一次移轉可以分給多人。 [查閱欄位](#dict-27a)

```mermaid
erDiagram
  direction TB
  benefit_allocations["benefit_allocations　給付權利人分配明細"]
  decision_offsets["decision_offsets　改判沖減"]
  entitlement_transfers["entitlement_transfers　未付權利移轉明細"] {
    uuid allocation_id PK, FK "權利人分配鍵"
    text adjustment_ref PK, FK "未付本金沖減行"
    uuid destination_id PK, FK "承接權利的新分配鍵"
    numeric amount "該筆移轉金額，供多對多對帳"
  }
  benefit_allocations ||--o{ entitlement_transfers : "承接權利的新分配鍵"
  decision_offsets ||--o{ entitlement_transfers : "改判沖減複合鍵"
```



<a id="fig-27h"></a>

### 27h　異動影響複查

BR-56　將異動與受影響的舊決定交付既有複查流程。 [欄位](#dict-27h) · [相依](#nf-27h)

```mermaid
erDiagram
  direction TB
  fact_changes["fact_changes　事實異動"]
  review_decisions["review_decisions　審查所涉原決定"]
  change_reviews["change_reviews　異動複查來源"] {
    uuid review_id PK,FK "沿用複查及原決定"
    uuid change_id PK,FK "觸發複查的更正"
  }
  review_decisions ||--o{ change_reviews : "沿用複查及原決定"
  fact_changes ||--o{ change_reviews : "觸發複查的更正"
```

<a id="fig-27r"></a>

### 27r　重算比對

BR-58　原案的每次重算獨立留證。 [欄位](#dict-27r) · [相依](#nf-27r)

```mermaid
erDiagram
  direction TB
  decision_seals["decision_seals　理賠決定封存"]
  evidence_records["evidence_records　來源憑據"]
  replay_attempts["replay_attempts　核賠重算驗證"] {
    uuid attempt_id PK "獨立驗證鍵"
    uuid decision_id FK "原封存決定"
    timestamptz checked_at  "驗證時間"
    text output_hash  "實際結果摘要或無法執行"
    uuid evidence_id FK "簽署驗證報告"
  }
  decision_seals ||..o{ replay_attempts : "原封存決定"
  evidence_records ||..o{ replay_attempts : "簽署驗證報告"
```

<a id="fig-28"></a>

### 28　結案後複查

核對分錄及爭議審查結果，必要時回到原單元重審。 [查閱欄位](#dict-28)

```mermaid
erDiagram
  direction TB
  claim_decisions["claim_decisions　理賠決定"]
  claim_review_units["claim_review_units　理賠審理單元"]
  evidence_records["evidence_records　來源憑據"]
  review_cases["review_cases　審查事項"] {
    uuid review_id PK "作業鍵"
    uuid review_unit_id FK "審理單元鍵"
    text review_kind "作業種類"
    timestamptz opened_at "開始時間"
  }
  review_evidence["review_evidence　審查憑據"] {
    uuid review_id PK, FK "作業鍵"
    uuid evidence_id PK, FK "來源憑據鍵"
  }
  review_decisions["review_decisions　審查所涉原決定"] {
    uuid review_id PK, FK "審查鍵"
    uuid decision_id FK "理賠決定鍵"
  }
  review_outcomes["review_outcomes　審查結論"] {
    uuid review_id PK, FK "作業鍵"
    timestamptz closed_at "終結時間"
    text result_scheme "代碼表識別"
    text result_code "結果"
    uuid replacement_id FK "履行申覆的新核定"
  }
  claim_review_units ||..o{ review_cases : "審理單元鍵"
  review_cases ||--o{ review_evidence : "作業鍵"
  evidence_records ||--o{ review_evidence : "來源憑據鍵"
  review_cases ||--o| review_decisions : "審查鍵"
  claim_decisions ||..o{ review_decisions : "理賠決定鍵"
  review_cases ||--o| review_outcomes : "作業鍵"
  claim_decisions |o..o{ review_outcomes : "履行申覆的新核定"
```



<a id="dictionary"></a>
<a id="fields"></a>

## 3. 欄位字典

<a id="table-index"></a>

### 英文與繁體中文表名對照

[圖表及正規化章節連結](#erd) 依業務流程排列。點選英文表名可查閱欄位定義。

|英文表名|繁體中文名稱|圖及正規化章號|責任|反證|移除風險或待查事項|領域 / 選配模組|推導與保存責任|鍵與多值檢核|直接引用本表的表數|
|---|---|---|---|---|---|---|---|---|---|
|[`parties`](#tbl-parties)|主體|1|E|核身|重號時區分主體與證件|party|可由 `h_parties` 與異動序列重建業務值|單欄鍵／核對粒度|50|
|[`persons`](#tbl-persons)|自然人|1|E|核身|重號時區分主體與證件|party|可由 `h_persons` 與異動序列重建業務值|單欄鍵／核對粒度|3|
|[`party_identifiers`](#tbl-party_identifiers)|主體識別資料|1|E|核身|重號時區分主體與證件|party|可由 `h_party_identifiers` 與異動序列重建業務值|複合鍵／核對粒度|0|
|[`organizations`](#tbl-organizations)|組織|1|E|團險|回查轉調當日的組織及任期|party|向權威來源取得|單欄鍵／核對粒度|3|
|[`organization_units`](#tbl-organization_units)|組織單位|1|E|團險|回查轉調當日的組織及任期|party|向權威來源取得|多候選鍵／核對粒度|5|
|[`unit_names`](#tbl-unit_names)|單位名稱|1|E|團險|回查轉調當日的組織及任期|party|向權威來源取得|複合鍵／核對粒度|0|
|[`organization_unit_relations`](#tbl-organization_unit_relations)|單位關聯|1|E|團險|回查轉調當日的組織及任期|party|向權威來源取得|複合鍵／核對粒度|0|
|[`party_roles`](#tbl-party_roles)|組織角色|1|E|團險|回查轉調當日的組織及任期|party|向權威來源取得|複合鍵／核對配對|0|
|[`party_assignments`](#tbl-party_assignments)|任職及成員歸屬|1|E|團險|回查轉調當日的組織及任期|party|向權威來源取得|多候選鍵／核對配對|1|
|[`evidence_sources`](#tbl-evidence_sources)|憑據來源|2|S|原件|同一事實可由多份原件證明|evidence|保留共用依據|單欄鍵／核對粒度|1|
|[`evidence_types`](#tbl-evidence_types)|憑據類別|2|S|原件|同一事實可由多份原件證明|evidence|保留共用依據|單欄鍵／核對粒度|1|
|[`evidence_records`](#tbl-evidence_records)|來源憑據|2|S|原件|同一事實可由多份原件證明|evidence|保留共用依據|多候選鍵／核對配對|83|
|[`identity_evidence`](#tbl-identity_evidence)|待查證身分記載|2|K|核身|重號時區分主體與證件|claim|保留業務紀錄|多候選鍵／核對粒度|1|
|[`identity_reviews`](#tbl-identity_reviews)|身分查證結果|2|K|核身|重號時區分主體與證件|claim|保留業務紀錄|複合鍵／核對配對|3|
|[`identity_review_evidence`](#tbl-identity_review_evidence)|身分查證憑據|2|K|核身|重號時區分主體與證件|claim|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`fact_changes`](#tbl-fact_changes)|事實異動|2h|K|[反證](#pc18)|一筆異動只對應一份強型別內容。|claim|保留業務紀錄|單欄鍵／核對粒度|40|
|[`fact_transactions`](#tbl-fact_transactions)|事實寫入交易|2p|K|BR-79|每個事實異動的原始寫入交易|claim|保留當次依據|依候選鍵|0|
|[`change_sources`](#tbl-change_sources)|異動依據|2h|K|[反證](#pc18)|每份異動可引用多份不可變憑據。|claim|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`h_parties`](#tbl-h_parties)|主體歷程|2a1|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對粒度|0|
|[`h_persons`](#tbl-h_persons)|自然人歷程|2a1|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_party_identifiers`](#tbl-h_party_identifiers)|主體識別資料歷程|2a1|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`contact_points`](#tbl-contact_points)|聯絡點|2c|K|[反證](#pc18)|同一通道及不可變端點代碼只登錄一次。|party|保留業務紀錄|多候選鍵／核對粒度|3|
|[`party_contacts`](#tbl-party_contacts)|主體聯絡用途|2c|K|[反證](#pc18)|主體每個端點及用途各自授權或撤銷。|party|保留業務紀錄|複合鍵／核對配對|0|
|[`party_preferences`](#tbl-party_preferences)|主體偏好|2c|K|[反證](#pc18)|每種用途與偏好逐版留存，空值撤回。|party|保留業務紀錄|複合鍵／核對配對|0|
|[`policies`](#tbl-policies)|保單|3|E|02|區分契約與被保對象|policy|向權威來源取得|多候選鍵／核對粒度|6|
|[`policy_roles`](#tbl-policy_roles)|保險契約關係人|3|E|02|區分契約與被保對象|policy|向權威來源取得|複合鍵／核對配對|0|
|[`risk_objects`](#tbl-risk_objects)|實體財物|3|E|標的|人、物、責任及利益分開識別|policy|可由 `h_risk_objects` 與異動序列重建業務值|多候選鍵／核對粒度|5|
|[`insured_subjects`](#tbl-insured_subjects)|保險標的|3|E|標的|人、物、責任及利益分開識別|policy|向權威來源取得|單欄鍵／核對粒度|9|
|[`subject_parties`](#tbl-subject_parties)|主體標的|3|E|標的|人、物、責任及利益分開識別|policy|保留配對，兩端不能推得|多候選鍵／核對配對|0|
|[`subject_properties`](#tbl-subject_properties)|財物標的|3|E|標的|人、物、責任及利益分開識別|policy|保留配對，兩端不能推得|多候選鍵／核對配對|1|
|[`subject_liabilities`](#tbl-subject_liabilities)|法律責任標的|3|E|標的|人、物、責任及利益分開識別|policy|向權威來源取得|多候選鍵／核對配對|0|
|[`subject_interests`](#tbl-subject_interests)|經濟利益標的|3|E|標的|人、物、責任及利益分開識別|policy|向權威來源取得|多候選鍵／核對配對|0|
|[`subject_groups`](#tbl-subject_groups)|群體標的|3|E|標的|人、物、責任及利益分開識別|policy|向權威來源取得|多候選鍵／核對粒度|0|
|[`policy_relationships`](#tbl-policy_relationships)|契約關係沿革|3r|K|[反證](#pc18)|同一方向關係的每次生效或撤回一列。|policy|保留業務紀錄|複合鍵／核對配對|0|
|[`policy_coverages`](#tbl-policy_coverages)|承保項目|4|E|02|區分契約與被保對象|policy|向權威來源取得|多候選鍵／核對粒度|14|
|[`coverage_subjects`](#tbl-coverage_subjects)|承保對象|4|E|02|區分契約與被保對象|policy|保留配對，兩端不能推得|複合鍵／核對配對|3|
|[`coverage_relations`](#tbl-coverage_relations)|承保項目關聯|4|E|02|區分契約與被保對象|policy|向權威來源取得|複合鍵／核對粒度|0|
|[`coverage_effectivity`](#tbl-coverage_effectivity)|承保效力異動|4|E|03|區分整體與個別終止時刻|policy|向權威來源取得|複合鍵／核對粒度|2|
|[`benefit_types`](#tbl-benefit_types)|給付種類|4|E|01|固定主附約項次及適用條文|product|向權威來源取得|單欄鍵／核對粒度|2|
|[`coverage_benefits`](#tbl-coverage_benefits)|保險給付項目|4|E|01|固定主附約項次及適用條文|policy|向權威來源取得|複合鍵／核對配對|8|
|[`benefit_term_applications`](#tbl-benefit_term_applications)|給付條款適用|4|E|01|固定主附約項次及適用條文|policy|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`benefit_subjects`](#tbl-benefit_subjects)|給付適用對象|4|E|02|區分契約與被保對象|policy|保留配對，兩端不能推得|複合鍵／核對配對|3|
|[`beneficiary_designation_scopes`](#tbl-beneficiary_designation_scopes)|受益人指定範圍|4s|E|BR-70|一個給付項次與承保對象的組合|policy|保留當次依據|按候選鍵檢核|1|
|[`beneficiary_designations`](#tbl-beneficiary_designations)|受益人指定版本|4s|E|BR-70|同一範圍在特定生效日的一次完整登錄|policy|保留當次依據|按候選鍵檢核|3|
|[`beneficiary_designation_members`](#tbl-beneficiary_designation_members)|指定受益人明細|4s|E|BR-70|一版本一順位的一位指定受益人|policy|保留當次依據|按候選鍵檢核|0|
|[`beneficiary_designation_evidence`](#tbl-beneficiary_designation_evidence)|指定受益人憑證|4s|E|BR-70|一指定版本引用的一份證據|policy|保留當次依據|按候選鍵檢核|0|
|[`clauses`](#tbl-clauses)|保險條款|4a|E|01|固定主附約項次及適用條文|product|向權威來源取得|多候選鍵／核對粒度|3|
|[`clause_versions`](#tbl-clause_versions)|保險條款版本|4a|E|01|固定主附約項次及適用條文|product|向權威來源取得|多候選鍵／核對配對|4|
|[`clause_benefits`](#tbl-clause_benefits)|條款給付項目|4a|E|01|固定主附約項次及適用條文|product|保留配對，兩端不能推得|複合鍵／核對配對|1|
|[`coverage_clauses`](#tbl-coverage_clauses)|承保項目適用條款|4a|E|01|固定主附約項次及適用條文|policy|向權威來源取得|多候選鍵／核對配對|1|
|[`coverage_terms`](#tbl-coverage_terms)|承保條件歷程|4a|E|04|按屆滿日取年度及保額|policy|向權威來源取得|單欄鍵／核對配對|7|
|[`coverage_amounts`](#tbl-coverage_amounts)|承保金額|4a|E|04|按屆滿日取年度及保額|policy|向權威來源取得|複合鍵／核對粒度|1|
|[`policy_periods`](#tbl-policy_periods)|保險契約期間|4b|E|04|按屆滿日取年度及保額|policy|向權威來源取得|多候選鍵／核對配對|1|
|[`coverage_periods`](#tbl-coverage_periods)|承保期間|4b|E|04|按屆滿日取年度及保額|policy|向權威來源取得|多候選鍵／核對配對|2|
|[`premium_payment_terms`](#tbl-premium_payment_terms)|保費繳付約定|4b|E|04|按屆滿日取年度及保額|policy|向權威來源取得|多候選鍵／核對配對|1|
|[`contract_value_records`](#tbl-contract_value_records)|契約價值紀錄|4b|E|價值|追溯估值日與採用價值|policy|向權威來源取得|多候選鍵／核對配對|1|
|[`coverage_subject_effectivity`](#tbl-coverage_subject_effectivity)|承保對象效力歷程|4b|E|03|區分整體與個別終止時刻|policy|向權威來源取得|複合鍵／核對配對|0|
|[`benefit_plans`](#tbl-benefit_plans)|給付計畫|4c|E|01|區別計畫標準、選擇及單位|product|向權威來源取得|多候選鍵／核對粒度|1|
|[`benefit_plan_versions`](#tbl-benefit_plan_versions)|給付計畫版本|4c|E|01|區別計畫標準、選擇及單位|product|向權威來源取得|多候選鍵／核對配對|2|
|[`plan_benefit_terms`](#tbl-plan_benefit_terms)|計畫給付條件|4c|E|01|區別計畫標準、選擇及單位|product|向權威來源取得|複合鍵／核對粒度|0|
|[`coverage_plan_selections`](#tbl-coverage_plan_selections)|承保計畫選擇歷程|4c|E|01|區別計畫標準、選擇及單位|policy|向權威來源取得|單欄鍵／核對配對|0|
|[`group_coverage_units`](#tbl-group_coverage_units)|團險承保單位|5|E|團險|兼任、眷屬加保或排除|policy|向權威來源取得|複合鍵／核對配對|0|
|[`group_enrollments`](#tbl-group_enrollments)|團險加退保|5|E|團險|兼任、眷屬加保或排除|policy|向權威來源取得|多候選鍵／核對配對|2|
|[`enrollment_evidence`](#tbl-enrollment_evidence)|加退保憑據|5|E|團險|兼任、眷屬加保或排除|policy|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`plan_benefits`](#tbl-plan_benefits)|團險方案給付|5|E|01|區別計畫標準、選擇及單位|policy|向權威來源取得|複合鍵／核對粒度|0|
|[`h_risk_objects`](#tbl-h_risk_objects)|實體財物歷程|5h1|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對粒度|0|
|[`calculation_rule_versions`](#tbl-calculation_rule_versions)|理算規則版本|6|E|08|條款改版不改舊實支結論|product|向權威來源取得|多候選鍵／核對粒度|4|
|[`benefit_rules`](#tbl-benefit_rules)|保險給付規則|6|E|08|條款改版不改舊實支結論|product|向權威來源取得|單欄鍵／核對配對|6|
|[`award_requirements`](#tbl-award_requirements)|條款給付約束|5p|E|BR-75|每個給付規則版本的給付與採信要求|product|保留當次依據|依候選鍵|0|
|[`rule_modifiers`](#tbl-rule_modifiers)|規則包修改條款|6|E|08|條款改版不改舊實支結論|product|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`benefit_criteria`](#tbl-benefit_criteria)|給付要件|6|E|10|同案各項採用不同判準|product|向權威來源取得|複合鍵／核對粒度|0|
|[`criterion_outcomes`](#tbl-criterion_outcomes)|判準允許結果|6|E|10|同案各項採用不同判準|product|向權威來源取得|複合鍵／核對粒度|0|
|[`benefit_coordination_rules`](#tbl-benefit_coordination_rules)|給付項目協調規則|6|E|改判|輕重度差額與獨立給付分流|product|向權威來源取得|單欄鍵／核對粒度|1|
|[`benefit_dependencies`](#tbl-benefit_dependencies)|給付項目間的扣抵與互斥|6|E|改判|輕重度差額與獨立給付分流|policy|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`benefit_deadline_rules`](#tbl-benefit_deadline_rules)|給付期限規則|6|E|利息|個別齊備日決定給付期限|policy|向權威來源取得|複合鍵／核對粒度|0|
|[`required_reviews`](#tbl-required_reviews)|必要覆核|6|E|覆核|保留要件、例外與授權軌跡|product|向權威來源取得|複合鍵／核對粒度|0|
|[`deductible_accounts`](#tbl-deductible_accounts)|自負額帳戶|6d|K|[反證](#pc18)|每一累計範圍一列，避免同一約定重複扣抵。|adjudication|保留業務紀錄|多候選鍵／核對粒度|2|
|[`deductible_terms`](#tbl-deductible_terms)|共用自負額適用約定|6d|K|[反證](#pc18)|每個帳戶和適用的承保條件一列，允許多保障共用。|adjudication|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`pc_rule_requirements`](#tbl-pc_rule_requirements)|產險事實要求|6p|O|[反證](#pc18)|每版規則的必要事實種類一列，不需要時明列NONE。|product / loss|啟用時保留|複合鍵／核對粒度|0|
|[`rule_fact_inputs`](#tbl-rule_fact_inputs)|規則事實需求|6r|K|[反證](#pc18)|每個規則版本逐類指定是否允許缺件或排除。|product|保留業務紀錄|複合鍵／核對粒度|0|
|[`limit_programs`](#tbl-limit_programs)|限額制度|7|E|09|同年度不同人各有可用額度|product|向權威來源取得|單欄鍵／核對粒度|5|
|[`limit_scopes`](#tbl-limit_scopes)|限額歸屬範圍|7|K|09|同年度不同人各有可用額度|adjudication|保留業務紀錄|單欄鍵／核對配對|3|
|[`limit_accounts`](#tbl-limit_accounts)|限額帳戶|7|K|09|同年度不同人各有可用額度|adjudication|保留業務紀錄|多候選鍵／核對配對|3|
|[`coverage_limits`](#tbl-coverage_limits)|給付適用限額|7|E|09|同年度不同人各有可用額度|policy|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`claim_submissions`](#tbl-claim_submissions)|理賠申請|8|K|受理|一次申請多項、拆案及併案|claim|可由 `h_claim_submissions` 與異動序列重建業務值|單欄鍵／核對粒度|2|
|[`submission_items`](#tbl-submission_items)|理賠請求項目|8|K|受理|一次申請多項、拆案及併案|claim|可由 `h_submission_items` 與異動序列重建業務值|單欄鍵／核對粒度|16|
|[`item_parties`](#tbl-item_parties)|請求項目關係人|8|K|受理|一次申請多項、拆案及併案|claim|可由 `h_item_parties` 與異動序列重建業務值|複合鍵／核對配對|0|
|[`item_evidence`](#tbl-item_evidence)|請求項目憑據|8|K|受理|一次申請多項、拆案及併案|claim|可由 `h_item_evidence` 與異動序列重建業務值|複合鍵／核對配對|0|
|[`policy_claims`](#tbl-policy_claims)|理賠案件|8|K|受理|一次申請多項、拆案及併案|claim|保留業務紀錄|單欄鍵／核對粒度|15|
|[`claim_item_assignments`](#tbl-claim_item_assignments)|請求項目分案|8|K|受理|一次申請多項、拆案及併案|claim|保留業務紀錄|複合鍵／核對配對|0|
|[`claim_links`](#tbl-claim_links)|案件關聯|8|K|受理|一次申請多項、拆案及併案|claim|保留業務紀錄|複合鍵／核對粒度|0|
|[`claim_identities`](#tbl-claim_identities)|案件採用身分查證|8|K|核身|重號時區分主體與證件|claim|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`claim_targets`](#tbl-claim_targets)|案件比對對象|8|K|標的|人、物、責任及利益分開識別|claim|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`claim_events`](#tbl-claim_events)|案件狀態異動|8|K|結案|分清案件與單項重開|claim|保留事件順序與當時內容|複合鍵／核對粒度|0|
|[`claim_numbers`](#tbl-claim_numbers)|公司案號|8n|K|[反證](#pc18)|一案在同一發號範圍最多一個正式案號，內部鍵另存。|claim|保留業務紀錄|多候選鍵／核對粒度|0|
|[`claim_children`](#tbl-claim_children)|案件父子關係|8n|K|[反證](#pc18)|每個子案一個直接父案，不與分拆及轉案事件混用。|claim|保留業務紀錄|多候選鍵／核對粒度|0|
|[`incidents`](#tbl-incidents)|申報事故|9|K|事故|多因、多角色、同案多事故|claim|可由 `h_incidents` 與異動序列重建業務值|單欄鍵／核對粒度|13|
|[`incident_parties`](#tbl-incident_parties)|事故關係人|9|K|事故|多因、多角色、同案多事故|claim|可由 `h_incident_parties` 與異動序列重建業務值|多候選鍵／核對配對|14|
|[`incident_roles`](#tbl-incident_roles)|事故角色|9|K|事故|多因、多角色、同案多事故|claim|可由 `h_incident_roles` 與異動序列重建業務值|複合鍵／核對粒度|0|
|[`incident_categories`](#tbl-incident_categories)|事故類別|9|K|事故|多因、多角色、同案多事故|claim|可由 `h_incident_categories` 與異動序列重建業務值|複合鍵／核對粒度|0|
|[`item_incidents`](#tbl-item_incidents)|請求項目與事故|9|K|事故|多因、多角色、同案多事故|claim|可由 `h_item_incidents` 與異動序列重建業務值|複合鍵／核對配對|0|
|[`incident_links`](#tbl-incident_links)|事故關聯|9|K|事故|確認跨事故關聯是否已有可替代的歷史鍵|claim|可由 `h_incident_links` 與異動序列重建業務值|複合鍵／核對粒度|0|
|[`incident_revisions`](#tbl-incident_revisions)|事故版本|9|K|事故|改判後可還原原事故事實|claim|保留業務紀錄|多候選鍵／核對粒度|5|
|[`revision_causes`](#tbl-revision_causes)|事故版本原因|9|K|事故|改判後可還原原事故事實|claim|保留業務紀錄|複合鍵／核對粒度|1|
|[`revision_evidence`](#tbl-revision_evidence)|事故版本憑據|9|K|事故|改判後可還原原事故事實|claim|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`pc_facts`](#tbl-pc_facts)|產險事實紀錄|9p|O|[反證](#pc18)|每次採集或更正一列，供多份憑據與理算共同引用。|evidence / loss|啟用時保留|單欄鍵／核對粒度|6|
|[`pc_fact_evidence`](#tbl-pc_fact_evidence)|產險事實憑據|9p|O|[反證](#pc18)|每份支持事實的來源一列。|evidence / loss|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`object_positions`](#tbl-object_positions)|標的所在位置沿革|9p|O|[反證](#pc18)|每次位置變動或補正一列。|property / loss|啟用時保留|單欄鍵／核對配對|0|
|[`object_components`](#tbl-object_components)|標的組成沿革|9p|O|[反證](#pc18)|每次變更直接上層物件一列。|property / loss|啟用時保留|單欄鍵／核對配對|0|
|[`catastrophes`](#tbl-catastrophes)|巨災|9p|O|[反證](#pc18)|每個跨案件災害一列，與條款歸併分開。|property / loss|啟用時保留|單欄鍵／核對粒度|2|
|[`catastrophe_codes`](#tbl-catastrophe_codes)|巨災外部識別|9p|O|[反證](#pc18)|各來源對巨災的識別各一列。|property / loss|啟用時保留|複合鍵／核對粒度|0|
|[`catastrophe_links`](#tbl-catastrophe_links)|巨災事故歸屬|9p|O|[反證](#pc18)|同一巨災與事故每次歸入或撤銷一列。|property / loss|啟用時保留|單欄鍵／核對配對|0|
|[`geographic_locations`](#tbl-geographic_locations)|地理位置版本|9g|O|[反證](#pc18)|外部資料依不可變版本鍵定位，允許無門牌區域。|property / loss|啟用時保留|單欄鍵／核對粒度|4|
|[`location_addresses`](#tbl-location_addresses)|地點地址|9g|O|[反證](#pc18)|同一地點可指定多個郵遞地址版本。|property / loss|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`place_assessments`](#tbl-place_assessments)|場所風險評估|9g|O|[反證](#pc18)|同一地點的不同風險及評估分列。|property / loss|啟用時保留|單欄鍵／核對配對|1|
|[`run_place_assessments`](#tbl-run_place_assessments)|理算採信場所評估|9g|O|[反證](#pc18)|依採信位置事實指定該地點的評估版本。|adjudication / loss|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`benefit_occurrences`](#tbl-benefit_occurrences)|給付審理事由|10|K|審理|反查漏審、主張人及期次|claim|保留業務紀錄|複合鍵／核對配對|2|
|[`claim_review_units`](#tbl-claim_review_units)|理賠審理單元|10|K|審理|反查漏審、主張人及期次|claim|可由 `h_claim_review_units` 與異動序列重建業務值|多候選鍵／核對粒度|28|
|[`item_review_units`](#tbl-item_review_units)|請求與審理單元|10|K|受理|一次申請多項、拆案及併案|claim|可由 `h_item_review_units` 與異動序列重建業務值|複合鍵／核對配對|0|
|[`review_unit_claimants`](#tbl-review_unit_claimants)|理賠請求人|10|K|審理|反查漏審、主張人及期次|claim|可由 `h_review_unit_claimants` 與異動序列重建業務值|單欄鍵／核對配對|0|
|[`review_unit_incidents`](#tbl-review_unit_incidents)|審理單元與事故|10|K|事故|多因、多角色、同案多事故|claim|可由 `h_review_unit_incidents` 與異動序列重建業務值|複合鍵／核對配對|0|
|[`affected_parties`](#tbl-affected_parties)|第三人傷者|10|O|標的|核實第三人及事故日成員資格|liability / loss|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`benefit_due_events`](#tbl-benefit_due_events)|到期給付基準|10|K|審理|反查漏審、主張人及期次|claim|可由 `h_benefit_due_events` 與異動序列重建業務值|單欄鍵／核對配對|0|
|[`claim_unit_assignments`](#tbl-claim_unit_assignments)|案件承辦單位|10|K|派案|還原各職務承辦單位|claim|保留業務紀錄|複合鍵／核對配對|0|
|[`review_unit_events`](#tbl-review_unit_events)|審理單元狀態異動|10|K|結案|分清案件與單項重開|claim|保留事件順序與當時內容|複合鍵／核對粒度|0|
|[`review_unit_scopes`](#tbl-review_unit_scopes)|審理單元限額歸屬|10|K|09|同年度不同人各有可用額度|claim|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`limit_memberships`](#tbl-limit_memberships)|共享限額成員資格|10m|K|BR-78|範圍及成員在生效日的一次登錄|adjudication|保留當次依據|依候選鍵|1|
|[`hold_assignments`](#tbl-hold_assignments)|保留款指派|10m|O|BR-78|一筆事前保留指定的審理單元|adjudication / extensions|保留當次依據|依候選鍵|0|
|[`claims_made_terms`](#tbl-claims_made_terms)|索賠提出制條件|10p|O|[反證](#pc18)|每一適用承保條件的一項時間界線一列。|liability / loss|啟用時保留|複合鍵／核對粒度|0|
|[`legal_matters`](#tbl-legal_matters)|求償與法律程序|10p|O|[反證](#pc18)|每個求償、協商、仲裁或訴訟程序一列，可跨案。|liability / loss|啟用時保留|多候選鍵／核對粒度|2|
|[`matter_claims`](#tbl-matter_claims)|程序關聯理賠案件|10p|O|[反證](#pc18)|每個程序對應的案件一列。|liability / loss|保留配對，兩端不能推得|複合鍵／核對配對|1|
|[`liability_demands`](#tbl-liability_demands)|個別求償|10p|O|[反證](#pc18)|一案內每個獨立求償一列，跨程序維持同一識別。|liability / loss|啟用時保留|多候選鍵／核對配對|2|
|[`unit_demands`](#tbl-unit_demands)|審理單元採審求償|10p|O|[反證](#pc18)|每個審理單元與准予採審的求償一列，同人多請求仍分開。|liability / loss|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`matter_roles`](#tbl-matter_roles)|程序當事人任期|10p|O|[反證](#pc18)|每個案件在特定程序內的主體及角色任期各一列。|liability / loss|啟用時保留|多候選鍵／核對配對|1|
|[`legal_mandates`](#tbl-legal_mandates)|法律代理權|10p|O|[反證](#pc18)|每個授權範圍及被授權人一列，可按行為分別授權。|liability / loss|啟用時保留|多候選鍵／核對配對|2|
|[`mandate_revocations`](#tbl-mandate_revocations)|代理權撤回|10p|O|[反證](#pc18)|每個已撤回的授權一列，重新授權另發識別。|liability / loss|啟用時保留|單欄鍵／核對配對|0|
|[`legal_acts`](#tbl-legal_acts)|求償與法律行為|10p|O|[反證](#pc18)|每次提出、通知、要約、回應或裁判一列。|liability / loss|啟用時保留|單欄鍵／核對配對|3|
|[`act_mandates`](#tbl-act_mandates)|行為採用代理權|10p|O|[反證](#pc18)|僅由代理人作成時一列，沿授權取實際行為人。|liability / loss|保留配對，兩端不能推得|單欄鍵／核對配對|0|
|[`coverage_assessments`](#tbl-coverage_assessments)|承保比對結果|11|K|受理|一次申請多項、拆案及併案|claim|保留業務紀錄|複合鍵／核對配對|0|
|[`member_eligibility`](#tbl-member_eligibility)|成員承保資格|11|O|標的|核實第三人及事故日成員資格|claim / extensions|可由 `h_member_eligibility` 與異動序列重建業務值|單欄鍵／核對配對|1|
|[`member_eligibility_evidence`](#tbl-member_eligibility_evidence)|成員資格憑據|11|O|標的|核實第三人及事故日成員資格|claim / extensions|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`document_requirements`](#tbl-document_requirements)|理賠應備文件|12|K|利息|個別齊備日決定給付期限|claim|保留業務紀錄|多候選鍵／核對配對|1|
|[`requirement_assessments`](#tbl-requirement_assessments)|文件需求審查|12|K|利息|個別齊備日決定給付期限|claim|保留業務紀錄|多候選鍵／核對粒度|1|
|[`requirement_evidence`](#tbl-requirement_evidence)|文件審查憑據|12|K|利息|個別齊備日決定給付期限|claim|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`completeness_assessments`](#tbl-completeness_assessments)|文件齊備認定|12|K|利息|個別齊備日決定給付期限|claim|保留業務紀錄|單欄鍵，另查條件唯一性／核對配對|1|
|[`claim_deadlines`](#tbl-claim_deadlines)|理賠期限|12|K|利息|個別齊備日決定給付期限|claim|保留業務紀錄|多候選鍵／核對粒度|2|
|[`deadline_evidence`](#tbl-deadline_evidence)|期限認定憑據|12|K|利息|個別齊備日決定給付期限|claim|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`change_scopes`](#tbl-change_scopes)|異動影響單元|12s|K|[反證](#pc18)|按每次異動列出可能漏採的審理單元。|claim|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`h_claim_submissions`](#tbl-h_claim_submissions)|理賠申請歷程|12h1|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對粒度|0|
|[`h_submission_items`](#tbl-h_submission_items)|理賠請求項目歷程|12h1|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_item_parties`](#tbl-h_item_parties)|請求項目關係人歷程|12h1|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_incidents`](#tbl-h_incidents)|申報事故歷程|12h1|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對粒度|0|
|[`h_incident_parties`](#tbl-h_incident_parties)|事故關係人歷程|12h1|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_incident_roles`](#tbl-h_incident_roles)|事故角色歷程|12h2|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_incident_categories`](#tbl-h_incident_categories)|事故類別歷程|12h2|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_item_incidents`](#tbl-h_item_incidents)|請求項目與事故歷程|12h2|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_incident_links`](#tbl-h_incident_links)|事故關聯歷程|12h2|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_claim_review_units`](#tbl-h_claim_review_units)|理賠審理單元歷程|12h2|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_item_review_units`](#tbl-h_item_review_units)|請求與審理單元歷程|12h3|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_benefit_due_events`](#tbl-h_benefit_due_events)|到期給付基準歷程|12h3|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_member_eligibility`](#tbl-h_member_eligibility)|成員承保資格歷程|12h3|O|[反證](#pc18)|版本追溯|claim / extensions|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_review_unit_claimants`](#tbl-h_review_unit_claimants)|理賠請求人歷程|12h3|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_review_unit_incidents`](#tbl-h_review_unit_incidents)|審理單元與事故歷程|12h3|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_losses`](#tbl-h_losses)|損失歷程|12h4|O|[反證](#pc18)|版本追溯|claim / loss|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_item_losses`](#tbl-h_item_losses)|請求項目與損失歷程|12h4|O|[反證](#pc18)|版本追溯|claim / loss|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_item_evidence`](#tbl-h_item_evidence)|請求項目憑據歷程|12h4|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_review_unit_losses`](#tbl-h_review_unit_losses)|審理單元與損失歷程|12h4|O|[反證](#pc18)|版本追溯|claim / loss|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`reserve_categories`](#tbl-reserve_categories)|準備金類別|13|O|準備|逐筆估列、調整及沖回|claim / reserves|啟用時保留|單欄鍵／核對粒度|1|
|[`claim_reserve_lines`](#tbl-claim_reserve_lines)|個案賠款準備金明細|13|O|準備|逐筆估列、調整及沖回|claim / reserves|啟用時保留|多候選鍵／核對配對|2|
|[`reserve_movements`](#tbl-reserve_movements)|準備金異動|13|O|準備|逐筆估列、調整及沖回|claim / reserves|啟用時保留|單欄鍵／核對粒度|1|
|[`reserve_reversals`](#tbl-reserve_reversals)|準備金沖正|13|O|準備|逐筆估列、調整及沖回|claim / reserves|啟用時保留|多候選鍵／核對粒度|0|
|[`reserve_denominations`](#tbl-reserve_denominations)|準備金計價|13b|O|[反證](#pc18)|每一準備金明細固定一種計價幣。|claim / reserves|啟用時保留|單欄鍵／核對粒度|1|
|[`reserve_batches`](#tbl-reserve_batches)|準備金送核批次|13b|O|[反證](#pc18)|每次送核一列，外部控制筆數防止漏行或追加。|claim / reserves|啟用時保留|單欄鍵／核對配對|2|
|[`reserve_proposals`](#tbl-reserve_proposals)|準備金提案行|13b|O|[反證](#pc18)|每個預定過帳鍵對應一筆原幣異動。|claim / reserves|啟用時保留|單欄鍵／核對配對|1|
|[`reserve_conversions`](#tbl-reserve_conversions)|準備金換算步驟|13b|O|[反證](#pc18)|每筆提案每一異幣轉換一步。起訖幣由步驟及提案決定。|claim / reserves|啟用時保留|複合鍵／核對配對|0|
|[`reserve_authorities`](#tbl-reserve_authorities)|準備金審批授權|13b|O|[反證](#pc18)|每份單案授權版本一列，依案件幣控制整批絕對額。|claim / reserves|啟用時保留|單欄鍵／核對配對|1|
|[`reserve_rulings`](#tbl-reserve_rulings)|準備金批次決議|13b|O|[反證](#pc18)|每批一次決議，改送另開批次。|claim / reserves|啟用時保留|單欄鍵／核對配對|1|
|[`reserve_receipts`](#tbl-reserve_receipts)|準備金批次回執|13b|O|[反證](#pc18)|每批最多一份成功過帳確認。|claim / reserves|啟用時保留|多候選鍵／核對粒度|0|
|[`death_findings`](#tbl-death_findings)|身故查證|14|K|查核|區別死亡、功能及生存查證|claim|保留業務紀錄|複合鍵／核對粒度|2|
|[`death_finding_evidence`](#tbl-death_finding_evidence)|身故查證憑據|14|K|查核|區別死亡、功能及生存查證|claim|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`functional_findings`](#tbl-functional_findings)|失能及長照認定|14|K|查核|區別死亡、功能及生存查證|claim|保留業務紀錄|單欄鍵／核對粒度|3|
|[`functional_finding_evidence`](#tbl-functional_finding_evidence)|失能及長照認定憑據|14|K|查核|區別死亡、功能及生存查證|claim|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`survival_checks`](#tbl-survival_checks)|生存查證|14|K|查核|區別死亡、功能及生存查證|claim|保留業務紀錄|單欄鍵／核對粒度|3|
|[`survival_check_evidence`](#tbl-survival_check_evidence)|生存查證憑據|14|K|查核|區別死亡、功能及生存查證|claim|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`medical_encounters`](#tbl-medical_encounters)|就醫紀錄|15|O|05|多段住院依不同時間窗分組|medical / medical|可由 `h_medical_encounters` 與異動序列重建業務值|單欄鍵／核對粒度|8|
|[`ward_segments`](#tbl-ward_segments)|病房區段|15|O|病房|同次住院跨病房時段|medical / medical|可由 `h_ward_segments` 與異動序列重建業務值|複合鍵／核對粒度|0|
|[`item_stays`](#tbl-item_stays)|請求項目與住院|15|O|05|多段住院依不同時間窗分組|medical / medical|可由 `h_item_stays` 與異動序列重建業務值|複合鍵／核對配對|0|
|[`diagnoses`](#tbl-diagnoses)|診斷|15|O|10|診斷更正、撤回及證據版本|medical / medical|啟用時保留|複合鍵／核對粒度|2|
|[`diagnosis_evidence`](#tbl-diagnosis_evidence)|診斷憑據|15|O|10|確認有無尚未歸版的原件|medical / medical|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`diagnosis_versions`](#tbl-diagnosis_versions)|診斷版本|15|O|10|診斷更正、撤回及證據版本|medical / medical|啟用時保留|多候選鍵／核對粒度|2|
|[`diagnosis_sources`](#tbl-diagnosis_sources)|診斷版本來源|15|O|10|診斷更正、撤回及證據版本|medical / medical|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`procedures`](#tbl-procedures)|手術及處置|15|O|07|同場次同部位互斥與漏審|medical / medical|可由 `h_procedures` 與異動序列重建業務值|單欄鍵／核對粒度|3|
|[`assessments`](#tbl-assessments)|臨床評估|15|O|10|量表版本、單項值與採信分開|medical / medical|可由 `h_assessments` 與異動序列重建業務值|單欄鍵／核對粒度|2|
|[`assessment_metrics`](#tbl-assessment_metrics)|量表指標|15|O|10|量表版本、單項值與採信分開|medical / medical|啟用時保留|複合鍵／核對粒度|2|
|[`assessment_results`](#tbl-assessment_results)|量測結果|15|O|10|量表版本、單項值與採信分開|medical / medical|可由 `h_assessment_results` 與異動序列重建業務值|複合鍵／核對配對|1|
|[`incident_windows`](#tbl-incident_windows)|事故時間區間|15a|O|12|保留事故原始時間精度|claim / extensions|啟用時保留|單欄鍵／核對粒度|0|
|[`procedure_sessions`](#tbl-procedure_sessions)|診療場次|15a|O|07|同場次同部位互斥與漏審|medical / medical|啟用時保留|多候選鍵／核對粒度|1|
|[`procedure_encounters`](#tbl-procedure_encounters)|處置場次歸屬|15a|O|07|同場次同部位互斥與漏審|medical / medical|保留配對，兩端不能推得|單欄鍵／核對配對|0|
|[`procedure_sites`](#tbl-procedure_sites)|處置部位|15a|O|07|同場次同部位互斥與漏審|medical / medical|啟用時保留|複合鍵／核對粒度|0|
|[`encounter_objects`](#tbl-encounter_objects)|就醫版本受診標的|15r|O|[反證](#pc18)|區分同一飼主在同一事故的不同受診標的。|medical / medical|保留逐筆依據|依候選鍵核對粒度|0|
|[`expense_documents`](#tbl-expense_documents)|費用憑證|16|K|08|按原件逐行分攤與認列|evidence|可由 `h_expense_documents` 與異動序列重建業務值|單欄鍵／核對粒度|2|
|[`expense_lines`](#tbl-expense_lines)|費用明細|16|K|08|按原件逐行分攤與認列|evidence|可由 `h_expense_lines` 與異動序列重建業務值|複合鍵／核對粒度|4|
|[`expense_encounters`](#tbl-expense_encounters)|費用分攤與就醫|16|O|08|按原件逐行分攤與認列|medical / medical|可由 `h_expense_encounters` 與異動序列重建業務值|複合鍵／核對配對|0|
|[`expense_losses`](#tbl-expense_losses)|費用分攤與損失|16|O|08|按原件逐行分攤與認列|property / loss|可由 `h_expense_losses` 與異動序列重建業務值|複合鍵／核對配對|0|
|[`item_expenses`](#tbl-item_expenses)|申請項目與費用明細|16|K|08|按原件逐行分攤與認列|evidence|可由 `h_item_expenses` 與異動序列重建業務值|複合鍵／核對配對|0|
|[`expense_allocations`](#tbl-expense_allocations)|費用分攤|16|K|08|按原件逐行分攤與認列|evidence|通用核心|複合鍵／核對粒度|5|
|[`h_medical_encounters`](#tbl-h_medical_encounters)|就醫紀錄歷程|16h1|O|[反證](#pc18)|版本追溯|claim / medical|保留版本，現況無法回推|單欄鍵／核對配對|1|
|[`h_ward_segments`](#tbl-h_ward_segments)|病房區段歷程|16h1|O|[反證](#pc18)|版本追溯|claim / medical|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_item_stays`](#tbl-h_item_stays)|請求項目與住院歷程|16h1|O|[反證](#pc18)|版本追溯|claim / medical|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_procedures`](#tbl-h_procedures)|手術及處置歷程|16h1|O|[反證](#pc18)|版本追溯|claim / medical|保留版本，現況無法回推|單欄鍵／核對配對|2|
|[`h_assessments`](#tbl-h_assessments)|臨床評估歷程|16h1|O|[反證](#pc18)|版本追溯|claim / medical|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_assessment_results`](#tbl-h_assessment_results)|量測結果歷程|16h2|O|[反證](#pc18)|版本追溯|claim / medical|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_expense_documents`](#tbl-h_expense_documents)|費用憑證歷程|16h2|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_expense_lines`](#tbl-h_expense_lines)|費用明細歷程|16h2|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_expense_encounters`](#tbl-h_expense_encounters)|費用分攤與就醫歷程|16h2|O|[反證](#pc18)|版本追溯|claim / medical|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_expense_losses`](#tbl-h_expense_losses)|費用分攤與損失歷程|16h2|O|[反證](#pc18)|版本追溯|claim / loss|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`h_item_expenses`](#tbl-h_item_expenses)|申請項目與費用明細歷程|16h2|K|[反證](#pc18)|版本追溯|claim|保留版本，現況無法回推|單欄鍵／核對配對|0|
|[`losses`](#tbl-losses)|損失|17|O|13|區分報損、核損及責任比例|property / loss|可由 `h_losses` 與異動序列重建業務值|單欄鍵／核對配對|7|
|[`item_losses`](#tbl-item_losses)|請求項目與損失|17|O|13|區分報損、核損及責任比例|property / loss|可由 `h_item_losses` 與異動序列重建業務值|複合鍵／核對配對|0|
|[`review_unit_losses`](#tbl-review_unit_losses)|審理單元與損失|17|O|13|區分報損、核損及責任比例|property / loss|可由 `h_review_unit_losses` 與異動序列重建業務值|複合鍵／核對配對|0|
|[`loss_assessment_evidence`](#tbl-loss_assessment_evidence)|定損憑據|17|O|13|區分報損、核損及責任比例|property / loss|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`liability_shares`](#tbl-liability_shares)|賠償責任分攤|17|O|13|區分報損、核損及責任比例|liability / loss|啟用時保留|複合鍵／核對配對|0|
|[`assessment_cases`](#tbl-assessment_cases)|給付要件認定標的|18|K|10|同次診斷可有多版契約認定|adjudication|保留業務紀錄|多候選鍵／核對粒度|1|
|[`benefit_eligibility_assessments`](#tbl-benefit_eligibility_assessments)|保險給付要件認定|18|K|10|同次診斷可有多版契約認定|adjudication|保留業務紀錄|單欄鍵／核對粒度|7|
|[`assessment_relations`](#tbl-assessment_relations)|認定前後關係|18|K|10|同次診斷可有多版契約認定|adjudication|保留業務紀錄|複合鍵／核對粒度|0|
|[`assessment_evidence`](#tbl-assessment_evidence)|給付要件認定憑據|18|K|10|同次診斷可有多版契約認定|adjudication|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`assessment_diagnoses`](#tbl-assessment_diagnoses)|採信診斷|18|O|10|診斷更正、撤回及證據版本|adjudication / medical|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`assessment_procedures`](#tbl-assessment_procedures)|採信手術|18|O|07|同場次同部位互斥與漏審|adjudication / medical|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`assessment_observations`](#tbl-assessment_observations)|採信量測|18|O|10|量表版本、單項值與採信分開|adjudication / medical|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`benefit_event_groups`](#tbl-benefit_event_groups)|給付事件認定群組|18a|K|05|多段住院依不同時間窗分組|adjudication|保留業務紀錄|單欄鍵／核對配對|4|
|[`benefit_event_encounters`](#tbl-benefit_event_encounters)|群組就醫明細|18a|O|05|多段住院依不同時間窗分組|adjudication / medical|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`benefit_event_incidents`](#tbl-benefit_event_incidents)|群組事故明細|18a|K|05|多段住院依不同時間窗分組|adjudication|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`benefit_event_procedures`](#tbl-benefit_event_procedures)|群組處置明細|18a|O|07|同場次同部位互斥與漏審|adjudication / medical|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`qualification_intervals`](#tbl-qualification_intervals)|持續資格認定期間|18a|K|10|資格中斷重算與屆滿生存|adjudication|保留業務紀錄|單欄鍵／核對配對|1|
|[`election_scopes`](#tbl-election_scopes)|互斥給付範圍|18b|O|06|撤回選擇後仍可重播前判|adjudication / coordination|啟用時保留|多候選鍵／核對粒度|2|
|[`benefit_election_items`](#tbl-benefit_election_items)|給付選項明細|18b|O|06|撤回選擇後仍可重播前判|adjudication / coordination|啟用時保留|複合鍵／核對配對|0|
|[`benefit_elections`](#tbl-benefit_elections)|給付選擇歷程|18b|O|06|撤回選擇後仍可重播前判|adjudication / coordination|啟用時保留|多候選鍵／核對配對|1|
|[`other_insurance_coverages`](#tbl-other_insurance_coverages)|其他保險承保資料|18c|O|11|要保先後與同順位比例|adjudication / coordination|啟用時保留|單欄鍵／核對配對|2|
|[`other_insurance_payments`](#tbl-other_insurance_payments)|其他保險給付紀錄|18c|O|08|通報撤銷後重算他保扣抵|adjudication / coordination|啟用時保留|多候選鍵／核對配對|4|
|[`other_payment_evidence`](#tbl-other_payment_evidence)|其他給付憑據|18c|O|08|通報撤銷後重算他保扣抵|adjudication / coordination|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`other_payment_expenses`](#tbl-other_payment_expenses)|他保給付費用分攤|18c|O|08|通報撤銷後重算他保扣抵|adjudication / coordination|啟用時保留|複合鍵／核對配對|1|
|[`external_payment_events`](#tbl-external_payment_events)|他保付款事件|18d|O|08|通報撤銷後重算他保扣抵|adjudication / coordination|保留事件順序與當時內容|多候選鍵／核對粒度|1|
|[`claim_calculations`](#tbl-claim_calculations)|理賠理算|19|K|重算|保留原輸入、知識截點及調整|adjudication|保留業務紀錄|單欄鍵／核對配對|35|
|[`run_award_bases`](#tbl-run_award_bases)|核定金額基礎|19v|K|BR-75|一次理算採用的倍率基礎條件|adjudication|保留當次依據|依候選鍵|0|
|[`run_memberships`](#tbl-run_memberships)|理算採用成員資格|19v|K|BR-78|一批次一計畫一個採計日的成員版本|adjudication|保留當次依據|依候選鍵|0|
|[`run_visibility`](#tbl-run_visibility)|理算交易快照|19v|K|BR-79|理算建立時的資料庫交易可見範圍|adjudication|保留當次依據|依候選鍵|0|
|[`run_basis_dates`](#tbl-run_basis_dates)|理算基準日|19|K|重算|保留原輸入、知識截點及調整|adjudication|保留業務紀錄|複合鍵／核對配對|0|
|[`run_coverage_terms`](#tbl-run_coverage_terms)|理算採用承保條件|19|K|04|按屆滿日取年度及保額|adjudication|保留配對，兩端不能推得|複合鍵／核對配對|1|
|[`run_clauses`](#tbl-run_clauses)|理算採用條款|19|K|01|固定主附約項次及適用條文|adjudication|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`run_terms`](#tbl-run_terms)|修改條款判斷|19|K|01|固定主附約項次及適用條文|adjudication|保留業務紀錄|複合鍵／核對配對|0|
|[`run_group_basis`](#tbl-run_group_basis)|團險理算依據|19|K|團險|一次理算只能採認或排除|adjudication|保留業務紀錄|單欄鍵／核對配對|0|
|[`run_identities`](#tbl-run_identities)|理算採用身分查證|19|K|核身|重號時區分主體與證件|adjudication|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`run_incidents`](#tbl-run_incidents)|理算採用事故|19|K|事故|改判後可還原原事故事實|adjudication|保留配對，兩端不能推得|複合鍵／核對配對|1|
|[`run_evidence`](#tbl-run_evidence)|理算憑據|19|K|重算|保留原輸入、知識截點及調整|adjudication|保留配對，兩端不能推得|複合鍵／核對配對|3|
|[`run_assessments`](#tbl-run_assessments)|理算採信認定|19|K|10|同次診斷可有多版契約認定|adjudication|保留業務紀錄|複合鍵／核對配對|0|
|[`run_coverage_clocks`](#tbl-run_coverage_clocks)|理算保障時點|19a|O|03|區分整體與個別終止時刻|adjudication / extensions|啟用時保留|單欄鍵／核對配對|0|
|[`run_periods`](#tbl-run_periods)|理算契約期間|19a|K|04|按屆滿日取年度及保額|adjudication|保留配對，兩端不能推得|單欄鍵／核對配對|0|
|[`run_contract_values`](#tbl-run_contract_values)|理算契約價值|19a|K|價值|追溯估值日與採用價值|adjudication|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`run_event_groups`](#tbl-run_event_groups)|理算事件分組|19a|K|05|多段住院依不同時間窗分組|adjudication|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`run_qualifications`](#tbl-run_qualifications)|理算持續資格|19a|K|10|資格中斷重算與屆滿生存|adjudication|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`run_elections`](#tbl-run_elections)|理算給付選擇|19a|O|06|撤回選擇後仍可重播前判|adjudication / coordination|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`run_pc_facts`](#tbl-run_pc_facts)|理算採用產險事實|19p|O|[反證](#pc18)|每次理算採用的事實各一列。|adjudication / loss|保留配對，兩端不能推得|複合鍵／核對配對|2|
|[`run_act_exclusions`](#tbl-run_act_exclusions)|理算排除法律行為|19p|O|[反證](#pc18)|每次理算逐筆說明未採候選的依據。|adjudication / loss|啟用時保留|複合鍵／核對配對|0|
|[`run_object_dates`](#tbl-run_object_dates)|標的採用事故時點|19p|O|[反證](#pc18)|每個理算採用的標的事實與事故版本一列。|adjudication / loss|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`run_fact_changes`](#tbl-run_fact_changes)|理算事實版本|19h|K|[反證](#pc18)|依每次理算與業務基準日固定採用版本。|adjudication|保留業務紀錄|複合鍵／核對配對|0|
|[`run_fact_checks`](#tbl-run_fact_checks)|理算事實核對|19r|K|[反證](#pc18)|每次理算逐類記載外部清單預期採用集合摘要及查核結果。|adjudication|保留業務紀錄|複合鍵／核對粒度|0|
|[`run_archives`](#tbl-run_archives)|理算重現封存|19r|K|[反證](#pc18)|每次理算一份執行清單。原件各自按內容雜湊尋址。|adjudication|保留業務紀錄|單欄鍵／核對粒度|0|
|[`calculation_inputs`](#tbl-calculation_inputs)|理算輸入|20|K|重算|保留原輸入、知識截點及調整|adjudication|保留業務紀錄|複合鍵／核對粒度|2|
|[`input_evidence`](#tbl-input_evidence)|理算輸入憑據|20|K|重算|保留原輸入、知識截點及調整|adjudication|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`calculation_items`](#tbl-calculation_items)|理算明細|20|K|重算|保留原輸入、知識截點及調整|adjudication|保留業務紀錄|複合鍵／核對粒度|3|
|[`calculation_prior_awards`](#tbl-calculation_prior_awards)|理算引用的其他項目核定|20|K|改判|輕重度差額與獨立給付分流|adjudication|保留配對，兩端不能推得|複合鍵，另查條件唯一性／核對配對|0|
|[`calculation_adjustments`](#tbl-calculation_adjustments)|理算調整|20|K|重算|保留原輸入、知識截點及調整|adjudication|保留業務紀錄|複合鍵／核對粒度|0|
|[`run_expenses`](#tbl-run_expenses)|理算認列費用|20|K|08|按原件逐行分攤與認列|adjudication|通用核心|複合鍵／核對配對|1|
|[`benefit_eligibility_periods`](#tbl-benefit_eligibility_periods)|持續給付資格期間|20|K|10|資格中斷重算與屆滿生存|adjudication|保留業務紀錄|複合鍵／核對粒度|0|
|[`run_limits`](#tbl-run_limits)|理算限額用量|20|K|09|保留轉正式時不得重扣|adjudication|保留業務紀錄|複合鍵／核對配對|0|
|[`limit_bases`](#tbl-limit_bases)|限額分攤依據|20|K|09|保留轉正式時不得重扣|adjudication|保留業務紀錄|複合鍵／核對配對|0|
|[`run_other_payments`](#tbl-run_other_payments)|理算採用他保給付|20a|O|08|通報撤銷後重算他保扣抵|adjudication / coordination|啟用時保留|複合鍵／核對配對|1|
|[`coordination_shares`](#tbl-coordination_shares)|跨契約責任分攤|20a|O|11|要保先後與同順位比例|adjudication / coordination|啟用時保留|複合鍵／核對配對|0|
|[`calculation_steps`](#tbl-calculation_steps)|理算運算步驟|20a|K|13|先後次序會改變給付金額|adjudication|保留業務紀錄|複合鍵／核對配對|2|
|[`step_operands`](#tbl-step_operands)|理算運算元|20a|K|13|同一位置可能需原值或前步結果|adjudication|保留業務紀錄|複合鍵／核對配對|0|
|[`calculation_segments`](#tbl-calculation_segments)|理算期間明細|20b|K|跨年|同次理算分段取不同條件|adjudication|保留業務紀錄|複合鍵／核對配對|0|
|[`run_corrections`](#tbl-run_corrections)|理算採用更正|20b|K|年齡|同份更正對不同險種影響不同|adjudication|保留業務紀錄|複合鍵／核對配對|0|
|[`run_deductibles`](#tbl-run_deductibles)|自負額理算行|20d|K|[反證](#pc18)|每筆共用自負額扣減明細對應一個帳戶。|adjudication|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`review_candidates`](#tbl-review_candidates)|候選手術|21|O|07|同場次同部位互斥與漏審|adjudication / medical|保留配對，兩端不能推得|複合鍵／核對配對|1|
|[`candidate_results`](#tbl-candidate_results)|候選手術處理結果|21|O|07|同場次同部位互斥與漏審|adjudication / medical|啟用時保留|複合鍵／核對配對|0|
|[`run_reviews`](#tbl-run_reviews)|理算覆核|21|K|覆核|保留要件、例外與授權軌跡|adjudication|保留業務紀錄|複合鍵／核對粒度|0|
|[`rule_conclusions`](#tbl-rule_conclusions)|規則建議結果|21|K|覆核|保留要件、例外與授權軌跡|adjudication|保留業務紀錄|單欄鍵／核對配對|1|
|[`decision_exceptions`](#tbl-decision_exceptions)|例外核准|21|K|覆核|保留要件、例外與授權軌跡|adjudication|保留業務紀錄|單欄鍵／核對配對|0|
|[`notice_routes`](#tbl-notice_routes)|決定通知途徑|21n|K|[反證](#pc18)|每份通知的每一端點及寄送時間一列。|adjudication|保留業務紀錄|複合鍵／核對配對|0|
|[`claim_decisions`](#tbl-claim_decisions)|理賠決定|22|K|核賠|已核賠、尚未分配仍可追查|adjudication|保留業務紀錄|多候選鍵／核對粒度|17|
|[`decision_evidence`](#tbl-decision_evidence)|理賠決定憑據|22|K|核賠|已核賠、尚未分配仍可追查|adjudication|保留業務紀錄|複合鍵／核對配對|0|
|[`decision_deaths`](#tbl-decision_deaths)|核賠採用身故查證|22|K|查核|記錄核賠及各期採用的查核|adjudication|保留配對，兩端不能推得|單欄鍵／核對配對|0|
|[`decision_causes`](#tbl-decision_causes)|核賠採用事故原因|22|K|事故|改判後可還原原事故事實|adjudication|保留業務紀錄|複合鍵／核對配對|0|
|[`decision_findings`](#tbl-decision_findings)|核賠採用失能與長照認定|22|K|查核|記錄核賠及各期採用的查核|adjudication|保留業務紀錄|複合鍵／核對配對|0|
|[`decision_survival`](#tbl-decision_survival)|核賠採用生存查證|22|K|查核|記錄核賠及各期採用的查核|adjudication|保留配對，兩端不能推得|單欄鍵／核對配對|0|
|[`decision_losses`](#tbl-decision_losses)|核定損失|22|O|13|區分報損、核損及責任比例|property / loss|啟用時保留|複合鍵／核對配對|2|
|[`decision_seals`](#tbl-decision_seals)|理賠決定封存|22|K|核賠|已核賠、尚未分配仍可追查|adjudication|保留封存行為|單欄鍵／核對粒度|2|
|[`decision_notices`](#tbl-decision_notices)|理賠決定通知|22|K|核賠|已核賠、尚未分配仍可追查|adjudication|保留配對，兩端不能推得|複合鍵／核對配對|1|
|[`limit_movements`](#tbl-limit_movements)|限額異動|22|K|09|保留轉正式時不得重扣|adjudication|保留業務紀錄|複合鍵／核對配對|0|
|[`limit_holds`](#tbl-limit_holds)|額度預占與保留|22a|O|09|保留轉正式時不得重扣|adjudication / extensions|啟用時保留|多候選鍵／核對配對|2|
|[`limit_hold_events`](#tbl-limit_hold_events)|額度保留異動|22a|O|09|保留轉正式時不得重扣|adjudication / extensions|保留事件順序與當時內容|複合鍵／核對配對|0|
|[`coverage_amount_movements`](#tbl-coverage_amount_movements)|承保金額異動|22a|K|14|逐次耗用與復額|adjudication|保留業務紀錄|單欄鍵／核對配對|0|
|[`decision_effects`](#tbl-decision_effects)|給付引致承保效力異動|22a|O|10|區分核定生效與實付生效|adjudication / extensions|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`allocation_decisions`](#tbl-allocation_decisions)|分配決定|22b|K|失權|原核賠不動，重分保留前版|entitlement|保留業務紀錄|單欄鍵／核對粒度|10|
|[`allocation_evidence`](#tbl-allocation_evidence)|分配決定憑據|22b|K|失權|原核賠不動，重分保留前版|entitlement|保留配對，兩端不能推得|複合鍵／核對配對|1|
|[`allocation_seals`](#tbl-allocation_seals)|分配封存|22b|K|失權|原核賠不動，重分保留前版|entitlement|保留封存行為|單欄鍵／核對粒度|0|
|[`beneficiary_findings`](#tbl-beneficiary_findings)|給付權利人認定|23|K|失權|原核賠不動，重分保留前版|entitlement|保留業務紀錄|複合鍵／核對配對|3|
|[`beneficiary_finding_evidence`](#tbl-beneficiary_finding_evidence)|給付權利認定憑據|23|K|失權|原核賠不動，重分保留前版|entitlement|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`allocation_terms`](#tbl-allocation_terms)|核定分配依據|23s|K|BR-71|一筆正額分配採用的指定版本及進位條件|entitlement|保留當次依據|按候選鍵檢核|2|
|[`beneficiary_shares`](#tbl-beneficiary_shares)|核定受益份額|23s|K|BR-71|一分配決定下一名有正額權利者的分配方法|entitlement|保留當次依據|按候選鍵檢核|0|
|[`allocation_override_evidence`](#tbl-allocation_override_evidence)|分配例外憑證|23p|K|BR-71|一筆分配偏離原指定的一份佐證|entitlement|保留當次依據|依候選鍵|0|
|[`benefit_obligations`](#tbl-benefit_obligations)|保險給付義務|23|K|移轉|分清原權利、期別與未付差額|entitlement|保留業務紀錄|多候選鍵／核對粒度|2|
|[`period_rights`](#tbl-period_rights)|各版給付權利|23|K|移轉|分清原權利、期別與未付差額|entitlement|保留業務紀錄|複合鍵／核對配對|0|
|[`awarded_benefits`](#tbl-awarded_benefits)|核定給付內容|23|K|移轉|分清原權利、期別與未付差額|entitlement|保留業務紀錄|多候選鍵／核對粒度|2|
|[`premium_waivers`](#tbl-premium_waivers)|保費豁免|23|O|豁免|應豁免與實際執行分開|entitlement / finance|啟用時保留|複合鍵／核對粒度|1|
|[`waiver_events`](#tbl-waiver_events)|豁免狀態異動|23|O|豁免|應豁免與實際執行分開|entitlement / finance|保留事件順序與當時內容|複合鍵／核對配對|0|
|[`fund_redemptions`](#tbl-fund_redemptions)|基金贖回|23|O|贖回|未見贖回條款，確認交易系統是否已完整留存|entitlement / finance|啟用時保留|單欄鍵／核對粒度|0|
|[`security_interests`](#tbl-security_interests)|標的擔保權|23a|O|15|抵押權人優先於被保險人|liability / loss|啟用時保留|單欄鍵／核對配對|1|
|[`priority_settlements`](#tbl-priority_settlements)|優先清償明細|23a|O|15|抵押權人優先於被保險人|liability / loss|啟用時保留|複合鍵／核對配對|1|
|[`run_payment_expenses`](#tbl-run_payment_expenses)|他保費用採用明細|20r|O|[反證](#pc18)|同一費用行拆成多筆分攤時，保留他保與本案各自幣別的採用額。|adjudication / coordination|保留逐筆依據|依候選鍵核對粒度|0|
|[`other_payment_reviews`](#tbl-other_payment_reviews)|他保給付複查來源|20r|O|[反證](#pc18)|一件複查可由多個他保版本觸發，差額按複查只列一次。|adjudication / coordination|保留逐筆依據|依候選鍵核對粒度|0|
|[`mortgage_rules`](#tbl-mortgage_rules)|抵押優先給付規則|23r|O|[反證](#pc18)|只對明定抵押權優先的規則版本生效。|liability / loss|保留逐筆依據|依候選鍵核對粒度|0|
|[`mortgage_findings`](#tbl-mortgage_findings)|抵押權保費資格認定|23r|O|[反證](#pc18)|依分配版保存未欠費或欠費時的代繳證據。|liability / loss|保留逐筆依據|依候選鍵核對粒度|1|
|[`mortgage_proofs`](#tbl-mortgage_proofs)|抵押清償繳款證明|23r|O|[反證](#pc18)|清償後逐筆留存證明，逾期仍須如實記錄。|liability / loss|保留逐筆依據|依候選鍵核對粒度|0|
|[`benefit_installments`](#tbl-benefit_installments)|保險給付期次|24|K|移轉|分清原權利、期別與未付差額|entitlement|保留業務紀錄|多候選鍵／核對配對|4|
|[`installment_survival`](#tbl-installment_survival)|期次生存查證|24|K|查核|記錄核賠及各期採用的查核|entitlement|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`installment_findings`](#tbl-installment_findings)|期次失能與長照認定|24|K|查核|記錄核賠及各期採用的查核|entitlement|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`installment_events`](#tbl-installment_events)|期次付款管制|24|K|移轉|分清原權利、期別與未付差額|entitlement|保留事件順序與當時內容|複合鍵／核對配對|0|
|[`benefit_allocations`](#tbl-benefit_allocations)|給付權利人分配明細|24|K|移轉|分清原權利、期別與未付差額|entitlement|保留業務紀錄|多候選鍵／核對配對|10|
|[`benefit_recipient_assignments`](#tbl-benefit_recipient_assignments)|給付受領指定|24r|K|BR-81|一筆分配在一次受領核定時的完整版本|entitlement|保留當次依據|依候選鍵|2|
|[`benefit_recipients`](#tbl-benefit_recipients)|給付受領明細|24r|K|BR-81|同一受領版本內一位實際收款人的受領身分與本息|entitlement|保留當次依據|依候選鍵|2|
|[`recipient_evidence`](#tbl-recipient_evidence)|受領依據|24r|K|BR-81|一筆受領明細與一份查證資料的關聯|entitlement|保留當次依據|依候選鍵|0|
|[`settlement_adjustments`](#tbl-settlement_adjustments)|給付結算調整|24|K|結算|核准餘額與後續付款分開|settlement|保留業務紀錄|複合鍵／核對粒度|2|
|[`late_interest_calculations`](#tbl-late_interest_calculations)|遲延利息理算|25|K|利息|停計、部分付款與溢息返還|settlement|保留業務紀錄|多候選鍵／核對配對|3|
|[`interest_suspensions`](#tbl-interest_suspensions)|停計期間|25|K|利息|停計、部分付款與溢息返還|settlement|保留業務紀錄|複合鍵／核對配對|0|
|[`interest_segments`](#tbl-interest_segments)|計息區段|25|K|利息|停計、部分付款與溢息返還|settlement|保留業務紀錄|複合鍵／核對粒度|0|
|[`late_interest_decisions`](#tbl-late_interest_decisions)|遲延利息核定|25|K|利息|停計、部分付款與溢息返還|settlement|保留業務紀錄|單欄鍵，另查條件唯一性／核對配對|0|
|[`offset_debts`](#tbl-offset_debts)|可抵銷債權|25a|O|抵銷|跨項抵銷不能超出債權餘額|settlement / finance|啟用時保留|多候選鍵／核對配對|1|
|[`offset_applications`](#tbl-offset_applications)|債權抵銷明細|25a|O|抵銷|跨項抵銷不能超出債權餘額|settlement / finance|啟用時保留|複合鍵／核對配對|0|
|[`settlements`](#tbl-settlements)|結算核准|25a|K|結算|核准餘額與後續付款分開|settlement|保留業務紀錄|單欄鍵／核對粒度|1|
|[`settlement_items`](#tbl-settlement_items)|結算明細|25a|K|結算|核准餘額與後續付款分開|settlement|保留業務紀錄|複合鍵／核對配對|1|
|[`settlement_authorizations`](#tbl-settlement_authorizations)|結算調整授權|26|K|結算|核准餘額與後續付款分開|settlement|保留業務紀錄|單欄鍵／核對配對|1|
|[`fx_confirmations`](#tbl-fx_confirmations)|匯率確認|26|O|換匯|保存匯率與進位依據|payment / finance|啟用時保留|單欄鍵／核對配對|0|
|[`payment_instructions`](#tbl-payment_instructions)|付款指示|26|K|匯款|合併、拆付、失敗與退匯|payment|保留業務紀錄|多候選鍵／核對粒度|6|
|[`instruction_lines`](#tbl-instruction_lines)|付款指示明細|26|K|匯款|合併、拆付、失敗與退匯|payment|保留指示分項，總額無法拆回|複合鍵／核對配對|2|
|[`payment_events`](#tbl-payment_events)|付款狀態異動|26|K|匯款|合併、拆付、失敗與退匯|payment|保留事件順序與當時內容|複合鍵／核對粒度|1|
|[`payment_requests`](#tbl-payment_requests)|理賠請款單|26s|K|BR-72、73|一筆已提交的本地預占及其外部受款代碼|payment|保留當次依據|按候選鍵檢核|2|
|[`payment_request_sources`](#tbl-payment_request_sources)|請款明細來源|26s|K|BR-72、73|一次請款內一項分配的一種本金或利息來源|payment|保留當次依據|按候選鍵檢核|0|
|[`payment_result_events`](#tbl-payment_result_events)|財務回報識別|26s|K|BR-72、73|一次財務回報與理賠本地事件的對應|payment|保留當次依據|按候選鍵檢核|0|
|[`payouts`](#tbl-payouts)|實際付款|26|K|匯款|合併、拆付、失敗與退匯|payment|保留業務紀錄|多候選鍵／核對配對|4|
|[`payout_lines`](#tbl-payout_lines)|實付明細|26|K|匯款|合併、拆付、失敗與退匯|payment|保留實付歸屬，總額無法拆回|複合鍵／核對配對|3|
|[`payout_reversals`](#tbl-payout_reversals)|付款沖正|26|K|匯款|合併、拆付、失敗與退匯|payment|保留業務紀錄|多候選鍵／核對粒度|0|
|[`interest_returns`](#tbl-interest_returns)|溢付利息收回|26|K|利息|停計、部分付款與溢息返還|settlement|保留業務紀錄|單欄鍵／核對粒度|0|
|[`payout_effects`](#tbl-payout_effects)|實付引致承保效力異動|26a|O|10|區分核定生效與實付生效|payment / extensions|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`joint_instruments`](#tbl-joint_instruments)|聯名支付工具|26b|K|[反證](#pc18)|每一聯名指示登錄一次，首位收款人沿用付款指示。|payment|保留業務紀錄|多候選鍵／核對粒度|1|
|[`instrument_copayees`](#tbl-instrument_copayees)|共同收款人|26b|K|[反證](#pc18)|每位額外具名人一列，不配置付款金額。|payment|保留業務紀錄|複合鍵／核對配對|0|
|[`payment_returns`](#tbl-payment_returns)|銀行退匯憑證|26r|K|[反證](#pc18)|同一實付可多次退回，銀行交易不拆單。|payment|保留逐筆依據|依候選鍵核對粒度|1|
|[`payment_return_lines`](#tbl-payment_return_lines)|退匯分配明細|26r|K|[反證](#pc18)|每筆退匯按原始分配還原本金和利息。|payment|保留逐筆依據|依候選鍵核對粒度|0|
|[`claim_recoveries`](#tbl-claim_recoveries)|理賠回收|27|K|追收|追收來源、回款及解除逐筆核對|recovery|保留業務紀錄|單欄鍵／核對配對|3|
|[`decision_recoveries`](#tbl-decision_recoveries)|改判追收|27|K|追收|追收來源、回款及解除逐筆核對|recovery|保留配對，兩端不能推得|單欄鍵／核對配對|0|
|[`recovery_sources`](#tbl-recovery_sources)|追收來源|27|K|追收|追收來源、回款及解除逐筆核對|recovery|保留業務紀錄|複合鍵／核對配對|1|
|[`decision_offsets`](#tbl-decision_offsets)|改判沖減|27|K|移轉|分清原權利、期別與未付差額|entitlement|保留配對，兩端不能推得|複合鍵／核對配對|1|
|[`collection_authorities`](#tbl-collection_authorities)|代領授權|27|O|代領|授權收款人可不同於權利人|payment / finance|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`recovery_releases`](#tbl-recovery_releases)|追收沖銷|27|K|追收|追收來源、回款及解除逐筆核對|recovery|保留業務紀錄|複合鍵／核對配對|0|
|[`recovery_receipts`](#tbl-recovery_receipts)|理賠回收款實收|27|K|追收|追收來源、回款及解除逐筆核對|recovery|保留業務紀錄|單欄鍵／核對粒度|1|
|[`recovery_applications`](#tbl-recovery_applications)|回收款分攤|27|K|追收|追收來源、回款及解除逐筆核對|recovery|保留業務紀錄|複合鍵／核對配對|0|
|[`entitlement_transfers`](#tbl-entitlement_transfers)|未付權利移轉明細|27a|K|移轉|分清原權利、期別與未付差額|entitlement|保留業務紀錄|複合鍵／核對配對|0|
|[`change_reviews`](#tbl-change_reviews)|異動複查來源|27h|K|[反證](#pc18)|同一次複查可合併多項更正。|claim|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`replay_attempts`](#tbl-replay_attempts)|核賠重算驗證|27r|K|[反證](#pc18)|保留成功、原件缺失與重算不符的每次紀錄。|claim|保留業務紀錄|單欄鍵／核對配對|0|
|[`review_cases`](#tbl-review_cases)|審查事項|28|K|申覆|原判、維持與取代皆留痕|claim|保留業務紀錄|單欄鍵／核對粒度|3|
|[`review_evidence`](#tbl-review_evidence)|審查憑據|28|K|申覆|原判、維持與取代皆留痕|claim|保留配對，兩端不能推得|複合鍵／核對配對|0|
|[`review_decisions`](#tbl-review_decisions)|審查所涉原決定|28|K|申覆|原判、維持與取代皆留痕|claim|保留配對，兩端不能推得|單欄鍵／核對配對|2|
|[`review_outcomes`](#tbl-review_outcomes)|審查結論|28|K|申覆|原判、維持與取代皆留痕|claim|保留業務紀錄|單欄鍵／核對配對|0|


<a id="dict-1"></a>

### 1　主體與組織

<a id="tbl-parties"></a>

#### `parties`　主體

一位自然人或一個組織

現況由 [`h_parties`](#tbl-h_parties) 投影，只許直接遞增更新鎖。PK `(party_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`party_id` PK|`uuid`|是|主體鍵|同名同號仍能分戶|
|`party_kind`|`text`|是|主體類別|身分查證時分流自然人與組織|
|`display_name`|`text`|是|登錄名稱|供人工辨認同號候選與核對收款人|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

<a id="tbl-persons"></a>

#### `persons`　自然人

一位自然人的身分查證資料

現況由 [`h_persons`](#tbl-h_persons) 投影，只許直接遞增更新鎖。PK `(party_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`party_id` PK FK|`uuid`|是|自然人鍵|以共用主體鍵承接身分查證與生存查核|
|`birth_date`|`date`|否|出生日期|自然人重號時比對，缺漏須覆核|
|`gender_scheme`|`text`|否|代碼表識別|界定碼值適用範圍|
|`gender_code`|`text`|否|證載性別碼|重號時獨立核對，缺漏須覆核|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

- `(party_id)` → `parties(party_id)`

<a id="tbl-party_identifiers"></a>

#### `party_identifiers`　主體識別資料

一個主體在一個核發範圍持有的一個有效識別

由 [`h_party_identifiers`](#tbl-h_party_identifiers) 投影，承辦人僅能追加建立或撤銷事件。PK `(party_id, identifier_scheme, identifier_number)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`party_id` PK FK|`uuid`|是|持有人|允許同號對應不同主體|
|`identifier_scheme` PK|`text`|是|證件制度碼|限定核發法域、機構及證件種類的號碼空間|
|`identifier_number` PK|`text`|是|標準化識別號碼|保留前導零以找齊候選|

- `(party_id)` → `parties(party_id)`

<a id="tbl-organizations"></a>

#### `organizations`　組織

一個以組織身分參與保險業務的主體

追加。PK `(party_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`party_id` PK FK|`uuid`|是|組織鍵|讓部門只能隸屬組織，名稱沿用主體主檔|

- `(party_id)` → `parties(party_id)`

<a id="tbl-organization_units"></a>

#### `organization_units`　組織單位

一個組織內具穩定識別的單位

追加。PK `(unit_id)`　UK `(organization_id, unit_code)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`unit_id` PK|`uuid`|是|單位鍵|改名或改隸後仍可辨認原單位|
|`organization_id` FK UK|`uuid`|是|所屬組織|區分不同公司內的同碼部門|
|`unit_code` UK|`text`|是|組織內代碼|連接來源組織名錄並防止同組織重號|

- `(organization_id)` → `organizations(party_id)`

<a id="tbl-unit_names"></a>

#### `unit_names`　單位名稱

一個單位自某日起使用的名稱版本

追加。PK `(unit_id, valid_from, recorded_at)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`unit_id` PK FK|`uuid`|是|單位鍵|沿用組織歸屬與代碼|
|`valid_from` PK|`date`|是|名稱生效日|還原改名前的部門名稱|
|`recorded_at` PK|`timestamptz`|是|登錄時間|區分追溯更正與原有記載|
|`unit_name`|`text`|是|單位名稱|按歷史基準顯示實際名稱|

- `(unit_id)` → `organization_units(unit_id)`

<a id="tbl-organization_unit_relations"></a>

#### `organization_unit_relations`　單位關聯

一個單位自某日起的直接上級版本

追加。PK `(child_unit_id, valid_from, recorded_at)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`child_unit_id` PK FK|`uuid`|是|下級單位|限定此次異動影響的節點|
|`valid_from` PK|`date`|是|異動生效日|判斷事故或派案當時的層級|
|`recorded_at` PK|`timestamptz`|是|登錄時間|保留遲報改隸前的組織結構|
|`parent_unit_id` FK|`uuid`|否|直接上級|追溯管理責任，空值明示為根節點|

- `(child_unit_id)` → `organization_units(unit_id)`
- `(parent_unit_id)` → `organization_units(unit_id)`

<a id="tbl-party_roles"></a>

#### `party_roles`　組織角色

一個主體在特定組織情境下的一段業務角色版本

追加。PK `(party_id, organization_id, role_scheme, role_code, valid_from, recorded_at)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`party_id` PK FK|`uuid`|是|角色持有人|個人或組織均可擔任多個角色|
|`organization_id` PK FK|`uuid`|是|角色所屬組織|區分同一人對不同機構的代理或服務關係|
|`role_scheme` PK|`text`|是|代碼表識別|界定碼值適用範圍|
|`role_code` PK|`text`|是|業務角色|識別承保、經代或服務等權責|
|`valid_from` PK|`date`|是|起始日|區分多段角色關係|
|`recorded_at` PK|`timestamptz`|是|登錄時間|還原當時已知的角色|
|`valid_until`|`date`|否|終止首日|判斷當時是否仍在任|

- `(party_id)` → `parties(party_id)`
- `(organization_id)` → `organizations(party_id)`

<a id="tbl-party_assignments"></a>

#### `party_assignments`　任職及成員歸屬

一位自然人在一個單位的一段任職或成員歸屬版本

追加。PK `(assignment_id)`　UK `(party_id, unit_id, assignment_scheme, assignment_code, valid_from, recorded_at)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`assignment_id` PK|`uuid`|是|任職版本鍵|供理算固定引用當時採用的紀錄|
|`party_id` FK UK|`uuid`|是|人員鍵|同一人可兼任或分期調任|
|`unit_id` FK UK|`uuid`|是|所屬單位|由單位回查所屬組織與當時上級|
|`assignment_scheme` UK|`text`|是|代碼表識別|界定碼值適用範圍|
|`assignment_code` UK|`text`|是|任職性質|區分團體成員、承辦人、核決人等身分|
|`valid_from` UK|`date`|是|生效日|區分離職後再加入的期間|
|`recorded_at` UK|`timestamptz`|是|登錄時間|重演先前理算所知的調動|
|`valid_until`|`date`|否|離任首日|限制退保或調職前的任職範圍|

- `(party_id)` → `persons(party_id)`
- `(unit_id)` → `organization_units(unit_id)`

<a id="dict-2"></a>

### 2　憑據與身分查證

<a id="tbl-evidence_sources"></a>

#### `evidence_sources`　憑據來源

一個可回查原件的來源系統或通報管道

可更新，須比對更新鎖版次。PK `(source_code)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`source_code` PK|`text`|是|來源代碼|區分不同系統的同號紀錄|
|`source_name`|`text`|是|來源名稱|讓覆核者辨識原件由哪個管道取得|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

<a id="tbl-evidence_types"></a>

#### `evidence_types`　憑據類別

一種憑據內容類型

可更新，須比對更新鎖版次。PK `(type_scheme, type_version, type_code)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`type_scheme` PK|`text`|是|代碼表識別|界定碼值適用範圍|
|`type_version` PK|`text`|是|代碼表版本|區分相同碼值的不同版本|
|`type_code` PK|`text`|是|類型碼|以資料新增診斷書、通報或其他文件種類|
|`type_name`|`text`|是|類型名稱|供身分查證與理賠顯示憑據意義|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

<a id="tbl-evidence_records"></a>

#### `evidence_records`　來源憑據

一份來源文件或訊息的一個不可變版本

追加。PK `(evidence_id)`　UK `(source_code, source_ref, version_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`evidence_id` PK|`uuid`|是|憑據鍵|讓不同業務共用同一版本，不複製來源資料|
|`source_code` FK UK|`text`|是|來源代碼|指定原件查詢管道與號碼範圍|
|`source_ref` UK|`text`|是|外部紀錄鍵|以來源提供的文件號或訊息鍵回查原件|
|`version_ref` UK|`text`|是|來源版本鍵|更正或撤回後仍可定位當時採用的版本|
|`type_scheme` FK|`text`|是|代碼表識別|界定碼值適用範圍|
|`type_version` FK|`text`|是|代碼表版本|區分相同碼值的不同版本|
|`type_code` FK|`text`|是|內容類型|區分同一來源送來的多種憑據|
|`issuer_party_id` FK|`uuid`|否|出具主體|有可靠資料時識別真正出具者，避免把轉送者當出具者|
|`received_at`|`timestamptz`|是|首次收件時間|檢查當次裁定是否已取得該版本|

- `(source_code)` → `evidence_sources(source_code)`
- `(type_scheme, type_version, type_code)` → `evidence_types(type_scheme, type_version, type_code)`
- `(issuer_party_id)` → `parties(party_id)`

<a id="tbl-identity_evidence"></a>

#### `identity_evidence`　待查證身分記載

一份待歸戶的來源身分記載

追加。PK `(identity_entry_id)`　UK `(evidence_id, entry_no)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`identity_entry_id` PK|`uuid`|是|身分記載鍵|定位同一份批次通報內的一名申報對象|
|`evidence_id` FK UK|`uuid`|是|原始憑據|取得這項申報實際出自的來源版本|
|`entry_no` UK|`integer`|是|來源項次|同一版本內逐筆定位申報並防止重匯|
|`party_kind`|`text`|是|來源申報類別|未歸戶前即可排除不適用的主體|
|`identifier_scheme`|`text`|是|來源證件制度|界定本次查核範圍|
|`identifier_number`|`text`|是|來源號碼比對值|尚未核定持有人也可收件|
|`birth_date`|`date`|否|來源所載生日|保留與核實資料的差異|
|`gender_scheme`|`text`|否|代碼表識別|界定碼值適用範圍|
|`gender_code`|`text`|否|來源所載性別|保留獨立比對依據|

- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-identity_reviews"></a>

#### `identity_reviews`　身分查證結果

對一筆來源所作的一次人工決定

追加。PK `(identity_entry_id, reviewed_at)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`identity_entry_id` PK FK|`uuid`|是|來源鍵|指明覆核哪份申報|
|`reviewed_at` PK|`timestamptz`|是|裁定時間|保留歷次改判並定位最新結果|
|`party_id` FK|`uuid`|否|核定主體|核准時指定，拒絕歸戶時留空|
|`reviewer_ref`|`text`|是|覆核人|辨識承擔歸戶責任的人|
|`reason_code`|`text`|是|裁定依據|解釋同號取捨或拒絕的原因|

- `(identity_entry_id)` → `identity_evidence(identity_entry_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-identity_review_evidence"></a>

#### `identity_review_evidence`　身分查證憑據

一筆身分查證引用的一份憑據

追加。PK `(identity_entry_id, reviewed_at, evidence_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`identity_entry_id` PK FK|`uuid`|是|身分記載鍵|辨認批次通報中的受查項目|
|`reviewed_at` PK FK|`timestamptz`|是|裁定時間|區分初核與後續改判所見的資料|
|`evidence_id` PK FK|`uuid`|是|憑據鍵|審查時額外查閱的身分證明|

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(identity_entry_id, reviewed_at)` → `identity_reviews(identity_entry_id, reviewed_at)`

<a id="dict-2p"></a>

### 2p　事實寫入交易

<a id="tbl-fact_transactions"></a>

#### `fact_transactions`　事實寫入交易

每個事實異動的原始寫入交易。只追加。候選鍵 `(change_id)`，首組為 PK。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`change_id` PK, FK|`uuid`|是|事實異動鍵，連回型別版本|
|`writer_xid` |`xid8`|是|來源頂層交易鍵，判斷跨交易可見性|
|`ingested_at` |`timestamptz`|是|實際入庫時間，區別來源登錄日|

- `(change_id)` → `fact_changes(change_id)`

<a id="dict-2h"></a>

### 2h　事實與關聯更正

BR-54　每筆異動保留前版、業務起日、登錄時間、登錄人及來源。

<a id="tbl-fact_changes"></a>

#### `fact_changes`　事實異動

一筆異動只對應一份強型別內容。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|異動鍵|—|
|`entity_name`|`text`|是|指定唯一內容表|—|
|`prior_id`|`uuid`|否|前一版且不得分叉|fact_changes.change_id|
|`operation`|`text`|是|區分初登更正重發撤銷及恢復|—|
|`effective_on`|`date`|是|業務適用起日|—|
|`recorded_at`|`timestamptz`|是|資料庫登錄時間|—|
|`actor_ref`|`text`|是|責任人或服務|—|
|`change_note`|`text`|否|供人閱讀的補充說明|異動種類由 operation 決定|

<a id="tbl-change_sources"></a>

#### `change_sources`　異動依據

每份異動可引用多份不可變憑據。 僅新增。鍵 (change_id, evidence_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|指定異動|fact_changes.change_id|
|`evidence_id`|`uuid`|是|固定來源版本|evidence_records.evidence_id|

<a id="dict-2a1"></a>

### 2a1　主體版本明細 1

BR-54　版本內容與現況共用欄位語意，異動鍵固定各次紀錄。

<a id="tbl-h_parties"></a>

#### `h_parties`　主體歷程

保存 parties 每次完整事實。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`party_id`|`uuid`|是|主體鍵|—|
|`party_kind`|`text`|是|主體類別|—|
|`display_name`|`text`|是|登錄名稱|—|

<a id="tbl-h_persons"></a>

#### `h_persons`　自然人歷程

保存 persons 每次完整事實。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`party_id`|`uuid`|是|自然人鍵|parties.party_id|
|`birth_date`|`date`|否|出生日期|—|
|`gender_scheme`|`text`|否|代碼表識別|界定碼值適用範圍|
|`gender_code`|`text`|否|證載性別碼|—|

<a id="tbl-h_party_identifiers"></a>

#### `h_party_identifiers`　主體識別資料歷程

保存 party_identifiers 每次建立與撤銷。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`party_id`|`uuid`|是|持有人|parties.party_id|
|`identifier_scheme`|`text`|是|證件制度碼|—|
|`identifier_number`|`text`|是|標準化識別號碼|—|

<a id="dict-2c"></a>

### 2c　聯絡點與送達偏好

BR-60　聯絡點可以共用，授權及偏好按主體與用途分開。

<a id="tbl-contact_points"></a>

#### `contact_points`　聯絡點

同一通道及不可變端點代碼只登錄一次。 僅新增。候選鍵 (contact_id)、(channel, endpoint_ref)。

|欄位|型別|必填|用途與必要性|參照|
|---|---|---|---|---|
|`contact_id`|`uuid`|是|固定聯絡點|—|
|`channel`|`text`|是|通道類別|—|
|`endpoint_ref`|`text`|是|受控聯絡資料庫的端點版本鍵|—|

<a id="tbl-party_contacts"></a>

#### `party_contacts`　主體聯絡用途

主體每個端點及用途各自授權或撤銷。 僅新增。候選鍵 (party_id, contact_id, purpose, effective_at, recorded_at)。

|欄位|型別|必填|用途與必要性|參照|
|---|---|---|---|---|
|`party_id`|`uuid`|是|授權主體|parties.party_id|
|`contact_id`|`uuid`|是|可共用端點|contact_points.contact_id|
|`purpose`|`text`|是|限定用途|—|
|`effective_at`|`timestamptz`|是|授權效力起點|—|
|`recorded_at`|`timestamptz`|是|登錄時間|—|
|`permitted`|`boolean`|是|允許或撤銷|—|
|`evidence_id`|`uuid`|是|授權版本證明|evidence_records.evidence_id|

<a id="tbl-party_preferences"></a>

#### `party_preferences`　主體偏好

每種用途與偏好逐版留存，空值撤回。 僅新增。候選鍵 (party_id, purpose, preference_scheme, preference_code, effective_at, recorded_at)。

|欄位|型別|必填|用途與必要性|參照|
|---|---|---|---|---|
|`party_id`|`uuid`|是|偏好主體|parties.party_id|
|`purpose`|`text`|是|適用流程|—|
|`preference_scheme`|`text`|是|代碼表識別|界定碼值適用範圍|
|`preference_code`|`text`|是|偏好類別如語言|—|
|`selection_code`|`text`|否|選項或撤回|—|
|`effective_at`|`timestamptz`|是|生效時間|—|
|`recorded_at`|`timestamptz`|是|登錄時間|—|
|`evidence_id`|`uuid`|是|原始指示|evidence_records.evidence_id|

<a id="dict-3"></a>

### 3　契約與承保對象

<a id="tbl-policies"></a>

#### `policies`　保單

保單號碼在同一發號範圍唯一，識別鍵跨批改沿用。

可更新，須比對更新鎖。PK `(policy_id)`UK `(policy_no)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`policy_id`|`uuid`|是|保單識別鍵，跨批改串接同一保單|
|`policy_no`|`text`|是|保單號碼，供業務查找及排重|
|`lock_version`|`bigint`|是|更新鎖版次，避免並行更新互相覆蓋|


<a id="tbl-policy_roles"></a>

#### `policy_roles`　保險契約關係人

依保單、主體與角色追加生效或解除事件。

追加。PK `(policy_id, party_id, role_scheme, role_code, effective_on, recorded_at)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`policy_id`|`uuid`|是|保單識別鍵，跨批改串接同一保單|
|`party_id`|`uuid`|是|主體鍵，識別擔任角色的自然人或組織|
|`role_scheme`|`text`|是|代碼表識別|
|`role_code`|`text`|是|契約角色，區分要保人等不同身分|
|`effective_on`|`date`|是|角色異動生效日，還原指定日期關係|
|`recorded_at`|`timestamptz`|是|登錄時間，區分追溯異動與當時已知內容|
|`is_active`|`boolean`|是|角色是否生效，記錄解除與恢復|

- `(policy_id)` → `policies` 保單
- `(party_id)` → `parties` 主體

<a id="tbl-risk_objects"></a>

#### `risk_objects`　實體財物

一件可識別的實體財物

現況由 [`h_risk_objects`](#tbl-h_risk_objects) 投影，只許直接遞增更新鎖。PK `(object_id)`　UK `(object_kind, object_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`object_id` PK|`uuid`|是|財物鍵|同一標的可跨保單或事故追蹤|
|`object_kind` UK|`text`|是|財物類別|辨別車輛、建物、設備與貨物等|
|`object_ref` UK|`text`|是|類別內的財物識別|以穩定來源鍵辨識不同物件|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

<a id="tbl-insured_subjects"></a>

#### `insured_subjects`　保險標的

保險標的，可由多個承保項目引用

追加。PK `(subject_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`subject_id` PK|`uuid`|是|標的鍵|統一識別人、財物、審理單元、利益或群體|
|`subject_type`|`text`|是|標的類別|指定唯一適用的子型並檢查歸屬|

<a id="tbl-subject_parties"></a>

#### `subject_parties`　主體標的

一個以具名主體為對象的標的

追加。PK `(subject_id)`　UK `(party_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`subject_id` PK FK|`uuid`|是|標的鍵|讓保障指向該具名主體|
|`party_id` FK UK|`uuid`|是|主體鍵|直接沿用既有自然人或組織，不複製身分|

- `(subject_id)` → `insured_subjects(subject_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-subject_properties"></a>

#### `subject_properties`　財物標的

一個實體財物標的

追加。PK `(subject_id)`　UK `(object_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`subject_id` PK FK|`uuid`|是|標的鍵|為承保財物提供共用參照|
|`object_id` FK UK|`uuid`|是|財物鍵|核對列明車輛、房屋或設備|

- `(subject_id)` → `insured_subjects(subject_id)`
- `(object_id)` → `risk_objects(object_id)`

<a id="tbl-subject_liabilities"></a>

#### `subject_liabilities`　法律責任標的

一方在特定範圍內的法律責任

追加。PK `(subject_id)`　UK `(party_id, scope_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`subject_id` PK FK|`uuid`|是|標的鍵|將審理單元與受損物分開|
|`party_id` FK UK|`uuid`|是|賠償責任主體|指出法律責任歸屬的自然人或組織|
|`scope_ref` UK|`text`|是|責任範圍參照|區分同一方不同場所、車輛或活動的法律責任|

- `(subject_id)` → `insured_subjects(subject_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-subject_interests"></a>

#### `subject_interests`　經濟利益標的

一方持有的一項經濟利益

追加。PK `(subject_id)`　UK `(party_id, interest_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`subject_id` PK FK|`uuid`|是|標的鍵|辨識可獨立承保的利益|
|`party_id` FK UK|`uuid`|是|利益持有人|辨認利益歸屬|
|`interest_ref` UK|`text`|是|利益參照|區分同一持有人的不同營業利益|

- `(subject_id)` → `insured_subjects(subject_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-subject_groups"></a>

#### `subject_groups`　群體標的

一組以資格條件界定的未具名標的

追加。PK `(subject_id)`　UK `(rule_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`subject_id` PK FK|`uuid`|是|標的鍵|承保時無須預建成員名單|
|`rule_ref` UK|`text`|是|資格規則版本鍵|回查適用的乘客、員工或眷屬定義|

- `(subject_id)` → `insured_subjects(subject_id)`

<a id="dict-3r"></a>

### 3r　契約間關係

BR-61　跨保單的續保或替代關係有方向及效期。

<a id="tbl-policy_relationships"></a>

#### `policy_relationships`　契約關係沿革

同一方向關係的每次生效或撤回一列。 僅新增。候選鍵 (source_id, target_id, relation_scheme, relation_code, effective_at, recorded_at)。

|欄位|型別|必填|用途與必要性|參照|
|---|---|---|---|---|
|`source_id`|`uuid`|是|前契約|policies.policy_id|
|`target_id`|`uuid`|是|後契約|policies.policy_id|
|`relation_scheme`|`text`|是|代碼表識別|界定碼值適用範圍|
|`relation_code`|`text`|是|關係種類|—|
|`effective_at`|`timestamptz`|是|關係生效時刻|—|
|`recorded_at`|`timestamptz`|是|登錄時間|—|
|`is_active`|`boolean`|是|建立或終止|—|
|`evidence_id`|`uuid`|是|契約異動證明|evidence_records.evidence_id|

<a id="dict-4"></a>

### 4　險種、附約與給付項目

<a id="tbl-policy_coverages"></a>

#### `policy_coverages`　承保項目

每筆實際投保的主約、附約或批單各有穩定鍵。

追加。PK `(coverage_id)`UK `(policy_id, coverage_no)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`coverage_id`|`uuid`|是|承保項目鍵，跨期追蹤同一投保項目|
|`policy_id`|`uuid`|是|保單識別鍵，跨批改串接同一保單|
|`coverage_scope`|`text`|是|承保範圍，判斷是否另查團險資格|
|`coverage_no`|`text`|是|保單內承保項次，區別重複投保的同商品|
|`component_kind`|`text`|是|契約組成類型，區分主約、附約及批單|
|`product_ref`|`text`|是|商品參照，用於查詢投保商品|

- `(policy_id)` → `policies` 保單

<a id="tbl-coverage_subjects"></a>

#### `coverage_subjects`　承保對象

某項保障承保的一個標的

追加。PK `(coverage_id, subject_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`coverage_id` PK FK|`uuid`|是|承保項目鍵|同一標的可適用多個保障|
|`subject_id` PK FK|`uuid`|是|標的鍵|同一保障可同時承保多個標的|

- `(coverage_id)` → `policy_coverages(coverage_id)`
- `(subject_id)` → `insured_subjects(subject_id)`

<a id="tbl-coverage_relations"></a>

#### `coverage_relations`　承保項目關聯

一條契約依附或修改關係

追加。PK `(coverage_id, related_coverage_id, relation_code)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`coverage_id` PK FK|`uuid`|是|承保項目鍵|識別新增條件的契約項次|
|`related_coverage_id` PK FK|`uuid`|是|被作用項次|一條款可修改多個險種|
|`relation_code` PK|`text`|是|關係種類|區分依附與修改|

- `(coverage_id)` → `policy_coverages(coverage_id)`
- `(related_coverage_id)` → `policy_coverages(coverage_id)`

<a id="tbl-coverage_effectivity"></a>

#### `coverage_effectivity`　承保效力異動

每一承保項目的效力異動。整日異動省略時間，日內異動按契約時區判斷。

追加。PK `(coverage_id, effective_on, recorded_at)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`effective_time`|`time`|否|日內生效時間，整日適用時留空|
|`coverage_id`|`uuid`|是|承保項目鍵|
|`effective_on`|`date`|是|契約當地生效日|
|`recorded_at`|`timestamptz`|是|異動登錄時間|
|`status_code`|`text`|是|有效、停效或終止|

- `(coverage_id)` → `policy_coverages` 承保項目

<a id="tbl-benefit_types"></a>

#### `benefit_types`　給付種類

跨商品共用的一種給付

追加。PK `(benefit_scheme, benefit_version, benefit_code)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`benefit_scheme` PK|`text`|是|代碼表識別|界定碼值適用範圍|
|`benefit_version` PK|`text`|是|代碼表版本|區分相同碼值的不同版本|
|`benefit_code` PK|`text`|是|給付種類碼|讓不同商品相同類型可彙整|
|`benefit_name`|`text`|是|顯示名稱|讓審查員辨讀給付種類|

<a id="tbl-coverage_benefits"></a>

#### `coverage_benefits`　保險給付項目

同一承保項目可有多個獨立給付項次。

追加。PK `(coverage_id, benefit_ref)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`clause_id`|`uuid`|是|條款識別鍵，串接不同版次|
|`coverage_id`|`uuid`|是|承保項目鍵，跨期追蹤同一投保項目|
|`benefit_ref`|`text`|是|給付項次，區分同種不同約定的給付|
|`benefit_scheme`|`text`|是|代碼表識別|
|`benefit_version`|`text`|是|代碼表版本|
|`benefit_code`|`text`|是|給付種類，核對條款和實際投保項目|
|`expense_pool`|`text`|否|費用池，實支實付共用費用時指定|

- `(clause_id)` → `clauses` 保險條款
- `(coverage_id)` → `policy_coverages` 承保項目
- `(benefit_scheme, benefit_version, benefit_code)` → `benefit_types` 給付種類

<a id="tbl-benefit_term_applications"></a>

#### `benefit_term_applications`　給付條款適用

修改既有給付的條款

追加。PK `(coverage_id, benefit_ref, modifier_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`coverage_id` PK FK|`uuid`|是|承保項目鍵|界定被修改的契約項次|
|`benefit_ref` PK FK|`text`|是|項次|同險種不同給付可受不同條款影響|
|`modifier_id` PK FK|`uuid`|是|修改條款|只變更規則時不另開給付|

- `(modifier_id)` → `policy_coverages(coverage_id)`
- `(coverage_id, benefit_ref)` → `coverage_benefits(coverage_id, benefit_ref)`

<a id="tbl-benefit_subjects"></a>

#### `benefit_subjects`　給付適用對象

可適用某一契約給付的承保對象

追加。PK `(coverage_id, benefit_ref, subject_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`coverage_id` PK FK|`uuid`|是|承保項目鍵|核對同一保障的給付及標的|
|`benefit_ref` PK FK|`text`|是|項次|限定同險種不同給付的適用對象|
|`subject_id` PK FK|`uuid`|是|標的鍵|明列承保對象，團體可用集合標的|

- `(coverage_id, subject_id)` → `coverage_subjects(coverage_id, subject_id)`
- `(coverage_id, benefit_ref)` → `coverage_benefits(coverage_id, benefit_ref)`

<a id="dict-4s"></a>

### 4s　契約受益人指定

<a id="tbl-beneficiary_designation_scopes"></a>

#### `beneficiary_designation_scopes`　受益人指定範圍

一列代表一個給付項次與承保對象的組合。追加。PK `(scope_id)`　UK `(coverage_id, benefit_ref, subject_id)`

|欄位及鍵|型別|必填|說明及必要性|
|---|---|---|---|
|`scope_id` PK|`uuid`|是|指定範圍鍵，跨版本保持不變|
|`coverage_id` FK|`uuid`|是|承保險種或附約鍵，區分同保單的保障|
|`benefit_ref` FK|`text`|是|契約給付項次，避免套用其他給付名單|
|`subject_id` FK|`uuid`|是|承保標的鍵，區別團險及多標的|

- `(coverage_id,benefit_ref,subject_id)` → `benefit_subjects(coverage_id,benefit_ref,subject_id)`

<a id="tbl-beneficiary_designations"></a>

#### `beneficiary_designations`　受益人指定版本

一列代表同一範圍在特定生效日的一次完整登錄。追加。PK `(designation_id)`　UK `(scope_id, effective_on, recorded_at)`

|欄位及鍵|型別|必填|說明及必要性|
|---|---|---|---|
|`designation_id` PK|`uuid`|是|完整指定版本鍵，分配時無適用版本才留空|
|`scope_id` FK|`uuid`|是|指定範圍鍵，跨版本保持不變|
|`effective_on` |`date`|是|指定生效日，決定適用順序|
|`recorded_at` |`timestamptz`|是|資料庫登錄時點，區分追溯更正|
|`withdrawn` |`boolean`|是|是否撤銷指定，保留原有版本|

- `(scope_id)` → `beneficiary_designation_scopes(scope_id)`

<a id="tbl-beneficiary_designation_members"></a>

#### `beneficiary_designation_members`　指定受益人明細

一列代表一版本一順位的一位指定受益人。追加。PK `(designation_id, priority_no, beneficiary_id)`

|欄位及鍵|型別|必填|說明及必要性|
|---|---|---|---|
|`designation_id` PK, FK|`uuid`|是|完整指定版本鍵，分配時無適用版本才留空|
|`priority_no` PK|`integer`|是|受益順位，數字小者優先|
|`beneficiary_id` PK, FK|`uuid`|是|受益主體鍵，不以收款帳戶替代|
|`allocation_method` |`text`|是|分配方式，決定比例或固定額的適用|
|`share_numerator` |`integer`|否|比例分子，僅比例分配必填|
|`share_denominator` |`integer`|否|比例分母，僅比例分配必填|
|`fixed_amount` |`numeric(22,4)`|否|契約固定或優先給付額，僅此二種必填|

- `(designation_id)` → `beneficiary_designations(designation_id)`
- `(beneficiary_id)` → `parties(party_id)`

<a id="tbl-beneficiary_designation_evidence"></a>

#### `beneficiary_designation_evidence`　指定受益人憑證

一列代表一指定版本引用的一份證據。追加。PK `(designation_id, evidence_id)`

|欄位及鍵|型別|必填|說明及必要性|
|---|---|---|---|
|`designation_id` PK, FK|`uuid`|是|完整指定版本鍵，分配時無適用版本才留空|
|`evidence_id` PK, FK|`uuid`|是|憑證鍵，供複數文件佐證|

- `(designation_id)` → `beneficiary_designations(designation_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="dict-4a"></a>

### 4a　條款適用、承保效期與金額

<a id="tbl-clauses"></a>

#### `clauses`　保險條款

同一條款各版共用的識別。

追加。PK `(clause_id)`UK `(clause_scheme, clause_code)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`clause_id`|`uuid`|是|條款識別鍵，串接不同版次|
|`clause_scheme`|`text`|是|代碼表識別|
|`clause_code`|`text`|是|條款代碼，供條款目錄比對|
|`clause_name`|`text`|是|條款名稱，供業務辨識|


<a id="tbl-clause_versions"></a>

#### `clause_versions`　保險條款版本

每次條文修訂固定一份條款原件。

追加。PK `(clause_version_id)`UK `(clause_id, version_code)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`clause_version_id`|`uuid`|是|條款版本鍵，固定所依條文|
|`clause_id`|`uuid`|是|條款識別鍵，串接不同版次|
|`version_code`|`text`|是|條款版次，區別同條款的修訂|
|`document_id`|`uuid`|是|條款原件鍵，回查完整條文|

- `(clause_id)` → `clauses` 保險條款
- `(document_id)` → `evidence_records` 來源憑據

<a id="tbl-clause_benefits"></a>

#### `clause_benefits`　條款給付項目

一版條款可以定義多種給付，除外條款可以沒有給付。

追加。PK `(clause_version_id, benefit_scheme, benefit_version, benefit_code)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`clause_version_id`|`uuid`|是|條款版本鍵，固定所依條文|
|`benefit_scheme`|`text`|是|代碼表識別|
|`benefit_version`|`text`|是|代碼表版本|
|`benefit_code`|`text`|是|給付種類，核對條款和實際投保項目|

- `(clause_version_id)` → `clause_versions` 保險條款版本
- `(benefit_scheme, benefit_version, benefit_code)` → `benefit_types` 給付種類

<a id="tbl-coverage_clauses"></a>

#### `coverage_clauses`　承保項目適用條款

個別投保項目採用某版條款的效期及憑據。

追加。PK `(coverage_clause_id)`UK `(coverage_id, clause_version_id, valid_from, recorded_at)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`coverage_clause_id`|`uuid`|是|條款適用紀錄鍵，保留所採用版本與期間|
|`coverage_id`|`uuid`|是|承保項目鍵，跨期追蹤同一投保項目|
|`clause_version_id`|`uuid`|是|條款版本鍵，固定所依條文|
|`valid_from`|`date`|是|生效起日，含當日|
|`valid_until`|`date`|否|保障截止界線，不含當日，未定時留空|
|`recorded_at`|`timestamptz`|是|登錄時間，區分追溯異動與當時已知內容|
|`evidence_id`|`uuid`|是|約定憑據鍵，回查投保或批改原件|

- `(coverage_id)` → `policy_coverages` 承保項目
- `(clause_version_id)` → `clause_versions` 保險條款版本
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-coverage_terms"></a>

#### `coverage_terms`　承保條件歷程

同一範圍下的一組承保條件，允許無定額的保障。

追加。PK `(coverage_term_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`coverage_term_id`|`uuid`|是|承保條件鍵，固定當期金額集合|
|`coverage_id`|`uuid`|是|承保項目鍵，跨期追蹤同一投保項目|
|`clause_id`|`uuid`|否|限定特定條款，留空時共用|
|`subject_id`|`uuid`|否|限定特定承保對象，留空時適用全項|
|`benefit_ref`|`text`|否|限定給付項次，留空時不限項次|
|`valid_from`|`date`|是|生效起日，含當日|
|`valid_until`|`date`|否|保障截止界線，不含當日，未定時留空|
|`recorded_at`|`timestamptz`|是|登錄時間，區分追溯異動與當時已知內容|
|`evidence_id`|`uuid`|是|約定憑據鍵，回查投保或批改原件|

- `(coverage_id)` → `policy_coverages` 承保項目
- `(clause_id)` → `clauses` 保險條款
- `(coverage_id, subject_id)` → `coverage_subjects` 承保對象
- `(coverage_id, benefit_ref)` → `coverage_benefits` 保險給付項目
- `(coverage_id, benefit_ref, subject_id)` → `benefit_subjects` 給付適用對象
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-coverage_amounts"></a>

#### `coverage_amounts`　承保金額

同一條件下每類約定金額一列。

追加。PK `(coverage_term_id, amount_type)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`coverage_term_id`|`uuid`|是|承保條件鍵，固定當期金額集合|
|`amount_type`|`text`|是|金額類別，區分保額、日額、限額或自負額|
|`amount`|`numeric(22,4)`|是|約定金額，還原該期理算基礎|
|`currency_code`|`text`|是|幣別，避免不同貨幣直接加總|

- `(coverage_term_id)` → `coverage_terms` 承保條件歷程

<a id="dict-4b"></a>

### 4b　契約期間與承保對象效力

<a id="tbl-policy_periods"></a>

#### `policy_periods`　保險契約期間

契約週年、續保、繳費約定與個別對象的效力分開記錄。

追加。PK `(period_id)`UK `(policy_id, valid_from, recorded_at)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`period_id`|`uuid`|是|契約期間鍵|
|`policy_id`|`uuid`|是|保單識別鍵|
|`anniversary_on`|`date`|是|週年起算基準，批改時保留原基準|
|`valid_from`|`date`|是|起日，含當日|
|`valid_until`|`date`|否|迄日，不含當日|
|`recorded_at`|`timestamptz`|是|登錄時間，還原當時已知內容|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(policy_id)` → `policies` 保單
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-coverage_periods"></a>

#### `coverage_periods`　承保期間

契約週年、續保、繳費約定與個別對象的效力分開記錄。

追加。PK `(span_id)`UK `(coverage_id, valid_from, recorded_at)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`span_id`|`uuid`|是|承保期間鍵|
|`coverage_id`|`uuid`|是|承保項目鍵，區分同商品的不同投保項次|
|`period_id`|`uuid`|是|對應契約期間|
|`span_kind`|`text`|是|區分首次承保、續保及展期|
|`valid_from`|`date`|是|起日，含當日|
|`valid_until`|`date`|否|迄日，不含當日|
|`recorded_at`|`timestamptz`|是|登錄時間，還原當時已知內容|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(coverage_id)` → `policy_coverages` 承保項目
- `(period_id)` → `policy_periods` 保險契約期間
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-premium_payment_terms"></a>

#### `premium_payment_terms`　保費繳付約定

契約週年、續保、繳費約定與個別對象的效力分開記錄。

追加。PK `(schedule_id)`UK `(coverage_id, valid_from, recorded_at)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`schedule_id`|`uuid`|是|繳費約定鍵|
|`coverage_id`|`uuid`|是|承保項目鍵，區分同商品的不同投保項次|
|`payment_until`|`date`|否|繳費期滿界線，區分繳費中與期滿|
|`payment_mode`|`text`|是|繳費方式，含減額繳清|
|`valid_from`|`date`|是|起日，含當日|
|`valid_until`|`date`|否|迄日，不含當日|
|`recorded_at`|`timestamptz`|是|登錄時間，還原當時已知內容|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(coverage_id)` → `policy_coverages` 承保項目
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-contract_value_records"></a>

#### `contract_value_records`　契約價值紀錄

契約週年、續保、繳費約定與個別對象的效力分開記錄。

追加。PK `(measure_id)`UK `(coverage_id, measure_kind, as_of_on, recorded_at)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`measure_id`|`uuid`|是|契約價值紀錄鍵|
|`coverage_id`|`uuid`|是|承保項目鍵，區分同商品的不同投保項次|
|`measure_kind`|`text`|是|區分年繳保費總和、標準費率及準備金|
|`as_of_on`|`date`|是|價值評估基準日|
|`recorded_at`|`timestamptz`|是|登錄時點，保留更正歷程|
|`quantity`|`numeric(22,4)`|是|適用價值或費率|
|`unit_scheme`|`text`|是|代碼表識別|
|`unit_code`|`text`|是|幣別或比率單位|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(coverage_id)` → `policy_coverages` 承保項目
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-coverage_subject_effectivity"></a>

#### `coverage_subject_effectivity`　承保對象效力歷程

契約週年、續保、繳費約定與個別對象的效力分開記錄。

追加。PK `(coverage_id, subject_id, effective_on, recorded_at)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`coverage_id`|`uuid`|是|承保項目鍵|
|`subject_id`|`uuid`|是|承保對象鍵，允許個別終止|
|`effective_on`|`date`|是|契約當地生效日|
|`effective_time`|`time`|否|已知時記錄日內生效時間|
|`recorded_at`|`timestamptz`|是|異動登錄時點|
|`status_code`|`text`|是|有效、停效或終止|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(evidence_id)` → `evidence_records` 來源憑據
- `(coverage_id, subject_id)` → `coverage_subjects` 承保對象

<a id="dict-4c"></a>

### 4c　計畫版本與投保選擇

<a id="tbl-benefit_plans"></a>

#### `benefit_plans`　給付計畫

計畫定義標準條件。保戶選擇及投保單位沿用承保條件的範圍與期間。

追加。PK `(plan_id)`UK `(plan_scheme, plan_code)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`plan_id`|`uuid`|是|給付計畫鍵|
|`plan_scheme`|`text`|是|代碼表識別|
|`plan_code`|`text`|是|商品目錄內唯一計畫代碼|


<a id="tbl-benefit_plan_versions"></a>

#### `benefit_plan_versions`　給付計畫版本

計畫定義標準條件。保戶選擇及投保單位沿用承保條件的範圍與期間。

追加。PK `(plan_version_id)`UK `(plan_id, version_code)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`plan_version_id`|`uuid`|是|計畫版本鍵|
|`plan_id`|`uuid`|是|給付計畫鍵|
|`version_code`|`text`|是|同一計畫的修訂版次|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(plan_id)` → `benefit_plans` 給付計畫
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-plan_benefit_terms"></a>

#### `plan_benefit_terms`　計畫給付條件

計畫定義標準條件。保戶選擇及投保單位沿用承保條件的範圍與期間。

追加。PK `(plan_version_id, scope_code, term_code)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`plan_version_id`|`uuid`|是|計畫版本鍵|
|`scope_code`|`text`|是|全計畫或特定給付範圍|
|`term_code`|`text`|是|條件代碼，區別限額、自負額與比例|
|`quantity`|`numeric(22,4)`|是|約定數值|
|`unit_scheme`|`text`|是|代碼表識別|
|`unit_code`|`text`|是|幣別、次數、日數或比例單位|

- `(plan_version_id)` → `benefit_plan_versions` 給付計畫版本

<a id="tbl-coverage_plan_selections"></a>

#### `coverage_plan_selections`　承保計畫選擇歷程

計畫定義標準條件。保戶選擇及投保單位沿用承保條件的範圍與期間。

追加。PK `(coverage_term_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`coverage_term_id`|`uuid`|是|承保條件鍵，決定適用範圍及效期|
|`plan_version_id`|`uuid`|是|實際選用計畫版本|
|`units`|`numeric(22,4)`|是|投保單位數，供按單位給付換算|

- `(coverage_term_id)` → `coverage_terms` 承保條件歷程
- `(plan_version_id)` → `benefit_plan_versions` 給付計畫版本

<a id="dict-5"></a>

### 5　團險與方案

<a id="tbl-group_coverage_units"></a>

#### `group_coverage_units`　團險承保單位

一項保障適用的一個團體單位

追加。PK `(coverage_id, unit_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`coverage_id` PK FK|`uuid`|是|承保項目鍵|定位承保項目與適用條款|
|`unit_id` PK FK|`uuid`|是|承保單位|限定哪些單位的成員可適用|
|`plan_ref`|`text`|是|單位方案參照|同一保障按單位選用對應給付方案與保額規則|

- `(coverage_id)` → `policy_coverages(coverage_id)`
- `(unit_id)` → `organization_units(unit_id)`

<a id="tbl-group_enrollments"></a>

#### `group_enrollments`　團險加退保

一名被保險人在一項團體保障下的一段加保版本

追加。PK `(enrollment_id)`　UK `(coverage_id, insured_id, member_id, valid_from, recorded_at)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`enrollment_id` PK|`uuid`|是|加保版本鍵|固定引用核賠時採認的投保名冊|
|`coverage_id` FK UK|`uuid`|是|承保項目鍵|區分同人不同主附約的保障期間|
|`insured_id` FK UK|`uuid`|是|被保險人|區別實際被保險人與提供資格的員工|
|`member_id` FK UK|`uuid`|是|資格成員|眷屬可經由另一位成員取得資格|
|`valid_from` UK|`date`|是|加保日|確定保障起點|
|`recorded_at` UK|`timestamptz`|是|登錄時間|區分追溯加退保與原先認知|
|`valid_until`|`date`|否|退保首日|核對保障是否已終止|

- `(coverage_id)` → `policy_coverages(coverage_id)`
- `(insured_id)` → `persons(party_id)`
- `(member_id)` → `persons(party_id)`

<a id="tbl-enrollment_evidence"></a>

#### `enrollment_evidence`　加退保憑據

一筆加保版本所採用的一份來源文件

追加。PK `(enrollment_id, evidence_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`enrollment_id` PK FK|`uuid`|是|加保版本鍵|分開原名冊與更正名冊的佐證|
|`evidence_id` PK FK|`uuid`|是|憑據鍵|同一份名冊可供多位成員引用|

- `(enrollment_id)` → `group_enrollments(enrollment_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-plan_benefits"></a>

#### `plan_benefits`　團險方案給付

團險方案內實際開放的給付

追加。PK `(plan_ref, coverage_id, benefit_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`plan_ref` PK|`text`|是|方案版本|區分單位及職等適用方案|
|`coverage_id` PK FK|`uuid`|是|承保項目鍵|限定該方案使用的實際投保項次|
|`benefit_ref` PK FK|`text`|是|給付項次|辨別同方案內的保障差異|

- `(coverage_id, benefit_ref)` → `coverage_benefits(coverage_id, benefit_ref)`

<a id="dict-5h1"></a>

### 5h1　財物版本明細 1

BR-54　版本內容與現況共用欄位語意，異動鍵固定各次紀錄。

<a id="tbl-h_risk_objects"></a>

#### `h_risk_objects`　實體財物歷程

保存 risk_objects 每次完整事實。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`object_id`|`uuid`|是|財物鍵|—|
|`object_kind`|`text`|是|財物類別|—|
|`object_ref`|`text`|是|類別內的財物識別|—|

<a id="dict-5p"></a>

### 5p　條款給付約束

<a id="tbl-award_requirements"></a>

#### `award_requirements`　條款給付約束

每個給付規則版本的給付與採信要求。只追加。候選鍵 `(rule_version_id)`，首組為 PK。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`rule_version_id` PK, FK|`uuid`|是|規則版鍵，適用特定條款與給付|
|`death_basis` |`text`|是|死亡採信要求，決定應附事實|
|`amount_mode` |`text`|是|上限形式，決定金額核對路徑|
|`amount_type` |`text`|否|契約金額種類，倍率模式必填|
|`maximum_factor` |`numeric`|否|倍率模式必填，限小數 6 位|
|`cap_scale`|`integer`|是|契約上限取整位數 0 至 4，預設 4|
|`basis_ref` |`text`|是|條款段落或準則識別，追溯上限依據|

- `(rule_version_id)` → `benefit_rules(rule_version_id)`

<a id="dict-6"></a>

### 6　給付規則與判準

<a id="tbl-calculation_rule_versions"></a>

#### `calculation_rule_versions`　理算規則版本

一項給付規則的不可變版本

追加。PK `(rule_version_id)`　UK `(rule_scheme, rule_code, version_code)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`rule_version_id` PK|`uuid`|是|規則版本鍵|定位公式與條款的確切版本|
|`rule_scheme` UK|`text`|是|代碼表識別|界定碼值適用範圍|
|`rule_code` UK|`text`|是|規則碼|區分不同契約判斷及理算方式|
|`version_code` UK|`text`|是|規則版次|同一規則可有追溯修訂|
|`valid_from`|`date`|是|生效首日|按事故事實或到期日選版|
|`valid_until`|`date`|否|失效首日|界定舊制截止點|
|`recorded_at`|`timestamptz`|是|登錄時點|重演時排除事後發布的版本|
|`artifact_ref`|`text`|是|規則原件參照|回查不可變公式、取整及限額條件|

<a id="tbl-benefit_rules"></a>

#### `benefit_rules`　保險給付規則

商品層共用定義，首次理算後凍結該版本。追加。PK `(rule_version_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`rule_version_id`|`uuid`|是|規則版本鍵，跨投保項次共用|
|`product_ref`|`text`|是|商品代碼，與承保項目核對|
|`clause_version_id`|`uuid`|是|主給付條款的不可變版本|
|`benefit_scheme`|`text`|是|代碼表識別|
|`benefit_version`|`text`|是|代碼表版本|
|`benefit_code`|`text`|是|該條款的給付種類|
|`expense_limited`|`boolean`|是|限定純實支時為真，禁止超過認列費用|

- `(rule_version_id)` → `calculation_rule_versions` 理算規則版本 的 `(rule_version_id)`
- `(clause_version_id,benefit_scheme, benefit_version, benefit_code)` → `clause_benefits` 條款給付項目 的 `(clause_version_id,benefit_scheme, benefit_version, benefit_code)`

<a id="tbl-rule_modifiers"></a>

#### `rule_modifiers`　規則包修改條款

商品層共用定義，首次理算後凍結該版本。追加。PK `(rule_version_id,modifier_clause_version_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`rule_version_id`|`uuid`|是|給付規則版本鍵|
|`modifier_clause_version_id`|`uuid`|是|應套用的修改條款版本，跨保單重用|

- `(rule_version_id)` → `benefit_rules` 保險給付規則 的 `(rule_version_id)`
- `(modifier_clause_version_id)` → `clause_versions` 保險條款版本 的 `(clause_version_id)`

<a id="tbl-benefit_criteria"></a>

#### `benefit_criteria`　給付要件

商品層共用定義，首次理算後凍結該版本。追加。PK `(rule_version_id,criterion_ref)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`rule_version_id`|`uuid`|是|給付規則版本鍵|
|`criterion_ref`|`text`|是|必要判準及版本，核對逐項認定|

- `(rule_version_id)` → `benefit_rules` 保險給付規則 的 `(rule_version_id)`

<a id="tbl-criterion_outcomes"></a>

#### `criterion_outcomes`　判準允許結果

此判準允許的一個結果

|欄位|型別|必填|必要性|
|---|---|---|---|
|`criterion_ref`|text|是|不可變的條款判準版本|
|`result_code`|text|是|分類或符合性代碼|
|`result_name`|text|是|顯示名稱，可重複，禁止用於判斷或關聯|

<a id="tbl-benefit_coordination_rules"></a>

#### `benefit_coordination_rules`　給付項目協調規則

商品層共用定義，首次理算後凍結該版本。追加。PK `(rule_version_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`rule_version_id`|`uuid`|是|目標商品給付規則版本|
|`mode_code`|`text`|是|差額、擇高、互斥或終止的判斷方式|

- `(rule_version_id)` → `benefit_rules` 保險給付規則 的 `(rule_version_id)`

<a id="tbl-benefit_dependencies"></a>

#### `benefit_dependencies`　給付項目間的扣抵與互斥

契約層明確記錄哪兩個實際項次協調。追加。PK `(coverage_id,benefit_ref,rule_version_id,source_coverage_id,source_benefit_ref)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`coverage_id`|`uuid`|是|目標實際承保項目|
|`benefit_ref`|`text`|是|目標契約給付項次|
|`rule_version_id`|`uuid`|是|該項採用的共用協調規則版本|
|`source_coverage_id`|`uuid`|是|同保單的來源承保項目|
|`source_benefit_ref`|`text`|是|實際扣抵來源給付項次|

- `(coverage_id,benefit_ref)` → `coverage_benefits` 保險給付項目 的 `(coverage_id,benefit_ref)`
- `(rule_version_id)` → `benefit_coordination_rules` 給付項目協調規則 的 `(rule_version_id)`
- `(source_coverage_id,source_benefit_ref)` → `coverage_benefits` 保險給付項目 的 `(coverage_id,benefit_ref)`

<a id="tbl-benefit_deadline_rules"></a>

#### `benefit_deadline_rules`　給付期限規則

給付項目可採的時限及利息規則

|欄位|型別|必填|必要性|
|---|---|---|---|
|`coverage_id`|uuid|是|承保項目鍵|
|`benefit_ref`|text|是|保障內給付項次|
|`rule_ref`|text|是|含法域、適用日曆、利率表與捨入方式的不可變版本|

<a id="tbl-required_reviews"></a>

#### `required_reviews`　必要覆核

規則包要求的一個審查關卡

追加。PK `(rule_version_id, stage_code)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`rule_version_id` PK FK|`uuid`|是|規則包|固定本版強制流程|
|`stage_code` PK|`text`|是|關卡碼|對應審查歷程並要求完成|

- `(rule_version_id)` → `calculation_rule_versions(rule_version_id)`

<a id="dict-6d"></a>

### 6d　自負額約定與共用範圍

BR-37　按保單、約定及實際累計範圍建立一個金額帳戶。

<a id="tbl-deductible_accounts"></a>

#### `deductible_accounts`　自負額帳戶

每一累計範圍一列，避免同一約定重複扣抵。 僅新增。鍵 (deductible_id)、(policy_id, scope_key)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`deductible_id`|`uuid`|是|帳戶鍵供跨案件共用|—|
|`policy_id`|`uuid`|是|限制同一保單|policies.policy_id|
|`scope_key`|`text`|是|約定版本與適用對象及期間的穩定來源鍵|—|
|`basis_code`|`text`|是|辨識每事故或年度等適用基礎|—|
|`valid_from`|`date`|是|起日含|—|
|`valid_until`|`date`|是|迄日不含|—|
|`currency_code`|`text`|是|扣抵幣別|—|
|`ceiling`|`numeric(22,4)`|是|本範圍最高自負金額|—|

<a id="tbl-deductible_terms"></a>

#### `deductible_terms`　共用自負額適用約定

每個帳戶和適用的承保條件一列，允許多保障共用。 僅新增。鍵 (deductible_id, coverage_term_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`deductible_id`|`uuid`|是|指定累計帳戶|deductible_accounts.deductible_id|
|`coverage_term_id`|`uuid`|是|辨認條款適用範圍及憑據|coverage_terms.coverage_term_id|

<a id="dict-6p"></a>

### 6p　必要產險事實

BR-46　商品給付規則在首次使用前明列必備事實。

<a id="tbl-pc_rule_requirements"></a>

#### `pc_rule_requirements`　產險事實要求

每版規則的必要事實種類一列，不需要時明列NONE。 僅新增。鍵 (rule_version_id, fact_kind)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`rule_version_id`|`uuid`|是|所屬商品給付規則|benefit_rules.rule_version_id|
|`fact_kind`|`text`|是|決定理算必備資料範圍|—|

<a id="dict-6r"></a>

### 6r　規則需要的資料

BR-57　按給付規則版本先定義所需的事實類別。

<a id="tbl-rule_fact_inputs"></a>

#### `rule_fact_inputs`　規則事實需求

每個規則版本逐類指定是否允許缺件或排除。 僅新增。鍵 (rule_version_id, entity_name)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`rule_version_id`|`uuid`|是|固定商品規則|benefit_rules.rule_version_id|
|`entity_name`|`text`|是|現況表名對應具型別歷程|—|
|`allow_absence`|`boolean`|是|允許記缺件或排除|—|

<a id="dict-7"></a>

### 7　限額設定

<a id="tbl-limit_programs"></a>

#### `limit_programs`　限額制度

一種契約額度規則

追加。PK `(program_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`program_ref` PK|`text`|是|規則版本|讓跨險種或跨契約共用同一額度制度|
|`scope_kind`|`text`|是|歸屬種類|區分個人、標的、家庭、保單、團體或每次事故等|
|`unit_code`|`text`|是|耗用單位|金額、日、次數或其他約定單位|
|`currency_code`|`text`|否|幣別|金額額度限定相同理賠幣|
|`mode_code`|`text`|是|核對方式|NET|

<a id="tbl-limit_scopes"></a>

#### `limit_scopes`　限額歸屬範圍

一個實際共享額度的對象集合

追加。PK `(scope_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`scope_ref` PK|`text`|是|範圍鍵|同戶或同團體跨案件持續共用|
|`scope_kind`|`text`|是|對象類別|驗證與額度制度相容|
|`party_id` FK|`uuid`|否|對象|個人或組織時核實所屬|
|`incident_id` FK|`uuid`|否|事故鍵|按事故共用時限定事件|
|`subject_id` FK|`uuid`|否|標的鍵|限定實際承保物或人|

- `(party_id)` → `parties(party_id)`
- `(incident_id)` → `incidents(incident_id)`
- `(subject_id)` → `insured_subjects(subject_id)`

<a id="tbl-limit_accounts"></a>

#### `limit_accounts`　限額帳戶

同一制度、共享對象與期間的實際額度

追加。PK `(account_ref)`　UK `(program_ref, scope_ref, valid_from)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`account_ref` PK|`text`|是|額度交易帳號|讓歷次耗用有固定歸屬|
|`program_ref` FK UK|`text`|是|制度鍵|決定耗用單位及核對方式|
|`scope_ref` FK UK|`text`|是|範圍鍵|防止多位團員互扣|
|`valid_from` UK|`date`|是|起日|辨別年度或條款週期|
|`valid_until`|`date`|是|迄日不含|隔離續期重置|
|`ceiling`|`numeric(22,4)`|是|上限|按制度單位檢查總耗用|

- `(program_ref)` → `limit_programs(program_ref)`
- `(scope_ref)` → `limit_scopes(scope_ref)`

<a id="tbl-coverage_limits"></a>

#### `coverage_limits`　給付適用限額

契約給付適用的額度制度

追加。PK `(coverage_id, benefit_ref, program_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`coverage_id` PK FK|`uuid`|是|承保項目鍵|區分險種|
|`benefit_ref` PK FK|`text`|是|項次|不同給付可共同受限|
|`program_ref` PK FK|`text`|是|制度鍵|一次給付可同受多種限制|

- `(program_ref)` → `limit_programs(program_ref)`
- `(coverage_id, benefit_ref)` → `coverage_benefits(coverage_id, benefit_ref)`

<a id="dict-8"></a>

### 8　受理與分案

<a id="tbl-claim_submissions"></a>

#### `claim_submissions`　理賠申請

理賠申請，一次收件可包含多項請求

現況由 [`h_claim_submissions`](#tbl-h_claim_submissions) 投影，只許直接遞增更新鎖。PK `(submission_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`submission_id` PK|`uuid`|是|送件鍵|串起同一份申請的所有項目|
|`received_at`|`timestamptz`|是|收件時間|確定處理期限起點|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

<a id="tbl-submission_items"></a>

#### `submission_items`　理賠請求項目

理賠請求項目，記錄申請人主張的單項請求

現況由 [`h_submission_items`](#tbl-h_submission_items) 投影，只許直接遞增更新鎖。PK `(item_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`item_id` PK|`uuid`|是|理賠請求項目鍵|同類給付可分次或分人提出|
|`submission_id` FK|`uuid`|是|送件鍵|還原原件包含哪些項目|
|`request_scheme`|`text`|否|代碼表識別|界定碼值適用範圍|
|`request_version`|`text`|否|代碼表版本|區分相同碼值的不同版本|
|`request_code`|`text`|否|申請分類|原件僅敘述事故時可待查，不推定契約項目|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

- `(submission_id)` → `claim_submissions(submission_id)`

<a id="tbl-item_parties"></a>

#### `item_parties`　請求項目關係人

某項申請的一名關係人及其角色

由 [`h_item_parties`](#tbl-h_item_parties) 投影，承辦人僅能追加建立或撤銷事件。PK `(item_id, party_id, role_scheme, role_code)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`item_id` PK FK|`uuid`|是|理賠請求項目鍵|同一送件各項當事人可不同|
|`party_id` PK FK|`uuid`|是|當事人|確認實際申請或代理主體|
|`role_scheme` PK|`text`|是|代碼表識別|界定碼值適用範圍|
|`role_code` PK|`text`|是|申請角色|區分申請人、代理人等法律身分|

- `(item_id)` → `submission_items(item_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-item_evidence"></a>

#### `item_evidence`　請求項目憑據

一筆理賠請求項目引用的一份憑據

由 [`h_item_evidence`](#tbl-h_item_evidence) 投影，承辦人僅能追加建立或撤銷事件。PK `(item_id, evidence_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`item_id` PK FK|`uuid`|是|理賠請求項目鍵|同份送件中只有部分項目可能附有此件|
|`evidence_id` PK FK|`uuid`|是|憑據鍵|申請人檢附的原件|

- `(item_id)` → `submission_items(item_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-policy_claims"></a>

#### `policy_claims`　理賠案件

按保單受理，可含多個承保項目。

可更新，須比對更新鎖。PK `(claim_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`claim_id`|`uuid`|是|案件鍵，同張保單可多次受理|
|`policy_id`|`uuid`|是|保單識別鍵，跨批改串接同一保單|
|`currency_code`|`text`|是|幣別，避免不同貨幣直接加總|
|`lock_version`|`bigint`|是|更新鎖版次，避免並行更新互相覆蓋|

- `(policy_id)` → `policies` 保單

<a id="tbl-claim_item_assignments"></a>

#### `claim_item_assignments`　請求項目分案

一案對一次理賠請求項目的分派

追加。PK `(claim_id, item_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`claim_id` PK FK|`uuid`|是|案件鍵|允許同一請求分送不同保單|
|`item_id` PK FK|`uuid`|是|理賠請求項目鍵|未開始比對前即可找出漏件|
|`assigned_at`|`timestamptz`|是|分派時間|界定待辦與比對的先後|

- `(claim_id)` → `policy_claims(claim_id)`
- `(item_id)` → `submission_items(item_id)`

<a id="tbl-claim_links"></a>

#### `claim_links`　案件關聯

兩個案件間的業務關係

追加。PK `(claim_id, related_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`claim_id` PK FK|`uuid`|是|原案|保留撤轉前來源|
|`related_id` PK FK|`uuid`|是|目的案|分拆、合併或批改後重開後追溯|
|`link_code`|`text`|是|關係|辨別拆、併及接續|

- `(claim_id)` → `policy_claims(claim_id)`
- `(related_id)` → `policy_claims(claim_id)`

<a id="tbl-claim_identities"></a>

#### `claim_identities`　案件採用身分查證

一案採用的一次身分查證裁定

追加。PK `(claim_id, identity_entry_id, reviewed_at)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`claim_id` PK FK|`uuid`|是|案件鍵|不同案件可採用不同覆核|
|`identity_entry_id` PK FK|`uuid`|是|申報鍵|定位同號候選的原始申報|
|`reviewed_at` PK FK|`timestamptz`|是|覆核時點|固定實際使用的身分查證版本|

- `(claim_id)` → `policy_claims(claim_id)`
- `(identity_entry_id, reviewed_at)` → `identity_reviews(identity_entry_id, reviewed_at)`

<a id="tbl-claim_targets"></a>

#### `claim_targets`　案件比對對象

一案納入保障比對的一個對象

追加。PK `(claim_id, subject_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`claim_id` PK FK|`uuid`|是|案件鍵|限定保單|
|`subject_id` PK FK|`uuid`|是|標的鍵|找出已投保卻未建立審理單元的給付|

- `(claim_id)` → `policy_claims(claim_id)`
- `(subject_id)` → `insured_subjects(subject_id)`

<a id="tbl-claim_events"></a>

#### `claim_events`　案件狀態異動

案件的一次狀態轉移

追加。PK `(claim_id, event_no)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`claim_id` PK FK|`uuid`|是|管理對象|隔離各自的生命週期|
|`event_no` PK|`integer`|是|事件序號|按提交順序還原狀態|
|`state_code`|`text`|是|轉入狀態|記錄當次處理結果|
|`occurred_at`|`timestamptz`|是|發生時間|核對處理時限|
|`actor_ref`|`text`|是|執行者|追溯轉換責任|
|`reason_code`|`text`|否|原因|撤回、拒絕、重啟或失敗時說明依據|

- `(claim_id)` → `policy_claims(claim_id)`

<a id="dict-8n"></a>

### 8n　公司案號與子案

BR-41　公司案號依發號範圍唯一，子案號只在父案內唯一。

<a id="tbl-claim_numbers"></a>

#### `claim_numbers`　公司案號

一案在同一發號範圍最多一個正式案號，內部鍵另存。 僅新增。鍵 (claim_id, issuer_scope)、(issuer_scope, claim_no)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`claim_id`|`uuid`|是|對應內部案件|policy_claims.claim_id|
|`issuer_scope`|`text`|是|公司及發號範圍|—|
|`claim_no`|`text`|是|保留原業務號及前置零|—|

<a id="tbl-claim_children"></a>

#### `claim_children`　案件父子關係

每個子案一個直接父案，不與分拆及轉案事件混用。 僅新增。鍵 (child_id)、(parent_id, subclaim_no)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`child_id`|`uuid`|是|子案|policy_claims.claim_id|
|`parent_id`|`uuid`|是|所屬父案|policy_claims.claim_id|
|`subclaim_no`|`text`|是|父案內的子案號|—|

<a id="dict-9"></a>

### 9　事故與成因

<a id="tbl-incidents"></a>

#### `incidents`　申報事故

申報事故，可涉及多人及多項財物

現況由 [`h_incidents`](#tbl-h_incidents) 投影，只許直接遞增更新鎖。PK `(incident_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`incident_id` PK|`uuid`|是|事故鍵|同日同地仍可發生不同事故|
|`reported_on_date`|`date`|是|首報所載事件日|判斷適用的承保期間|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

<a id="tbl-incident_parties"></a>

#### `incident_parties`　事故關係人

一個主體參與一次事故

現況由 [`h_incident_parties`](#tbl-h_incident_parties) 投影，只許直接遞增更新鎖。PK `(incident_party_id)`　UK `(incident_id, party_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`incident_party_id` PK|`uuid`|是|事故關係人鍵|讓醫療、身故及損失精確指向事件內的特定主體|
|`incident_id` FK UK|`uuid`|是|事故鍵|同一次事故可涉及多位當事人|
|`party_id` FK UK|`uuid`|是|主體鍵|允許自然人及組織以同一鍵參與|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

- `(incident_id)` → `incidents(incident_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-incident_roles"></a>

#### `incident_roles`　事故角色

一名事故關係人所具的一項角色

由 [`h_incident_roles`](#tbl-h_incident_roles) 投影，承辦人僅能追加建立或撤銷事件。PK `(incident_party_id, role_scheme, role_code)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`incident_party_id` PK FK|`uuid`|是|事故關係人鍵|限定角色所屬的事故及主體|
|`role_scheme` PK|`text`|是|代碼表識別|界定碼值適用範圍|
|`role_code` PK|`text`|是|事故角色|區分車主、駕駛、受害人、責任方及其他身分|

- `(incident_party_id)` → `incident_parties(incident_party_id)`

<a id="tbl-incident_categories"></a>

#### `incident_categories`　事故類別

一次事故具有的一項性質

由 [`h_incident_categories`](#tbl-h_incident_categories) 投影，承辦人僅能追加建立或撤銷事件。PK `(incident_id, category_scheme, category_version, category_code)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`incident_id` PK FK|`uuid`|是|事故鍵|同一事件可並列多種性質|
|`category_scheme` PK|`text`|是|代碼表識別|界定碼值適用範圍|
|`category_version` PK|`text`|是|代碼表版本|區分相同碼值的不同版本|
|`category_code` PK|`text`|是|性質碼|辨別身故、受傷等客觀事件|

- `(incident_id)` → `incidents(incident_id)`

<a id="tbl-item_incidents"></a>

#### `item_incidents`　請求項目與事故

理賠請求項目涵蓋的一次事故

由 [`h_item_incidents`](#tbl-h_item_incidents) 投影，承辦人僅能追加建立或撤銷事件。PK `(item_id, incident_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`item_id` PK FK|`uuid`|是|理賠請求項目鍵|一項給付可引用多起事實|
|`incident_id` PK FK|`uuid`|是|事故鍵|一次事故可用於多項請求|

- `(item_id)` → `submission_items(item_id)`
- `(incident_id)` → `incidents(incident_id)`

<a id="tbl-incident_links"></a>

#### `incident_links`　事故關聯

一個先行事件與後續事件的事實關係

由 [`h_incident_links`](#tbl-h_incident_links) 投影，承辦人僅能追加建立或撤銷事件。PK `(prior_id, subsequent_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`prior_id` PK FK|`uuid`|是|先行事件|定位原傷害或失蹤事件|
|`subsequent_id` PK FK|`uuid`|是|後續事件|連到後續失能或身故|

- `(prior_id)` → `incidents(incident_id)`
- `(subsequent_id)` → `incidents(incident_id)`

<a id="tbl-incident_revisions"></a>

#### `incident_revisions`　事故版本

一次事件發生日及原因的一次認定或更正

追加。PK `(revision_id)`　UK `(incident_id, recorded_at)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`revision_id` PK|`uuid`|是|認定鍵|鎖定理算當時採信的版本|
|`incident_id` FK UK|`uuid`|是|事件鍵|串起同一事件所有更正|
|`effective_on`|`date`|是|事實發生日|界定當時應適用的契約|
|`recorded_at` UK|`timestamptz`|是|入庫時點|排除當時尚未知悉的更正|

- `(incident_id)` → `incidents(incident_id)`

<a id="tbl-revision_causes"></a>

#### `revision_causes`　事故版本原因

事故版本採認的一個原因

追加。PK `(revision_id, cause_scheme, cause_version, cause_code)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`revision_id` PK FK|`uuid`|是|版本鍵|更正時不改寫舊原因|
|`cause_scheme` PK|`text`|是|代碼表識別|界定碼值適用範圍|
|`cause_version` PK|`text`|是|代碼表版本|區分相同碼值的不同版本|
|`cause_code` PK|`text`|是|原因碼|同一版可有多因|

- `(revision_id)` → `incident_revisions(revision_id)`

<a id="tbl-revision_evidence"></a>

#### `revision_evidence`　事故版本憑據

事故版本採用的一份憑據

追加。PK `(revision_id, evidence_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`revision_id` PK FK|`uuid`|是|認定鍵|鎖定該次判斷|
|`evidence_id` PK FK|`uuid`|是|原件鍵|同版可採多份來源|

- `(revision_id)` → `incident_revisions(revision_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="dict-9p"></a>

### 9p　產險事實、標的與巨災

BR-38　憑據可支持多項事實。關係異動依生效時點及當時已知版本還原。

<a id="tbl-pc_facts"></a>

#### `pc_facts`　產險事實紀錄

每次採集或更正一列，供多份憑據與理算共同引用。 僅新增。鍵 (fact_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`fact_id`|`uuid`|是|不可重用的事實鍵|—|
|`recorded_at`|`timestamptz`|是|本次取得時間供歷史回放|—|

<a id="tbl-pc_fact_evidence"></a>

#### `pc_fact_evidence`　產險事實憑據

每份支持事實的來源一列。 僅新增。鍵 (fact_id, evidence_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`fact_id`|`uuid`|是|被證明事實|pc_facts.fact_id|
|`evidence_id`|`uuid`|是|指定原件版本|evidence_records.evidence_id|

<a id="tbl-object_positions"></a>

#### `object_positions`　標的所在位置沿革

每次位置變動或補正一列。 僅新增。鍵 (fact_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`fact_id`|`uuid`|是|異動與來源|pc_facts.fact_id|
|`object_id`|`uuid`|是|移動的物件|risk_objects.object_id|
|`effective_at`|`timestamptz`|是|實際生效時點|—|
|`location_ref`|`text`|否|外部地點版本鍵，空值表示解除位置|geographic_locations.location_ref|

<a id="tbl-object_components"></a>

#### `object_components`　標的組成沿革

每次變更直接上層物件一列。 僅新增。鍵 (fact_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`fact_id`|`uuid`|是|組成異動|pc_facts.fact_id|
|`object_id`|`uuid`|是|組件鍵|risk_objects.object_id|
|`effective_at`|`timestamptz`|是|組合生效時點|—|
|`parent_id`|`uuid`|否|上層物件，空值表示拆離|risk_objects.object_id|

<a id="tbl-catastrophes"></a>

#### `catastrophes`　巨災

每個跨案件災害一列，與條款歸併分開。 僅新增。鍵 (catastrophe_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`catastrophe_id`|`uuid`|是|跨事故共同識別|—|

<a id="tbl-catastrophe_codes"></a>

#### `catastrophe_codes`　巨災外部識別

各來源對巨災的識別各一列。 僅新增。鍵 (scheme_code, disaster_ref)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`scheme_code`|`text`|是|發號機構與編碼範圍|—|
|`disaster_ref`|`text`|是|來源災害編號|—|
|`catastrophe_id`|`uuid`|是|同一災害歸戶|catastrophes.catastrophe_id|

<a id="tbl-catastrophe_links"></a>

#### `catastrophe_links`　巨災事故歸屬

同一巨災與事故每次歸入或撤銷一列。 僅新增。鍵 (fact_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`fact_id`|`uuid`|是|歸屬及憑證|pc_facts.fact_id|
|`catastrophe_id`|`uuid`|是|災害鍵|catastrophes.catastrophe_id|
|`incident_id`|`uuid`|是|事故鍵|incidents.incident_id|
|`included`|`boolean`|是|是否仍歸入|—|

<a id="dict-9g"></a>

### 9g　地點與風險評估

BR-62　地址與地理區域分離。地點版本可由多項標的共用。

<a id="tbl-geographic_locations"></a>

#### `geographic_locations`　地理位置版本

外部資料依不可變版本鍵定位，允許無門牌區域。 僅新增。候選鍵 (location_ref)。

|欄位|型別|必填|用途與必要性|參照|
|---|---|---|---|---|
|`location_ref`|`text`|是|不可變區域鍵|—|
|`kind`|`text`|是|地理類別|—|
|`parent_ref`|`text`|否|上級區域版本|geographic_locations.location_ref|

<a id="tbl-location_addresses"></a>

#### `location_addresses`　地點地址

同一地點可指定多個郵遞地址版本。 僅新增。候選鍵 (location_ref, contact_id)。

|欄位|型別|必填|用途與必要性|參照|
|---|---|---|---|---|
|`location_ref`|`text`|是|地點版本|geographic_locations.location_ref|
|`contact_id`|`uuid`|是|郵遞端點版本|contact_points.contact_id|

<a id="tbl-place_assessments"></a>

#### `place_assessments`　場所風險評估

同一地點的不同風險及評估分列。 僅新增。候選鍵 (assessment_ref)。

|欄位|型別|必填|用途與必要性|參照|
|---|---|---|---|---|
|`assessment_ref`|`uuid`|是|評估版本鍵|—|
|`location_ref`|`text`|是|受評地點|geographic_locations.location_ref|
|`assessed_at`|`timestamptz`|是|評估時刻|—|
|`peril_scheme`|`text`|是|代碼表識別|界定碼值適用範圍|
|`peril_version`|`text`|是|代碼表版本|區分相同碼值的不同版本|
|`peril_code`|`text`|是|風險類別|—|
|`result_scheme`|`text`|是|代碼表識別|界定碼值適用範圍|
|`result_code`|`text`|是|風險結論|—|
|`evidence_id`|`uuid`|是|查勘來源版本|evidence_records.evidence_id|

<a id="tbl-run_place_assessments"></a>

#### `run_place_assessments`　理算採信場所評估

依採信位置事實指定該地點的評估版本。 僅新增。候選鍵 (run_id, fact_id, assessment_ref)。

|欄位|型別|必填|用途與必要性|參照|
|---|---|---|---|---|
|`run_id`|`uuid`|是|理算鍵|run_pc_facts.run_id|
|`fact_id`|`uuid`|是|採信位置事實|run_pc_facts.fact_id|
|`assessment_ref`|`uuid`|是|評估版本|place_assessments.assessment_ref|

<a id="dict-10"></a>

### 10　審理單元與派案

<a id="tbl-benefit_occurrences"></a>

#### `benefit_occurrences`　給付審理事由

給付審理事由，依條款須獨立審查的一次發生

追加。PK `(claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`claim_id` PK FK|`uuid`|是|案件鍵|分案後各自展開|
|`coverage_id` PK FK|`uuid`|是|承保項目鍵|同名項目可屬不同附約|
|`benefit_ref` PK FK|`text`|是|給付項次|明確指定給付條款|
|`subject_id` PK FK|`uuid`|是|標的鍵|區分受保對象|
|`occurrence_ref` PK|`text`|是|條款定義的發生鍵|依事故、住院、手術、損失、請求人或期別穩定編碼|
|`basis_id` FK|`uuid`|是|事實清單原件|回查分組依據及完整候選|

- `(claim_id)` → `policy_claims(claim_id)`
- `(basis_id)` → `evidence_records(evidence_id)`
- `(coverage_id, benefit_ref, subject_id)` → `benefit_subjects(coverage_id, benefit_ref, subject_id)`

<a id="tbl-claim_review_units"></a>

#### `claim_review_units`　理賠審理單元

理賠審理單元，可獨立核賠的申報事由與給付項目組合

現況由 [`h_claim_review_units`](#tbl-h_claim_review_units) 投影，只許直接遞增更新鎖。PK `(review_unit_id)`　UK `(claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`review_unit_id` PK|`uuid`|是|審理單元鍵|同一保障可分事件審定|
|`claim_id` FK UK|`uuid`|是|案件鍵|回查適用契約及幣別|
|`coverage_id` FK UK|`uuid`|是|承保項目鍵|與標的鍵合併參照保障承保清單|
|`subject_id` FK UK|`uuid`|是|適用標的|同一保障內定位本次請求審理的標的|
|`benefit_ref` FK UK|`text`|是|契約給付項次|同險種逐項審理且排除未投保項目|
|`occurrence_ref` FK UK|`text`|是|發生鍵|每一應審事實至多建立一次審理單元|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

- `(claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref)` → `benefit_occurrences(claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref)`

<a id="tbl-item_review_units"></a>

#### `item_review_units`　請求與審理單元

理賠請求項目與實際建立的審理單元的一個配對

由 [`h_item_review_units`](#tbl-h_item_review_units) 投影，承辦人僅能追加建立或撤銷事件。PK `(item_id, review_unit_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`item_id` PK FK|`uuid`|是|理賠請求項目鍵|可分送多張保單|
|`review_unit_id` PK FK|`uuid`|是|審理單元鍵|允許多個請求合併審查|

- `(item_id)` → `submission_items(item_id)`
- `(review_unit_id)` → `claim_review_units(review_unit_id)`

<a id="tbl-review_unit_claimants"></a>

#### `review_unit_claimants`　理賠請求人

理賠請求人，主張該審理單元請求權的當事人

由 [`h_review_unit_claimants`](#tbl-h_review_unit_claimants) 投影，承辦人僅能追加建立或撤銷事件。PK `(review_unit_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`review_unit_id` PK FK|`uuid`|是|審理單元鍵|按保障分辨同一人的不同請求|
|`party_id` FK|`uuid`|是|主張人|權利待查時也能受理，與核定受益人分開|

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-review_unit_incidents"></a>

#### `review_unit_incidents`　審理單元與事故

一項審理單元實際審查的一次事件

由 [`h_review_unit_incidents`](#tbl-h_review_unit_incidents) 投影，承辦人僅能追加建立或撤銷事件。PK `(review_unit_id, incident_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`review_unit_id` PK FK|`uuid`|是|審理單元鍵|同一申請拆案後精確選用事件|
|`incident_id` PK FK|`uuid`|是|事件鍵|防止由整份送件誤推所有事件|

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(incident_id)` → `incidents(incident_id)`

<a id="tbl-affected_parties"></a>

#### `affected_parties`　第三人傷者

第三人責任下的一名受傷者

|欄位|型別|必填|必要性|
|---|---|---|---|
|`review_unit_id`|uuid|是|審理單元鍵|
|`incident_party_id`|uuid|是|就醫者及事故|

<a id="tbl-benefit_due_events"></a>

#### `benefit_due_events`　到期給付基準

一個審理單元依約到期的給付基準

現況由 [`h_benefit_due_events`](#tbl-h_benefit_due_events) 投影，只許直接遞增更新鎖。PK `(review_unit_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`review_unit_id` PK FK|`uuid`|是|審理單元鍵|定位不依賴事故的契約給付|
|`due_on`|`date`|是|約定到期日|核對滿期、生存或年金起領資格|
|`party_id` FK|`uuid`|是|契約對象|確定到期條件應查核的人|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-claim_unit_assignments"></a>

#### `claim_unit_assignments`　案件承辦單位

一案某項職責自指定時刻起的承辦單位記載

追加。PK `(claim_id, duty_scheme, duty_code, effective_at, recorded_at)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`claim_id` PK FK|`uuid`|是|案件鍵|同案收件、審查與核決可由不同單位處理|
|`duty_scheme` PK|`text`|是|代碼表識別|界定碼值適用範圍|
|`duty_code` PK|`text`|是|職責|分開受理、理賠與核決的各自流轉|
|`effective_at` PK|`timestamptz`|是|生效時刻|精確區分同日轉派|
|`recorded_at` PK|`timestamptz`|是|記錄時刻|還原當時可見的派案資訊|
|`unit_id` FK|`uuid`|否|承辦單位|明確記下轉派去向，撤派時留空|

- `(claim_id)` → `policy_claims(claim_id)`
- `(unit_id)` → `organization_units(unit_id)`

<a id="tbl-review_unit_events"></a>

#### `review_unit_events`　審理單元狀態異動

審理單元的一次狀態轉移

追加。PK `(review_unit_id, event_no)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`review_unit_id` PK FK|`uuid`|是|審理單元鍵|隔離各自的生命週期|
|`event_no` PK|`integer`|是|事件序號|按提交順序還原狀態|
|`state_code`|`text`|是|轉入狀態|記錄當次處理結果|
|`occurred_at`|`timestamptz`|是|發生時間|核對處理時限|
|`actor_ref`|`text`|是|執行者|追溯轉換責任|
|`reason_code`|`text`|否|原因|撤回、拒絕、重啟或失敗時說明依據|
|`reopen_kind`|`text`|否|重開目的|重開必填，ADMIN 行政處理或 REASSESS 本金重審|

- `(review_unit_id)` → `claim_review_units(review_unit_id)`

<a id="tbl-review_unit_scopes"></a>

#### `review_unit_scopes`　審理單元限額歸屬

一個審理單元在某額度制度下的歸屬

追加。PK `(review_unit_id, program_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`review_unit_id` PK FK|`uuid`|是|審理單元鍵|區分同保障的團員與事故|
|`program_ref` PK FK|`text`|是|制度鍵|同一審理單元可同時有個人及家庭上限|
|`scope_ref` FK|`text`|是|實際範圍|每制度只選一組適用帳戶|
|`evidence_id` FK|`uuid`|是|資格原件|證明團體、家庭等集合成員|

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(program_ref)` → `limit_programs(program_ref)`
- `(scope_ref)` → `limit_scopes(scope_ref)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="dict-10p"></a>

### 10p　索賠提出與法律程序

BR-39　契約時窗、請求、協商及司法行為各自留存。

<a id="tbl-claims_made_terms"></a>

#### `claims_made_terms`　索賠提出制條件

每一適用承保條件的一項時間界線一列。 僅新增。鍵 (coverage_term_id, boundary_code)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`coverage_term_id`|`uuid`|是|取效期及版本憑據|coverage_terms.coverage_term_id|
|`boundary_code`|`text`|是|加入、追溯或延長通報起迄|—|
|`boundary_at`|`timestamptz`|是|已按契約時區換算的界線|—|

<a id="tbl-legal_matters"></a>

#### `legal_matters`　求償與法律程序

每個求償、協商、仲裁或訴訟程序一列，可跨案。 僅新增。鍵 (matter_id)、(matter_kind, matter_ref)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`matter_id`|`uuid`|是|程序鍵|—|
|`matter_kind`|`text`|是|辨認程序類別|—|
|`matter_ref`|`text`|是|含管轄或內部發號範圍的案號|—|

<a id="tbl-matter_claims"></a>

#### `matter_claims`　程序關聯理賠案件

每個程序對應的案件一列。 僅新增。鍵 (matter_id, claim_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`matter_id`|`uuid`|是|程序鍵|legal_matters.matter_id|
|`claim_id`|`uuid`|是|受影響的案件|policy_claims.claim_id|

<a id="tbl-liability_demands"></a>

#### `liability_demands`　個別求償

一案內每個獨立求償一列，跨程序維持同一識別。 僅新增。鍵 (demand_id)、(claim_id, demand_ref)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`demand_id`|`uuid`|是|求償鍵|—|
|`claim_id`|`uuid`|是|唯一所屬案件|policy_claims.claim_id|
|`claimant_id`|`uuid`|是|求償人|parties.party_id|
|`demand_ref`|`text`|是|案內請求識別以區分同人多筆求償|—|

<a id="tbl-unit_demands"></a>

#### `unit_demands`　審理單元採審求償

每個審理單元與准予採審的求償一列，同人多請求仍分開。 僅新增。鍵 (review_unit_id, demand_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`review_unit_id`|`uuid`|是|限定給付審理範圍|claim_review_units.review_unit_id|
|`demand_id`|`uuid`|是|精確指定請求|liability_demands.demand_id|

<a id="tbl-matter_roles"></a>

#### `matter_roles`　程序當事人任期

每個案件在特定程序內的主體及角色任期各一列。 僅新增。鍵 (role_id)、(matter_id, claim_id, party_id, role_scheme, role_code, starts_at)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`role_id`|`uuid`|是|任期鍵|—|
|`matter_id`|`uuid`|是|程序鍵|matter_claims.matter_id|
|`claim_id`|`uuid`|是|案件鍵|matter_claims.claim_id|
|`party_id`|`uuid`|是|當事人|parties.party_id|
|`role_scheme`|`text`|是|代碼表識別|界定碼值適用範圍|
|`role_code`|`text`|是|程序角色|—|
|`starts_at`|`timestamptz`|是|任期起點|—|
|`ends_at`|`timestamptz`|否|終點不含，未定可空|—|

<a id="tbl-legal_mandates"></a>

#### `legal_mandates`　法律代理權

每個授權範圍及被授權人一列，可按行為分別授權。 僅新增。鍵 (mandate_id)、(role_id, agent_id, act_code, starts_at)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`mandate_id`|`uuid`|是|代理授權識別|—|
|`role_id`|`uuid`|是|授權人及案件程序|matter_roles.role_id|
|`agent_id`|`uuid`|是|實際代理人|parties.party_id|
|`act_code`|`text`|是|獲授權的行為|—|
|`starts_at`|`timestamptz`|是|授權生效|—|
|`ends_at`|`timestamptz`|否|期滿不含|—|
|`evidence_id`|`uuid`|是|授權書版本|evidence_records.evidence_id|

<a id="tbl-mandate_revocations"></a>

#### `mandate_revocations`　代理權撤回

每個已撤回的授權一列，重新授權另發識別。 僅新增。鍵 (mandate_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`mandate_id`|`uuid`|是|原授權|legal_mandates.mandate_id|
|`revoked_at`|`timestamptz`|是|撤回生效|—|
|`recorded_at`|`timestamptz`|是|取得撤回資訊|—|
|`evidence_id`|`uuid`|是|撤回依據|evidence_records.evidence_id|

<a id="tbl-legal_acts"></a>

#### `legal_acts`　求償與法律行為

每次提出、通知、要約、回應或裁判一列。 僅新增。鍵 (fact_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`fact_id`|`uuid`|是|事實與條件原文|pc_facts.fact_id|
|`demand_id`|`uuid`|是|唯一求償及案件|liability_demands.demand_id|
|`matter_id`|`uuid`|是|所屬程序|legal_matters.matter_id|
|`act_code`|`text`|是|行為類別|—|
|`occurred_at`|`timestamptz`|是|行為發生時間|—|
|`actor_id`|`uuid`|是|本人或裁判機關|parties.party_id|
|`recipient_id`|`uuid`|否|有特定相對人時記錄|parties.party_id|
|`responds_to`|`uuid`|否|回應的原行為|legal_acts.fact_id|
|`provision`|`text`|否|要約條件或非金錢給付內容|—|
|`amount`|`numeric(22,4)`|否|有金額時逐筆留存|—|
|`currency_code`|`text`|否|有金額必填幣別|—|

<a id="tbl-act_mandates"></a>

#### `act_mandates`　行為採用代理權

僅由代理人作成時一列，沿授權取實際行為人。 僅新增。鍵 (fact_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`fact_id`|`uuid`|是|被代理行為|legal_acts.fact_id|
|`mandate_id`|`uuid`|是|實際採用的授權|legal_mandates.mandate_id|

<a id="dict-11"></a>

### 11　承保效力與資格

<a id="tbl-coverage_assessments"></a>

#### `coverage_assessments`　承保比對結果

理賠請求項目在一案中的一次篩選結果

追加。PK `(claim_id, item_id, assessed_at)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`claim_id` PK FK|`uuid`|是|案件鍵|同一請求可送多份保單|
|`item_id` PK FK|`uuid`|是|理賠請求項目|未承保仍可保留處理結果|
|`assessed_at` PK|`timestamptz`|是|評估時間|追加更正並取最新結果|
|`result_code`|`text`|是|比對結論|待查、命中、未保、期間外、對象不符或重複|
|`reviewer_ref`|`text`|是|審理人|追溯無審理單元時的判斷|
|`reason_code`|`text`|否|未配對原因碼|保留排除理由|

- `(claim_id)` → `policy_claims(claim_id)`
- `(item_id)` → `submission_items(item_id)`

<a id="tbl-member_eligibility"></a>

#### `member_eligibility`　成員承保資格

一個群體審理單元實際查核的成員資格

現況由 [`h_member_eligibility`](#tbl-h_member_eligibility) 投影，只許直接遞增更新鎖。PK `(review_unit_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`review_unit_id` PK FK|`uuid`|是|審理單元鍵|限定所適用的契約與保障|
|`party_id` FK|`uuid`|是|實際成員|從未具名群體定位本次受查者|
|`covered_from`|`date`|否|加保生效日|按期間判斷時提供，按事件判斷可空|
|`covered_until`|`date`|否|退保生效日|限制保障終點，尚未退保可空|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-member_eligibility_evidence"></a>

#### `member_eligibility_evidence`　成員資格憑據

一筆成員資格引用的一份憑據

追加。PK `(review_unit_id, evidence_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`review_unit_id` PK FK|`uuid`|是|審理單元鍵|確認受查成員與適用保障|
|`evidence_id` PK FK|`uuid`|是|憑據鍵|該成員的投保或資格證明|

- `(review_unit_id)` → `member_eligibility(review_unit_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="dict-10m"></a>

### 10m　共享限額成員資格、保留款指派

<a id="tbl-limit_memberships"></a>

#### `limit_memberships`　共享限額成員資格

範圍及成員在生效日的一次登錄。只追加。候選鍵 `(membership_id)、(scope_ref, party_id, effective_on, recorded_at)`，首組為 PK。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`membership_id` PK|`uuid`|是|成員資格版本鍵，固定採用內容|
|`scope_ref` FK|`text`|是|共享範圍鍵，避免跨家庭或團體|
|`party_id` FK|`uuid`|是|成員主體鍵，識別實際被保人|
|`effective_on` |`date`|是|資格生效日，處理加入與退出|
|`recorded_at` |`timestamptz`|是|登錄時間，分辨回溯更正|
|`eligible` |`boolean`|是|是否具成員資格，保留退出紀錄|
|`evidence_id` FK|`uuid`|是|證據鍵，串接核對原件|

- `(scope_ref)` → `limit_scopes(scope_ref)`
- `(party_id)` → `parties(party_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-hold_assignments"></a>

#### `hold_assignments`　保留款指派

一筆事前保留指定的審理單元。只追加。候選鍵 `(hold_id)`，首組為 PK。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`hold_id` PK, FK|`uuid`|是|額度保留鍵，防止跨筆挪用|
|`review_unit_id` FK|`uuid`|是|指定審理單元，限制轉入決定|
|`evidence_id` FK|`uuid`|是|證據鍵，串接核對原件|
|`assigned_at` |`timestamptz`|是|指派登錄時間，禁止追認舊決定|

- `(hold_id)` → `limit_holds(hold_id)`
- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="dict-12"></a>

### 12　補件與給付期限

<a id="tbl-document_requirements"></a>

#### `document_requirements`　理賠應備文件

理賠應備文件，審理單元的一項文件要求

追加。PK `(requirement_id)`UK `(review_unit_id, requirement_ref)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`requirement_id`|`uuid`|是|追溯同一項要求|
|`review_unit_id`|`uuid`|是|審理單元鍵|
|`requirement_ref`|`text`|是|在審理單元內識別需求與補件輪次|
|`requested_at`|`timestamptz`|是|確定本次補件何時提出|
|`beneficiary_id`|`uuid`|否|權利人鍵，留空代表全項共用|

- `(beneficiary_id)` → `parties` 主體
- `(review_unit_id)` → `claim_review_units` 理賠審理單元

<a id="tbl-requirement_assessments"></a>

#### `requirement_assessments`　文件需求審查

單項文件需求的一次判斷

|欄位|型別|必填|必要性|
|---|---|---|---|
|`finding_id`|uuid|是|串接該次文件判斷的依據|
|`requirement_id`|uuid|是|追溯同一項要求|
|`assessed_at`|timestamptz|是|按時間取得當時有效認定|
|`result_code`|text|是|欠缺、滿足、替代或免附|
|`reviewer_ref`|text|是|誰處理這次審查|

<a id="tbl-requirement_evidence"></a>

#### `requirement_evidence`　文件審查憑據

滿足、替代或免附的憑據

|欄位|型別|必填|必要性|
|---|---|---|---|
|`finding_id`|uuid|是|串接該次文件判斷的依據|
|`evidence_id`|uuid|是|連回不可變原件或判斷紀錄|

<a id="tbl-completeness_assessments"></a>

#### `completeness_assessments`　文件齊備認定

理賠文件齊備認定，一個審理單元的一次判斷

追加。PK `(completeness_id)`　範圍唯一 `(review_unit_id, beneficiary_id, assessed_at)`，NULL 視為相同

|欄位|型別|必填|必要性|
|---|---|---|---|
|`completeness_id`|`uuid`|是|固定期限引用的齊備快照|
|`review_unit_id`|`uuid`|是|審理單元鍵|
|`assessed_at`|`timestamptz`|是|按時間取得當時有效認定|
|`complete_on`|`date`|否|視為齊備之日，空值表示尚未齊備|
|`assessor_ref`|`text`|是|認定人或規則服務|
|`beneficiary_id`|`uuid`|否|權利人鍵，留空代表全項共用|

- `(beneficiary_id)` → `parties` 主體
- `(review_unit_id)` → `claim_review_units` 理賠審理單元

<a id="tbl-claim_deadlines"></a>

#### `claim_deadlines`　理賠期限

理賠期限，按文件齊備認定版本區分審查或給付期限

|欄位|型別|必填|必要性|
|---|---|---|---|
|`deadline_id`|uuid|是|固定計息採用的期限版本|
|`completeness_id`|uuid|是|固定期限引用的齊備快照|
|`rule_ref`|text|是|不可變的期限與利率規則版本|
|`purpose`|text|是|區分審查期限及給付期限|
|`due_on`|date|是|到期日，可在核定前預警|
|`starts_on`|date|是|計息或審查逾期起日|
|`assessed_at`|timestamptz|是|按時間取得當時有效認定|
|`assessor_ref`|text|是|認定人或規則服務|

<a id="tbl-deadline_evidence"></a>

#### `deadline_evidence`　期限認定憑據

期限認定採信的一份文件或時點證明

|欄位|型別|必填|必要性|
|---|---|---|---|
|`deadline_id`|uuid|是|適用的期限版本|
|`evidence_id`|uuid|是|憑據版本，保留原件來源|

<a id="dict-12s"></a>

### 12s　補件影響範圍

BR-56　新發現且舊理算未採用的資料，逐單元指定影響範圍。

<a id="tbl-change_scopes"></a>

#### `change_scopes`　異動影響單元

按每次異動列出可能漏採的審理單元。 僅新增。鍵 (change_id, review_unit_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|指定更正或新事實|fact_changes.change_id|
|`review_unit_id`|`uuid`|是|定位可能受影響的原案|claim_review_units.review_unit_id|

<a id="dict-12h1"></a>

### 12h1　案件版本明細 1

BR-54　版本內容與現況共用欄位語意，異動鍵固定各次紀錄。

<a id="tbl-h_claim_submissions"></a>

#### `h_claim_submissions`　理賠申請歷程

保存 claim_submissions 每次完整事實。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`submission_id`|`uuid`|是|送件鍵|—|
|`received_at`|`timestamptz`|是|收件時間|—|

<a id="tbl-h_submission_items"></a>

#### `h_submission_items`　理賠請求項目歷程

保存 submission_items 每次完整事實。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`item_id`|`uuid`|是|理賠請求項目鍵|—|
|`submission_id`|`uuid`|是|送件鍵|claim_submissions.submission_id|
|`request_scheme`|`text`|否|代碼表識別|界定碼值適用範圍|
|`request_version`|`text`|否|代碼表版本|區分相同碼值的不同版本|
|`request_code`|`text`|否|申請分類|—|

<a id="tbl-h_item_parties"></a>

#### `h_item_parties`　請求項目關係人歷程

保存 item_parties 每次建立與撤銷。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`item_id`|`uuid`|是|理賠請求項目鍵|submission_items.item_id|
|`party_id`|`uuid`|是|當事人|parties.party_id|
|`role_scheme`|`text`|是|代碼表識別|界定碼值適用範圍|
|`role_code`|`text`|是|申請角色|—|

<a id="tbl-h_incidents"></a>

#### `h_incidents`　申報事故歷程

保存 incidents 每次完整事實。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`incident_id`|`uuid`|是|事故鍵|—|
|`reported_on_date`|`date`|是|首報所載事件日|—|

<a id="tbl-h_incident_parties"></a>

#### `h_incident_parties`　事故關係人歷程

保存 incident_parties 每次完整事實。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`incident_party_id`|`uuid`|是|事故關係人鍵|—|
|`incident_id`|`uuid`|是|事故鍵|incidents.incident_id|
|`party_id`|`uuid`|是|主體鍵|parties.party_id|

<a id="dict-12h2"></a>

### 12h2　案件版本明細 2

BR-54　版本內容與現況共用欄位語意，異動鍵固定各次紀錄。

<a id="tbl-h_incident_roles"></a>

#### `h_incident_roles`　事故角色歷程

保存 incident_roles 每次建立與撤銷。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`incident_party_id`|`uuid`|是|事故關係人鍵|incident_parties.incident_party_id|
|`role_scheme`|`text`|是|代碼表識別|界定碼值適用範圍|
|`role_code`|`text`|是|事故角色|—|

<a id="tbl-h_incident_categories"></a>

#### `h_incident_categories`　事故類別歷程

保存 incident_categories 每次建立與撤銷。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`incident_id`|`uuid`|是|事故鍵|incidents.incident_id|
|`category_scheme`|`text`|是|代碼表識別|界定碼值適用範圍|
|`category_version`|`text`|是|代碼表版本|區分相同碼值的不同版本|
|`category_code`|`text`|是|性質碼|—|

<a id="tbl-h_item_incidents"></a>

#### `h_item_incidents`　請求項目與事故歷程

保存 item_incidents 每次建立與撤銷。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`item_id`|`uuid`|是|理賠請求項目鍵|submission_items.item_id|
|`incident_id`|`uuid`|是|事故鍵|incidents.incident_id|

<a id="tbl-h_incident_links"></a>

#### `h_incident_links`　事故關聯歷程

保存 incident_links 每次建立與撤銷。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`prior_id`|`uuid`|是|先行事件|incidents.incident_id|
|`subsequent_id`|`uuid`|是|後續事件|incidents.incident_id|

<a id="tbl-h_claim_review_units"></a>

#### `h_claim_review_units`　理賠審理單元歷程

保存 claim_review_units 每次完整事實。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`review_unit_id`|`uuid`|是|審理單元鍵|—|
|`claim_id`|`uuid`|是|案件鍵|benefit_occurrences.claim_id|
|`coverage_id`|`uuid`|是|承保項目鍵|benefit_occurrences.coverage_id|
|`subject_id`|`uuid`|是|適用標的|benefit_occurrences.subject_id|
|`benefit_ref`|`text`|是|契約給付項次|benefit_occurrences.benefit_ref|
|`occurrence_ref`|`text`|是|發生鍵|benefit_occurrences.occurrence_ref|

<a id="dict-12h3"></a>

### 12h3　案件版本明細 3

BR-54　版本內容與現況共用欄位語意，異動鍵固定各次紀錄。

<a id="tbl-h_item_review_units"></a>

#### `h_item_review_units`　請求與審理單元歷程

保存 item_review_units 每次建立與撤銷。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`item_id`|`uuid`|是|理賠請求項目鍵|submission_items.item_id|
|`review_unit_id`|`uuid`|是|審理單元鍵|claim_review_units.review_unit_id|

<a id="tbl-h_benefit_due_events"></a>

#### `h_benefit_due_events`　到期給付基準歷程

保存 benefit_due_events 每次完整事實。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`review_unit_id`|`uuid`|是|審理單元鍵|claim_review_units.review_unit_id|
|`due_on`|`date`|是|約定到期日|—|
|`party_id`|`uuid`|是|契約對象|parties.party_id|

<a id="tbl-h_member_eligibility"></a>

#### `h_member_eligibility`　成員承保資格歷程

保存 member_eligibility 每次完整事實。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`review_unit_id`|`uuid`|是|審理單元鍵|claim_review_units.review_unit_id|
|`party_id`|`uuid`|是|實際成員|parties.party_id|
|`covered_from`|`date`|否|加保生效日|—|
|`covered_until`|`date`|否|退保生效日|—|

<a id="tbl-h_review_unit_claimants"></a>

#### `h_review_unit_claimants`　理賠請求人歷程

保存 review_unit_claimants 每次建立與撤銷。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`review_unit_id`|`uuid`|是|審理單元鍵|claim_review_units.review_unit_id|
|`party_id`|`uuid`|是|主張人|parties.party_id|

<a id="tbl-h_review_unit_incidents"></a>

#### `h_review_unit_incidents`　審理單元與事故歷程

保存 review_unit_incidents 每次建立與撤銷。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`review_unit_id`|`uuid`|是|審理單元鍵|claim_review_units.review_unit_id|
|`incident_id`|`uuid`|是|事件鍵|incidents.incident_id|

<a id="dict-12h4"></a>

### 12h4　案件版本明細 4

BR-54　版本內容與現況共用欄位語意，異動鍵固定各次紀錄。

<a id="tbl-h_losses"></a>

#### `h_losses`　損失歷程

保存 losses 每次完整事實。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`loss_id`|`uuid`|是|損失鍵|—|
|`incident_party_id`|`uuid`|是|受損當事人|incident_parties.incident_party_id|
|`object_id`|`uuid`|否|受損財物|risk_objects.object_id|
|`loss_kind`|`text`|是|損失種類|—|

<a id="tbl-h_item_losses"></a>

#### `h_item_losses`　請求項目與損失歷程

保存 item_losses 每次建立與撤銷。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`item_id`|`uuid`|是|項目鍵|submission_items.item_id|
|`loss_id`|`uuid`|是|損失鍵|losses.loss_id|

<a id="tbl-h_item_evidence"></a>

#### `h_item_evidence`　請求項目憑據歷程

保存 item_evidence 每次建立與撤銷。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`item_id`|`uuid`|是|理賠請求項目鍵|submission_items.item_id|
|`evidence_id`|`uuid`|是|憑據鍵|evidence_records.evidence_id|

<a id="tbl-h_review_unit_losses"></a>

#### `h_review_unit_losses`　審理單元與損失歷程

保存 review_unit_losses 每次建立與撤銷。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`review_unit_id`|`uuid`|是|審理單元鍵|claim_review_units.review_unit_id|
|`loss_id`|`uuid`|是|損失鍵|losses.loss_id|

<a id="dict-13"></a>

### 13　準備金

<a id="tbl-reserve_categories"></a>

#### `reserve_categories`　準備金類別

一種準備金用途

追加。PK `(category_scheme, category_version, category_code)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`category_scheme` PK|`text`|是|代碼表識別|界定碼值適用範圍|
|`category_version` PK|`text`|是|代碼表版本|區分相同碼值的不同版本|
|`category_code` PK|`text`|是|準備金分類|區分修復、醫療、查勘及訴訟等|
|`cost_type`|`text`|是|成本性質|分列賠款與處理費|

<a id="tbl-claim_reserve_lines"></a>

#### `claim_reserve_lines`　個案賠款準備金明細

個案賠款準備金明細，一個審理單元的一種估列類別

追加。PK `(reserve_line_id)`　UK `(review_unit_id, category_scheme, category_version, category_code)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`reserve_line_id` PK|`uuid`|是|準備金明細鍵|使多次過帳只引用同一分類|
|`review_unit_id` FK UK|`uuid`|是|審理單元鍵|區別不同審理單元的獨立餘額|
|`category_scheme` FK UK|`text`|是|代碼表識別|界定碼值適用範圍|
|`category_version` FK UK|`text`|是|代碼表版本|區分相同碼值的不同版本|
|`category_code` FK UK|`text`|是|成本分類|依用途分別估列與沖正|

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(category_scheme, category_version, category_code)` → `reserve_categories(category_scheme, category_version, category_code)`

<a id="tbl-reserve_movements"></a>

#### `reserve_movements`　準備金異動

個案賠款準備金異動，記錄單次提存或釋放

追加。PK `(posting_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`posting_ref` PK|`text`|是|過帳鍵|防止同筆異動重複入帳|
|`reserve_line_id` FK|`uuid`|是|準備金明細鍵|將過帳限定在一個審理單元與用途內|
|`posted_on`|`date`|是|入帳日|還原各結帳日餘額|
|`delta_amount`|`numeric(22,4)`|是|案件幣增減金額|區分提列與釋放|

- `(reserve_line_id)` → `claim_reserve_lines(reserve_line_id)`

<a id="tbl-reserve_reversals"></a>

#### `reserve_reversals`　準備金沖正

原準備金異動與對沖過帳的一對一關聯

追加。PK `(original_ref)`　UK `(reversing_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`original_ref` PK FK|`text`|是|原過帳鍵|避免同一筆遭重複沖正|
|`reversing_ref` FK UK|`text`|是|對沖過帳鍵|定位反向金額所在的實際過帳|

- `(original_ref)` → `reserve_movements(posting_ref)`
- `(reversing_ref)` → `reserve_movements(posting_ref)`

<a id="dict-13b"></a>

### 13b　準備金送核與換算

BR-53　同一案件分行估列，一批一次核准並整批回執。

<a id="tbl-reserve_denominations"></a>

#### `reserve_denominations`　準備金計價

每一準備金明細固定一種計價幣。 僅新增。鍵 (reserve_line_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`reserve_line_id`|`uuid`|是|固定估列範圍|claim_reserve_lines.reserve_line_id|
|`currency_code`|`text`|是|保留準備金幣別|—|

<a id="tbl-reserve_batches"></a>

#### `reserve_batches`　準備金送核批次

每次送核一列，外部控制筆數防止漏行或追加。 僅新增。鍵 (batch_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`batch_id`|`uuid`|是|防重送|—|
|`claim_id`|`uuid`|是|限制同案|policy_claims.claim_id|
|`submitted_at`|`timestamptz`|是|固定換算及授權基準|—|
|`submitted_by`|`uuid`|是|送核人|parties.party_id|
|`line_count`|`integer`|是|核對送件清單筆數|—|

<a id="tbl-reserve_proposals"></a>

#### `reserve_proposals`　準備金提案行

每個預定過帳鍵對應一筆原幣異動。 僅新增。鍵 (posting_ref)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`posting_ref`|`text`|是|核對回執與入帳唯一鍵|—|
|`batch_id`|`uuid`|是|整批決議|reserve_batches.batch_id|
|`reserve_line_id`|`uuid`|是|固定計價明細|reserve_denominations.reserve_line_id|
|`tx_currency`|`text`|是|原交易幣別|—|
|`tx_amount`|`numeric(22,4)`|是|原幣增減額|—|

<a id="tbl-reserve_conversions"></a>

#### `reserve_conversions`　準備金換算步驟

每筆提案每一異幣轉換一步。起訖幣由步驟及提案決定。 僅新增。鍵 (posting_ref, leg)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`target_amount`|`numeric(22,4)`|是|準備金服務逐段換算的有號目標幣金額|保留沖銷方向|
|`posting_ref`|`text`|是|辨認提案|reserve_proposals.posting_ref|
|`leg`|`integer`|是|第一段原幣至準備金幣第二段至案件幣|—|
|`rate`|`numeric`（限小數 14 位）|是|每單位來源幣兌目標幣|—|
|`rounding_scale`|`integer`|是|目標幣入帳精度|—|
|`quoted_at`|`timestamptz`|是|還原取價時點|—|
|`evidence_id`|`uuid`|是|追溯匯率版本|evidence_records.evidence_id|

<a id="tbl-reserve_authorities"></a>

#### `reserve_authorities`　準備金審批授權

每份單案授權版本一列，依案件幣控制整批絕對額。 僅新增。鍵 (authority_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`authority_id`|`uuid`|是|授權版本鍵|—|
|`claim_id`|`uuid`|是|限定案件|policy_claims.claim_id|
|`approver_id`|`uuid`|是|取得權限者|parties.party_id|
|`valid_from`|`timestamptz`|是|生效含|—|
|`valid_until`|`timestamptz`|是|失效不含|—|
|`ceiling`|`numeric(22,4)`|是|單批核准上限|—|
|`evidence_id`|`uuid`|是|授權版本憑據|evidence_records.evidence_id|

<a id="tbl-reserve_rulings"></a>

#### `reserve_rulings`　準備金批次決議

每批一次決議，改送另開批次。 僅新增。鍵 (batch_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`batch_id`|`uuid`|是|鎖定整批|reserve_batches.batch_id|
|`authority_id`|`uuid`|是|追溯核定人及權限|reserve_authorities.authority_id|
|`decided_at`|`timestamptz`|是|核對時序與有效期|—|
|`approved`|`boolean`|是|決定全核或全退|—|

<a id="tbl-reserve_receipts"></a>

#### `reserve_receipts`　準備金批次回執

每批最多一份成功過帳確認。 僅新增。鍵 (batch_id)、(receipt_ref)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`batch_id`|`uuid`|是|連結核准決議|reserve_rulings.batch_id|
|`receipt_ref`|`text`|是|外部確認防重|—|
|`received_at`|`timestamptz`|是|回執到達時間|—|

<a id="dict-14"></a>

### 14　專項查證

<a id="tbl-death_findings"></a>

#### `death_findings`　身故查證

一次死亡事件的一次查證

追加。PK `(incident_party_id, checked_at)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`incident_party_id` PK FK|`uuid`|是|身故當事人|定位特定死者及其死亡事件|
|`checked_at` PK|`timestamptz`|是|查證時點|區分通報、確認及日後撤銷|
|`finding_code`|`text`|是|查證結果|分辨未確認、死亡證明、宣告死亡與撤銷|

- `(incident_party_id)` → `incident_parties(incident_party_id)`

<a id="tbl-death_finding_evidence"></a>

#### `death_finding_evidence`　身故查證憑據

一筆身故查證引用的一份憑據

追加。PK `(incident_party_id, checked_at, evidence_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`incident_party_id` PK FK|`uuid`|是|身故當事人|避免將同一事故不同人的文件混用|
|`checked_at` PK FK|`timestamptz`|是|查證時點|隔離初次通報與後續確認所採用的版本|
|`evidence_id` PK FK|`uuid`|是|憑據鍵|當次查證實際引用的證明或通報|

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(incident_party_id, checked_at)` → `death_findings(incident_party_id, checked_at)`

<a id="tbl-functional_findings"></a>

#### `functional_findings`　失能及長照認定

一次失能或照護狀態的事實認定。複合外鍵 `(criterion_ref,result_code)` 引用 `product.criterion_outcomes`，顯示時按完整鍵取 `result_name`。

追加。PK `(finding_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`finding_id` PK|`uuid`|是|認定鍵|同一事件可多次複查或按多項標準判定|
|`incident_party_id` FK|`uuid`|是|事件鍵|取得失能或照護對象|
|`criterion_ref`|`text`|是|版本化判準|區分失能項別、工作能力與照護條件|
|`result_code`|`text`|是|認定結果|記錄等級或是否符合該判準|
|`effective_on`|`date`|是|狀態生效日|界定失能固定或照護起算時點|

- `(incident_party_id)` → `incident_parties(incident_party_id)`

<a id="tbl-functional_finding_evidence"></a>

#### `functional_finding_evidence`　失能及長照認定憑據

一筆功能認定引用的一份憑據

追加。PK `(finding_id, evidence_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`finding_id` PK FK|`uuid`|是|認定鍵|分開保存各次複評的採信依據|
|`evidence_id` PK FK|`uuid`|是|憑據鍵|判定失能或照護狀態的依據|

- `(finding_id)` → `functional_findings(finding_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-survival_checks"></a>

#### `survival_checks`　生存查證

一人於一個基準日的一次生存查核

追加。PK `(check_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`check_id` PK|`uuid`|是|查核鍵|同日可有多份查證與更正|
|`party_id` FK|`uuid`|是|查核對象|區分被保險人與年金受領人|
|`as_of_date`|`date`|是|生存基準日|核對滿期、生存金或年金到期條件|
|`result_code`|`text`|是|查核結論|未能證實時禁止視為生存|

- `(party_id)` → `persons(party_id)`

<a id="tbl-survival_check_evidence"></a>

#### `survival_check_evidence`　生存查證憑據

一筆生存查核引用的一份憑據

追加。PK `(check_id, evidence_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`check_id` PK FK|`uuid`|是|查核鍵|區別不同期次採用的生存證明|
|`evidence_id` PK FK|`uuid`|是|憑據鍵|認定生存狀態的憑據|

- `(check_id)` → `survival_checks(check_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="dict-15"></a>

### 15　診療及臨床事實

<a id="tbl-medical_encounters"></a>

#### `medical_encounters`　就醫紀錄

一次實際就醫

現況由 [`h_medical_encounters`](#tbl-h_medical_encounters) 投影，只許直接遞增更新鎖。PK `(encounter_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`encounter_id` PK|`uuid`|是|就醫鍵|區分同一事故的多次就醫|
|`incident_party_id` FK|`uuid`|是|事故鍵|定位該次就醫的原因事件|
|`encounter_type`|`text`|是|就醫類別|分辨住院、急診、門診或其他情境|
|`facility_ref`|`text`|否|院所參照|需核實院所資格時連到院所名錄|
|`started_on`|`date`|是|就醫起日|判斷起算日|
|`ended_on`|`date`|否|就醫迄日|計算已結束的期間，在院或待證時留空|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

- `(incident_party_id)` → `incident_parties(incident_party_id)`

<a id="tbl-ward_segments"></a>

#### `ward_segments`　病房區段

一次住院內有精確時間證據的一段病房使用

現況由 [`h_ward_segments`](#tbl-h_ward_segments) 投影，只許直接遞增更新鎖。PK `(encounter_id, started_at)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`encounter_id` PK FK|`uuid`|是|住院鍵|限制在同一入院期間內分段|
|`started_at` PK|`timestamptz`|是|入房時間|區分同日多次轉房|
|`ended_at`|`timestamptz`|否|離房時間|界定該類病房適用區間，進行中留空|
|`ward_scheme`|`text`|是|代碼表識別|界定碼值適用範圍|
|`ward_version`|`text`|是|代碼表版本|區分相同碼值的不同版本|
|`ward_code`|`text`|是|病房類別|依契約判斷適用費率|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

- `(encounter_id)` → `medical_encounters(encounter_id)`

<a id="tbl-item_stays"></a>

#### `item_stays`　請求項目與住院

申請明確指定的一次住院

由 [`h_item_stays`](#tbl-h_item_stays) 投影，承辦人僅能追加建立或撤銷事件。PK `(item_id, encounter_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`item_id` PK FK|`uuid`|是|理賠請求項目鍵|同一事件可分次請領|
|`encounter_id` PK FK|`uuid`|是|住院鍵|排除同事件內未申請的其他住院|

- `(item_id)` → `submission_items(item_id)`
- `(encounter_id)` → `medical_encounters(encounter_id)`

<a id="tbl-diagnoses"></a>

#### `diagnoses`　診斷

一名事故關係人的一項確診

追加。PK `(incident_party_id, diagnosis_scheme, diagnosis_version, diagnosis_code, confirmed_on)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`incident_party_id` PK FK|`uuid`|是|事故鍵|指明診斷屬於哪一事件|
|`diagnosis_scheme` PK|`text`|是|代碼表識別|界定碼值適用範圍|
|`diagnosis_version` PK|`text`|是|代碼表版本|區分相同碼值的不同版本|
|`diagnosis_code` PK|`text`|是|診斷碼|對照條款承保疾病|
|`confirmed_on` PK|`date`|是|確診日|核對等待期及判定首次確診|

- `(incident_party_id)` → `incident_parties(incident_party_id)`

<a id="tbl-diagnosis_evidence"></a>

#### `diagnosis_evidence`　診斷憑據

一筆確診紀錄引用的一份憑據

追加。PK `(incident_party_id, diagnosis_scheme, diagnosis_version, diagnosis_code, confirmed_on, evidence_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`incident_party_id` PK FK|`uuid`|是|事故關係人鍵|同一事件可能有多名傷者|
|`diagnosis_scheme` PK FK|`text`|是|代碼表識別|界定碼值適用範圍|
|`diagnosis_version` PK FK|`text`|是|代碼表版本|區分相同碼值的不同版本|
|`diagnosis_code` PK FK|`text`|是|診斷碼|限定文件支持的疾病項目|
|`confirmed_on` PK FK|`date`|是|確診日|區分同一疾病不同日期的診斷|
|`evidence_id` PK FK|`uuid`|是|憑據鍵|支持該項確診的診斷書或檢驗報告|

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(incident_party_id, diagnosis_scheme, diagnosis_version, diagnosis_code, confirmed_on)` → `diagnoses(incident_party_id, diagnosis_scheme, diagnosis_version, diagnosis_code, confirmed_on)`

<a id="tbl-diagnosis_versions"></a>

#### `diagnosis_versions`　診斷版本

同一來源診斷的聲明、更正或撤銷版本

|欄位|型別|必填|必要性|
|---|---|---|---|
|`care_encounter_id`|`uuid`|否|受診就醫鍵，物件型核付須連到所採獸醫就醫|
|`fact_version_id`|uuid|是|固定當時採信的診斷版本|
|`fact_ref`|text|是|同一診斷歷次更正共用來源鍵|
|`incident_party_id`|uuid|是|定位事故關係人|
|`diagnosis_scheme`|text|是|代碼表識別|
|`diagnosis_version`|text|是|代碼表版本|
|`diagnosis_code`|text|是|回查當時醫療診斷|
|`confirmed_on`|date|是|定位確診日期|
|`recorded_at`|timestamptz|是|限制可採用的知悉時點|
|`state_code`|text|是|區分有效聲明與撤回|

<a id="tbl-diagnosis_sources"></a>

#### `diagnosis_sources`　診斷版本來源

支持某版診斷的一份原件

|欄位|型別|必填|必要性|
|---|---|---|---|
|`fact_version_id`|uuid|是|固定當時採信的診斷版本|
|`evidence_id`|uuid|是|連回不可變原件或判斷紀錄|

<a id="tbl-procedures"></a>

#### `procedures`　手術及處置

一次實際處置或手術

現況由 [`h_procedures`](#tbl-h_procedures) 投影，只許直接遞增更新鎖。PK `(procedure_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`procedure_id` PK|`uuid`|是|處置鍵|同日同術式可重複實施|
|`incident_party_id` FK|`uuid`|是|事故鍵|連到受術者及事件|
|`procedure_scheme`|`text`|是|代碼表識別|界定碼值適用範圍|
|`procedure_version`|`text`|是|代碼表版本|區分相同碼值的不同版本|
|`procedure_code`|`text`|是|處置碼|查對適用手術給付|
|`performed_on`|`date`|是|實施日|判斷保障期間及同日給付限制|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

- `(incident_party_id)` → `incident_parties(incident_party_id)`

<a id="tbl-assessments"></a>

#### `assessments`　臨床評估

一次臨床評估

現況由 [`h_assessments`](#tbl-h_assessments) 投影，只許直接遞增更新鎖。PK `(assessment_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`care_encounter_id`|`uuid`|否|受診就醫鍵，物件型核付須連到所採獸醫就醫|
|`assessment_id` PK|`uuid`|是|評估鍵|同日重測仍需區別|
|`incident_party_id` FK|`uuid`|是|事故鍵|確認被評估人及事件|
|`assessed_on`|`date`|是|評估日|判斷結果適用時點|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

- `(incident_party_id)` → `incident_parties(incident_party_id)`

<a id="tbl-assessment_metrics"></a>

#### `assessment_metrics`　量表指標

某版量表的一項指標

追加。PK `(instrument_scheme, instrument_code, version_code, metric_code)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`instrument_scheme` PK|`text`|是|代碼表識別|界定碼值適用範圍|
|`instrument_code` PK|`text`|是|量表碼|辨別採用哪一套量表|
|`version_code` PK|`text`|是|版次|避免不同計分規則混用|
|`metric_code` PK|`text`|是|指標碼|區分各分項與報告總分|

<a id="tbl-assessment_results"></a>

#### `assessment_results`　量測結果

一次評估的一項量測結果

現況由 [`h_assessment_results`](#tbl-h_assessment_results) 投影，只許直接遞增更新鎖。PK `(assessment_id, instrument_scheme, instrument_code, version_code, metric_code)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`assessment_id` PK FK|`uuid`|是|評估鍵|同次評估可有多項量測|
|`instrument_scheme` PK FK|`text`|是|代碼表識別|界定碼值適用範圍|
|`instrument_code` PK FK|`text`|是|量表碼|同一次評估可使用不同量表|
|`version_code` PK FK|`text`|是|版次|指向當時適用的計分版本|
|`metric_code` PK FK|`text`|是|指標碼|辨認這筆數值對應的量測項目|
|`measurement`|`numeric(16,6)`|是|實測數值|保留報告所載分數供核定|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

- `(assessment_id)` → `assessments(assessment_id)`
- `(instrument_scheme, instrument_code, version_code, metric_code)` → `assessment_metrics(instrument_scheme, instrument_code, version_code, metric_code)`

<a id="dict-15a"></a>

### 15a　事故時點、治療場次與部位

<a id="tbl-incident_windows"></a>

#### `incident_windows`　事故時間區間

保留事故原始時間精度，同次治療可有多個處置及多個部位。

追加。PK `(revision_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`revision_id`|`uuid`|是|事故修訂鍵|
|`started_at`|`timestamptz`|是|發生時點或已知下界|
|`ended_at`|`timestamptz`|否|發生上界，確切單一時點留空|
|`zone_name`|`text`|是|來源所在地時區，重建當地日期|

- `(revision_id)` → `incident_revisions` 事故版本

<a id="tbl-procedure_sessions"></a>

#### `procedure_sessions`　診療場次

保留事故原始時間精度，同次治療可有多個處置及多個部位。

追加。PK `(session_id)`UK `(encounter_id, session_no)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`session_id`|`uuid`|是|同次診療識別鍵|
|`encounter_id`|`uuid`|是|對應實際就醫|
|`session_no`|`int4`|是|同次就醫內的場次序號|

- `(encounter_id)` → `medical_encounters` 就醫紀錄

<a id="tbl-procedure_encounters"></a>

#### `procedure_encounters`　處置場次歸屬

保留事故原始時間精度，同次治療可有多個處置及多個部位。

追加。PK `(change_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`change_id`|`uuid`|是|處置版本鍵，固定當次場次|
|`session_id`|`uuid`|是|由場次回查就醫|

- `(change_id)` → `h_procedures` 處置版本
- `(session_id)` → `procedure_sessions` 診療場次

<a id="tbl-procedure_sites"></a>

#### `procedure_sites`　處置部位

保留事故原始時間精度，同次治療可有多個處置及多個部位。

追加。PK `(change_id, site_scheme, site_version, site_code, side_code)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`change_id`|`uuid`|是|處置版本鍵|
|`site_scheme`|`text`|是|代碼表識別|
|`site_version`|`text`|是|代碼表版本|
|`site_code`|`text`|是|解剖部位代碼|
|`side_code`|`text`|是|側別代碼，未知與不適用分列|

- `(change_id)` → `h_procedures` 處置版本

<a id="dict-15r"></a>

### 15r　非人身標的受診歸屬

事故關係人仍是飼主或其他主體，受診標的隨就醫版本保存。

<a id="tbl-encounter_objects"></a>

#### `encounter_objects`　就醫版本受診標的

區分同一飼主在同一事故的不同受診標的。 僅新增。候選鍵 (change_id)。

|欄位|型別|必填|用途與必要性|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|採用的就醫版本|h_medical_encounters.change_id|
|`subject_id`|`uuid`|是|實際受診的承保物件|subject_properties.subject_id|
|`evidence_id`|`uuid`|是|證明標的身分的診療憑證|evidence_records.evidence_id|

<a id="dict-16"></a>

### 16　通用費用憑證與分攤

<a id="tbl-expense_documents"></a>

#### `expense_documents`　費用憑證

[BR-82](#expense82)　由型別歷程投影。主鍵 `(receipt_ref)`。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`external_key`|`text`|是|開立者範圍的原件識別，跨通路共用|
|`receipt_ref` PK|`text`|是|憑證鍵，內部穩定識別，跨次送件沿用，避免不同開立者票號碰撞|
|`issuer_party_id` FK|`uuid`|是|開立主體鍵，識別個人或組織，與受損人及受款人分開|
|`issued_on` |`date`|是|開立日，辨別開票時點與事故日、付款日及收件日|
|`currency_code` |`text`|是|原幣，界定憑證各行與分攤金額單位|
|`lock_version` |`bigint`|是|樂觀鎖版次，防止覆蓋其他寫入|

- `(issuer_party_id)` → `parties(party_id)`

<a id="tbl-expense_lines"></a>

#### `expense_lines`　費用明細

[BR-82](#expense82)　由型別歷程投影。主鍵 `(receipt_ref, line_no)`。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`receipt_ref` PK, FK|`text`|是|憑證鍵，內部穩定識別，跨次送件沿用，避免不同開立者票號碰撞|
|`line_no` PK|`integer`|是|原件行號，區分同憑證多項同類費用|
|`expense_scheme` |`text`|是|代碼表識別|
|`expense_version` |`text`|是|代碼表版本|
|`expense_code` |`text`|是|費用分類碼，供不同條款判斷適用範圍|
|`line_amount` |`numeric(22,4)`|是|原列金額，分攤上限，付款及核定另行查證|
|`lock_version` |`bigint`|是|樂觀鎖版次，防止覆蓋其他寫入|

- `(receipt_ref)` → `expense_documents(receipt_ref)`

<a id="tbl-expense_losses"></a>

#### `expense_losses`　費用分攤與損失

[BR-82](#expense82)　由型別歷程投影。主鍵 `(receipt_ref, line_no, split_no)`。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`receipt_ref` PK, FK|`text`|是|憑證鍵，內部穩定識別，跨次送件沿用，避免不同開立者票號碰撞|
|`line_no` PK, FK|`integer`|是|原件行號，區分同憑證多項同類費用|
|`split_no` PK, FK|`integer`|是|行內分攤序號，同一行可拆給不同用途，未拆時用 1|
|`loss_id` FK|`uuid`|是|損失鍵，區分財物及責任損失|

- `(loss_id)` → `losses(loss_id)`
- `(receipt_ref, line_no, split_no)` → `expense_allocations(receipt_ref, line_no, split_no)`

<a id="tbl-expense_encounters"></a>

#### `expense_encounters`　費用分攤與就醫

[BR-82](#expense82)　由型別歷程投影。主鍵 `(receipt_ref, line_no, split_no)`。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`receipt_ref` PK, FK|`text`|是|憑證鍵，內部穩定識別，跨次送件沿用，避免不同開立者票號碰撞|
|`line_no` PK, FK|`integer`|是|原件行號，區分同憑證多項同類費用|
|`split_no` PK, FK|`integer`|是|行內分攤序號，同一行可拆給不同用途，未拆時用 1|
|`encounter_id` FK|`uuid`|是|就醫鍵，確定此分攤所屬的實際就醫紀錄|

- `(encounter_id)` → `medical_encounters(encounter_id)`
- `(receipt_ref, line_no, split_no)` → `expense_allocations(receipt_ref, line_no, split_no)`

<a id="tbl-item_expenses"></a>

#### `item_expenses`　申請項目與費用明細

[BR-82](#expense82)　由型別歷程投影。主鍵 `(item_id, receipt_ref, line_no)`。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`item_id` PK, FK|`uuid`|是|申請項目鍵，逐項界定可查驗的原行|
|`receipt_ref` PK, FK|`text`|是|憑證鍵，內部穩定識別，跨次送件沿用，避免不同開立者票號碰撞|
|`line_no` PK, FK|`integer`|是|原件行號，區分同憑證多項同類費用|

- `(item_id)` → `submission_items(item_id)`
- `(receipt_ref, line_no)` → `expense_lines(receipt_ref, line_no)`

<a id="tbl-expense_allocations"></a>

#### `expense_allocations`　費用分攤

[BR-82](#expense82)　只追加。主鍵 `(receipt_ref, line_no, split_no)`。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`replaces_split`|`integer`|否|同一行被取代的分攤序號，首次留空|
|`replacement_code`|`text`|否|更正或撤回時必填|
|`receipt_ref` PK, FK|`text`|是|憑證鍵，內部穩定識別，跨次送件沿用，避免不同開立者票號碰撞|
|`line_no` PK, FK|`integer`|是|原件行號，區分同憑證多項同類費用|
|`split_no` PK|`integer`|是|行內分攤序號，同一行可拆給不同用途，未拆時用 1|
|`amount` |`numeric(22,4)`|是|分攤原幣額，限制各次認列及同池合計|

- `(receipt_ref, line_no)` → `expense_lines(receipt_ref, line_no)`

<a id="dict-16h1"></a>

### 16h1　醫療版本明細 1

BR-54　版本內容與現況共用欄位語意，異動鍵固定各次紀錄。

<a id="tbl-h_medical_encounters"></a>

#### `h_medical_encounters`　就醫紀錄歷程

保存 medical_encounters 每次完整事實。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`encounter_id`|`uuid`|是|就醫鍵|—|
|`incident_party_id`|`uuid`|是|事故鍵|incident_parties.incident_party_id|
|`encounter_type`|`text`|是|就醫類別|—|
|`facility_ref`|`text`|否|院所參照|—|
|`started_on`|`date`|是|就醫起日|—|
|`ended_on`|`date`|否|就醫迄日|—|

<a id="tbl-h_ward_segments"></a>

#### `h_ward_segments`　病房區段歷程

保存 ward_segments 每次完整事實。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`encounter_id`|`uuid`|是|住院鍵|medical_encounters.encounter_id|
|`started_at`|`timestamptz`|是|入房時間|—|
|`ended_at`|`timestamptz`|否|離房時間|—|
|`ward_scheme`|`text`|是|代碼表識別|界定碼值適用範圍|
|`ward_version`|`text`|是|代碼表版本|區分相同碼值的不同版本|
|`ward_code`|`text`|是|病房類別|—|

<a id="tbl-h_item_stays"></a>

#### `h_item_stays`　請求項目與住院歷程

保存 item_stays 每次建立與撤銷。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`item_id`|`uuid`|是|理賠請求項目鍵|submission_items.item_id|
|`encounter_id`|`uuid`|是|住院鍵|medical_encounters.encounter_id|

<a id="tbl-h_procedures"></a>

#### `h_procedures`　手術及處置歷程

保存 procedures 每次完整事實。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`procedure_id`|`uuid`|是|處置鍵|—|
|`incident_party_id`|`uuid`|是|事故鍵|incident_parties.incident_party_id|
|`procedure_scheme`|`text`|是|代碼表識別|界定碼值適用範圍|
|`procedure_version`|`text`|是|代碼表版本|區分相同碼值的不同版本|
|`procedure_code`|`text`|是|處置碼|—|
|`performed_on`|`date`|是|實施日|—|

<a id="tbl-h_assessments"></a>

#### `h_assessments`　臨床評估歷程

保存 assessments 每次完整事實。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`care_encounter_id`|`uuid`|否|受診就醫鍵，物件型核付須連到所採獸醫就醫|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`assessment_id`|`uuid`|是|評估鍵|—|
|`incident_party_id`|`uuid`|是|事故鍵|incident_parties.incident_party_id|
|`assessed_on`|`date`|是|評估日|—|

<a id="dict-16h2"></a>

### 16h2　費用與就醫關聯歷程

BR-54　版本內容與現況共用欄位語意，異動鍵固定各次紀錄。

<a id="tbl-h_assessment_results"></a>

#### `h_assessment_results`　量測結果歷程

保存 assessment_results 每次完整事實。 僅新增。鍵 (change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`change_id`|`uuid`|是|唯一異動|fact_changes.change_id|
|`assessment_id`|`uuid`|是|評估鍵|assessments.assessment_id|
|`instrument_scheme`|`text`|是|代碼表識別|界定碼值適用範圍|
|`instrument_code`|`text`|是|量表碼|assessment_metrics.instrument_code|
|`version_code`|`text`|是|版次|assessment_metrics.version_code|
|`metric_code`|`text`|是|指標碼|assessment_metrics.metric_code|
|`measurement`|`numeric(16,6)`|是|實測數值|—|

<a id="tbl-h_expense_documents"></a>

#### `h_expense_documents`　費用憑證歷程

[BR-82](#expense82)　只追加。主鍵 `(change_id)`。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`external_key`|`text`|是|開立者範圍的原件識別，跨通路共用|
|`change_id` PK, FK|`uuid`|是|異動鍵，保存生效時間、登錄時間及多份來源|
|`receipt_ref` |`text`|是|憑證鍵，內部穩定識別，跨次送件沿用，避免不同開立者票號碰撞|
|`issuer_party_id` FK|`uuid`|是|開立主體鍵，識別個人或組織，與受損人及受款人分開|
|`issued_on` |`date`|是|開立日，辨別開票時點與事故日、付款日及收件日|
|`currency_code` |`text`|是|原幣，界定憑證各行與分攤金額單位|

- `(change_id)` → `fact_changes(change_id)`
- `(issuer_party_id)` → `parties(party_id)`

<a id="tbl-h_expense_lines"></a>

#### `h_expense_lines`　費用明細歷程

[BR-82](#expense82)　只追加。主鍵 `(change_id)`。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`change_id` PK, FK|`uuid`|是|異動鍵，保存生效時間、登錄時間及多份來源|
|`receipt_ref` FK|`text`|是|憑證鍵，內部穩定識別，跨次送件沿用，避免不同開立者票號碰撞|
|`line_no` |`integer`|是|原件行號，區分同憑證多項同類費用|
|`expense_scheme` |`text`|是|代碼表識別|
|`expense_version` |`text`|是|代碼表版本|
|`expense_code` |`text`|是|費用分類碼，供不同條款判斷適用範圍|
|`line_amount` |`numeric(22,4)`|是|原列金額，分攤上限，付款及核定另行查證|

- `(change_id)` → `fact_changes(change_id)`
- `(receipt_ref)` → `expense_documents(receipt_ref)`

<a id="tbl-h_expense_losses"></a>

#### `h_expense_losses`　費用分攤與損失歷程

[BR-82](#expense82)　只追加。主鍵 `(change_id)`。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`change_id` PK, FK|`uuid`|是|異動鍵，保存生效時間、登錄時間及多份來源|
|`receipt_ref` FK|`text`|是|憑證鍵，內部穩定識別，跨次送件沿用，避免不同開立者票號碰撞|
|`line_no` FK|`integer`|是|原件行號，區分同憑證多項同類費用|
|`split_no` FK|`integer`|是|行內分攤序號，同一行可拆給不同用途，未拆時用 1|
|`loss_id` FK|`uuid`|是|損失鍵，區分財物及責任損失|

- `(change_id)` → `fact_changes(change_id)`
- `(loss_id)` → `losses(loss_id)`
- `(receipt_ref, line_no, split_no)` → `expense_allocations(receipt_ref, line_no, split_no)`

<a id="tbl-h_expense_encounters"></a>

#### `h_expense_encounters`　費用分攤與就醫歷程

[BR-82](#expense82)　只追加。主鍵 `(change_id)`。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`change_id` PK, FK|`uuid`|是|異動鍵，保存生效時間、登錄時間及多份來源|
|`receipt_ref` FK|`text`|是|憑證鍵，內部穩定識別，跨次送件沿用，避免不同開立者票號碰撞|
|`line_no` FK|`integer`|是|原件行號，區分同憑證多項同類費用|
|`split_no` FK|`integer`|是|行內分攤序號，同一行可拆給不同用途，未拆時用 1|
|`encounter_id` FK|`uuid`|是|就醫鍵，確定此分攤所屬的實際就醫紀錄|

- `(change_id)` → `fact_changes(change_id)`
- `(encounter_id)` → `medical_encounters(encounter_id)`
- `(receipt_ref, line_no, split_no)` → `expense_allocations(receipt_ref, line_no, split_no)`

<a id="tbl-h_item_expenses"></a>

#### `h_item_expenses`　申請項目與費用明細歷程

[BR-82](#expense82)　只追加。主鍵 `(change_id)`。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`change_id` PK, FK|`uuid`|是|異動鍵，保存生效時間、登錄時間及多份來源|
|`item_id` FK|`uuid`|是|申請項目鍵，逐項界定可查驗的原行|
|`receipt_ref` FK|`text`|是|憑證鍵，內部穩定識別，跨次送件沿用，避免不同開立者票號碰撞|
|`line_no` FK|`integer`|是|原件行號，區分同憑證多項同類費用|

- `(change_id)` → `fact_changes(change_id)`
- `(item_id)` → `submission_items(item_id)`
- `(receipt_ref, line_no)` → `expense_lines(receipt_ref, line_no)`

<a id="dict-17"></a>

### 17　損失與責任

<a id="tbl-losses"></a>

#### `losses`　損失

一名事故關係人主張的一項損失

現況由 [`h_losses`](#tbl-h_losses) 投影，只許直接遞增更新鎖。PK `(loss_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`loss_id` PK|`uuid`|是|損失鍵|同人同物同類損失可分多項查勘|
|`incident_party_id` FK|`uuid`|是|受損當事人|串聯同次事故的自然人或組織|
|`object_id` FK|`uuid`|否|受損財物|財損必填，人傷或純經濟損失可無實體標的|
|`loss_kind`|`text`|是|損失種類|區分財物損害、人傷與其他經濟損失|
|`lock_version`|`bigint`|是|更新鎖版次，初值 1|避免舊值覆寫|

- `(incident_party_id)` → `incident_parties(incident_party_id)`
- `(object_id)` → `risk_objects(object_id)`

<a id="tbl-item_losses"></a>

#### `item_losses`　請求項目與損失

一項給付請求涉及的一項損失

由 [`h_item_losses`](#tbl-h_item_losses) 投影，承辦人僅能追加建立或撤銷事件。PK `(item_id, loss_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`item_id` PK FK|`uuid`|是|項目鍵|同份送件可分人傷及財損提出|
|`loss_id` PK FK|`uuid`|是|損失鍵|同一損失可涉及多種保障|

- `(item_id)` → `submission_items(item_id)`
- `(loss_id)` → `losses(loss_id)`

<a id="tbl-review_unit_losses"></a>

#### `review_unit_losses`　審理單元與損失

一個審理單元審查的一項損失

由 [`h_review_unit_losses`](#tbl-h_review_unit_losses) 投影，承辦人僅能追加建立或撤銷事件。PK `(review_unit_id, loss_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`review_unit_id` PK FK|`uuid`|是|審理單元鍵|一案內不同保障分別審定|
|`loss_id` PK FK|`uuid`|是|損失鍵|只載入該項審理單元涵蓋的損害|

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(loss_id)` → `losses(loss_id)`

<a id="tbl-loss_assessment_evidence"></a>

#### `loss_assessment_evidence`　定損憑據

一筆定損項目引用的一份憑據

追加。PK `(decision_id, loss_id, evidence_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`decision_id` PK FK|`uuid`|是|理賠決定鍵|區別原理賠決定與重估所見憑據|
|`loss_id` PK FK|`uuid`|是|損失鍵|區分同案不同標的之估價與照片|
|`evidence_id` PK FK|`uuid`|是|憑據鍵|該次定損採用的查勘報告、照片或發票|

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(decision_id, loss_id)` → `decision_losses(decision_id, loss_id)`

<a id="tbl-liability_shares"></a>

#### `liability_shares`　賠償責任分攤

一次定損對一位責任方的認定

追加。PK `(decision_id, loss_id, party_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`decision_id` PK FK|`uuid`|是|理賠決定鍵|對應該次裁決|
|`loss_id` PK FK|`uuid`|是|損失鍵|各項損失的責任分攤可能不同|
|`party_id` PK FK|`uuid`|是|責任方|可為自然人或組織|
|`share_ratio`|`numeric(16,6)`|是|認定責任比例|記錄分攤依據，無法由賠款倒推|

- `(party_id)` → `parties(party_id)`
- `(decision_id, loss_id)` → `decision_losses(decision_id, loss_id)`

<a id="dict-18"></a>

### 18　給付要件認定

<a id="tbl-assessment_cases"></a>

#### `assessment_cases`　給付要件認定標的

追加。PK `(assessment_case_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`assessment_case_id`|uuid|是|跨次認定共用的標的鍵|
|`review_unit_id`|uuid|是|限定同一給付及事由|
|`criterion_ref`|text|是|固定適用判準版本|
|`assessment_ref`|text|是|區別同判準下不同病灶、部位或評估對象|

<a id="tbl-benefit_eligibility_assessments"></a>

#### `benefit_eligibility_assessments`　保險給付要件認定

追加。PK `(determination_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`determination_id`|uuid|是|區分同日甚至同時的判斷|
|`assessment_case_id`|uuid|是|回查標的及判準|
|`effective_on`|date|是|此次結果適用起日，可與初次確診日不同|
|`result_code`|text|是|由判準結果字典限定的本次結論|
|`assessed_at`|timestamptz|是|記錄何時作成判斷，控制理算可知範圍|
|`assessor_ref`|text|是|追溯審查者或規則引擎|

<a id="tbl-assessment_relations"></a>

#### `assessment_relations`　認定前後關係

追加。PK `(previous_id,replacement_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`previous_id`|uuid|是|原認定鍵，保留歷史依據|
|`replacement_id`|uuid|是|後次認定鍵，關係類型決定是否推翻原認定|
|`relation_type`|text|是|區分演變、更正、維持、撤銷、重評及比較|
|`reason_code`|text|是|說明判斷變更或比較理由|

<a id="tbl-assessment_evidence"></a>

#### `assessment_evidence`　給付要件認定憑據

認定引用的一份來源

|欄位|型別|必填|必要性|
|---|---|---|---|
|`determination_id`|uuid|是|引用認定版本|
|`evidence_id`|uuid|是|憑據版本，保留原件來源|

<a id="tbl-assessment_diagnoses"></a>

#### `assessment_diagnoses`　採信診斷

給付要件認定採信的一個診斷版本

|欄位|型別|必填|必要性|
|---|---|---|---|
|`determination_id`|uuid|是|引用條款認定|
|`fact_version_id`|uuid|是|固定當時採信的診斷版本|

<a id="tbl-assessment_procedures"></a>

#### `assessment_procedures`　採信手術

認定採用的一次手術

|欄位|型別|必填|必要性|
|---|---|---|---|
|`determination_id`|uuid|是|引用認定版本|
|`procedure_id`|uuid|是|區分同次事故多次手術|

<a id="tbl-assessment_observations"></a>

#### `assessment_observations`　採信量測

給付要件認定引用的一筆量測

|欄位|型別|必填|必要性|
|---|---|---|---|
|`determination_id`|uuid|是|引用認定版本|
|`assessment_id`|uuid|是|原量測紀錄|
|`instrument_scheme`|text|是|代碼表識別|
|`instrument_code`|text|是|量表|
|`version_code`|text|是|量表版本|
|`metric_code`|text|是|量測項目|

<a id="dict-18a"></a>

### 18a　契約給付事件與持續資格

<a id="tbl-benefit_event_groups"></a>

#### `benefit_event_groups`　給付事件認定群組

同一事故或住院可依不同條款及目的分組。每次重審另建群組並固定來源。

追加。PK `(event_group_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`event_group_id`|`uuid`|是|本次分組鍵|
|`clause_version_id`|`uuid`|是|適用條款版本|
|`purpose`|`text`|是|分組目的，區別事故、住院或自負額|
|`window_start`|`timestamptz`|否|時間窗起點，僅計時條件需要|
|`window_end`|`timestamptz`|否|時間窗終點，與起點成對|
|`determined_at`|`timestamptz`|是|作成分組的時點|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(clause_version_id)` → `clause_versions` 保險條款版本
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-benefit_event_encounters"></a>

#### `benefit_event_encounters`　群組就醫明細

同一事故或住院可依不同條款及目的分組。每次重審另建群組並固定來源。

追加。PK `(event_group_id, encounter_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`event_group_id`|`uuid`|是|給付事件認定群組鍵|
|`encounter_id`|`uuid`|是|固定納入的就醫紀錄|

- `(event_group_id)` → `benefit_event_groups` 給付事件認定群組
- `(encounter_id)` → `medical_encounters` 就醫紀錄

<a id="tbl-benefit_event_incidents"></a>

#### `benefit_event_incidents`　群組事故明細

同一事故或住院可依不同條款及目的分組。每次重審另建群組並固定來源。

追加。PK `(event_group_id, revision_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`event_group_id`|`uuid`|是|給付事件認定群組鍵|
|`revision_id`|`uuid`|是|固定納入的事故紀錄|

- `(event_group_id)` → `benefit_event_groups` 給付事件認定群組
- `(revision_id)` → `incident_revisions` 事故版本

<a id="tbl-benefit_event_procedures"></a>

#### `benefit_event_procedures`　群組處置明細

同一事故或住院可依不同條款及目的分組。每次重審另建群組並固定來源。

追加。PK `(event_group_id, procedure_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`event_group_id`|`uuid`|是|給付事件認定群組鍵|
|`procedure_id`|`uuid`|是|固定納入的處置紀錄|

- `(event_group_id)` → `benefit_event_groups` 給付事件認定群組
- `(procedure_id)` → `procedures` 手術及處置

<a id="tbl-qualification_intervals"></a>

#### `qualification_intervals`　持續資格認定期間

同一事故或住院可依不同條款及目的分組。每次重審另建群組並固定來源。

追加。PK `(interval_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`interval_id`|`uuid`|是|資格認定區段鍵|
|`determination_id`|`uuid`|是|所依條款認定|
|`purpose`|`text`|是|等待、免責或持續資格|
|`threshold_on`|`date`|否|條款計算的屆滿日|
|`result_code`|`text`|是|持續 CONTINUOUS、未滿期 NOT_MATURED 或中斷 INTERRUPTED|
|`valid_from`|`date`|是|起日，含當日|
|`valid_until`|`date`|否|迄日，不含當日|
|`recorded_at`|`timestamptz`|是|登錄時間，還原當時已知內容|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(determination_id)` → `benefit_eligibility_assessments` 保險給付要件認定
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="dict-18b"></a>

### 18b　給付選擇與互斥範圍

<a id="tbl-election_scopes"></a>

#### `election_scopes`　互斥給付範圍

同一互斥範圍內，一個選項可含多個給付項次。保留選擇、撤回或條款強制適用的依據。

追加。PK `(scope_id)`UK `(scope_ref)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`scope_id`|`uuid`|是|互斥判斷鍵|
|`scope_ref`|`text`|是|由契約、對象、事件及條款目的確定的穩定參照|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-benefit_election_items"></a>

#### `benefit_election_items`　給付選項明細

同一互斥範圍內，一個選項可含多個給付項次。保留選擇、撤回或條款強制適用的依據。

追加。PK `(scope_id, review_unit_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`scope_id`|`uuid`|是|互斥範圍鍵|
|`review_unit_id`|`uuid`|是|屬於選項的審理單元|
|`option_code`|`text`|是|同一選項可共同核給的項次分組|

- `(scope_id)` → `election_scopes` 互斥給付範圍
- `(review_unit_id)` → `claim_review_units` 理賠審理單元

<a id="tbl-benefit_elections"></a>

#### `benefit_elections`　給付選擇歷程

同一互斥範圍內，一個選項可含多個給付項次。保留選擇、撤回或條款強制適用的依據。

追加。PK `(election_id)`UK `(scope_id, chosen_at)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`election_id`|`uuid`|是|選擇版本鍵|
|`scope_id`|`uuid`|是|互斥範圍鍵|
|`actor_id`|`uuid`|是|選擇者或條款裁定機構|
|`principal_id`|`uuid`|否|選擇權人，純條款互斥可省略|
|`chosen_option`|`text`|否|有效選項，撤回時留空|
|`chosen_at`|`timestamptz`|是|選擇或撤回作成時間|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(scope_id)` → `election_scopes` 互斥給付範圍
- `(actor_id)` → `parties` 主體
- `(principal_id)` → `parties` 主體
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="dict-18c"></a>

### 18c　跨保單分攤與其他保險給付

<a id="tbl-other_insurance_coverages"></a>

#### `other_insurance_coverages`　其他保險承保資料

依原件記錄其他保單及實際給付。順位、收據及分攤金額可逐筆回查。

追加。PK `(other_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`other_id`|`uuid`|是|他保查證版本鍵|
|`insurer_id`|`uuid`|是|承保機構主體鍵|
|`contract_ref`|`text`|是|來源契約及承保項次參照|
|`local_coverage_id`|`uuid`|否|同公司其他契約的內部承保鍵|
|`insured_id`|`uuid`|是|受保或權益主體|
|`applied_at`|`timestamptz`|否|已查明的要保時間，未知留空|
|`insured_amount`|`numeric(22,4)`|否|查明的承保金額|
|`currency_code`|`text`|是|原契約幣別|
|`recorded_at`|`timestamptz`|是|查證登錄時間|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(insurer_id)` → `organizations` 組織
- `(local_coverage_id)` → `policy_coverages` 承保項目
- `(insured_id)` → `parties` 主體
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-other_insurance_payments"></a>

#### `other_insurance_payments`　其他保險給付紀錄

依原件記錄其他保單及實際給付。順位、收據及分攤金額可逐筆回查。

追加。PK `(payment_id)`UK `(external_event_id, recorded_at)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`payment_id`|`uuid`|是|給付通報版本鍵|
|`other_id`|`uuid`|是|他保查證鍵|
|`external_event_id`|`uuid`|是|固定付款事件鍵，更正不換鍵|
|`paid_amount`|`numeric(22,4)`|是|原幣給付，撤銷版為零|
|`recorded_at`|`timestamptz`|是|本版登錄時間|
|`proof_kind`|`text`|是|正本、副本或法定例外等類型|

- `(other_id)` → `other_insurance_coverages` 其他保險承保資料
- `(external_event_id)` → `external_payment_events` 他保付款事件

<a id="tbl-other_payment_evidence"></a>

#### `other_payment_evidence`　其他給付憑據

依原件記錄其他保單及實際給付。順位、收據及分攤金額可逐筆回查。

追加。PK `(payment_id, evidence_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`payment_id`|`uuid`|是|他保給付通報鍵|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(payment_id)` → `other_insurance_payments` 其他保險給付紀錄
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-other_payment_expenses"></a>

#### `other_payment_expenses`　他保給付費用分攤

依原件記錄其他保單及實際給付。順位、收據及分攤金額可逐筆回查。

追加。PK `(payment_id, receipt_ref, line_no)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`payment_id`|`uuid`|是|他保給付通報鍵|
|`receipt_ref`|`text`|是|收據參照|
|`line_no`|`int4`|是|收據行次|
|`amount`|`numeric(22,4)`|是|分攤至該費用行的原幣金額|

- `(payment_id)` → `other_insurance_payments` 其他保險給付紀錄
- `(receipt_ref, line_no)` → `expense_lines` 費用明細

<a id="dict-18d"></a>

### 18d　他保付款事件

<a id="tbl-external_payment_events"></a>

#### `external_payment_events`　他保付款事件

同一外部付款的通報、更正及撤銷共用一個事件鍵，獨立於他保契約查證版本。

追加。PK `(external_event_id)`UK `(issuer_ref, source_ref)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`external_event_id`|`uuid`|是|跨版本固定付款事件鍵|
|`issuer_ref`|`text`|是|來源系統識別，區隔不同通報者|
|`source_ref`|`text`|是|該來源內固定的原始付款識別|


<a id="dict-19v"></a>

### 19v　核定金額基礎、理算採用成員資格、理算交易快照

<a id="tbl-run_award_bases"></a>

#### `run_award_bases`　核定金額基礎

一次理算採用的倍率基礎條件。只追加。候選鍵 `(run_id)`，首組為 PK。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`award_cap`|`numeric(22,4)`|是|規則引擎依本次契約金額與倍率輸出的案件幣上限|
|`run_id` PK, FK|`uuid`|是|理算批次鍵，固定原判基礎|
|`coverage_term_id` FK|`uuid`|是|本次已採用的承保條件鍵，定位金額版本|

- `(run_id, coverage_term_id)` → `run_coverage_terms(run_id, coverage_term_id)`

<a id="tbl-run_memberships"></a>

#### `run_memberships`　理算採用成員資格

一批次一計畫一個採計日的成員版本。只追加。候選鍵 `(run_id, program_ref, basis_on)`，首組為 PK。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`run_id` PK, FK|`uuid`|是|理算批次鍵，固定原判基礎|
|`program_ref` PK, FK|`text`|是|限額制度鍵，分開多重上限|
|`basis_on` PK|`date`|是|採計日，查當日適用資格|
|`membership_id` FK|`uuid`|是|成員資格版本鍵，固定採用內容|

- `(run_id)` → `claim_calculations(run_id)`
- `(program_ref)` → `limit_programs(program_ref)`
- `(membership_id)` → `limit_memberships(membership_id)`

<a id="tbl-run_visibility"></a>

#### `run_visibility`　理算交易快照

理算建立時的資料庫交易可見範圍。只追加。候選鍵 `(run_id)`，首組為 PK。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`run_id` PK, FK|`uuid`|是|理算批次鍵，固定原判基礎|
|`reader_xid` |`xid8`|是|理算頂層交易鍵，辨識本交易|
|`read_snapshot` |`pg_snapshot`|是|讀取快照，區分起算時未提交的異動|

- `(run_id)` → `claim_calculations(run_id)`

<a id="dict-19"></a>

### 19　理算基準與採信

<a id="tbl-claim_calculations"></a>

#### `claim_calculations`　理賠理算

理賠理算，一個審理單元的一次試算或正式理算

追加。PK `(run_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`suggested_amount`|`numeric(22,4)`|否|理算服務含核准調整的案件幣建議額|無金額時留空|
|`run_id` PK|`uuid`|是|理算版本鍵|重算另建並保留舊結果|
|`review_unit_id` FK|`uuid`|是|審理單元鍵|核對適用保障及理賠幣別|
|`rule_version_id` FK|`uuid`|是|規則版本鍵|定位此次使用的規則包|
|`basis_on`|`date`|是|規則適用基準日|明示選版基準，可能採復效或到期日|
|`knowledge_at`|`timestamptz`|是|資料截止時點|支援依歷史認知重算|
|`calculated_at`|`timestamptz`|是|實算時點|區分事後重演與當時執行|
|`snapshot_id` FK|`uuid`|是|不可變採用事實包|還原當時實際日期、資料內容、選項與外部版本|
|`prepared_by`|`text`|是|經辦人|驗證與覆核人員分工|

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(rule_version_id)` → `calculation_rule_versions(rule_version_id)`
- `(snapshot_id)` → `evidence_records(evidence_id)`

<a id="tbl-run_basis_dates"></a>

#### `run_basis_dates`　理算基準日

本次理算採用的一個具名判斷日

追加。PK `(run_id, purpose, basis_on)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`run_id` PK FK|`uuid`|是|理算版本鍵|同一審理單元可因更正重算|
|`purpose` PK|`text`|是|用途|保障、團險及其他非額度判斷|
|`basis_on` PK|`date`|是|日期|同一用途允許多個歸屬日|
|`evidence_id` FK|`uuid`|是|日期依據|核對當時可取得的事實|

- `(run_id)` → `claim_calculations(run_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-run_coverage_terms"></a>

#### `run_coverage_terms`　理算採用承保條件

理算實際採用的條件鍵，歷史不隨新批改改寫。

追加。PK `(run_id, coverage_term_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|`uuid`|是|理算版本鍵，固定本次採用集合|
|`coverage_term_id`|`uuid`|是|承保條件鍵，固定當期金額集合|

- `(run_id)` → `claim_calculations` 理賠理算
- `(coverage_term_id)` → `coverage_terms` 承保條件歷程

<a id="tbl-run_clauses"></a>

#### `run_clauses`　理算採用條款

理算涵蓋的各筆條款適用紀錄，包含限制條款。

追加。PK `(run_id, coverage_clause_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|`uuid`|是|理算版本鍵，固定本次採用集合|
|`coverage_clause_id`|`uuid`|是|條款適用紀錄鍵，保留所採用版本與期間|

- `(run_id)` → `claim_calculations` 理賠理算
- `(coverage_clause_id)` → `coverage_clauses` 承保項目適用條款

<a id="tbl-run_terms"></a>

#### `run_terms`　修改條款判斷

理算對一個修改條款的判斷

追加。PK `(run_id, modifier_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`run_id` PK FK|`uuid`|是|理算版本鍵|凍結採用時點|
|`modifier_id` PK FK|`uuid`|是|條款鍵|逐條核對適用關係|
|`result_code`|`text`|是|結論|區別採用及排除|
|`reason_code`|`text`|否|取捨原因|記錄停效或優先條款|

- `(run_id)` → `claim_calculations(run_id)`
- `(modifier_id)` → `policy_coverages(coverage_id)`

<a id="tbl-run_group_basis"></a>

#### `run_group_basis`　團險理算依據

一次團險理算的資格結論。採認時必須同時提供任職、加保兩個版本鍵。排除時只寫原因並於核定前連結 run_evidence。尚未查明時不建列。追加。PK `(run_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|uuid|是|固定本次審理與 GROUP 基準日，一次只能有一種結果|
|`assignment_id`|uuid|採認時|區分兼任與轉調前後的單位|
|`enrollment_id`|uuid|採認時|鎖定本人或眷屬的加保期間|
|`exclusion_code`|text|排除時|保存未符合資格的理由，禁止空白|

- `run_id` → [理算](#tbl-claim_calculations)
- `assignment_id` → [任職版本](#tbl-party_assignments)
- `enrollment_id` → [加保版本](#tbl-group_enrollments)

<a id="tbl-run_identities"></a>

#### `run_identities`　理算採用身分查證

理算採用的身分查證裁定

追加。PK `(run_id, identity_entry_id, reviewed_at)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`run_id` PK FK|`uuid`|是|理算版本鍵|排除他次採用的不同結果|
|`identity_entry_id` PK FK|`uuid`|是|申報鍵|定位身分查證來源|
|`reviewed_at` PK FK|`timestamptz`|是|裁定時間|鎖定同號覆核版本|

- `(run_id)` → `claim_calculations(run_id)`
- `(identity_entry_id, reviewed_at)` → `identity_reviews(identity_entry_id, reviewed_at)`

<a id="tbl-run_incidents"></a>

#### `run_incidents`　理算採用事故

一次理算引用的事件認定

追加。PK `(run_id, revision_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`run_id` PK FK|`uuid`|是|理算版本鍵|重算可採不同版本|
|`revision_id` PK FK|`uuid`|是|事件認定鍵|日後更正不改當時採用的日期|

- `(run_id)` → `claim_calculations(run_id)`
- `(revision_id)` → `incident_revisions(revision_id)`

<a id="tbl-run_evidence"></a>

#### `run_evidence`　理算憑據

一次理算使用的一份輸入原件

追加。PK `(run_id, evidence_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`run_id` PK FK|`uuid`|是|理算版本鍵|保留各次計算使用的憑據集合|
|`evidence_id` PK FK|`uuid`|是|憑據鍵|定位當時原件版本|

- `(run_id)` → `claim_calculations(run_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-run_assessments"></a>

#### `run_assessments`　理算採信認定

追加。PK `(run_id,determination_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`basis_role`|text|是|區分本次、前次、基準與比較|
|`run_id`|uuid|是|定位本次理算|
|`determination_id`|uuid|是|固定理算實際採用的認定|

<a id="dict-19a"></a>

### 19a　理算採用的契約與事件依據

<a id="tbl-run_coverage_clocks"></a>

#### `run_coverage_clocks`　理算保障時點

以理算鍵固定條款服務選取的時間、期間、分組及選擇版本。

追加。PK `(run_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|`uuid`|是|理算版本鍵，固定採用依據|
|`basis_at`|`timestamptz`|是|條款指定的精確效力判斷時點|
|`zone_name`|`text`|是|契約當地時區|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(run_id)` → `claim_calculations` 理賠理算
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-run_periods"></a>

#### `run_periods`　理算契約期間

以理算鍵固定條款服務選取的時間、期間、分組及選擇版本。

追加。PK `(run_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|`uuid`|是|理算版本鍵，固定採用依據|
|`span_id`|`uuid`|是|對應承保期間及契約週年|
|`schedule_id`|`uuid`|否|繳費條件影響給付時指定|

- `(run_id)` → `claim_calculations` 理賠理算
- `(span_id)` → `coverage_periods` 承保期間
- `(schedule_id)` → `premium_payment_terms` 保費繳付約定

<a id="tbl-run_contract_values"></a>

#### `run_contract_values`　理算契約價值

以理算鍵固定條款服務選取的時間、期間、分組及選擇版本。

追加。PK `(run_id, measure_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|`uuid`|是|理算版本鍵，固定採用依據|
|`measure_id`|`uuid`|是|固定當次採用的契約價值鍵|

- `(run_id)` → `claim_calculations` 理賠理算
- `(measure_id)` → `contract_value_records` 契約價值紀錄

<a id="tbl-run_event_groups"></a>

#### `run_event_groups`　理算事件分組

以理算鍵固定條款服務選取的時間、期間、分組及選擇版本。

追加。PK `(run_id, event_group_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|`uuid`|是|理算版本鍵，固定採用依據|
|`event_group_id`|`uuid`|是|固定當次採用的事件分組鍵|

- `(run_id)` → `claim_calculations` 理賠理算
- `(event_group_id)` → `benefit_event_groups` 給付事件認定群組

<a id="tbl-run_qualifications"></a>

#### `run_qualifications`　理算持續資格

以理算鍵固定條款服務選取的時間、期間、分組及選擇版本。

追加。PK `(run_id, interval_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|`uuid`|是|理算版本鍵，固定採用依據|
|`interval_id`|`uuid`|是|固定當次採用的持續資格鍵|

- `(run_id)` → `claim_calculations` 理賠理算
- `(interval_id)` → `qualification_intervals` 持續資格認定期間

<a id="tbl-run_elections"></a>

#### `run_elections`　理算給付選擇

以理算鍵固定條款服務選取的時間、期間、分組及選擇版本。

追加。PK `(run_id, election_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|`uuid`|是|理算版本鍵，固定採用依據|
|`election_id`|`uuid`|是|固定當次採用的給付選擇鍵|

- `(run_id)` → `claim_calculations` 理賠理算
- `(election_id)` → `benefit_elections` 給付選擇歷程

<a id="dict-19p"></a>

### 19p　理算採用產險事實

BR-40　保留每次理算實際使用的事實版本。

<a id="tbl-run_pc_facts"></a>

#### `run_pc_facts`　理算採用產險事實

每次理算採用的事實各一列。 僅新增。鍵 (run_id, fact_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`run_id`|`uuid`|是|重現指定理算|claim_calculations.run_id|
|`fact_id`|`uuid`|是|鎖定採用版本|pc_facts.fact_id|

<a id="tbl-run_act_exclusions"></a>

#### `run_act_exclusions`　理算排除法律行為

每次理算逐筆說明未採候選的依據。 僅新增。鍵 (run_id, fact_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`run_id`|`uuid`|是|固定理算知識時點|run_evidence.run_id|
|`fact_id`|`uuid`|是|辨認被排除的行為|legal_acts.fact_id|
|`reason_code`|`text`|是|說明不適用原因|—|
|`evidence_id`|`uuid`|是|指定本次採信的排除依據|run_evidence.evidence_id|

<a id="tbl-run_object_dates"></a>

#### `run_object_dates`　標的採用事故時點

每個理算採用的標的事實與事故版本一列。 僅新增。鍵 (run_id, fact_id, revision_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`run_id`|`uuid`|是|指定採用理算|run_pc_facts.run_id, run_incidents.run_id|
|`fact_id`|`uuid`|是|位置或組成事實|run_pc_facts.fact_id|
|`revision_id`|`uuid`|是|已採事故版本以取得發生時點|run_incidents.revision_id|

<a id="dict-19h"></a>

### 19h　理算採用事實歷程

BR-55　同一次理算可以比較多個業務基準日。

<a id="tbl-run_fact_changes"></a>

#### `run_fact_changes`　理算事實版本

依每次理算與業務基準日固定採用版本。 僅新增。鍵 (run_id, change_id, used_on)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`run_id`|`uuid`|是|鎖定理算知識截止|claim_calculations.run_id|
|`change_id`|`uuid`|是|指向確切內容|fact_changes.change_id|
|`used_on`|`date`|是|判定業務有效版本|—|

<a id="dict-19r"></a>

### 19r　事實核對與重算封存

BR-57　核對採用數量、缺件或排除理由並凍結執行依據。

<a id="tbl-run_fact_checks"></a>

#### `run_fact_checks`　理算事實核對

每次理算逐類記載外部清單預期採用集合摘要及查核結果。 僅新增。鍵 (run_id, entity_name)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`run_id`|`uuid`|是|指定理算|run_evidence.run_id|
|`entity_name`|`text`|是|對應該規則需要的類別|—|
|`status_code`|`text`|是|採用缺少或排除|—|
|`expected_hash`|`text`|否|採用集合摘要，缺件或排除時留空|—|
|`reason_code`|`text`|否|缺件或排除的具體理由|—|
|`evidence_id`|`uuid`|是|固定採用清單或查核證據|run_evidence.evidence_id|

<a id="tbl-run_archives"></a>

#### `run_archives`　理算重現封存

每次理算一份執行清單。原件各自按內容雜湊尋址。 僅新增。鍵 (run_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`run_id`|`uuid`|是|連接原始快照及規則|claim_calculations.run_id|
|`engine_hash`|`text`|是|引擎與依賴映像|—|
|`rule_hash`|`text`|是|實際載入的規則組|—|
|`input_hash`|`text`|是|完整輸入與版本清單|—|
|`output_hash`|`text`|是|含人工調整理算結果|—|

<a id="dict-20"></a>

### 20　理算與前項給付

<a id="tbl-calculation_inputs"></a>

#### `calculation_inputs`　理算輸入

一次理算的一個具名輸入。依規則版與輸入角色限定型別，代碼須屬於該角色的判準版本。

追加。PK `(run_id, input_code, item_no)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`run_id` PK FK|`uuid`|是|理算版本鍵|與歷次重算隔離|
|`input_code` PK|`text`|是|輸入項目|由規則定義日數、費率、限額或資格等語意與單位|
|`item_no` PK|`integer`|是|同項次序|容納多次住院或多筆費用|
|`numeric_input`|`numeric(28,10)`|否|數值|保存當次實際採用的精度|
|`coded_input`|`text`|否|類別值|記錄核定等級或資格類別|

- `(run_id)` → `claim_calculations(run_id)`

<a id="tbl-input_evidence"></a>

#### `input_evidence`　理算輸入憑據

逐項理算輸入的來源

追加。PK `(run_id, input_code, item_no, evidence_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`run_id` PK FK|`uuid`|是|理算版本鍵|定位輸入集合|
|`input_code` PK FK|`text`|是|輸入碼|辨別工作能力、日數或其他輸入|
|`item_no` PK FK|`integer`|是|次序|同一輸入可有多筆|
|`evidence_id` PK FK|`uuid`|是|憑據鍵|同值可由多份原件佐證|

- `(run_id, input_code, item_no)` → `calculation_inputs(run_id, input_code, item_no)`
- `(run_id, evidence_id)` → `run_evidence(run_id, evidence_id)`

<a id="tbl-calculation_items"></a>

#### `calculation_items`　理算明細

理算明細，一筆有正負號的給付或扣減

追加。PK `(run_id, line_no)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`run_id` PK FK|`uuid`|是|理算版本鍵|限定該次計算|
|`line_no` PK|`integer`|是|步驟序號|保留規則執行順序|
|`component_code`|`text`|是|金額項目|辨識日額、加成、自負額及限額扣減|
|`amount`|`numeric(22,4)`|是|理賠幣增減額|重現步驟的取整結果|

- `(run_id)` → `claim_calculations(run_id)`

<a id="tbl-calculation_prior_awards"></a>

#### `calculation_prior_awards`　理算引用的其他項目核定

追加。PK `(run_id,source_decision_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|uuid|是|需核對其他給付的理算|
|`source_decision_id`|uuid|是|固定其他項目已封存的核定版本|
|`line_no`|integer|否|有扣抵時追到負額理算行，純比較時留空|

<a id="tbl-calculation_adjustments"></a>

#### `calculation_adjustments`　理算調整

一次理算的一筆人工修正

追加。PK `(run_id, adjustment_no)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`run_id` PK FK|`uuid`|是|理算版本鍵|限定人工修正適用的計算|
|`adjustment_no` PK|`integer`|是|調整序號|同次理算可多次調整|
|`delta_amount`|`numeric(22,4)`|是|理賠幣差額|保留規則原值並另計修正|
|`reason_code`|`text`|是|修正理由|辨明偏離規則的原因|
|`actor_ref`|`text`|是|經辦人|核對人工調整授權|

- `(run_id)` → `claim_calculations(run_id)`

<a id="tbl-run_expenses"></a>

#### `run_expenses`　理算認列費用

[BR-82](#expense82)　只追加。主鍵 `(run_id, receipt_ref, line_no, split_no)`。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`converted_amount`|`numeric(22,4)`|否|異幣必填，理算服務逐分攤換算的案件幣金額，同幣留空|
|`expense_item_id` FK|`uuid`|是|本次認列採用的申請項目，避免同單元錯接|
|`expense_rate`|`numeric`（限小數 14 位）|否|異幣必填，每單位原幣可換案件幣金額|
|`rate_on`|`date`|否|異幣匯率適用日|
|`rate_scale`|`integer`|否|異幣換算後保留零至四位小數|
|`rate_evidence_id`|`uuid`|否|異幣匯率來源，須由同批次採用|
|`run_id` PK, FK|`uuid`|是|理算鍵，鎖定審理單元與規則版本|
|`receipt_ref` PK, FK|`text`|是|憑證鍵，內部穩定識別，跨次送件沿用，避免不同開立者票號碰撞|
|`line_no` PK, FK|`integer`|是|原件行號，區分同憑證多項同類費用|
|`split_no` PK, FK|`integer`|是|行內分攤序號，同一行可拆給不同用途，未拆時用 1|
|`recognized` |`numeric(22,4)`|是|認列額，按本次理算保留採認金額|

- `(run_id)` → `claim_calculations(run_id)`
- `(receipt_ref, line_no, split_no)` → `expense_allocations(receipt_ref, line_no, split_no)`

<a id="tbl-benefit_eligibility_periods"></a>

#### `benefit_eligibility_periods`　持續給付資格期間

一次理算所採用的一段持續給付資格

追加。PK `(run_id, valid_from)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`run_id` PK FK|`uuid`|是|理算版本鍵|定位採認的時點、證據與規則|
|`valid_from` PK|`date`|是|資格起日|區分同案多段停復付|
|`valid_until`|`date`|否|資格迄日不含|限定本段效力，未結束留空|
|`state_code`|`text`|是|資格結果|辨別全額、部分或停付|

- `(run_id)` → `claim_calculations(run_id)`

<a id="tbl-run_limits"></a>

#### `run_limits`　理算限額用量

一次理算決定的額度應占用量

追加。PK `(run_id, account_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`run_id` PK FK|`uuid`|是|理算版本鍵|凍結核定前的額度依據|
|`account_ref` PK FK|`text`|是|帳戶鍵|每項上限各自處理|
|`target_usage`|`numeric(22,4)`|是|本版絕對占用量|前後版逐帳戶比對，跨期自動得出應移轉量|
|`basis_ref`|`text`|是|計算依據|含零耗用也須有可重演憑據|

- `(run_id)` → `claim_calculations(run_id)`
- `(account_ref)` → `limit_accounts(account_ref)`

<a id="tbl-limit_bases"></a>

#### `limit_bases`　限額分攤依據

每項限額計畫適用的一筆來源分攤

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|uuid|是|理算版本鍵|
|`program_ref`|text|是|適用限額計畫|
|`basis_on`|date|是|決定帳戶期間|
|`evidence_id`|uuid|是|憑據版本，保留原件來源|
|`source_line`|text|是|來源內明細識別|
|`usage_qty`|numeric(22,4)|是|該明細按規則認列的用量|

<a id="dict-20a"></a>

### 20a　分攤與理算步驟

<a id="tbl-run_other_payments"></a>

#### `run_other_payments`　理算採用他保給付

先核對他保順位與已付，再由運算明細及相依行還原計算順序。

追加。PK `(run_id, payment_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|`uuid`|是|理算版本鍵，固定採用依據|
|`payment_id`|`uuid`|是|他保給付通報鍵|
|`recognized`|`numeric(22,4)`|是|換算案件幣別後實際納入的金額|
|`exchange_evidence_id`|`uuid`|否|異幣換算憑據，同幣時留空|

- `(exchange_evidence_id)` → `evidence_records` 來源憑據
- `(run_id)` → `claim_calculations` 理賠理算
- `(payment_id)` → `other_insurance_payments` 其他保險給付紀錄

<a id="tbl-coordination_shares"></a>

#### `coordination_shares`　跨契約責任分攤

先核對他保順位與已付，再由運算明細及相依行還原計算順序。

追加。PK `(run_id, other_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|`uuid`|是|理算版本鍵，固定採用依據|
|`other_id`|`uuid`|是|參與分攤的契約版本鍵|
|`priority_no`|`int4`|是|要保順位，相同或無法區分時可同順位|
|`share_amount`|`numeric(22,4)`|是|案件幣別分攤責任|
|`refund_amount`|`numeric(22,4)`|否|應退還的超額保費|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(run_id)` → `claim_calculations` 理賠理算
- `(other_id)` → `other_insurance_coverages` 其他保險承保資料
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-calculation_steps"></a>

#### `calculation_steps`　理算運算步驟

先核對他保順位與已付，再由運算明細及相依行還原計算順序。

追加。PK `(run_id, step_no)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|`uuid`|是|理算版本鍵，固定採用依據|
|`step_no`|`int4`|是|運算順序|
|`operation_code`|`text`|是|規則包定義的運算|
|`rounding_code`|`text`|是|進位規則或不進位|
|`step_result`|`numeric(22,4)`|是|步驟結果，供下游引用|
|`line_no`|`int4`|否|計入總額時對應的理算行|

- `(run_id)` → `claim_calculations` 理賠理算
- `(run_id, line_no)` → `calculation_items` 理算明細

<a id="tbl-step_operands"></a>

#### `step_operands`　理算運算元

一次理算步驟的一個運算位置。追加。PK `(run_id, step_no, operand_no)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|uuid|是|限制來源與使用端必須同一次理算|
|`step_no`|integer|是|辨識使用這個值的步驟|
|`operand_no`|integer|是|正整數，固定減法或除法等運算順序|
|`prior_step`|integer|使用前步結果時|嚴格小於當前步驟，排除自引及循環|
|`input_code`|text|使用原始輸入時|固定運算元值的來源種類|
|`item_no`|integer|使用原始輸入時|同類輸入有多筆時指定項次|

- `(run_id, step_no)` 及 `(run_id, prior_step)` → [理算步驟](#tbl-calculation_steps)
- `(run_id, input_code, item_no)` → [理算輸入](#tbl-calculation_inputs)

<a id="dict-20b"></a>

### 20b　分段理算與契約更正

<a id="tbl-calculation_segments"></a>

#### `calculation_segments`　理算期間明細

每段可另選契約年度、承保條件與計算步驟。追溯更正保留原件及各理算採用的處理方式。

追加。PK `(run_id, step_no)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|`uuid`|是|理算鍵|
|`step_no`|`int4`|是|本段對應的計算步驟|
|`span_id`|`uuid`|是|本段所屬承保期間|
|`coverage_term_id`|`uuid`|是|分段採用的承保條件版本|
|`from_on`|`date`|是|起算日，包含|
|`until_on`|`date`|是|截止日，不包含|

- `(span_id)` → `coverage_periods` 承保期間
- `(coverage_term_id)` → `coverage_terms` 承保條件歷程
- `(run_id, step_no)` → `calculation_steps` 理算運算步驟

<a id="tbl-run_corrections"></a>

#### `run_corrections`　理算採用更正

每段可另選契約年度、承保條件與計算步驟。追溯更正保留原件及各理算採用的處理方式。

追加。PK `(run_id, coverage_term_id, evidence_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|`uuid`|是|理算版本鍵，固定採用依據|
|`coverage_term_id`|`uuid`|是|更正涉及的承保條件|
|`impact_code`|`text`|是|本項採用的處理，例如退費或調整保額|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(run_id)` → `claim_calculations` 理賠理算
- `(coverage_term_id)` → `coverage_terms` 承保條件歷程
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="dict-20d"></a>

### 20d　自負額扣抵

BR-37　按封存決定的有效版本計入扣抵，不重複儲存金額。

<a id="tbl-run_deductibles"></a>

#### `run_deductibles`　自負額理算行

每筆共用自負額扣減明細對應一個帳戶。 僅新增。鍵 (run_id, line_no)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`run_id`|`uuid`|是|與行號共同識別理算|calculation_items.run_id|
|`line_no`|`integer`|是|取原明細的負金額|calculation_items.line_no|
|`deductible_id`|`uuid`|是|計入的帳戶|deductible_accounts.deductible_id|

<a id="dict-21"></a>

### 21　覆核與例外

<a id="tbl-review_candidates"></a>

#### `review_candidates`　候選手術

依事實清冊獨立列出的一項候選手術

|欄位|型別|必填|必要性|
|---|---|---|---|
|`claim_id`|uuid|是|所屬案件|
|`coverage_id`|uuid|是|承保項目鍵|
|`benefit_ref`|text|是|保障內給付項次|
|`procedure_id`|uuid|是|待審手術|
|`evidence_id`|uuid|是|憑據版本，保留原件來源|

<a id="tbl-candidate_results"></a>

#### `candidate_results`　候選手術處理結果

候選手術的一次排除或歸入紀錄

|欄位|型別|必填|必要性|
|---|---|---|---|
|`claim_id`|uuid|是|候選手術所屬案件|
|`coverage_id`|uuid|是|承保項目鍵|
|`benefit_ref`|text|是|保障內的項目|
|`procedure_id`|uuid|是|定位原手術紀錄|
|`review_unit_id`|uuid,|否|審理單元鍵|
|`reason_code`|text|否|不建立審理單元時必填排除原因碼|
|`reviewed_at`|timestamptz|是|區分重審並還原當時處理結果|
|`reviewer_ref`|text|是|誰處理這次審查|

<a id="tbl-run_reviews"></a>

#### `run_reviews`　理算覆核

一次理算的審查及授權歷程

追加。PK `(run_id, step_no)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`run_id` PK FK|`uuid`|是|理算版本鍵|不同給付及重算分別授權|
|`step_no` PK|`integer`|是|順序|退回後可重新送審|
|`stage_code`|`text`|是|關卡|識別醫務、主管與高額審查|
|`actor_ref`|`text`|是|執行人|供查核分工|
|`reviewed_at`|`timestamptz`|是|審查時間|驗證在核定之前|
|`authority_ref`|`text`|是|授權政策版本|回查額度及角色限制|
|`result_code`|`text`|是|結果|區分授權及退回|

- `(run_id)` → `claim_calculations(run_id)`

<a id="tbl-rule_conclusions"></a>

#### `rule_conclusions`　規則建議結果

每次理算的規則引擎建議

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|uuid|是|理算版本鍵|
|`outcome`|text|是|保存原始建議結果|
|`reason_code`|text|條件|拒賠或部分核給必填，核給須留空|
|`evidence_id`|uuid|是|連回不可變原件或判斷紀錄|

<a id="tbl-decision_exceptions"></a>

#### `decision_exceptions`　例外核准

一筆偏離規則建議的核准

|欄位|型別|必填|必要性|
|---|---|---|---|
|`run_id`|uuid|是|理算版本鍵|
|`approved_code`|text|是|經例外授權的最終決定|
|`authority_ref`|text|是|回查核准人與權限|
|`exception_code`|text|是|偏離建議的依據，區分新證據、規則更正、申訴與裁判|
|`reason_code`|text|條件|依改判後的結果限定原因碼|
|`evidence_id`|uuid|是|連回不可變原件或判斷紀錄|

<a id="dict-21n"></a>

### 21n　通知送達途徑

BR-60　逐次記錄通道及實際發送時刻。

<a id="tbl-notice_routes"></a>

#### `notice_routes`　決定通知途徑

每份通知的每一端點及寄送時間一列。 僅新增。候選鍵 (decision_id, recipient_id, evidence_id, contact_id, sent_at)。

|欄位|型別|必填|用途與必要性|參照|
|---|---|---|---|---|
|`decision_id`|`uuid`|是|所涉決定|decision_notices.decision_id|
|`recipient_id`|`uuid`|是|實際受通知人|decision_notices.recipient_id|
|`evidence_id`|`uuid`|是|原通知憑據|decision_notices.evidence_id|
|`contact_id`|`uuid`|是|本次端點|contact_points.contact_id|
|`sent_at`|`timestamptz`|是|查核當時授權|—|

<a id="dict-22"></a>

### 22　核賠與通知

<a id="tbl-claim_decisions"></a>

#### `claim_decisions`　理賠決定

理賠決定，一個審理單元的一版核賠結果

追加。PK `(decision_id)`　UK `(run_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`decision_id` PK|`uuid`|是|理賠決定鍵|讓各項採信依據與給付引用同一版本|
|`cash_entitlement`|`numeric(22,4)`|否|裁定現金權利總額|改判以本次總額與前版相減，純豁免留空、撤銷現金權利填零|
|`prior_decision_id` FK|`uuid`|否|前次核定鍵|串接同一審理單元被取代的裁定，首次留空|
|`run_id` FK UK|`uuid`|是|理算版本鍵|回查該審理單元、輸入及條款版本|
|`decided_at`|`timestamptz`|是|核定時間|區分改判並定位付款依據|
|`decision_code`|`text`|是|裁定結果|區別核給、部分核給和拒賠|
|`reason_code`|`text`|否|裁定理由|須與規則建議或獲准例外的結果及原因碼一致|
|`reviewer_ref`|`text`|是|核定人|追溯核賠責任人|

- `(run_id)` → `claim_calculations(run_id)`
- `(prior_decision_id)` → `claim_decisions(decision_id)`

<a id="tbl-decision_evidence"></a>

#### `decision_evidence`　理賠決定憑據

一筆核定引用的一份憑據

追加。PK `(decision_id, evidence_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`decision_id` PK FK|`uuid`|是|理賠決定鍵|留存特定核定版本直接引用的證明|
|`evidence_id` PK FK|`uuid`|是|憑據鍵|裁定直接援引的其他憑據|
|`weight_code`|`text`|是|採信結果|同份原件在不同項目可有不同結論|
|`reason_code`|`text`|否|取捨原因|部分採信或排除時說明|

- `(decision_id)` → `claim_decisions(decision_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-decision_deaths"></a>

#### `decision_deaths`　核賠採用身故查證

一次裁定採用的特定身故查證版本

追加。PK `(decision_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`decision_id` PK FK|`uuid`|是|理賠決定鍵|保留當次身故金裁定依據|
|`incident_party_id` FK|`uuid`|是|身故當事人|同一事故分開核定各人的身故|
|`checked_at` FK|`timestamptz`|是|查證時點|鎖定所採用的查證結論|

- `(decision_id)` → `claim_decisions(decision_id)`
- `(incident_party_id, checked_at)` → `death_findings(incident_party_id, checked_at)`

<a id="tbl-decision_causes"></a>

#### `decision_causes`　核賠採用事故原因

一次核定對一個原因的契約判斷

追加。PK `(decision_id, revision_id, cause_scheme, cause_version, cause_code)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`decision_id` PK FK|`uuid`|是|理賠決定鍵|區分各契約或改判對同一原因的認定|
|`revision_id` PK FK|`uuid`|是|採用的事故版本鍵|與成因碼共同指定當次採用事實|
|`cause_scheme` PK FK|`text`|是|代碼表識別|界定碼值適用範圍|
|`cause_version` PK FK|`text`|是|代碼表版本|區分相同碼值的不同版本|
|`cause_code` PK FK|`text`|是|成因碼|一案可逐項審查多個原因|
|`finding_code`|`text`|是|判斷結果|辨識近因、促成、排除或不採信|

- `(decision_id)` → `claim_decisions(decision_id)`
- `(revision_id, cause_scheme, cause_version, cause_code)` → `revision_causes(revision_id, cause_scheme, cause_version, cause_code)`

<a id="tbl-decision_findings"></a>

#### `decision_findings`　核賠採用失能與長照認定

一次核定採用的一項失能或長照認定

追加。PK `(decision_id, finding_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`decision_id` PK FK|`uuid`|是|理賠決定鍵|保留當次適用的判斷版本|
|`finding_id` PK FK|`uuid`|是|認定鍵|區分前次失能與此次加重|
|`basis_role`|`text`|是|採用方式|標明本次依據或既往扣除基準|

- `(decision_id)` → `claim_decisions(decision_id)`
- `(finding_id)` → `functional_findings(finding_id)`

<a id="tbl-decision_survival"></a>

#### `decision_survival`　核賠採用生存查證

一次核定採用的生存查核

追加。PK `(decision_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`decision_id` PK FK|`uuid`|是|理賠決定鍵|保留核准或拒賠時的生存依據|
|`check_id` FK|`uuid`|是|查核鍵|多次查核只引用本次採信的紀錄|

- `(decision_id)` → `claim_decisions(decision_id)`
- `(check_id)` → `survival_checks(check_id)`

<a id="tbl-decision_losses"></a>

#### `decision_losses`　核定損失

一次核定對一項損失的定損

追加。PK `(decision_id, loss_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`decision_id` PK FK|`uuid`|是|理賠決定鍵|區分不同保障與改判版本|
|`loss_id` PK FK|`uuid`|是|損失鍵|將核損結果精確指回受損主體與標的|
|`assessed_amount`|`numeric(22,4)`|是|核損額|保留扣除自負額或責任分攤前的理賠幣損失|
|`liability_mode`|`text`|否|歸責方式|分別處理比例與連帶責任|

- `(decision_id)` → `claim_decisions(decision_id)`
- `(loss_id)` → `losses(loss_id)`

<a id="tbl-decision_seals"></a>

#### `decision_seals`　理賠決定封存

理賠決定封存，固定該版決定與採信資料

追加。PK `(decision_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`decision_id` PK FK|`uuid`|是|理賠決定鍵|每一版只可封存一次|
|`sealed_at`|`timestamptz`|是|封存時間|核對此後不可追加的界線|

- `(decision_id)` → `claim_decisions(decision_id)`

<a id="tbl-decision_notices"></a>

#### `decision_notices`　理賠決定通知

理賠決定通知，保留對一名對象的通知證明

追加。PK `(decision_id, recipient_id, evidence_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`decision_id` PK FK|`uuid`|是|理賠決定鍵|重核須重新通知|
|`recipient_id` PK FK|`uuid`|是|對象|同次裁定可有多人|
|`evidence_id` PK FK|`uuid`|是|送達或豁免證明|核對通知義務|

- `(decision_id)` → `claim_decisions(decision_id)`
- `(recipient_id)` → `parties(party_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-limit_movements"></a>

#### `limit_movements`　限額異動

一次核定對某額度的淨異動

追加。PK `(decision_id, account_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`decision_id` PK FK|`uuid`|是|理賠決定鍵|改判另記差額並防重|
|`account_ref` PK FK|`text`|是|額度鍵|一次核定可同受數個上限約束|
|`delta_amount`|`numeric(22,4)`|是|依制度單位的有號異動|正值耗用、負值釋放、零值明示本次無變動|

- `(decision_id)` → `claim_decisions(decision_id)`
- `(account_ref)` → `limit_accounts(account_ref)`

<a id="dict-22a"></a>

### 22a　額度保留、履行與承保異動

<a id="tbl-limit_holds"></a>

#### `limit_holds`　額度預占與保留

正式占用與申請前保留分開核對。賠款耗用、復額及給付造成的效力變化各保留原件。

追加。PK `(hold_id)`UK `(account_ref, entitlement_ref)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`hold_id`|`uuid`|是|保留識別鍵|
|`account_ref`|`text`|是|共用限額帳戶|
|`entitlement_ref`|`text`|是|尚未立案也可識別的應給付事由|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(account_ref)` → `limit_accounts` 限額帳戶
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-limit_hold_events"></a>

#### `limit_hold_events`　額度保留異動

正式占用與申請前保留分開核對。賠款耗用、復額及給付造成的效力變化各保留原件。

追加。PK `(hold_id, recorded_at)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`hold_id`|`uuid`|是|保留識別鍵|
|`recorded_at`|`timestamptz`|是|本次狀態登錄時間|
|`state_code`|`text`|是|預占、保留、釋放或轉正式占用|
|`held_qty`|`numeric(22,4)`|是|本版仍占用數量，結束時為零|
|`decision_id`|`uuid`|否|轉正式占用的核定鍵|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(hold_id)` → `limit_holds` 額度預占與保留
- `(decision_id)` → `claim_decisions` 理賠決定
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-coverage_amount_movements"></a>

#### `coverage_amount_movements`　承保金額異動

正式占用與申請前保留分開核對。賠款耗用、復額及給付造成的效力變化各保留原件。

追加。PK `(movement_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`movement_id`|`uuid`|是|保額過帳鍵|
|`coverage_term_id`|`uuid`|是|原承保條件鍵|
|`amount_type`|`text`|是|對應原約定金額類別|
|`movement_kind`|`text`|是|耗用、恢復、調整或沖回|
|`delta_amount`|`numeric(22,4)`|是|同原幣別的有號異動額|
|`effective_at`|`timestamptz`|是|保額變動生效時點|
|`recorded_at`|`timestamptz`|是|異動登錄時間|
|`decision_id`|`uuid`|否|理賠造成的異動須連核定|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(decision_id)` → `claim_decisions` 理賠決定
- `(evidence_id)` → `evidence_records` 來源憑據
- `(coverage_term_id, amount_type)` → `coverage_amounts` 承保金額

<a id="tbl-decision_effects"></a>

#### `decision_effects`　給付引致承保效力異動

正式占用與申請前保留分開核對。賠款耗用、復額及給付造成的效力變化各保留原件。

追加。PK `(coverage_id, effective_on, recorded_at)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`coverage_id`|`uuid`|是|效力所屬承保項目|
|`effective_on`|`date`|是|被引用的效力生效日|
|`recorded_at`|`timestamptz`|是|固定該效力登錄版本|
|`decision_id`|`uuid`|是|造成異動的決定|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(decision_id)` → `claim_decisions` 理賠決定
- `(evidence_id)` → `evidence_records` 來源憑據
- `(coverage_id, effective_on, recorded_at)` → `coverage_effectivity` 承保效力異動

<a id="dict-22b"></a>

### 22b　受益權分配決定與封存

<a id="tbl-allocation_decisions"></a>

#### `allocation_decisions`　分配決定

每次分配引用已封存核賠。分配可獨立更正，保留歷次權利人、期別和差額。

追加。PK `(allocation_decision_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`allocation_decision_id`|`uuid`|是|分配決定鍵，與核賠鍵分屬不同關係|
|`claim_decision_id`|`uuid`|是|已核定給付的理賠決定鍵|
|`prior_allocation_decision_id`|`uuid`|否|前次分配鍵，首次留空|
|`decided_at`|`timestamptz`|是|判定時間，控制先後與證據截點|
|`reviewer_ref`|`text`|是|分配審核人，供覆核追蹤|
|`reason_code`|`text`|是|必填原因碼，限定 BR-34 的六種分配情形|

- `(claim_decision_id)` → `claim_decisions` 理賠決定
- `(prior_allocation_decision_id)` → `allocation_decisions` 分配決定

<a id="tbl-allocation_evidence"></a>

#### `allocation_evidence`　分配決定憑據

每次分配引用已封存核賠。分配可獨立更正，保留歷次權利人、期別和差額。

追加。PK `(allocation_decision_id, evidence_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`allocation_decision_id`|`uuid`|是|分配決定鍵|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(allocation_decision_id)` → `allocation_decisions` 分配決定
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-allocation_seals"></a>

#### `allocation_seals`　分配封存

每次分配引用已封存核賠。分配可獨立更正，保留歷次權利人、期別和差額。

追加。PK `(allocation_decision_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`allocation_decision_id`|`uuid`|是|完成逐人逐期核對的分配鍵|
|`sealed_at`|`timestamptz`|是|封存時間，禁止事後追加明細|

- `(allocation_decision_id)` → `allocation_decisions` 分配決定

<a id="dict-23"></a>

### 23　給付權利與義務

<a id="tbl-beneficiary_findings"></a>

#### `beneficiary_findings`　給付權利人認定

一次分配對一位候選權利人的認定

追加。PK `(allocation_decision_id, beneficiary_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`allocation_decision_id`|`uuid`|是|分配決定鍵，透過分配主檔的 claim_decision_id 回查核賠|
|`beneficiary_id`|`uuid`|是|候選權利人，區別實際有權者與未獲分配者|
|`basis_code`|`text`|是|取得權利依據，辨別指定、法定繼承或本人受領|
|`result_code`|`text`|是|權利結論，保留有權、放棄與失格紀錄|
|`right_amount`|`numeric(22,4)`|否|本版現金權利本金，逐人核對重新分配與追補，非現金或無權留空|

- `(allocation_decision_id)` → `allocation_decisions` 分配決定
- `(beneficiary_id)` → `parties` 主體

<a id="tbl-beneficiary_finding_evidence"></a>

#### `beneficiary_finding_evidence`　給付權利認定憑據

一筆權利認定引用的一份憑據

追加。PK `(allocation_decision_id, beneficiary_id, evidence_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`allocation_decision_id`|`uuid`|是|分配決定鍵，透過分配主檔的 claim_decision_id 回查核賠|
|`beneficiary_id`|`uuid`|是|候選權利人，避免在不同繼承人間錯用文件|
|`evidence_id`|`uuid`|是|憑據鍵，該權利人的指定、身分或放棄證明|

- `(evidence_id)` → `evidence_records` 來源憑據
- `(allocation_decision_id, beneficiary_id)` → `beneficiary_findings` 給付權利人認定

<a id="tbl-benefit_obligations"></a>

#### `benefit_obligations`　保險給付義務

保險給付義務，同一審理單元跨版沿用的義務識別

|欄位|型別|必填|必要性|
|---|---|---|---|
|`obligation_id`|uuid|是|給付義務鍵|
|`review_unit_id`|uuid|是|審理單元鍵|
|`obligation_ref`|text|是|審理單元內穩定的業務識別，同日可有多筆|

<a id="tbl-period_rights"></a>

#### `period_rights`　各版給付權利

本版每位受益人每項義務的完整本金

追加。PK `(allocation_decision_id, beneficiary_id, obligation_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`allocation_decision_id`|`uuid`|是|分配決定鍵，透過分配主檔的 claim_decision_id 回查核賠|
|`beneficiary_id`|`uuid`|是|核對各受益人的權利份額|
|`obligation_id`|`uuid`|是|給付義務鍵|
|`amount`|`numeric(22,4)`|是|本筆理賠幣金額，用於逐筆平衡|

- `(obligation_id)` → `benefit_obligations` 保險給付義務
- `(allocation_decision_id, beneficiary_id)` → `beneficiary_findings` 給付權利人認定

<a id="tbl-awarded_benefits"></a>

#### `awarded_benefits`　核定給付內容

分配給付內容，一次分配決定的一種履行方式

追加。PK `(benefit_id)`UK `(allocation_decision_id, benefit_kind)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`benefit_id`|`uuid`|是|給付鍵，連到現金期款或保費豁免|
|`allocation_decision_id`|`uuid`|是|分配決定鍵，透過分配主檔的 claim_decision_id 回查核賠|
|`benefit_kind`|`text`|是|履行方式，決定是否產生現金支付|

- `(allocation_decision_id)` → `allocation_decisions` 分配決定

<a id="tbl-premium_waivers"></a>

#### `premium_waivers`　保費豁免

一次核定免繳的一段保費

追加。PK `(benefit_id, premium_ref, starts_on)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`benefit_id` PK FK|`uuid`|是|給付鍵|回查適用保單及豁免條款|
|`premium_ref` PK|`text`|是|保費項目|分辨主約及不同附約的免繳範圍|
|`starts_on` PK|`date`|是|首個免繳日|界定豁免起點|
|`ends_before`|`date`|否|恢復繳費日|限定免繳期間，無預定終點時留空|

- `(benefit_id)` → `awarded_benefits(benefit_id)`

<a id="tbl-waiver_events"></a>

#### `waiver_events`　豁免狀態異動

一段保費豁免的履行異動

追加。PK `(benefit_id, premium_ref, starts_on, effective_on)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`benefit_id` PK FK|`uuid`|是|義務鍵|追溯原理賠決定|
|`premium_ref` PK FK|`text`|是|費項|同次核定可含不同保費|
|`starts_on` PK FK|`date`|是|原起日|區分原豁免期間|
|`effective_on` PK|`date`|是|異動生效日|還原歷次停免或恢復|
|`state_code`|`text`|是|履行狀態|區分執行、暫停、恢復或撤銷|
|`evidence_id` FK|`uuid`|是|依據|核對保單端履行回報|

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(benefit_id, premium_ref, starts_on)` → `premium_waivers(benefit_id, premium_ref, starts_on)`

<a id="tbl-fund_redemptions"></a>

#### `fund_redemptions`　基金贖回

一次核定所採用的一筆投資標的贖回成交

追加。PK `(trade_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`trade_ref` PK|`text`|是|成交識別|避免同筆成交重複列入給付|
|`decision_id` FK|`uuid`|是|理賠決定鍵|歸屬該次投資型給付核算|
|`fund_ref`|`text`|是|標的鍵|區別同一保單內多個基金|
|`valuation_on`|`date`|是|評價日|核對適用價格日期|
|`units`|`numeric(16,6)`|是|贖回單位|核對實際減少的持有部位|
|`proceeds`|`numeric(22,4)`|是|理賠幣實際淨額|反映成交、換匯與費用後的入帳結果|

- `(decision_id)` → `claim_decisions(decision_id)`

<a id="dict-23a"></a>

### 23a　擔保權與清償順位

<a id="tbl-security_interests"></a>

#### `security_interests`　標的擔保權

按擔保標的、債權及核定時未償額核對優先清償。

追加。PK `(interest_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`interest_id`|`uuid`|是|擔保權鍵|
|`subject_id`|`uuid`|是|擔保標的鍵|
|`creditor_id`|`uuid`|是|優先受償的債權人|
|`debtor_id`|`uuid`|是|債務人鍵|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(subject_id)` → `insured_subjects` 保險標的
- `(creditor_id)` → `parties` 主體
- `(debtor_id)` → `parties` 主體
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-priority_settlements"></a>

#### `priority_settlements`　優先清償明細

按擔保標的、債權及分配時未償額核對優先清償。

追加。PK `(allocation_decision_id, interest_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`allocation_decision_id`|`uuid`|是|分配決定鍵，透過分配主檔的 claim_decision_id 回查核賠|
|`interest_id`|`uuid`|是|擔保權鍵|
|`priority_no`|`int4`|是|清償順位|
|`outstanding`|`numeric(22,4)`|是|核定時查證未償額|
|`allocated`|`numeric(22,4)`|是|案件幣別優先清償額|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(allocation_decision_id)` → `allocation_decisions` 分配決定
- `(interest_id)` → `security_interests` 標的擔保權
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="dict-20r"></a>

### 20r　他保費用採用與複查

給付版本、費用行、分攤與本次採用金額必須可核對。

<a id="tbl-run_payment_expenses"></a>

#### `run_payment_expenses`　他保費用採用明細

[BR-82](#expense82)　只追加。主鍵 `(run_id, payment_id, receipt_ref, line_no, split_no)`。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`run_id` PK, FK|`uuid`|是|理算鍵，鎖定審理單元與規則版本|
|`payment_id` PK, FK|`uuid`|是|他保給付鍵，追溯原給付版本|
|`receipt_ref` PK, FK|`text`|是|憑證鍵，內部穩定識別，跨次送件沿用，避免不同開立者票號碰撞|
|`line_no` PK, FK|`integer`|是|原件行號，區分同憑證多項同類費用|
|`split_no` PK, FK|`integer`|是|行內分攤序號，同一行可拆給不同用途，未拆時用 1|
|`receipt_amount` |`numeric(22,4)`|是|原憑證幣別扣抵額，限制同一分攤扣抵|
|`original_amount` |`numeric(22,4)`|是|他保原幣額，核對他保給付行上限|
|`recognized` |`numeric(22,4)`|是|認列額，按本次理算保留採認金額|

- `(run_id, payment_id)` → `run_other_payments(run_id, payment_id)`
- `(payment_id, receipt_ref, line_no)` → `other_payment_expenses(payment_id, receipt_ref, line_no)`
- `(run_id, receipt_ref, line_no, split_no)` → `run_expenses(run_id, receipt_ref, line_no, split_no)`

<a id="tbl-other_payment_reviews"></a>

#### `other_payment_reviews`　他保給付複查來源

一件複查可由多個他保版本觸發，差額按複查只列一次。 僅新增。候選鍵 (review_id, payment_id)。

|欄位|型別|必填|用途與必要性|參照|
|---|---|---|---|---|
|`review_id`|`uuid`|是|被複查的原決定所屬事項|review_decisions.review_id|
|`payment_id`|`uuid`|是|觸發複查的首報或更正版本|other_insurance_payments.payment_id|

<a id="dict-23r"></a>

### 23r　抵押債權優先資格

按採用條款規則和分配決定留存資格、通知、代繳及履行證明。

<a id="tbl-mortgage_rules"></a>

#### `mortgage_rules`　抵押優先給付規則

只對明定抵押權優先的規則版本生效。 僅新增。候選鍵 (rule_version_id)。

|欄位|型別|必填|用途與必要性|參照|
|---|---|---|---|---|
|`rule_version_id`|`uuid`|是|適用的不可變理算規則|calculation_rule_versions.rule_version_id|
|`zone_name`|`text`|是|通知與繳付適用時區|—|
|`cure_days`|`integer`|是|通知後可代繳日數|—|
|`proof_days`|`integer`|是|清償後繳款證明期限日數|—|

<a id="tbl-mortgage_findings"></a>

#### `mortgage_findings`　抵押權保費資格認定

依分配版保存未欠費或欠費時的代繳證據。 僅新增。候選鍵 (allocation_decision_id, interest_id)。

|欄位|型別|必填|用途與必要性|參照|
|---|---|---|---|---|
|`allocation_decision_id`|`uuid`|是|本次分配版|priority_settlements.allocation_decision_id|
|`interest_id`|`uuid`|是|受償抵押權|priority_settlements.interest_id|
|`premium_current`|`boolean`|是|保費是否原已繳清|—|
|`evidence_id`|`uuid`|是|本次保費狀態依據|evidence_records.evidence_id|
|`notified_on`|`date`|否|欠費時通知抵押權人日|—|
|`notice_id`|`uuid`|否|已通知時的送達證明|evidence_records.evidence_id|
|`paid_on`|`date`|否|抵押權人代繳日|—|
|`payment_id`|`uuid`|否|已代繳時的收款證明|evidence_records.evidence_id|

<a id="tbl-mortgage_proofs"></a>

#### `mortgage_proofs`　抵押清償繳款證明

清償後逐筆留存證明，逾期仍須如實記錄。 僅新增。候選鍵 (allocation_decision_id, interest_id, payment_ref)。

|欄位|型別|必填|用途與必要性|參照|
|---|---|---|---|---|
|`allocation_decision_id`|`uuid`|是|分配版|mortgage_findings.allocation_decision_id|
|`interest_id`|`uuid`|是|受償權|mortgage_findings.interest_id|
|`payment_ref`|`text`|是|清償實付鍵|payouts.payment_ref|
|`evidence_id`|`uuid`|是|收到的繳款證明|evidence_records.evidence_id|

<a id="dict-23s"></a>

### 23s　核定分配方法與比例

<a id="tbl-allocation_terms"></a>

#### `allocation_terms`　核定分配依據

一列代表一筆正額分配採用的指定版本及進位條件。追加。PK `(allocation_decision_id)`

|欄位及鍵|型別|必填|說明及必要性|
|---|---|---|---|
|`allocation_decision_id` PK, FK|`uuid`|是|分配決定鍵，重分配另立新鍵|
|`designation_id` FK|`uuid`|否|完整指定版本鍵，分配時無適用版本才留空|
|`priority_no` |`integer`|是|受益順位，數字小者優先|
|`rounding_scale` |`integer`|是|最小支付精度，0 至 4 位小數|
|`override_reason_code` |`text`|否|偏離指定時必填，記錄改採依據|

- `(allocation_decision_id)` → `allocation_decisions(allocation_decision_id)`
- `(designation_id)` → `beneficiary_designations(designation_id)`

<a id="tbl-beneficiary_shares"></a>

#### `beneficiary_shares`　核定受益份額

一列代表一分配決定下一名有正額權利者的分配方法。追加。PK `(allocation_decision_id, beneficiary_id)`

|欄位及鍵|型別|必填|說明及必要性|
|---|---|---|---|
|`allocation_decision_id` PK, FK|`uuid`|是|分配決定鍵，重分配另立新鍵|
|`beneficiary_id` PK, FK|`uuid`|是|受益主體鍵，不以收款帳戶替代|
|`allocation_method` |`text`|是|分配方式，決定比例或固定額的適用|
|`share_numerator` |`integer`|否|比例分子，僅比例分配必填|
|`share_denominator` |`integer`|否|比例分母，僅比例分配必填|

- `(allocation_decision_id)` → `allocation_terms(allocation_decision_id)`
- `(allocation_decision_id,beneficiary_id)` → `beneficiary_findings(allocation_decision_id,beneficiary_id)`

<a id="dict-23p"></a>

### 23p　分配例外憑證

<a id="tbl-allocation_override_evidence"></a>

#### `allocation_override_evidence`　分配例外憑證

一筆分配偏離原指定的一份佐證。只追加。候選鍵 `(allocation_decision_id, evidence_id)`，首組為 PK。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`allocation_decision_id` PK, FK|`uuid`|是|分配決定鍵，追溯改採理由|
|`evidence_id` PK, FK|`uuid`|是|證據鍵，串接核對原件|

- `(allocation_decision_id)` → `allocation_terms(allocation_decision_id)`
- `(allocation_decision_id, evidence_id)` → `allocation_evidence(allocation_decision_id, evidence_id)`

<a id="dict-24"></a>

### 24　分期與分配

<a id="tbl-benefit_installments"></a>

#### `benefit_installments`　保險給付期次

保險給付期次，含一次金的單一期次

追加。PK `(installment_id)`　UK `(benefit_id, installment_no)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`installment_id` PK|`uuid`|是|應付鍵|同一期可分給多位權利人|
|`benefit_id` FK UK|`uuid`|是|給付鍵|追溯本次現金給付依據|
|`installment_no` UK|`integer`|是|期次|辨別同日到期的不同期款|
|`due_on`|`date`|是|應付日|區分應付與實際付款日|
|`approved_amount`|`numeric(22,4)`|是|本期核定額|核對權利人分配總額及未付義務|
|`entitlement_on`|`date`|是|給付歸屬日|持續給付依歸屬日而非匯款日判斷資格|
|`obligation_id`|`uuid`|是|給付義務鍵|區分同日義務及跨版改判|

- `(benefit_id)` → `awarded_benefits(benefit_id)`

<a id="tbl-installment_survival"></a>

#### `installment_survival`　期次生存查證

一期付款採用的生存證明

追加。PK `(installment_id, check_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`installment_id` PK FK|`uuid`|是|應付鍵|界定查證適用期次|
|`check_id` PK FK|`uuid`|是|生存查核|按期確認生存年金受領資格|

- `(installment_id)` → `benefit_installments(installment_id)`
- `(check_id)` → `survival_checks(check_id)`

<a id="tbl-installment_findings"></a>

#### `installment_findings`　期次失能與長照認定

一期付款採用的持續失能或長照認定

追加。PK `(installment_id, finding_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`installment_id` PK FK|`uuid`|是|應付鍵|定位當期查驗結果|
|`finding_id` PK FK|`uuid`|是|功能認定|支持多項照護或工作能力查驗|

- `(installment_id)` → `benefit_installments(installment_id)`
- `(finding_id)` → `functional_findings(finding_id)`

<a id="tbl-installment_events"></a>

#### `installment_events`　期次付款管制

一期給付的付款管制歷程

追加。PK `(installment_id, event_no)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`installment_id` PK FK|`uuid`|是|期款鍵|可單獨暫停一期|
|`event_no` PK|`integer`|是|順序|保留停復付次序|
|`state_code`|`text`|是|管制結果|暫停、恢復或取消|
|`evidence_id` FK|`uuid`|是|依據|查核復工或撤銷事由|

- `(installment_id)` → `benefit_installments(installment_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-benefit_allocations"></a>

#### `benefit_allocations`　給付權利人分配明細

給付權利人分配明細，一期給付中一位權利人的應得本金

追加。PK `(allocation_id)`　UK `(installment_id, beneficiary_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`allocation_id` PK|`uuid`|是|權利人分配鍵|供扣款及分次支付引用|
|`installment_id` FK UK|`uuid`|是|應付鍵|按期確認權利分配|
|`beneficiary_id` FK UK|`uuid`|是|權利人|辨別保險金歸屬與代收|
|`principal`|`numeric(22,4)`|是|分得本金|保存實際分配及尾差|

- `(installment_id)` → `benefit_installments(installment_id)`
- `(beneficiary_id)` → `parties(party_id)`

<a id="tbl-settlement_adjustments"></a>

#### `settlement_adjustments`　給付結算調整

給付結算調整，一筆本金修正、利息、扣繳或抵銷

追加。PK `(allocation_id, adjustment_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`allocation_id` PK FK|`uuid`|是|權利人分配鍵|確定款項歸屬的權利人|
|`adjustment_ref` PK|`text`|是|結算明細鍵|同一分配內定位多筆同類加減款及計算憑據|
|`adjustment_code`|`text`|是|加減款類別|區分利息、稅費及抵銷等|
|`amount`|`numeric(22,4)`|是|有號金額|加款為正、扣款為負，據以計算應付|

- `(allocation_id)` → `benefit_allocations(allocation_id)`

<a id="dict-24r"></a>

### 24r　給付受領指定、給付受領明細、受領依據

<a id="tbl-benefit_recipient_assignments"></a>

#### `benefit_recipient_assignments`　給付受領指定

一筆分配在一次受領核定時的完整版本。只追加。每個分配只允許一個初版。前版鍵僅非空值唯一，確保不分支，初版無此鍵。候選鍵 `(assignment_id)、(allocation_id, determined_at)`，首組為 PK。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`suspended`|`boolean`|是|停領時不指定收款人，預設否|
|`assignment_id` PK|`uuid`|是|受領版本鍵，將同一分配的多位收款人一起核定及凍結|
|`allocation_id` FK|`uuid`|是|分配鍵，定位受益人、給付項目和期次|
|`prior_assignment_id` FK|`uuid`|否|前一受領版本鍵，初次留空，改派須接續同一分配的最新版本|
|`determined_at` |`timestamptz`|是|受領核定時刻，核對分配封存、證據時間與版本先後|
|`determined_by` |`text`|是|受領核定人識別，保留核定責任|
|`reason_code` |`text`|否|改派原因，取代舊版時必填以說明未撥餘額如何處理|

- `(allocation_id)` → `benefit_allocations(allocation_id)`
- `(prior_assignment_id)` → `benefit_recipient_assignments(assignment_id)`

<a id="tbl-benefit_recipients"></a>

#### `benefit_recipients`　給付受領明細

同一受領版本內一位實際收款人的受領身分與本息。只追加。候選鍵 `(benefit_recipient_id)、(assignment_id, party_id)`，首組為 PK。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`benefit_recipient_id` PK|`uuid`|是|受領明細鍵，將付款預占及證據鎖定在核定當時的收款人|
|`assignment_id` FK|`uuid`|是|受領版本鍵，將同一分配的多位收款人一起核定及凍結|
|`party_id` FK|`uuid`|是|實際收款主體鍵，依此查詢自然人或組織可領的各項給付|
|`recipient_role` |`text`|是|受領身分，區分本人、法定代理、授權代理、債權人及其他合法受領|
|`principal_amount` |`numeric(22,4)`|是|核定受領本金，限制此人得請領的本金餘額|
|`interest_amount` |`numeric(22,4)`|是|核定受領利息，與本金分別核對，無利息填零|
|`valid_until` |`timestamptz`|否|受領期限，達此時刻不得新請款，無約定截止時留空|

- `(assignment_id)` → `benefit_recipient_assignments(assignment_id)`
- `(party_id)` → `parties(party_id)`

<a id="tbl-recipient_evidence"></a>

#### `recipient_evidence`　受領依據

一筆受領明細與一份查證資料的關聯。只追加。候選鍵 `(benefit_recipient_id, evidence_id)`，首組為 PK。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`benefit_recipient_id` PK, FK|`uuid`|是|受領明細鍵，將付款預占及證據鎖定在核定當時的收款人|
|`evidence_id` PK, FK|`uuid`|是|受領依據鍵，逐份連結監護、委任或其他合法受領憑證|

- `(benefit_recipient_id)` → `benefit_recipients(benefit_recipient_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="dict-25"></a>

### 25　遲延利息

<a id="tbl-late_interest_calculations"></a>

#### `late_interest_calculations`　遲延利息理算

遲延利息理算，一筆分配截至指定日的累計試算

|欄位|型別|必填|必要性|
|---|---|---|---|
|`calculation_id`|uuid|是|追蹤獨立試算與核定|
|`deadline_id`|uuid|是|固定計息採用的期限版本|
|`allocation_id`|uuid|是|權利人分配鍵|
|`until_on`|date|是|試算截止日，不含當日|
|`calculated_at`|timestamptz|是|固定試算知悉時點|
|`evidence_id`|uuid|是|連回不可變原件或判斷紀錄|

<a id="tbl-interest_suspensions"></a>

#### `interest_suspensions`　停計期間

本次試算的一段停計期間

|欄位|型別|必填|必要性|
|---|---|---|---|
|`calculation_id`|uuid|是|計息試算版本|
|`from_on`|date|是|區間首日含當日|
|`until_on`|date|是|區間終點不含當日|
|`reason_scheme`|text|是|代碼表識別|
|`reason_code`|text|是|停計依據|
|`evidence_id`|uuid|是|憑據版本，保留原件來源|

<a id="tbl-interest_segments"></a>

#### `interest_segments`　計息區段

一段本金及年利率均固定的計息明細

|欄位|型別|必填|必要性|
|---|---|---|---|
|`calculation_id`|uuid|是|計息試算版本|
|`from_on`|date|是|區間首日含當日|
|`until_on`|date|是|區間終點不含當日|
|`principal`|numeric(22,4)|是|該段未付計息本金|
|`annual_rate`|numeric(18,12)|是|年利率比例值如0.05|
|`amount`|numeric(22,4)|是|規則捨入後的本段利息|

<a id="tbl-late_interest_decisions"></a>

#### `late_interest_decisions`　遲延利息核定

遲延利息核定，採用一次試算的獨立決定

|欄位|型別|必填|必要性|
|---|---|---|---|
|`calculation_id`|uuid|是|計息試算版本|
|`decided_at`|timestamptz|是|核定先後順序|
|`reviewer_ref`|text|是|核定人員|
|`amount`|numeric(22,4)|是|核定後累計應計利息|
|`reason_code`|text|否|調整或否決時必填|
|`authorization_ref`|text|否|有差額才連結入帳授權|

<a id="dict-25a"></a>

### 25a　債權抵銷與付款前結算

<a id="tbl-offset_debts"></a>

#### `offset_debts`　可抵銷債權

同一債權按來源共用額度。結算逐筆固定可付本金與利息，保留付款前的核准依據。

追加。PK `(debt_id)`UK `(debt_ref)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`debt_id`|`uuid`|是|債權鍵，跨理賠項目共用|
|`debtor_id`|`uuid`|是|債務人鍵，核對抵銷對象|
|`debt_ref`|`text`|是|來源帳務系統唯一債權明細號，含來源及本金或利息分項|
|`debt_kind`|`text`|是|借款本金、借款利息或欠繳保費等類別|
|`currency_code`|`text`|是|債權計價幣別|
|`amount`|`numeric(22,4)`|是|可抵銷原額上限|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(debtor_id)` → `parties` 主體
- `(evidence_id)` → `evidence_records` 來源憑據

<a id="tbl-offset_applications"></a>

#### `offset_applications`　債權抵銷明細

同一債權按來源共用額度。結算逐筆固定可付本金與利息，保留付款前的核准依據。

追加。PK `(allocation_id, adjustment_ref)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`allocation_id`|`uuid`|是|被扣抵的分配鍵|
|`adjustment_ref`|`text`|是|已核准抵銷調整行，金額取自該行|
|`debt_id`|`uuid`|是|實際清償的債權鍵|
|`effective_on`|`date`|是|抵銷生效日，切分計息本金|

- `(debt_id)` → `offset_debts` 可抵銷債權
- `(allocation_id, adjustment_ref)` → `settlement_adjustments` 給付結算調整

<a id="tbl-settlements"></a>

#### `settlements`　結算核准

同一債權按來源共用額度。結算逐筆固定可付本金與利息，保留付款前的核准依據。

追加。PK `(settlement_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`settlement_id`|`uuid`|是|一次核准批次鍵|
|`approved_at`|`timestamptz`|是|結算核准時點|
|`approver_ref`|`text`|是|核准人識別，追溯責任|


<a id="tbl-settlement_items"></a>

#### `settlement_items`　結算明細

同一債權按來源共用額度。結算逐筆固定可付本金與利息，保留付款前的核准依據。

追加。PK `(settlement_id, allocation_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`settlement_id`|`uuid`|是|結算批次鍵|
|`allocation_id`|`uuid`|是|可支付的分配行|
|`principal_open`|`numeric(22,4)`|是|核准時未付本金快照，含已核准扣項|
|`interest_open`|`numeric(22,4)`|是|核准時未付利息快照，獨立於本金|

- `(settlement_id)` → `settlements` 結算核准
- `(allocation_id)` → `benefit_allocations` 給付權利人分配明細

<a id="dict-26"></a>

### 26　付款與退匯

<a id="tbl-settlement_authorizations"></a>

#### `settlement_authorizations`　結算調整授權

一次分配的已授權非本金加減款

追加。PK `(authorization_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`authorization_ref` PK|`text`|是|授權交易鍵|避免重用同一次授權|
|`allocation_id` FK|`uuid`|是|權利人分配鍵|不能挪用到其他人|
|`adjustment_code`|`text`|是|項目|區分利息、稅費與抵銷|
|`amount`|`numeric(22,4)`|是|核准有號額|限制方向與實際入帳額|
|`approver_ref`|`text`|是|授權人|由外部授權政策核實|
|`evidence_id` FK|`uuid`|是|計算證明|回查法源、利率及排除期間|
|`accrual_from`|`date`|否|起息日|利息適用區間首日|
|`accrual_until`|`date`|否|止息首日|不含當日|

- `(allocation_id)` → `benefit_allocations(allocation_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-fx_confirmations"></a>

#### `fx_confirmations`　匯率確認

一筆跨幣指令採用的換匯結果

追加。PK `(instruction_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`instruction_id` PK FK|`uuid`|是|指令鍵|僅跨幣須提供|
|`rate`|`numeric`（限小數 6 位）|是|匯率|一單位理賠幣換得的實付幣|
|`rounding_scale`|`integer`|是|小數位|重算換匯尾差|
|`evidence_id` FK|`uuid`|是|匯兌證明|查核報價與成交|

- `(instruction_id)` → `payment_instructions(instruction_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-payment_instructions"></a>

#### `payment_instructions`　付款指示

理賠本地預占表頭。必須在同交易建立 [理賠請款單](#tbl-payment_requests)，外送內容見 [BR-72](#rights-requests)。

追加。PK `(instruction_id)`　UK `(idempotency_key)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`instruction_id` PK|`uuid`|是|指令鍵|在尚無銀行交易時即可追蹤|
|`idempotency_key` UK|`text`|是|冪等鍵|重送同一業務指令不重複出款|
|`payee_id` FK|`uuid`|是|指定收款人（聯名時為首位）|與實際入帳對象核對|
|`currency_code`|`text`|是|指令幣別|核對跨幣支付|
|`requested_amount`|`numeric(22,4)`|是|指令金額|比較銀行回報與送出金額|

- `(payee_id)` → `parties(party_id)`

<a id="tbl-instruction_lines"></a>

#### `instruction_lines`　付款指示明細

一筆理賠請款預占的一筆已結算分配。只在理賠庫內參照結算，跨庫交換採請款明細鍵。

追加。PK `(instruction_id, allocation_id)`，另有 UK `(instruction_id, benefit_recipient_id)`。受領明細決定分配。分配鍵是主屬性，保留此鍵以核對結算複合外鍵，觸發器同步核對受領人與分配。

|欄位|型別|必填|必要性|
|---|---|---|---|
|`instruction_id`|`uuid`|是|指令鍵，付款前辨認已送出的請求|
|`allocation_id`|`uuid`|是|權利人分配鍵，避免其他交易重複指派同一資金|
|`benefit_recipient_id` FK|`uuid`|是|受領明細鍵，鎖定當次合法收款人與受領餘額，改派後仍可追查原付款|
|`reserved_amount`|`numeric(22,4)`|是|理賠幣占用額，計算尚可安排的支付|
|`interest_amount`|`numeric(22,4)`|是|預占中的利息部分，決定實付本金，純本金填零|
|`settlement_id`|`uuid`|是|付款採用的結算批次，須與分配行成對|

- `(benefit_recipient_id)` → [`benefit_recipients` 給付受領明細](#tbl-benefit_recipients)
- `(settlement_id, allocation_id)` → `settlement_items` 結算明細
- `(instruction_id)` → `payment_instructions` 付款指示

<a id="tbl-payment_events"></a>

#### `payment_events`　付款狀態異動

一筆本地請款狀態轉移，事件順序與回報鍵依 [BR-73](#rights-requests)。

追加。PK `(instruction_id, event_no)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`instruction_id` PK FK|`uuid`|是|管理對象|隔離各自的生命週期|
|`event_no` PK|`integer`|是|事件序號|按提交順序還原狀態|
|`state_code`|`text`|是|轉入狀態|記錄當次處理結果|
|`occurred_at`|`timestamptz`|是|發生時間|核對處理時限|
|`actor_ref`|`text`|是|執行者|追溯轉換責任|
|`reason_code`|`text`|否|原因|撤回、拒絕、重啟或失敗時說明依據|

- `(instruction_id)` → `payment_instructions(instruction_id)`

<a id="tbl-payouts"></a>

#### `payouts`　實際付款

一筆實際完成的撥款

追加。PK `(payment_ref)`　UK `(instruction_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`payment_ref` PK|`text`|是|支付交易鍵|回查支付指令並防止重複記帳|
|`instruction_id` FK UK|`uuid`|是|支付指令|一筆指令至多一次成功入帳|
|`payee_id` FK|`uuid`|是|實收人（聯名時為首位）|識別代理或法定代收人|
|`paid_on`|`date`|是|實付日|核對銀行交易時點|
|`currency_code`|`text`|是|實付幣別|辨識跨幣別支付|
|`paid_amount`|`numeric(22,4)`|是|實付總額|保存支付端獨立回報的入帳結果供對帳|

- `(instruction_id)` → `payment_instructions(instruction_id)`
- `(payee_id)` → `parties(party_id)`

<a id="tbl-payout_lines"></a>

#### `payout_lines`　實付明細

一筆支付沖銷一筆受益分配的部分

追加。PK `(payment_ref, allocation_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`payment_ref` PK FK|`text`|是|支付鍵|支持合併撥款|
|`allocation_id` PK FK|`uuid`|是|權利人分配鍵|支持同一分配分次支付|
|`settled_amount`|`numeric(22,4)`|是|理賠幣沖銷額|計算該分配尚欠金額|

- `(payment_ref)` → `payouts(payment_ref)`
- `(allocation_id)` → `benefit_allocations(allocation_id)`

<a id="tbl-payout_reversals"></a>

#### `payout_reversals`　付款沖正

一筆成功支付的全額退匯或沖正

追加。PK `(payment_ref)`　UK `(reversal_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`payment_ref` PK FK|`text`|是|原支付鍵|同一筆只容許一次全額沖正|
|`reversal_ref` UK|`text`|是|退匯交易鍵|防止銀行回報重複入帳|
|`reversed_on`|`date`|是|沖正入帳日|重建各日已付淨額|
|`reason_code`|`text`|是|原因|追查退匯或錯付|

- `(payment_ref)` → `payouts(payment_ref)`

<a id="tbl-interest_returns"></a>

#### `interest_returns`　溢付利息收回

實際收回的一筆溢付利息

|欄位|型別|必填|必要性|
|---|---|---|---|
|`receipt_ref`|text|是|識別退回的利息交易，防重送|
|`allocation_id`|uuid|是|權利人分配鍵|
|`received_on`|date|是|收回入帳日|
|`amount`|numeric(22,4)|是|本筆理賠幣金額，用於逐筆平衡|

<a id="dict-26s"></a>

### 26s　理賠請款與財務回報

<a id="tbl-payment_requests"></a>

#### `payment_requests`　理賠請款單

一列代表一筆已提交的本地預占及其外部受款代碼。追加。PK `(instruction_id)`

|欄位及鍵|型別|必填|說明及必要性|
|---|---|---|---|
|`instruction_id` PK, FK|`uuid`|是|本地指示鍵，沿用為請款識別|
|`payee_ref` |`text`|是|外部受款代碼，供財務核對收款安排|
|`submitted_at` |`timestamptz`|是|請款提交時點，供逾時對帳|

- `(instruction_id)` → `payment_instructions(instruction_id)`

<a id="tbl-payment_request_sources"></a>

#### `payment_request_sources`　請款明細來源

一列代表一次請款內一項分配的一種本金或利息來源。追加。PK `(request_line_id)`　UK `(instruction_id, allocation_id, component_code)`

|欄位及鍵|型別|必填|說明及必要性|
|---|---|---|---|
|`line_amount`|`numeric`（限小數 4 位）|是|請款服務已分攤尾差的付款幣金額，逐行對應預占來源|
|`request_line_id` PK|`uuid`|是|跨系統明細鍵，定位退匯與原給付|
|`instruction_id` FK|`uuid`|是|本地指示鍵，沿用為請款識別|
|`allocation_id` FK|`uuid`|是|來源分配鍵，限定理賠端反查|
|`component_code` |`text`|是|款項性質，區別本金與利息|

- `(instruction_id,allocation_id)` → `instruction_lines(instruction_id,allocation_id)`
- `(instruction_id)` → `payment_requests(instruction_id)`

<a id="tbl-payment_result_events"></a>

#### `payment_result_events`　財務回報識別

一列代表一次財務回報與理賠本地事件的對應。追加。PK `(result_ref)`　UK `(instruction_id, event_no)`

|欄位及鍵|型別|必填|說明及必要性|
|---|---|---|---|
|`result_ref` PK|`text`|是|全域唯一財務回報鍵，防止重複核銷|
|`instruction_id` FK|`uuid`|是|本地指示鍵，沿用為請款識別|
|`event_no` FK|`integer`|是|單內事件序號，核對回報順序|

- `(instruction_id)` → `payment_requests(instruction_id)`
- `(instruction_id,event_no)` → `payment_events(instruction_id,event_no)`

<a id="dict-26a"></a>

### 26a　實付與承保效力

<a id="tbl-payout_effects"></a>

#### `payout_effects`　實付引致承保效力異動

實際付款後才終止的給付，由付款行追到承保效力事件。

追加。PK `(coverage_id, effective_on, recorded_at)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`coverage_id`|`uuid`|是|承保項目鍵|
|`effective_on`|`date`|是|效力異動日期|
|`recorded_at`|`timestamptz`|是|效力事件登錄時點|
|`payment_ref`|`text`|是|實付參照|
|`allocation_id`|`uuid`|是|給付分配鍵，與實付參照共同識別付款行|
|`evidence_id`|`uuid`|是|來源憑據鍵，回查原件|

- `(evidence_id)` → `evidence_records` 來源憑據
- `(coverage_id, effective_on, recorded_at)` → `coverage_effectivity` 承保效力異動
- `(payment_ref, allocation_id)` → `payout_lines` 實付明細

<a id="dict-26b"></a>

### 26b　聯名支付工具

BR-52　單一付款指示的全體具名收款人共用同一實付。

<a id="tbl-joint_instruments"></a>

#### `joint_instruments`　聯名支付工具

每一聯名指示登錄一次，首位收款人沿用付款指示。 僅新增。鍵 (instruction_id)、(instrument_ref)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`instruction_id`|`uuid`|是|連結唯一付款指示|payment_instructions.instruction_id|
|`primary_role_scheme`|`text`|是|代碼表識別|界定碼值適用範圍|
|`primary_role`|`text`|是|首位具名人身分|—|
|`instrument_ref`|`text`|是|機構及票據唯一識別|—|

<a id="tbl-instrument_copayees"></a>

#### `instrument_copayees`　共同收款人

每位額外具名人一列，不配置付款金額。 僅新增。鍵 (instruction_id, party_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`instruction_id`|`uuid`|是|指定同一工具|joint_instruments.instruction_id|
|`party_id`|`uuid`|是|個人或機構|parties.party_id|
|`role_scheme`|`text`|是|代碼表識別|界定碼值適用範圍|
|`role_code`|`text`|是|收款身分|—|
|`evidence_id`|`uuid`|是|聯名指定依據|evidence_records.evidence_id|

<a id="dict-26r"></a>

### 26r　銀行逐次退匯

按銀行憑證保存實退日與逐分配本金、利息。整筆沖正與逐次退匯互斥。

<a id="tbl-payment_returns"></a>

#### `payment_returns`　銀行退匯憑證

同一實付可多次退回，銀行交易不拆單。 僅新增。候選鍵 (return_id)、(return_ref)。

|欄位|型別|必填|用途與必要性|參照|
|---|---|---|---|---|
|`return_id`|`uuid`|是|退匯事件鍵供逐筆追查|—|
|`payment_ref`|`text`|是|原實付交易鍵|payouts.payment_ref|
|`return_ref`|`text`|是|銀行退匯憑證唯一號避免重送|—|
|`returned_on`|`date`|是|退回生效日供重算利息|—|
|`returned_amount`|`numeric(22,4)`|是|銀行憑證折算至分配幣別的退回總額供逐行核對|—|

<a id="tbl-payment_return_lines"></a>

#### `payment_return_lines`　退匯分配明細

每筆退匯按原始分配還原本金和利息。 僅新增。候選鍵 (return_id, allocation_id)。

|欄位|型別|必填|用途與必要性|參照|
|---|---|---|---|---|
|`return_id`|`uuid`|是|本次銀行退匯|payment_returns.return_id|
|`allocation_id`|`uuid`|是|原受款分配|benefit_allocations.allocation_id|
|`principal`|`numeric(22,4)`|是|退回本金不含利息|—|
|`interest`|`numeric(22,4)`|是|退回利息不含本金|—|

<a id="dict-27"></a>

### 27　追收與抵銷

<a id="tbl-claim_recoveries"></a>

#### `claim_recoveries`　理賠回收

理賠回收，一個審理單元下的一筆應收權利

追加。PK `(recovery_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`recovery_id` PK|`uuid`|是|理賠回收鍵|容許分次回收|
|`review_unit_id` FK|`uuid`|是|審理單元鍵|歸屬該保障與理賠幣別|
|`recovery_kind`|`text`|是|回收類別|區分溢付追收、保險代位求償、殘值回收與再保攤回|
|`counterparty_id` FK|`uuid`|是|相對人|定位返還或分攤義務人|
|`basis_ref`|`text`|是|權源參照|核對原溢付、處分或分保契約|
|`expected_amount`|`numeric(22,4)`|是|應收本金|區分預估可收與實收|

- `(review_unit_id)` → `claim_review_units(review_unit_id)`
- `(counterparty_id)` → `parties(party_id)`

<a id="tbl-decision_recoveries"></a>

#### `decision_recoveries`　改判追收

一筆溢付應收的改判依據

追加。PK `(recovery_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`recovery_id`|`uuid`|是|應收鍵，追查返還人、金額及分次實收|
|`allocation_decision_id`|`uuid`|是|分配決定鍵，透過分配主檔的 claim_decision_id 回查核賠|

- `(recovery_id)` → `claim_recoveries` 理賠回收
- `(allocation_decision_id)` → `allocation_decisions` 分配決定

<a id="tbl-recovery_sources"></a>

#### `recovery_sources`　追收來源

溢付追收所依據的原實付部分

追加。PK `(recovery_id, payment_ref, allocation_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`recovery_id` PK FK|`uuid`|是|應收鍵|一筆追收可涉及多次實付|
|`payment_ref` PK FK|`text`|是|支付鍵|排除未付或已沖正款|
|`allocation_id` PK FK|`uuid`|是|權利人分配鍵|分別追查每位權利人|
|`amount`|`numeric(22,4)`|是|歸屬本金|防止重複追收|

- `(recovery_id)` → `claim_recoveries(recovery_id)`
- `(payment_ref, allocation_id)` → `payout_lines(payment_ref, allocation_id)`

<a id="tbl-decision_offsets"></a>

#### `decision_offsets`　改判沖減

降額改判取消的未付本金

追加。PK `(allocation_id, adjustment_ref)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`allocation_id`|`uuid`|是|權利人分配鍵，定位被調減的舊款項|
|`adjustment_ref`|`text`|是|沖減明細鍵，連同分配鍵識別負向加減款|
|`allocation_decision_id`|`uuid`|是|分配決定鍵，透過分配主檔的 claim_decision_id 回查核賠|

- `(allocation_decision_id)` → `allocation_decisions` 分配決定
- `(allocation_id, adjustment_ref)` → `settlement_adjustments` 給付結算調整

<a id="tbl-collection_authorities"></a>

#### `collection_authorities`　代領授權

一筆預占的補充代領授權，代領資格須先依 [BR-81](#recipients) 附證核定

追加。PK `(instruction_id, allocation_id, evidence_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`instruction_id` PK FK|`uuid`|是|指令鍵|指定本次收款人|
|`allocation_id` PK FK|`uuid`|是|權利人分配鍵|逐位核對授權|
|`evidence_id` PK FK|`uuid`|是|授權憑據|追溯代理資格與期限|

- `(evidence_id)` → `evidence_records(evidence_id)`
- `(instruction_id, allocation_id)` → `instruction_lines(instruction_id, allocation_id)`

<a id="tbl-recovery_releases"></a>

#### `recovery_releases`　追收沖銷

改判撤銷尚未收回的一筆來源本金

追加。PK `(allocation_decision_id, recovery_id, payment_ref, allocation_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`allocation_decision_id`|`uuid`|是|分配決定鍵，透過分配主檔的 claim_decision_id 回查核賠|
|`recovery_id`|`uuid`|是|原追收|
|`payment_ref`|`text`|是|原付款|
|`allocation_id`|`uuid`|是|權利人分配鍵|
|`amount`|`numeric(22,4)`|是|本次減免債權金額|

- `(allocation_decision_id)` → `allocation_decisions` 分配決定
- `(allocation_id)` → `benefit_allocations` 給付權利人分配明細
- `(recovery_id, payment_ref, allocation_id)` → `recovery_sources` 追收來源

<a id="tbl-recovery_receipts"></a>

#### `recovery_receipts`　理賠回收款實收

理賠回收款實收，一次入帳的金額

追加。PK `(receipt_key)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`receipt_key` PK|`text`|是|入帳明細鍵|避免重複登錄同筆回收|
|`recovery_id` FK|`uuid`|是|理賠回收鍵|核對回收對象與權利|
|`received_on`|`date`|是|收回日|重建應收餘額|
|`amount`|`numeric(22,4)`|是|理賠幣實收額|按實際入帳分次沖銷|

- `(recovery_id)` → `claim_recoveries(recovery_id)`

<a id="tbl-recovery_applications"></a>

#### `recovery_applications`　回收款分攤

回收款分攤，一筆實收款沖抵的一筆原付款來源

|欄位|型別|必填|必要性|
|---|---|---|---|
|`receipt_key`|text|是|定位實收款及其追收債權|
|`payment_ref`|text|是|指定原付款，與分配鍵共同定位|
|`allocation_id`|uuid|是|權利人分配鍵|
|`amount`|numeric(22,4)|是|本筆理賠幣金額，用於逐筆平衡|

<a id="dict-27a"></a>

### 27a　未付權利移轉

<a id="tbl-entitlement_transfers"></a>

#### `entitlement_transfers`　未付權利移轉明細

逐行配對原分配的未付沖減及新取得的本金，一次移轉可以分給多人。

追加。PK `(allocation_id, adjustment_ref, destination_id)`

|欄位|型別|必填|必要性|
|---|---|---|---|
|`allocation_id`|`uuid`|是|原分配鍵|
|`adjustment_ref`|`text`|是|未付本金沖減行|
|`destination_id`|`uuid`|是|承接權利的新分配鍵|
|`amount`|`numeric(22,4)`|是|該筆移轉金額，供多對多對帳|

- `(destination_id)` → `benefit_allocations` 給付權利人分配明細
- `(allocation_id, adjustment_ref)` → `decision_offsets` 改判沖減

<a id="dict-27h"></a>

### 27h　異動影響複查

BR-56　將異動與受影響的舊決定交付既有複查流程。

<a id="tbl-change_reviews"></a>

#### `change_reviews`　異動複查來源

同一次複查可合併多項更正。 僅新增。鍵 (review_id, change_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`review_id`|`uuid`|是|沿用複查及原決定|review_decisions.review_id|
|`change_id`|`uuid`|是|觸發複查的更正|fact_changes.change_id|

<a id="dict-27r"></a>

### 27r　重算比對

BR-58　原案的每次重算獨立留證。

<a id="tbl-replay_attempts"></a>

#### `replay_attempts`　核賠重算驗證

保留成功、原件缺失與重算不符的每次紀錄。 僅新增。鍵 (attempt_id)。

|欄位|型別|必填|用途|參照|
|---|---|---|---|---|
|`attempt_id`|`uuid`|是|獨立驗證鍵|—|
|`decision_id`|`uuid`|是|原封存決定|decision_seals.decision_id|
|`checked_at`|`timestamptz`|是|驗證時間|—|
|`output_hash`|`text`|否|實際結果摘要或無法執行|—|
|`evidence_id`|`uuid`|是|簽署驗證報告|evidence_records.evidence_id|

<a id="dict-28"></a>

### 28　結案後複查

<a id="tbl-review_cases"></a>

#### `review_cases`　審查事項

一項審理單元的一次調查、補件、申覆或爭議

追加。PK `(review_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`review_id` PK|`uuid`|是|作業鍵|同一審理單元可平行辦理不同事項|
|`review_unit_id` FK|`uuid`|是|審理單元鍵|連回案件及所涉保障|
|`review_kind`|`text`|是|作業種類|分辨調查、補件、訴訟或申覆|
|`opened_at`|`timestamptz`|是|開始時間|計算辦理期間|

- `(review_unit_id)` → `claim_review_units(review_unit_id)`

<a id="tbl-review_evidence"></a>

#### `review_evidence`　審查憑據

作業終結採用的一份證據

追加。PK `(review_id, evidence_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`review_id` PK FK|`uuid`|是|作業鍵|一項申覆或調查可有多份來源|
|`evidence_id` PK FK|`uuid`|是|憑據鍵|保留各份原件版本|

- `(review_id)` → `review_cases(review_id)`
- `(evidence_id)` → `evidence_records(evidence_id)`

<a id="tbl-review_decisions"></a>

#### `review_decisions`　審查所涉原決定

一次審查針對的原理賠決定

追加。PK `(review_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`review_id` PK FK|`uuid`|是|審查鍵|申覆必須識別標的|
|`decision_id` FK|`uuid`|是|理賠決定鍵|多次改判後仍能回查|

- `(review_id)` → `review_cases(review_id)`
- `(decision_id)` → `claim_decisions(decision_id)`

<a id="tbl-review_outcomes"></a>

#### `review_outcomes`　審查結論

一次作業的終結結果

追加。PK `(review_id)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`review_id` PK FK|`uuid`|是|作業鍵|每次只保留一份終結記錄|
|`closed_at`|`timestamptz`|是|終結時間|判定是否仍待處理|
|`result_scheme`|`text`|是|代碼表識別|界定碼值適用範圍|
|`result_code`|`text`|是|結果|決定後續核定或重啟|
|`replacement_id` FK|`uuid`|否|履行申覆的新核定|改判時指向取代原判的實際版本|

- `(review_id)` → `review_cases(review_id)`
- `(replacement_id)` → `claim_decisions(decision_id)`

<a id="normal"></a>
<a id="fd"></a>

## 4. 正規化與相依

BR-32 的商品標準數值取決於計畫版本、範圍及條件代碼。個別投保數量依承保條件鍵決定。事件群組與各類事實分表配對，不重存事故日期或就醫院所。選項歸屬依範圍及審理單元決定，選擇事實按時間獨立追加。他保給付金額與收據行分攤各有鍵。限額保留及保額餘額經異動推算。步驟的輸入位置在同一理算步驟內唯一。這些相依假設供靜態審查，外部代碼及規則包須另行確認。

BR-31 以保單鍵或保單號碼識別保單。保單加承保項次決定投保項目，條款加版次決定條文原件，個別承保條件及金額類別共同決定幣別與金額。理算採用表只保存兩端鍵。條件範圍含選填欄位，另以 NULLS NOT DISTINCT 唯一索引禁止相同範圍、起日及登錄時間重複。可空的範圍組合不列作嚴格候選鍵。

¹ 版本鍵為識別用途，義務的業務候選鍵為審理單元加義務參照。收回分攤由收款鍵與實付行共同決定金額，追收鍵由收款鍵取得，避免重複保存。付款指令行決定利息分量，實付依原指令取得分拆。齊備日只依齊備版本，期限由齊備版本、目的與判斷時點決定。在本節粒度與規則下通過。每列屬性為候選鍵聯集加右欄非主屬性。每個最小鍵決定該列所有非主屬性。複合鍵的各部分只識別來源、版本或分段，不能單獨決定該次結果。全主屬性關聯依組合排重。授權鍵可空，僅有值時唯一。外部規則版本及判準版本均不可變，版本定義由來源系統管理，尚未驗證外部函數相依。

發生鍵僅在案件、保障、給付項次與受保對象組合內唯一，與審理單元鍵構成兩組候選鍵。發生清單的原件不複寫到審理單元。共用池由契約項次決定，理算採用行不存池碼。制度決定單位、幣別及核對方式，帳戶只保存共享範圍、期間及上限。目標占用是本次理算事實，異動是獨立過帳，兩者須逐帳戶核對。

保障與項次共同決定給付種類與費用池，受理分類獨立於給付種類。審理單元以保障、項次和對象複合外鍵引用適用清單，不複製商品名稱、條款版本或給付種類。覆核序號只在理算內唯一，事故原因與憑據為兩個獨立集合。個人權利金額是核定事實，分配是履行增額，差額為衍生值。下表按已知相依列出條件，未證明所有外部業務相依。

準備金用途決定成本性質，異動只存明細鍵。收據行與就醫是多對多，橋接表不存費用。前版核定鍵僅於非空時唯一，屬條件唯一索引。現金權利總額是核定事實，差額、在途與可支付額由檢視表推得。帳戶、保障與核定之間的適用關係分表保存。

各表每組候選鍵皆決定整列，第一組為 PK，主屬性取全部候選鍵的聯集。每格一值，重複項目逐列記載。結論只在已列規則且無額外非鍵相依時成立。核定透過理算鍵取得審理單元，期款透過給付鍵取得核定，無須複寫上層鍵。輸入按理算、項目與項次完整決定。核定可由理算鍵或核定鍵識別，避免一個試算結果產生兩筆正式核定。單位鍵決定所屬組織及單位代碼，任職只引用單位鍵。單位名稱與上級可分別異動，因此各自依單位、生效日與登錄時間分開保存。團險理算由任職版本取得單位，由加保版本取得被保險人，不複製名稱與方案。舊資料無法保證無損還原。

BR-29 的審理單元、判準與部位只存於認定標的。每次結論取決於認定鍵，前後關係取決於兩個認定鍵，採用角色取決於理算與認定。BR-30 的協調方式只依目標給付及規則版本決定。來源核定金額由決定取得。扣抵行號有值時才構成理算內的替代識別。

<a id="nf-1"></a>

### 1　主體與組織

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`parties`　主體|(party_id)|party_kind, display_name, lock_version|BR-01 符合|
|`persons`　自然人|(party_id)|birth_date, gender_scheme, gender_code, lock_version|BR-01 符合|
|`party_identifiers`　主體識別資料|(party_id, identifier_scheme, identifier_number)|全為主屬性|BR-01 符合|
|`organizations`　組織|(party_id)|全為主屬性|BR-15 符合|
|`organization_units`　組織單位|(unit_id)、(organization_id, unit_code)|全為主屬性|BR-15 符合|
|`unit_names`　單位名稱|(unit_id, valid_from, recorded_at)|unit_name|BR-15 符合|
|`organization_unit_relations`　單位關聯|(child_unit_id, valid_from, recorded_at)|parent_unit_id|BR-15 符合|
|`party_roles`　組織角色|(party_id, organization_id, role_scheme, role_code, valid_from, recorded_at)|valid_until|BR-15 符合|
|`party_assignments`　任職及成員歸屬|(assignment_id)、(party_id, unit_id, assignment_scheme, assignment_code, valid_from, recorded_at)|valid_until|BR-15 符合|

<a id="nf-2"></a>

### 2　憑據與身分查證

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`evidence_sources`　憑據來源|(source_code)|source_name, lock_version|BR-10 符合|
|`evidence_types`　憑據類別|(type_scheme, type_version, type_code)|type_name, lock_version|BR-10 符合|
|`evidence_records`　來源憑據|(evidence_id)、(source_code, source_ref, version_ref)|type_scheme, type_version, type_code, issuer_party_id, received_at|BR-10 符合|
|`identity_evidence`　待查證身分記載|(identity_entry_id)、(evidence_id, entry_no)|party_kind, identifier_scheme, identifier_number, birth_date, gender_scheme, gender_code|BR-01 符合|
|`identity_reviews`　身分查證結果|(identity_entry_id, reviewed_at)|party_id, reviewer_ref, reason_code|BR-01 符合|
|`identity_review_evidence`　身分查證憑據|(identity_entry_id, reviewed_at, evidence_id)|全為主屬性|BR-10 符合|

<a id="nf-2p"></a>

### 2p　事實寫入交易

依上述粒度，欄值原子化，各候選鍵決定全列，鍵聯集為主屬性。未假設真子集或其他非超鍵決定非主屬性。

|實體|候選鍵|非主屬性|3NF|
|---|---|---|---|
|[fact_transactions　事實寫入交易](#tbl-fact_transactions)|(change_id)|writer_xid, ingested_at|BR-79 所列相依下通過|

<a id="nf-2h"></a>

### 2h　事實與關聯更正

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`fact_changes`　事實異動|(change_id)|entity_name, prior_id, operation, effective_on, recorded_at, actor_ref, change_note|符合 3NF|
|`change_sources`　異動依據|(change_id, evidence_id)|無|符合 3NF|

<a id="nf-2a1"></a>

### 2a1　主體版本明細 1

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`h_parties`　主體歷程|(change_id)|party_id, party_kind, display_name|符合 3NF|
|`h_persons`　自然人歷程|(change_id)|party_id, birth_date, gender_scheme, gender_code|符合 3NF|
|`h_party_identifiers`　主體識別資料歷程|(change_id)|party_id, identifier_scheme, identifier_number|符合 3NF|

<a id="nf-2c"></a>

### 2c　聯絡點與送達偏好

依照本節粒度，候選鍵各自決定所有非鍵欄，未假設其他非平凡決定項。只有鍵欄時無非主屬性。

|表名|候選鍵（首組為主鍵）|依賴完整鍵的非主屬性|結論|
|---|---|---|---|
|[`contact_points`](#tbl-contact_points)　聯絡點|(contact_id)、(channel, endpoint_ref)|無|上述相依下符合 3NF|
|[`party_contacts`](#tbl-party_contacts)　主體聯絡用途|(party_id, contact_id, purpose, effective_at, recorded_at)|permitted, evidence_id|上述相依下符合 3NF|
|[`party_preferences`](#tbl-party_preferences)　主體偏好|(party_id, purpose, preference_scheme, preference_code, effective_at, recorded_at)|selection_code, evidence_id|上述相依下符合 3NF|

<a id="nf-3"></a>

### 3　契約與承保對象

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`policies`　保單|(policy_id) 或 (policy_no)|lock_version|BR-31 符合|
|`policy_roles`　保險契約關係人|(policy_id, party_id, role_scheme, role_code, effective_on, recorded_at)|is_active|BR-31 符合|
|`risk_objects`　實體財物|(object_id)、(object_kind, object_ref)|lock_version|BR-09 符合|
|`insured_subjects`　保險標的|(subject_id)|subject_type|BR-09 符合|
|`subject_parties`　主體標的|(subject_id)、(party_id)|全為主屬性|BR-09 符合|
|`subject_properties`　財物標的|(subject_id)、(object_id)|全為主屬性|BR-09 符合|
|`subject_liabilities`　法律責任標的|(subject_id)、(party_id, scope_ref)|全為主屬性|BR-09 符合|
|`subject_interests`　經濟利益標的|(subject_id)、(party_id, interest_ref)|全為主屬性|BR-09 符合|
|`subject_groups`　群體標的|(subject_id)、(rule_ref)|全為主屬性|BR-09 符合|

<a id="nf-3r"></a>

### 3r　契約間關係

依照本節粒度，候選鍵各自決定所有非鍵欄，未假設其他非平凡決定項。只有鍵欄時無非主屬性。

|表名|候選鍵（首組為主鍵）|依賴完整鍵的非主屬性|結論|
|---|---|---|---|
|[`policy_relationships`](#tbl-policy_relationships)　契約關係沿革|(source_id, target_id, relation_scheme, relation_code, effective_at, recorded_at)|is_active, evidence_id|上述相依下符合 3NF|

<a id="nf-4"></a>

### 4　險種、附約與給付項目

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`policy_coverages`　承保項目|(coverage_id) 或 (policy_id, coverage_no)|coverage_scope, component_kind, product_ref|BR-31 符合|
|`coverage_subjects`　承保對象|(coverage_id, subject_id)|全為主屬性|BR-09 符合|
|`coverage_relations`　承保項目關聯|(coverage_id, related_coverage_id, relation_code)|全為主屬性|BR-17 符合|
|`coverage_effectivity`　承保效力異動|(coverage_id, effective_on, recorded_at)|effective_time, status_code|BR-32 符合|
|`benefit_types`　給付種類|(benefit_scheme, benefit_version, benefit_code)|benefit_name|BR-17 符合|
|`coverage_benefits`　保險給付項目|(coverage_id, benefit_ref)|clause_id, benefit_scheme, benefit_version, benefit_code, expense_pool|BR-31 符合|
|`benefit_term_applications`　給付條款適用|(coverage_id, benefit_ref, modifier_id)|全為主屬性|BR-17 符合|
|`benefit_subjects`　給付適用對象|(coverage_id, benefit_ref, subject_id)|全為主屬性|BR-17 符合|

<a id="nf-4s"></a>

### 4s　契約受益人指定

每個候選鍵決定該表全部欄位。鍵聯集為主屬性，欄值原子化。依本節粒度，未假設任何鍵真子集或其他非超鍵決定非主屬性。可空的條件值不作候選鍵。這是各實體的相依檢查，未假設單一原始大表。

|實體|全部候選鍵|非主屬性|3NF 判定|
|---|---|---|---|
|[beneficiary_designation_scopes　受益人指定範圍](#tbl-beneficiary_designation_scopes)|(scope_id)、(coverage_id, benefit_ref, subject_id)|全為主屬性|BR-70 所列相依下通過|
|[beneficiary_designations　受益人指定版本](#tbl-beneficiary_designations)|(designation_id)、(scope_id, effective_on, recorded_at)|withdrawn|BR-70 所列相依下通過|
|[beneficiary_designation_members　指定受益人明細](#tbl-beneficiary_designation_members)|(designation_id, priority_no, beneficiary_id)|allocation_method, share_numerator, share_denominator, fixed_amount|BR-70 所列相依下通過|
|[beneficiary_designation_evidence　指定受益人憑證](#tbl-beneficiary_designation_evidence)|(designation_id, evidence_id)|全為主屬性|BR-70 所列相依下通過|

<a id="nf-4a"></a>

### 4a　條款適用、承保效期與金額

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`clauses`　保險條款|(clause_id) 或 (clause_scheme, clause_code)|clause_name|BR-31 符合|
|`clause_versions`　保險條款版本|(clause_version_id) 或 (clause_id, version_code)|document_id|BR-31 符合|
|`clause_benefits`　條款給付項目|(clause_version_id, benefit_scheme, benefit_version, benefit_code)|全為主屬性|BR-31 符合|
|`coverage_clauses`　承保項目適用條款|(coverage_clause_id) 或 (coverage_id, clause_version_id, valid_from, recorded_at)|valid_until, evidence_id|BR-31 符合|
|`coverage_terms`　承保條件歷程|(coverage_term_id)|coverage_id, clause_id, subject_id, benefit_ref, valid_from, valid_until, recorded_at, evidence_id|BR-31 符合|
|`coverage_amounts`　承保金額|(coverage_term_id, amount_type)|amount, currency_code|BR-31 符合|

<a id="nf-4b"></a>

### 4b　契約期間與承保對象效力

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`policy_periods`　保險契約期間|(period_id) 或 (policy_id, valid_from, recorded_at)|anniversary_on, valid_until, evidence_id|BR-32 符合|
|`coverage_periods`　承保期間|(span_id) 或 (coverage_id, valid_from, recorded_at)|period_id, span_kind, valid_until, evidence_id|BR-32 符合|
|`premium_payment_terms`　保費繳付約定|(schedule_id) 或 (coverage_id, valid_from, recorded_at)|payment_until, payment_mode, valid_until, evidence_id|BR-32 符合|
|`contract_value_records`　契約價值紀錄|(measure_id) 或 (coverage_id, measure_kind, as_of_on, recorded_at)|quantity, unit_scheme, unit_code, evidence_id|BR-32 符合|
|`coverage_subject_effectivity`　承保對象效力歷程|(coverage_id, subject_id, effective_on, recorded_at)|effective_time, status_code, evidence_id|BR-32 符合|

<a id="nf-4c"></a>

### 4c　計畫版本與投保選擇

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`benefit_plans`　給付計畫|(plan_id) 或 (plan_scheme, plan_code)|全為主屬性|BR-32 符合|
|`benefit_plan_versions`　給付計畫版本|(plan_version_id) 或 (plan_id, version_code)|evidence_id|BR-32 符合|
|`plan_benefit_terms`　計畫給付條件|(plan_version_id, scope_code, term_code)|quantity, unit_scheme, unit_code|BR-32 符合|
|`coverage_plan_selections`　承保計畫選擇歷程|(coverage_term_id)|plan_version_id, units|BR-32 符合|

<a id="nf-5"></a>

### 5　團險與方案

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`group_coverage_units`　團險承保單位|(coverage_id, unit_id)|plan_ref|BR-16 符合|
|`group_enrollments`　團險加退保|(enrollment_id)、(coverage_id, insured_id, member_id, valid_from, recorded_at)|valid_until|BR-16 符合|
|`enrollment_evidence`　加退保憑據|(enrollment_id, evidence_id)|全為主屬性|BR-16 符合|
|`plan_benefits`　團險方案給付|(plan_ref, coverage_id, benefit_ref)|全為主屬性|BR-20 符合|

<a id="nf-5h1"></a>

### 5h1　財物版本明細 1

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`h_risk_objects`　實體財物歷程|(change_id)|object_id, object_kind, object_ref|符合 3NF|

<a id="nf-5p"></a>

### 5p　條款給付約束

依上述粒度，欄值原子化，各候選鍵決定全列，鍵聯集為主屬性。未假設真子集或其他非超鍵決定非主屬性。

|實體|候選鍵|非主屬性|3NF|
|---|---|---|---|
|[award_requirements　條款給付約束](#tbl-award_requirements)|(rule_version_id)|death_basis, amount_mode, amount_type, maximum_factor, basis_ref, cap_scale|BR-75 所列相依下通過|

<a id="nf-6"></a>

### 6　給付規則與判準

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`calculation_rule_versions`　理算規則版本|(rule_version_id)、(rule_scheme, rule_code, version_code)|valid_from, valid_until, recorded_at, artifact_ref|BR-11 符合|
|`benefit_rules`　保險給付規則|(rule_version_id)|product_ref, clause_version_id, benefit_scheme, benefit_version, benefit_code, expense_limited|BR-36 所列相依下符合|
|`rule_modifiers`　規則包修改條款|(rule_version_id,modifier_clause_version_id)|全為主屬性|BR-36 所列相依下符合|
|`benefit_criteria`　給付要件|(rule_version_id,criterion_ref)|全為主屬性|BR-36 所列相依下符合|
|`criterion_outcomes`　判準允許結果|(criterion_ref,result_code)|result_name|通過¹|
|`benefit_coordination_rules`　給付項目協調規則|(rule_version_id)|mode_code|BR-36 所列相依下符合|
|`benefit_dependencies`　給付項目間的扣抵與互斥|(coverage_id,benefit_ref,rule_version_id,source_coverage_id,source_benefit_ref)|全為主屬性|BR-36 所列相依下符合|
|`benefit_deadline_rules`　給付期限規則|(coverage_id,benefit_ref,rule_ref)|全為主屬性|通過¹|
|`required_reviews`　必要覆核|(rule_version_id, stage_code)|全為主屬性|BR-20 符合|

<a id="nf-6d"></a>

### 6d　自負額約定與共用範圍

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`deductible_accounts`　自負額帳戶|(deductible_id)、(policy_id, scope_key)|basis_code, valid_from, valid_until, currency_code, ceiling|符合 3NF|
|`deductible_terms`　共用自負額適用約定|(deductible_id, coverage_term_id)|無|符合 3NF|

<a id="nf-6p"></a>

### 6p　必要產險事實

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`pc_rule_requirements`　產險事實要求|(rule_version_id, fact_kind)|無|符合 3NF|

<a id="nf-6r"></a>

### 6r　規則需要的資料

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|[`rule_fact_inputs`](#tbl-rule_fact_inputs)　規則事實需求|(rule_version_id, entity_name)|allow_absence|上述相依下符合 3NF|

<a id="nf-7"></a>

### 7　限額設定

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`limit_programs`　限額制度|(program_ref)|scope_kind, unit_code, currency_code, mode_code|BR-22 符合|
|`limit_scopes`　限額歸屬範圍|(scope_ref)|scope_kind, party_id, incident_id, subject_id|BR-22 符合|
|`limit_accounts`　限額帳戶|(account_ref)、(program_ref, scope_ref, valid_from)|valid_until, ceiling|BR-22 符合|
|`coverage_limits`　給付適用限額|(coverage_id, benefit_ref, program_ref)|全為主屬性|BR-22 符合|

<a id="nf-8"></a>

### 8　受理與分案

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`claim_submissions`　理賠申請|(submission_id)|received_at, lock_version|BR-02 符合|
|`submission_items`　理賠請求項目|(item_id)|submission_id, request_scheme, request_version, request_code, lock_version|BR-02 符合|
|`item_parties`　請求項目關係人|(item_id, party_id, role_scheme, role_code)|全為主屬性|BR-02 符合|
|`item_evidence`　請求項目憑據|(item_id, evidence_id)|全為主屬性|BR-10 符合|
|`policy_claims`　理賠案件|(claim_id)|policy_id, currency_code, lock_version|BR-31 符合|
|`claim_item_assignments`　請求項目分案|(claim_id, item_id)|assigned_at|BR-20 符合|
|`claim_links`　案件關聯|(claim_id, related_id)|link_code|BR-20 符合|
|`claim_identities`　案件採用身分查證|(claim_id, identity_entry_id, reviewed_at)|全為主屬性|BR-18 符合|
|`claim_targets`　案件比對對象|(claim_id, subject_id)|全為主屬性|BR-18 符合|
|`claim_events`　案件狀態異動|(claim_id, event_no)|state_code, occurred_at, actor_ref, reason_code|BR-12 符合|

<a id="nf-8n"></a>

### 8n　公司案號與子案

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`claim_numbers`　公司案號|(claim_id, issuer_scope)、(issuer_scope, claim_no)|無|符合 3NF|
|`claim_children`　案件父子關係|(child_id)、(parent_id, subclaim_no)|無|符合 3NF|

<a id="nf-9"></a>

### 9　事故與成因

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`incidents`　申報事故|(incident_id)|reported_on_date, lock_version|BR-02 符合|
|`incident_parties`　事故關係人|(incident_party_id)、(incident_id, party_id)|lock_version|BR-02 符合|
|`incident_roles`　事故角色|(incident_party_id, role_scheme, role_code)|全為主屬性|BR-02 符合|
|`incident_categories`　事故類別|(incident_id, category_scheme, category_version, category_code)|全為主屬性|BR-02 符合|
|`item_incidents`　請求項目與事故|(item_id, incident_id)|全為主屬性|BR-02 符合|
|`incident_links`　事故關聯|(prior_id, subsequent_id)|全為主屬性|BR-03 符合|
|`incident_revisions`　事故版本|(revision_id)、(incident_id, recorded_at)|effective_on|BR-11 符合|
|`revision_causes`　事故版本原因|(revision_id, cause_scheme, cause_version, cause_code)|全為主屬性|BR-18 符合|
|`revision_evidence`　事故版本憑據|(revision_id, evidence_id)|全為主屬性|BR-18 符合|

<a id="nf-9p"></a>

### 9p　產險事實、標的與巨災

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`pc_facts`　產險事實紀錄|(fact_id)|recorded_at|符合 3NF|
|`pc_fact_evidence`　產險事實憑據|(fact_id, evidence_id)|無|符合 3NF|
|`object_positions`　標的所在位置沿革|(fact_id)|object_id, effective_at, location_ref|符合 3NF|
|`object_components`　標的組成沿革|(fact_id)|object_id, effective_at, parent_id|符合 3NF|
|`catastrophes`　巨災|(catastrophe_id)|無|符合 3NF|
|`catastrophe_codes`　巨災外部識別|(scheme_code, disaster_ref)|catastrophe_id|符合 3NF|
|`catastrophe_links`　巨災事故歸屬|(fact_id)|catastrophe_id, incident_id, included|符合 3NF|

<a id="nf-9g"></a>

### 9g　地點與風險評估

依照本節粒度，候選鍵各自決定所有非鍵欄，未假設其他非平凡決定項。只有鍵欄時無非主屬性。

|表名|候選鍵（首組為主鍵）|依賴完整鍵的非主屬性|結論|
|---|---|---|---|
|[`geographic_locations`](#tbl-geographic_locations)　地理位置版本|(location_ref)|kind, parent_ref|上述相依下符合 3NF|
|[`location_addresses`](#tbl-location_addresses)　地點地址|(location_ref, contact_id)|無|上述相依下符合 3NF|
|[`place_assessments`](#tbl-place_assessments)　場所風險評估|(assessment_ref)|location_ref, assessed_at, peril_scheme, peril_version, peril_code, result_scheme, result_code, evidence_id|上述相依下符合 3NF|
|[`run_place_assessments`](#tbl-run_place_assessments)　理算採信場所評估|(run_id, fact_id, assessment_ref)|無|上述相依下符合 3NF|

<a id="nf-10"></a>

### 10　審理單元與派案

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`benefit_occurrences`　給付審理事由|(claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref)|basis_id|BR-20 符合|
|`claim_review_units`　理賠審理單元|(review_unit_id)、(claim_id, coverage_id, benefit_ref, subject_id, occurrence_ref)|lock_version|BR-05 符合|
|`item_review_units`　請求與審理單元|(item_id, review_unit_id)|全為主屬性|BR-05 符合|
|`review_unit_claimants`　理賠請求人|(review_unit_id)|party_id|BR-11 符合|
|`review_unit_incidents`　審理單元與事故|(review_unit_id, incident_id)|全為主屬性|BR-11 符合|
|`affected_parties`　第三人傷者|(review_unit_id,incident_party_id)|全為主屬性|通過¹|
|`benefit_due_events`　到期給付基準|(review_unit_id)|due_on, party_id, lock_version|BR-05 符合|
|`claim_unit_assignments`　案件承辦單位|(claim_id, duty_scheme, duty_code, effective_at, recorded_at)|unit_id|BR-16 符合|
|`review_unit_events`　審理單元狀態異動|(review_unit_id, event_no)|state_code, occurred_at, actor_ref, reason_code, reopen_kind|BR-12 符合|
|`review_unit_scopes`　審理單元限額歸屬|(review_unit_id, program_ref)|scope_ref, evidence_id|BR-22 符合|

<a id="nf-10p"></a>

### 10p　索賠提出與法律程序

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`claims_made_terms`　索賠提出制條件|(coverage_term_id, boundary_code)|boundary_at|符合 3NF|
|`legal_matters`　求償與法律程序|(matter_id)、(matter_kind, matter_ref)|無|符合 3NF|
|`matter_claims`　程序關聯理賠案件|(matter_id, claim_id)|無|符合 3NF|
|`liability_demands`　個別求償|(demand_id)、(claim_id, demand_ref)|claimant_id|符合 3NF|
|`unit_demands`　審理單元採審求償|(review_unit_id, demand_id)|無|符合 3NF|
|`matter_roles`　程序當事人任期|(role_id)、(matter_id, claim_id, party_id, role_scheme, role_code, starts_at)|ends_at|符合 3NF|
|`legal_mandates`　法律代理權|(mandate_id)、(role_id, agent_id, act_code, starts_at)|ends_at, evidence_id|符合 3NF|
|`mandate_revocations`　代理權撤回|(mandate_id)|revoked_at, recorded_at, evidence_id|符合 3NF|
|`legal_acts`　求償與法律行為|(fact_id)|demand_id, matter_id, act_code, occurred_at, actor_id, recipient_id, responds_to, provision, amount, currency_code|符合 3NF|
|`act_mandates`　行為採用代理權|(fact_id)|mandate_id|符合 3NF|

<a id="nf-11"></a>

### 11　承保效力與資格

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`coverage_assessments`　承保比對結果|(claim_id, item_id, assessed_at)|result_code, reviewer_ref, reason_code|BR-18 符合|
|`member_eligibility`　成員承保資格|(review_unit_id)|party_id, covered_from, covered_until, lock_version|BR-05 符合|
|`member_eligibility_evidence`　成員資格憑據|(review_unit_id, evidence_id)|全為主屬性|BR-10 符合|

<a id="nf-10m"></a>

### 10m　共享限額成員資格、保留款指派

依上述粒度，欄值原子化，各候選鍵決定全列，鍵聯集為主屬性。未假設真子集或其他非超鍵決定非主屬性。

|實體|候選鍵|非主屬性|3NF|
|---|---|---|---|
|[limit_memberships　共享限額成員資格](#tbl-limit_memberships)|(membership_id)、(scope_ref, party_id, effective_on, recorded_at)|eligible, evidence_id|BR-78 所列相依下通過|
|[hold_assignments　保留款指派](#tbl-hold_assignments)|(hold_id)|review_unit_id, evidence_id, assigned_at|BR-78 所列相依下通過|

<a id="nf-12"></a>

### 12　補件與給付期限

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`document_requirements`　理賠應備文件|(requirement_id) 或 (review_unit_id, requirement_ref)|requested_at, beneficiary_id|BR-33 符合|
|`requirement_assessments`　文件需求審查|(finding_id) 或 (requirement_id,assessed_at)|result_code, reviewer_ref|通過¹|
|`requirement_evidence`　文件審查憑據|(finding_id,evidence_id)|全為主屬性|通過¹|
|`completeness_assessments`　文件齊備認定|(completeness_id)|review_unit_id, assessed_at, complete_on, assessor_ref, beneficiary_id|BR-33 符合|
|`claim_deadlines`　理賠期限|(deadline_id) 或 (completeness_id,purpose,assessed_at)|rule_ref, due_on, starts_on, assessor_ref|通過¹|
|`deadline_evidence`　期限認定憑據|(deadline_id,evidence_id)|全為主屬性|通過¹|

<a id="nf-12s"></a>

### 12s　補件影響範圍

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`change_scopes`　異動影響單元|(change_id, review_unit_id)|無|符合 3NF|

<a id="nf-12h1"></a>

### 12h1　案件版本明細 1

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`h_claim_submissions`　理賠申請歷程|(change_id)|submission_id, received_at|符合 3NF|
|`h_submission_items`　理賠請求項目歷程|(change_id)|item_id, submission_id, request_scheme, request_version, request_code|符合 3NF|
|`h_item_parties`　請求項目關係人歷程|(change_id)|item_id, party_id, role_scheme, role_code|符合 3NF|
|`h_incidents`　申報事故歷程|(change_id)|incident_id, reported_on_date|符合 3NF|
|`h_incident_parties`　事故關係人歷程|(change_id)|incident_party_id, incident_id, party_id|符合 3NF|

<a id="nf-12h2"></a>

### 12h2　案件版本明細 2

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`h_incident_roles`　事故角色歷程|(change_id)|incident_party_id, role_scheme, role_code|符合 3NF|
|`h_incident_categories`　事故類別歷程|(change_id)|incident_id, category_scheme, category_version, category_code|符合 3NF|
|`h_item_incidents`　請求項目與事故歷程|(change_id)|item_id, incident_id|符合 3NF|
|`h_incident_links`　事故關聯歷程|(change_id)|prior_id, subsequent_id|符合 3NF|
|`h_claim_review_units`　理賠審理單元歷程|(change_id)|review_unit_id, claim_id, coverage_id, subject_id, benefit_ref, occurrence_ref|符合 3NF|

<a id="nf-12h3"></a>

### 12h3　案件版本明細 3

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`h_item_review_units`　請求與審理單元歷程|(change_id)|item_id, review_unit_id|符合 3NF|
|`h_benefit_due_events`　到期給付基準歷程|(change_id)|review_unit_id, due_on, party_id|符合 3NF|
|`h_member_eligibility`　成員承保資格歷程|(change_id)|review_unit_id, party_id, covered_from, covered_until|符合 3NF|
|`h_review_unit_claimants`　理賠請求人歷程|(change_id)|review_unit_id, party_id|符合 3NF|
|`h_review_unit_incidents`　審理單元與事故歷程|(change_id)|review_unit_id, incident_id|符合 3NF|

<a id="nf-12h4"></a>

### 12h4　案件版本明細 4

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`h_losses`　損失歷程|(change_id)|loss_id, incident_party_id, object_id, loss_kind|符合 3NF|
|`h_item_losses`　請求項目與損失歷程|(change_id)|item_id, loss_id|符合 3NF|
|`h_item_evidence`　請求項目憑據歷程|(change_id)|item_id, evidence_id|符合 3NF|
|`h_review_unit_losses`　審理單元與損失歷程|(change_id)|review_unit_id, loss_id|符合 3NF|

<a id="nf-13"></a>

### 13　準備金

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`reserve_categories`　準備金類別|(category_scheme, category_version, category_code)|cost_type|BR-05 符合|
|`claim_reserve_lines`　個案賠款準備金明細|(reserve_line_id)、(review_unit_id, category_scheme, category_version, category_code)|全為主屬性|BR-05 符合|
|`reserve_movements`　準備金異動|(posting_ref)|reserve_line_id, posted_on, delta_amount|BR-05 符合|
|`reserve_reversals`　準備金沖正|(original_ref)、(reversing_ref)|全為主屬性|BR-13 符合|

<a id="nf-13b"></a>

### 13b　準備金送核與換算

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`reserve_denominations`　準備金計價|(reserve_line_id)|currency_code|符合 3NF|
|`reserve_batches`　準備金送核批次|(batch_id)|claim_id, submitted_at, submitted_by, line_count|符合 3NF|
|`reserve_proposals`　準備金提案行|(posting_ref)|batch_id, reserve_line_id, tx_currency, tx_amount|符合 3NF|
|`reserve_conversions`　準備金換算步驟|(posting_ref, leg)|rate, rounding_scale, quoted_at, evidence_id, target_amount|符合 3NF|
|`reserve_authorities`　準備金審批授權|(authority_id)|claim_id, approver_id, valid_from, valid_until, ceiling, evidence_id|符合 3NF|
|`reserve_rulings`　準備金批次決議|(batch_id)|authority_id, decided_at, approved|符合 3NF|
|`reserve_receipts`　準備金批次回執|(batch_id)、(receipt_ref)|received_at|符合 3NF|

<a id="nf-14"></a>

### 14　專項查證

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`death_findings`　身故查證|(incident_party_id, checked_at)|finding_code|BR-03 符合|
|`death_finding_evidence`　身故查證憑據|(incident_party_id, checked_at, evidence_id)|全為主屬性|BR-10 符合|
|`functional_findings`　失能及長照認定|(finding_id)|incident_party_id, criterion_ref, result_code, effective_on|BR-03 符合|
|`functional_finding_evidence`　失能及長照認定憑據|(finding_id, evidence_id)|全為主屬性|BR-10 符合|
|`survival_checks`　生存查證|(check_id)|party_id, as_of_date, result_code|BR-03 符合|
|`survival_check_evidence`　生存查證憑據|(check_id, evidence_id)|全為主屬性|BR-10 符合|

<a id="nf-15"></a>

### 15　診療及臨床事實

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`medical_encounters`　就醫紀錄|(encounter_id)|incident_party_id, encounter_type, facility_ref, started_on, ended_on, lock_version|BR-04 符合|
|`ward_segments`　病房區段|(encounter_id, started_at)|ended_at, ward_scheme, ward_version, ward_code, lock_version|BR-04 符合|
|`item_stays`　請求項目與住院|(item_id, encounter_id)|全為主屬性|BR-04 符合|
|`diagnoses`　診斷|(incident_party_id, diagnosis_scheme, diagnosis_version, diagnosis_code, confirmed_on)|全為主屬性|BR-04 符合|
|`diagnosis_evidence`　診斷憑據|(incident_party_id, diagnosis_scheme, diagnosis_version, diagnosis_code, confirmed_on, evidence_id)|全為主屬性|BR-10 符合|
|`diagnosis_versions`　診斷版本|(fact_version_id) 或 (fact_ref,recorded_at)|incident_party_id, diagnosis_scheme, diagnosis_version, diagnosis_code, confirmed_on, state_code, care_encounter_id|通過¹|
|`diagnosis_sources`　診斷版本來源|(fact_version_id,evidence_id)|全為主屬性|通過¹|
|`procedures`　手術及處置|(procedure_id)|incident_party_id, procedure_scheme, procedure_version, procedure_code, performed_on, lock_version|BR-04 符合|
|`assessments`　臨床評估|(assessment_id)|incident_party_id, assessed_on, lock_version, care_encounter_id|BR-04 符合|
|`assessment_metrics`　量表指標|(instrument_scheme, instrument_code, version_code, metric_code)|全為主屬性|BR-04 符合|
|`assessment_results`　量測結果|(assessment_id, instrument_scheme, instrument_code, version_code, metric_code)|measurement, lock_version|BR-04 符合|

<a id="nf-15a"></a>

### 15a　事故時點、治療場次與部位

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`incident_windows`　事故時間區間|(revision_id)|started_at, ended_at, zone_name|BR-32 符合|
|`procedure_sessions`　診療場次|(session_id) 或 (encounter_id, session_no)|全為主屬性|BR-32 符合|
|`procedure_encounters`　處置場次歸屬|(change_id)|session_id|BR-32 符合|
|`procedure_sites`　處置部位|(change_id, site_scheme, site_version, site_code, side_code)|全為主屬性|BR-32 符合|

<a id="nf-15r"></a>

### 15r　非人身標的受診歸屬

依照本節粒度，候選鍵各自決定所有非鍵欄，未假設其他非平凡決定項。只有鍵欄時無非主屬性。

|表名|候選鍵（首組為主鍵）|依賴完整鍵的非主屬性|結論|
|---|---|---|---|
|[`encounter_objects`](#tbl-encounter_objects)　就醫版本受診標的|(change_id)|subject_id, evidence_id|上述相依下符合 3NF|

<a id="nf-16"></a>

### 16　通用費用憑證與分攤

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|[`expense_documents`　費用憑證](#tbl-expense_documents)|(receipt_ref)|issuer_party_id, issued_on, currency_code, lock_version, external_key|BR-82 各非鍵欄位依賴全鍵|
|[`expense_lines`　費用明細](#tbl-expense_lines)|(receipt_ref, line_no)|expense_scheme, expense_version, expense_code, line_amount, lock_version|BR-82 各非鍵欄位依賴全鍵|
|[`expense_encounters`　費用分攤與就醫](#tbl-expense_encounters)|(receipt_ref, line_no, split_no)|encounter_id|BR-82 各非鍵欄位依賴全鍵|
|[`expense_losses`　費用分攤與損失](#tbl-expense_losses)|(receipt_ref, line_no, split_no)|loss_id|BR-82 各非鍵欄位依賴全鍵|
|[`item_expenses`　申請項目與費用明細](#tbl-item_expenses)|(item_id, receipt_ref, line_no)|全為主屬性|BR-82 各非鍵欄位依賴全鍵|
|[`expense_allocations`　費用分攤](#tbl-expense_allocations)|(receipt_ref, line_no, split_no)|amount, replaces_split, replacement_code|BR-82 各非鍵欄位依賴全鍵|

<a id="nf-16h1"></a>

### 16h1　醫療版本明細 1

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`h_medical_encounters`　就醫紀錄歷程|(change_id)|encounter_id, incident_party_id, encounter_type, facility_ref, started_on, ended_on|符合 3NF|
|`h_ward_segments`　病房區段歷程|(change_id)|encounter_id, started_at, ended_at, ward_scheme, ward_version, ward_code|符合 3NF|
|`h_item_stays`　請求項目與住院歷程|(change_id)|item_id, encounter_id|符合 3NF|
|`h_procedures`　手術及處置歷程|(change_id)|procedure_id, incident_party_id, procedure_scheme, procedure_version, procedure_code, performed_on|符合 3NF|
|`h_assessments`　臨床評估歷程|(change_id)|assessment_id, incident_party_id, assessed_on, care_encounter_id|符合 3NF|

<a id="nf-16h2"></a>

### 16h2　費用與就醫關聯歷程

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`h_assessment_results`　量測結果歷程|(change_id)|assessment_id, instrument_scheme, instrument_code, version_code, metric_code, measurement|符合 3NF|
|[`h_expense_documents`　費用憑證歷程](#tbl-h_expense_documents)|(change_id)|receipt_ref, issuer_party_id, issued_on, currency_code, external_key|BR-82 各非鍵欄位依賴全鍵|
|[`h_expense_lines`　費用明細歷程](#tbl-h_expense_lines)|(change_id)|receipt_ref, line_no, expense_scheme, expense_version, expense_code, line_amount|BR-82 各非鍵欄位依賴全鍵|
|[`h_expense_encounters`　費用分攤與就醫歷程](#tbl-h_expense_encounters)|(change_id)|receipt_ref, line_no, split_no, encounter_id|BR-82 各非鍵欄位依賴全鍵|
|[`h_expense_losses`　費用分攤與損失歷程](#tbl-h_expense_losses)|(change_id)|receipt_ref, line_no, split_no, loss_id|BR-82 各非鍵欄位依賴全鍵|
|[`h_item_expenses`　申請項目與費用明細歷程](#tbl-h_item_expenses)|(change_id)|item_id, receipt_ref, line_no|BR-82 各非鍵欄位依賴全鍵|

<a id="nf-17"></a>

### 17　損失與責任

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`losses`　損失|(loss_id)|incident_party_id, object_id, loss_kind, lock_version|BR-08 符合|
|`item_losses`　請求項目與損失|(item_id, loss_id)|全為主屬性|BR-08 符合|
|`review_unit_losses`　審理單元與損失|(review_unit_id, loss_id)|全為主屬性|BR-14 符合|
|`loss_assessment_evidence`　定損憑據|(decision_id, loss_id, evidence_id)|全為主屬性|BR-10 符合|
|`liability_shares`　賠償責任分攤|(decision_id, loss_id, party_id)|share_ratio|BR-08 符合|

<a id="nf-18"></a>

### 18　給付要件認定

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`assessment_cases`　給付要件認定標的|(assessment_case_id) 或 (review_unit_id,criterion_ref,assessment_ref)|全為主屬性|BR-29 符合|
|`benefit_eligibility_assessments`　保險給付要件認定|(determination_id)|assessment_case_id, effective_on, result_code, assessed_at, assessor_ref|BR-29 符合|
|`assessment_relations`　認定前後關係|(previous_id,replacement_id)|relation_type, reason_code|BR-29 符合|
|`assessment_evidence`　給付要件認定憑據|(determination_id,evidence_id)|全為主屬性|通過¹|
|`assessment_diagnoses`　採信診斷|(determination_id,fact_version_id)|全為主屬性|通過¹|
|`assessment_procedures`　採信手術|(determination_id,procedure_id)|全為主屬性|通過¹|
|`assessment_observations`　採信量測|(determination_id,assessment_id,instrument_scheme, instrument_code,version_code,metric_code)|全為主屬性|通過¹|

<a id="nf-18a"></a>

### 18a　契約給付事件與持續資格

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`benefit_event_groups`　給付事件認定群組|(event_group_id)|clause_version_id, purpose, window_start, window_end, determined_at, evidence_id|BR-32 符合|
|`benefit_event_encounters`　群組就醫明細|(event_group_id, encounter_id)|全為主屬性|BR-32 符合|
|`benefit_event_incidents`　群組事故明細|(event_group_id, revision_id)|全為主屬性|BR-32 符合|
|`benefit_event_procedures`　群組處置明細|(event_group_id, procedure_id)|全為主屬性|BR-32 符合|
|`qualification_intervals`　持續資格認定期間|(interval_id)|determination_id, purpose, threshold_on, result_code, valid_from, valid_until, recorded_at, evidence_id|BR-32 符合|

<a id="nf-18b"></a>

### 18b　給付選擇與互斥範圍

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`election_scopes`　互斥給付範圍|(scope_id) 或 (scope_ref)|evidence_id|BR-32 符合|
|`benefit_election_items`　給付選項明細|(scope_id, review_unit_id)|option_code|BR-32 符合|
|`benefit_elections`　給付選擇歷程|(election_id) 或 (scope_id, chosen_at)|actor_id, principal_id, chosen_option, evidence_id|BR-32 符合|

<a id="nf-18c"></a>

### 18c　跨保單分攤與其他保險給付

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`other_insurance_coverages`　其他保險承保資料|(other_id)|insurer_id, contract_ref, local_coverage_id, insured_id, applied_at, insured_amount, currency_code, recorded_at, evidence_id|BR-32 符合|
|`other_insurance_payments`　其他保險給付紀錄|(payment_id) 或 (external_event_id, recorded_at)|other_id, paid_amount, proof_kind|BR-33 符合|
|`other_payment_evidence`　其他給付憑據|(payment_id, evidence_id)|全為主屬性|BR-32 符合|
|`other_payment_expenses`　他保給付費用分攤|(payment_id, receipt_ref, line_no)|amount|BR-32 符合|

<a id="nf-18d"></a>

### 18d　他保付款事件

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`external_payment_events`　他保付款事件|(external_event_id) 或 (issuer_ref, source_ref)|全為主屬性|BR-33 符合|

<a id="nf-19v"></a>

### 19v　核定金額基礎、理算採用成員資格、理算交易快照

依上述粒度，欄值原子化，各候選鍵決定全列，鍵聯集為主屬性。未假設真子集或其他非超鍵決定非主屬性。

|實體|候選鍵|非主屬性|3NF|
|---|---|---|---|
|[run_award_bases　核定金額基礎](#tbl-run_award_bases)|(run_id)|coverage_term_id, award_cap|BR-75 所列相依下通過|
|[run_memberships　理算採用成員資格](#tbl-run_memberships)|(run_id, program_ref, basis_on)|membership_id|BR-78 所列相依下通過|
|[run_visibility　理算交易快照](#tbl-run_visibility)|(run_id)|reader_xid, read_snapshot|BR-79 所列相依下通過|

<a id="nf-19"></a>

### 19　理算基準與採信

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`claim_calculations`　理賠理算|(run_id)|review_unit_id, rule_version_id, basis_on, knowledge_at, calculated_at, snapshot_id, prepared_by, suggested_amount|BR-11 符合|
|`run_basis_dates`　理算基準日|(run_id, purpose, basis_on)|evidence_id|BR-20 符合|
|`run_coverage_terms`　理算採用承保條件|(run_id, coverage_term_id)|全為主屬性|BR-31 符合|
|`run_clauses`　理算採用條款|(run_id, coverage_clause_id)|全為主屬性|BR-31 符合|
|`run_terms`　修改條款判斷|(run_id, modifier_id)|result_code, reason_code|BR-20 符合|
|`run_group_basis`　團險理算依據|(run_id)|assignment_id, enrollment_id, exclusion_code|BR-16 符合|
|`run_identities`　理算採用身分查證|(run_id, identity_entry_id, reviewed_at)|全為主屬性|BR-20 符合|
|`run_incidents`　理算採用事故|(run_id, revision_id)|全為主屬性|BR-11 符合|
|`run_evidence`　理算憑據|(run_id, evidence_id)|全為主屬性|BR-11 符合|
|`run_assessments`　理算採信認定|(run_id,determination_id)|basis_role|BR-29 符合|

<a id="nf-19a"></a>

### 19a　理算採用的契約與事件依據

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`run_coverage_clocks`　理算保障時點|(run_id)|basis_at, zone_name, evidence_id|BR-32 符合|
|`run_periods`　理算契約期間|(run_id)|span_id, schedule_id|BR-32 符合|
|`run_contract_values`　理算契約價值|(run_id, measure_id)|全為主屬性|BR-32 符合|
|`run_event_groups`　理算事件分組|(run_id, event_group_id)|全為主屬性|BR-32 符合|
|`run_qualifications`　理算持續資格|(run_id, interval_id)|全為主屬性|BR-32 符合|
|`run_elections`　理算給付選擇|(run_id, election_id)|全為主屬性|BR-32 符合|

<a id="nf-19p"></a>

### 19p　理算採用產險事實

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`run_pc_facts`　理算採用產險事實|(run_id, fact_id)|無|符合 3NF|
|`run_act_exclusions`　理算排除法律行為|(run_id, fact_id)|reason_code, evidence_id|符合 3NF|
|`run_object_dates`　標的採用事故時點|(run_id, fact_id, revision_id)|無|符合 3NF|

<a id="nf-19h"></a>

### 19h　理算採用事實歷程

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`run_fact_changes`　理算事實版本|(run_id, change_id, used_on)|無|符合 3NF|

<a id="nf-19r"></a>

### 19r　事實核對與重算封存

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|[`run_fact_checks`](#tbl-run_fact_checks)　理算事實核對|(run_id, entity_name)|status_code, expected_hash, reason_code, evidence_id|上述相依下符合 3NF|
|[`run_archives`](#tbl-run_archives)　理算重現封存|(run_id)|engine_hash, rule_hash, input_hash, output_hash|上述相依下符合 3NF|

<a id="nf-20"></a>

### 20　理算與前項給付

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`calculation_inputs`　理算輸入|(run_id, input_code, item_no)|numeric_input, coded_input|BR-11 符合|
|`input_evidence`　理算輸入憑據|(run_id, input_code, item_no, evidence_id)|全為主屬性|BR-20 符合|
|`calculation_items`　理算明細|(run_id, line_no)|component_code, amount|BR-11 符合|
|`calculation_prior_awards`　理算引用的其他項目核定|(run_id,source_decision_id)|line_no|BR-30 符合|
|`calculation_adjustments`　理算調整|(run_id, adjustment_no)|delta_amount, reason_code, actor_ref|BR-11 符合|
|[`run_expenses`　理算認列費用](#tbl-run_expenses)|(run_id, receipt_ref, line_no, split_no)|recognized, expense_item_id, expense_rate, rate_on, rate_scale, rate_evidence_id, converted_amount|BR-82 各非鍵欄位依賴全鍵|
|`benefit_eligibility_periods`　持續給付資格期間|(run_id, valid_from)|valid_until, state_code|BR-11 符合|
|`run_limits`　理算限額用量|(run_id, account_ref)|target_usage, basis_ref|BR-19 符合|
|`limit_bases`　限額分攤依據|(run_id,program_ref,evidence_id,source_line)|basis_on, usage_qty|通過¹|

<a id="nf-20a"></a>

### 20a　分攤與理算步驟

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`run_other_payments`　理算採用他保給付|(run_id, payment_id)|recognized, exchange_evidence_id|BR-33 符合|
|`coordination_shares`　跨契約責任分攤|(run_id, other_id)|priority_no, share_amount, refund_amount, evidence_id|BR-32 符合|
|`calculation_steps`　理算運算步驟|(run_id, step_no)|operation_code, rounding_code, step_result, line_no|BR-32 符合|
|`step_operands`　理算運算元|(run_id, step_no, operand_no)|prior_step, input_code, item_no|BR-32 符合|

<a id="nf-20b"></a>

### 20b　分段理算與契約更正

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`calculation_segments`　理算期間明細|(run_id, step_no)|span_id, coverage_term_id, from_on, until_on|BR-33 符合|
|`run_corrections`　理算採用更正|(run_id, coverage_term_id, evidence_id)|impact_code|BR-33 符合|

<a id="nf-20d"></a>

### 20d　自負額扣抵

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`run_deductibles`　自負額理算行|(run_id, line_no)|deductible_id|符合 3NF|

<a id="nf-21"></a>

### 21　覆核與例外

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`review_candidates`　候選手術|(claim_id,coverage_id,benefit_ref,procedure_id)|evidence_id|通過¹|
|`candidate_results`　候選手術處理結果|(claim_id,coverage_id,benefit_ref,procedure_id,reviewed_at)|review_unit_id, reason_code, reviewer_ref|通過¹|
|`run_reviews`　理算覆核|(run_id, step_no)|stage_code, actor_ref, reviewed_at, authority_ref, result_code|BR-18 符合|
|`rule_conclusions`　規則建議結果|(run_id)|outcome, evidence_id, reason_code|通過¹|
|`decision_exceptions`　例外核准|(run_id)|approved_code, authority_ref, exception_code, reason_code, evidence_id|通過¹|

<a id="nf-21n"></a>

### 21n　通知送達途徑

依照本節粒度，候選鍵各自決定所有非鍵欄，未假設其他非平凡決定項。只有鍵欄時無非主屬性。

|表名|候選鍵（首組為主鍵）|依賴完整鍵的非主屬性|結論|
|---|---|---|---|
|[`notice_routes`](#tbl-notice_routes)　決定通知途徑|(decision_id, recipient_id, evidence_id, contact_id, sent_at)|無|上述相依下符合 3NF|

<a id="nf-22"></a>

### 22　核賠與通知

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`claim_decisions`　理賠決定|(decision_id)、(run_id)|cash_entitlement, prior_decision_id, decided_at, decision_code, reason_code, reviewer_ref|BR-05 符合|
|`decision_evidence`　理賠決定憑據|(decision_id, evidence_id)|weight_code, reason_code|BR-10 符合|
|`decision_deaths`　核賠採用身故查證|(decision_id)|incident_party_id, checked_at|BR-06 符合|
|`decision_causes`　核賠採用事故原因|(decision_id, revision_id, cause_scheme, cause_version, cause_code)|finding_code|BR-06 符合|
|`decision_findings`　核賠採用失能與長照認定|(decision_id, finding_id)|basis_role|BR-06 符合|
|`decision_survival`　核賠採用生存查證|(decision_id)|check_id|BR-06 符合|
|`decision_losses`　核定損失|(decision_id, loss_id)|assessed_amount, liability_mode|BR-08 符合|
|`decision_seals`　理賠決定封存|(decision_id)|sealed_at|BR-18 符合|
|`decision_notices`　理賠決定通知|(decision_id, recipient_id, evidence_id)|全為主屬性|BR-21 符合|
|`limit_movements`　限額異動|(decision_id, account_ref)|delta_amount|BR-11 符合|

<a id="nf-22a"></a>

### 22a　額度保留、履行與承保異動

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`limit_holds`　額度預占與保留|(hold_id) 或 (account_ref, entitlement_ref)|evidence_id|BR-32 符合|
|`limit_hold_events`　額度保留異動|(hold_id, recorded_at)|state_code, held_qty, decision_id, evidence_id|BR-32 符合|
|`coverage_amount_movements`　承保金額異動|(movement_id)|coverage_term_id, amount_type, movement_kind, delta_amount, effective_at, recorded_at, decision_id, evidence_id|BR-32 符合|
|`decision_effects`　給付引致承保效力異動|(coverage_id, effective_on, recorded_at)|decision_id, evidence_id|BR-32 符合|

<a id="nf-22b"></a>

### 22b　受益權分配決定與封存

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`allocation_decisions`　分配決定|(allocation_decision_id)|claim_decision_id, prior_allocation_decision_id, decided_at, reviewer_ref, reason_code|BR-33 符合|
|`allocation_evidence`　分配決定憑據|(allocation_decision_id, evidence_id)|全為主屬性|BR-33 符合|
|`allocation_seals`　分配封存|(allocation_decision_id)|sealed_at|BR-33 符合|

<a id="nf-23"></a>

### 23　給付權利與義務

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`beneficiary_findings`　給付權利人認定|(allocation_decision_id, beneficiary_id)|basis_code, result_code, right_amount|BR-33 符合|
|`beneficiary_finding_evidence`　給付權利認定憑據|(allocation_decision_id, beneficiary_id, evidence_id)|全為主屬性|BR-33 符合|
|`benefit_obligations`　保險給付義務|(obligation_id) 或 (review_unit_id,obligation_ref)|全為主屬性|通過¹|
|`period_rights`　各版給付權利|(allocation_decision_id, beneficiary_id, obligation_id)|amount|BR-33 符合|
|`awarded_benefits`　核定給付內容|(benefit_id) 或 (allocation_decision_id, benefit_kind)|全為主屬性|BR-33 符合|
|`premium_waivers`　保費豁免|(benefit_id, premium_ref, starts_on)|ends_before|BR-06 符合|
|`waiver_events`　豁免狀態異動|(benefit_id, premium_ref, starts_on, effective_on)|state_code, evidence_id|BR-21 符合|
|`fund_redemptions`　基金贖回|(trade_ref)|decision_id, fund_ref, valuation_on, units, proceeds|BR-06 符合|

<a id="nf-23a"></a>

### 23a　擔保權與清償順位

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`security_interests`　標的擔保權|(interest_id)|subject_id, creditor_id, debtor_id, evidence_id|BR-32 符合|
|`priority_settlements`　優先清償明細|(allocation_decision_id, interest_id)|priority_no, outstanding, allocated, evidence_id|BR-33 符合|

<a id="nf-20r"></a>

### 20r　他保費用採用與複查

依照本節粒度，候選鍵各自決定所有非鍵欄，未假設其他非平凡決定項。只有鍵欄時無非主屬性。

|表名|候選鍵（首組為主鍵）|依賴完整鍵的非主屬性|結論|
|---|---|---|---|
|[`run_payment_expenses`　他保費用採用明細](#tbl-run_payment_expenses)|(run_id, payment_id, receipt_ref, line_no, split_no)|receipt_amount, original_amount, recognized|BR-82 各非鍵欄位依賴全鍵|
|[`other_payment_reviews`](#tbl-other_payment_reviews)　他保給付複查來源|(review_id, payment_id)|無|上述相依下符合 3NF|

<a id="nf-23r"></a>

### 23r　抵押債權優先資格

依照本節粒度，候選鍵各自決定所有非鍵欄，未假設其他非平凡決定項。只有鍵欄時無非主屬性。

|表名|候選鍵（首組為主鍵）|依賴完整鍵的非主屬性|結論|
|---|---|---|---|
|[`mortgage_rules`](#tbl-mortgage_rules)　抵押優先給付規則|(rule_version_id)|zone_name, cure_days, proof_days|上述相依下符合 3NF|
|[`mortgage_findings`](#tbl-mortgage_findings)　抵押權保費資格認定|(allocation_decision_id, interest_id)|premium_current, evidence_id, notified_on, notice_id, paid_on, payment_id|上述相依下符合 3NF|
|[`mortgage_proofs`](#tbl-mortgage_proofs)　抵押清償繳款證明|(allocation_decision_id, interest_id, payment_ref)|evidence_id|上述相依下符合 3NF|

<a id="nf-23s"></a>

### 23s　核定分配方法與比例

每個候選鍵決定該表全部欄位。鍵聯集為主屬性，欄值原子化。依本節粒度，未假設任何鍵真子集或其他非超鍵決定非主屬性。可空的條件值不作候選鍵。這是各實體的相依檢查，未假設單一原始大表。

|實體|全部候選鍵|非主屬性|3NF 判定|
|---|---|---|---|
|[allocation_terms　核定分配依據](#tbl-allocation_terms)|(allocation_decision_id)|designation_id, priority_no, rounding_scale, override_reason_code|BR-71 所列相依下通過|
|[beneficiary_shares　核定受益份額](#tbl-beneficiary_shares)|(allocation_decision_id, beneficiary_id)|allocation_method, share_numerator, share_denominator|BR-71 所列相依下通過|

<a id="nf-23p"></a>

### 23p　分配例外憑證

依上述粒度，欄值原子化，各候選鍵決定全列，鍵聯集為主屬性。未假設真子集或其他非超鍵決定非主屬性。

|實體|候選鍵|非主屬性|3NF|
|---|---|---|---|
|[allocation_override_evidence　分配例外憑證](#tbl-allocation_override_evidence)|(allocation_decision_id, evidence_id)|全為主屬性|BR-71 所列相依下通過|

<a id="nf-24"></a>

### 24　分期與分配

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`benefit_installments`　保險給付期次|(installment_id)、(benefit_id, installment_no)|due_on, approved_amount, entitlement_on, obligation_id|BR-07 符合|
|`installment_survival`　期次生存查證|(installment_id, check_id)|全為主屬性|BR-07 符合|
|`installment_findings`　期次失能與長照認定|(installment_id, finding_id)|全為主屬性|BR-07 符合|
|`installment_events`　期次付款管制|(installment_id, event_no)|state_code, evidence_id|BR-21 符合|
|`benefit_allocations`　給付權利人分配明細|(allocation_id)、(installment_id, beneficiary_id)|principal|BR-07 符合|
|`settlement_adjustments`　給付結算調整|(allocation_id, adjustment_ref)|adjustment_code, amount|BR-07 符合|

<a id="nf-24r"></a>

### 24r　給付受領指定、給付受領明細、受領依據

依上述粒度，欄值原子化，各候選鍵決定全列，鍵聯集為主屬性。未假設真子集或其他非超鍵決定非主屬性。

|實體|候選鍵|非主屬性|3NF|
|---|---|---|---|
|[benefit_recipient_assignments　給付受領指定](#tbl-benefit_recipient_assignments)|(assignment_id)、(allocation_id, determined_at)|prior_assignment_id, determined_by, reason_code|BR-81 所列相依下通過|
|[benefit_recipients　給付受領明細](#tbl-benefit_recipients)|(benefit_recipient_id)、(assignment_id, party_id)|recipient_role, principal_amount, interest_amount, valid_until|BR-81 所列相依下通過|
|[recipient_evidence　受領依據](#tbl-recipient_evidence)|(benefit_recipient_id, evidence_id)|全為主屬性|BR-81 所列相依下通過|

<a id="nf-25"></a>

### 25　遲延利息

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`late_interest_calculations`　遲延利息理算|(calculation_id) 或 (allocation_id,calculated_at)|deadline_id, until_on, evidence_id|通過¹|
|`interest_suspensions`　停計期間|(calculation_id,from_on)|until_on, reason_scheme, reason_code, evidence_id|通過¹|
|`interest_segments`　計息區段|(calculation_id,from_on)|until_on, principal, annual_rate, amount|通過¹|
|`late_interest_decisions`　遲延利息核定|(calculation_id)|decided_at, reviewer_ref, amount, reason_code, authorization_ref|通過¹|

<a id="nf-25a"></a>

### 25a　債權抵銷與付款前結算

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`offset_debts`　可抵銷債權|(debt_id) 或 (debt_ref)|debtor_id, debt_kind, currency_code, amount, evidence_id|BR-33 符合|
|`offset_applications`　債權抵銷明細|(allocation_id, adjustment_ref)|debt_id, effective_on|BR-33 符合|
|`settlements`　結算核准|(settlement_id)|approved_at, approver_ref|BR-33 符合|
|`settlement_items`　結算明細|(settlement_id, allocation_id)|principal_open, interest_open|BR-33 符合|

<a id="nf-26"></a>

### 26　付款與退匯

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`settlement_authorizations`　結算調整授權|(authorization_ref)|allocation_id, adjustment_code, amount, approver_ref, evidence_id, accrual_from, accrual_until|BR-21 符合|
|`fx_confirmations`　匯率確認|(instruction_id)|rate, rounding_scale, evidence_id|BR-21 符合|
|`payment_instructions`　付款指示|(instruction_id)、(idempotency_key)|payee_id, currency_code, requested_amount|BR-13 符合|
|`instruction_lines`　付款指示明細|(instruction_id, allocation_id)、(instruction_id, benefit_recipient_id)|reserved_amount, interest_amount, settlement_id|BR-33、81 符合|
|`payment_events`　付款狀態異動|(instruction_id, event_no)|state_code, occurred_at, actor_ref, reason_code|BR-12 符合|
|`payouts`　實際付款|(payment_ref)、(instruction_id)|payee_id, paid_on, currency_code, paid_amount|BR-07 符合|
|`payout_lines`　實付明細|(payment_ref, allocation_id)|settled_amount|BR-07 符合|
|`payout_reversals`　付款沖正|(payment_ref)、(reversal_ref)|reversed_on, reason_code|BR-13 符合|
|`interest_returns`　溢付利息收回|(receipt_ref)|allocation_id, received_on, amount|通過¹|

<a id="nf-26s"></a>

### 26s　理賠請款與財務回報

每個候選鍵決定該表全部欄位。鍵聯集為主屬性，欄值原子化。依本節粒度，未假設任何鍵真子集或其他非超鍵決定非主屬性。可空的條件值不作候選鍵。這是各實體的相依檢查，未假設單一原始大表。

|實體|全部候選鍵|非主屬性|3NF 判定|
|---|---|---|---|
|[payment_requests　理賠請款單](#tbl-payment_requests)|(instruction_id)|payee_ref, submitted_at|BR-72、73 所列相依下通過|
|[payment_request_sources　請款明細來源](#tbl-payment_request_sources)|(request_line_id)、(instruction_id, allocation_id, component_code)|line_amount|BR-72、73 所列相依下通過|
|[payment_result_events　財務回報識別](#tbl-payment_result_events)|(result_ref)、(instruction_id, event_no)|全為主屬性|BR-72、73 所列相依下通過|

<a id="nf-26a"></a>

### 26a　實付與承保效力

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`payout_effects`　實付引致承保效力異動|(coverage_id, effective_on, recorded_at)|payment_ref, allocation_id, evidence_id|BR-32 符合|

<a id="nf-26b"></a>

### 26b　聯名支付工具

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`joint_instruments`　聯名支付工具|(instruction_id)、(instrument_ref)|primary_role_scheme, primary_role|符合 3NF|
|`instrument_copayees`　共同收款人|(instruction_id, party_id)|role_scheme, role_code, evidence_id|符合 3NF|

<a id="nf-26r"></a>

### 26r　銀行逐次退匯

依照本節粒度，候選鍵各自決定所有非鍵欄，未假設其他非平凡決定項。只有鍵欄時無非主屬性。

|表名|候選鍵（首組為主鍵）|依賴完整鍵的非主屬性|結論|
|---|---|---|---|
|[`payment_returns`](#tbl-payment_returns)　銀行退匯憑證|(return_id)、(return_ref)|payment_ref, returned_on, returned_amount|上述相依下符合 3NF|
|[`payment_return_lines`](#tbl-payment_return_lines)　退匯分配明細|(return_id, allocation_id)|principal, interest|上述相依下符合 3NF|

<a id="nf-27"></a>

### 27　追收與抵銷

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`claim_recoveries`　理賠回收|(recovery_id)|review_unit_id, recovery_kind, counterparty_id, basis_ref, expected_amount|BR-13 符合|
|`decision_recoveries`　改判追收|(recovery_id)|allocation_decision_id|BR-33 符合|
|`recovery_sources`　追收來源|(recovery_id, payment_ref, allocation_id)|amount|BR-19 符合|
|`decision_offsets`　改判沖減|(allocation_id, adjustment_ref)|allocation_decision_id|BR-33 符合|
|`collection_authorities`　代領授權|(instruction_id, allocation_id, evidence_id)|全為主屬性|BR-19 符合|
|`recovery_releases`　追收沖銷|(allocation_decision_id, recovery_id, payment_ref, allocation_id)|amount|BR-33 符合|
|`recovery_receipts`　理賠回收款實收|(receipt_key)|recovery_id, received_on, amount|BR-13 符合|
|`recovery_applications`　回收款分攤|(receipt_key,payment_ref,allocation_id)|amount|通過¹|

<a id="nf-27a"></a>

### 27a　未付權利移轉

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`entitlement_transfers`　未付權利移轉明細|(allocation_id, adjustment_ref, destination_id)|amount|BR-33 符合|

<a id="nf-27h"></a>

### 27h　異動影響複查

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|`change_reviews`　異動複查來源|(review_id, change_id)|無|符合 3NF|

<a id="nf-27r"></a>

### 27r　重算比對

|表名|候選鍵|非主屬性|結論|
|---|---|---|---|
|[`replay_attempts`](#tbl-replay_attempts)　核賠重算驗證|(attempt_id)|decision_id, checked_at, output_hash, evidence_id|上述相依下符合 3NF|

<a id="nf-28"></a>

### 28　結案後複查

|表名|候選鍵|非主屬性|規則與 3NF|
|---|---|---|---|
|`review_cases`　審查事項|(review_id)|review_unit_id, review_kind, opened_at|BR-14 符合|
|`review_evidence`　審查憑據|(review_id, evidence_id)|全為主屬性|BR-21 符合|
|`review_decisions`　審查所涉原決定|(review_id)|decision_id|BR-18 符合|
|`review_outcomes`　審查結論|(review_id)|closed_at, result_scheme, result_code, replacement_id|BR-14 符合|

<a id="checks"></a>

## 5. 完整性與驗收

<a id="accept13"></a>

### 實際條款反推驗收

以下由條款擷取文字推導預期結果，金額及日期組合為測試輸入。條文效力及適用版本須以契約原件核對。本表為靜態驗收規格，未執行資料庫交易。

|編號|條款來源|輸入|預期結果與反查重點|
|---|---|---|---|
|01|[全鑫附表一](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/富邦人壽全鑫一年期住院醫療健康保險附約_條款.txt#L386-L402)|計畫一改二|住院醫療限額仍為 30 萬，自負額由 10 萬改為 20 萬，年度總額由 75 萬改為 50 萬。變更前理算仍連原計畫。核對計畫版本、單位和年度帳戶|
|02|[全鑫第十六條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/富邦人壽全鑫一年期住院醫療健康保險附約_條款.txt#L313-L324)|同一附約下子女達終止條件，配偶仍有效|只變更該子女的效力。子女保險年齡達 23 歲時配偶仍可有效。另測主約終止後依條款延續的附約，不可整批關閉|
|03|[全鑫第十六條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/富邦人壽全鑫一年期住院醫療健康保險附約_條款.txt#L313-L316)|當地中午收到終止通知|假設當時立即終止。上午九時效力有效，下午三時失效，只有當日日期時待查|
|04|[憶心相守第十四、十五條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/富邦人壽憶心相守終身健康保險_條款.txt#L206-L223)|中重度免責期屆滿在第二年度，保額 100 萬|繳費期間內 100 萬，繳費期滿後 105 萬。首年度按年繳保險費總和的 1.02 倍計算。增額日不改週年|
|05|[全鑫第十一條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/富邦人壽全鑫一年期住院醫療健康保險附約_條款.txt#L215-L219)|同病同院，住院 1/1 至 1/5、1/15 至 1/20、2/10 至 2/15|14 日條件下前兩段合併。另按 [綜合住院第二十條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/富邦人壽綜合住院醫療保險附約_條款.txt#L259-L261) 的 90 日條件測試三段合併。該附約 [第二條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/富邦人壽綜合住院醫療保險附約_條款.txt#L38-L39) 另有 14 日事故定義，兩種目的分開送審，不預設優先順序|
|06|[綜合住院第十三條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/富邦人壽綜合住院醫療保險附約_條款.txt#L166-L173)|選日額後同事故送審實支項目|同一範圍只容許所選選項核給。兩案並行時重試後重讀，不能同時成立。超過 30 日部分另按條文加倍，入出院日都算，32 天對應 34 個日額|
|07|[全鑫第九條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/富邦人壽全鑫一年期住院醫療健康保險附約_條款.txt#L175-L183)|同次左膝手術及處置，另有右膝處置|左膝兩項互斥。右膝另查適用條件，不因同日一併排除。門診手術每保單年度最多六次，另占帳戶|
|08|[全鑫第八條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/富邦人壽全鑫一年期住院醫療健康保險附約_條款.txt#L119-L132)|假設符合健保及其他給付要件，支出 28 萬、自負額 10 萬、他保 15 萬、限額 30 萬|先依第十二條確認除外及例外。若除外成立則 0，資格未明待查。僅在可給付且他保屬扣抵範圍時，公式 min(28−max(10,15),30−10) 得 13 萬。撤銷版及未附證明的通報不得作正額來源|
|09|[全鑫第十二條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/富邦人壽全鑫一年期住院醫療健康保險附約_條款.txt#L220-L227)|年限 75 萬，已付 50 萬、已核未付 10 萬、已知應付未申請 8 萬|同帳戶正式占用 60 萬、保留 8 萬，可用 7 萬。轉正後正式占用 68 萬、保留零，不重扣|
|10|[憶心相守第二條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/富邦人壽憶心相守終身健康保險_條款.txt#L54-L64)|輕度已核，後續中重度須持續 90 日|分別作成要件認定，記中斷與重算，屆滿另核生存。依第十五條給付後才處理契約終止，不自動扣除輕度給付|
|11|[憶心相守第十六條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-life/normalized/富邦人壽憶心相守終身健康保險_條款.txt#L229-L238)|示例上限 70 萬，先順位 30 萬，後兩筆 60 萬、40 萬同順位|依要保時間排序，餘額 40 萬分攤 24 萬與 16 萬。無法區分先後須保留證據，超額退費另記。示例金額不代表法定上限|
|12|[地震第二條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/地震保險附加條款.txt#L8-L16)|以首震為假設起點，另有第 71、74 小時餘震|依條款指定時間窗分組，前者納入、後者另組。無精確時間不得逕判|
|13|[地震第二條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/地震保險附加條款.txt#L13-L16)|核損 200 萬，保險價值 1,000 萬，保額 600 萬，自負額 20 萬|先乘 0.6 再減 20 萬得 100 萬。反序得 108 萬應拒絕，服務重算後按步驟查核|
|14|[商業火災第三十一條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/商業火災保險基本條款.txt#L257-L265)|原保額 1,000 萬，耗用 300 萬、200 萬|剩餘 500 萬，查明修復及補費後復額 500 萬回到 1,000 萬。若耗盡則依約處理終止|
|15|[抵押權第一至三條](https://github.com/Xing00000/Arcpoise/blob/ae7f9cf8fd507848630124b14f48d89dd52b45c7/corpus/sources/tw-commercial-fire/normalized/商業火災保險抵押權附加條款.txt#L4-L12)|理賠 800 萬，未償抵押債務 500 萬|[擔保權及清償順位](#fig-23a) 先分配 500 萬予抵押權人，其餘 300 萬予被保險人。服務核對順位及代理權，資料庫核對標的、未償上限與債權人核定金額|

### 保單、條款與承保金額的反推驗收

|情境|預期結果|
|---|---|
|同一保單下主約 300 萬、癌症附約 100 萬、住院附約日額 2,000|一張保單、三筆承保項目。批改其中一項時其餘項目的鍵與理算歷程不動|
|同一附約兩條款各約定 100 萬與 30 萬，後者 7 月 1 日到期|按不同條款鍵分開取值。7 月 1 日起後者不得核給，前者仍有效|
|12 月 20 日確診，翌年 1 月 1 日保額調高至 150 萬，2 月才更正同次確診為重度|依確診日計算時仍取 100 萬。若原核 10 萬且條款全額給付，同項改判增額 90 萬。若為另次加重且契約准用增額後保額，改查加重日並另核等待期|
|1 月生效的批改於 3 月才登錄|2 月已知資料的核定維持原引用，3 月重算使用補登條件。漏引或錯引其他保單的條件時拒絕核定|
|同一成員與另一成員分別約定日額 2,000 及 3,000|各理算只取得對應成員與共用條件，禁止引用其他成員的個別條件|
|同一保單號碼重複建檔、相同商品重複投保|第一種由唯一鍵拒絕，第二種以不同承保項次識別。跨保單依附及直接使用同保單扣抵表均拒絕，另走他保查證|
|條文改版但保額不變，或附約停效後復效|改版沿用原金額，追加條款適用紀錄和對應規則，核給禁止混用舊規則。停效期間不得核給，復效後分別核對條文、條件及效力|

### 多次認定的反推驗收

|輸入|由核定反查應得到的結果|
|---|---|
|1 月 5 日確診，1 月 8 日判輕度，2 月 1 日更正為自 1 月 5 日起重度|1 月底的理算仍追到輕度。2 月知悉後重算同一基準日只准採重度為本次，確診紀錄仍一份|
|同樣日期，改為 2 月 1 日才加重|2 月知悉後重看 1 月仍可採輕度。2 月起採重度，輕度可作前次依據|
|同日同時兩份不同意見，另有一附約不符|同標的可存兩筆，同一理算禁止兩筆 CURRENT。另一附約獨立拒賠|
|同一失能判準左右肢分評，左肢加重，右肢不變|兩個標的各一筆本次，左肢可帶前次，漏掉右肢或混入其他單元均拒絕|
|長照重評改善後再次符合|三次重評各有適用日，期款須回查該期資格，不能以最後狀態覆寫前期|
|輕度項已核 10 萬，重度項扣前 100 萬|差額模式漏引來源、重複扣抵、引用未封存決定或負額行不符均拒絕。重度項再改為扣前 120 萬時新權利 110 萬，較原 90 萬增額 20 萬|


主鍵、非空、複合參照、日期先後、裁定金額及部分必填條件由下節 DDL 保護。其餘規則由寫入端在同一交易鎖定相關父列後檢查，衝突時回滾重試。外鍵限制刪除被參照的父列，不能保證歷史列不可竄改。核定、支付與覆核紀錄須以權限及作業規則限制改刪。

|情境|寫入端需保證的結果|
|---|---|
|主體與證件|PERSON 必須有 persons 列，ORG 禁止有此列。證號以同一制度的正規化規則寫入，保留前導零。自然人無證件也能建戶|
|同號歸戶|查同制度、號碼和主體類別的所有候選。自然人須獨立比對生日及性別，缺漏、未知、衝突、多候選均不得自動併戶。組織依登記證據覆核，不比生日或性別。即使完全相符也只作候選|
|人工覆核|未裁定沒有覆核列，拒絕時裁定列的主體為空。核准時確認類別相符，並在同一交易確認或建立證件關係。新建前對同制度同號範圍序列化並重查，禁止用全域唯一限制排除歷史同號者。改判新增覆核列，採最新時間|
|一件申請三項給付|送件一列、項目三列。完成收件時至少一項，送審前確認申請人。事故型須有事件與申請，依約到期型可免申請但須有到期事實。確認當事人符合承保項目。不同事故需分別審理時分開建立項目，避免聯集後誤配|
|單純身故|只有身故分類也可受理，不產生任何醫療列。身故日與先前受傷日不同時分列事件。分類本身不能證明死亡已核實|
|同一事故兩次住院|住院兩列。3 月 1 日至 5 日及 10 日至 12 日按過夜數是四晚加兩晚。不可用最早和最晚日期相減。只申請第二次時只連第二列，住院及所採分攤須符合該項已連結的事故|
|病房與評估|病房段採起含迄不含，在院所時區核對住院範圍，禁止重疊或多段未結束。僅有日期不捏造時間。病房類別與巴氏量表 BARTHEL、版次及 TOTAL 指標均為資料值。若原件記 85 分則結果寫 85，未施測不建列。只從分項算出的總分不另存|
|核定與分配|核定前確認保障、受益人和證據。核定歷程取最新裁定，拒賠不得分配。分配限同次核定有權者，完成時各期本金合計須分別等於該期核定額。已支付後改判須先在結算系統處理差額及舊款，不能將各版核定相加|
|支付與準備金|每筆分配未付額為本金加有號加減款合計，再減扣除退匯後的已沖銷額。分別按分配鍵彙總後再連接，避免兩筆扣款與三次支付變成六列。不得超付，代理收款需查授權。同幣別核對支付總額，跨幣依外部換匯憑據核對。準備金經 claim_reserve_lines 依審理單元、分類與截止日加總異動|

### 來源憑據的完整性

- 資料庫以外鍵拒絕不存在的憑據或業務紀錄，以複合主鍵阻擋同一業務紀錄重掛同一份憑據。相同來源版本重送但內容衝突時，服務須停止覆寫並送人工釐清。
- 身故查證、功能認定、生存查核、成員資格、受益權認定及定損正式完成時，服務須鎖定該筆業務紀錄，核對至少一份可用且適用的憑據。尚待補件可暫無連結。一般外鍵無法保證最少一筆，刪除最後一筆關聯也須攔截。
- 服務須依授權查核文件對象、適用案件、來源可信度、收件時間與是否已撤回。跨案重用不會自動取得原件讀取權。已結案的引用應凍結，補證後新建查證或裁定版本。不得只靠文件數量核准。
- 靜態驗收應確認前述兩次身故查證各自查出一份及三份來源，E1 只有一筆主檔。以下參數化查詢用兩個鍵精確選取一次查證，供建置後查閱，並非建表步驟。

```sql
select e.evidence_id, s.source_name, t.type_name, e.source_ref,
       e.version_ref, e.issuer_party_id, e.received_at
from death_finding_evidence x
join evidence_records e using (evidence_id)
join evidence_sources s using (source_code)
join evidence_types t using (type_scheme, type_version, type_code)
where x.incident_party_id = $1 and x.checked_at = $2
order by e.received_at, e.evidence_id;
```

### 保險標的的完整性與靜態驗收

|案例|預期結果及執行位置|
|---|---|
|同一車輛列於車體與竊盜保障|一個 PROPERTY 標的，兩列保障對應。相同對應重複寫入由主鍵拒絕|
|用車體保障搭配只有駕駛保障才承保的 B|即使兩者各自存在，審理單元複合外鍵仍拒絕這個配對|
|案件屬甲保單，所選保障屬乙保單|審理單元觸發器拒絕。既有案件或保障不可直接改掛保單|
|PARTY 主表沒有子型、填成財物或同時存在兩種子型|延後約束觸發器在交易提交時拒絕。主表與相符子型須同交易新增，不可分開自動提交|
|未具名乘客申請|服務在核定前查核規則版本、成員身分、乘車證明及事件。無資格不得核給，不能另建假承保關係|
|尚未辨識適用保障|保留原理賠請求項目待分案，不建立虛構審理單元。完全無對應保障的收件退件流程由受理端處理|

寫入端須限制對已保險標的、保障項次及資格規則的原地改寫。標的內容改變時建立新標的及適用版本，避免改變歷史核定。受理端禁止 TRUNCATE 及停用約束。觸發器在一般列寫入時檢查，使用固定且受信任的 schema 搜尋路徑。

### 跨表限制與收據驗收

- 事故關係人容許組織。服務須限制住院、診斷、手術、評估、功能認定及身故的人身路徑僅引用自然人的事故關係人。費用開立人及受損方可為組織。獸醫路徑核對受診物件與就醫版本。多人事故中的死亡日若與事故日不同，另建死亡事件並連回原事故。
- 醫療分攤連結須符合該次就醫的事故關係人，核付前逐行查核就醫證據。
- 例示 R1 的第 1、2 行屬住院 A，第 3 行屬住院 B，第 4 行為門診，檢視結果 MIXED、兩次住院、零待查。單獨請領 B 時只引用第 3 行。R2 只有一行待配對住院費，結果 INPATIENT、零次已連住院、一行待查。
- 服務核對損失與申請事故一致、核損項目確屬該審理單元、責任方參與該事故。每項損失的責任比例合計不可超過一，未查明部分不可自動分攤。財損使用 PROPERTY。定損額與最終給付額各自保存，防止將同一損失跨保障重複給付。
- 本版涵蓋產險共用理賠流程。查勘原件、車籍、殘值拍賣流程及再保合約計算由來源保存，本庫記錄個別回收權與實收。

### 不依賴醫療表的驗收案例

以下是靜態推演。服務須按給付代碼驗證相應明細，資料庫外鍵僅驗證已填入的關係。

|案例|預期寫入與拒絕條件|
|---|---|
|意外身故，兩名受益人|先傷後亡登錄兩事件，禁止反向成環或連結不同人。同一身故可申請一般、意外兩項，分別核定。核給時查證限 CERTIFIED 或 DECLARED，須與申請同人同事件且未撤銷。若一期核給 100 萬，兩名有權者分 60 萬及 40 萬，失格或放棄者不可分得本金。代領人只記在實際支付|
|失能加重補差額|原判及本次各建一筆認定，本次裁定連 PRIOR、CURRENT，核對同人、時間及適用標準。若依條款本次權利總額 50 萬，已核付 30 萬，本版權利記 50 萬，本次新增期款 20 萬。不得把舊判與新權利總額直接相加|
|滿期、生存及年金|可由保單、案件、審理單元、到期基準直接起案。應查生存時，證明須指向條款指定者及適用日期，結果為 ALIVE。一次金只建一期。年金逐期核對保證期及生存條件，查核缺漏時阻止該期撥款，先前已付期不受影響|
|純豁免|核准時至少一段免繳，期間起含迄不含。同一裁定同一保費項目不得重疊。不得新增應付期次、分配或撥款。同時申請失能金時另開現金審理單元|
|團體投資型失能給付|用成員期間檢查事發日，核對贖回成交及給付依據。成員退保生效日當天不在保障區間。成交金額與核定金額的差額要能由條款及理算依據解釋|



### 核定及付款驗收

除明示服務者外，以下為預期的關聯、觸發器與查詢行為。併發情境要用兩個連線分別提交及重試。尚未執行。

|輸入與操作|檢查結果|
|---|---|
|同案受理一次，按第 1 節列出六項，只立五筆|剩一筆出現在 v_unreviewed_benefits，整案不得結清。補立後六項可分別給付、拒賠、部分核准、補件及申覆|
|同種類手術分屬兩個附約，另有加倍條款|兩個項次獨立，修改條款不重複開款。跨保單依附、跨標的或未投保項次均拒絕|
|事故時停效、申請時已復效|基準日仍在停效期不得核給。服務再檢查等待期、追溯更正及條款優先順序|
|申請時只知道住院或查無投保|允許分類空白。未承保以有理由的負向比對完成，待查或命中未分案禁止結清|
|同號兩人或團員已離職|身分查證以原申報及覆核時間追溯，服務比對本人。無資格有負向證據可拒賠，缺依據不得核定|
|一事故兩原因、三份證據，重審取得第四份|使用新認定與新核定。原理算、已用事故版本及封存裁定不得補掛|
|一行 3,000 分屬兩住院 1,200 與 1,800|跨次分攤不得超額。同一實支池兩項合用第一段 800 加 500 拒絕。定額給付另算|
|日額審理單元套手術規則，或理算 6 萬直接核 10 萬|前者拒絕未授權規則，後者需具依據調整及重新覆核。服務驗證授權額及規則摘要|
|共用上限 30 萬，兩案同時各核 20 萬|NET 登零拒絕。各登 20 萬至多一案提交。RULE 以已凍結的規則結果比對|
|尚未支付 10 萬改判 6 萬|應沖減 4 萬，不得用虛構追收代替。若已付 8 萬，沖減 2 萬及追收 2 萬。實收超過應收拒絕|
|總額 100 萬不變，兩人各 50 萬改為 30 萬與 70 萬|A 的沖減或追收 20 萬，B 新增分配 20 萬。只記零總差額而未分別處理拒絕|
|分配 10 萬同時發出不同鍵各 8 萬|最多一筆提交，餘額 2 萬。失敗可重付。實付與在途不可重扣，未授權的代領拒絕|
|4 月部分復工、7 月停付、9 月恢復|七月歸屬期款拒絕，六月歸屬七月支付可接受。未按規定建期間由服務攔截|
|同日兩筆準備金互沖、改寫案件幣別、封存後追加採信|拒絕。尚有準備金、未結調查、漏審、待付或在途金額不得最終結案|
|原理賠決定被申覆|重開已結案件與審理單元後再立案，申覆須指向同一審理單元的原理賠決定，缺終結結果不得結清|

### 延續 0.0.6 的反推驗收

以下為靜態推導的預期結果。人工及外部服務核對項目另列，尚未執行 SQL。

|反例|預期結果或驗收責任|
|---|---|
|同一項次三次手術只認領兩次，或兩位求償人只處理一位|未認領鍵仍在待辦，不能結案。相同鍵重送不得重複建立審理單元。服務檢查來源清單沒有缺列|
|同一份送件 A、B、C 只分派 A、B|C 在未分派清單。分派 C 後若未比對，目的案仍不得結案。移轉須有目的案分派|
|加倍條款已終止，但嘗試採用含該條款的規則包|採用無效條款或漏列修改判斷均拒絕。服務驗證有效條款之間的優先序|
|事故、手術、團險資格各有不同日期|分別查核效力、名冊與規則，同一用途不得重複 COVERAGE 或 GROUP|
|同方案 A、B 每人各 30 萬，另共用家庭 50 萬|A 不得扣 B 的額度。各用 26 萬時家庭上限應攔下第二筆|
|跨年改判總額不變，或同次住院跨兩年度|舊期釋放、新期占用逐帳戶驗證。跨兩期各 4 晚及 2 晚合計 6 晚，RULE 依原件核對|
|同一收據拆成不同池、跨人、跨事故或未經申請|理算行無自由輸入池鍵，改由契約給付決定。無對應申請即拒絕。醫療分攤另查就醫者及事故|
|核給 10 萬，試加 50 萬無授權款|拒絕。跨幣少匯、重用授權、負準備金及缺必要關卡亦拒絕|
|前後同一人均 10 萬，另建 5 萬補付及 5 萬追收|即使淨差為零仍拒絕。兩個不同受益人依法重分配另按各自差額核對|
|先建全年期款，七月復工後申請支付七月舊期款|最新停付期或人工暫停時拒絕預占與實付。六月已取得權利仍依歸屬日判斷|
|查證資料後改、原始憑據逾期、承辦自行核決|以封存事實包還原。新理算不得引用未來證據，缺來源、最後關卡未通過或自己授權均拒絕|
|申覆改判卻僅有舊核定、欠通知或豁免未執行|缺新裁定、審查證據、通知或豁免執行證明時不可最終結案。維持原判則可用 UPHELD|
|僅有理算金額而無事故或到期基礎|拒絕核定。無事故的生存期滿案件使用契約到期事實|

**移轉。** 由 v0.0.5 在新 schema 按來源補建分派及發生清單、各次快照、申覆證據、規則及額度歸屬。舊額度依核定時間逐帳戶累計，還原各版本的絕對量後再驗證新舊差額。逐人核對期款、支付、退匯、在途及追收。舊共用池須向契約端確認。缺乏資料時列入待查，不得猜造鍵值或授權。兩份文件均為獨立完整建置 DDL，未提供原地升級腳本。

**通用版定損驗收。** 未納入本審理單元的損失不得採用。PROPORTIONAL 模式下 80% 加 70% 不得封存，JOINT 不填比例。服務核對各方連帶責任與可追償範圍。

### 靜態檢查的界線

資料庫可核對已登錄清單的唯一性、關聯、時點、核定差額及實際過帳。承保端須提供完整給付清單、條款、共享範圍和不可變來源。應用端須驗證發生鍵的業務唯一性、使用者身分與權限、實際通知人、外部原件雜湊、非等額理算公式、匯率來源和銀行回報。資料庫只驗證已登錄證明與金額之間的關係。靜態檢查不提供併發、執行效能或部署可用性的保證。

### 交易與資料保護

應分開身分查證、審查、覆核、支付及稽核權限。只授權必要欄位，限制原始證號與醫療文件查詢，記錄讀取與匯出。外部鍵不得嵌入明文身分資料。服務須核實契約與額度配置、原件、資格、金額公式及狀態轉移。DDL 未建立登入帳號、列級存取政策、外部規則引擎或正式總帳介面。

<a id="finance-reference"></a>

## 獨立財務參考模型

以下 SQL 由財務在**另一空白資料庫**選用，兩版擇一。理賠端只需第 6 節。財務端以 SERIALIZABLE 在同交易先收應付明細、最後寫表頭並核對總額，成功付款另記。回報事件由財務系統可靠送達，參考庫不包含銀行通道、外部身分主檔、傳輸佇列、沖退作業或完整會計流程。部署時撤銷應用角色的 DDL、TRUNCATE 及觸發器管理權限。

### BR-74　財務獨立狀態及授權

先寫應付明細，最後寫表頭。成功收件後財務自行追加事件，單內序號從 1 開始。核准及付款執行須由不同人負責。執行者須先提交 EXECUTING，該交易提交成功後才向銀行送出同鍵請求。兩交易競爭同一個序號時只能一筆提交，衝突方重讀最新狀態。進入執行中禁止撤單，結果不明先向銀行查詢，只有確認未付款才能登錄 FAILED。已實付後另循沖銷或退匯流程。

```mermaid
stateDiagram-v2
    state "已收件" as RECEIVED
    state "已受理" as ACCEPTED
    state "已核准" as APPROVED
    state "執行中" as EXECUTING
    state "已實付" as PAID
    state "已取消" as CANCELLED
    state "確認未付款" as FAILED
    [*] --> RECEIVED
    RECEIVED --> ACCEPTED
    RECEIVED --> CANCELLED
    RECEIVED --> FAILED
    ACCEPTED --> APPROVED
    ACCEPTED --> CANCELLED
    ACCEPTED --> FAILED
    APPROVED --> EXECUTING
    APPROVED --> CANCELLED
    APPROVED --> FAILED
    EXECUTING --> PAID
    EXECUTING --> FAILED
```

- `finance.v_response_events` 只輸出對外事件，按單另編序號，自 2 起銜接理賠的 SUBMITTED。ACCEPTED、FAILED、CANCELLED 的 `result_ref` 使用財務端產生且永久保留的唯一 `event_ref`，例如 `ACK/<UUID>`、`FAIL/<UUID>`、`CANCEL/<UUID>`。失敗及取消必填原因。PAID 隨實付自動追加，沿用付款鍵。外部沖銷、退匯依 BR-73 續編，須共用唯一識別命名空間。相同回報重送不得換鍵。
- 表頭代表正式入帳。會計傳票同交易先寫完所有借貸行，最後寫 `journal_entries`，提交核對各幣別平衡。表頭成立後即使成對補行也拒絕，更正須另建來源鍵與沖銷或差額傳票。財務服務核對來源憑證及原交易，不得依賴理賠庫外鍵。
- 以下為部署授權範例，DBA 須先建立無登入群組角色 `finance_purpose_reader`。使用 security_invoker 須同時授予底層必要欄位。該角色也能直接讀這些欄位，若需限制組織或收款人範圍，另配置底層 RLS 與對應政策。不得授予帳戶持有人或核准人欄位。

```postgresql
grant usage on schema finance to finance_purpose_reader;
grant select on finance.v_payee_purposes to finance_purpose_reader;
grant select (request_id,payee_ref,submitted_at,currency_code) on finance.payables to finance_purpose_reader;
grant select (request_id,request_line_id,benefit_scheme, benefit_version, benefit_code,component_code,amount) on finance.payable_lines to finance_purpose_reader;
grant select (request_id,payment_ref,paid_on) on finance.disbursements to finance_purpose_reader;
```

授權後用查詢角色讀取 `finance.v_payee_purposes`，核對可見給付用途，直接查詢 `account_holder_ref` 應失敗。財務查詢者不需理賠庫權限。



<a id="fig-F"></a>

### F　財務應付與實付

[逐欄說明](#dict-F) · [候選鍵](#nf-F) · [業務與驗收](#rights-requests)

```mermaid
erDiagram
  direction TB
  payables["payables　財務應付單"] {
    uuid request_id PK "跨系統請款鍵"
    text idempotency_key UK "冪等鍵"
    text payee_ref "外部受款代碼"
    timestamptz submitted_at "請款提交時點"
    text currency_code "請款幣別"
    numeric requested_amount "來源要求的實付總額"
  }
  payable_lines["payable_lines　財務應付明細"] {
    uuid request_line_id PK "跨系統明細鍵"
    uuid request_id FK "跨系統請款鍵"
    text benefit_scheme "代碼表識別"
    text benefit_version "代碼表版本"
    text benefit_code "請款當時的給付代碼"
    text component_code "款項性質"
    numeric amount "請款幣別的明細金額"
  }
  disbursements["disbursements　財務實付"] {
    text payment_ref PK "財務成功交易鍵"
    uuid request_id FK, UK "跨系統請款鍵"
    text account_holder_ref "帳戶持有人代碼"
    text approved_by "財務核准者代碼"
    date paid_on "實付日期"
    numeric paid_amount "銀行實付金額"
  }
  payables ||..o{ payable_lines : "跨系統請款鍵"
  payables ||..o| disbursements : "跨系統請款鍵"
```

<a id="dict-F"></a>

### F　財務應付與實付

<a id="tbl-payables"></a>

#### `payables`　財務應付單

一列代表財務接收且驗證完成的一張請款。追加。PK `(request_id)`　UK `(idempotency_key)`

|欄位及鍵|型別|必填|說明及必要性|
|---|---|---|---|
|`request_id` PK|`uuid`|是|跨系統請款鍵，財務端本地識別|
|`idempotency_key` UK|`text`|是|冪等鍵，攔截重送|
|`payee_ref` |`text`|是|外部受款代碼，供財務核對收款安排|
|`submitted_at` |`timestamptz`|是|請款提交時點，供逾時對帳|
|`currency_code` |`text`|是|請款幣別，限定整單金額單位|
|`requested_amount` |`numeric(22,4)`|是|來源要求的實付總額，獨立核對明細|


<a id="tbl-payable_lines"></a>

#### `payable_lines`　財務應付明細

一列代表一行給付用途及應付金額。追加。PK `(request_line_id)`

|欄位及鍵|型別|必填|說明及必要性|
|---|---|---|---|
|`request_line_id` PK|`uuid`|是|跨系統明細鍵，定位退匯與原給付|
|`request_id` FK|`uuid`|是|跨系統請款鍵，財務端本地識別|
|`benefit_scheme` |`text`|是|代碼表識別|
|`benefit_version` |`text`|是|代碼表版本|
|`benefit_code` |`text`|是|請款當時的給付代碼，供財務查詢用途|
|`component_code` |`text`|是|款項性質，區別本金與利息|
|`amount` |`numeric(22,4)`|是|請款幣別的明細金額，逐行對帳|

- `(request_id)` → `payables(request_id)`

<a id="tbl-disbursements"></a>

#### `disbursements`　財務實付

一列代表一張應付單的一次成功付款。追加。PK `(payment_ref)`　UK `(request_id)`

|欄位及鍵|型別|必填|說明及必要性|
|---|---|---|---|
|`payment_ref` PK|`text`|是|財務成功交易鍵，供回報及對帳|
|`request_id` FK, UK|`uuid`|是|跨系統請款鍵，財務端本地識別|
|`account_holder_ref` |`text`|是|帳戶持有人代碼，財務核驗代領|
|`approved_by` |`text`|是|財務核准者代碼，保留付款責任|
|`paid_on` |`date`|是|實付日期，供銀行對帳|
|`paid_amount` |`numeric(22,4)`|是|銀行實付金額，供核對原請款|

- `(request_id)` → `payables(request_id)`

<a id="nf-F"></a>

### F　財務應付與實付

每個候選鍵決定該表全部欄位。鍵聯集為主屬性，欄值原子化。依本節粒度，未假設任何鍵真子集或其他非超鍵決定非主屬性。可空的條件值不作候選鍵。這是各實體的相依檢查，未假設單一原始大表。

|實體|全部候選鍵|非主屬性|3NF 判定|
|---|---|---|---|
|[payables　財務應付單](#tbl-payables)|(request_id)、(idempotency_key)|payee_ref, submitted_at, currency_code, requested_amount|BR-73 所列相依下通過|
|[payable_lines　財務應付明細](#tbl-payable_lines)|(request_line_id)|request_id, benefit_scheme, benefit_version, benefit_code, component_code, amount|BR-73 所列相依下通過|
|[disbursements　財務實付](#tbl-disbursements)|(payment_ref)、(request_id)|account_holder_ref, approved_by, paid_on, paid_amount|BR-73 所列相依下通過|

<a id="fig-F2"></a>

### F2　應付單狀態異動

[欄位](#dict-F2) · [正規化](#nf-F2) · [業務規則](#retest)

```mermaid
erDiagram
  direction TB
  payable_events["payable_events　應付單狀態異動"] {
    uuid request_id PK, FK "財務本地應付單鍵"
    integer event_no PK "財務單內序號"
    text event_ref UK "唯一事件鍵"
    text state_code "轉入狀態"
    timestamptz occurred_at "事件時間"
    text actor_ref "作業人識別"
    text reason_code "失敗或取消必填"
  }
  payables ||--o{ payable_events : "財務本地應付單鍵"
```

<a id="dict-F2"></a>

### F2　應付單狀態異動

<a id="tbl-payable_events"></a>

#### `payable_events`　應付單狀態異動

財務應付單的一次內部狀態轉換。只追加。候選鍵 `(request_id, event_no)、(event_ref)`，首組為 PK。

|欄位與鍵|型別|必填|說明與必要性|
|---|---|---|---|
|`request_id` PK, FK|`uuid`|是|財務本地應付單鍵，定位狀態鏈|
|`event_no` PK|`integer`|是|財務單內序號，避免跳號或分叉|
|`event_ref` UK|`text`|是|唯一事件鍵，供財務回報去重|
|`state_code` |`text`|是|轉入狀態，決定是否准予付款|
|`occurred_at` |`timestamptz`|是|事件時間，核實先後順序|
|`actor_ref` |`text`|是|作業人識別，區分核准與執行|
|`reason_code` |`text`|否|失敗或取消必填，記錄處理依據|

- `(request_id)` → `payables(request_id)`

<a id="nf-F2"></a>

### F2　應付單狀態異動

依上述粒度，欄值原子化，各候選鍵決定全列，鍵聯集為主屬性。未假設真子集或其他非超鍵決定非主屬性。

|實體|候選鍵|非主屬性|3NF|
|---|---|---|---|
|[payable_events　應付單狀態異動](#tbl-payable_events)|(request_id, event_no)、(event_ref)|state_code, occurred_at, actor_ref, reason_code|BR-74 所列相依下通過|

### 財務端會計分錄

財務內部依來源過帳識別核對交易，資料庫核對傳票借貸平衡。科目、原交易金額及關帳由財務服務控管。

```mermaid
erDiagram
  direction TB
  journal_entries["journal_entries　會計分錄"] {
    uuid journal_id PK "傳票鍵"
    text source_ref UK "來源過帳識別"
    date posted_on "過帳日"
  }
  journal_lines["journal_lines　分錄明細"] {
    uuid journal_id PK, FK "傳票鍵"
    integer line_no PK "行次"
    text account_code "會計科目"
    text currency_code "幣別"
    numeric signed_amount "借正貸負金額"
  }
  journal_entries ||--o{ journal_lines : "傳票鍵"
```

<a id="tbl-journal_entries"></a>

#### `journal_entries`　會計分錄

一筆理賠會計傳票

追加。PK `(journal_id)`　UK `(source_ref)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`journal_id` PK|`uuid`|是|傳票鍵|彙集同一過帳的借貸行|
|`source_ref` UK|`text`|是|來源過帳識別|依來源對帳，防止整筆重送|
|`posted_on`|`date`|是|過帳日|劃分會計期間|

<a id="tbl-journal_lines"></a>

#### `journal_lines`　分錄明細

傳票的一筆借貸分錄

追加。PK `(journal_id, line_no)`

|欄位|型別|必填|用途|風險|
|---|---|---|---|---|
|`journal_id` PK FK|`uuid`|是|傳票鍵|定位會計交易|
|`line_no` PK|`integer`|是|行次|同科目可多筆|
|`account_code`|`text`|是|會計科目|依科目對帳|
|`currency_code`|`text`|是|幣別|禁止跨幣直接相抵|
|`signed_amount`|`numeric(22,4)`|是|借正貸負金額|同傳票同幣別必須平衡|

- `(journal_id)` → `journal_entries(journal_id)`

|實體|候選鍵|非主屬性|判定|
|---|---|---|---|
|`journal_entries`　會計分錄|(journal_id)、(source_ref)|posted_on|BR-14 符合|
|`journal_lines`　分錄明細|(journal_id, line_no)|account_code, currency_code, signed_amount|BR-14 符合|

### 財務庫建置 SQL

[財務資料表及檢核](domains/finance.sql)與[財務組裝順序](install/finance.sql)分開維護。

<a id="ddl"></a>

## 6. PostgreSQL 18 建置 DDL

[統一理賠資料表及約束](domains/claims.sql)依[組裝順序](install/claims.sql)載入。依 [README](README.md) 在空庫建置。業務交易採 SERIALIZABLE。SQL 原始檔可能含選配區段，須以組裝完成的 SQL 安裝。
